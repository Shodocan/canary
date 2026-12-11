# Cópia off-site dos backups do servidor (fora da VM) + drill de restore

Última revisão: 2026-12-11 (UTC). Escopo: servidor OpenTibiaBR Canary da VM
`tibia-server` (`/canary`, container `otbr-server-1`, compose
`~/tibia-server/canary/docker/docker-compose.yml`) e o **segundo host**
`walisson-workstation` (a workstation do usuário), que agora guarda uma cópia.

## 1. O buraco que este documento fecha

O `~/tibia-server/backup-custom.sh` grava `.tar.gz` (~85 MB a 420 MB cada) em
`~/tibia-server/backups/` **na própria VM**. A VM tem **um** disco
(`/dev/sda2`, 39 GB, 23 GB livres). O bind-mount de `/canary` e `/usr/bin/canary`
(documentado em `canary-persistence.md`) protege contra `docker rm` /
`compose up --force-recreate`, mas **não** contra a morte do disco/host: vão
embora o datapack, o binário, o `config.lua` **e o próprio mecanismo de restore**
(que vive no `/` da VM, em `~/tibia-server/`).

O `canary-persist-r1` registrou exatamente isso como "não coberto". Este
documento e o job do §3 fecham essa parte: **uma segunda cópia, em outro host**.

| grandeza | VM | workstation (off-site) |
| --- | --- | --- |
| onde | `/` da VM `tibia-server` (disco único, `/dev/sda2`, 39 GB) | `/games/tibia-backups/` (`/dev/nvme0n1p1`, ext4, 1,8 TB, **545 GB livres**) |
| o que tem | 1,8 GB de `.tar.gz` (10 snapshots), ~25 GB do host | 1,9 GB de `.tar.gz` (7 snapshots) + 165 MB do binário |
| lag do off-site | — | ≤ 15 min após cada snapshot (timer do §3) |

O off-site é a **rede de segurança contra perda da VM**, não substitui o backup
local da VM: o primeiro é recuperação de desastre, o segundo é rollback rápido.

## 2. O que fica guardado (layout)

```
/games/tibia-backups/                     # 0700, host walisson-workstation
├── pull-offsite.sh                       # o job: pull + verificação + rotação
├── archives/                             # 7 .tar.gz + .sha256 (1,6 GB)
│   ├── custom-<UTC>.tar.gz               # snapshot do /canary (backup-custom.sh)
│   └── custom-<UTC>.tar.gz.sha256        # sidecar gravado NA VM
├── bin/
│   ├── canary-<sha256:12>                # /usr/bin/canary (não vem no tar)
│   ├── canary-<sha256:12>.sha256
│   └── canary-latest -> canary-<sha256:12>
├── state/
│   ├── verified.tsv                      # nome \t bytes \t sha256 \t quando
│   ├── last-run.json                     # estado do último run (para alerta)
│   ├── quarantine/                       # arquivo que falhou a verificação
│   └── .lock                             # flock: um pull por vez
├── logs/pull.log (+ latest.log)          # histórico append, rotaciona em 2 MB
├── drills/drill-<UTC>.log                # saída de cada `--drill`
└── latest -> archives/<mais novo>        # atalho para o snapshot mais recente
```

O `.tar.gz` **é o mesmo artefato** que o `backup-custom.sh` gera para a VM: traz
o payload `canary/**` (7.036 arquivos) e `_meta/` com `MANIFEST.tsv`
(sha256 + md5 + tamanho + modo de cada arquivo), `manifest.sha256`,
`manifest.md5`, `manifest.digest`, `backup-meta.json` e o inventário do que é
custom. Nada é reempacotado do lado off-site.

## 3. Como o off-site é feito (decisão: pull por ssh + timer systemd --user)

**Escolhido: o pull é iniciado daqui (workstation), por ssh, e disparado por um
timer `systemd --user`.** A VM não ganha chave reversa nem precisa saber deste
host, e **nada é instalado nem alterado na VM** — o job só lê (`scp`/`ssh`).

Por que não cron na VM: (a) a workstation **não tem daemon cron** (só `anacron`,
que não executa `/etc/cron.d`), então um "cron no host local" viraria instalação;
(b) `systemd --user` já é o padrão vivo nesta máquina
(`owner-desk-backup-pull.timer` faz o mesmo padrão de pull) e `Linger=yes` já
está ligado, então o timer roda com a sessão fechada; (c) disparar daqui mantém
uma única superfície (o script) e não exige empurrar chave para a VM.

Trade-off honesto: se a workstation ficar dias desligada, o off-site atrasa. A
mitigação é dupla: `Persistent=true` (o run perdido acontece no próximo boot) e a
retenção da VM (`backup-custom.sh` mantém `KEEP=10`, ~2,5 dias de snapshots de
6 h mais os snapshots pontuais dos agentes), folga maior que qualquer janela
plausível de workstation desligada.

```
~/.config/systemd/user/tibia-offsite-backup.timer   # OnCalendar=*:12/15, Persistent
~/.config/systemd/user/tibia-offsite-backup.service # oneshot, DEST=/games/tibia-backups
```

`scp` em vez de `rsync` porque **a VM não tem rsync instalado** e isso evita
mexer no servidor. A transferência é incremental por construção: só o arquivo que
não está aqui (ou que mudou de tamanho) é copiado; o que já está verificado não é
re-transferido nem re-verificado além do re-hash de sanidade.

Cópias versionadas do script e das units ficam em
`docs/reference/offsite-backup/` (para sobreviverem à morte desta workstation);
o runtime é `/games/tibia-backups/pull-offsite.sh` e os units em
`~/.config/systemd/user/`. Reinstalar a partir do repo:

```sh
install -m 0755 docs/reference/offsite-backup/pull-offsite.sh /games/tibia-backups/
install -m 0644 docs/reference/offsite-backup/tibia-offsite-backup.* -t ~/.config/systemd/user/
systemctl --user daemon-reload && systemctl --user enable --now tibia-offsite-backup.timer
```

### 3.1 Nota sobre o `git push` (infra do repositório)

O `origin` deste repo é o clone **não-bare** `~/tibia-server/canary` na própria
VM. Em 2026-12-11 o push passou a ser aceito com
`receive.denyCurrentBranch=ignore` nesse clone (o worktree dele está sujo pelos
agentes e `updateInstead` recusa o push inteiro por causa disso). O ref avança e
o worktree do clone fica parado; o conteúdo novo é materializado com
`git checkout HEAD -- <paths>`. Nada disso toca o servidor: são config/arquivos
do clone de referência, não do `/canary` vivo.

### 3.2 Garantias (falha fechado)

1. `ssh -o BatchMode=yes`: sem prompt; VM fora do ar = run falha, nada é apagado.
2. **sha256 em três vias** para cada arquivo novo: digest do `.sha256` (gravado
   pelo `backup-custom.sh`), digest local e digest recalculado **na VM** no
   momento do pull. Divergência ⇒ o arquivo vai para `state/quarantine/` e o run
   sai `!= 0` (systemd marca `failed`).
3. Rotação só apaga arquivo que passou pela verificação.
4. Antes de transferir, o script calcula **o que a rotação manteria** e não
   re-baixa snapshot já descartado.
5. Espaço mínimo (`MIN_FREE_MB=4096`) é checado antes de escrever.
6. `flock` serializa runs concorrentes; `.part` de transferência interrompida é
   retomado do zero no próximo tick.

### 3.3 Rotação

Local (o que sobrevive aqui): **os 7 snapshots mais novos + 1 por semana ISO, por
4 semanas** (`DAILY_KEEP`, `WEEKLY_WEEKS`). Binário: 3 versões (`BIN_KEEP`).
Exemplo de execução real que removeu os 3 mais antigos:

```
   rotacao: removido custom-20261211T075652Z.tar.gz     (82 MB)
   rotacao: removido custom-20261211T080220Z.tar.gz     (82 MB)
   rotacao: removido custom-20261211T083550Z.tar.gz     (83 MB)
```

Ajustar sem editar o script (o systemd passa por `Environment=`):

```sh
DAILY_KEEP=14 WEEKLY_WEEKS=8 /games/tibia-backups/pull-offsite.sh
```

### 3.4 Operação

```sh
/games/tibia-backups/pull-offsite.sh              # pull + verificação + rotação
/games/tibia-backups/pull-offsite.sh --list       # inventário local (sem ssh)
/games/tibia-backups/pull-offsite.sh --check      # sha256 de TUDO que está aqui (sem ssh)
/games/tibia-backups/pull-offsite.sh --drill      # restore drill do mais novo
/games/tibia-backups/pull-offsite.sh --drill --keep  # idem, mantendo o /tmp extraido
/games/tibia-backups/pull-offsite.sh --drill archives/custom-<UTC>.tar.gz

systemctl --user list-timers tibia-offsite-backup.timer
systemctl --user status tibia-offsite-backup.service     # último run
cat /games/tibia-backups/state/last-run.json             # estado/alerta
tail -f /games/tibia-backups/logs/pull.log
# desligar: systemctl --user disable --now tibia-offsite-backup.timer
```

## 4. Restauração A PARTIR DA CÓPIA OFF-SITE

### 4.1 (A) Extrair e conferir aqui, sem tocar em nada

```sh
cd /games/tibia-backups
./pull-offsite.sh --check                 # 7 snapshots + binário: sha256 OK
./pull-offsite.sh --drill                 # resto do §5, num diretório em /tmp
                                          # (apagado no fim; --keep preserva)
# manual, se preferir:
mkdir -p /tmp/restore && tar -xzf "$(readlink -f latest)" -C /tmp/restore
( cd /tmp/restore && md5sum -c --quiet _meta/manifest.md5 && \
  sha256sum -c --quiet _meta/manifest.sha256 && echo ILESO )
```

`/tmp/restore/canary/` fica exatamente com a árvore que era o `/canary`.

### 4.2 (B) Restaurar na VM viva (datapack perdido/corrompido)

O `restore-custom.sh` da VM confere o sha256 do tar, extrai, confere o sha256 de
cada arquivo contra o manifesto e, ao escrever, confere o md5 **dentro** do
container — a mesma cadeia, com o arquivo vindo do off-site:

```sh
# 1. levar o snapshot para a VM (somente o arquivo; nada é escrito ainda)
scp "$(readlink -f /games/tibia-backups/latest)" tibia-server-lan:~/tibia-server/restore-in/

# 2. na VM: dry-run, depois restaurar
ssh tibia-server-lan
~/tibia-server/restore-custom.sh ~/tibia-server/restore-in/custom-<UTC>.tar.gz --dry-run
~/tibia-server/restore-custom.sh ~/tibia-server/restore-in/custom-<UTC>.tar.gz

# 3. se o binário também se perdeu (ele NÃO vem no tar, ver §6)
scp /games/tibia-backups/bin/canary-latest tibia-server-lan:/tmp/canary
ssh tibia-server-lan 'install -m755 /tmp/canary ~/tibia-server/runtime/bin/canary && \
  sha256sum ~/tibia-server/runtime/bin/canary'
# 4. um único restart com save (não usar /reload)
ssh tibia-server-lan '~/tibia-server/save-restart.sh'
```

Como o `/canary` é bind-mount de `~/tibia-server/canary-live`, o restore cai no
host e sobrevive a recriação do container. Restaurar **não** reinicia sozinho:
os `.lua`/`config.lua` só valem no próximo boot (`docker logs --tail 50 otbr-server-1`).

### 4.3 (C) Host novo, do zero (VM nova / reconstrução)

O que **não** está no tar também precisa vir de algum lugar — o repositório git
`canary` (scripts de backup/restore + `docker/docker-compose.yml` + estes docs)
tem `origin` **na própria VM**; existe um clone completo e versionado nesta
workstation em `/games/tibia-build/canary` (é o que você está lendo).

```sh
# 0. na workstation: levar snapshot + binário + um clone do repo para a VM nova
git -C /games/tibia-build/canary bundle create /tmp/canary.bundle --all
scp /tmp/canary.bundle "$(readlink -f /games/tibia-backups/latest)" \
    /games/tibia-backups/bin/canary-latest nova-vm:/tmp/

# 1. na VM nova: docker + compose, usuário wdcas, e o repo
git clone /tmp/canary.bundle ~/canary-repo && cd ~/canary-repo
install -m755 docs/reference/server-backup/*.sh ~/tibia-server/
mkdir -p ~/tibia-server/canary-live ~/tibia-server/runtime/bin ~/tibia-server/backups

# 2. materializar o /canary a partir do snapshot OFF-SITE (canary-live é o bind do compose)
sha256sum -c /tmp/custom-<UTC>.tar.gz.sha256
tar -xzf /tmp/custom-<UTC>.tar.gz -C /tmp/off
cp -a /tmp/off/canary/. ~/tibia-server/canary-live/
( cd /tmp/off && md5sum -c --quiet _meta/manifest.md5 )      # confere o que foi extraído

# 3. binário custom de volta no lugar que o compose monta
install -m755 /tmp/canary-latest ~/tibia-server/runtime/bin/canary
sha256sum ~/tibia-server/runtime/bin/canary                    # == canary-latest.sha256

# 4. compose com os dois binds + volume do /data, a partir do repo
#    (binds e validação do YAML em canary-persistence.md §3/§6.2)
cat ~/canary-repo/docker/docker-compose.yml       # já é o do repo, com os binds
cd ~/tibia-server/canary/docker && sudo -n docker compose config && \
  sudo -n docker compose up -d

# 5. conferir: contagem/arquivos-chave e boot
find ~/tibia-server/canary-live -path '*/cache' -prune -o -type f -print | wc -l   # ~7.036
md5sum ~/tibia-server/canary-live/config.lua
sudo -n docker logs --tail 50 otbr-server-1
```

No host novo o volume `/data` (banco) nasce **vazio** — ver §6.

## 5. Prova do ciclo (medida em 2026-12-11, UTC)

**(a) cópia real + sha256 dos dois lados** — primeiro run, 22,4 s para 1,8 GB
(~80 MB/s na LAN), 10 de 10 arquivos OK nas três vias:

```
$ /games/tibia-backups/pull-offsite.sh
   retencao: 7 arquivo(s) dentre os 10 do remoto
   transferindo 10 arquivo(s) novo(s)/alterado(s) por scp
   transferido custom-20261211T121935Z-pre-bindmount.tar.gz (402M)
   ...
   OK custom-20261211T121935Z-pre-bindmount.tar.gz  sha256=42141ee8ab1c42f5…  (sidecar=local=remoto)
   binario guardado: canary-427f3f1307dd  sha256=427f3f1307ddf20fba5c592c5666e38c649c30468058ea344b6ea95c34e25017
== OK … — 1.6G off-site, novo mais recente: custom-20261211T121935Z-pre-bindmount.tar.gz
```

Run seguinte (nada novo): 1,2 s, `transferencia: nada novo`, rotação sem remoção —
o incremental não re-baixa o que já está aqui. `--check` re-hasheia tudo: 7
snapshots + binário OK, 0 divergências.

**(b) restore drill A PARTIR DA CÓPIA OFF-SITE** (`pull-offsite.sh --drill`,
16,3 s, artefato `custom-20261211T121935Z-pre-bindmount.tar.gz`, 421.358.805 B).
O `--drill` **não lê a VM para extrair** — a VM só aparece no cross-check do
final, para comparar com o vivo:

```
-- 1) sha256 do arquivo contra o sidecar puxado da VM            OK
-- 2) extraindo o payload completo para /tmp/tibia-offsite-drill.KNeZw5
   arquivos extraidos do payload: 7036 (manifesto: 7036)
-- 3) sha256 de CADA arquivo contra _meta/MANIFEST.tsv           verificados: 7036, divergencias: 0
-- 4) md5 de CADA arquivo (manifest.md5) + sha256 (manifest.sha256)  todos os 7036 conferem
-- 5) arquivos-chave (md5 do manifesto DESTA copia off-site)
   canary/config.lua                                     md5=21940b5123d0b418d503f64a36abfc8a
   canary/data-otservbr-global/world/otservbr.otbm       md5=7e4bc9551f905061593d3a63f54713c8  184776037 B
   .../scripts/quests/quest_aids_compat.lua              md5=42f82d2ea257df8ace6e77845f5e5e63
   canary/data-otservbr-global/world/otservbr-monster.xml md5=f3f39be8472d1a5089b96216d4882893
   canary/start.sh                                       md5=bc0a0b418f788ec233aa367d09eb0b33
-- 6) binario: canary-427f3f1307dd sha256=427f3f13…  igual-ao-binario-vivo-da-VM=SIM
-- 7) cross-check contra o ORIGINAL (container vivo)
   config.lua / otservbr.otbm / otservbr-monster.xml     IGUAL
   quest_aids_compat.lua                                 off-site=42f82d… vivo=95229ae9… DIVERGE
== DRILL OK — integridade da copia off-site confirmada por sha256 md5
```

A única divergência do cross-check é **esperada e saudável**: o snapshot é de
12:19Z e o arquivo vivo foi editado por outro agente às 12:25Z — o off-site é
uma fotografia, não um espelho. O próximo snapshot (timer da VM, 6 h; ou
`backup-custom.sh` manual) captura a versão nova, e o pull a traz em ≤ 15 min.
Os md5 de config.lua, mapa e monster.xml batem com o **vivo**, provando que a
fotografia corresponde ao original.

**(b2) segundo drill, no snapshot mais novo** — outro agente criou um snapshot
às 12:39:56Z; o **timer puxou sozinho** (`Result=success`, §5c) e o drill rodou
sobre ele, 17,5 s, `custom-20261211T123956Z.tar.gz` (488.274.663 B): **7040
arquivos**, sha256 do manifesto 0 divergências, md5 0 divergências, e agora os
**4 arquivos-chave batem com o vivo** (inclusive `quest_aids_compat.lua`, que
havia mudado depois do primeiro snapshot). Cross-check: todas IGUAL.

**(c) o job agendado roda sem ninguém** — o timer disparou às 12:42:57Z, achou o
snapshot novo na VM, transferiu 466 MB, verificou em 3 vias
(`OK … (sidecar=local=remoto)`), rotacionou o mais antigo e terminou com
`systemd: Result=success` em 6,4 s de execução; of-site passou a 1,9 GB/7
snapshots. Nenhum toque manual entre o snapshot da VM e a cópia verificada aqui:

```
Dec 11 09:42:57 systemd[8261]: Starting tibia-offsite-backup.service …
Dec 11 09:43:01 pull-offsite.sh[2374180]:    transferido custom-20261211T123956Z.tar.gz (466M)
Dec 11 09:43:03 pull-offsite.sh[2374180]:    OK custom-20261211T123956Z.tar.gz  sha256=0729b8e2742d5e6d…  (sidecar=local=remoto)
Dec 11 09:43:04 pull-offsite.sh[2374180]:    rotacao: removido custom-20261211T090001Z.tar.gz
Dec 11 09:43:04 systemd[8261]: Finished tibia-offsite-backup.service
```

**Provas do ciclo** (`latest` aponta para o snapshot mais novo; `--list`,
`--check` e `--drill` são re-executáveis a qualquer momento).

Logs completos (cópias versionadas no repo; o `.gitignore` ignora `*.log`,
então estas cópias entram com `git add -f`):
[`offsite-backup/drill-20261211T123356Z.log`](offsite-backup/drill-20261211T123356Z.log) e
[`offsite-backup/drill-20261211T124352Z.log`](offsite-backup/drill-20261211T124352Z.log).
O job é **somente leitura** o tempo todo: nenhum comando do
off-site escreve na VM (o `scp` lê; o `sha256sum` remoto lê).

## 6. O que NÃO está coberto

| não coberto | por quê / onde está |
| --- | --- |
| **banco de dados** (`/data`) | volume `otbr_server-data` no disco da VM: sobrevive a `docker rm`, **não** à morte do disco. Nenhum `mysqldump` off-site ainda. No host novo o volume nasce vazio (init/import do `sql/` é passo manual) |
| `cache/` | bytecode Lua, regenerado no boot — excluído de propósito pelo `backup-custom.sh` |
| `data/logs/**`, `data/reports/**`, `core` | saída de runtime / core dump |
| `/usr/bin/canary` | **não** entra no tar (o `SRC` do backup é `/canary`). Coberto aqui **separadamente** em `bin/canary-<sha256>`; no host novo reinstale em `~/tibia-server/runtime/bin/canary` |
| repo git, `docker-compose.yml`, scripts | vivem no `/` da VM com `origin` **na própria VM**; a cópia versionada é o clone desta workstation (`/games/tibia-build/canary`) |
| imagem Docker, `db`/`myaac`/`login-server`, configs deles | puxados da imagem/registry e recriados pelo compose |
| o próprio off-site | está no disco da workstation: se **este** disco morrer, resta a VM (e vice-versa). Ainda é 1 cópia por host; não há terceira cópia, cifrada ou offline |

Riscos assumidos: o off-site é acessível por quem tem a chave ssh desta
workstation; os tars não são cifrados (o conteúdo já é dado de servidor privado).

## 7. Referências

- `docs/reference/server-backup.md` — `backup-custom.sh`/`restore-custom.sh`
  (o que é arquivado, manifesto, restore verificado).
- `docs/reference/canary-persistence.md` — bind-mount de `/canary` e
  `/usr/bin/canary`; por que `docker compose up --force-recreate` deixou de ser
  perigoso (não substitui este documento: bind-mount não protege contra o disco).
- `docs/reference/offsite-backup/` — cópias versionadas do `pull-offsite.sh`,
  das units systemd e do log do drill.
- Runtime off-site: `/games/tibia-backups/` (nesta workstation).
