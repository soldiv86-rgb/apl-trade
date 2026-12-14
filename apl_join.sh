#!/data/data/com.termux/files/usr/bin/bash
# apl_join.sh - Termux: put the RECEIVER account into the Roblox server(s) whose JobId you give it.
#
#   bash apl_join.sh add <jobId> [<jobId> ...]     add job ids   (also "placeId:jobId" or "placeId jobId")
#   bash apl_join.sh list | clear                  show / empty the list
#   bash apl_join.sh                               run (re-reads the list every loop, so you can add while it runs)
#
# One job id  -> joins it and keeps the receiver there (relaunches if the app dies or leaves).
# Several     -> joins the first; when the receiver is idle (no trade activity for STAY seconds, not mid-trade)
#                it moves to the next one, round-robin. A job id it cannot land in after MAX_TRIES is skipped
#                for SKIP_DEAD seconds (dead/full server).
# It reads AutoTrade/receiver.txt (written every 5s by apl_autotrade_receiver.lua) to know where the receiver
# really is, so the receiver script must run on that account (autoexec) and share this workspace folder.
#
# Setup once: termux-setup-storage ; edit CONFIG below. Keep Termux alive: termux-wake-lock, battery optimisation off.

# ===================== CONFIG =====================
WORKSPACE="/storage/emulated/0/Delta/Workspace"   # executor workspace; check with: ls /storage/emulated/0/Delta
PACKAGE="com.roblox.client"                       # the RECEIVER's Roblox app package
PLACE_ID=""                                       # default placeId for bare job ids
JOBS_FILE="$HOME/apl_jobs.txt"
STAY=120          # several jobs: idle seconds before moving to the next
JOIN_WAIT=90      # seconds to land in the target server before a try counts as failed
MAX_TRIES=3
SKIP_DEAD=900
CHECK=10
ROOT=0            # 1 = run `am` through su
# ==================================================

DIR="$WORKSPACE/AutoTrade"
RX="$DIR/receiver.txt"
LOG="$HOME/apl_join.log"
DRY_RUN=${DRY_RUN:-0}

log() { echo "$(date '+%H:%M:%S') $*" | tee -a "$LOG"; }

case "$1" in
  add)   shift; for j in "$@"; do echo "$j" >> "$JOBS_FILE"; done; echo "added; now:"; cat -n "$JOBS_FILE"; exit 0 ;;
  clear) : > "$JOBS_FILE"; echo "list cleared"; exit 0 ;;
  list)  [ -f "$JOBS_FILE" ] && cat -n "$JOBS_FILE" || echo "(empty)"; exit 0 ;;
esac

json_num()  { grep -o "\"$2\":[0-9.]*" "$1" 2>/dev/null | head -1 | cut -d: -f2 | cut -d. -f1; }
json_str()  { grep -o "\"$2\":\"[^\"]*\"" "$1" 2>/dev/null | head -1 | cut -d'"' -f4; }
json_bool() { grep -o "\"$2\":[a-z]*" "$1" 2>/dev/null | head -1 | cut -d: -f2; }

declare -A PLACEOF DEAD
CANDS=()      # job ids that are currently allowed, in file order

read_jobs() {
  local line p j now; now=$(date +%s)
  declare -A seen=()
  CANDS=()
  [ -f "$JOBS_FILE" ] || return
  while IFS= read -r line || [ -n "$line" ]; do
    line=${line%%#*}
    line=$(printf '%s' "$line" | tr -d '\r' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    [ -z "$line" ] && continue
    if [[ "$line" =~ ^([0-9]+)[:,[:space:]]+([0-9a-fA-F-]{36})$ ]]; then p=${BASH_REMATCH[1]}; j=${BASH_REMATCH[2]}
    elif [[ "$line" =~ ^([0-9a-fA-F-]{36})$ ]]; then p=$PLACE_ID; j=$line
    else log "ignoring line (not a job id): $line"; continue; fi
    [ -n "${seen[$j]}" ] && continue
    seen[$j]=1; PLACEOF[$j]=$p
    [ -n "${DEAD[$j]}" ] && [ "${DEAD[$j]}" -gt "$now" ] && continue   # skipped for a while
    CANDS+=("$j")
  done < "$JOBS_FILE"
}

next_job() { # after $1, wrapping
  local i
  for i in "${!CANDS[@]}"; do
    if [ "${CANDS[$i]}" = "$1" ]; then echo "${CANDS[$(( (i + 1) % ${#CANDS[@]} ))]}"; return; fi
  done
  echo "${CANDS[0]}"
}

launch_job() {
  local job="$1" place="${PLACEOF[$1]}" url
  [ -z "$place" ] && place=$(json_num "$RX" placeId)
  [ -z "$place" ] && { log "no placeId for $job - set PLACE_ID or use placeId:jobId"; return 1; }
  url="roblox://experiences/start?placeId=${place}&gameInstanceId=${job}"
  log "launch $PACKAGE -> $url"
  [ "$DRY_RUN" = 1 ] && return 0
  if [ "$ROOT" = 1 ]; then
    su -c "am start -a android.intent.action.VIEW -d '$url' -p $PACKAGE" >/dev/null 2>&1
  else
    am start -a android.intent.action.VIEW -d "$url" -p "$PACKAGE" >/dev/null 2>&1
  fi
}

[ "$DRY_RUN" = 1 ] || { command -v termux-wake-lock >/dev/null && termux-wake-lock; }
[ -d "$DIR" ] || log "WARNING: $DIR not found - check WORKSPACE and run termux-setup-storage"
log "apl_join started; list: $JOBS_FILE"

CUR=""; LAUNCH_AT=0; TRIES=0; LANDED_AT=0; WARNED=0
while true; do
  now=$(date +%s)
  read_jobs
  if [ ${#CANDS[@]} -eq 0 ]; then
    [ "$WARNED" = 0 ] && { log "no job ids yet: bash apl_join.sh add <jobId>"; WARNED=1; }
    sleep "$CHECK"; continue
  fi
  WARNED=0

  # keep the current target while it is still in the list, else start with the first
  found=0; for j in "${CANDS[@]}"; do [ "$j" = "$CUR" ] && found=1; done
  if [ "$found" = 0 ]; then CUR="${CANDS[0]}"; TRIES=0; LANDED_AT=0; LAUNCH_AT=0; log "target: $CUR"; fi

  # where is the receiver right now? (only trust a fresh receiver.txt)
  rt=$(json_num "$RX" t); rj=""; busy=""
  if [ -n "$rt" ] && [ $(( now - rt )) -lt 30 ]; then rj=$(json_str "$RX" jobId); busy=$(json_bool "$RX" busy); fi

  if [ "$rj" = "$CUR" ]; then
    TRIES=0; [ "$LANDED_AT" = 0 ] && { LANDED_AT=$now; log "receiver is in $CUR"; }
    if [ ${#CANDS[@]} -gt 1 ] && [ "$busy" != "true" ]; then
      act=$(json_num "$RX" lastActivity); fs=$(json_num "$RX" freeSince)
      last=$LANDED_AT; [ -n "$act" ] && [ "$act" -gt "$last" ] && last=$act; [ -n "$fs" ] && [ "$fs" -gt "$last" ] && last=$fs
      if [ $(( now - last )) -ge "$STAY" ]; then
        CUR=$(next_job "$CUR"); TRIES=0; LANDED_AT=0; LAUNCH_AT=$now
        log "idle ${STAY}s -> next server $CUR"; launch_job "$CUR"
      fi
    fi
  elif [ "$busy" = "true" ]; then
    :   # mid-trade in another server: do not pull it away
  elif [ $(( now - LAUNCH_AT )) -ge "$JOIN_WAIT" ]; then
    if [ "$LAUNCH_AT" -gt 0 ] && [ "$TRIES" -ge "$MAX_TRIES" ]; then
      log "cannot land in $CUR after $MAX_TRIES tries -> skipping it for ${SKIP_DEAD}s"
      DEAD[$CUR]=$(( now + SKIP_DEAD )); TRIES=0
      if [ ${#CANDS[@]} -gt 1 ]; then CUR=$(next_job "$CUR"); fi
    fi
    LANDED_AT=0; LAUNCH_AT=$now; TRIES=$(( TRIES + 1 ))
    launch_job "$CUR"
  fi
  sleep "$CHECK"
done
