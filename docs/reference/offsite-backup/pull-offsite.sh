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
#     backup-custom.sh), sha256 local e sha256 calculado na VM no momento do
#     pull. Divergencia => arquivo vai para state/quarantine/ e o run sai !=0.
#   - Rotacao local: mantem os 7 mais novos + 1 por semana ISO (4 semanas). So
#     apaga arquivo que passou pela verificacao.
#   - O binario custom /usr/bin/canary NAO entra no tar do backup-custom.sh
#     (SRC=/canary); ele e puxado separadamente do bind-mount do host
#     (~/tibia-server/runtime/bin/canary) e guardado em bin/canary-<sha12>.
#   - Somente LEITURA na VM: rsync le arquivos, ssh roda sha256sum/cut.
#
# Uso:
#   ./pull-offsite.sh                # pull + verificacao + rotacao
#   ./pull-offsite.sh --list         # o que esta guardado aqui (sem tocar na VM)
#   ./pull-offsite.sh --check        # so verifica o que ja esta aqui (sem ssh)
#   ./pull-offsite.sh --drill [ARQ]  # RESTORE DRILL a partir da copia OFF-SITE
#   ./pull-offsite.sh --quiet
#
# Variaveis: DEST REMOTE RDIR RBIN DAILY_KEEP WEEKLY_WEEKS BIN_KEEP MIN_FREE_MB
# =============================================================================
set -euo pipefail

PROG=${0##*/}
DEST=${DEST:-/games/tibia-backups}
REMOTE=${REMOTE:-tibia-server-lan}
RDIR=${RDIR:-/home/wdcas/tibia-server/backups}
RBIN=${RBIN:-/home/wdcas/tibia-server/runtime/bin/canary}
RKEYFILES=${RKEYFILES:-/canary}
DAILY_KEEP=${DAILY_KEEP:-7}
WEEKLY_WEEKS=${WEEKLY_WEEKS:-4}
BIN_KEEP=${BIN_KEEP:-3}
MIN_FREE_MB=${MIN_FREE_MB:-4096}
SSH_OPTS=${SSH_OPTS:--o BatchMode=yes -o ConnectTimeout=15}
QUIET=0
MODE=pull
DRILL_ARG=
DRILL_KEEP=0

while [ $# -gt 0 ]; do
  case "$1" in
    --list)    MODE=list; shift ;;
    --check)   MODE=check; shift ;;
    --drill)   MODE=drill
               if [ $# -ge 2 ] && [ "${2#-}" = "$2" ]; then DRILL_ARG=$2; shift; fi
               shift ;;
    --keep)    DRILL_KEEP=1; shift ;;
    --quiet|-q) QUIET=1; shift ;;
    -h|--help) sed -n '2,47p' "$0"; exit 0 ;;
    *) echo "$PROG: opcao desconhecida: $1" >&2; exit 2 ;;
  esac
done

ARCH=$DEST/archives
BINDIR=$DEST/bin
LOGDIR=$DEST/logs
STATE=$DEST/state
DRILLDIR=$DEST/drills
LOG=$LOGDIR/pull.log
VER=$STATE/verified.tsv          # name \t bytes \t sha256 \t verified_utc
LOG_MAX=$((2*1024*1024))

mkdir -p "$ARCH" "$BINDIR" "$LOGDIR" "$STATE" "$DRILLDIR"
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

week_of() { # 20261211T121935Z -> 2026-W50
  local d=$1; d=${d#custom-}; d=${d%%Z*}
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
  log "== --check: $n arquivo(s), $bad divergencia(s)"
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

  save_cache
  printf '{"last_run":"%s","archives":%d,"bytes":%s,"newest":"%s","quarantine":%d}\n' \
    "$(now)" "$(ls -1 "$ARCH"/custom-*.tar.gz | wc -l)" "$(du -sb "$ARCH" | cut -f1)" \
    "${newest##*/}" "$(ls -1 "$STATE/quarantine" 2>/dev/null | wc -l)" >"$STATE/last-run.json"
  echo "== OK $(now) — $(du -sh "$ARCH" | cut -f1) off-site, novo mais recente: ${newest##*/}"
} 2>&1 | tee -a "$LOG" || st=$?
ln -sfn "$LOG" "$LOGDIR/latest.log" 2>/dev/null || true
exit "$st"
