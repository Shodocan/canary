#!/usr/bin/env bash
# =============================================================================
# sync-canary-live.sh - espelha o /canary VIVO do container para o diretorio do
# host que o compose monta em /canary, mais o binario custom /usr/bin/canary.
#
# POR QUE EXISTE
#   /canary e /usr/bin/canary passaram a ser bind-mount de diretorios do host
#   (ver docs/reference/canary-persistence.md). Este script e o passo de
#   SEMEADURA: rode antes de um `docker compose up --force-recreate` enquanto o
#   host ainda nao estava montado, ou depois de uma reversao do bind-mount.
#   Depois que o bind esta ativo, o container escreve direto no host e nao
#   precisa sincronizar nada.
#
# O QUE FAZ (idempotente)
#   1. copia /canary -> $DEST (tar com -p, root dos dois lados)
#   2. remove em $DEST o que nao existe mais no container
#   3. copia /usr/bin/canary -> $BIN_DEST, modo 755
#   4. confere contagem, agregado md5 de *.lua (exceto cache/) e arquivos-chave
#
# Uso: ./sync-canary-live.sh          # espelha e confere
#      ./sync-canary-live.sh --check  # so confere
# Variaveis: CONTAINER, DEST, BIN_DEST
# =============================================================================
set -euo pipefail
PROG=${0##*/}
CONTAINER=${CONTAINER:-otbr-server-1}
DEST=${DEST:-$HOME/tibia-server/canary-live}
BIN_DEST=${BIN_DEST:-$HOME/tibia-server/runtime/bin/canary}
CHECK=${CHECK:-0}
[ "${1:-}" = "--check" ] && CHECK=1
KEYFILES=${KEYFILES:-"config.lua data-otservbr-global/world/otservbr.otbm data-otservbr-global/scripts/actions/other/hunt_teleporter.lua data-otservbr-global/scripts/quests/quest_aids_compat.lua data-otservbr-global/world/otservbr-monster.xml start.sh"}

log() { printf "%s: %s\n" "$PROG" "$*"; }
die() { printf "%s: ERRO: %s\n" "$PROG" "$*" >&2; exit 1; }

sudo -n docker inspect -f "{{.State.Running}}" "$CONTAINER" >/dev/null 2>&1 || die "container $CONTAINER inacessivel"
[ "$(sudo -n docker inspect -f "{{.State.Running}}" "$CONTAINER")" = true ] || die "container $CONTAINER nao esta rodando"

tree_digest() { # $1 = lado: ctr|host
  if [ "$1" = ctr ]; then
    sudo -n docker exec "$CONTAINER" sh -c "cd /canary && find . ! -type d -print0 | LC_ALL=C sort -z | xargs -0 md5sum 2>/dev/null | LC_ALL=C sort | md5sum"
  else
    sudo -n sh -c "cd \"$DEST\" && find . ! -type d -print0 | LC_ALL=C sort -z | xargs -0 md5sum 2>/dev/null | LC_ALL=C sort | md5sum"
  fi
}
nfiles() {
  if [ "$1" = ctr ]; then sudo -n docker exec "$CONTAINER" sh -c "find /canary -type f | wc -l"
  else sudo -n sh -c "find \"$DEST\" -type f | wc -l"; fi
}

if [ "$CHECK" = 0 ]; then
  mkdir -p "$DEST" "$(dirname "$BIN_DEST")"
  log "1/4 copiando /canary -> $DEST"
  sudo -n docker exec "$CONTAINER" tar -C /canary -cf - . | sudo -n tar -C "$DEST" -xpf -
  log "2/4 removendo em $DEST o que nao existe mais no container"
  sudo -n docker exec "$CONTAINER" sh -c "cd /canary && find . ! -type d" | LC_ALL=C sort >/tmp/.sync-ctr.list
  sudo -n sh -c "cd \"$DEST\" && find . ! -type d" | LC_ALL=C sort >/tmp/.sync-host.list
  EXTRA=$(LC_ALL=C comm -13 /tmp/.sync-ctr.list /tmp/.sync-host.list || true)
  if [ -n "$EXTRA" ]; then
    printf "%s\n" "$EXTRA" | while IFS= read -r f; do sudo -n rm -rf -- "$DEST/$f"; done
    log "   removidos: $(printf "%s\n" "$EXTRA" | wc -l)"
  fi
  rm -f /tmp/.sync-ctr.list /tmp/.sync-host.list
  log "3/4 copiando /usr/bin/canary -> $BIN_DEST"
  sudo -n docker cp "$CONTAINER:/usr/bin/canary" "$BIN_DEST"
  sudo -n chmod 755 "$BIN_DEST"
else
  log "modo --check: nada escrito"
fi

log "4/4 conferindo"
fail=0
a=$(nfiles ctr); b=$(nfiles host); [ "$a" = "$b" ] || { echo "   DIFF contagem: container=$a host=$b"; fail=1; }
da=$(tree_digest ctr); db=$(tree_digest host); [ "$da" = "$db" ] || { echo "   DIFF digest de arvore: container=$da host=$db"; fail=1; }
ca=$(sudo -n docker exec "$CONTAINER" sha256sum /usr/bin/canary | cut -d" " -f1)
cb=$(sudo -n sha256sum "$BIN_DEST" | cut -d" " -f1)
[ "$ca" = "$cb" ] || { echo "   DIFF binario: container=$ca host=$cb"; fail=1; }
for f in $KEYFILES; do
  x=$(sudo -n docker exec "$CONTAINER" md5sum "/canary/$f" 2>/dev/null | cut -d" " -f1)
  y=$(sudo -n md5sum "$DEST/$f" 2>/dev/null | cut -d" " -f1)
  [ -n "$x" ] && [ "$x" = "$y" ] || { echo "   DIFF $f"; fail=1; }
done
[ "$fail" = 0 ] || die "espelho NAO confere"
log "OK: $a arquivos, digest de arvore $da, binario ${ca:0:16}..., $(printf "%s " $KEYFILES | wc -w) arquivos-chave conferidos"
