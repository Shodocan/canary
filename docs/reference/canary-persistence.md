# Persistência do `/canary`: bind-mount do host e prova do recreate

Última revisão: 2026-12-11 (UTC). Escopo: servidor OpenTibiaBR Canary da VM
`tibia-server`, container `otbr-server-1`, compose
`~/tibia-server/canary/docker/docker-compose.yml`.

Este documento fecha a pendência estrutural: **o datapack `/canary` vivia na
camada gravável do container, sem volume**. `docker rm` /
`docker compose up --force-recreate` devolvia o `/canary` da imagem — mapa de
184 MB, `config.lua`, todos os customs e todos os `/canary/backup-*` dos agentes
iam embora. Agora `/canary` (e o binário `/usr/bin/canary`) são **bind-mount de
diretórios do host**, então um recreate não perde nada.

Suporte: `~/tibia-server/backup-custom.sh` + `restore-custom.sh`
(`docs/reference/server-backup.md`) continuam sendo a cópia **fora do container**
e a rede de segurança; este documento cobre o passo que torna o recreate seguro
sem depender de alguém lembrar.

---

## 1. Estado antes (o defeito)

Único mount do container — o banco tem volume, o datapack não:

```
$ sudo -n docker inspect -f '{{json .Mounts}}' otbr-server-1
[{"Type":"volume","Name":"otbr_server-data","Source":"/var/lib/docker/volumes/otbr_server-data/_data",
  "Destination":"/data","Driver":"local","Mode":"rw","RW":true,"Propagation":""}]
```

`/canary` é conteúdo da imagem (`ghcr.io/opentibiabr/canary:latest`), entrypoint
`/canary/start.sh`, `WorkDir=/canary`.

### 1.1 Evidência do dano (medida, não inferida)

Container descartável da MESMA imagem, sem bind-mount — é exatamente o que um
recreate devolvia (2026-12-11 12:2x UTC):

| grandeza | `/canary` vivo | `/canary` da imagem (recreate) |
| --- | --- | --- |
| arquivos | **18354** | **5548** |
| `config.lua` (md5) | `21940b5123d0b418d503f64a36abfc8a` | `bcb92561403c5be2e79a182e9fab267d` |
| `data-otservbr-global/world/otservbr.otbm` (184 776 037 B) | presente | **ausente** (o `start.sh` baixaria da URL) |
| `data-otservbr-global/scripts/quests/quest_aids_compat.lua` | presente | **ausente** |
| `data-otservbr-global/scripts/actions/other/hunt_check.lua` | presente | **ausente** |
| `/canary/backup-*` (backups pontuais dos agentes) | **74 dirs** | **0** |
| `/usr/bin/canary` | binário custom dos agentes | binário da imagem |

Comando reproduzível:

```sh
sudo -n docker run --rm --entrypoint sh ghcr.io/opentibiabr/canary:latest -c \
  'find /canary -type f | wc -l; md5sum /canary/config.lua; ls -d /canary/backup-* 2>/dev/null | wc -l'
```

`/usr/bin/canary` é o caso gêmeo: os agentes deployam builds C++ nele
(`docs/reference/systems-audit.md`), e ele também é camada de imagem — um
recreate o revertia para o binário upstream, quebrando os bindings Lua
(`marketCreateOffer`, harnesses do sys32, etc.).

## 2. Decisão: bind-mount (opção b)

As três opções do aceite, com o dado que decidiu:

| opção | como | por que não / por que sim |
| --- | --- | --- |
| (a) hook que restaura do último backup no boot | `entrypoint` wrapper + carimbo do digest | **Não**: o recreate passa a ser seguro só se o backup estiver FRESCO. Um recreate com backup de 2 h faz *rollback silencioso* e mata o WIP dos ~6 agentes ativos. Exigiria também um timer de backup para não depender de lembrar (2 mecanismos). |
| (b) **bind-mount do `/canary` (+ `/usr/bin/canary`) para o host** | `volumes:` no compose | **Sim**: seguro por construção, independente de backup fresco. Custo medido: 3,1 GB e **10,7 s** de cópia; VM com **23 GB livres** em `/`. |
| (c) systemd oneshot/path | unit na VM | Não: a VM já é dirigida por `docker compose`; um unit (ou um `.path`) ficaria cego para `docker rm`/`up` feitos à mão e para `--force-recreate`. Overlap com (a) sem ganho. |

O risco apontado no aceite ("o container tem custom no `/canary` que seria
substituído") é real e foi tratado por **semeadura antes do recreate** (§4) e
verificado por digest (§4.1). O `cache/` vai junto e é regenerável.

Nomeados: o mecanismo é **um** (bind-mount); ele é aplicado aos dois caminhos que
viviam na camada gravável do container (`/canary` e `/usr/bin/canary`).

## 3. Implementação (compose)

`~/tibia-server/canary/docker/docker-compose.yml`, serviço `server`:

```yaml
    volumes:
      - 'server-data:/data'
      # Estado autoral que vivia na CAMADA GRAVAVEL do container (sem volume):
      # /canary (config.lua, datapack, customs, backup-* dos agentes) e
      # /usr/bin/canary (binario custom deployado pelos agentes). Com o
      # bind-mount, um recreate NAO apaga nada. Seed, prova e rollback em
      # docs/reference/canary-persistence.md.
      - '/home/wdcas/tibia-server/canary-live:/canary'
      - '/home/wdcas/tibia-server/runtime/bin/canary:/usr/bin/canary'
```

| path no host | path no container | conteúdo |
| --- | --- | --- |
| `~/tibia-server/canary-live/` | `/canary` | árvore viva: `config.lua`, `data/**`, `data-otservbr-global/**` (mapa), `sql/**`, `start.sh`, `backup-*/**` |
| `~/tibia-server/runtime/bin/canary` | `/usr/bin/canary` | binário custom (arquivo, não diretório) |

Validação do compose antes de aplicar: `docker compose config` (§6.2).

> A montagem de **arquivo** exige que o arquivo exista antes do `up`; se não
> existir, o Docker cria um **diretório** no lugar e o entrypoint falha.

## 4. Semeadura (o passo que não pode ser esquecido)

O script **`~/tibia-server/sync-canary-live.sh`** (cópia versionada em
`docs/reference/server-backup/`) faz exatamente isto, é idempotente — inclusive
apaga no host o que não existe mais no container — e ainda **confere** o
resultado (contagem de arquivos, digest da árvore, sha256 do binário, md5 dos
arquivos-chave), falhando se divergir:

```sh
~/tibia-server/sync-canary-live.sh           # espelha e confere (~25 s)
~/tibia-server/sync-canary-live.sh --check   # só confere, não escreve
```

O equivalente manual, com o container ainda rodando (somente leitura):

```sh
sudo -n docker exec otbr-server-1 tar -C /canary -cf - . \
  | sudo -n tar -C /home/wdcas/tibia-server/canary-live -xpf -
sudo -n docker cp otbr-server-1:/usr/bin/canary /home/wdcas/tibia-server/runtime/bin/canary
sudo -n chmod 755 /home/wdcas/tibia-server/runtime/bin/canary
```

O `tar` roda como root nos dois lados: `ubuntu` (uid 1000) dentro do container
mapeia para `wdcas` (uid 1000) no host, e o root do container (que é quem executa
o `start.sh` e o `canary`) escreve sem problema.

### 4.1 Prova da fidelidade do espelho

```sh
# container
sudo -n docker exec otbr-server-1 sh -c 'cd /canary && find . -path ./cache -prune -o -type f -name "*.lua" -print0 | xargs -0 md5sum | LC_ALL=C sort | md5sum; find . -type f | wc -l'
# host
sudo -n sh -c 'cd /home/wdcas/tibia-server/canary-live && find . -path ./cache -prune -o -type f -name "*.lua" -print0 | xargs -0 md5sum | LC_ALL=C sort | md5sum; find . -type f | wc -l'
```

Resultado medido: **18354 arquivos dos dois lados** e o agregado md5 de todos os
`*.lua` (exceto `cache/`) idêntico. `LC_ALL=C` é obrigatório — sem ele o `sort`
do container (POSIX) e o do host (UTF-8) ordenam diferente e o digest diverge sem
haver diferença de conteúdo.

## 5. Prova do mecanismo (container de teste, sem tocar produção)

Container descartável com **os mesmos dois mounts**, sem publicar portas:

```sh
sudo -n docker run --rm \
  -v /home/wdcas/tibia-server/canary-live:/canary \
  -v /home/wdcas/tibia-server/runtime/bin/canary:/usr/bin/canary \
  --entrypoint sh ghcr.io/opentibiabr/canary:latest -c '
    command -v canary; sha256sum /usr/bin/canary; ldd /usr/bin/canary | grep -c "not found"
    find /canary -type f | wc -l; md5sum /canary/config.lua
    stat -c %s /canary/data-otservbr-global/world/otservbr.otbm
    ls -d /canary/backup-* | wc -l; test -x /canary/start.sh && echo start.sh-ok
    echo container-write > /canary/.probe-ctr'
```

Medido: `canary` resolve em `/usr/bin/canary`, `ldd` sem libs faltando, **18354
arquivos**, `config.lua` com o md5 VIVO, mapa com 184 776 037 B, **74** dirs
`backup-*`, `start.sh` executável, e a escrita do container apareceu no host
(`~/.probe-ctr`) — o bind é read-write de verdade.

## 6. Prova do recreate real (janela combinada)

### 6.1 Antes (baseline, container vivo)

```
36e2f41ee5e7ead3f78e2ecc67662a26   digest da árvore (`find . -type f`, exceto cache/)
18354                              arquivos
74                                 dirs backup-*
21940b5123d0b418d503f64a36abfc8a   config.lua
7e4bc9551f905061593d3a63f54713c8   data-otservbr-global/world/otservbr.otbm
b67d306f0cdbc99ddcfdb739e7439d20   .../scripts/actions/other/hunt_teleporter.lua
42f82d2ea257df8ace6e77845f5e5e63   .../scripts/quests/quest_aids_compat.lua
f3f39be8472d1a5089b96216d4882893   .../world/otservbr-monster.xml
bc0a0b418f788ec233aa367d09eb0b33   start.sh
```

Digest de árvore — é o que o `sync-canary-live.sh` usa para conferir os dois
lados (`! -type d` inclui symlinks; na janela o valor era
`3f8476d2f2016f2bea6ac8c8a60321d9` do lado do container e igual do lado do host):

```sh
sudo -n docker exec otbr-server-1 sh -c 'cd /canary && find . ! -type d -print0 | LC_ALL=C sort -z | xargs -0 md5sum 2>/dev/null | LC_ALL=C sort | md5sum'
```

### 6.2 Recriação

```sh
cd ~/tibia-server/canary/docker
sudo -n docker compose config >/dev/null          # valida o YAML
sudo -n docker compose up -d --force-recreate server
sudo -n docker logs --tail 50 otbr-server-1
```

A recriação só recria o serviço `server`; `db`, `myaac` e `login-server` ficam.

### 6.3 Depois

Ver os números na §8 (registro de execução). Critério de aceite: os md5 dos
arquivos-chave da §6.1 **idênticos** e a contagem de arquivos ≥ baseline; o
`/canary` do container tem de ser o MESMO inode do diretório do host:

```sh
sudo -n docker exec otbr-server-1 findmnt -no SOURCE,FSTYPE /canary   # bind do host
sudo -n docker exec otbr-server-1 stat -c %d:%i /canary/config.lua
sudo -n stat -c %d:%i /home/wdcas/tibia-server/canary-live/config.lua # mesmo dev:ino
```

## 7. Recuperação passo a passo

### 7.1 O `/canary` foi apagado / o host dir ficou vazio

O Docker **recria o diretório do host vazio** se ele não existir — o container
sobe com `/canary` sem datapack (e o `start.sh` baixa o mapa upstream). Restaure
o backup mais recente; o `restore-custom.sh` escreve pelo container, ou seja,
direto no host:

```sh
ls -t ~/tibia-server/backups/custom-*.tar.gz | head -1
~/tibia-server/restore-custom.sh "$(ls -t ~/tibia-server/backups/custom-*.tar.gz | head -1)" --backup-first
~/tibia-server/save-restart.sh --now      # os .lua/config só valem no próximo boot
```

### 7.2 Recreate SEM o bind-mount (voltar ao compose original)

1. `~/tibia-server/backup-custom.sh --label pre-revert` (obrigatório: é o que
   preserva o estado atual).
2. Salvar o binário: `sudo -n docker cp otbr-server-1:/usr/bin/canary ~/tibia-server/runtime/canary.manual-$(date -u +%Y%m%dT%H%M%SZ)`.
3. Editar `~/tibia-server/canary/docker/docker-compose.yml` e remover as duas
   linhas do `volumes:` do serviço `server` (a cópia exata do arquivo anterior a
   esta mudança é `~/tibia-server/canary/docker/docker-compose.yml.bak-task53`).
4. `sudo -n docker compose up -d --force-recreate server` → o `/canary` volta a
   ser o da imagem.
5. Restaurar por cima: `~/tibia-server/restore-custom.sh <arquivo> --backup-first`
   e `sudo -n docker cp <canary salvo> otbr-server-1:/usr/bin/canary`.
6. `~/tibia-server/save-restart.sh --now` e conferir o log.

### 7.3 Imagem nova (`docker compose pull`)

Com o bind-mount, o conteúdo do host **vence** o da imagem para `/canary` e
`/usr/bin/canary`. Para adotar o datapack/binário de uma imagem nova é preciso
re-semear de propósito (senão o servidor continua com o datapack antigo, e um
binário novo com datapack velho pode divergir):

```sh
sudo -n docker run --rm -v /tmp/reseed:/out --entrypoint sh ghcr.io/opentibiabr/canary:latest -c 'tar -C /canary -cf - .' | tar -C /tmp/reseed -xf -
# revisar o que muda, depois copiar por cima do canary-live (sem apagar backup-*/ nem custom)
```

## 8. Registro de execução (2026-12-11)

Janela combinada com os 5 agentes ativos; **sem `/reload`**. Backup prévio
obrigatório: `backups/custom-20261211T121935Z-pre-bindmount.tar.gz` (7036
arquivos, sha256 `42141ee8ab1c42f5…`, verificado pelo próprio
`backup-custom.sh`). O `sync-canary-live.sh` rodou imediatamente antes do
recreate e terminou com `OK: 18357 arquivos, digest de arvore 3f8476d2…`.

### 8.1 Recriação

```
== BEFORE  id=18b2a03d37b7e87ad7206d03f26ddee33216b97207f92c7ed9d14b7b0950e46d
           created=2026-12-04T02:33:56Z started=2026-12-11T11:58:00Z
compose config OK
== RECREATE 2026-12-11T12:25:54Z
 Container otbr-server-1 Recreate / Recreated / Starting / Started
== AFTER   id=1e19f0d0bbb07e7f816836aa9a37f87af6406b3eeb29037c00f64a07adab7fb9
           created=2026-12-11T12:25:55Z started=2026-12-11T12:26:06Z
```

`db`, `myaac` e `login-server` **não** foram recriados (uptime 43 min logo após a
janela). Mounts do container depois:

```
bind   /home/wdcas/tibia-server/canary-live        -> /canary
volume /var/lib/docker/volumes/otbr_server-data/_data -> /data
bind   /home/wdcas/tibia-server/runtime/bin/canary -> /usr/bin/canary
```

### 8.2 Prova de que `/canary` é o diretório do host

```
$ sudo -n docker exec otbr-server-1 sh -c 'findmnt -no SOURCE,FSTYPE /canary'
/dev/sda2[/home/wdcas/tibia-server/canary-live] ext4
$ sudo -n docker exec otbr-server-1 sh -c 'stat -c %d:%i /canary/config.lua'
2050:2303343
$ sudo -n stat -c %d:%i /home/wdcas/tibia-server/canary-live/config.lua
2050:2303343
$ sudo -n docker exec otbr-server-1 sh -c 'stat -c %d:%i /usr/bin/canary'
2050:2321789          # == /home/wdcas/tibia-server/runtime/bin/canary
```

### 8.3 Nada foi perdido (md5 dos arquivos-chave e comparação com o backup)

| arquivo | md5 antes da janela | md5 depois | veredito |
| --- | --- | --- | --- |
| `config.lua` | `21940b5123d0b418d503f64a36abfc8a` | `21940b5123d0b418d503f64a36abfc8a` | idêntico |
| `data-otservbr-global/world/otservbr.otbm` (184 776 037 B) | `7e4bc9551f905061593d3a63f54713c8` | `7e4bc9551f905061593d3a63f54713c8` | idêntico |
| `.../scripts/actions/other/hunt_teleporter.lua` | `b67d306f0cdbc99ddcfdb739e7439d20` | `b67d306f0cdbc99ddcfdb739e7439d20` | idêntico |
| `.../world/otservbr-monster.xml` | `f3f39be8472d1a5089b96216d4882893` | `f3f39be8472d1a5089b96216d4882893` | idêntico |
| `start.sh` | `bc0a0b418f788ec233aa367d09eb0b33` | `bc0a0b418f788ec233aa367d09eb0b33` | idêntico |
| `.../scripts/actions/other/hunt_check.lua` | `cd2805877115d72010fd28d6f1181857` | `cd2805877115d72010fd28d6f1181857` | idêntico |
| `.../scripts/quests/quest_aids_compat.lua` | `42f82d2ea257df8ace6e77845f5e5e63` (baseline) → `95229ae9c1eafd06334a26bd2a8c0ca6` (deploy do task-52, ANTES da janela) | `95229ae9c1eafd06334a26bd2a8c0ca6` | preservado |
| `/usr/bin/canary` (sha256) | `427f3f1307ddf20fba5c592c5666e38c649c30468058ea344b6ea95c34e25017` | idem | preservado |
| dirs `/canary/backup-*` | 74 | 75 | preservados (o novo é o `backup-questcompat-r3-*`) |

Comparação independente contra o backup pré-janela, feita pelo
`restore-custom.sh --dry-run` (o mesmo verificador em cadeia do
`docs/reference/server-backup.md`) — **7036 arquivos verificados por sha256,
0 ausentes** e apenas 4 diferentes:

```
   ausentes no container (serao criados): 0
   diferentes (serao sobrescritos)      : 4
     M canary/data-otservbr-global/scripts/actions/other/hunt_check.lua
     M canary/data-otservbr-global/scripts/quests/dangerous_depth/actions_crude_lava_pump_achievements.lua
     M canary/data-otservbr-global/scripts/quests/others/actions_calassa_comb_door.lua
     M canary/data-otservbr-global/scripts/quests/quest_aids_compat.lua
```

Os 4 são exatamente os arquivos que os outros dois agentes editaram **depois** do
backup (task-41 e task-52) — nenhuma diferença órfã, nenhum arquivo perdido.

### 8.4 Boot

Online **37 s** depois do recreate (`[info] OpenTibiaBR Canary server online!`
em 12:26:11.866Z), sem erro de permissão no host dir. Os customs carregaram:

```
[info] [quest-aids-compat] 255 gatilho(s) de quest com action id restaurado; 0 falha(s).
[info] [Houses] aluguel conferido no boot em 11 ms
[info] Loaded all modules, server starting up...
[info] OpenTibiaBR Canary server online!
[info] Smoke Tester has logged in. (Protocol: 1525, Profile: current)
[info] Hunt Tester has logged in. (Protocol: 1525, Profile: current)
```

### 8.5 Re-verificação depois de um `stop`/`start` do próprio time

Minutos depois, o `house-rent-r1` (task-54) precisou de um `docker stop`/`start`
(não recreate) para setar estado de prova no DB com o container parado — o
SIGTERM do stop salvava por cima dos valores. Os binds seguiram ativos e, depois
do start, o `sync-canary-live.sh --check` passou de novo: 18365 arquivos, digest
`101d8bd3f77ea83f9aa02e6e680fc0e9`, binário `427f3f1307ddf20f…`, md5 dos
arquivos-chave inalterados. Ou seja, `restart` também não toca no estado.

## 9. O que NÃO está coberto

| item | situação |
| --- | --- |
| Banco de dados | **Coberto por volume** (`otbr_db-volume` → `/data`). Independente deste trabalho. Cada boot grava `mysqldump` em `/data/canary.sql`. |
| `/data` (volume `server-data`) | Sobrevive a recreate; guarda também `datapack-prestart-*.tar.gz` de agentes. |
| `cache/` | Vai no bind-mount, mas **não** entra no `backup-custom.sh` — é regenerável (bytecode Lua). |
| `core` (core dump ~1,6 GB) | Vai no bind-mount, **não** entra no backup. |
| Arquivos que agentes alterem FORA de `/canary` e de `/usr/bin/canary` | **Não coberto.** Ex.: libs em `/usr/lib` (hoje o `ldd` do binário não aponta faltantes), `/etc`, `/root`. |
| Recreate do container `db` | O volume sobrevive, mas o recreate do `db` é outro assunto (não testado aqui). |
| Falha de disco da VM | Host dir e volumes estão no MESMO `/dev/sda2`; não é uma segunda cópia. A proteção é o `backup-custom.sh` (tar.gz com manifesto sha256/md5) **mais** a cópia off-site com timer de pull e drill de restore de `docs/reference/offsite-backup.md` (task-55). |
| Attach/mount do host indisponível (ex.: NFS) | O bind aponta para um caminho local da VM; não há NFS envolvido. |
| `/reload` | Continua valendo a regra: usar `save-restart.sh`, não `/reload` (a VM tem pouca CPU e o `/reload` congela). |

## 10. Regra curta

> Depois deste trabalho, **recreate do `server` não perde nada**. Antes de mexer
> em `/canary` fora do container (ex.: editar o diretório do host), rode
> `~/tibia-server/backup-custom.sh`. Se algo parecer perdido, a ordem é:
> `backup-custom.sh` (se ainda der) → `restore-custom.sh <mais novo> --backup-first`
> → `save-restart.sh --now`.
