#!/usr/bin/env bash
# @name: Health Check
# @description: Checks multiple service endpoints and reports overall status
# @arg: timeout|3|Request timeout in seconds per endpoint
# @env: BASE_URL|https://httpbin.org|Base URL for health endpoints

set -euo pipefail

TIMEOUT="${1:-3}"
BASE_URL="${BASE_URL:-https://httpbin.org}"

declare -a ENDPOINTS=(
  "/status/200"
  "/status/200"
  "/delay/1"
  "/status/503"
)

PASS=0
FAIL=0

echo "[INFO] Running health checks against $BASE_URL"
echo "[INFO] Timeout: ${TIMEOUT}s per endpoint"
echo ""

check_endpoint() {
  local path="$1"
  local url="${BASE_URL}${path}"
  local code

  echo -n "[INFO] Checking $url ... "

  if ! code=$(curl -s -o /dev/null -w "%{http_code}" --max-time "$TIMEOUT" "$url" 2>/dev/null); then
    echo "FAILED (connection error)" >&2
    return 1
  fi

  if [[ "$code" -ge 200 && "$code" -lt 300 ]]; then
    echo "OK ($code)"
    return 0
  fi

  echo "FAILED (HTTP $code)" >&2
  return 1
}

for endpoint in "${ENDPOINTS[@]}"; do
  if check_endpoint "$endpoint"; then
    PASS=$((PASS + 1))
  else
    FAIL=$((FAIL + 1))
  fi
done

echo ""
echo "[INFO] Results: $PASS passed, $FAIL failed"

if [[ "$FAIL" -gt 0 ]]; then
  echo "[ERROR] Health check failed" >&2
  exit 1
fi

echo "[INFO] All health checks passed"
