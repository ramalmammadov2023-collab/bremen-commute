#!/bin/sh
# Tests for the monitoring level.
# Needs: python3 server.py (HOST=0.0.0.0) and docker compose up -d running.
#     sh test-monitoring.sh

BASE="${BASE:-http://localhost:8000}"
PROM="${PROM:-http://localhost:9090}"
PASS=0
FAIL=0

# check "description" "url" "expected text"
check() {
  body=$(curl -s "$2")
  if printf '%s' "$body" | grep -qF -- "$3"; then
    echo "PASS: $1"; PASS=$((PASS + 1))
  else
    echo "FAIL: $1"; echo "      expected: $3"; echo "      got: $(printf '%s' "$body" | head -c 300)"
    FAIL=$((FAIL + 1))
  fi
}

# wait up to 60 s for Prometheus to answer
i=0
until curl -sf "$PROM/-/ready" > /dev/null 2>&1 || [ "$i" -ge 60 ]; do i=$((i + 1)); sleep 1; done

# make some traffic: 1 good request, 1 bad request
curl -s "$BASE/calculate?distance=6&trips=40&single=3.2&pass=49&bikecost=0.05&wait=6&vot=8" > /dev/null
curl -s "$BASE/calculate?distance=abc&trips=40&single=3.2&pass=49&bikecost=0.05&wait=6&vot=8" > /dev/null

check "metrics page has the ok counter"    "$BASE/metrics" 'commute_calculations_total{result="ok"}'
check "metrics page has the error counter" "$BASE/metrics" 'commute_calculations_total{result="error"}'
check "metrics page has the timing"        "$BASE/metrics" "commute_calculation_seconds_count"
check "metrics page has the winner count"  "$BASE/metrics" 'commute_best_overall_total{mode="bike"}'
check "prometheus is ready"                "$PROM/-/ready" "Ready"
check "alert CommuteWebsiteDown is loaded" "$PROM/api/v1/rules" "CommuteWebsiteDown"
check "alert CommuteManyErrors is loaded"  "$PROM/api/v1/rules" "CommuteManyErrors"

# Prometheus scrapes every 5 s: wait until the target is UP (max 30 s)
i=0
until curl -s "$PROM/api/v1/targets" | grep -q '"health":"up"' || [ "$i" -ge 30 ]; do i=$((i + 1)); sleep 1; done
check "prometheus scrapes the website"     "$PROM/api/v1/targets" '"health":"up"'

echo
echo "Passed: $PASS   Failed: $FAIL"
[ "$FAIL" -eq 0 ]
