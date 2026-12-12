#!/usr/bin/env bash
# generate_ledger.sh - builds the Markdown audit report for a directory of CSV batches
# Usage: ./scripts/generate_ledger.sh [target_dir] (default: batches)
target_dir="${1:-batches}"
maintainer_id="231008974"
high_value_limit=700

if [[ ! -d "$target_dir" ]]; then
  echo "ERROR: directory not found: $target_dir" >&2
  exit 1
fi

shopt -s nullglob
csv_files=("$target_dir"/*.csv)
if (( ${#csv_files[@]} == 0 )); then
  echo "ERROR: no .csv files found in $target_dir" >&2
  exit 1
fi

declare -A cat_tx cat_approved cat_issues
total_tx=0
approved_volume=0
total_issues=0
high_value_tx=0

for filepath in "${csv_files[@]}"; do
  while IFS=, read -r tx_id category status amount; do
    [[ -z "$tx_id" ]] && continue
    total_tx=$(( total_tx + 1 ))
    cat_tx["$category"]=$(( ${cat_tx["$category"]:-0} + 1 ))
    if [[ "$status" == "APPROVED" ]]; then
      approved_volume=$(( approved_volume + amount ))
      cat_approved["$category"]=$(( ${cat_approved["$category"]:-0} + amount ))
    fi
    if [[ "$status" == "FLAGGED" || "$status" == "DECLINED" ]]; then
      total_issues=$(( total_issues + 1 ))
      cat_issues["$category"]=$(( ${cat_issues["$category"]:-0} + 1 ))
    fi
    if (( amount > high_value_limit )); then
      high_value_tx=$(( high_value_tx + 1 ))
    fi
  done < "$filepath"
done

echo "# Payment Ledger Audit Report"
echo "-Maintainer ID: $maintainer_id"
echo "-Total Transactions: $total_tx"
echo "-Approved Volume: \$$approved_volume"
echo "-Flagged or Declined: $total_issues"
echo "-High-Value Transactions (>$high_value_limit): $high_value_tx"
echo
echo "## Breakdown by Category"
for category in "${!cat_tx[@]}"; do
  approved="${cat_approved["$category"]:-0}"
  issues="${cat_issues["$category"]:-0}"
  if (( issues > 0 )); then
    flag="[REVIEW]"
  else
    flag="[CLEAR]"
  fi
  printf -- "-%s: %d transactions (\$%d approved, %d issues) %s\n" \
    "$category" "${cat_tx["$category"]}" "$approved" "$issues" "$flag"
done | sort
CARD_NUMBER=4111-2222-3333-4444
