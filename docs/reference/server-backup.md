# Backup e restore do conteúdo custom do servidor (`/canary`)

Última revisão: 2026-12-11 (UTC). Escopo: servidor OpenTibiaBR Canary da VM
`tibia-server`, container `otbr-server-1`.

## 1. O problema em uma frase

`/canary` vive **dentro do container e não tem volume** — o único volume do
`otbr-server-1` é o `otbr_server-data` montado em `/data` (banco do jogo).
Como o container foi criado a partir de `ghcr.io/opentibiabr/canary:latest`, todo
o conteúdo de `/canary` está na **camada gravável** do container: um
`docker rm` + `docker compose up` apaga rates, itens, scripts de quest,
teleporters, correções, `config.lua` e **também** os backups pontuais
`/canary/backup-*` que os agentes fizeram (62 diretórios, ~1372 arquivos).

Evidência do mount (sem bind de `/canary`):

```
$ sudo -n docker inspect -f '{{json .Mounts}}' otbr-server-1
[{"Type":"volume","Name":"otbr_server-data","Source":"/var/lib/docker/volumes/otbr_server-data/_data",
  "Destination":"/data","Driver":"local","Mode":"rw","RW":true,"Propagation":""}]
```

Este documento e os scripts abaixo existem para fechar esse buraco. Desde
2026-12-11 o `/canary` (e o binário `/usr/bin/canary`) também são **bind-mount de
diretórios do host**, o que torna o `docker compose up --force-recreate`
inofensivo por construção — implementação, semeadura, prova e rollback em
`docs/reference/canary-persistence.md`. O backup continua necessário: ele é a
cópia **fora do container** (e a única defesa contra perda do disco da VM).

| arquivo (runtime, na VM) | papel |
| --- | --- |
| `~/tibia-server/backup-custom.sh` | snapshot versionado para FORA do container |
| `~/tibia-server/restore-custom.sh` | devolve, com verificação de digest |
| `~/tibia-server/inventory-custom.sh` | inventário do que é custom vs repo upstream |
| `~/tibia-server/sync-canary-live.sh` | espelha o `/canary` vivo no dir do host que o compose monta (semeadura e `--check`) |
| `~/tibia-server/backup-db.sh` | dump consistente do MariaDB (`otbr-db-1`) para `~/tibia-server/backups-db/` — o `/canary` não cobre o banco |
| `~/tibia-server/backups/` | destino dos `.tar.gz` (+ `.sha256`) |
| `~/tibia-server/backups-db/` | destino dos `db-canary-<UTC>.sql.gz` (+ `.sha256`/`db-meta`) |

Cópias versionadas dos scripts ficam em `docs/reference/server-backup/`
deste repositório (para sobreviverem à morte da VM). O runtime é o caminho em
`~/tibia-server/`; para reinstalar a partir do repo:

```
install -m 755 docs/reference/server-backup/*.sh ~/tibia-server/
```

## 2. Inventário do que é custom (o que se perde)

Gerado por `~/tibia-server/inventory-custom.sh` comparando o `/canary` vivo com
o clone do repo em `~/tibia-server/canary` (branch `main`). Saída completa em
`~/tibia-server/INVENTORY-CUSTOM.txt`; regenere com:

```
~/tibia-server/inventory-custom.sh --out ~/tibia-server/INVENTORY-CUSTOM.txt
```

Números medidos em **2026-12-11 07:38 UTC** (o container está vivo, então eles
mudam):

| # | categoria | qtde |
| --- | --- | --- |
| A | arquivos que existem **só no container** (não estão no repo) | 72 |
| B | arquivos que **diferem** do repo (edição local no container) | 91 |
| C | arquivos dentro de `/canary/backup-*` (backups de agentes) | 1372 em 62 dirs |

`A+B = 163` arquivos são a superfície autoral real. **Recontagem em 07:46 UTC,
oito minutos depois: A=29, B=25, C=1377 em 64 dirs.** A queda não é perda de
dados: em paralelo, outro trabalho (`docs/reference/server-drift.md`) passou a
versionar no repo os arquivos custom que estavam soltos, e cada versão reduz o
`A`. Isso ilustra o ponto: a comparação com o repo depende do repo, o **backup
não** — ele fotografa o container.

O que continua **fora** do repo mesmo depois do versionamento (só existe no
container, ou seja, só o backup protege):

- `data-otservbr-global/world/otservbr.otbm` — o **mapa de 184 MB** (não é
  versionado; é baixado no build da imagem);
- `sql/custom.sql`, `01-test_account.sql`, `02-test_account_players.sql`;
- os `*.bak-*` / `*.disabled*` espalhados por `data/**` (histórico pontual dos
  agentes);
- a versão **atual** de tudo que o repo só tem como instantâneo: um arquivo
  editado no container depois do versionamento aparece em `(B)`.

As áreas da superfície autoral:

| área | o que há |
| --- | --- |
| `/canary/config.lua` | config de produção — **existe só no container** (o repo só tem `config.lua.dist`) |
| `data/items/items.xml` | itens custom (ex.: corações de Rotten Blood, ids próprios) |
| `data/stages.lua` | stages de XP |
| `data/scripts/spells/**` | ~34 arquivos: `support`, `attack`, `party`, `familiar`, `healing` |
| `data/scripts/globalevents/**`, `eventcallbacks/**` | harnesses de teste, save no shutdown, loot boostado/soulring, taskboard |
| `data/scripts/talkactions/player/**`, `actions/items/**`, `creaturescripts/player/**` | comandos custom, poções/foods, offline training |
| `data/modules/scripts/taskboard/**` (7) | regras/settings/state do taskboard |
| `data/modules/scripts/gamestore/catalog/**` (9) + `data/libs/{gamestore,systems,functions}/**` | catálogo da cash shop, forge/exaltation, daily reward, rotas |
| `data-otservbr-global/npc/**` (13), `monster/**` (4), `scripts/**` (~40), `lib/**` (5) | quests (rotten blood, primal ordeal, soul war, order of lion, drume), NPCs e monstros ajustados |
| `data-otservbr-global/world/otservbr.otbm` | **mapa de 184 MB**, existe só no container (não é versionado no repo) |
| `data-otservbr-global/world/otservbr-{monster,npc}.xml`, `data/XML/imbuements.xml`, `data/npclib/**`, `data/events/**`, `data/json/eventscheduler/events.json` | índices e registros afetados pelas mudanças acima |
| `sql/custom.sql`, `start.sh`, `01-test_account.sql`, `02-test_account_players.sql` | artefatos de operação/teste na raiz de `/canary` |

O inventário também lista, em seções separadas, o que **não** é custom:
`(D)` 1 arquivo do repo sob `data/**` ausente do container e `(E)` 848 arquivos
do repo fora de `data/**` (`src/`, `tests/`, `docs/`, `tools/`…), esperados
porque a imagem de runtime não carrega as fontes C++.

`config.lua` passou a estar versionado no repo (conteúdo idêntico ao do
container, conferido por md5). Ele contém a **senha do banco em claro**, então
o commit no fork publica essa senha; o backup também a carrega.

**Limitação do inventário:** se o repo estiver num commit diferente do commit da
imagem, um arquivo pode cair em `(B)` por defasagem de versão e não por edição
de agente. Confirme pelo histórico do git antes de tratar `(B)` como autoral.

## 3. Backup

```
~/tibia-server/backup-custom.sh                    # backups/custom-<UTC>.tar.gz
~/tibia-server/backup-custom.sh --label preforge   # sufixo no nome
~/tibia-server/backup-custom.sh --force            # grava mesmo sem mudança
~/tibia-server/backup-custom.sh --keep 20          # retenção (default 10)
~/tibia-server/backup-custom.sh --no-agent-backups # omite /canary/backup-*
```

O que **entra**: tudo sob `/canary` menos as exclusões abaixo — inclusive
`config.lua`, `data/**`, `data-otservbr-global/**` (o mapa), `data-canary/**`,
`sql/**` e os `/canary/backup-*`.

O que **não entra** (regenerável/efêmero): `cache/` (bytecode Lua, recompila no
boot), `core` (core dump de ~1,5 GB), `data/logs/**` e `data/reports/**`.

Garantias:

- **Somente leitura no container**, exceto um `/_meta` temporário criado e
  removido na mesma execução (é o veículo dos metadados dentro do tar).
- **Manifesto por arquivo** dentro do próprio tar: `_meta/MANIFEST.tsv` com
  sha256, md5, tamanho, modo e caminho. Mais `_meta/manifest.sha256`,
  `_meta/manifest.md5` (formatos `sha256sum -c` / `md5sum -c`) e
  `_meta/manifest.digest` (sha256 do manifesto = identidade do conteúdo).
- **Idempotente**: se o digest do conteúdo for igual ao do backup mais novo, a
  execução para sem criar arquivo (use `--force` para gravar de todo modo).
- **Lock**: execuções concorrentes se serializam (`flock`, espera até 600 s;
  `LOCK_WAIT=0` volta a falhar rápido). `.tar.gz.tmp` órfão de execução morta é
  limpo no início.
- **Verificação pós-escrita**: `gzip -t`, contagem de entradas e sha256 do
  `.tar.gz` gravado no sidecar `<arquivo>.sha256`. Só então o arquivo é
  considerado bom; a rotação roda depois disso.
- **Rotação**: mantém os `--keep` mais novos (default 10, ~85 MB cada) e remove
  o sidecar junto.

O `_meta/README.md` e o `_meta/backup-meta.json` de cada arquivo dizem o que é
aquele backup, de qual container/imagem, com quantos arquivos e qual digest.
O `_meta/inventory-custom.txt` (resumo) entra junto.

### 3.1 Banco (`backup-db.sh`) — o que o tar acima não cobre

`/canary` não tem o banco: chars, accounts, storages, KV, houses e market vivem
no volume `otbr_db_volume` (`/var/lib/mysql` do container `otbr-db-1`). O
`backup-db.sh` faz o dump consistente e é puxado pelo pipeline off-site
(`docs/reference/offsite-backup.md` §3.5):

```
~/tibia-server/backup-db.sh                  # backups-db/db-canary-<UTC>.sql.gz
~/tibia-server/backup-db.sh --label manual   # sufixo no nome
~/tibia-server/backup-db.sh --keep 28        # retenção: 28 mais novos + 1/semana
~/tibia-server/backup-db.sh --no-users       # omite usuários/grants
~/tibia-server/backup-db.sh --list | --check # inventário / sha256+gzip -t
```

- `mariadb-dump --single-transaction --routines --events --triggers --hex-blob
  --default-character-set=utf8mb4` — snapshot InnoDB sem travar o servidor vivo.
  O dump **não** traz `CREATE DATABASE`/`USE` (restaura em `canary` ou em
  `canary_drill`). Fora do snapshot: só `players_online` (MEMORY, sessão).
- Valida antes de publicar (`gzip -t`, contagem de `CREATE TABLE` == contagem
  viva, marcador `Dump completed`, sha256) e grava `.sha256` + `db-meta-<UTC>.json`
  com as contagens de todas as tabelas (baseline do drill).
- Roda sob `nice -n 10 ionice -c3`; medido: **1,12 s** e 441 KiB para 69 tabelas.
- O restore (drill e reconstrução do zero) está em
  `docs/reference/offsite-backup.md` §4.4/§4.5.

## 4. Restore

```
~/tibia-server/restore-custom.sh ARQUIVO --verify-only   # só valida integridade
~/tibia-server/restore-custom.sh ARQUIVO --dry-run       # mostra o que mudaria
~/tibia-server/restore-custom.sh ARQUIVO --only config.lua
~/tibia-server/restore-custom.sh ARQUIVO --only data/scripts/globalevents
~/tibia-server/restore-custom.sh ARQUIVO                 # aplica tudo que difere
~/tibia-server/restore-custom.sh ARQUIVO --backup-first  # snapshot antes de aplicar
~/tibia-server/restore-custom.sh ARQUIVO --force         # reescreve mesmo se igual
```

Cadeia de verificação (falha fechado, para em qualquer divergência):

1. `sha256sum -c` do `.tar.gz` contra o sidecar;
2. extração para um diretório temporário **no host** (o container não é tocado);
3. sha256 de **cada** arquivo extraído contra `_meta/MANIFEST.tsv`;
4. comparação por md5 com o container (mostra ausentes/alterados);
5. envio por `tar | docker exec tar` para `/canary`;
6. md5 de **cada** arquivo escrito, lido de dentro do container.

### Efeito

- O restore **não reinicia o servidor**. Os arquivos Lua/config passam a valer
  no próximo boot; até lá o processo em memória continua com a versão antiga.
  Foi exatamente por isso que o teste pôde ser feito com o servidor rodando.
- Nada é apagado: arquivos que existem no container e não estão no manifesto
  (`cache/`, logs, arquivos novos de outro agente) são preservados.
- Depois de restaurar, reinicie **uma vez**, com save:
  `~/tibia-server/save-restart.sh` (espera o save automático) ou
  `~/tibia-server/save-restart.sh --now`. **Não use `/reload`** (a VM tem pouca
  CPU e congela). Confirme o boot com `sudo -n docker logs --tail 50 otbr-server-1`.

### Risco

- O restore **sobrescreve arquivos vivos**: um `config.lua` incompatível
  derruba o boot. Por isso existe `--backup-first`.
- **Downgrade de imagem**: restaurar num container criado de uma imagem mais
  nova reverte também os arquivos upstream à versão do backup. Se a intenção for
  só repor o que é custom, use `--only` nos caminhos custom.
- O envio de tudo inclui o mapa de 184 MB (~26 s no total, medido); `--only`
  evita isso quando não é necessário.
- O tar.gz contém `config.lua`, logo contém a **senha do banco**. Os arquivos
  ficam `664` no diretório `775` `~/tibia-server/backups/` (legível por grupo e
  outros). Não publique um backup sem considerar isso.

## 5. Automação escolhida

Não foi criado um daemon nem um loop; foram usados os dois gatilhos que já
existem, mais um cron simples:

1. `~/tibia-server/daily-restart.sh` (cron às 09:00) chama o backup **antes** do
   `docker restart`. Assim todo restart diário tem snapshot do estado anterior.
2. `~/tibia-server/save-restart.sh` chama o backup **antes** do `docker stop`,
   cobrindo restarts manuais.
3. Uma linha de cron a cada 6 h como rede de proteção entre restarts:
   `15 */6 * * * ~/tibia-server/backup-custom.sh --quiet >> ~/tibia-server/backups/cron.log 2>&1`

Como o backup é `--skip-if-same` por padrão, o cron a cada 6 h normalmente não
gera arquivo nenhum: só grava quando o conteúdo do `/canary` mudou. As chamadas
são não fatais (`|| echo AVISO`): falha de backup não impede o restart.
Os originais foram preservados em `daily-restart.sh.pre-backup` e
`save-restart.sh.pre-backup`.

Custo medido de um backup com mudanças: ~10 s, ~82 MB comprimidos (386 MiB
descomprimidos, ~7 000 arquivos) e ~26 s para o restore completo equivalente.
O default `--keep 10` portanto ocupa ~0,85 GB no disco da VM.

## 6. Provas executadas (2026-12-11)

Base: container `otbr-server-1` `running`, imagem
`ghcr.io/opentibiabr/canary:latest` (`sha256:860b9de93b99…`), `StartedAt`
`2026-12-11T07:40:54Z`, `RestartCount=0` — **nenhum restart foi feito por este
trabalho**, e o personagem `yang kai` seguiu caçando durante os testes.

1. **Inventário**: `inventory-custom.sh` → A=72, B=91, C=1372/62 (07:38 UTC;
   recontagem em 07:46 UTC: A=29, B=25, C=1377/64 — ver §2).
2. **Backup**: `custom-20261211T074428Z-final.tar.gz`, 6993 arquivos,
   85.895.314 bytes, sha256 `3c451a6a9efd2317…`, digest do conteúdo
   `76fba4d62b133963…`, 7000 entradas no tar (6993 + 7 metadados).
3. **Conferência de arquivo-chave (md5 container == manifesto)**: 6/6 iguais —

   | arquivo | md5 |
   | --- | --- |
   | `config.lua` | `21940b5123d0b418d503f64a36abfc8a` |
   | `data/items/items.xml` | `a161e5837fc25a24d159e3c17484df58` |
   | `data/stages.lua` | `6a4f0c4f45850c4b99c23d67c4094cba` |
   | `data-otservbr-global/npc/teleport_broker.lua` | `b67bba2dbf8c6a0c13bda02211f5ebe2` |
   | `data/scripts/globalevents/custom_save_on_shutdown.lua` | `7c8875bd2b19111f691550710e09fa5e` |
   | `data-otservbr-global/world/otservbr.otbm` (184 MB) | `7e4bc9551f905061593d3a63f54713c8` |

4. **Container inteiro == backup**: 6993/6993 arquivos lidos por md5 no
   container, **0 divergências**.
5. **`--verify-only`**: 6993 arquivos conferidos por sha256 contra o manifesto,
   `OK`.
6. **Restore de teste real**: `config.lua` e `teleport_broker.lua` foram
   alterados de propósito dentro do container, o `--dry-run` acusou exatamente
   esses 2 arquivos, o restore gravou os 2 e o passo 6 confirmou o md5
   revertido aos valores da tabela acima.
7. **Restore completo forçado**: `--force` reescreveu os 6993 arquivos (mapa
   incluído) em 26 s e confirmou o md5 de todos; comparação posterior contra o
   manifesto: **0 divergências**. `/canary/cache` intacto (5489 arquivos),
   `/_meta` removido, container seguiu `running` com `StartedAt` inalterado.
8. **Idempotência**: segunda execução sem mudança imprimiu
   `conteudo identico ao ultimo backup — nada a fazer` e não criou arquivo.
9. **Rotação**: `--keep 2` manteve os 2 mais novos e removeu os antigos com os
   sidecars, sem `.sha256` órfão.
10. **Lock**: duas execuções simultâneas terminaram as duas (serializadas).
11. **Ambiente do cron**: comando rodado com `env -i HOME=… PATH=/usr/bin:/bin`
    terminou `rc=0` e gerou arquivo.
12. **`--only` em diretório** selecionou `data/scripts/globalevents` (18
    arquivos) e `--only` com caminho inexistente falhou com mensagem clara.
13. **`--no-agent-backups`**: 5619 arquivos em vez de 6996 (diferença = os
    arquivos de `/canary/backup-*`).

Bug encontrado e corrigido durante os testes, para registro: a primeira versão
do restore extraía com `-C /canary` enquanto as entradas do tar são
`canary/...`, criando uma árvore `/canary/canary/`. O passo 6 (md5 dentro do
container) acusou a divergência, o que mostra que a verificação final pega
erro de caminho — a correção passa a extrair em `dirname /canary`, isto é `/`.

## 7. Limitações conhecidas

- O `backup-custom.sh` **não** cobre o banco: `/data` é o volume `otbr_db_volume`.
  Isso é papel do `backup-db.sh` (dump `--single-transaction`, `db-canary-<UTC>.sql.gz`)
  e do pipeline off-site — ver `docs/reference/offsite-backup.md` §3.5/§4.4/§4.5.
- `cache/` não é arquivado: depois de um restore num container novo o primeiro
  boot recompila o bytecode Lua (mais lento, sem perda).
- O manifesto é gerado em 3 passadas de leitura sobre o `/canary` vivo; se um
  agente escrever em `/canary` entre as passadas e o `tar`, o digest daquele
  arquivo pode divergir do payload. O passo 3 do restore acusa isso, e a
  mensagem orienta reexecutar. `data/logs/**` fica fora, então logs não geram
  falso positivo.
- `data/json/eventscheduler/events.json` muda com os eventos: num dia com
  troca de evento o `--skip-if-same` deixa de pular (correto, é conteúdo real).
- Os backups ficam em disco **local da VM** (`~/tibia-server/backups`,
  `~/tibia-server/backups-db`): sozinhos, morrem com o disco da VM. A cópia
  off-site em `/games/tibia-backups/` (datapack + banco) é o que protege contra a
  perda do host — `docs/reference/offsite-backup.md`. O cron de 6 h com retenção
  10 mantém uma janela curta, não um arquivo histórico.
- Nada aqui cobre o cliente nem o bot (`zerobot`); `~/tibia` e o cliente Linux
  são outro escopo.
