#!/usr/bin/env bash
# =============================================================================
# restore-custom.sh — restaura um backup de backup-custom.sh para o container
#
# COMO FUNCIONA (verificacao em cadeia, falha fechado)
#   1. confere o sha256 do proprio .tar.gz contra o sidecar .sha256
#   2. extrai para um diretorio temporario no HOST (nao escreve no container)
#   3. confere o sha256 de CADA arquivo extraido contra _meta/MANIFEST.tsv
#   4. calcula o que difere no container (md5) e mostra o resumo
#   5. (se nao for --dry-run) envia para $SRC do container por tar pipe
#   6. confere por md5, DENTRO do container, cada arquivo que foi escrito
#      e aborta com erro se algum nao casar com o manifesto
#
# EFEITO E RISCO (leia)
#   - Restaurar NAO reinicia o servidor. Os arquivos Lua/config passam a valer
#     apenas no proximo boot; ate la o processo em memoria continua com a versao
#     antiga. Depois de restaurar, confirme o boot:
#         sudo -n docker logs --tail 50 otbr-server-1
#     Use ~/tibia-server/save-restart.sh (um unico restart, com save) em vez de
#     /reload (a VM tem pouca CPU e o /reload congela).
#   - O restore SOBRESCREVE arquivos vivos. Um config.lua incompativel derruba o
#     boot: por isso use --backup-first (snapshot antes) quando estiver
#     restaurando um backup antigo.
#   - Arquivos que existem no container mas NAO no manifesto (ex.: cache/,
#     data/logs/) sao mantidos. Nada e apagado sem --prune.
#   - O mapa data-otservbr-global/world/otservbr.otbm tem ~185MB; use --only
#     para pular o envio quando nao for necessario.
#
# Uso:
#   ./restore-custom.sh ARCHIVE --dry-run          # so mostra o que mudaria
#   ./restore-custom.sh ARCHIVE --verify-only      # so valida integridade
#   ./restore-custom.sh ARCHIVE --only config.lua  # restaura um arquivo
#   ./restore-custom.sh ARCHIVE                    # restaura tudo
#   ./restore-custom.sh ARCHIVE --backup-first     # snapshot antes de restaurar
#
# Opcoes: --only PATH (repetivel) | --dry-run | --verify-only | --backup-first
#         --no-integrity (pula o sha256 do tar.gz) | --force (escreve mesmo
#         se identico) | --quiet
# Variaveis: CONTAINER, SRC
# =============================================================================
set -euo pipefail

PROG=${0##*/}
CONTAINER=${CONTAINER:-otbr-server-1}
SRC=${SRC:-/canary}
PFX=$(basename "$SRC")
HOST_BASE=${HOST_BASE:-$HOME/tibia-server}
ARCHIVE=""
ONLY=()
DRY=0
VERIFY_ONLY=0
BACKUP_FIRST=0
NO_INTEGRITY=0
FORCE=0
QUIET=0

while [ $# -gt 0 ]; do
  case "$1" in
    --only) ONLY+=("${2:?}"); shift 2 ;;
    --dry-run) DRY=1; shift ;;
    --verify-only) VERIFY_ONLY=1; shift ;;
    --backup-first) BACKUP_FIRST=1; shift ;;
    --no-integrity) NO_INTEGRITY=1; shift ;;
    --force) FORCE=1; shift ;;
    --quiet|-q) QUIET=1; shift ;;
    -h|--help) sed -n '2,44p' "$0"; exit 0 ;;
    -*) echo "$PROG: opcao desconhecida: $1" >&2; exit 2 ;;
    *) ARCHIVE=$1; shift ;;
  esac
done

log() { [ "$QUIET" = 1 ] || printf '%s\n' "$*"; }
die() { printf '%s: ERRO: %s\n' "$PROG" "$*" >&2; exit 1; }

[ -n "$ARCHIVE" ] || { sed -n '2,44p' "$0"; exit 2; }
[ -f "$ARCHIVE" ] || die "arquivo nao encontrado: $ARCHIVE"
ARCHIVE=$(cd "$(dirname "$ARCHIVE")" && pwd)/$(basename "$ARCHIVE")
command -v sudo >/dev/null || die "sudo nao encontrado"
sudo -n docker inspect "$CONTAINER" >/dev/null 2>&1 || die "container $CONTAINER inacessivel"
[ "$(sudo -n docker inspect -f '{{.State.Running}}' "$CONTAINER")" = true ] \
  || die "container $CONTAINER nao esta rodando (tar no container precisa dele de pe)"

# --- 1) integridade do arquivo ---------------------------------------------
if [ "$NO_INTEGRITY" = 0 ]; then
  [ -f "$ARCHIVE.sha256" ] || die "sidecar $ARCHIVE.sha256 ausente (use --no-integrity para ignorar)"
  log "== 1/6 conferindo sha256 do arquivo de backup"
  ( cd "$(dirname "$ARCHIVE")" && sha256sum -c "$(basename "$ARCHIVE").sha256" --status ) \
    || die "sha256 NAO confere — arquivo corrompido ou alterado"
  log "   sha256 OK: $(cut -c1-16 "$ARCHIVE.sha256")…"
else
  log "== 1/6 integridade do arquivo: PULADA (--no-integrity)"
fi

# --- 2) extracao no host ----------------------------------------------------
WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT
log "== 2/6 extraindo metadados no host"
tar -xzf "$ARCHIVE" -C "$WORK" _meta || die "nao consegui extrair _meta (e um backup-custom?)"
[ -s "$WORK/_meta/MANIFEST.tsv" ] || die "_meta/MANIFEST.tsv ausente no arquivo"

if [ "${#ONLY[@]}" -gt 0 ]; then
  for sel in "${ONLY[@]}"; do
    sel=${sel#/}; sel=${sel#"$SRC"/}; sel=${sel#"$PFX"/}
    awk -F'\t' -v s="$sel" -v p="$PFX" '$5==p"/"s || index($5, p"/"s"/")==1' \
      "$WORK/_meta/MANIFEST.tsv" >>"$WORK/sel.tsv"
  done
  LC_ALL=C sort -u "$WORK/sel.tsv" -o "$WORK/sel.tsv"
  [ -s "$WORK/sel.tsv" ] || die "--only nao casou nenhum caminho do manifesto"
  log "   selecao: $(wc -l <"$WORK/sel.tsv") de $(wc -l <"$WORK/_meta/MANIFEST.tsv") arquivo(s)"
else
  cp "$WORK/_meta/MANIFEST.tsv" "$WORK/sel.tsv"
fi
awk -F'\t' '{print $5}' "$WORK/sel.tsv" | LC_ALL=C sort -u >"$WORK/sel.paths"
tr '\n' '\0' <"$WORK/sel.paths" >"$WORK/sel.nul"
SEL_N=$(wc -l <"$WORK/sel.tsv")
SEL_BYTES=$(awk -F'\t' '{s+=$3} END{print s+0}' "$WORK/sel.tsv")

log "   extraindo payload selecionado..."
tr '\n' '\0' <"$WORK/sel.paths" | xargs -0 tar -xzf "$ARCHIVE" -C "$WORK"

# --- 3) verifica sha256 de cada arquivo extraido ---------------------------
log "== 3/6 conferindo sha256 de cada arquivo extraido"
: >"$WORK/bad"
# le linha-a-linha e quebra em TAB manualmente: com IFS=TAB os campos vazios
# (tamanho/modo) colapsam, porque TAB tambem e whitespace para o read.
while IFS= read -r line; do
  want_sha=${line%%$'\t'*}; path=${line##*$'\t'}
  got=$( { sha256sum -- "$WORK/$path" 2>/dev/null || true; } | cut -d' ' -f1)
  [ "$got" = "$want_sha" ] || printf '   DIVERGE: %s (esperado %s, obtido "%s")\n' \
    "$path" "$want_sha" "$got" >>"$WORK/bad"
done <"$WORK/sel.tsv"
if [ -s "$WORK/bad" ]; then
  cat "$WORK/bad" >&2
  die "$(wc -l <"$WORK/bad") arquivo(s) do backup nao casam com o manifesto"
fi
log "   ok: $SEL_N arquivo(s) verificados por sha256 ($(awk -v b="$SEL_BYTES" 'BEGIN{printf "%.1f MiB", b/1048576}'))"

if [ "$VERIFY_ONLY" = 1 ]; then
  log "== VERIFY-ONLY: integridade OK, nada foi escrito no container"
  exit 0
fi

# --- 4) o que difere no container (md5) ------------------------------------
log "== 4/6 comparando com o container (md5)"
awk -F'\t' '{print $2"  "$5}' "$WORK/sel.tsv" | LC_ALL=C sort -k2 >"$WORK/expected.md5"
sudo -n docker exec -i "$CONTAINER" sh -c "cd / && exec xargs -0 md5sum 2>/dev/null" \
  <"$WORK/sel.nul" | LC_ALL=C sort -k2 >"$WORK/current.md5"
awk -F'  ' 'NR==FNR{h[$2]=1;next} !($2 in h){print $2}' \
  "$WORK/current.md5" "$WORK/expected.md5" >"$WORK/new"
awk -F'  ' 'NR==FNR{h[$2]=$1;next} ($2 in h) && h[$2] != $1 {print $2}' \
  "$WORK/current.md5" "$WORK/expected.md5" >"$WORK/changed"
if [ "$FORCE" = 1 ]; then
  cp "$WORK/sel.paths" "$WORK/touched"      # reescreve tudo (repara modo/dono)
  log "   --force: reescrevendo os $SEL_N arquivos da selecao"
else
  cat "$WORK/new" "$WORK/changed" >"$WORK/touched"
fi
n_new=$(wc -l <"$WORK/new"); n_chg=$(wc -l <"$WORK/changed")
log "   ausentes no container (serao criados): $n_new"
log "   diferentes (serao sobrescritos)      : $n_chg"
if [ "$QUIET" = 0 ]; then
  sed 's|^|     M |' "$WORK/changed" | head -30
  if [ "$n_new" -gt 0 ]; then sed 's|^|     + |' "$WORK/new" | head -20; fi
  if [ "$n_chg" -gt 30 ]; then log "     … (mais $((n_chg - 30)) alterados)"; fi
fi

if [ "$DRY" = 1 ]; then
  log "== DRY-RUN: nada escrito. Remova --dry-run para aplicar."
  exit 0
fi
if [ "$n_chg" = 0 ] && [ "$n_new" = 0 ] && [ "$FORCE" = 0 ]; then
  log "== container ja identico ao backup para a selecao — nada a escrever"
  exit 0
fi

# --- 5) escreve no container ------------------------------------------------
if [ "$BACKUP_FIRST" = 1 ] && [ -x "$HOST_BASE/backup-custom.sh" ]; then
  log "== --backup-first: snapshot do estado ATUAL antes de restaurar"
  "$HOST_BASE/backup-custom.sh" --quiet --force --no-inventory >/dev/null \
    || die "backup-custom.sh falhou; abortando antes de mexer"
  log "   snapshot criado"
fi

log "== 5/6 enviando $(wc -l <"$WORK/touched") arquivo(s) para $CONTAINER:$SRC"
tr '\n' '\0' <"$WORK/touched" >"$WORK/touched.nul"
# ATENCAO: as entradas do tar sao "$PFX/..." (relativas a /), NAO relativas ao
# $SRC. Extrair com -C "$SRC" criaria $SRC/$PFX/... (bug pego no 1o teste).
tar -C "$WORK" --null --files-from=- -cf - <"$WORK/touched.nul" \
  | sudo -n docker exec -i "$CONTAINER" tar -C "$(dirname "$SRC")" --no-same-owner -xf -

# --- 6) confere por md5 DENTRO do container ---------------------------------
log "== 6/6 conferindo md5 dentro do container"
sudo -n docker exec -i "$CONTAINER" sh -c "cd / && exec xargs -0 md5sum 2>/dev/null" \
  <"$WORK/sel.nul" | LC_ALL=C sort -k2 >"$WORK/after.md5"
awk -F'  ' 'NR==FNR{h[$2]=$1;next} h[$2] != $1 {print "   DIVERGE: "$2" (esperado "h[$2]", obtido "$1")"}' \
  "$WORK/expected.md5" "$WORK/after.md5" >"$WORK/final-bad"
if [ -s "$WORK/final-bad" ]; then
  cat "$WORK/final-bad" >&2
  die "restore escreveu, mas o md5 no container NAO confere com o manifesto"
fi
log "   OK: md5 confere para $SEL_N arquivo(s)"

cat <<EOF

== RESTORE CONCLUIDO
   arquivos escritos : $(wc -l <"$WORK/touched")
   conferidos por md5: $SEL_N
   EFEITO PENDENTE   : os arquivos Lua/config so valem no proximo boot.
                       Este script NAO reiniciou nada.
   Proximo passo     : confira e reinicie UMA vez, com save:
                       $HOST_BASE/save-restart.sh          (espera o auto-save)
                       $HOST_BASE/save-restart.sh --now    (imediato)
                       depois: sudo -n docker logs --tail 50 $CONTAINER
   NAO use /reload (a VM tem pouca CPU e congela).
EOF
exit 0
