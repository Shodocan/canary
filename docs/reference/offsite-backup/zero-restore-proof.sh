#!/usr/bin/env bash
# =============================================================================
# zero-restore-proof.sh — prova a RECONSTRUCAO DO ZERO a partir da copia
# off-site, num container MariaDB DESCARTAVEL na VM.
#
# POR QUE EXISTE
#   O drill (`pull-offsite.sh --drill-db`) restaura o dump no MESMO servidor
#   MariaDB (schema de teste `canary_drill`). Falta provar o caminho da VM nova:
#   subir um MariaDB virgem, criar o schema/usuarios como o compose faz,
#   restaurar o dump do zero e mostrar que o banco volta igual — sem tocar no
#   `otbr-db-1`, no volume `otbr_db_volume` nem no `/canary` vivo.
#
# O QUE FAZ (tudo dentro de um container `mariadb:11.4` com `--rm`)
#   1) sobe o container virgem com o MESMO env do compose (db/user/senha)
#   2) restaura db-canary-<carimbo>.sql.gz (o artefato OFF-SITE)
#   3) aplica db-users-<carimbo>.sql (grants; `-f` porque o compose ja criou os
#      usuarios com a mesma senha)
#   4) confere: contagens das 69 tabelas == db-meta do dump, `server_config`
#      existe (e o que o start.sh procura para NAO reimportar schema.sql) e o
#      usuario da aplicacao canary@% conecta por TCP e le os dados
#   5) derruba o container (nada fica para tras)
#
# Uso: ./zero-restore-proof.sh [caminho/do/dump.sql.gz]
# Variaveis: DEST REMOTE SSH_OPTS
# =============================================================================
set -euo pipefail

PROG=${0##*/}
DEST=${DEST:-/games/tibia-backups}
REMOTE=${REMOTE:-tibia-server-lan}
SSH_OPTS=${SSH_OPTS:--o BatchMode=yes -o ConnectTimeout=15}
arg=${1:-}
if [ -n "$arg" ]; then [ -f "$arg" ] || { echo "$PROG: nao achei $arg" >&2; exit 2; }; dump=$arg
else dump=$(ls -1t "$DEST"/db/db-canary-*.sql.gz 2>/dev/null | head -1); fi
[ -n "$dump" ] || { echo "$PROG: nenhum dump em $DEST/db — rode o pull --db antes" >&2; exit 2; }
dump=$(cd "$(dirname "$dump")" && pwd)/$(basename "$dump")
base=${dump##*/}
stamp=${base#db-canary-}; stamp=${stamp%.sql.gz}
users=$DEST/db/db-users-$stamp.sql
meta=$DEST/db/db-meta-$stamp.json
[ -f "$users" ] || { echo "$PROG: falta $users" >&2; exit 2; }
[ -f "$meta" ]  || { echo "$PROG: falta $meta" >&2; exit 2; }

out=$DEST/drills/zero-restore-proof-$(date -u +%Y%m%dT%H%M%SZ).log
{
echo "== prova de reconstrucao DO ZERO a partir da copia off-site"
echo "   dump: $base"
echo "   inicio: $(date -u +%FT%TZ)"
( cd "$(dirname "$dump")" && sha256sum -c "$base.sha256" )

REMOTE_SCRIPT=/tmp/zero-restore-proof.remote.sh
cat >"$REMOTE_SCRIPT" <<'REMOTE_EOF'
#!/bin/bash
set -euo pipefail
N=$1; STAMP=$2; DIR=$3
sql() { sudo -n docker exec "$N" mariadb -uroot -proot -N -B "$@"; }
cleanup() { sudo -n docker rm -f "$N" >/dev/null 2>&1 || true; rm -rf "$DIR"; }
trap cleanup EXIT

for _ in $(seq 1 90); do
  sql -e "select 1" >/dev/null 2>&1 && break
  sleep 1
done

echo "-- 1) container virgem: mariadb:11.4 com o env do compose"
sql -e "select version()"

echo "-- 2) restaurando $STAMP (dump off-site)"
gzip -dc "$DIR/db-canary-$STAMP.sql.gz" | sudo -n docker exec -i "$N" mariadb -uroot -proot canary
echo "   tabelas restauradas: $(sql -e "select count(*) from information_schema.tables where table_schema='canary'")"

echo "-- 3) aplicando usuarios/grants (o compose ja criou os usuarios -> -f)"
sudo -n docker exec -i "$N" mariadb -uroot -proot -f canary <"$DIR/db-users-$STAMP.sql" >/dev/null 2>&1 || true
echo "   usuarios canary/healthcheck: $(sql -e "select group_concat(concat(user,'@',host)) from mysql.user where user in ('canary','healthcheck')")"
echo "   grants canary@%: $(sql -e "show grants for 'canary'@'%'" | tr '\n' ' ')"

echo "-- 4) fidelidade: contagens das 69 tabelas x db-meta do dump"
python3 - "$DIR/db-meta-$STAMP.json" <<'PY' >"$DIR/expected.raw"
import json, sys
d = json.load(open(sys.argv[1]))
for k, v in d["table_counts"].items():
    print("%s %s" % (k, v))
PY
LC_ALL=C sort "$DIR/expected.raw" >"$DIR/expected.txt"
q=""
while read -r t _c; do
  [ -n "$q" ] && q="$q union all "
  q="$q select '$t' t, count(*) c from \`$t\`"
done <"$DIR/expected.txt"
sql -e "select t, c from ($q) x" canary | awk '{print $1" "$2}' | LC_ALL=C sort >"$DIR/restored.txt"
if diff -q "$DIR/expected.txt" "$DIR/restored.txt" >/dev/null; then
  echo "   OK: $(wc -l <"$DIR/restored.txt") tabelas com contagem IDENTICA ao db-meta"
else
  echo "   DIVERGE:"; diff "$DIR/expected.txt" "$DIR/restored.txt" | head -20
fi

echo "-- 5) o que o start.sh procura: server_config presente (nao reimporta schema.sql)"
echo "   show tables like 'server_config' -> $(sql -e "show tables like 'server_config'" canary)"

echo "-- 6) usuario da aplicacao conecta por TCP e le os dados"
echo "   canary@127.0.0.1: select count(*) from players = $(sudo -n docker exec "$N" mariadb -ucanary -pcanary -h127.0.0.1 -N -B -e "select count(*) from players" canary)"

echo "-- 7) container descartavel derrubado no fim (--rm)"
REMOTE_EOF

RSCRIPT=/tmp/zero-restore-proof.remote.sh
scp $SSH_OPTS -q "$REMOTE_SCRIPT" "$REMOTE:$RSCRIPT"
rm -f "$REMOTE_SCRIPT"
ssh $SSH_OPTS "$REMOTE" "set -e
mkdir -p /tmp/zero-restore-proof
N=otbr-zeroproof
sudo -n docker rm -f \$N >/dev/null 2>&1 || true
sudo -n docker run -d --rm --name \$N \
  -e MARIADB_ROOT_PASSWORD=root -e MARIADB_DATABASE=canary \
  -e MARIADB_USER=canary -e MARIADB_PASSWORD=canary mariadb:11.4 >/dev/null"
scp $SSH_OPTS -q "$dump" "$users" "$meta" "$REMOTE:/tmp/zero-restore-proof/"
ssh $SSH_OPTS "$REMOTE" "bash $RSCRIPT otbr-zeroproof '$stamp' /tmp/zero-restore-proof; rm -f $RSCRIPT"
echo "   fim: $(date -u +%FT%TZ)"
} 2>&1 | tee "$out"
echo "log: $out"
exit ${PIPESTATUS[0]}
