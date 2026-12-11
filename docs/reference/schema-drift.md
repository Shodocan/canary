# Drift `schema.sql` × DB vivo — `unsigned`, tipos e colunas ausentes (task-51, 11/12/2026)

Correção do `~/tibia-server/canary/schema.sql` (arquivo importado quando o banco **não
existe**) para que um DB criado do zero **não nasça com o bug** do save por coluna `signed`.

- VM: `tibia-server-lan`, container `otbr-db-1` (`mariadb:11.4`), database `canary`.
- `schema.sql` antes: `sha256 904fca7342daf0851163fd21ac47169c3a704b5a9f4e91ee4c6188cfe3b9da36`
  (idêntico em `~/tibia-server/canary/schema.sql`, `/canary/schema.sql` do container
  `otbr-server-1` e no clone local).
- `schema.sql` depois: `sha256 f06c391ce1dfbef418b9c271ebe23f845b1d5dc07cb2b663f73aa98e7373b48d`.
- Commit do fix: `dbf69bc034c73ecc97cff158846ef978ce13903a` (repo `~/tibia-server/canary`,
  branch `main`), publicado em `fork` (`git@github.com:Shodocan/canary.git`) como
  `refs/heads/fix/schema-drift-r1`.

## Por que isto importa (o cenário é real, não teórico)

`docker/data/start.sh:192` faz `mysql_cmd -D "$CANARY_DB_NAME" <schema.sql` **somente quando
não existe a tabela `server_config`** (start.sh:184) — ou seja, é exatamente o caminho de um
banco novo. O `/canary` do container **não tem volume**; a única cópia durável do `schema.sql`
é a do repo na VM (`~/tibia-server/canary/schema.sql`).

Cenário que reproduz o bug: `docker compose down -v` / `docker volume rm otbr_db-volume`
(o DB é o volume `otbr_db-volume:/var/lib/mysql`) ou host novo → banco vazio → o container
`otbr-server-1` importa o `schema.sql` no boot → `players.blessings` nasce `tinyint(2)`
**signed** → `UPDATE/Save` com blessing `>= 128` dá `ERROR 1264 (22003): Out of range value`
e **derruba a transação do `savePlayer` inteira** (posição/exp/itens não salvam; o log só diz
`Failed to save player`).

## Divergências encontradas (todas) — método

Comparação de `information_schema` (`columns` com tipo/nulabilidade/default/extra/charset/
ordinal, `statistics` e `table_constraints`) entre o DB vivo `canary` e um DB de teste criado
a partir do `schema.sql`. 48 tabelas em comum, **418 colunas em ambos os lados**.

```bash
# DB de teste a partir do schema
docker exec otbr-db-1 mariadb -uroot -proot -e "DROP DATABASE IF EXISTS schematest; CREATE DATABASE schematest CHARACTER SET utf8;"
docker exec -i otbr-db-1 mariadb -uroot -proot schematest < ~/tibia-server/canary/schema.sql
# dump normalizado dos dois lados e diff (script /tmp/cmp.sh)
```

| # | Objeto | `schema.sql` (antes) | DB vivo (= schema corrigido) | Classe | Impacto |
|---|---|---|---|---|---|
| 1 | `players.blessings` | `tinyint(2)` signed | `tinyint(3) unsigned` | tipo | **é o bug**: bitmask das 8 blessings, 255 > 127 estoura |
| 2 | `players.blessings1..8` | `tinyint(4)` signed | `tinyint(3) unsigned` | tipo (8 colunas) | mesmo estouro (a leitura usa `uint8`, `player.cpp:5135`) |
| 3 | `player_charms.charm_points` | `smallint` signed | `int(11)` | tipo | estouro em 32767 |
| 4 | `player_charms.minor_charm_echoes` | `smallint` signed | `int(11)` | tipo | idem |
| 5 | `player_charms.max_charm_points` | `smallint` signed | `int(11)` | tipo | **incidente real de 08/12** (valor 37915) |
| 6 | `player_charms.max_minor_charm_echoes` | `smallint` signed | `int(11)` | tipo | idem |
| 7 | `players.forge_dust_level` | `DEFAULT '100'` | `DEFAULT '10000'` | default | cap de dust (`config.lua` `forgeMaxDust = 10000`) |
| 8 | `accounts.key` | ausente | `varchar(64) NOT NULL DEFAULT ''` | coluna ausente | 14 colunas do site |
| 9 | `accounts.created` | ausente | `int(11) NOT NULL DEFAULT '0'` | coluna ausente | — |
| 10 | `accounts.rlname` | ausente | `varchar(255) NOT NULL DEFAULT ''` | coluna ausente | — |
| 11 | `accounts.location` | ausente | `varchar(255) NOT NULL DEFAULT ''` | coluna ausente | — |
| 12 | `accounts.country` | ausente | `varchar(3) NOT NULL DEFAULT ''` | coluna ausente | — |
| 13 | `accounts.web_lastlogin` | ausente | `int(11) NOT NULL DEFAULT '0'` | coluna ausente | — |
| 14 | `accounts.web_flags` | ausente | `int(11) NOT NULL DEFAULT '0'` | coluna ausente | — |
| 15 | `accounts.email_verified` | ausente | `tinyint(1) NOT NULL DEFAULT '0'` | coluna ausente | — |
| 16 | `accounts.email_new` | ausente | `varchar(255) NOT NULL DEFAULT ''` | coluna ausente | — |
| 17 | `accounts.email_new_time` | ausente | `int(11) NOT NULL DEFAULT '0'` | coluna ausente | — |
| 18 | `accounts.email_code` | ausente | `varchar(255) NOT NULL DEFAULT ''` | coluna ausente | — |
| 19 | `accounts.email_next` | ausente | `int(11) NOT NULL DEFAULT '0'` | coluna ausente | — |
| 20 | `accounts.premium_points` | ausente | `int(11) NOT NULL DEFAULT '0'` | coluna ausente | — |
| 21 | `accounts.vote` | ausente | `int(11) NOT NULL DEFAULT '0'` | coluna ausente | migração 22 do MyAAC |
| 22 | `players.created` | ausente | `int(11) NOT NULL DEFAULT '0'` | coluna ausente | site |
| 23 | `players.hide` | ausente | `tinyint(1) NOT NULL DEFAULT '0'` | coluna ausente | site |
| 24 | `guilds.description` | ausente | `varchar(5000) NOT NULL DEFAULT ''` | coluna ausente | site |
| 25 | `guilds.logo_name` | ausente | `varchar(255) NOT NULL DEFAULT 'default.gif'` | coluna ausente | site |

**Sem divergência** em: índices (`statistics`), constraints e opções de tabela — os três diffs
saíram vazios.

Sem divergência também de tabela: as 48 tabelas do `schema.sql` existem no DB e nenhuma tabela
do DB ficou de fora. As 21 tabelas só do DB são de **outros donos**, não do schema do Canary:
18 `myaac_*`, `z_polls`, `z_polls_answers` (migrações do MyAAC em
`/var/www/html/system/migrations/`) e `tmp_god52` (temporária de harness).

As colunas 8–24 são criadas hoje pelo próprio site em runtime —
`docker/quickstart/myaac/bootstrap.php:239` (`ensure_canary_myaac_columns`, chamado na
linha 382) usa `add_column_if_missing`, e `accounts.vote` vem de
`/var/www/html/system/migrations/22.php:15` — mas dependiam da ordem/boot do container do site.
Declará-las no `schema.sql` deixa o banco novo completo mesmo com o site fora do ar; quando o
site sobe, `add_column_if_missing`/`hasColumn` viram no-op.

## Fix aplicado

`~/tibia-server/canary/schema.sql` — 18 linhas de coluna adicionadas e 14 definições corrigidas
(32 insertions / 14 deletions). As colunas foram inseridas na mesma posição ordinal do DB vivo
para o diff coluna a coluna fechar em zero.

Backups (não versionados, seguindo o padrão do `server-drift.md`):

| Onde | Arquivo | sha256 |
|---|---|---|
| repo VM | `~/tibia-server/canary/schema.sql.bak-task51-20261211-120004` | `904fca73…b9da36` |
| container | `/canary/schema.sql.bak-task51-20261211-120220` | `904fca73…b9da36` |

O `/canary/schema.sql` do container **também** foi atualizado (mesmo sha do repo), para o
caminho "DB vazio → start.sh importa" não depender de um redeploy. Como o `/canary` não tem
volume, qualquer `docker rm` do `otbr-server-1` volta à cópia da imagem — o repo na VM é quem
manda.

**Rollback:** `cp ~/tibia-server/canary/schema.sql.bak-task51-20261211-120004 schema.sql`
(e idem dentro do container), `git revert dbf69bc03`.

## Prova

**A/B no mesmo servidor MariaDB (banco de teste, DB vivo intocado).**

(a) Reprodução do bug com o schema ANTIGO (`schematest`):

```
SHOW COLUMNS FROM players LIKE 'blessings%';
blessings   tinyint(2)  NO  0
blessings1  tinyint(4)  NO  0      -- ... até blessings8

UPDATE players SET blessings=255 WHERE id=1;
ERROR 1264 (22003): Out of range value for column 'blessings' at row 1
UPDATE players SET blessings1=255 WHERE id=1;
ERROR 1264 (22003): Out of range value for column 'blessings1' at row 1

UPDATE player_charms SET max_charm_points=37915;   -- valor do incidente de 08/12
ERROR 1264 (22003): Out of range value for column 'max_charm_points' at row 1
```

(b) Depois do fix (`schematest_fixed`, criado do `schema.sql` corrigido):

```
SHOW COLUMNS FROM players LIKE 'blessings%';
blessings   tinyint(3) unsigned  NO  0      -- ... blessings1..8 idem

UPDATE players SET blessings=255,blessings1=255,... ,blessings8=255 WHERE id=1;
id  name         blessings  blessings1  blessings8
1   Rook Sample  255        255         255        -- OK

UPDATE player_charms SET max_charm_points=37915, charm_points=1000000;
player_id  max_charm_points  charm_points
1          37915             1000000      -- OK

-- default de coluna omitida no INSERT (linha nova de players)
forge_dust_level = 10000
```

(c) **O schema novo bate com o DB vivo**: diff de `information_schema` (colunas — nome,
ordinal, tipo, nulabilidade, default, extra, charset, collation —, índices e constraints)
entre `canary` e `schematest_fixed`:

```
linhas: 418 (vivo) vs 418 (schema corrigido)
=== DIFF COLUNAS      [sem diferenca]
=== DIFF INDICES      [sem diferenca]
=== DIFF CONSTRAINTS  [sem diferenca]
```

Ou seja: **um DB criado do zero nasce idêntico ao DB vivo de hoje**, inclusive
`players.blessings` `tinyint(3) unsigned` — o bug não reproduz mais.

Bancos de teste deixados no `otbr-db-1` para o verificador (`schematest` = schema antigo,
`schematest_fixed` = corrigido). Para limpar:
`docker exec otbr-db-1 mariadb -uroot -proot -e "DROP DATABASE schematest; DROP DATABASE schematest_fixed;"`

## O que NÃO foi tocado

- **DB vivo `canary`: nenhum `ALTER`/DDL nesta task** (o volume vale; o estado vivo já estava
  correto desde 08–10/12). Nenhum restart, nenhum `/reload`.
- Nenhum arquivo de dados/config do container além do `/canary/schema.sql` (com backup).
- As 21 tabelas de donos externos (MyAAC/harness) continuam fora do `schema.sql`.

## Residual

- `schema.sql` é arquivo **upstream** (`origin` = `opentibiabr/canary`); este fix é uma
  divergência custom e pode conflitar num rebase. O repo `~/tibia-server/canary` está em
  `main` 30 à frente / 20 atrás de `origin/main`; o fix foi publicado no `fork` como branch
  `fix/schema-drift-r1` (não forcei `fork/main`, que não é ancestral de `main`).
- Nota menor, sem impacto: `data-otservbr-global/migrations/21.lua:6` criou
  `forge_dust_level` como `UNSIGNED`; o DB vivo e o `schema.sql` usam `bigint(21)` signed.
  DBs que passaram pela migração 21 ficam `unsigned` — os dois valores cabem, mas a
  diferença persiste para quem atualizar de um DB antigo.
- `players.comment`, `players.deletion` e `guilds.motd` já estavam no `schema.sql` e no DB:
  sem ação.
