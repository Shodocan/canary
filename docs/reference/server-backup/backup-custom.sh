#!/usr/bin/env bash
# =============================================================================
# backup-custom.sh — backup versionado de TODO o conteudo vivo do /canary
#
# POR QUE EXISTE
#   O /canary vive DENTRO do container otbr-server-1 e NAO tem volume
#   (o unico volume e /data, para o banco do jogo). Um `docker rm` + `compose up`
#   apaga rates, itens, scripts de quest, teleporters, config.lua e todos os
#   backups pontuais /canary/backup-* que os agentes fizeram. Este script grava
#   uma copia FORA do container, com manifesto de digests por arquivo.
#
# O QUE ARQUIVA   (tudo menos o regeneravel; ver EXCLUSOES)
#   config.lua, data/**, data-otservbr-global/**, data-canary/**, sql/**,
#   start.sh, backup-*/** (backups de agentes) e demais arquivos do /canary.
#
# EXCLUSOES (regeneraveis/efemeros)
#   cache/  (bytecode Lua, recompila no boot) | core (core dump ~1.5G)
#   data/logs/** e data/reports/** (saida de runtime)
#   backup-*/ pode ser omitido com --no-agent-backups
#
# GARANTIAS
#   - Somente LEITURA no container (docker exec find/md5sum/sha256sum/tar).
#     A unica escrita e um diretorio temporario /_meta na raiz do container,
#     criado e removido na mesma execucao.
#   - Manifesto com sha256 + md5 + tamanho + modo de cada arquivo, dentro do
#     proprio tar (_meta/). O README de _meta/ explica o conteudo.
#   - Digest do manifesto permite --skip-if-same: reexecutar sem mudanca de
#     conteudo nao cria arquivo novo (idempotente).
#   - Arquivo de lock: duas execucoes simultaneas se serializam (LOCK_WAIT).
#   - Verificacao pos-escrita: gzip -t, contagem de entradas e sha256 do .tar.gz
#     (sidecar .sha256). So entao o arquivo e considerado bom.
#   - Rotacao: mantem os KEEP mais novos (default 10).
#
# Uso:
#   ./backup-custom.sh                       # cria backups/custom-<UTC>.tar.gz
#   ./backup-custom.sh --label preforge      # sufixo no nome
#   ./backup-custom.sh --keep 20             # retencao
#   ./backup-custom.sh --force               # grava mesmo se o conteudo nao mudou
#   ./backup-custom.sh --no-agent-backups    # omite /canary/backup-*
#   ./backup-custom.sh --out /outro/dir
#
# Variaveis: CONTAINER, SRC, OUT_DIR, KEEP, JOBS, GZ_LEVEL
# =============================================================================
set -euo pipefail

PROG=${0##*/}
CONTAINER=${CONTAINER:-otbr-server-1}
SRC=${SRC:-/canary}
HOST_BASE=${HOST_BASE:-$HOME/tibia-server}
OUT_DIR=${OUT_DIR:-$HOST_BASE/backups}
KEEP=${KEEP:-10}
JOBS=${JOBS:-2}
GZ_LEVEL=${GZ_LEVEL:-3}
SKIP_IF_SAME=1
WITH_AGENT_BACKUPS=1
INVENTORY=1
QUIET=0

while [ $# -gt 0 ]; do
  case "$1" in
    --out)  OUT_DIR=${2:?}; shift 2 ;;
    --keep) KEEP=${2:?}; shift 2 ;;
    --label) LABEL=${2:?}; shift 2 ;;
    --jobs) JOBS=${2:?}; shift 2 ;;
    --force) SKIP_IF_SAME=0; shift ;;
    --no-agent-backups) WITH_AGENT_BACKUPS=0; shift ;;
    --no-inventory) INVENTORY=0; shift ;;
    --quiet|-q) QUIET=1; shift ;;
    -h|--help) sed -n '2,46p' "$0"; exit 0 ;;
    *) echo "$PROG: opcao desconhecida: $1" >&2; exit 2 ;;
  esac
done
LABEL=${LABEL:-}

log()  { [ "$QUIET" = 1 ] || printf '%s\n' "$*"; }
warn() { printf '%s: AVISO: %s\n' "$PROG" "$*" >&2; }
die()  { printf '%s: ERRO: %s\n' "$PROG" "$*" >&2; exit 1; }

command -v sudo >/dev/null || die "sudo nao encontrado"
sudo -n docker inspect "$CONTAINER" >/dev/null 2>&1 || die "container $CONTAINER inacessivel (sudo -n docker)"
[ "$(sudo -n docker inspect -f '{{.State.Running}}' "$CONTAINER")" = true ] \
  || die "container $CONTAINER nao esta rodando"

mkdir -p "$OUT_DIR"
OUT_DIR=$(cd "$OUT_DIR" && pwd)

# --- lock -------------------------------------------------------------------
# Espera a vez em vez de falhar: a VM e compartilhada por varios agentes e um
# backup concorrente nao deve derrubar o outro. LOCK_WAIT=0 volta a falhar rapido.
exec 9>"$OUT_DIR/.backup-custom.lock"
flock -w "${LOCK_WAIT:-600}" 9 \
  || die "nao consegui o lock em ${LOCK_WAIT:-600}s ($OUT_DIR/.backup-custom.lock)"

# Com o lock tomado, todo .tar.gz.tmp existente e resto de uma execucao morta
# no meio (ex.: ssh encerrado). Limpar evita lixo de ~85MB por execucao.
rm -f "$OUT_DIR"/*.tar.gz.tmp

WORK=$(mktemp -d "$OUT_DIR/.work.XXXXXX")
cleanup() {
  sudo -n docker exec "$CONTAINER" rm -rf /_meta >/dev/null 2>&1 || true
  rm -rf "$WORK"
}
trap cleanup EXIT

PREFIX=$(basename "$SRC")
TS=$(date -u +%Y%m%dT%H%M%SZ)
BASENAME="custom-$TS${LABEL:+-$LABEL}"
ARCHIVE="$OUT_DIR/$BASENAME.tar.gz"

log "== backup-custom.sh $TS  (container=$CONTAINER src=$SRC)"
[ "$(sudo -n docker inspect -f '{{.State.StartedAt}}' "$CONTAINER")" ] && \
  log "   container iniciado em $(sudo -n docker inspect -f '{{.State.StartedAt}}' "$CONTAINER")"
log "   destino: $ARCHIVE"

# --- 1) lista de arquivos (unica fonte de verdade) --------------------------
EXCL=( -path "$SRC/cache" -o -path "$SRC/core" \
       -o -path "$SRC/data/logs" -o -path "$SRC/data/reports" )
[ "$WITH_AGENT_BACKUPS" = 0 ] && EXCL+=( -o -path "$SRC/backup-*" )

sudo -n docker exec "$CONTAINER" find "$SRC" -mindepth 1 \
  \( "${EXCL[@]}" \) -prune -o -type f -printf "$PREFIX/%P\0" \
  | LC_ALL=C sort -z >"$WORK/list.nul"
N_FILES=$(tr -cd '\0' <"$WORK/list.nul" | wc -c)
[ "$N_FILES" -gt 0 ] || die "nenhum arquivo encontrado em $SRC"
log "   arquivos selecionados: $N_FILES"

# --- 2) manifesto (sha256 + md5 + tamanho + modo) ---------------------------
mkdir -p "$WORK/_meta"
sudo -n docker exec -i "$CONTAINER" sh -c 'cd / && exec xargs -0 sha256sum' \
  <"$WORK/list.nul" | LC_ALL=C sort -k2 >"$WORK/sha.out"
sudo -n docker exec -i "$CONTAINER" sh -c 'cd / && exec xargs -0 md5sum' \
  <"$WORK/list.nul" | LC_ALL=C sort -k2 >"$WORK/md5.out"
# stat -c trata \t literalmente; --printf e que interpreta o escape.
sudo -n docker exec -i "$CONTAINER" sh -c \
  "cd / && exec xargs -0 stat --printf '%s\t%a\t%n\n'" \
  <"$WORK/list.nul" | LC_ALL=C sort -k3 >"$WORK/stat.tsv"

awk -F'\t' '
  FNR==NR { sz[$3]=$1; md[$3]=$2; next }
  FILENAME ~ /sha\.out$/ { p=substr($0,67); sha[p]=substr($0,1,64); next }
  FILENAME ~ /md5\.out$/ { p=substr($0,35); m5[p]=substr($0,1,32); next }
  END { for (p in sha) printf "%s\t%s\t%s\t%s\t%s\n", sha[p], m5[p], sz[p], md[p], p }
' "$WORK/stat.tsv" "$WORK/sha.out" "$WORK/md5.out" | LC_ALL=C sort -t"$(printf '\t')" -k5 \
  >"$WORK/_meta/MANIFEST.tsv"

MISSING=$(awk -F'\t' 'NF<5 || $1=="" {c++} END{print c+0}' "$WORK/_meta/MANIFEST.tsv")
[ "$MISSING" = 0 ] || die "manifesto incompleto ($MISSING linhas) — reexecute"
[ "$(wc -l <"$WORK/_meta/MANIFEST.tsv")" = "$N_FILES" ] \
  || die "manifesto tem $(wc -l <"$WORK/_meta/MANIFEST.tsv") linhas, esperado $N_FILES"

awk -F'\t' '{print $1"  "$5}' "$WORK/_meta/MANIFEST.tsv" | LC_ALL=C sort >"$WORK/_meta/manifest.sha256"
awk -F'\t' '{print $2"  "$5}' "$WORK/_meta/MANIFEST.tsv" | LC_ALL=C sort >"$WORK/_meta/manifest.md5"
awk -F'\t' '{print $1" "$5}'  "$WORK/_meta/MANIFEST.tsv" | LC_ALL=C sort \
  | sha256sum | cut -d' ' -f1 >"$WORK/_meta/manifest.digest"
DIGEST=$(cat "$WORK/_meta/manifest.digest")
log "   digest do conteudo: ${DIGEST:0:16}…"

# --- 3) idempotencia: conteudo igual ao ultimo backup? ----------------------
LATEST=$(ls -1t "$OUT_DIR"/custom-*.tar.gz 2>/dev/null | head -1 || true)
if [ "$SKIP_IF_SAME" = 1 ] && [ -n "$LATEST" ] && [ -f "$LATEST" ]; then
  LAST_DIGEST=$(tar -xzOf "$LATEST" _meta/manifest.digest 2>/dev/null | head -1 || true)
  if [ "$LAST_DIGEST" = "$DIGEST" ]; then
    log "   conteudo identico ao ultimo backup ($(basename "$LATEST")) — nada a fazer"
    log "   (use --force para gravar mesmo assim)"
    exit 0
  fi
fi

# --- 4) README + metadados --------------------------------------------------
IMAGE=$(sudo -n docker inspect -f '{{.Config.Image}}' "$CONTAINER")
IMAGE_ID=$(sudo -n docker inspect -f '{{.Image}}' "$CONTAINER" | cut -c1-19)
STARTED=$(sudo -n docker inspect -f '{{.State.StartedAt}}' "$CONTAINER")

cat >"$WORK/_meta/README.md" <<EOF
# Backup do conteudo custom/vivo do $SRC — $TS

Criado por \`$PROG\` em $(date -u +%FT%TZ) (host: $(hostname)).
Container \`$CONTAINER\`, imagem \`$IMAGE\` (id ${IMAGE_ID}…), iniciado em $STARTED.

## Por que este arquivo existe
\`$SRC\` vive DENTRO do container e **nao tem volume** (so \`/data\` e volume).
\`docker rm\` + \`compose up\` apaga tudo: config.lua, rates, itens, scripts de
quest, teleporters, data-otservbr-global/** e os \`$SRC/backup-*\` dos agentes.
Este tar.gz e a copia FORA do container.

## O que tem aqui
- \`$PREFIX/**\` — copia dos arquivos vivos ($N_FILES arquivos), na mesma
  arvore relativa ao \`$SRC\`.
- \`_meta/MANIFEST.tsv\` — sha256, md5, tamanho, modo e caminho de cada arquivo.
- \`_meta/manifest.sha256\` / \`manifest.md5\` — formatos \`sha256sum -c\`/\`md5sum -c\`.
- \`_meta/manifest.digest\` — sha256 do manifesto (identidade do conteudo).
- \`_meta/backup-meta.json\` — metadados da execucao.
- \`_meta/inventory-custom.txt\` — inventario do que e custom vs repo upstream.

## O que NAO tem (regeneravel/efemero)
cache/ (bytecode Lua), core (core dump), data/logs/**, data/reports/**,
e — se \`--no-agent-backups\` foi usado — \`$SRC/backup-*\`.

## Restaurar
\`\`\`sh
$HOST_BASE/restore-custom.sh $ARCHIVE --dry-run   # ve o que mudaria
$HOST_BASE/restore-custom.sh $ARCHIVE             # restaura e confere por md5
\`\`\`
Restaurar NAO reinicia o servidor: os scripts Lua/config so passam a valer no
proximo boot. Confirme o boot depois (\`docker logs\`).

## Integridade
\`\`\`sh
sha256sum -c $ARCHIVE.sha256
\`\`\`
Digest do conteudo: $DIGEST
EOF

cat >"$WORK/_meta/backup-meta.json" <<EOF
{
  "prog": "$PROG",
  "created_utc": "$(date -u +%FT%TZ)",
  "host": "$(hostname)",
  "container": "$CONTAINER",
  "source_dir": "$SRC",
  "image": "$IMAGE",
  "image_id": "$IMAGE_ID",
  "container_started_at": "$STARTED",
  "file_prefix": "$PREFIX",
  "files": $N_FILES,
  "manifest_digest": "$DIGEST",
  "agent_backups_included": $WITH_AGENT_BACKUPS,
  "excluded": ["cache/", "core", "data/logs/", "data/reports/"],
  "archive": "$BASENAME.tar.gz"
}
EOF

if [ "$INVENTORY" = 1 ] && [ -x "$HOST_BASE/inventory-custom.sh" ]; then
  log "   gerando inventario do que e custom..."
  "$HOST_BASE/inventory-custom.sh" --quick --out "$WORK/_meta/inventory-custom.txt" >/dev/null 2>&1 \
    || warn "inventory-custom.sh falhou; seguindo sem inventario"
else
  echo "(inventory-custom.sh indisponivel)" >"$WORK/_meta/inventory-custom.txt"
fi

# --- 5) monta o tar (container -> stdout -> pigz -> arquivo) ----------------
# _meta e estagiado em /_meta do container (criado e removido nesta execucao),
# para o tar sair num unico passe com as entradas _meta/** e $PREFIX/**.
sudo -n docker exec "$CONTAINER" rm -rf /_meta >/dev/null 2>&1 || true
sudo -n docker cp "$WORK/_meta" "$CONTAINER:/_meta" >/dev/null
sudo -n docker exec "$CONTAINER" find /_meta -type f -printf '_meta/%P\0' \
  | LC_ALL=C sort -z >"$WORK/meta.list"
cat "$WORK/list.nul" "$WORK/meta.list" >"$WORK/final.list"

gzip_cmd=( gzip -"$GZ_LEVEL" )
command -v pigz >/dev/null && gzip_cmd=( pigz -p "$JOBS" -"$GZ_LEVEL" )

log "   compactando ($N_FILES arquivos, sem cache/logs/core)..."
start=$(date +%s)
sudo -n docker exec -i "$CONTAINER" tar -C / --null --files-from=- -cf - \
  <"$WORK/final.list" | "${gzip_cmd[@]}" >"$ARCHIVE.tmp"
mv "$ARCHIVE.tmp" "$ARCHIVE"
log "   pronto em $(( $(date +%s) - start ))s, tamanho: $(du -h "$ARCHIVE" | cut -f1)"

# --- 6) verificacao pos-escrita --------------------------------------------
gzip -t "$ARCHIVE" || die "gzip -t falhou (arquivo corrompido)"
N_ENTRIES=$(tar -tzf "$ARCHIVE" | wc -l)
N_EXPECTED=$((N_FILES + $(tr -cd '\0' <"$WORK/meta.list" | wc -c)))
[ "$N_ENTRIES" = "$N_EXPECTED" ] \
  || die "archive tem $N_ENTRIES entradas, esperado $N_EXPECTED"
( cd "$OUT_DIR" && sha256sum "$BASENAME.tar.gz" >"$BASENAME.tar.gz.sha256" )
log "   verificado: $N_ENTRIES entradas, sha256 $(cut -c1-16 "$ARCHIVE.sha256")…"

# --- 7) rotacao ------------------------------------------------------------
mapfile -t old < <(ls -1t "$OUT_DIR"/custom-*.tar.gz 2>/dev/null | tail -n "+$((KEEP + 1))")
if [ "${#old[@]}" -gt 0 ]; then
  for f in "${old[@]}"; do
    rm -f "$f" "$f.sha256"
    log "   rotacao: removido $(basename "$f")"
  done
else
  log "   rotacao: mantidos os $KEEP mais novos"
fi

log "== OK: $ARCHIVE"
[ "$QUIET" = 1 ] && echo "$ARCHIVE"
exit 0
