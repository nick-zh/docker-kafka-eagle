#!/usr/bin/env bash
set -euo pipefail

group="${1:?Usage: bash tests/consumer-smoke.sh <group> <topic> [expected-lag]}"
topic="${2:?Usage: bash tests/consumer-smoke.sh <group> <topic> [expected-lag]}"
expected_lag="${3:-}"
base="${EFAK_TEST_URL:-http://127.0.0.1:8048}"
cluster="${EFAK_TEST_CLUSTER:-cluster-1}"
admin="${EFAK_TEST_ADMIN:-admin}"
password="${EFAK_TEST_PASSWORD:-password}"
cookie="$(mktemp)"
trap 'rm -f "$cookie"' EXIT

curl -fsS -c "$cookie" -H 'X-Requested-With: XMLHttpRequest' \
  --data-urlencode "username=$admin" --data-urlencode "password=$password" "$base/login.do" |
  jq -e '.success == true' > /dev/null

curl -fsS -G -b "$cookie" --data-urlencode "cid=$cluster" --data-urlencode "search=$group" \
  "$base/consumers/api/list" |
  jq -e --arg group "$group" --arg topic "$topic" --arg lag "$expected_lag" \
    '.success == true and any(.data.records[]; .groupId == $group and .topicName == $topic and
      ($lag == "" or .totalLag == ($lag | tonumber)))' > /dev/null

curl -fsS -G -b "$cookie" --data-urlencode "cid=$cluster" \
  "$base/consumers/api/idle-groups-trend" |
  jq -e '.success == true and (.data | length > 0) and
    any(.data[]; (.activeGroups + .idleGroups) > 0)' > /dev/null

echo "Consumer group and trend checks passed"
