#!/usr/bin/env bash
# @name: Coffee Shop — Morning Ops
# @description: A playful end-to-end demo: open the shop, brew, serve orders, and close the shift
# @arg: store-id|downtown-01|Store identifier
# @arg: barista|Alex|Barista on duty
# @env: RUSH_MODE|false|Simulate a busy morning rush
# @env: SIM_SPEED|1|Speed multiplier (2 = twice as fast)
# @env: STEP_PAUSE|2|Pause in seconds between steps

set -euo pipefail

STORE_ID="${1:-downtown-01}"
BARISTA="${2:-Alex}"
RUSH_MODE="${RUSH_MODE:-false}"
SIM_SPEED="${SIM_SPEED:-1}"
STEP_PAUSE="${STEP_PAUSE:-2}"

ORDERS=("latte:O-1001" "cortado:O-1002" "cold-brew:O-1003" "matcha:O-1004")

AMBER='\033[1;33m'
MAGENTA='\033[1;35m'
BLUE='\033[1;34m'
GREEN='\033[1;32m'
RED='\033[1;31m'
RESET='\033[0m'

sleep_ms() {
  local seconds="$1"
  sleep "$(awk -v s="$seconds" -v sp="$SIM_SPEED" 'BEGIN { printf "%.2f", s / sp }')"
}

pause_between_steps() {
  sleep_ms "${STEP_PAUSE}"
}

banner() {
  echo -e "${AMBER}═══════════════════════════════════════════════════════════════${RESET}"
  echo -e "${AMBER}  $1${RESET}"
  echo -e "${AMBER}═══════════════════════════════════════════════════════════════${RESET}"
}

info()    { echo -e "${BLUE}[i]${RESET} $*"; }
success() { echo -e "${GREEN}[+]${RESET} $*"; }
warn()    { echo -e "${RED}[WARN]${RESET} $*" >&2; }

roll_dice() {
  echo $((RANDOM % 100 + 1))
}

banner "RUNBOOK — COFFEE SHOP MORNING OPS"
info "Store: ${STORE_ID} | Barista: ${BARISTA}"
info "Rush mode: ${RUSH_MODE}"
info "Shift started at $(date '+%H:%M:%S')"
echo ""
pause_between_steps

banner "Paso 0: Open shop & equipment check"
info "Unlocking doors and disabling alarm..."
sleep_ms 0.6
success "Front door: open"
success "Alarm system: disarmed"

for machine in grinder espresso steamer; do
  info "Self-test: ${machine}..."
  sleep_ms 0.5
  if [[ "$(roll_dice)" -gt 95 ]]; then
    warn "${machine} reported low pressure — running auto-purge"
    sleep_ms 0.4
    success "${machine}: recovered"
  else
    success "${machine}: OK"
  fi
done
echo ""
pause_between_steps

banner "Paso 1: Dial in the espresso"
info "Purging group heads..."
sleep_ms 0.8
info "Pulling test shot (18g in / 36g out, 28s)..."
sleep_ms 1.2

EXTRACTION="$(roll_dice)"
if [[ "$EXTRACTION" -lt 30 ]]; then
  warn "Shot ran fast (${EXTRACTION}ml equivalent) — grinding finer"
  sleep_ms 0.6
  info "Retry shot..."
  sleep_ms 1.0
fi

success "Taste panel: balanced acidity, caramel finish"
success "Recipe locked for today's batch"
echo ""
pause_between_steps

banner "Paso 2: Morning order queue"
if [[ "$RUSH_MODE" == "true" ]]; then
  info "RUSH MODE — doubling ticket velocity"
  ORDERS+=("flat-white:O-1005" "espresso:O-1006")
fi

QUEUE_SIZE="${#ORDERS[@]}"
info "Tickets in queue: ${QUEUE_SIZE}"
echo ""

SERVED=0
for ticket in "${ORDERS[@]}"; do
  drink="${ticket%%:*}"
  order_id="${ticket##*:}"

  info "Ticket ${order_id}: preparing ${drink}..."
  sleep_ms 0.9
  info "  → grind / extract / steam"
  sleep_ms 0.7

  if [[ "$drink" == "matcha" ]]; then
    info "  → whisking ceremonial grade matcha"
    sleep_ms 0.5
  fi

  success "${order_id} ready at pickup counter (${drink})"
  SERVED=$((SERVED + 1))
  echo ""
done

success "Served ${SERVED}/${QUEUE_SIZE} orders"
echo ""
pause_between_steps

banner "Paso 3: Inventory & cooler check"
declare -A STOCK=(
  [oat-milk]=72
  [whole-beans]=41
  [cups-12oz]=88
  [sleeves]=12
)

for item in "${!STOCK[@]}"; do
  pct="${STOCK[$item]}"
  info "Stock ${item}: ${pct}%"
  sleep_ms 0.35
  if [[ "$pct" -lt 20 ]]; then
    warn "Reorder triggered for ${item}"
  fi
done

success "Cooler temp: 3.2°C (within range)"
success "Waste log updated: 2 expired pastries discarded"
echo ""
pause_between_steps

banner "Paso 4: Close morning shift handoff"
info "Printing Z-report for ${STORE_ID}..."
sleep_ms 1.0
cat <<EOF
──────────────────────────────────────
  STORE:     ${STORE_ID}
  BARISTA:   ${BARISTA}
  TICKETS:   ${SERVED}
  NET SALES: \$$(awk -v n="$SERVED" 'BEGIN { printf "%.2f", n * 4.75 }')
  TIPS:      \$$(awk -v n="$SERVED" 'BEGIN { printf "%.2f", n * 0.85 }')
──────────────────────────────────────
EOF
success "POS batch closed"
info "Leaving note for afternoon crew: ice delivery at 14:00"
echo ""
pause_between_steps

banner "Resumen"
success "Morning ops complete — ${STORE_ID} is ready for the lunch crew."
echo ""
echo "Handoff notes:"
echo "  - Beans calibrated"
echo "  - ${SERVED} drinks served"
echo "  - Reorder flagged: sleeves"
