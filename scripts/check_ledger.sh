#!/usr/bin/env bash
# check_ledger.sh - 5-phase CI quality gate for the payment ledger repository
# Usage: ./scripts/check_ledger.sh (run from the repository root)
cd "$(dirname "$0")/.." || { echo "ERROR: cannot enter repository root" >&2; exit 1; }

failures=0
pass() { echo "[PASS] $1"; }
fail() { echo "[FAIL] $1"; failures=$(( failures + 1 )); }

check_structure() {
  local dir
  for dir in batches scripts tests/sample_batches; do
    if [[ -d "$dir" ]]; then
      pass "directory exists: $dir"
    else
      fail "missing directory: $dir"
    fi
  done
  if [[ -f tests/expected_output.txt ]]; then
    pass "file exists: tests/expected_output.txt"
  else
    fail "missing file: tests/expected_output.txt"
  fi
}

check_scripts() {
  local script first_line count=0
  shopt -s nullglob
  for script in scripts/*.sh; do
    count=$(( count + 1 ))
    first_line="$(head -n 1 "$script")"
    if [[ "$first_line" == "#!/usr/bin/env bash" || "$first_line" == "#!/bin/bash" ]]; then
      pass "shebang ok: $script"
    else
      fail "bad shebang in $script (found: $first_line)"
    fi
    if [[ -x "$script" ]]; then
      pass "executable: $script"
    else
      fail "not executable: $script (run: chmod +x $script)"
    fi
    if bash -n "$script" 2>/dev/null; then
      pass "syntax ok: $script"
    else
      fail "syntax error in $script (run: bash -n $script to see it)"
    fi
  done
  if (( count == 0 )); then
    fail "no .sh files found in scripts/"
  fi
}

check_secrets() {
  local hits
  hits="$(grep -rnE --exclude="check_ledger.sh" "CARD_NUMBER=|CVV=|SECRET_KEY=" batches/ scripts/ 2>/dev/null)"
  if [[ -z "$hits" ]]; then
    pass "no leaked secrets found in batches/ or scripts/"
  else
    fail "possible leaked secret found:"
    printf '%s\n' "$hits"
  fi
}

check_batches() {
  local file line_no tx_id category status amount extra count=0
  shopt -s nullglob
  for file in batches/*.csv; do
    count=$(( count + 1 ))
    if [[ ! -s "$file" ]]; then
      fail "empty file: $file"
      continue
    fi
    line_no=0
    while IFS=, read -r tx_id category status amount extra; do
      line_no=$(( line_no + 1 ))
      if [[ -z "$tx_id" || -z "$category" || -z "$status" || -z "$amount" || -n "$extra" ]]; then
        fail "$file line $line_no: expected exactly 4 non-empty columns"
        continue
      fi
      if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
        fail "$file line $line_no: invalid status '$status'"
      fi
      if [[ ! "$amount" =~ ^[0-9]+$ ]]; then
        fail "$file line $line_no: amount '$amount' is not a positive integer"
      fi
    done < "$file"
  done
  if (( count == 0 )); then
    fail "no CSV files found in batches/"
  else
    pass "$count CSV file(s) validated"
  fi
}

check_functional_test() {
  local diff_output
  if [[ ! -x scripts/generate_ledger.sh ]]; then
    fail "functional test skipped: scripts/generate_ledger.sh is not executable"
    return
  fi
  if diff_output="$(diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt 2>&1)"; then
    pass "generated report matches tests/expected_output.txt"
  else
    fail "generated report does not match tests/expected_output.txt:"
    printf '%s\n' "$diff_output"
  fi
}

echo "=== Phase 1: Structure ==="
check_structure
echo "=== Phase 2: Script hygiene and syntax ==="
check_scripts
echo "=== Phase 3: Secret scan ==="
check_secrets
echo "=== Phase 4: CSV schema validation ==="
check_batches
echo "=== Phase 5: Functional test (diff -u) ==="
check_functional_test

echo "======================================"
if (( failures == 0 )); then
  echo "RESULT: ALL CHECKS PASSED!"
  exit 0
else
  echo "RESULT: $failures CHECK(S) FAILED!" >&2
  exit 1
fi
