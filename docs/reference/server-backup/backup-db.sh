#!/usr/bin/env bash
# =============================================================================
# backup-db.sh — dump CONSISTENTE do banco do servidor (container MariaDB
# `otbr-db-1`) para ~/tibia-server/backups-db/, FORA do container e fora do
# volume `otbr_db-volume`.
#
# POR QUE EXISTE
#   O `backup-custom.sh` arquiva o /canary (datapack/config/scripts), mas o
#   BANCO vive no volume `otbr_db-volume` (`/var/lib/mysql`) e NAO entra no tar.
#   Se o disco da VM morrer, chars, accounts, storages, kv de quest/taint,
#   bestiary, casas, market e imbuements vao embora. Este script produz o
#   artefato que fecha esse buraco; o `pull-offsite.sh` desta workstation o puxa
#   para a copia off-site (docs/reference/offsite-backup.md).
#
# COMO
#   `mariadb-dump --single-transaction` (snapshot InnoDB consistente sem travar
#   o servidor vivo) com --routines/--events/--triggers, --hex-blob (o schema
#   tem colunas BLOB) e --default-character-set=utf8mb4; gzip -6; sidecar
#   .sha256 e meta JSON com contagens das tabelas-chave.
#   O dump NAO traz CREATE DATABASE/USE: restaura dentro de qualquer schema
#   (drill: `canary_drill`; reconstrucao: `canary`).
#
# LIMITE CONHECIDO
#   `players_online` e MEMORY (nao InnoDB): --single-transaction nao a trava,
#   entao o conteudo dela e "de momento". E estado transitorio de sessao
#   (quem esta online), repovoado no boot — nao afeta chars/persistencia.
#
# GARANTIAS (falha fechado)
#   - Somente LEITURA no container/banco (a unica escrita e o proprio arquivo).
#   - flock: duas execucoes nao se atropelam.
#   - Nada e publicado antes de validar: gzip -t, contagem de CREATE TABLE ==
#     contagem viva, marcador "Dump completed" e sha256. Arquivo .part ate la.
#   - Sidecar .sha256 gravado pelo MESMO processo que cria o arquivo (e o que o
#     pull usa na verificacao em 3 vias).
#   - Rotacao: KEEP mais novos + 1 por semana ISO (WEEKLY_WEEKS semanas), so
#     depois de publicar/validar.
#
# Uso:
#   ./backup-db.sh                  # dump + meta + rotacao
#   ./backup-db.sh --label manual   # sufixo informativo no nome
#   ./backup-db.sh --keep 14        # retencao (default 28)
#   ./backup-db.sh --no-users       # omite o dump de usuarios/grants
#   ./backup-db.sh --list           # inventario local (nao le o banco)
#   ./backup-db.sh --check          # sha256 + gzip -t de tudo que esta aqui
#   ./backup-db.sh --quiet
#
# Variaveis: CONTAINER DOCKER DB_NAME OUT_DIR KEEP WEEKLY_WEEKS GZ_LEVEL
# =============================================================================
set -euo pipefail

PROG=${0##*/}
CONTAINER=${CONTAINER:-otbr-db-1}
DOCKER=${DOCKER:-sudo -n docker}
DB_NAME=${DB_NAME:-canary}
DB_ROOT_USER=${DB_ROOT_USER:-root}
DB_ROOT_PASS=${DB_ROOT_PASS:-root}
OUT_DIR=${OUT_DIR:-$HOME/tibia-server/backups-db}
KEEP=${KEEP:-28}
WEEKLY_WEEKS=${WEEKLY_WEEKS:-4}
GZ_LEVEL=${GZ_LEVEL:-6}
KEY_TABLES=${KEY_TABLES:-"players accounts player_items player_storage kv_store houses market_offers"}
QUIET=0
LABEL=
WITH_USERS=1
MODE=dump
umask 077

while [ $# -gt 0 ]; do
  case "$1" in
    --keep)     KEEP=${2:?}; shift 2 ;;
    --weeks)    WEEKLY_WEEKS=${2:?}; shift 2 ;;
    --out)      OUT_DIR=${2:?}; shift 2 ;;
    --label)    LABEL=${2:?}; shift 2 ;;
    --list)     MODE=list; shift ;;
    --check)    MODE=check; shift ;;
    --no-users) WITH_USERS=0; shift ;;
    --quiet|-q) QUIET=1; shift ;;
    -h|--help)  sed -n '2,52p' "$0"; exit 0 ;;
    *) echo "$PROG: opcao desconhecida: $1" >&2; exit 2 ;;
  esac
done

log()  { [ "$QUIET" = 1 ] || printf '%s\n' "$*"; }
warn() { printf '%s\n' "$PROG: AVISO: $*" >&2; }
die()  { printf '%s\n' "$PROG: ERRO: $*" >&2; exit 1; }
now()  { date -u +%FT%TZ; }
sha_of() { sha256sum -- "$1" | cut -d' ' -f1; }

mkdir -p "$OUT_DIR"
LOCK=$OUT_DIR/.lock
exec 9>"$LOCK"
flock -w 900 9 || die "outro backup-db.sh esta rodando (lock $LOCK)"

stamp_of_name() { local n=${1##*/}; n=${n#db-canary-}; printf '%s' "${n%.sql.gz}"; }
stamps_desc() {
  local f
  for f in "$OUT_DIR"/db-canary-*.sql.gz; do
    [ -f "$f" ] || continue
    printf '%s\n' "$(stamp_of_name "${f##*/}")"
  done | LC_ALL=C sort -r
}
files_of_stamp() { ls -1 "$OUT_DIR"/db-*"$1".* 2>/dev/null || true; }
# (glob de conjunto: db-canary-<stamp>.sql.gz, db-users-<stamp>.sql, db-meta-<stamp>.json + .sha256)

# ISO week (UTC) do carimbo; usado so pela rotacao (tolera --label no fim)
week_of_stamp() {
  local d
  d=$(printf '%s' "$1" | grep -oE '^[0-9]{8}T[0-9]{6}Z')
  date -u -d "${d:0:4}-${d:4:2}-${d:6:2} ${d:9:2}:${d:11:2}:${d:13:2}" +%G-W%V
}

# Saida: carimbos que sobrevivem (os KEEP mais novos + 1 por semana ISO das
# WEEKLY_WEEKS mais recentes). Entrada: carimbos do mais novo ao mais antigo.
kept_stamps() {
  local i=0 w=0 s wk
  declare -A seen=()
  while IFS= read -r s; do
    [ -n "$s" ] || continue
    if [ "$i" -lt "$KEEP" ]; then printf '%s\n' "$s"; fi
    i=$((i+1))
    wk=$(week_of_stamp "$s")
    if [ -z "${seen[$wk]:-}" ] && [ "$w" -lt "$WEEKLY_WEEKS" ]; then
      seen[$wk]=1; printf '%s\n' "$s"; w=$((w+1))
    fi
  done | LC_ALL=C sort -u
}

# =============================================================================
# --list / --check  (nao tocam no banco)
# =============================================================================
if [ "$MODE" = list ]; then
  printf 'backups-db: %s  (host %s)\n' "$OUT_DIR" "$(hostname)"
  printf '%-44s %10s  %s\n' ARQUIVO BYTES SHA256
  n=0
  for f in "$OUT_DIR"/db-*; do
    [ -f "$f" ] || continue
    case "${f##*/}" in *.sha256) continue ;; esac
    n=$((n+1))
    printf '%-44s %10s  %s\n' "${f##*/}" "$(stat -c %s "$f")" \
      "$(sha_of "$f" | cut -c1-16)…"
  done
  printf 'total: %d arquivo(s), %s\n' "$n" "$(du -sh "$OUT_DIR" 2>/dev/null | cut -f1)"
  exit 0
fi

if [ "$MODE" = check ]; then
  bad=0; n=0
  for f in "$OUT_DIR"/db-*; do
    [ -f "$f" ] || continue
    case "${f##*/}" in *.sha256) continue ;; esac
    n=$((n+1))
    [ -f "$f.sha256" ] || { warn "sem sidecar: ${f##*/}"; bad=$((bad+1)); continue; }
    got=$(sha_of "$f"); want=$(cut -d' ' -f1 <"$f.sha256")
    if [ "$got" = "$want" ]; then log "OK   ${f##*/}"; else warn "DIVERGE ${f##*/}"; bad=$((bad+1)); fi
    case "$f" in *.gz) gzip -t "$f" || { warn "gzip corrompido: ${f##*/}"; bad=$((bad+1)); } ;; esac
  done
  log "== --check: $n arquivo(s), $bad divergencia(s)"
  [ "$bad" = 0 ] || exit 1
  exit 0
fi

# =============================================================================
# MODO dump
# =============================================================================
sql() { $DOCKER exec "$CONTAINER" mariadb -u"$DB_ROOT_USER" -p"$DB_ROOT_PASS" \
          --default-character-set=utf8mb4 -N -B -e "$1" "$DB_NAME"; }
sql_raw() { $DOCKER exec "$CONTAINER" mariadb -u"$DB_ROOT_USER" -p"$DB_ROOT_PASS" \
          --default-character-set=utf8mb4 -N -B -e "$1"; }

$DOCKER inspect -f '{{.State.Running}}' "$CONTAINER" >/dev/null 2>&1 \
  || die "container $CONTAINER nao encontrado"
[ "$($DOCKER inspect -f '{{.State.Running}}' "$CONTAINER")" = true ] \
  || die "container $CONTAINER nao esta rodando"
sql "select 1" >/dev/null || die "nao consegui falar com o banco em $CONTAINER"

TABLES_LIVE=$(sql "select count(*) from information_schema.tables where table_schema='$DB_NAME'")
[ "$TABLES_LIVE" -gt 0 ] || die "schema $DB_NAME sem tabelas visiveis"
COLLATION=$(sql "select concat(default_character_set_name,'/',default_collation_name) from information_schema.schemata where schema_name='$DB_NAME'")
SERVER_VER=$(sql_raw "select version()")
IMAGE=$($DOCKER inspect -f '{{.Config.Image}}' "$CONTAINER")
MEMORY_TABLES=$(sql "select count(*) from information_schema.tables where table_schema='$DB_NAME' and engine='MEMORY'")

STAMP=$(date -u +%Y%m%dT%H%M%SZ)
[ -n "$LABEL" ] && STAMP=$STAMP-$LABEL
TMP=$(mktemp -d "$OUT_DIR/.work.XXXXXX")
cleanup() { rm -rf "$TMP"; }
trap cleanup EXIT

DUMP=$TMP/db-canary-$STAMP.sql.gz
ERR=$TMP/dump.err
log "== $(now) backup-db start (schema $DB_NAME, container $CONTAINER)"
log "   dump --single-transaction --routines --events --triggers --hex-blob ($TABLES_LIVE tabelas)"

if ! nice -n 10 ionice -c3 $DOCKER exec "$CONTAINER" mariadb-dump \
      -u"$DB_ROOT_USER" -p"$DB_ROOT_PASS" \
      --single-transaction --routines --events --triggers --hex-blob \
      --default-character-set=utf8mb4 \
      --quote-names "$DB_NAME" 2>"$ERR" | gzip -"$GZ_LEVEL" >"$DUMP"; then
  die "mariadb-dump falhou: $(tail -n3 "$ERR" 2>/dev/null | tr '\n' ' ')"
fi

# --- validacao ANTES de publicar --------------------------------------------
gzip -t "$DUMP" || die "gzip -t falhou no dump"
gzip -dc "$DUMP" | tail -c 400 | grep -q 'Dump completed' \
  || die "dump sem o marcador 'Dump completed' (truncado?)"
TABLES_DUMP=$(gzip -dc "$DUMP" | grep -c '^CREATE TABLE ' || true)
[ "$TABLES_DUMP" = "$TABLES_LIVE" ] \
  || die "dump tem $TABLES_DUMP CREATE TABLE, o banco tem $TABLES_LIVE"
DUMP_SHA=$(sha_of "$DUMP")
DUMP_BYTES=$(stat -c %s "$DUMP")

# contagens exatas de TODAS as tabelas num unico SELECT (baseline de fidelidade
# do drill: o restore tem de reproduzir exatamente estes numeros)
TABLES_LIST=$(sql "select table_name from information_schema.tables where table_schema='$DB_NAME' order by table_name")
UNION=""
while IFS= read -r t; do
  UNION="${UNION}select '$t' t, count(*) c from \`$t\` union all "
done <<<"$TABLES_LIST"
COUNTS=$(sql "select t, c from (${UNION% union all }) x order by t")
[ "$(printf '%s\n' "$COUNTS" | wc -l)" = "$TABLES_LIVE" ] \
  || die "contei $(printf '%s\n' "$COUNTS" | wc -l) tabelas nas contagens, esperava $TABLES_LIVE"

count_of() { # count_of <tabela> -> numero ou null
  printf '%s\n' "$COUNTS" | awk -F'\t' -v t="$1" '$1==t{f=1; print $2} END{if(!f) print "null"}'
}

KEY_JSON=""
for t in $KEY_TABLES; do
  KEY_JSON="${KEY_JSON}${KEY_JSON:+,}\"$t\":$(count_of "$t")"
done
TABLE_JSON=$(printf '%s\n' "$COUNTS" | awk -F'\t' '{printf "%s\"%s\":%s", (NR>1?",":""), $1, $2}')

USERS=""; USERS_SHA=null; USERS_BYTES=0
if [ "$WITH_USERS" = 1 ]; then
  USERS=$TMP/db-users-$STAMP.sql
  if ! $DOCKER exec "$CONTAINER" mariadb-dump -u"$DB_ROOT_USER" -p"$DB_ROOT_PASS" \
        --system=users 2>>"$ERR" >"$USERS"; then
    warn "dump de usuarios/grants falhou; seguindo sem ele"
    USERS=""
  elif ! grep -q '^CREATE USER' "$USERS"; then
    warn "dump de usuarios sem CREATE USER; seguindo sem ele"
    USERS=""
  else
    USERS_SHA=$(sha_of "$USERS"); USERS_BYTES=$(stat -c %s "$USERS")
  fi
fi

META=$TMP/db-meta-$STAMP.json
cat >"$META" <<EOF
{
  "stamp": "$STAMP",
  "created_utc": "$(now)",
  "host": "$(hostname)",
  "container": "$CONTAINER",
  "image": "$IMAGE",
  "server_version": "$SERVER_VER",
  "database": "$DB_NAME",
  "schema_charset_collation": "$COLLATION",
  "tables_in_dump": $TABLES_DUMP,
  "tables_live": $TABLES_LIVE,
  "memory_tables": $MEMORY_TABLES,
  "flags": "--single-transaction --routines --events --triggers --hex-blob --default-character-set=utf8mb4",
  "dump": {"file": "db-canary-$STAMP.sql.gz", "bytes": $DUMP_BYTES, "sha256": "$DUMP_SHA"},
  "users_grants": $([ -n "$USERS" ] && printf '{"file": "db-users-%s.sql", "bytes": %s, "sha256": "%s"}' "$STAMP" "$USERS_BYTES" "$USERS_SHA" || printf 'null'),
  "key_counts": {$KEY_JSON},
  "table_counts": {$TABLE_JSON}
}
EOF

# --- publicacao --------------------------------------------------------------
pub() { mv -f "$1" "$OUT_DIR/${1##*/}"; }
printf '%s  %s\n' "$DUMP_SHA" "db-canary-$STAMP.sql.gz" >"$DUMP.sha256"
[ -n "$USERS" ] && printf '%s  %s\n' "$USERS_SHA" "db-users-$STAMP.sql" >"$USERS.sha256"
printf '%s  %s\n' "$(sha_of "$META")" "db-meta-$STAMP.json" >"$META.sha256"
pub "$DUMP"; pub "$DUMP.sha256"
[ -n "$USERS" ] && { pub "$USERS"; pub "$USERS.sha256"; }
pub "$META"; pub "$META.sha256"

# --- rotacao -----------------------------------------------------------------
declare -A KEEPST=()
while IFS= read -r s; do [ -n "$s" ] && KEEPST[$s]=1; done < <(stamps_desc | kept_stamps)
removed=0
while IFS= read -r s; do
  [ -n "$s" ] || continue
  [ -n "${KEEPST[$s]:-}" ] && continue
  while IFS= read -r f; do [ -n "$f" ] && rm -f "$f"; done < <(files_of_stamp "$s")
  removed=$((removed+1)); log "   rotacao: removido conjunto $s"
done < <(stamps_desc)
[ "$removed" -gt 0 ] || log "   rotacao: nada a remover"

log "== OK $(now) — db-canary-$STAMP.sql.gz  $((DUMP_BYTES/1024)) KiB  sha256=${DUMP_SHA:0:16}…"
log "   tabelas: $TABLES_DUMP  mem: $MEMORY_TABLES  conjuntos retidos: $(stamps_desc | kept_stamps | wc -l)  total: $(du -sh "$OUT_DIR" | cut -f1)"
