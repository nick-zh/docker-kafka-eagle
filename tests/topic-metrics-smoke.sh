#!/usr/bin/env bash
set -euo pipefail

base="${EFAK_TEST_URL:-http://127.0.0.1:8048}"
cluster="${EFAK_TEST_CLUSTER:-cluster-1}"
admin="${EFAK_TEST_ADMIN:-admin}"
password="${EFAK_TEST_PASSWORD:-password}"
cookie="$(mktemp)"
trap 'rm -f "$cookie"' EXIT

curl -fsS -c "$cookie" -H 'X-Requested-With: XMLHttpRequest' \
  --data-urlencode "username=$admin" --data-urlencode "password=$password" "$base/login.do" |
  jq -e '.success == true' > /dev/null

metrics="$(curl -fsS -G -b "$cookie" --data-urlencode "cid=$cluster" "$base/dashboard/api/debug/metrics-info")"
log_count="$(echo "$metrics" | jq -er '[.data[] | select(.metric_type == "log_size") | .count] | add | select(. > 0)')"
capacity_count="$(echo "$metrics" | jq -er '[.data[] | select(.metric_type == "capacity") | .count] | add | select(. > 0)')"
curl -fsS -G -b "$cookie" --data-urlencode "cid=$cluster" "$base/dashboard/api/topics" |
  jq -e --argjson logs "$log_count" --argjson capacities "$capacity_count" \
    '.success == true and (.data.values | add) == $logs and
      (.data.capacityDistribution.values | add) == $capacities' > /dev/null

echo "Topic activity and capacity distribution checks passed"
