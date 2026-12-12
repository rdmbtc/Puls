#!/bin/bash
# Проверка эндпоинтов /api/pari на живом бэкенде.
# Использование: ./test_pari_api.sh [base_url]
BASE=${1:-http://127.0.0.1:3000}
pass=0; fail=0

check() {
  local name="$1" url="$2" expect="$3"
  local body; body=$(curl -s -m 20 "$url")
  if echo "$body" | grep -q "$expect"; then
    echo "  PASS $name"
    pass=$((pass+1))
  else
    echo "  FAIL $name → $(echo "$body" | head -c 160)"
    fail=$((fail+1))
  fi
  echo "$body" | head -c 400; echo
}

echo "base: $BASE"
check "status"   "$BASE/api/pari/status"          '"mode":"pari-mutuel"'
check "factory"  "$BASE/api/pari/factory"         '"marketCount"'
check "markets"  "$BASE/api/pari/markets?limit=3" '"items"'
check "market 0" "$BASE/api/pari/markets/0"       '"question"'
check "preview"  "$BASE/api/pari/preview/0?user=0xD138925168aD03fEe0Cca73cD949F1077C82c093" '"onChain"'
check "bad id"   "$BASE/api/pari/markets/99999"   '"ok":false'

echo
echo "итог: $pass прошло, $fail провалилось"
[ "$fail" -eq 0 ]
