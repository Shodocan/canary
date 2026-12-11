# Cópia off-site dos backups do servidor (fora da VM) + drill de restore

Última revisão: 2026-12-11 (UTC). Escopo: servidor OpenTibiaBR Canary da VM
`tibia-server` (`/canary`, container `otbr-server-1`, compose
`~/tibia-server/canary/docker/docker-compose.yml`), **o banco MariaDB**
(container `otbr-db-1`, volume `otbr_db_volume`) e o **segundo host**
`walisson-workstation` (a workstation do usuário), que agora guarda uma cópia
do datapack **e do banco**.

Cobre duas metades que se completam: o **datapack** (`/canary`, §2-§3.4) e o
**banco** (`otbr-db-1`, §3.5). Nenhuma das duas reconstrói o servidor sozinha —
o restore do banco sem o datapack não sobe, e o datapack sem o banco sobe vazio.
O passo a passo da reconstrução do zero está no §4.5.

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

O segundo buraco era o **banco**: `/data` é o volume `otbr_db_volume`
(`/var/lib/mysql` do container `otbr-db-1`), que não entra em nenhum `.tar.gz` do
`backup-custom.sh` — chars, accounts, storages, KV de quest/taint, bestiary,
market, casas e imbuements viviam em **um único disco**. O pipeline do §3.5
(dump consistente na VM → pull com a mesma verificação em 3 vias → rotação →
drill de restore, §4.4) fecha esse buraco; o dump de ~450 KB cobre as 69 tabelas
e passa a acompanhar cada snapshot do datapack.

| grandeza | VM | workstation (off-site) |
| --- | --- | --- |
| onde | `/` da VM `tibia-server` (disco único, `/dev/sda2`, 39 GB) | `/games/tibia-backups/` (`/dev/nvme0n1p1`, ext4, 1,8 TB, **543 GB livres**) |
| o que tem | 1,8 GB de `.tar.gz` (10 snapshots) + 0,5 MB de dumps do banco, ~25 GB do host | 1,9 GB de `.tar.gz` (7 snapshots) + 165 MB do binário + dumps do banco |
| lag do off-site | — | ≤ 15 min após cada snapshot/dump (timer do §3) |
| banco | volume `otbr_db_volume`, 298 MB (`/var/lib/mysql`) | `db/db-canary-<UTC>.sql.gz` (441 KiB, 69 tabelas) + `db-users` + `db-meta` |

O off-site é a **rede de segurança contra perda da VM**, não substitui o backup
local da VM: o primeiro é recuperação de desastre, o segundo é rollback rápido.

## 2. O que fica guardado (layout)

```
/games/tibia-backups/                     # 0700, host walisson-workstation
├── pull-offsite.sh                       # o job: pull + verificação + rotação
├── zero-restore-proof.sh                 # prova a reconstrução do zero (§4.5)
├── archives/                             # 7 .tar.gz + .sha256 (1,9 GB)
│   ├── custom-<UTC>.tar.gz               # snapshot do /canary (backup-custom.sh)
│   └── custom-<UTC>.tar.gz.sha256        # sidecar gravado NA VM
├── db/                                   # dump do banco (backup-db.sh na VM)
│   ├── db-canary-<UTC>.sql.gz(+.sha256)  # mariadb-dump --single-transaction
│   ├── db-users-<UTC>.sql(+.sha256)      # usuários/grants (CREATE USER, GRANT)
│   └── db-meta-<UTC>.json(+.sha256)      # carimbo, sha256, contagens de TODAS as tabelas
├── bin/
│   ├── canary-<sha256:12>                # /usr/bin/canary (não vem no tar)
│   ├── canary-<sha256:12>.sha256
│   └── canary-latest -> canary-<sha256:12>
├── state/
│   ├── verified.tsv                      # nome \t bytes \t sha256 \t quando
│   ├── verified-db.tsv                   # idem, para os arquivos do banco
│   ├── last-run.json                     # estado do último run (para alerta)
│   ├── quarantine/                       # arquivo que falhou a verificação
│   └── .lock                             # flock: um pull por vez
├── logs/pull.log (+ latest.log)          # histórico append, rotaciona em 2 MB
├── drills/drill-<UTC>.log                # saída de cada `--drill`
├── drills/drill-db-<UTC>.log             # saída de cada `--drill-db`
├── drills/zero-restore-proof-<UTC>.log   # saída de cada prova do zero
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
host. Para o datapack o job só lê (`scp`/`ssh`); para o banco ele dispara o
`backup-db.sh` já instalado na VM (§3.5), cuja única escrita é
`~/tibia-server/backups-db/` — o banco, o `/canary` e o `/usr/bin/canary` vivos
não são tocados.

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
install -m 0755 docs/reference/offsite-backup/zero-restore-proof.sh /games/tibia-backups/
install -m 0644 docs/reference/offsite-backup/tibia-offsite-backup.* -t ~/.config/systemd/user/
# o dump depende do script na VM (uma vez; §3.5):
scp docs/reference/server-backup/backup-db.sh tibia-server-lan:/tmp/ && \
  ssh tibia-server-lan 'install -m755 /tmp/backup-db.sh ~/tibia-server/backup-db.sh'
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
2. **sha256 em três vias** para cada arquivo novo (do datapack **e do banco**):
   digest do `.sha256` (gravado pelo `backup-custom.sh`/`backup-db.sh`), digest
   local e digest recalculado **na VM** no momento do pull. Divergência ⇒ o
   arquivo vai para `state/quarantine/` e o run sai `!= 0` (systemd `failed`).
3. Rotação só apaga arquivo que passou pela verificação.
4. Antes de transferir, o script calcula **o que a rotação manteria** e não
   re-baixa snapshot já descartado (vale para o datapack e para o banco).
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

Para o banco a **mesma política** roda com contadores próprios e um teto maior
(`DB_KEEP=28`, `DB_WEEKLY_WEEKS=4`): o dump sai a cada ~6 h, então 28 conjuntos =
**7 dias** de granularidade fina + 1 por semana nas 4 semanas seguintes. Um
conjunto = 3 arquivos (`canary`/`users`/`meta` + sidecars, ~458 KB), logo o teto
do banco é **~15 MB**. A rotação é por conjunto (nunca deixa `meta` órfão) e roda
só depois da verificação:

```
   banco: retencao manteria 2 conjunto(s) dentre 5 do remoto
   rotacao db: removido conjunto 20261211T124914Z
   rotacao db: removido conjunto 20261211T124815Z
   rotacao db: removido conjunto 20261211T124806Z
   banco: 2 conjunto(s) off-site, 940K, mais novo: db-canary-20261211T125115Z.sql.gz
```

Ajustar sem editar o script (o systemd passa por `Environment=`):

```sh
DAILY_KEEP=14 WEEKLY_WEEKS=8 /games/tibia-backups/pull-offsite.sh
DB_KEEP=56 DB_WEEKLY_WEEKS=8 /games/tibia-backups/pull-offsite.sh
```

### 3.4 Operação

```sh
/games/tibia-backups/pull-offsite.sh              # pull + verificação + rotação
/games/tibia-backups/pull-offsite.sh --db         # força um dump NOVO do banco
/games/tibia-backups/pull-offsite.sh --no-db      # só datapack/binário
/games/tibia-backups/pull-offsite.sh --list       # inventário local (sem ssh)
/games/tibia-backups/pull-offsite.sh --check      # sha256 de TUDO que está aqui (sem ssh)
/games/tibia-backups/pull-offsite.sh --drill      # restore drill do mais novo
/games/tibia-backups/pull-offsite.sh --drill --keep  # idem, mantendo o /tmp extraido
/games/tibia-backups/pull-offsite.sh --drill archives/custom-<UTC>.tar.gz
/games/tibia-backups/pull-offsite.sh --drill-db          # drill do dump (§4.4)
/games/tibia-backups/pull-offsite.sh --drill-db 20261211T125115Z
/games/tibia-backups/zero-restore-proof.sh              # prova a VM nova (§4.5)

systemctl --user list-timers tibia-offsite-backup.timer
systemctl --user status tibia-offsite-backup.service     # último run
cat /games/tibia-backups/state/last-run.json             # estado/alerta
tail -f /games/tibia-backups/logs/pull.log
# desligar: systemctl --user disable --now tibia-offsite-backup.timer
```

### 3.5 O banco (`otbr-db-1`) — o que o pull faz a mais

`~/tibia-server/backup-db.sh` na VM produz o artefato; o pull o traz com a mesma
máquina de verificação. Decisões:

- **Dump, não cópia fria do volume.** `mariadb-dump --single-transaction`
  (snapshot InnoDB consistente, sem travar o servidor vivo) com
  `--routines --events --triggers --hex-blob` (o schema tem colunas BLOB) e
  `--default-character-set=utf8mb4`; gzip -6. O dump **não** traz
  `CREATE DATABASE`/`USE`, então restaura em qualquer schema (`canary_drill` no
  drill, `canary` na reconstrução).
- **Carimbo, sidecar e meta.** O mesmo processo grava `.sha256` (a via "sidecar"
  da verificação) e `db-meta-<carimbo>.json` com servidor, collation, flags,
  sha256 e a **contagem exata de todas as 69 tabelas** — é o baseline que o drill
  compara (§4.4).
- **Publicação só depois de validar:** `gzip -t`, contagem de `CREATE TABLE` ==
  contagem viva, marcador `Dump completed` e sha256. Nada de `.part` no destino.
- **Quando roda:** só quando o dump mais novo passa de `DB_MAX_AGE_H=6` (ou com
  `--db`). O timer roda a cada 15 min; o snapshot do datapack sai a cada 6 h, e
  assim o dump fica contemporâneo do tar.
- **Custo medido na VM (4 vCPU/8 GiB):** 1,12 s de parede, 441 KiB, `loadavg`
  inalterado (0,43 → 0,43) — o processo roda sob `nice -n 10 ionice -c3`. O
  tráfego por pull é de ~0,5 MB a cada 6 h.
- **Usuários/grants** vão num artefato separado (`db-users-<carimbo>.sql`,
  `mariadb-dump --system=users`): no host novo o compose já cria `canary@%` e
  `root@%` a partir do env, e o arquivo existe para repor grants/senha se o env
  mudar (aplicar com `-f`, §4.5).
- **Limite conhecido:** `players_online` é `MEMORY`, então `--single-transaction`
  não a trava; o conteúdo dela é "de momento" (sessão, repovoada no boot). As
  outras 68 tabelas são InnoDB e entram no snapshot.
- **Nada mais é escrito na VM:** o único efeito é `~/tibia-server/backups-db/`
  (o banco e o `/canary` nunca são tocados; o pull só lê).

Instalar/atualizar o script na VM (uma vez; ele **não** é agendado lá — quem o
dispara é o pull daqui, quando o dump está velho):

```sh
scp docs/reference/server-backup/backup-db.sh tibia-server-lan:/tmp/
ssh tibia-server-lan 'install -m755 /tmp/backup-db.sh ~/tibia-server/backup-db.sh && rm /tmp/backup-db.sh'
ssh tibia-server-lan '~/tibia-server/backup-db.sh --list'   # opcional: inventário
```

## 4. Restauração A PARTIR DA CÓPIA OFF-SITE

### 4.1 (A) Extrair e conferir aqui, sem tocar em nada

```sh
cd /games/tibia-backups
./pull-offsite.sh --check                 # snapshots + binário + dump: sha256 OK
./pull-offsite.sh --drill                 # passos do §5b, num diretório em /tmp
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
# 0. na workstation: levar snapshot + binário + clone do repo para a VM nova
git -C /games/tibia-build/canary bundle create /tmp/canary.bundle --all
scp /tmp/canary.bundle "$(readlink -f /games/tibia-backups/latest)" \
    /games/tibia-backups/bin/canary-latest nova-vm:/tmp/
```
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

# 4. compose: PRIMEIRO só o db (o volume nasce vazio), restaurar o DUMP do
#    banco (§4.5, passos 2-4) e SÓ ENTÃO subir o resto — se o server subir com
#    o schema vazio ele importa o `schema.sql` da imagem e o restore conflita
cd ~/tibia-server/canary/docker && sudo -n docker compose config
sudo -n docker compose up -d db
# ... §4.5 passos 2-4 (espera healthy, restaura o dump, confere contagens) ...
sudo -n docker compose up -d

# 5. conferir: contagem/arquivos-chave e boot
find ~/tibia-server/canary-live -path '*/cache' -prune -o -type f -print | wc -l   # ~7.040
md5sum ~/tibia-server/canary-live/config.lua
sudo -n docker logs --tail 50 otbr-server-1
```

No host novo o volume `/data` (banco) nasce **vazio**: sem o §4.5 o servidor
sobe com o datapack e o banco em branco.

### 4.4 (D) Drill do DUMP (restaura e prova, sem encostar no banco vivo)

```sh
/games/tibia-backups/pull-offsite.sh --drill-db          # dump mais novo do db/
/games/tibia-backups/pull-offsite.sh --drill-db <carimbo> [--keep]
```

O `--drill-db` pega o `.sql.gz` **da cópia off-site** e, num schema de teste
`canary_drill` no `otbr-db-1`: confere o sha256 contra o sidecar, `gzip -t`,
restaura (charset/collation iguais aos do vivo), compara a contagem de **todas as
tabelas** com o `db-meta` do dump, faz um **round-trip** (redump do `canary_drill`
com os mesmos flags e comparação byte a byte fora os comentários), mede o
**delta contra o vivo** por tabela e dropa o `canary_drill` no fim. O banco vivo
só é lido, exceto criar/dropar `canary_drill`. Log em `drills/drill-db-<UTC>.log`.
Prova real no §5(d).

### 4.5 (E) Reconstrução do zero (VM nova): banco + datapack

Ordem importa: **o dump entra antes de o server subir** (senão o `start.sh` vê o
schema vazio, importa o `schema.sql` da imagem e o restore conflita). Passos 0-1
são o cabeçalho do §4.3; daí:

```sh
# 1. binário + /canary (§4.3 passos 2-3) — o server NÃO sobe ainda
# 2. SÓ o db, e esperar healthy (o compose cria o volume, o schema `canary`,
#    o usuário `canary@%` e a senha a partir do .env / defaults)
cd ~/tibia-server/canary/docker
sudo -n docker compose up -d db
until [ "$(sudo -n docker inspect -f '{{.State.Health.Status}}' otbr-db-1)" = healthy ]; do sleep 1; done

# 3. restaurar o DUMP OFF-SITE (sem CREATE DATABASE/USE -> vai no schema `canary`)
sha256sum -c /tmp/db-canary-<UTC>.sql.gz.sha256
gunzip -c /tmp/db-canary-<UTC>.sql.gz | \
  sudo -n docker exec -i otbr-db-1 sh -c 'exec mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" canary'

# 4. (opcional) repor usuários/grants: o compose já criou canary@%/root@% com o
#    env, então use -f para tolerar "user exists"
sudo -n docker exec -i otbr-db-1 sh -c \
  'exec mariadb -f -uroot -p"$MARIADB_ROOT_PASSWORD"' < /tmp/db-users-<UTC>.sql

# 5. conferência: contagens contra o db-meta do dump e o gatilho do start.sh
grep -o '"players":[0-9]*' /tmp/db-meta-<UTC>.json          # baseline do dump
sudo -n docker exec otbr-db-1 sh -c 'exec mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" \
  -N -B -e "select count(*) from players; show tables like \"server_config\"" canary'

# 6. agora sim o resto do compose: server/myaac/login-server
sudo -n docker compose up -d
sudo -n docker logs --tail 50 otbr-server-1     # "Existing Canary schema detected"
```

`server_config` presente é o que faz o `start.sh` (linhas ~185-192) reconhecer o
schema e **não** reimportar `schema.sql`. Sem os passos 2-4 ele importaria um
banco vazio. O `zero-restore-proof.sh` (§5e) executa exatamente os passos 2-5
num container descartável, para validar o caminho antes de uma emergência.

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

**(d) dump do banco + drill do dump + prova da VM nova** (12:47-12:53Z). O dump
saiu da VM em **1,12 s** (441 KiB, 69 tabelas, `loadavg` parado), o pull o trouxe
e verificou em 3 vias junto com os artefatos `users` e `meta`. O `--drill-db`,
rodado sobre o `.sql.gz` **da cópia off-site**, restaurou em `canary_drill` e
provou fidelidade e round-trip:

```
-- 4) FIDELIDADE: contagem de TODAS as tabelas do drill x baseline do dump
   OK: 69 tabelas com contagem IDENTICA ao baseline
-- 5) ROUND-TRIP: redump do canary_drill (mesmos flags) x dump off-site, sem comentarios
   OK: redump identico byte a byte fora os comentarios (115805 linhas)
-- 6) DELTA contra o banco VIVO (canary) — escrita posterior ao snapshot
     players    dump=305  vivo=305  delta=+0        accounts 122/122  +0
     player_items 3034/3034 +0   player_storage 86654/86654 +0
     kv_store 14610/14610 +0     houses 993/993 +0   market_offers 283/283 +0
     player_inboxitems  dump=7  vivo=8  delta=+1
   tabelas sem delta: 68 de 69
   canary_drill dropado   conferencia: schemata 'canary_drill' = 0
== DRILL DO DUMP OK — a copia off-site restaura e reproduz o dump
```

O `+1` em `player_inboxitems` é a definição de "fotografia, não espelho": o dump
é de 12:51:16Z e alguém recebeu um item de inbox depois. A fidelidade (69/69
iguais ao `db-meta`) e o round-trip byte a byte provam que o **conteúdo do dump**
está exato; o delta só mede a escrita posterior. **3,1 s** de drill.

**(e) reconstrução DO ZERO a partir do off-site** (`zero-restore-proof.sh`, 9,6 s,
container `mariadb:11.4` descartável na VM — não toca no `otbr-db-1`):

```
-- 2) restaurando 20261211T125115Z (dump off-site)      tabelas restauradas: 69
-- 3) aplicando usuarios/grants                         canary@%, healthcheck@…
                                                       GRANT ALL ON `canary`.* TO `canary`@`%`
-- 4) fidelidade: contagens das 69 tabelas x db-meta    OK: 69 tabelas IDENTICAS
-- 5) show tables like 'server_config' -> server_config  (start.sh não reimporta schema.sql)
-- 6) canary@127.0.0.1: select count(*) from players = 305
-- 7) container descartavel derrubado no fim (--rm)
```

É a prova de que o par **dump + datapack reconstrói o servidor numa VM nova**
(§4.5): banco restaurado, senha/grants do usuário da aplicação valendo, contagens
idênticas ao snapshot e o `server_config` que impede o `start.sh` de importar o
schema da imagem por cima.

**Provas do ciclo** (`latest` aponta para o snapshot mais novo; `--list`,
`--check`, `--drill`, `--drill-db` e `zero-restore-proof.sh` são re-executáveis a
qualquer momento).

Logs completos (cópias versionadas no repo; o `.gitignore` ignora `*.log`,
então estas cópias entram com `git add -f`):
[`offsite-backup/drill-20261211T123356Z.log`](offsite-backup/drill-20261211T123356Z.log),
[`offsite-backup/drill-20261211T124352Z.log`](offsite-backup/drill-20261211T124352Z.log),
[`offsite-backup/drill-db-20261211T125329Z.log`](offsite-backup/drill-db-20261211T125329Z.log) e
[`offsite-backup/zero-restore-proof-20261211T125319Z.log`](offsite-backup/zero-restore-proof-20261211T125319Z.log).
O job é **quase** somente leitura na VM: ele lê o datapack/binário, e a única
escrita é o dump em `~/tibia-server/backups-db/` (§3.5) — o banco, o `/canary` e
o `/usr/bin/canary` vivos nunca são tocados.

## 6. O que NÃO está coberto

O buraco original — **o banco** — está fechado (§3.5/§4.4). O que sobra:

| não coberto | por quê / onde está |
| --- | --- |
| `players_online` (MEMORY) | única tabela fora do InnoDB: `--single-transaction` não a trava, então o conteúdo é "de momento". É estado de sessão, repovoado no boot — não afeta char/persistência |
| `cache/` | bytecode Lua, regenerado no boot — excluído de propósito pelo `backup-custom.sh` |
| `data/logs/**`, `data/reports/**`, `core` | saída de runtime / core dump |
| `/usr/bin/canary` | **não** entra no tar (o `SRC` do backup é `/canary`). Coberto aqui **separadamente** em `bin/canary-<sha256>`; no host novo reinstale em `~/tibia-server/runtime/bin/canary` |
| repo git, `docker-compose.yml`, scripts | vivem no `/` da VM com `origin` **na própria VM**; a cópia versionada é o clone desta workstation (`/games/tibia-build/canary`) |
| imagem Docker, `db`/`myaac`/`login-server`, configs deles | puxados da imagem/registry e recriados pelo compose |
| schemas auxiliares `schematest`/`schematest_fixed` | criados por agentes para comparar schema; não fazem parte do servidor (o dump cobre só `canary` + usuários/grants) |
| o próprio off-site | está no disco da workstation: se **este** disco morrer, resta a VM (e vice-versa). Ainda é 1 cópia por host; não há terceira cópia, cifrada ou offline |

Riscos assumidos: o off-site é acessível por quem tem a chave ssh desta
workstation; os tars e os dumps (SQL texto) não são cifrados — o dump **não** tem
senhas em claro, só os hashes de `mysql.user` (`*HASH`), o conteúdo já é dado de
servidor privado.

## 7. Referências

- `docs/reference/server-backup.md` — `backup-custom.sh`/`restore-custom.sh`
  (o que é arquivado, manifesto, restore verificado) e o novo `backup-db.sh`.
- `docs/reference/canary-persistence.md` — bind-mount de `/canary` e
  `/usr/bin/canary`; por que `docker compose up --force-recreate` deixou de ser
  perigoso (não substitui este documento: bind-mount não protege contra o disco).
- `docs/reference/offsite-backup/` — cópias versionadas do `pull-offsite.sh`, do
  `zero-restore-proof.sh`, das units systemd e dos logs de drill/dump.
- Runtime off-site: `/games/tibia-backups/` (nesta workstation).
