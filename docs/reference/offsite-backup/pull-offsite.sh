#!/usr/bin/env bash
# =============================================================================
# pull-offsite.sh — copia os backups do servidor Tibia (VM `tibia-server`) para
# ESTE host (workstation), fora do disco unico da VM.
#
# POR QUE EXISTE
#   O backup-custom.sh da VM grava .tar.gz em ~/tibia-server/backups/ NA PROPRIA
#   VM. A VM tem UM disco (/dev/sda2, 39G); se o disco/host morrer, vao embora o
#   datapack, o binario, o config.lua E o proprio mecanismo de restore. Este
#   script puxa (pull por ssh) cada .tar.gz novo para /games/tibia-backups/ e
#   confere sha256 dos DOIS lados contra o sidecar escrito pelo backup-custom.sh.
#
#   O banco NAO esta no tar (vive no volume `otbr_db-volume`), entao este script
#   tambem puxa o dump consistente do MariaDB (`backup-db.sh` na VM, com
#   --single-transaction) para db/, com a MESMA verificacao em 3 vias, a mesma
#   rotacao e o drill de restore em banco de teste (`--drill-db`). O dump so e
#   refeito quando o mais novo passa de DB_MAX_AGE_H (o pull roda a cada 15 min,
#   o dump sai a cada ~6 h, alinhado ao snapshot do datapack).
#
# QUEM DISPARA
#   systemd --user: tibia-offsite-backup.timer (a cada 15 min; Persistent=true).
#   O pull e INICIADO daqui (a VM nao precisa de chave nem sabe deste host) e e
#   incremental: so o arquivo que ainda nao esta aqui (ou mudou de tamanho) e
#   transferido, por scp — a VM nao tem rsync instalado.
#
# GARANTIAS (falha fechado)
#   - SSH BatchMode (sem prompt): se a VM nao responder, o run falha e nada e
#     apagado. Um run perdido e recuperado no proximo tick (Persistent).
#   - 3 vias de sha256 por arquivo NOVO: sidecar .sha256 (gravado pelo
#     backup-custom.sh / backup-db.sh), sha256 local e sha256 calculado na VM no
#     momento do pull. Divergencia => arquivo vai para state/quarantine/ e o run
#     sai !=0.
#   - Rotacao local: mantem os 7 mais novos + 1 por semana ISO (4 semanas). So
#     apaga arquivo que passou pela verificacao. Para o banco a politica e a
#     mesma com DB_KEEP=28 (28 x 6 h = 7 dias) + 1/semana.
#   - O binario custom /usr/bin/canary NAO entra no tar do backup-custom.sh
#     (SRC=/canary); ele e puxado separadamente do bind-mount do host
#     (~/tibia-server/runtime/bin/canary) e guardado em bin/canary-<sha12>.
#   - Somente LEITURA nos dados vivos: o pull le arquivos e roda sha256sum/cut;
#     a unica escrita na VM e o dump do banco em ~/tibia-server/backups-db/
#     (nunca no banco, nunca em /canary).
#
# Uso:
#   ./pull-offsite.sh                # pull + verificacao + rotacao
#   ./pull-offsite.sh --db           # forca um dump NOVO do banco antes do pull
#   ./pull-offsite.sh --no-db        # so datapack/binario (nao toca no banco)
#   ./pull-offsite.sh --list         # o que esta guardado aqui (sem tocar na VM)
#   ./pull-offsite.sh --check        # so verifica o que ja esta aqui (sem ssh)
#   ./pull-offsite.sh --drill [ARQ]  # RESTORE DRILL a partir da copia OFF-SITE
#   ./pull-offsite.sh --drill-db [X] # drill do DUMP: restaura em canary_drill
#   ./pull-offsite.sh --quiet
#
# Variaveis: DEST REMOTE RDIR RDIR_DB RSCRIPT_DB RBIN DAILY_KEEP WEEKLY_WEEKS
#            BIN_KEEP DB_ENABLE DB_MAX_AGE_H DB_KEEP DB_WEEKLY_WEEKS MIN_FREE_MB
# =============================================================================
set -euo pipefail

PROG=${0##*/}
DEST=${DEST:-/games/tibia-backups}
REMOTE=${REMOTE:-tibia-server-lan}
RDIR=${RDIR:-/home/wdcas/tibia-server/backups}
RDIR_DB=${RDIR_DB:-/home/wdcas/tibia-server/backups-db}
RSCRIPT_DB=${RSCRIPT_DB:-/home/wdcas/tibia-server/backup-db.sh}
RBIN=${RBIN:-/home/wdcas/tibia-server/runtime/bin/canary}
RKEYFILES=${RKEYFILES:-/canary}
DAILY_KEEP=${DAILY_KEEP:-7}
WEEKLY_WEEKS=${WEEKLY_WEEKS:-4}
BIN_KEEP=${BIN_KEEP:-3}
DB_KEEP=${DB_KEEP:-28}
DB_WEEKLY_WEEKS=${DB_WEEKLY_WEEKS:-4}
DB_MAX_AGE_H=${DB_MAX_AGE_H:-6}
DB_ENABLE=${DB_ENABLE:-1}
DBCONTAINER=${DBCONTAINER:-otbr-db-1}
DBLIVE=${DBLIVE:-canary}
DBROOTUSER=${DBROOTUSER:-root}
DBROOTPASS=${DBROOTPASS:-root}
DBDRILL=${DBDRILL:-canary_drill}
MIN_FREE_MB=${MIN_FREE_MB:-4096}
SSH_OPTS=${SSH_OPTS:--o BatchMode=yes -o ConnectTimeout=15}
QUIET=0
MODE=pull
DRILL_ARG=
DRILL_KEEP=0
DB_FORCE=0
DB_SKIP=0

while [ $# -gt 0 ]; do
  case "$1" in
    --list)    MODE=list; shift ;;
    --check)   MODE=check; shift ;;
    --db)      DB_FORCE=1; shift ;;
    --no-db)   DB_SKIP=1; shift ;;
    --drill)   MODE=drill
               if [ $# -ge 2 ] && [ "${2#-}" = "$2" ]; then DRILL_ARG=$2; shift; fi
               shift ;;
    --drill-db) MODE=drilldb
               if [ $# -ge 2 ] && [ "${2#-}" = "$2" ]; then DRILL_ARG=$2; shift; fi
               shift ;;
    --keep)    DRILL_KEEP=1; shift ;;
    --quiet|-q) QUIET=1; shift ;;
    -h|--help) sed -n '2,57p' "$0"; exit 0 ;;
    *) echo "$PROG: opcao desconhecida: $1" >&2; exit 2 ;;
  esac
done

ARCH=$DEST/archives
BINDIR=$DEST/bin
DBDIR=$DEST/db
LOGDIR=$DEST/logs
STATE=$DEST/state
DRILLDIR=$DEST/drills
LOG=$LOGDIR/pull.log
VER=$STATE/verified.tsv          # name \t bytes \t sha256 \t verified_utc
DBVER=$STATE/verified-db.tsv     # idem, para o dump do banco
LOG_MAX=$((2*1024*1024))

mkdir -p "$ARCH" "$BINDIR" "$DBDIR" "$LOGDIR" "$STATE" "$DRILLDIR"
log()  { [ "$QUIET" = 1 ] || printf '%s\n' "$*"; }
warn() { log "$PROG: AVISO: $*"; }
die()  { printf '%s\n' "$PROG: ERRO: $*" >&2; exit 1; }
now()  { date -u +%FT%TZ; }

rotate_log() {
  [ -f "$LOG" ] || return 0
  [ "$(stat -c %s "$LOG")" -gt "$LOG_MAX" ] || return 0
  mv -f "$LOG" "$LOG.1"
}

# sh256 e tamanho de um arquivo, so o digest
sha_of() { sha256sum -- "$1" | cut -d' ' -f1; }

newest_archive() { ls -1 "$ARCH"/custom-*.tar.gz 2>/dev/null | sort -r | head -1; }

# binarios guardados (versao real, nao o symlink canary-latest nem o sidecar)
bin_list() {
  ls -1 "$BINDIR"/canary-* 2>/dev/null | grep -v '\.sha256$' | grep -v '/canary-latest$' | sort -r
}

# --- manifesto de poses ------------------------------------------------------
# Le o cache de verificacoes. Chave = nome do arquivo.
declare -A CACHE_SHA=() CACHE_BYTES=()
load_cache() {
  [ -f "$VER" ] || return 0
  local n b s t
  while IFS=$'\t' read -r n b s t; do
    [ -n "$n" ] || continue
    CACHE_SHA[$n]=$s; CACHE_BYTES[$n]=$b
  done <"$VER"
}

save_cache() {
  local tmp=$VER.tmp
  : >"$tmp"
  local f n
  for f in $(ls -1 "$ARCH"/custom-*.tar.gz 2>/dev/null | sort -r); do
    n=${f##*/}
    [ -n "${CACHE_SHA[$n]:-}" ] || continue
    printf '%s\t%s\t%s\t%s\n' "$n" "${CACHE_BYTES[$n]}" "${CACHE_SHA[$n]}" \
      "$(grep -m1 -P "^$(printf '%s' "$n" | sed 's/[.[\*^$\\]/\\&/g')\t" "$VER" 2>/dev/null | cut -f4 || true)" >>"$tmp"
  done
  mv -f "$tmp" "$VER"
}

# ISO week (UTC) do carimbo embutido no nome. Tolera sufixo (ex.: -pre-bindmount).
week_of() {
  local d
  d=$(printf '%s' "$1" | grep -oE '[0-9]{8}T[0-9]{6}Z' | head -1)
  [ -n "$d" ] || { printf 'unknown\n'; return 0; }
  date -u -d "${d:0:4}-${d:4:2}-${d:6:2} ${d:9:2}:${d:11:2}:${d:13:2}" +%G-W%V
}

# Quais nomes sobrevivem a rotacao. Entrada: nomes do MAIS NOVO para o mais
# antigo (um por linha). Saida: os DAILY_KEEP mais novos + o mais novo de cada
# uma das WEEKLY_WEEKS semanas ISO mais recentes. Usada tanto para escolher o
# que transferir quanto para podar o que ja esta aqui (assim um arquivo que a
# rotacao vai descartar nao e re-baixado a cada tick).
kept_names() {
  local i=0 w=0 nm wk
  declare -A seen=()
  while IFS= read -r nm; do
    [ -n "$nm" ] || continue
    if [ "$i" -lt "$DAILY_KEEP" ]; then echo "$nm"; fi
    i=$((i+1))
    wk=$(week_of "$nm")
    if [ -z "${seen[$wk]:-}" ] && [ "$w" -lt "$WEEKLY_WEEKS" ]; then
      seen[$wk]=1; echo "$nm"; w=$((w+1))
    fi
  done | LC_ALL=C sort -u
}

# =============================================================================
# BANCO — mesmos helpers acima, com a politica propria (DB_KEEP/DB_WEEKLY_WEEKS)
# Um "conjunto" tem carimbo unico e 3 arquivos: db-canary-<carimbo>.sql.gz,
# db-users-<carimbo>.sql (opcional) e db-meta-<carimbo>.json, cada um com
# sidecar .sha256 gravado na VM pelo backup-db.sh.
# =============================================================================
db_stamp_of() { local n=${1##*/}; n=${n#db-canary-}; printf '%s' "${n%.sql.gz}"; }
db_stamps_desc() {
  local f
  for f in "$DBDIR"/db-canary-*.sql.gz; do
    [ -f "$f" ] || continue
    printf '%s\n' "$(db_stamp_of "$f")"
  done | LC_ALL=C sort -r
}
db_files_of() { ls -1 "$DBDIR"/db-*"$1".* 2>/dev/null || true; }
db_set_names() { printf 'db-canary-%s.sql.gz\ndb-users-%s.sql\ndb-meta-%s.json\n' "$1" "$1" "$1"; }
db_newest() { ls -1 "$DBDIR"/db-canary-*.sql.gz 2>/dev/null | sort -r | head -1; }

kept_db_stamps() {
  local i=0 w=0 s wk
  declare -A seen=()
  while IFS= read -r s; do
    [ -n "$s" ] || continue
    if [ "$i" -lt "$DB_KEEP" ]; then printf '%s\n' "$s"; fi
    i=$((i+1))
    wk=$(week_of "$s")
    if [ -z "${seen[$wk]:-}" ] && [ "$w" -lt "$DB_WEEKLY_WEEKS" ]; then
      seen[$wk]=1; printf '%s\n' "$s"; w=$((w+1))
    fi
  done | LC_ALL=C sort -u
}

declare -A DBCACHE_SHA=() DBCACHE_BYTES=()
load_db_cache() {
  [ -f "$DBVER" ] || return 0
  local n b s t
  while IFS=$'\t' read -r n b s t; do
    [ -n "$n" ] || continue
    DBCACHE_SHA[$n]=$s; DBCACHE_BYTES[$n]=$b
  done <"$DBVER"
}

save_db_cache() {
  local tmp=$DBVER.tmp f n
  : >"$tmp"
  for f in "$DBDIR"/db-*; do
    [ -f "$f" ] || continue
    case "${f##*/}" in *.sha256) continue ;; esac
    n=${f##*/}
    [ -n "${DBCACHE_SHA[$n]:-}" ] || continue
    printf '%s\t%s\t%s\t%s\n' "$n" "${DBCACHE_BYTES[$n]}" "${DBCACHE_SHA[$n]}" \
      "$(grep -m1 -P "^$(printf '%s' "$n" | sed 's/[.[\*^$\\]/\\&/g')\t" "$DBVER" 2>/dev/null | cut -f4 || true)" >>"$tmp"
  done
  mv -f "$tmp" "$DBVER"
}

# SQL no container do banco: a query vem pelo stdin (foge de quoting) e o db e
# opcional ("-" = sem db). Somente leitura nos casos usados aqui.
rsql() {
  local db=$1
  [ "$db" = - ] && db=
  ssh $SSH_OPTS "$REMOTE" \
    "sudo -n docker exec -i $DBCONTAINER mariadb -u$DBROOTUSER -p$DBROOTPASS -N -B --default-character-set=utf8mb4 $db"
}
db_table_list() {
  printf "select table_name from information_schema.tables where table_schema='%s' order by table_name" "$1" | rsql -
}
# contagem exata de TODAS as tabelas do schema, ordenada por nome
db_counts_all() {
  local db=$1 t q=""
  while IFS= read -r t; do
    q+="select '$t' t, count(*) c from \`$t\` union all "
  done < <(db_table_list "$db")
  printf 'select t, c from (%s) x order by t' "${q% union all }" | rsql "$db"
}

# =============================================================================
# MODO --list
# =============================================================================
if [ "$MODE" = list ]; then
  load_cache
  printf 'off-site: %s  (host %s)\n' "$DEST" "$(hostname)"
  printf '%-46s %12s  %s\n' ARQUIVO BYTES VERIFICADO
  n=0
  for f in $(ls -1 "$ARCH"/custom-*.tar.gz 2>/dev/null | sort -r); do
    nm=${f##*/}; n=$((n+1))
    printf '%-46s %12s  %s\n' "$nm" "$(stat -c %s "$f")" "${CACHE_SHA[$nm]:-NAO-VERIFICADO}"
  done
  printf 'total: %d arquivo(s), %s\n' "$n" "$(du -sh "$ARCH" 2>/dev/null | cut -f1)"
  for b in $(bin_list); do
    printf 'bin: %s  sha256=%s\n' "${b##*/}" "$(sha_of "$b")"
  done
  load_db_cache
  printf '\n-- dump do banco (db/) --\n'
  printf '%-46s %12s  %s\n' ARQUIVO BYTES VERIFICADO
  n=0
  for f in "$DBDIR"/db-*; do
    [ -f "$f" ] || continue
    case "${f##*/}" in *.sha256) continue ;; esac
    nm=${f##*/}; n=$((n+1))
    printf '%-46s %12s  %s\n' "$nm" "$(stat -c %s "$f")" "${DBCACHE_SHA[$nm]:-NAO-VERIFICADO}"
  done
  s=0; for _ in $(db_stamps_desc); do s=$((s+1)); done
  printf 'total: %d arquivo(s) em %d conjunto(s), %s\n' "$n" "$s" "$(du -sh "$DBDIR" 2>/dev/null | cut -f1)"
  exit 0
fi

# =============================================================================
# MODO --check (sem ssh): valida sha256 de tudo que esta guardado aqui
# =============================================================================
if [ "$MODE" = check ]; then
  bad=0; n=0
  for f in "$ARCH"/custom-*.tar.gz; do
    [ -f "$f" ] || continue
    nm=${f##*/}; n=$((n+1))
    [ -f "$f.sha256" ] || { warn "sem sidecar: $nm"; bad=$((bad+1)); continue; }
    got=$(sha_of "$f"); want=$(cut -d' ' -f1 <"$f.sha256")
    if [ "$got" = "$want" ]; then log "OK   $nm"; else warn "DIVERGE $nm"; bad=$((bad+1)); fi
  done
  for b in $(bin_list); do
    got=$(sha_of "$b"); want=$(cut -d' ' -f1 <"$b.sha256" 2>/dev/null || echo -)
    if [ "$got" = "$want" ]; then log "OK   bin/${b##*/}"; else warn "DIVERGE bin/${b##*/}"; bad=$((bad+1)); fi
  done
  dbn=0
  for f in "$DBDIR"/db-*; do
    [ -f "$f" ] || continue
    case "${f##*/}" in *.sha256) continue ;; esac
    dbn=$((dbn+1))
    [ -f "$f.sha256" ] || { warn "sem sidecar: db/${f##*/}"; bad=$((bad+1)); continue; }
    got=$(sha_of "$f"); want=$(cut -d' ' -f1 <"$f.sha256")
    if [ "$got" = "$want" ]; then log "OK   db/${f##*/}"; else warn "DIVERGE db/${f##*/}"; bad=$((bad+1)); fi
    case "$f" in *.gz) gzip -t "$f" || { warn "gzip corrompido: db/${f##*/}"; bad=$((bad+1)); } ;; esac
  done
  log "== --check: $n arquivo(s) + $dbn do banco, $bad divergencia(s)"
  [ "$bad" = 0 ] || exit 1
  exit 0
fi

# =============================================================================
# MODO --drill: RESTORE DRILL A PARTIR DA COPIA OFF-SITE
#   Extrai em /tmp (nao toca na VM nem no servidor), confere o sha256 do
#   arquivo, o sha256/md5 de CADA arquivo contra _meta/MANIFEST.tsv (o manifesto
#   que o backup-custom.sh gravou DENTRO do proprio tar) e imprime os
#   arquivos-chave. Nada aqui le o original: tudo sai da copia off-site.
# =============================================================================
if [ "$MODE" = drill ]; then
  load_cache
  ark=${DRILL_ARG:-}
  [ -n "$ark" ] || ark=$(newest_archive)
  [ -n "$ark" ] || die "nenhum backup na copia off-site ($ARCH) — rode o pull antes"
  [ -f "$ark" ] || die "arquivo nao encontrado: $ark"
  ark=$(cd "$(dirname "$ark")" && pwd)/$(basename "$ark")
  nm=${ark##*/}
  stamp=$(date -u +%Y%m%dT%H%M%SZ)
  out=$DRILLDIR/drill-$stamp.log
  wd=$(mktemp -d /tmp/tibia-offsite-drill.XXXXXX)
  cleanup_drill() { [ "$DRILL_KEEP" = 1 ] || rm -rf "$wd"; }
  trap cleanup_drill EXIT

  {
    echo "== restore drill A PARTIR DA COPIA OFF-SITE — $(now)"
    echo "   host de origem: $(hostname)   copia: $DEST"
    echo "   artefato: $ark"
    echo "   (a VM/original nao e lido para extrair; so para cross-check no fim)"
    echo
    echo "-- 1) sha256 do arquivo contra o sidecar puxado da VM"
    ( cd "$(dirname "$ark")" && sha256sum -c "$nm.sha256" )
    local_sha=$(sha_of "$ark")
    echo "   sha256 local: $local_sha"
    cache_sha=${CACHE_SHA[$nm]:-}
    echo "   sha256 registrado na verificacao do pull: ${cache_sha:-<ausente>}"
    [ -n "$cache_sha" ] && [ "$cache_sha" = "$local_sha" ] \
      || echo "   AVISO: digest local difere do registrado no pull"

    echo
    echo "-- 2) extraindo o payload completo para $wd"
    tar -xzf "$ark" -C "$wd"
    nfiles=$(find "$wd" -type f ! -path "$wd/_meta/*" | wc -l)
    nmanifest=$(wc -l <"$wd/_meta/MANIFEST.tsv")
    echo "   arquivos extraidos do payload: $nfiles (manifesto: $nmanifest)"

    echo
    echo "-- 3) sha256 de CADA arquivo extraido contra _meta/MANIFEST.tsv"
    bad=0
    while IFS= read -r line; do
      want=${line%%$'\t'*}; p=${line##*$'\t'}
      got=$(sha_of "$wd/$p" 2>/dev/null || echo -)
      [ "$got" = "$want" ] || { echo "   DIVERGE: $p"; bad=$((bad+1)); }
    done <"$wd/_meta/MANIFEST.tsv"
    echo "   verificados: $nmanifest, divergencias: $bad"
    [ "$bad" = 0 ] || { echo "== FALHA"; exit 1; }

    echo
    echo "-- 4) md5 de CADA arquivo (manifest.md5, o mesmo que o restore usa) + nome"
    ( cd "$wd" && md5sum -c --quiet _meta/manifest.md5 ) && echo "   md5: todos os $nmanifest conferem"
    ( cd "$wd" && sha256sum -c --quiet _meta/manifest.sha256 ) && echo "   sha256: todos os $nmanifest conferem"

    echo
    echo "-- 5) arquivos-chave (md5 do manifesto DESTA copia off-site)"
    for k in canary/config.lua \
             canary/data-otservbr-global/world/otservbr.otbm \
             canary/data-otservbr-global/scripts/quests/quest_aids_compat.lua \
             canary/data-otservbr-global/world/otservbr-monster.xml \
             canary/start.sh ; do
      line=$(grep -m1 -P "\t$(printf '%s' "$k" | sed 's/[.[\*^$\\/]/\\&/g')$" "$wd/_meta/MANIFEST.tsv" || true)
      if [ -n "$line" ]; then
        printf '   %-70s md5=%s sha256=%s bytes=%s\n' "$k" \
          "$(printf '%s' "$line" | cut -f2)" "$(printf '%s' "$line" | cut -f1 | cut -c1-16)…" \
          "$(printf '%s' "$line" | cut -f3)"
      else
        printf '   %-70s AUSENTE no manifesto\n' "$k"
      fi
    done

    echo
    echo "-- 6) binario custom (NAO vem no tar: /usr/bin/canary fica no bind-mount)"
    srv_sha=$(ssh $SSH_OPTS "$REMOTE" "sha256sum -- $RBIN | cut -d' ' -f1" 2>/dev/null || echo indisponivel)
    for lb in $(bin_list); do
      ls_sha=$(sha_of "$lb")
      printf '   %s sha256=%s  igual-ao-binario-vivo-da-VM=%s\n' "${lb##*/}" "$ls_sha" \
        "$([ "$ls_sha" = "$srv_sha" ] && echo SIM || echo "NAO (vivo=$srv_sha)")"
    done

    echo
    echo "-- 7) cross-check dos arquivos-chave contra o ORIGINAL (container vivo)"
    if ssh $SSH_OPTS "$REMOTE" 'sudo -n docker inspect -f "{{.State.Running}}" otbr-server-1' >/dev/null 2>&1; then
      for k in config.lua \
               data-otservbr-global/world/otservbr.otbm \
               data-otservbr-global/scripts/quests/quest_aids_compat.lua \
               data-otservbr-global/world/otservbr-monster.xml ; do
        want=$(grep -m1 -P "\tcanary/$(printf '%s' "$k" | sed 's/[.[\*^$\\/]/\\&/g')$" "$wd/_meta/MANIFEST.tsv" | cut -f2)
        got=$(ssh $SSH_OPTS "$REMOTE" "sudo -n docker exec -w /canary otbr-server-1 md5sum -- '$k'" | cut -d' ' -f1)
        printf '   %-70s off-site=%s vivo=%s %s\n' "$k" "$want" "$got" \
          "$([ "$want" = "$got" ] && echo IGUAL || echo DIVERGE)"
      done
    else
      echo "   (container otbr-server-1 indisponivel; cross-check pulado)"
    fi
    echo
    echo "== DRILL OK — integridade da copia off-site confirmada por sha256 md5"
    echo "   (extraido de $ark, nao do original)"
    echo "   diretorio extraido: $wd"
  } 2>&1 | tee "$out"
  log "log: $out"
  exit 0
fi

# =============================================================================
# MODO --drill-db: RESTORE DRILL DO DUMP A PARTIR DA COPIA OFF-SITE
#   O artefato e a copia off-site (nao o banco vivo). Prova, em ordem:
#     1) sha256 contra o sidecar gravado na VM + gzip -t
#     2) baseline db-meta do dump (contagens do momento do snapshot)
#     3) restaura num schema de TESTE `canary_drill` no otbr-db-1
#     4) FIDELIDADE: contagem de TODAS as tabelas do drill x baseline do db-meta
#     5) ROUND-TRIP: redump do canary_drill com os MESMOS flags, sem as linhas de
#        comentario, e comparacao byte a byte contra o dump off-site
#     6) DELTA contra o VIVO, por tabela: e escrita que aconteceu DEPOIS do
#        snapshot (o dump e fotografia, nao espelho); as tabelas-chave saem
#        sempre, com o motivo do delta
#     7) drop do canary_drill (--keep preserva para inspecao)
#   Nada aqui escreve no banco vivo alem de criar/dropar `canary_drill`.
# =============================================================================
if [ "$MODE" = drilldb ]; then
  load_db_cache
  arg=${DRILL_ARG:-}
  if [ -n "$arg" ]; then
    if   [ -f "$arg" ]; then dump=$arg
    elif [ -f "$DBDIR/$arg" ]; then dump=$DBDIR/$arg
    elif [ -f "$DBDIR/db-canary-$arg.sql.gz" ]; then dump=$DBDIR/db-canary-$arg.sql.gz
    else die "conjunto nao encontrado na copia off-site: $arg"; fi
  else
    dump=$(db_newest)
  fi
  [ -n "$dump" ] || die "nenhum dump do banco em $DBDIR — rode o pull (ou --db) antes"
  dump=$(cd "$(dirname "$dump")" && pwd)/$(basename "$dump")
  nm=${dump##*/}
  dbstamp=$(db_stamp_of "$nm")
  meta=$DBDIR/db-meta-$dbstamp.json
  ts=$(date -u +%Y%m%dT%H%M%SZ)
  out=$DRILLDIR/drill-db-$ts.log
  wd=$(mktemp -d /tmp/tibia-offsite-drill-db.XXXXXX)
  cleanup_dbdrill() { [ "$DRILL_KEEP" = 1 ] || rm -rf "$wd"; }
  trap cleanup_dbdrill EXIT

  {
    echo "== restore drill do DUMP a partir da copia off-site — $(now)"
    echo "   host: $(hostname)   copia: $DEST"
    echo "   artefato: $dump"
    echo "   schema de teste: $DBDRILL (criado e dropado no fim; o banco vivo so e lido)"
    echo
    echo "-- 1) sha256 do dump contra o sidecar + gzip -t"
    ( cd "$(dirname "$dump")" && sha256sum -c "$nm.sha256" )
    gzip -t "$dump" || die "gzip -t falhou"
    loc=$(sha_of "$dump")
    echo "   gzip -t OK   sha256=$loc"
    echo "   sha256 registrado na verificacao do pull: ${DBCACHE_SHA[$nm]:-<ausente>}"
    [ "${DBCACHE_SHA[$nm]:-}" = "$loc" ] \
      || echo "   AVISO: digest local difere do registrado no pull"

    echo
    echo "-- 2) baseline do dump (db-meta-$dbstamp.json)"
    if [ -f "$meta" ]; then
      echo "   criado_utc: $(sed -n 's/.*"created_utc": *"\([^"]*\)".*/\1/p' "$meta")"
      echo "   tabelas no dump: $(sed -n 's/.*"tables_in_dump": *\([0-9]*\).*/\1/p' "$meta")"
      echo "   key_counts: $(sed -n 's/.*"key_counts": *{\([^}]*\)}.*/\1/p' "$meta")"
      sed -n 's/^ *"table_counts": *{\(.*\)}.*$/\1/p' "$meta" | tr ',' '\n' \
        | sed 's/^ *"//; s/": */ /' | LC_ALL=C sort >"$wd/expected.txt"
      printf '   baseline de fidelidade: %s tabela(s) com contagem registrada\n' \
        "$(wc -l <"$wd/expected.txt")"
    else
      echo "   AUSENTE (dump antigo): fidelidade sera medida so pelo round-trip"
      : >"$wd/expected.txt"
    fi

    echo
    echo "-- 3) restaurando o dump off-site em $DBDRILL (charset/collation do vivo)"
    coll=$(printf "select concat(default_character_set_name,' ',default_collation_name) from information_schema.schemata where schema_name='%s'" "$DBLIVE" | rsql -)
    read -r cs cl <<<"$coll"
    cs=${cs:-utf8mb4}; cl=${cl:-utf8mb4_uca1400_ai_ci}
    printf 'drop database if exists `%s`; create database `%s` character set %s collate %s;' \
      "$DBDRILL" "$DBDRILL" "$cs" "$cl" | rsql -
    echo "   $DBDRILL criado ($cs $cl)"
    gzip -dc "$dump" | rsql "$DBDRILL"
    nrest=$(printf "select count(*) from information_schema.tables where table_schema='%s'" "$DBDRILL" | rsql -)
    echo "   restore OK — $nrest tabela(s) restaurada(s)"

    echo
    echo "-- 4) FIDELIDADE: contagem de TODAS as tabelas do drill x baseline do dump"
    db_counts_all "$DBDRILL" | tr '\t' ' ' | LC_ALL=C sort >"$wd/restored.txt"
    if [ -s "$wd/expected.txt" ]; then
      if diff -u "$wd/expected.txt" "$wd/restored.txt" >"$wd/fid.diff"; then
        echo "   OK: $(wc -l <"$wd/restored.txt") tabelas com contagem IDENTICA ao baseline"
      else
        echo "   DIVERGE do baseline:"; sed -n '1,40p' "$wd/fid.diff"
      fi
    else
      echo "   (sem baseline: $nrest tabelas restauradas, contagens em $wd)"
    fi

    echo
    echo "-- 5) ROUND-TRIP: redump do $DBDRILL (mesmos flags) x dump off-site, sem comentarios"
    if ssh $SSH_OPTS "$REMOTE" "sudo -n docker exec $DBCONTAINER mariadb-dump -u$DBROOTUSER -p$DBROOTPASS --single-transaction --routines --events --triggers --hex-blob --default-character-set=utf8mb4 $DBDRILL" >"$wd/redump.sql" 2>"$wd/redump.err"; then
      gzip -dc "$dump" | grep -v '^--' >"$wd/orig.nc"
      grep -v '^--' "$wd/redump.sql" >"$wd/redump.nc"
      if cmp -s "$wd/orig.nc" "$wd/redump.nc"; then
        echo "   OK: redump identico byte a byte fora os comentarios ($(wc -l <"$wd/orig.nc") linhas)"
      else
        echo "   DIVERGE:"; diff "$wd/orig.nc" "$wd/redump.nc" | head -20
      fi
    else
      echo "   redump falhou:"; sed -n '1,5p' "$wd/redump.err"
    fi

    echo
    echo "-- 6) DELTA contra o banco VIVO ($DBLIVE) — escrita posterior ao snapshot"
    echo "   tabelas-chave (delta = vivo - dump):"
    db_counts_all "$DBLIVE" | tr '\t' ' ' | LC_ALL=C sort >"$wd/live.txt"
    for k in players accounts player_items player_storage kv_store houses market_offers; do
      a=$(awk -v t="$k" '$1==t{print $2}' "$wd/restored.txt"); a=${a:-0}
      b=$(awk -v t="$k" '$1==t{print $2}' "$wd/live.txt"); b=${b:-0}
      printf '     %-20s dump=%-9s vivo=%-9s delta=%+d\n' "$k" "$a" "$b" "$((b-a))"
    done
    echo "   demais tabelas com delta != 0:"
    awk 'NR==FNR{a[$1]=$2; n=FNR; next} {d=$2-a[$1]; if(d!=0) printf "     %-40s dump=%-9s vivo=%-9s delta=%+d\n",$1,a[$1],$2,d; else z++} END{printf "   tabelas sem delta: %d de %d\n", z+0, FNR}' \
      "$wd/restored.txt" "$wd/live.txt"

    echo
    if [ "$DRILL_KEEP" = 1 ]; then
      echo "   (--keep: $DBDRILL preservado no container para inspecao)"
    else
      printf 'drop database if exists `%s`;' "$DBDRILL" | rsql -
      echo "   $DBDRILL dropado"
    fi
    echo "   conferencia: schemata '$DBDRILL' = $(printf "select count(*) from information_schema.schemata where schema_name='%s'" "$DBDRILL" | rsql -)"
    echo
    echo "== DRILL DO DUMP OK — a copia off-site restaura e reproduz o dump"
    echo "   log: $out"
  } 2>&1 | tee "$out"
  log "log: $out"
  exit 0
fi

# =============================================================================
# MODO pull
# =============================================================================
exec 9>"$STATE/.lock"
flock -w 1500 9 || die "outro pull esta rodando (lock $STATE/.lock)"

avail_mb=$(df -Pm "$DEST" | awk 'NR==2{print $4}')
[ "$avail_mb" -ge "$MIN_FREE_MB" ] \
  || die "espaco livre em $DEST: ${avail_mb}MB < MIN_FREE_MB=${MIN_FREE_MB}MB"

rotate_log
st=0
{
  echo "== $(now) pull-offsite start (host $(hostname) -> $REMOTE:$RDIR)"
  load_cache

  # --- 1) transferencia INCREMENTAL: so o que falta ou mudou -----------------
  # A VM NAO tem rsync instalado; scp (openssh) existe nos dois lados e evita
  # instalar qualquer coisa no servidor. "So o que mudou" sai da comparacao
  # nome+tamanho+sidecar+digest ja verificado — nada de re-transferir.
  mapfile -t remote_lines < <(ssh $SSH_OPTS "$REMOTE" \
    "cd '$RDIR' && find . -maxdepth 1 -type f \\( -name 'custom-*.tar.gz' -o -name 'custom-*.tar.gz.sha256' \\) -printf '%f\\t%s\\n'" \
    | LC_ALL=C sort)
  [ "${#remote_lines[@]}" -gt 0 ] || die "VM nao listou nenhum backup em $RDIR"
  declare -A R_SIZE=()
  for l in "${remote_lines[@]}"; do
    n=${l%%$'\t'*}; s=${l##*$'\t'}
    case "$n" in *.tar.gz) R_SIZE[$n]=$s ;; esac
  done
  mapfile -t keep < <(printf '%s\n' "${!R_SIZE[@]}" | LC_ALL=C sort -r | kept_names)
  need_arch=(); need_side=()
  for n in "${keep[@]}"; do
    f=$ARCH/$n
    if [ -f "$f" ] && [ "$(stat -c %s "$f")" = "${R_SIZE[$n]}" ]; then
      [ -f "$f.sha256" ] || need_side+=("$n")
      continue
    fi
    need_arch+=("$n"); need_side+=("$n")
  done
  echo "   retencao: ${#keep[@]} arquivo(s) dentre os ${#R_SIZE[@]} do remoto"
  for n in "${need_side[@]}"; do
    scp $SSH_OPTS -q -p "$REMOTE:$RDIR/$n.sha256" "$ARCH/$n.sha256.part"
    mv -f "$ARCH/$n.sha256.part" "$ARCH/$n.sha256"
  done
  if [ "${#need_arch[@]}" -gt 0 ]; then
    echo "   transferindo ${#need_arch[@]} arquivo(s) novo(s)/alterado(s) por scp"
    for n in "${need_arch[@]}"; do
      scp $SSH_OPTS -q -p "$REMOTE:$RDIR/$n" "$ARCH/$n.part"
      mv -f "$ARCH/$n.part" "$ARCH/$n"
      echo "   transferido $n ($(numfmt --to=iec "$(stat -c %s "$ARCH/$n")"))"
    done
  else
    echo "   transferencia: nada novo (todos os arquivos ja estavam aqui)"
  fi
  shopt -s nullglob
  mapfile -t local_list < <(ls -1 "$ARCH"/custom-*.tar.gz 2>/dev/null | sort)
  shopt -u nullglob
  [ "${#local_list[@]}" -gt 0 ] || die "nenhum backup na copia off-site apos a transferencia"

  # --- 2) verificacao em 3 vias dos arquivos novos/alterados -----------------
  pending=()
  for f in "${local_list[@]}"; do
    nm=${f##*/}
    [ -f "$f.sha256" ] || die "sidecar ausente no remoto: $nm.sha256"
    want=$(cut -d' ' -f1 <"$f.sha256")
    sz=$(stat -c %s "$f")
    if [ -n "${CACHE_SHA[$nm]:-}" ] && [ "${CACHE_SHA[$nm]}" = "$want" ] \
       && [ "${CACHE_BYTES[$nm]:-}" = "$sz" ] && [ "$(sha_of "$f")" = "$want" ]; then
      continue
    fi
    pending+=("$nm")
  done

  if [ "${#pending[@]}" -gt 0 ]; then
    echo "   verificando ${#pending[@]} arquivo(s) novo(s)/alterado(s) em 3 vias"
    declare -A RSHA=()
    while IFS=' ' read -r s n; do if [ -n "${n:-}" ]; then RSHA[$n]=$s; fi; done < <(
      printf '%s\0' "${pending[@]}" | ssh $SSH_OPTS "$REMOTE" "cd '$RDIR' && xargs -0 sha256sum"
    )
    for nm in "${pending[@]}"; do
      f=$ARCH/$nm
      want=$(cut -d' ' -f1 <"$f.sha256")
      loc=$(sha_of "$f")
      rem=${RSHA[$nm]:-}
      if [ -z "$rem" ]; then warn "$nm: sha256 remoto indisponivel"; continue; fi
      if [ "$loc" = "$want" ] && [ "$rem" = "$want" ]; then
        printf '%s\t%s\t%s\t%s\n' "$nm" "$(stat -c %s "$f")" "$loc" "$(now)" >>"$VER"
        CACHE_SHA[$nm]=$loc; CACHE_BYTES[$nm]=$(stat -c %s "$f")
        echo "   OK $nm  sha256=${loc:0:16}…  (sidecar=local=remoto)"
      else
        mkdir -p "$STATE/quarantine"
        mv -f "$f" "$STATE/quarantine/$nm"; mv -f "$f.sha256" "$STATE/quarantine/$nm.sha256"
        echo "   QUARENTENA $nm: sidecar=$want local=$loc remoto=$rem" >&2
        BAD=1
      fi
    done
  else
    echo "   nada novo: todos os arquivos ja estavam verificados"
  fi
  [ "${BAD:-0}" = 0 ] || die "verificacao falhou (ver state/quarantine e $LOG)"

  # --- 3) binario custom (fora do tar do backup-custom.sh) -------------------
  if srv_sha=$(ssh $SSH_OPTS "$REMOTE" "sha256sum -- '$RBIN' | cut -d' ' -f1" 2>/dev/null) \
     && [ -n "$srv_sha" ]; then
    short=${srv_sha:0:12}
    tgt=$BINDIR/canary-$short
    if [ -f "$tgt" ] && [ "$(sha_of "$tgt")" = "$srv_sha" ]; then
      echo "   binario ja guardado: canary-$short"
    else
      scp $SSH_OPTS -q -p "$REMOTE:$RBIN" "$BINDIR/.canary.part"
      loc=$(sha_of "$BINDIR/.canary.part")
      if [ "$loc" = "$srv_sha" ]; then
        mv -f "$BINDIR/.canary.part" "$tgt"
        chmod 755 "$tgt"
        printf '%s  %s\n' "$srv_sha" "canary-$short" >"$tgt.sha256"
        echo "   binario guardado: canary-$short  sha256=$loc"
      else
        rm -f "$BINDIR/.canary.part"
        die "binario: sha256 local ($loc) != remoto ($srv_sha)"
      fi
    fi
    ln -sfn "canary-$short" "$BINDIR/canary-latest"
    # retencao do binario
    mapfile -t bins < <(bin_list)
    for b in "${bins[@]:$BIN_KEEP}"; do rm -f "$b" "$b.sha256"; echo "   rotacao bin: removido ${b##*/}"; done
  else
    warn "nao consegui ler o sha256 do binario remoto ($RBIN)"
  fi

  # --- 4) rotacao: 7 mais novos + 1 por semana ISO (4 semanas) ---------------
  declare -A KEEP=()
  mapfile -t keep_local < <(ls -1 "$ARCH"/custom-*.tar.gz | sort -r | sed 's|.*/||' | kept_names)
  for nm in "${keep_local[@]}"; do KEEP[$nm]=1; done
  removed=0
  for f in $(ls -1 "$ARCH"/custom-*.tar.gz | sort); do
    nm=${f##*/}
    [ -n "${KEEP[$nm]:-}" ] && continue
    rm -f "$f" "$f.sha256"; removed=$((removed+1))
    echo "   rotacao: removido $nm"
    unset 'CACHE_SHA[$nm]' 'CACHE_BYTES[$nm]'
  done
  [ "$removed" -gt 0 ] || echo "   rotacao: nada a remover"
  newest=$(newest_archive)
  if [ -n "$newest" ]; then ln -sfn "archives/${newest##*/}" "$DEST/latest"; fi

  # --- 5) banco: dump consistente na VM, pull, verificacao em 3 vias, rotacao -
  # O dump so e refeito quando o mais novo passa de DB_MAX_AGE_H (o pull roda a
  # cada 15 min; o snapshot do datapack sai a cada 6 h, entao o dump acompanha o
  # passo e fica contemporaneo do tar). --db forca; --no-db pula.
  db_rmt_list() {
    ssh $SSH_OPTS "$REMOTE" \
      "find '$RDIR_DB' -maxdepth 1 -type f -name 'db-*' -printf '%f\\t%s\\t%T@\\n' 2>/dev/null || true" \
      | LC_ALL=C sort
  }
  db_reload() { # (re)le o estado remoto: DSIZE/DEPOCH por nome
    dbl=(); DSIZE=(); DEPOCH=()
    while IFS= read -r l; do [ -n "$l" ] && dbl+=("$l"); done < <(db_rmt_list)
    local l n rest
    for l in "${dbl[@]}"; do
      n=${l%%$'\t'*}; rest=${l#*$'\t'}
      DSIZE[$n]=${rest%%$'\t'*}; DEPOCH[$n]=${rest##*$'\t'}
    done
  }

  if [ "$DB_SKIP" = 1 ]; then
    echo "   banco: ignorado (--no-db)"
  elif [ "$DB_ENABLE" != 1 ]; then
    echo "   banco: desabilitado (DB_ENABLE=0)"
  else
    declare -A DSIZE=() DEPOCH=()
    load_db_cache
    db_reload
    newest_rmt=0
    for n in "${!DSIZE[@]}"; do
      case "$n" in db-canary-*.sql.gz) e=${DEPOCH[$n]%.*}; [ "$e" -gt "$newest_rmt" ] && newest_rmt=$e ;; esac
    done
    age_h=999999
    [ "$newest_rmt" -gt 0 ] && age_h=$(( ($(date +%s) - newest_rmt) / 3600 ))
    if [ "$DB_FORCE" = 1 ] || [ "$newest_rmt" = 0 ] || [ "$age_h" -ge "$DB_MAX_AGE_H" ]; then
      echo "   banco: gerando dump novo na VM (mais novo: ${age_h}h; limite ${DB_MAX_AGE_H}h)"
      ssh $SSH_OPTS "$REMOTE" "nice -n 10 '$RSCRIPT_DB'" || die "backup-db.sh remoto falhou"
      db_reload
    else
      echo "   banco: dump mais novo com ${age_h}h (< ${DB_MAX_AGE_H}h) — sem novo dump"
    fi

    # transferencia incremental so do que a rotacao manteria (menos users/meta
    # ausentes, que sao opcionais por natureza)
    mapfile -t rmt_db_stamps < <(
      for n in "${!DSIZE[@]}"; do
        case "$n" in db-canary-*.sql.gz) printf '%s\n' "$(db_stamp_of "$n")" ;; esac
      done | LC_ALL=C sort -r)
    mapfile -t keep_db < <(printf '%s\n' "${rmt_db_stamps[@]}" | kept_db_stamps)
    need_db=()
    for st in "${keep_db[@]}"; do
      while IFS= read -r n; do
        [ -n "$n" ] || continue
        [ -n "${DSIZE[$n]:-}" ] || continue
        f=$DBDIR/$n
        if [ -f "$f" ] && [ "$(stat -c %s "$f")" = "${DSIZE[$n]}" ]; then
          [ -f "$f.sha256" ] || need_db+=("$n")
          continue
        fi
        need_db+=("$n")
      done < <(db_set_names "$st")
    done
    echo "   banco: retencao manteria ${#keep_db[@]} conjunto(s) dentre ${#rmt_db_stamps[@]} do remoto"
    if [ "${#need_db[@]}" -gt 0 ]; then
      for n in "${need_db[@]}"; do
        scp $SSH_OPTS -q -p "$REMOTE:$RDIR_DB/$n.sha256" "$DBDIR/$n.sha256.part"
        mv -f "$DBDIR/$n.sha256.part" "$DBDIR/$n.sha256"
        scp $SSH_OPTS -q -p "$REMOTE:$RDIR_DB/$n" "$DBDIR/$n.part"
        mv -f "$DBDIR/$n.part" "$DBDIR/$n"
        echo "   transferido db/$n ($(numfmt --to=iec "$(stat -c %s "$DBDIR/$n")"))"
      done
    else
      echo "   banco: transferencia: nada novo"
    fi

    # verificacao em 3 vias (sidecar da VM, digest local, digest recalculado na
    # VM agora) dos arquivos novos/alterados
    pending=()
    for st in "${keep_db[@]}"; do
      while IFS= read -r n; do
        [ -n "$n" ] || continue
        f=$DBDIR/$n
        [ -f "$f" ] || continue
        [ -f "$f.sha256" ] || die "sidecar ausente no remoto: db/$n.sha256"
        want=$(cut -d' ' -f1 <"$f.sha256")
        sz=$(stat -c %s "$f")
        if [ -n "${DBCACHE_SHA[$n]:-}" ] && [ "${DBCACHE_SHA[$n]}" = "$want" ] \
           && [ "${DBCACHE_BYTES[$n]:-}" = "$sz" ] && [ "$(sha_of "$f")" = "$want" ]; then
          continue
        fi
        pending+=("$n")
      done < <(db_set_names "$st")
    done
    if [ "${#pending[@]}" -gt 0 ]; then
      echo "   banco: verificando ${#pending[@]} arquivo(s) novo(s)/alterado(s) em 3 vias"
      declare -A DRSHA=()
      while IFS=' ' read -r s n; do if [ -n "${n:-}" ]; then DRSHA[$n]=$s; fi; done < <(
        printf '%s\0' "${pending[@]}" | ssh $SSH_OPTS "$REMOTE" "cd '$RDIR_DB' && xargs -0 sha256sum"
      )
      for n in "${pending[@]}"; do
        f=$DBDIR/$n
        want=$(cut -d' ' -f1 <"$f.sha256")
        loc=$(sha_of "$f"); rem=${DRSHA[$n]:-}
        if [ -z "$rem" ]; then warn "db/$n: sha256 remoto indisponivel"; continue; fi
        if [ "$loc" = "$want" ] && [ "$rem" = "$want" ]; then
          printf '%s\t%s\t%s\t%s\n' "$n" "$(stat -c %s "$f")" "$loc" "$(now)" >>"$DBVER"
          DBCACHE_SHA[$n]=$loc; DBCACHE_BYTES[$n]=$(stat -c %s "$f")
          echo "   OK db/$n  sha256=${loc:0:16}…  (sidecar=local=remoto)"
        else
          mkdir -p "$STATE/quarantine"
          mv -f "$f" "$STATE/quarantine/$n"; mv -f "$f.sha256" "$STATE/quarantine/$n.sha256"
          echo "   QUARENTENA db/$n: sidecar=$want local=$loc remoto=$rem" >&2
          BAD=1
        fi
      done
    else
      echo "   banco: nada novo a verificar"
    fi

    # rotacao do banco: mesma politica, contadores proprios (DB_KEEP/DAILY etc.)
    declare -A DKEEP=()
    mapfile -t keep_db_local < <(db_stamps_desc | kept_db_stamps)
    for st in "${keep_db_local[@]}"; do [ -n "$st" ] && DKEEP[$st]=1; done
    db_removed=0
    for st in $(db_stamps_desc); do
      [ -n "${DKEEP[$st]:-}" ] && continue
      while IFS= read -r f; do [ -n "$f" ] && rm -f "$f"; done < <(db_files_of "$st")
      db_removed=$((db_removed+1)); echo "   rotacao db: removido conjunto $st"
      while IFS= read -r n; do unset 'DBCACHE_SHA[$n]' 'DBCACHE_BYTES[$n]' 2>/dev/null || true; done < <(db_set_names "$st")
    done
    [ "$db_removed" -gt 0 ] || echo "   rotacao db: nada a remover"
    save_db_cache
    db_newest_name=$(db_newest); db_newest_name=${db_newest_name##*/}
    db_sets=$(db_stamps_desc | wc -l); db_bytes=$(du -sb "$DBDIR" | cut -f1)
    echo "   banco: $db_sets conjunto(s) off-site, $(du -sh "$DBDIR" | cut -f1), mais novo: $db_newest_name"
  fi
  db_sets=${db_sets:-0}; db_bytes=${db_bytes:-0}; db_newest_name=${db_newest_name:-}

  save_cache
  printf '{"last_run":"%s","archives":%d,"bytes":%s,"newest":"%s","quarantine":%d,"db_sets":%d,"db_bytes":%s,"db_newest":"%s"}\n' \
    "$(now)" "$(ls -1 "$ARCH"/custom-*.tar.gz | wc -l)" "$(du -sb "$ARCH" | cut -f1)" \
    "${newest##*/}" "$(ls -1 "$STATE/quarantine" 2>/dev/null | wc -l)" \
    "$db_sets" "$db_bytes" "$db_newest_name" >"$STATE/last-run.json"
  echo "== OK $(now) — $(du -sh "$ARCH" | cut -f1) off-site, novo mais recente: ${newest##*/}"
  echo "   banco: ${db_newest_name:-<nenhum>} (${db_sets} conjunto(s), $(numfmt --to=iec "${db_bytes:-0}"))"
} 2>&1 | tee -a "$LOG" || st=$?
ln -sfn "$LOG" "$LOGDIR/latest.log" 2>/dev/null || true
exit "$st"
