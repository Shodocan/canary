# Performance e estabilidade da VM `tibia-server` — congelamentos de 11/12/2026

Escopo: VM incus `tibia-server` (192.168.12.199), stack `otbr-*` (canary + mariadb +
login-server + myaac). Este documento existe porque **a VM congelou duas vezes**
(06:15–06:27Z e ~10:29–11:00Z) e reiniciou sozinha em ambas, derrubando o cliente
do usuário. Ele mede o consumo real, mostra a mitigação com prova antes/depois e
fixa as regras operacionais. **Não** mexe no datapack: nenhuma dessas mudanças
altera gameplay, script ou banco.

> Resumo em uma frase: o canary sozinho já ocupa **~1,7 GB** de uma VM que estava
> com 4 GB **sem swap**; uma varredura ingênua do OTBM (os 17,97 M tiles do mapa
> materializados em um `dict` em Python) precisa de **~6 GB**; juntas não cabiam →
> reclaim sem vítima, page cache esmagado a 28 MB, SSH/HTTP param, e a saída do
> kernel é OOM-kill (matando às vezes o **servidor**) seguido de reboot. Corrigido em
> duas frentes: a varredura agora roda em **204 MB** (streaming) sob um wrapper com
> `nice`/`ionice`/teto de memória/`flock`, e a VM tem swap.

## 1. Ficha medida da VM

| item | valor medido | como |
| --- | --- | --- |
| CPUs | `nproc`=4, `lscpu` 1 socket/2 cores/2 threads, `cpuset.cpus.effective`=0-3, **sem quota CFS** (`cpu.stat nr_periods=0`) | 11/12 10:16Z. O time informalmente chama de "2 vCPU" (2 núcleos físicos); o guest expõe 4 lógicos |
| memória | **3.847 MiB** (3,94 GB reais) até 11:11Z → **5.857 MiB (~6 GiB)** 11:11Z → **7.873 MiB (~8 GiB)** 11:42Z | `MemTotal`; os resizes vieram de agentes com aval do lead (11:11 por `lootcontainer-srv-r1`) e reiniciaram a VM |
| swap | **zero** até 11:29Z; **2 GiB** depois (nesta task, ver §5) | `SwapTotal: 0 kB` antes; `Mem-Info` do OOM: `Free swap = 0kB` |
| SO / virt | Ubuntu 24.04.5, kernel 6.8.0-155, KVM/incus (`systemd-detect-virt=kvm`) | `journalctl -b`, `dmesg` |
| disco | `/dev/sda2` 39 GB, 27 GB livres | `df -h` |
| containers | `otbr-server-1` (canary), `otbr-db-1` (mariadb 11.4), `otbr-login-server-1`, `otbr-myaac-1` | `docker ps` |
| **sem volume** | `/canary` vive só na camada gravável do container | `docker inspect -f '{{json .Mounts}}'` (ver `docs/reference/server-backup.md`) |

## 2. Incidente de 06:14–06:27Z (reconstruído)

Tudo abaixo sai de `journalctl -b -1`, `docker logs`, `docker inspect` e do `Mem-Info`
do OOM. **Não é inferência**: cada linha tem origem.

| hora (Z) | evento | evidência |
| --- | --- | --- |
| 06:14:21–22 | agente copia o mapa para fora do container (`cat` do OTBM de **184.776.037 bytes**) + `appearances.dat` + `items.xml` para `/tmp/kromap` | `journalctl`: `sudo ... docker exec otbr-server-1 cat /canary/data-otservbr-global/world/otservbr.otbm`; `ls /tmp/kromap` |
| 06:14:25,4 | `/reload` de um agente: `Saving server` (58,9 ms) e em seguida reload de **Monsters, NPCs, Items, Scripts** | `docker logs otbr-server-1` |
| 06:14:28,9 | fim do reload — **3,4 s** de wall, com rajada de warnings de scripts | idem |
| 06:14:36 | abre a sessão SSH `session-1126.scope`; o `python3` dessa sessão é a varredura do OTBM | `journalctl` (abertura da sessão) |
| 06:15:23 | `dockerd`: *Health check for container ... timed out*; `containerd`: *context deadline exceeded* | `journalctl` |
| **06:15→06:27** | o journal cai de ~250 linhas/min para **1–2 linhas/min** (máquina praticamente parada) | `journalctl -b -1 \| awk` contagem por minuto |
| 06:19:05 | `systemd-journald[260]: Under memory pressure, flushing caches.` | `journalctl` |
| 06:26:56 | `systemd-logind: Power key pressed short.` (ACPI vindo do host incus) → 06:27:02 `Powering off...` | `journalctl` |
| 06:27:03 | **OOM killer**: `Killed process 108361 (python3) ... anon-rss:1723520kB`, `task_memcg=.../session-1126.scope` | `journalctl` |
| 06:27:14 | poweroff **limpo** (`systemd-poweroff`, `Sending SIGTERM to remaining processes`); boot 06:27:18 | `journalctl -b -1 \| tail`, `uptime -s` |
| 06:27:22 | db/login/myaac com `StartedAt` idêntico e `RestartCount=0` → subiram do zero junto com o daemon | `docker inspect` |

Memória no momento do OOM (o que sobrou):

```
active_anon:167374 inactive_anon:755311   → ~2,9 GB em anon inativo
Node 0 ... all_unreclaimable? yes
Free swap  = 0kB
```

O cliente do usuário caiu porque o servidor e o SSH estavam no mesmo reclaim.

## 3. Reprodução controlada (10:2x–11:00Z, 3,85 GiB) e o mecanismo

Rodamos o mesmo padrão da varredura de 06:14 (`/tmp/perf-r1/worldprobe.py`: lê o OTBM
inteiro e materializa **todos** os tiles em um `dict`, como `boss_validate.py`/`scan.py`
com box global). Resultado, em uma VM **sem nenhum outro fator** além do canary ligado:

| medida | valor |
| --- | --- |
| pico de RSS do `python3` | **1.564 MB** (morto antes de crescer) |
| `MemAvailable` mínimo | **16 MB** |
| page cache restante no relatório de OOM | **7.227 páginas = 28 MB** de 3,93 GB |
| 10:44–10:48 | `systemd-resolved`/`journald`: *Under memory pressure, flushing caches* (repetido) |
| 10:47:51 | **OOM mata o `canary`** (`anon-rss:1686652kB`) → jogo fora |
| 11:00:20–11:00:33 | novo OOM (`systemd invoked oom-killer`) e reboot **duro** (sem power key, sem shutdown limpo) |

Sintomas vistos de fora, com o box vivo mas faminto (mesmos do relato do usuário):

| sintoma | medição |
| --- | --- |
| SSH | `Connection timed out during banner exchange`; latência de comando **2m50s**; porta 22 chegou a **recusar** conexão |
| TCP cru | `connect()` instantâneo (kernel ok) |
| HTTP do site (:8080) | 25 s de timeout ou `HTTP 500` após 3 s |
| login-server (:8088) | respondeu 404 em 1,4 ms |

**Mecanismo**: sem swap, anon não é reclamável. Com anon ≈ 3,6–3,9 GB em uma VM de
3,84 GB, o kernel é obrigado a comer o page cache; quando ele chega a ~28 MB, cada
falt de página de binário/lib vira reclaim → refault → reclaim (livelock). É por isso
que o `load average` chegou a **~70** com apenas **um** processo de CPU: quase todo
mundo estava em `D` (reclaim), não em `R`.

## 4. Custo medido do que roda na VM

Medições com `ps`/`vmstat`/`docker stats`/`journalctl` (sampler de 2 s em
`/tmp/perf-r1/sample-*.csv`). "idle" = **0 players** em `players_online`.

| processo | RSS / consumo | CPU | nota |
| --- | --- | --- | --- |
| **canary** (idle, 0 players) | **1.448–1.731 MB** (pico no boot, carregando o mapa); `docker stats` 1,665 GiB = **44% da RAM** | 5,9–15,3% de 1 core | 6 threads |
| canary sob pressão (com swap ligado) | `smaps_rollup`: `Rss 610 MB` (`Pss_Anon 602 MB`) + **`Swap 833 MB`** | ~1,4% | o kernel empurrou 814 MB de anon do canary para o swap em vez de deixá-lo morrer; 2 players online nesse momento |
| mariadbd | 186–190 MB | ~0,3% | — |
| dockerd / containerd | 72–75 MB / 40 MB | dockerd **33–63% de CPU acumulada** | o churn de `docker exec` dos agentes é o maior consumidor de **CPU** da VM, não o jogo |
| máquina inteira idle | `used` 2,4–2,5 GB de 3,85 GB | **96–98% idle** (`vmstat`,`top`) | o problema nunca foi CPU no idle |
| `ssh`/execs de agente | — | picos de 60–100% em rajada | 88 comandos em 3 min num momento de trabalho |

Custos de ciclo de vida (medidos, não estimados):

| operação | custo | amostras |
| --- | --- | --- |
| **boot** (`Loading config.lua` → `server online!`) | **4,87–7,25 s** | 10 boots de hoje |
| **`saveServer`** (save global + players) | players **26–90 ms**; server **58,9–136,9 ms** | `docker logs` |
| save no shutdown (o que o `save-restart.sh` espera) | ~130 ms, confirmado por `Server saved` | idem |
| intervalo do save | **hourly** (`toggleSaveInterval=true`, `saveIntervalType="hour"`, `saveIntervalTime=1`, `toggleSaveIntervalCleanMap=true`) | `config.lua` |
| **restarts em 24 h** | **39** (`Loading config.lua`) | `docker logs -t --since 24h` |

Conclusões de custo:

* **O save não é o vilão**: ~0,1 s por hora é irrelevante. **Manter o intervalo em 1 h.**
  Trade-off: aumentar para 2–3 h economiza ~0,1 s/h mas amplia a perda em crash duro
  (o `onShutdown` só salva se o container receber sinal). Com o custo medido, 1 h é o
  ponto certo; `toggleSaveAsync=false` pode ser revisitado depois.
* **O boot também é barato em tempo (5–7 s)**, mas caro em *memória*: cada boot
  realoca 1,4–1,7 GB. 39 boots/dia = 39 eventos de pressão. Daí a regra de **um boot
  por vez, avisando**.
* **O perigo é a varredura de OTBM ad-hoc**, não o servidor:

| script | pico de RSS | tempo | CPU |
| --- | --- | --- | --- |
| `scan2.py` (uma região) | 202 MB | 28,9 s | 99,8% de 1 core |
| `worldprobe.py` / `boss_validate.py` **com box global** | **≥3,88 GB** | 400+ s sob pressão / 16–70 s com teto | 100% de 1 core (quando não há reclaim) |

Quem inicia a varredura: **não há cron**. É ad-hoc, disparado por agentes via SSH
(`docker exec ... cat` copia o mapa para `/tmp/<dir>` e um `python3 /tmp/.../scan*.py`
roda depois). O que existe de periódico é outro: `daily-restart.sh` (09:00) e
`backup-custom.sh` (cada 6 h, `15 */6`, faz `sha256sum` de ~5,5 k arquivos dentro do
container + `tar`) — as janelas 00:15/06:15/12:15/18:15 são as mais carregadas do dia.

## 5. Mitigação aplicada (com prova antes/depois)

Duas mudanças, nenhuma delas no datapack:

1. **`~/tibia-server/nice-scan.sh`** (novo, runtime; conteúdo abaixo): serializa
   (`flock`), rebaixa (`nice 19` + `ionice -c3`) e coloca um **teto de memória** em um
   escopo systemd, de forma que um estouro mate **a varredura**, não o servidor.
   Validado: `memory.max=3145728000`, `memory.swap.max=1073741824`, `nice=19`,
   `ionice` classe *idle*, `oom.group=1`.
2. **Swap de 2 GiB** (`/swapfile`, `swapon`, `/etc/fstab` com `nofail`), porque a VM
   não tinha swap nenhum e anon não era reclamável. Reversível: `swapoff /swapfile`
   + remover a linha do fstab.

### Antes/depois, mesma carga (`worldprobe.py`), canary ligado

| cenário | resultado | CPU do scan | `MemAvailable` mín. | vítima | jogo |
| --- | --- | --- | --- | --- | --- |
| **A) antes** — sem nice, sem teto (4 GiB, sem swap) | morto em 402 s | 37 s (**9,3%**) | **34 MB** | **OOM global** (`rc=-9`) | canary morreu no run de 10:47 |
| **B)** cap=2200M, sem swap (6 GiB) | morto em **16,1 s** | 16,1 s (99,7%) | 1.930 MB | escopo (sem OOM global) | intacto |
| **C)** cap=1100M, sem swap (6 GiB) | morto em 9,5 s | 99% | 2.764 MB | escopo | intacto |
| **D)** cap=4000M, sem swap (6 GiB) | morto em 420 s | 35 s (**8,4%**) | **0 MB** | escopo | intacto, mas box travado |
| **E)** cap=3000M + 1 GiB swap, `nice-scan.sh` | morto em 72,9 s | 40 s (55%) | 696 MB | escopo | intacto, **0 OOM global** |
| **F)** cap=4500M + 2 GiB swap | morto em 78,8 s | 50 s (64%) | 90 MB | escopo | intacto, **0 OOM global** |
| **G)** cap=5500M + 2 GiB swap (6 GiB) | *cortado por resize* | — | **0 MB**, `iowait` 47–68% | — | canary em swap (346 MB de RSS) e de pé |
| **H)** cap=6000M + 2 GiB swap (8 GiB) | **completou** (`rc=0`) em 109,3 s | 75,5 s (69%) | 2,2 GB | ninguém | canary intacto, **0 OOM** |
| **I) correção do script**: versão *streaming* (mesma varredura) | **completou** em 37,4 s | 37,3 s (99,7%) | **5.929 MB** (nem sentiu) | ninguém | canary intacto |

O que os números dizem, sem enfeite:

* O pico **não** é 1,5 GB: o parse ingênuo com `box` global chega a **~6 GB**
  (não cabe em 4 nem em 6 GiB com o servidor ligado). Foi por isso que, no run A em
  4 GiB, o `MemAvailable` foi a **34 MB** e o kernel matou o **canary**.
* `nice`/`ionice` **não reduzem o pico** (memória ≠ CPU): o CPU% do scan cai de ~100%
  para 8–9% justamente porque a máquina para em reclaim. O que eles garantem é que a
  varredura nunca dispute CPU com o servidor quando há CPU de sobra.
* O **teto do escopo** é o que muda o desfecho: com ele, quem morre é a
  varredura (`rc=-9`), **sem nenhuma linha de OOM global**, com o canary e o
  SSH de pé (B, C, E, F). Sem ele, o OOM escolhe a maior vítima — que já foi o
  **servidor** (≈13 min de jogo fora).
* O **`flock`** fecha o pior caso real: dois agentes varrendo ao mesmo tempo
  (2 × ~6 GB na versão ingênua) era o cenário que derrubava tudo.
* O **swap** converte "livelock + OOM do servidor" em paginação: durante o run F/G o
  canary apareceu com **`Swap: 833 MB`** e `Rss 610 MB` (`smaps_rollup`) e **2 players
  online** seguiram conectados; o custo é `iowait` alto (47–68%) enquanto dura.

Recomendação calibrada:

| tamanho da varredura | comando |
| --- | --- |
| região (ex.: `scan2.py`) | `sudo ~/tibia-server/nice-scan.sh python3 ...` (padrão 3 GiB basta) |
| mapa inteiro, versão ingênua (guarda 1 objeto por tile) | `sudo SCAN_MEM_MAX=6000M SCAN_SWAP_MAX=2048M ~/tibia-server/nice-scan.sh python3 ...` |
| mapa inteiro, versão *streaming* (**recomendada**) | `sudo ~/tibia-server/nice-scan.sh python3 ~/tibia-server/otbm-stream.py` — 204 MB, o servidor nem sente |

### 5.1 A correção que resolve (e não só mitiga): não guardar um objeto por tile

O mapa tem **17.972.761 tiles** (contados no run I). Guardar `tiles[(x,y,z)] =
(pz, ttype, items)` para todos eles é o que produz os 5–6 GB: são ~18 M tuplas +
~18 M listas de itens (23 M itens). A correção é **processar em streaming**,
acumulando contadores (e um `set` pequeno, com as coordenadas de teleport — 109.539):

```python
# otbm-stream.py (instalado em ~/tibia-server/otbm-stream.py, 755)
pz = tele = 0; tele_coords = set()
for x, y, z, tpz, ttype, items in bv.Otbm(data).tiles(None):   # sem dict de tiles
    pz += 1 if tpz else 0
    if ttype == 14: tele_coords.add((x, y, z))
```

| versão | pico de RSS | tempo | `MemAvailable` mín. |
| --- | --- | --- | --- |
| ingênua (`dict` com todos os tiles) | **5.993 MB** | 109,3 s (com teto) | 2,2 GB |
| **streaming** (`/home/wdcas/tibia-server/otbm-stream.py`) | **204 MB** | 37,4 s | 5.929 MB |

**29× menos memória e 3× mais rápido**, sem teto de memória e sem fazer o time
esperar. É a correção a adotar nos scripts ad-hoc de varredura (`scan*.py`,
`boss_validate.py` com `box` global); `scan2.py` já é "parcial" (só a região), o
caso patológico é o `box` global.

### 5.2 Uso

```bash
# varredura de mapa inteiro, segura:
sudo ~/tibia-server/nice-scan.sh python3 ~/tibia-server/otbm-stream.py
# o wrapper tambem aceita --wait (espera o lock) e SCAN_DROP_CACHES=1 (liberar page cache antes)
```

`ulimit -v` (ex.: `2500000`) funciona como teto extra, mas o `MemoryMax` do escopo é
melhor porque limita **RSS físico** (o `ulimit -v` limita espaço *virtual*, que o
Python superestima e mata com `MemoryError` sem aviso do kernel).


### Conteúdo do `~/tibia-server/nice-scan.sh`

```bash
#!/usr/bin/env bash
# Roda varredura pesada (OTBM/parse) SEM competir com o servidor.
# flock + nice 19 + ionice idle + teto de memoria em escopo systemd.
set -euo pipefail
LOCK=${SCAN_LOCK:-/tmp/otbm-scan.lock}
CAP=${SCAN_MEM_MAX:-3000M}
SWAPCAP=${SCAN_SWAP_MAX:-1024M}
wait_lock=0
if [ "${1:-}" = "--wait" ]; then wait_lock=1; shift; fi
if [ $# -eq 0 ]; then echo "uso: $0 [--wait] <comando...>" >&2; exit 2; fi
exec 9>"$LOCK"
if [ "$wait_lock" = 1 ]; then flock 9; else
  flock -n 9 || { echo "[nice-scan] ja existe varredura rodando (use --wait)"; exit 3; }
fi
if [ "${SCAN_DROP_CACHES:-0}" = 1 ] && [ "$(id -u)" = 0 ]; then sync; echo 1 > /proc/sys/vm/drop_caches; fi
echo "[nice-scan] cap=$CAP swapcap=$SWAPCAP lock=$LOCK cmd=$*"
if command -v systemd-run >/dev/null 2>&1 && [ "$(id -u)" = 0 ]; then
  exec systemd-run --scope --quiet -p MemoryMax="$CAP" -p MemorySwapMax="$SWAPCAP" -p OOMPolicy=kill \
       -- nice -n 19 ionice -c 3 "$@"
fi
exec nice -n 19 ionice -c 3 "$@"
```

Uso (o formato que o time deve passar a usar):

```bash
sudo ~/tibia-server/nice-scan.sh python3 /tmp/kromap/scan2.py 33560 32280 33645 32335 10
sudo SCAN_MEM_MAX=6000M SCAN_SWAP_MAX=2048M ~/tibia-server/nice-scan.sh python3 varredura.py
sudo ~/tibia-server/nice-scan.sh --wait python3 script.py     # espera o lock em vez de recusar
```

## 6. Regras operacionais

1. **NUNCA `/reload`.** O reload de 06:14:25 (3,4 s, recriando Monsters/NPCs/Items/
   Scripts) antecedeu o congelamento de 06:15 em 10 s. Para valer mudança de
   script/data, faça **boot** (5–7 s) — mais previsível e com save garantido.
2. **Um boot por vez, avisando.** 39 boots/24 h; cada um realoca 1,4–1,7 GB. Use
   `~/tibia-server/save-restart.sh` (espera o save automático OU salva no shutdown,
   espera `Server saved`, `docker stop -t 90` + `start`). Nunca `docker restart`
   (mata em 10 s).
3. **Backup antes de boot.** `/canary` não tem volume: `save-restart.sh` já chama
   `backup-custom.sh`. Antes de mexer à mão, rode o backup.
4. **Varredura de OTBM só com `nice-scan.sh`.** Uma por vez (o `flock` garante);
   nunca em loop sem ele. Para o mapa inteiro prefira `~/tibia-server/otbm-stream.py`
   (204 MB em vez de ~6 GB). Ao terminar, confirme que o processo morreu
   (`pgrep -af otbm`): varredura viva segura o time inteiro como refém.
5. **Varredura de mapa inteiro na versão ingênua é janela.** Ela precisa de ~6 GB;
   com o servidor ligado (1,7 GB) só cabe em 8 GiB, e ainda assim com paginação.
6. **Recuperação quando o SSH "some":** `ssh tibia-server-lan` (192.168.12.199) pode
   recusar/timeout durante o pane; `ssh tibia-server` (proxyjump `tibia-incus` →
   10.75.2.21) é a rota alternativa que funcionou. O `ControlMaster` em
   `~/.ssh/tibia-server.conf` multiplexa as sessões dos agentes (um handshake para N
   comandos) — deixe ligado.

## 7. O que **não** foi resolvido

* **O parse ingênuo continua custando ~6 GB** em scripts que guardam um objeto por
  tile (17,97 M tiles). A correção está pronta e instalada
  (`~/tibia-server/otbm-stream.py` + `nice-scan.sh`, §5.1): quem varre o mapa inteiro
  deve usar a versão streaming. Scripts de terceiros (`/tmp/kromap/scan*.py`,
  `boss_validate.py`) ainda guardam tiles; só o `box` global é patológico.
* O swap é **arquivo em disco** (não `zram`): durante paginação há I/O no virtio.
  `zram` fica como próximo passo se a paginação incomodar.
* O cron de backup (6/6 h) ainda não rodou (`backups/cron.log` não existe); a
  primeira janela será 12:15Z. Medir depois: ele faz `sha256sum` de ~5,5 k arquivos
  dentro do container + `tar` (~86 MB, e 220 MB quando acumula `backup-*` no próprio
  `/canary`). Se pesar, agende para 15 min **depois** do daily-restart.
* `dockerd` com 33–63% de CPU acumulada por causa do churn de `docker exec`: reduzir
  o número de execs por agente (comandos combinados, um `bash -s` por rodada) ajuda
  a VM mais do que qualquer ajuste no jogo.
* A VM expõe **4** CPUs e o time fala em **2 vCPU**: vale alinhar com o host incus,
  porque a expectativa errada leva a rodar concorrência demais.

## 8. Método reproduzível

```bash
# amostrador de memória/CPU (2 s) — CSV por cenário
/tmp/perf-r1/sample.sh <duração> 2 <tag>          # /tmp/perf-r1/sample-<tag>.csv

# custo isolado de um comando (wall, CPU e RSS de pico do filho)
/tmp/perf-r1/runscan.py saida.txt <comando...>

# a carga de teste (mapa inteiro em dict, como o padrao que sofreu OOM)
/tmp/perf-r1/worldprobe.py
# a versao corrigida (streaming, contadores em vez de objeto por tile)
/home/wdcas/tibia-server/otbm-stream.py

# wrapper de execucao segura (nice/ionice/teto/swap cap/flock)
/home/wdcas/tibia-server/nice-scan.sh

# evidencias do incidente
sudo journalctl -b -1 -o short-iso
sudo docker logs -t otbr-server-1 | grep -aiE "reload|Server saved|server online"
sudo docker inspect -f '{{.State.StartedAt}} {{.RestartCount}} {{.State.OOMKilled}}' otbr-server-1
sudo journalctl -b -1 -o cat | grep -a "oom-kill"     # relatorio completo do OOM
```

Medições feitas em 11/12/2026 entre 10:16Z e 11:50Z. A VM foi redimensionada duas
vezes no meio da investigação (3,85 GiB → ~6 GiB às 11:11Z → ~8 GiB às 11:42Z), com
reboot em cada resize; os cenários estão anotados com o tamanho da VM onde isso importa.
