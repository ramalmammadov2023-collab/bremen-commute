#!/bin/sh
# Tests for the website. Start the server first (python3 server.py), then:
#     sh test-web.sh
# Another address:  BASE=http://localhost:9000 sh test-web.sh

BASE="${BASE:-http://localhost:8000}"
PASS=0
FAIL=0
OK='distance=6&trips=40&single=3.20&pass=49&bikecost=0.05&wait=6&vot=8'

# check "description" "/path?query" "expected text in the response"
check() {
  body=$(curl -s "$BASE$2")
  if printf '%s' "$body" | grep -qF -- "$3"; then
    echo "PASS: $1"; PASS=$((PASS + 1))
  else
    echo "FAIL: $1"; echo "      expected: $3"; echo "      got: $body"
    FAIL=$((FAIL + 1))
  fi
}

# check_status "description" "/path?query" 200
check_status() {
  code=$(curl -s -o /dev/null -w '%{http_code}' "$BASE$2")
  if [ "$code" = "$3" ]; then
    echo "PASS: $1"; PASS=$((PASS + 1))
  else
    echo "FAIL: $1 (expected HTTP $3, got $code)"; FAIL=$((FAIL + 1))
  fi
}

check        "home page loads"               "/"                          "Bremen Commute"
check        "home page has the form"        "/"                          'id="commute-form"'
check        "health endpoint"               "/health"                    '"status": "ok"'
check        "metrics page is available"     "/metrics"                   "commute_calculations_total"
check        "valid request: bike wins"      "/calculate?$OK"             '"best_overall": "bike"'
check        "valid request: break-even"     "/calculate?$OK"             '"pass_breakeven_trips": 16'
check_status "valid request returns 200"     "/calculate?$OK"             200
check        "website equals C program"      "/calculate?distance=3&trips=40&single=3.2&pass=49&bikecost=0.05&wait=6&vot=0" '"best_overall": "walk"'
check_status "missing parameter -> 400"      "/calculate?distance=6"      400
check        "missing parameter message"     "/calculate?distance=6"      "missing parameter: trips"
check_status "text instead of number -> 400" "/calculate?distance=abc&trips=40&single=3.2&pass=49&bikecost=0.05&wait=6&vot=8" 400
check        "C error is passed through"     "/calculate?distance=abc&trips=40&single=3.2&pass=49&bikecost=0.05&wait=6&vot=8" "plain numbers"
check        "negative distance rejected"    "/calculate?distance=-3&trips=40&single=3.2&pass=49&bikecost=0.05&wait=6&vot=8" "distance_km"
check_status "empty value -> 400"            "/calculate?distance=&trips=40&single=3.2&pass=49&bikecost=0.05&wait=6&vot=8" 400
check_status "unknown page -> 404"           "/nothing-here"              404
check        "injection attempt is harmless" "/calculate?distance=6;ls&trips=40&single=3.2&pass=49&bikecost=0.05&wait=6&vot=8" "plain numbers"

echo
echo "Passed: $PASS   Failed: $FAIL"
[ "$FAIL" -eq 0 ]
