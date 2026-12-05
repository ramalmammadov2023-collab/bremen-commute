#!/usr/bin/env bash
# Unit-style tests for the commute program.
# Uses the Docker image by default:   bash test.sh
# Or a local binary instead:          COMMUTE_BIN=./commute bash test.sh
# Other image:                        IMAGE=commute:1.1 bash test.sh

IMAGE="${IMAGE:-commute:1.0}"
PASS=0
FAIL=0

run() {
  if [ -n "${COMMUTE_BIN:-}" ]; then
    "$COMMUTE_BIN" "$@"
  else
    docker run --rm "$IMAGE" "$@"
  fi
}

# check "description" "expected text in output" <args...>
check() {
  local desc="$1" expected="$2"
  shift 2
  local out
  out=$(run "$@" 2>&1)
  if printf '%s' "$out" | grep -qF -- "$expected"; then
    echo "PASS: $desc"; PASS=$((PASS + 1))
  else
    echo "FAIL: $desc"
    echo "      expected to find: $expected"
    echo "      got: $out"
    FAIL=$((FAIL + 1))
  fi
}

# check_error "description" "expected error text" <args...>  (must exit with 1)
check_error() {
  local desc="$1" expected="$2"
  shift 2
  local out code
  out=$(run "$@" 2>&1); code=$?
  if [ "$code" -eq 1 ] && printf '%s' "$out" | grep -qF -- "$expected"; then
    echo "PASS: $desc"; PASS=$((PASS + 1))
  else
    echo "FAIL: $desc (exit code $code)"
    echo "      expected error: $expected"
    echo "      got: $out"
    FAIL=$((FAIL + 1))
  fi
}

echo "== normal cases =="
check "6 km: bike is best overall"          '"best_overall": "bike"'        6 40 3.20 49 0.05 6 8
check "6 km: walking takes 72 minutes"      '"minutes_per_trip": 72.0'      6 40 3.20 49 0.05 6 8
check "bike cost = km * trips * cost/km"    '"cost_per_month": 12.00'       6 40 3.20 49 0.05 6 8
check "pass break-even is 16 trips"         '"pass_breakeven_trips": 16'    6 40 3.20 49 0.05 6 8
check "40 trips: pass is worth it"          '"pass_worth_it": true'         6 40 3.20 49 0.05 6 8
check "5 trips: pass is NOT worth it"       '"pass_worth_it": false'        6 5 3.20 49 0.05 6 8
check "5 trips: tram uses single tickets"   '"cost_per_month": 16.00'       6 5 3.20 49 0.05 6 8

echo "== value of time changes the winner =="
check "time worth 0: walking wins on score" '"best_overall": "walk"'        3 40 3.2 49 0.05 6 0
check "10 km, no wait: tram is fastest"     '"fastest": "tram"'             10 40 3.2 49 0.05 0 50
check "10 km, time worth 50: tram is best"  '"best_overall": "tram"'        10 40 3.2 49 0.05 0 50

echo "== boundaries =="
check "6.0 km: walking still feasible"      '"name": "walk", "minutes_per_trip": 72.0, "cost_per_month": 0.00, "hours_per_month": 48.0, "score": 384.00, "feasible": true' 6 40 3.2 49 0.05 6 8
check "6.1 km: walking not feasible"        '"feasible": false'             6.1 40 3.2 49 0.05 6 8
check "20 km: tram is fastest"              '"fastest": "tram"'             20 40 3.2 49 0.05 6 8
check "100 km is accepted"                  '"best_overall": "tram"'        100 40 3.2 49 0.05 6 8
check "free tickets: no break-even (-1)"    '"pass_breakeven_trips": -1'    6 40 0 0 0.05 6 8

echo "== invalid input =="
check_error "no arguments"                  "expected 7 arguments"
check_error "too few arguments"             "expected 7 arguments"          6 40
check_error "text instead of number"        "plain numbers"                 abc 40 3.2 49 0.05 6 8
check_error "NaN is rejected"               "plain numbers"                 6 40 3.2 49 0.05 6 nan
check_error "distance 0"                    "distance_km"                   0 40 3.2 49 0.05 6 8
check_error "distance over 100"             "distance_km"                   100.1 40 3.2 49 0.05 6 8
check_error "negative distance"             "distance_km"                   -3 40 3.2 49 0.05 6 8
check_error "zero trips"                    "trips_per_month"               6 0 3.2 49 0.05 6 8
check_error "more than 500 trips"           "trips_per_month"               6 501 3.2 49 0.05 6 8
check_error "negative ticket price"         "ticket prices"                 6 40 -1 49 0.05 6 8
check_error "negative bike cost"            "bike_cost_per_km"              6 40 3.2 49 -0.05 6 8
check_error "waiting time over 120"         "tram_wait_min"                 6 40 3.2 49 0.05 121 8
check_error "negative value of time"        "value_of_time"                 6 40 3.2 49 0.05 6 -1

echo
echo "Passed: $PASS   Failed: $FAIL"
[ "$FAIL" -eq 0 ]
