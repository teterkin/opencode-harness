set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BASE="$(mktemp -d "${TMPDIR:-/tmp}/harness-todo-XXXXXX")"
trap 'rm -rf "$BASE"' EXIT

PASS=0
FAIL=0

check() {
    local label="$1" expected="$2" actual="$3"
    if [[ "$actual" == *"$expected"* ]]; then
        printf '  ok   %s\n' "$label"
        PASS=$((PASS + 1))
    else
        printf '  FAIL %s\n       ожидал: %s\n       получил: %s\n' "$label" "$expected" "$actual"
        FAIL=$((FAIL + 1))
    fi
}

check_absent() {
    local label="$1" needle="$2" haystack="$3"
    if [[ "$haystack" != *"$needle"* ]]; then
        printf '  ok   %s\n' "$label"
        PASS=$((PASS + 1))
    else
        printf '  FAIL %s\n       не ожидалось: %s\n' "$label" "$needle"
        FAIL=$((FAIL + 1))
    fi
}

check_eq() {
    local label="$1" expected="$2" actual="$3"
    if [[ "$actual" == "$expected" ]]; then
        printf '  ok   %s\n' "$label"
        PASS=$((PASS + 1))
    else
        printf '  FAIL %s\n       ожидал: [%s]\n       получил: [%s]\n' "$label" "$expected" "$actual"
        FAIL=$((FAIL + 1))
    fi
}

PYTHON_DIR="$(dirname "$(command -v python3)")"

make_fake_opencode() {
    local dir="$1" supports="$2"
    mkdir -p "$dir/bin"
    {
        printf '#!/bin/sh\n'
        if [[ "$supports" == "yes" ]]; then
            printf '# experimental.todo\n'
        fi
        printf 'printf "opencode v2.5.1\\n"\n'
    } > "$dir/bin/opencode"
    chmod +x "$dir/bin/opencode"
}

run_install() {
    local dir="$1"
    shift
    env PATH="$dir/bin:$PYTHON_DIR:/usr/bin:/bin" \
        OPENCODE_CONFIG_DIR="$dir/cfg" \
        "$REPO_DIR/install.sh" "$@"
}

echo "== todowrite: поддержка есть =="
make_fake_opencode "$BASE/supported" yes
OUT="$(run_install "$BASE/supported" 2>&1)" && RC=0 || RC=$?
check_eq "supported: код 0" "0" "$RC"
check "supported: статус" "todowrite: доступен" "$OUT"
check "supported: experimental.todo" '"todo": true' \
    "$(cat "$BASE/supported/cfg/opencode.json" 2>&1)"

echo
echo "== todowrite: поддержки нет =="
make_fake_opencode "$BASE/unsupported" no
OUT="$(run_install "$BASE/unsupported" 2>&1)" && RC=0 || RC=$?
check_eq "unsupported: код 0" "0" "$RC"
check "unsupported: статус" "todowrite: недоступен" "$OUT"
check_absent "unsupported: нет experimental.todo" '"todo":' \
    "$(cat "$BASE/unsupported/cfg/opencode.json" 2>&1)"

echo
echo "== todowrite: пользователь выключил =="
make_fake_opencode "$BASE/disabled" yes
mkdir -p "$BASE/disabled/cfg"
cat > "$BASE/disabled/cfg/opencode.json" <<'JSON'
{
  "$schema": "https://opencode.ai/config.json",
  "experimental": {
    "todo": false
  }
}
JSON
OUT="$(run_install "$BASE/disabled" 2>&1)" && RC=0 || RC=$?
check_eq "disabled: код 0" "0" "$RC"
check "disabled: статус" "todowrite: доступен, но выключен" "$OUT"
check "disabled: false сохранён" '"todo": false' \
    "$(cat "$BASE/disabled/cfg/opencode.json" 2>&1)"

echo
echo "== todowrite: dry-run =="
make_fake_opencode "$BASE/dry" yes
OUT="$(run_install "$BASE/dry" --dry-run 2>&1)" && RC=0 || RC=$?
check_eq "dry-run: код 0" "0" "$RC"
check "dry-run: статус" "todowrite: доступен" "$OUT"
check "dry-run: план experimental" "+experimental" "$OUT"
check_absent "dry-run: конфиг не создан" "opencode.json" \
    "$(ls -A "$BASE/dry/cfg" 2>&1)"

echo
echo "== todowrite: dry-run без поддержки =="
make_fake_opencode "$BASE/dry-no" no
OUT="$(run_install "$BASE/dry-no" --dry-run 2>&1)" && RC=0 || RC=$?
check_eq "dry-run без поддержки: код 0" "0" "$RC"
check "dry-run без поддержки: статус" "todowrite: недоступен" "$OUT"
check_absent "dry-run без поддержки: нет experimental" "+experimental" "$OUT"

printf '\nитого: %d ok, %d провалено\n' "$PASS" "$FAIL"
[[ "$FAIL" -eq 0 ]]
