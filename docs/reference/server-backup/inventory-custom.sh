#!/usr/bin/env bash
# =============================================================================
# inventory-custom.sh — inventaria o conteudo CUSTOM (nao-upstream) do /canary
#
# Compara o /canary VIVO (dentro do container otbr-server-1) com o repo git
# ~/tibia-server/canary. Tudo que existe so no container (ou difere do repo)
# e "custom" no sentido operacional: some se o container for recriado
# (docker rm + compose up), porque /canary NAO tem volume -- so /data tem.
#
# Uso:
#   ./inventory-custom.sh                 # imprime o inventario completo
#   ./inventory-custom.sh --quick         # so o resumo e os totais de secoes
#   ./inventory-custom.sh --out ARQ       # grava tambem em ARQ
#   REPO=/outro/repo ./inventory-custom.sh
#
# Somente leitura: nao escreve nada no container (usa find/md5sum via docker exec).
# =============================================================================
set -euo pipefail

CONTAINER=${CONTAINER:-otbr-server-1}
SRC=${SRC:-/canary}
REPO=${REPO:-$HOME/tibia-server/canary}
OUT=""
QUICK=0

while [ $# -gt 0 ]; do
  case "$1" in
    --out)   OUT=${2:?}; shift 2 ;;
    --quick) QUICK=1; shift ;;
    -h|--help) sed -n '2,18p' "$0"; exit 0 ;;
    *) echo "opcao desconhecida: $1" >&2; exit 2 ;;
  esac
done

command -v sudo >/dev/null || { echo "sudo nao encontrado" >&2; exit 1; }
sudo -n docker inspect "$CONTAINER" >/dev/null 2>&1 || { echo "container $CONTAINER inacessivel" >&2; exit 1; }

WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT
if [ -n "$OUT" ]; then
  : >"$OUT"
  emit() { tee -a "$OUT"; }
else
  emit() { cat; }
fi

# --- listas (paths relativos ao /canary e ao repo) --------------------------
# Excluimos apenas: cache/ (bytecode Lua regeneravel), core (core dump) e
# data/logs|reports (saida de runtime). Tudo o mais entra na comparacao.
dump_container() {
  sudo -n docker exec "$CONTAINER" find "$SRC" -mindepth 1 \
    \( -path "$SRC/cache" -o -path "$SRC/core" -o -path "$SRC/data/logs" \
       -o -path "$SRC/data/reports" \) -prune -o -type f -printf '%P\0'
}
dump_repo() {
  find "$REPO" -mindepth 1 \
    \( -path "$REPO/.git" -o -path "$REPO/data/logs" -o -path "$REPO/data/reports" \) -prune \
    -o -type f -printf '%P\0'
}

dump_container | LC_ALL=C sort -z >"$WORK/c.list"
dump_repo      | LC_ALL=C sort -z >"$WORK/r.list"
tr '\0' '\n' <"$WORK/c.list" | LC_ALL=C sort >"$WORK/c.paths"
tr '\0' '\n' <"$WORK/r.list" | LC_ALL=C sort >"$WORK/r.paths"

sudo -n docker exec -i "$CONTAINER" sh -c "cd $SRC && exec xargs -0 md5sum" \
  <"$WORK/c.list" | LC_ALL=C sort -k2 >"$WORK/c.md5"

LC_ALL=C comm -23 "$WORK/c.paths" "$WORK/r.paths" >"$WORK/only-container"
LC_ALL=C comm -13 "$WORK/c.paths" "$WORK/r.paths" >"$WORK/only-repo"
LC_ALL=C comm -12 "$WORK/c.paths" "$WORK/r.paths" >"$WORK/both"

grep -v '^backup-' "$WORK/only-container" >"$WORK/oc-core" || true
grep    '^backup-' "$WORK/only-container" >"$WORK/oc-bak"  || true
grep -E '^(data|data-canary|config|sql|start\.sh)' "$WORK/only-repo" >"$WORK/or-rel" || true
grep -vE '^(data|data-canary|config|sql|start\.sh)' "$WORK/only-repo" >"$WORK/or-src" || true

tr '\n' '\0' <"$WORK/both" | ( cd "$REPO" && xargs -0 md5sum 2>/dev/null ) \
  | LC_ALL=C sort -k2 >"$WORK/r.md5"
awk 'NR==FNR{h[$2]=$1;next} {if (h[$2] != "" && h[$2] != $1) print $2}' \
  "$WORK/r.md5" "$WORK/c.md5" >"$WORK/differ"

# o que esta modificado no proprio repo (pendencia de commit, nao do container)
if git -C "$REPO" rev-parse --git-dir >/dev/null 2>&1; then
  git -C "$REPO" status --porcelain | awk '{print $NF}' | LC_ALL=C sort >"$WORK/repo-dirty"
else
  : >"$WORK/repo-dirty"
fi

n_only_c=$(wc -l <"$WORK/oc-core")
n_only_bak=$(wc -l <"$WORK/oc-bak")
n_only_rel=$(wc -l <"$WORK/or-rel")
n_differ=$(wc -l <"$WORK/differ")
n_only_r=$(wc -l <"$WORK/only-repo")
n_backups=$(sudo -n docker exec "$CONTAINER" sh -c "ls -d $SRC/backup-* 2>/dev/null | wc -l" || echo 0)

list_or_omit() { # $1=arquivo
  if [ "$QUICK" = 1 ]; then
    echo "  (lista omitida: --quick)"
  else
    sed 's|^|  |' "$1"
  fi
}

# --- relatorio -------------------------------------------------------------
{
  echo "# Inventario de conteudo CUSTOM do $SRC (container $CONTAINER)"
  echo "# Gerado em $(date -u +%FT%TZ)"
  echo "# Container iniciado em: $(sudo -n docker inspect -f '{{.State.StartedAt}}' "$CONTAINER")"
  echo "# Imagem: $(sudo -n docker inspect -f '{{.Config.Image}}' "$CONTAINER")"
  echo "# Repo de comparacao: $REPO (branch: $(git -C "$REPO" rev-parse --abbrev-ref HEAD 2>/dev/null || echo '?'))"
  echo "#"
  echo "# CRITERIO: tudo que existe so no container, ou difere do repo, e tratado"
  echo "# como custom/vivo -- e some num 'docker rm' porque $SRC NAO tem volume."
  echo "# LIMITACAO: se o repo estiver num commit diferente do da imagem, um arquivo"
  echo "# pode aparecer em (B) por defasagem de versao, nao por edicao de agente."
  echo "# Confirme pelo historico do git antes de tratar (B) como custom autoral."
  echo
  echo "## Resumo"
  echo "  (A) custom so no container (sem backup-*)      : $n_only_c"
  echo "  (B) difere do repo (edicao local no container) : $n_differ"
  echo "  (C) backup-*/ de agentes dentro do container   : $n_only_bak em $n_backups dir(s)"
  echo "  (D) so no repo, sob data/**                    : $n_only_rel"
  echo "  (E) so no repo, fora de data/** (src, tests…)  : $((n_only_r - n_only_rel))"
  echo "  ------------------------------------------------------------------"
  echo "  Total que o backup-custom.sh arquiva (A+B+C)   : $((n_only_c + n_differ + n_only_bak))"
  echo
  echo "## (A) Arquivos custom que existem SO no container (sem backup-*)"
  list_or_omit "$WORK/oc-core"
  echo
  echo "## (B) Arquivos que DIFEREM do repo (edicao local no container)"
  list_or_omit "$WORK/differ"
  echo
  echo "## (C) Arquivos de backup-*/ de agentes dentro do container"
  list_or_omit "$WORK/oc-bak"
  echo
  echo "## (D) Arquivos do repo sob data/** ausentes do container"
  echo "### Nao se perdem num 'docker rm' (o repo continua existindo), mas indicam"
  echo "### trabalho ainda NAO implantado no servidor."
  list_or_omit "$WORK/or-rel"
  echo
  echo "## (E) Resto do repo ausente do container (src/, tests/, docs/, tools/…)"
  echo "### Esperado: a imagem de runtime nao carrega as fontes C++."
  list_or_omit "$WORK/or-src"
  echo
  echo "## (F) Resumo dos diretorios $SRC/backup-* (backups de agentes)"
  echo "### Estao DENTRO do container -- tambem se perdem. O backup-custom.sh os"
  echo "### inclui por padrao (--no-agent-backups para omitir)."
  if [ "$QUICK" = 1 ]; then echo "  (lista omitida: --quick)"; else
    sudo -n docker exec "$CONTAINER" sh -c "ls -d $SRC/backup-* 2>/dev/null" | sed 's|^|  |' || true
  fi
  echo
  echo "## (G) Excluidos do backup por serem regeneraveis/efemeros"
  echo "  cache/                    bytecode Lua compilado (recompila no boot)"
  echo "  core                      core dump de ~1.5G"
  echo "  data/logs, data/reports   saida de runtime"
  echo
  echo "## (H) Arquivos modificados no PROPRIO repo (pendencia de commit)"
  list_or_omit "$WORK/repo-dirty"
} | emit

[ -n "$OUT" ] && echo "inventario gravado em $OUT" >&2
exit 0
