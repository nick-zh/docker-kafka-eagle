#!/usr/bin/env bash
set -euo pipefail

base="${EFAK_TEST_URL:-http://127.0.0.1:8048}"
admin="${EFAK_TEST_ADMIN:-admin}"
password="${EFAK_TEST_PASSWORD:-password}"
username="efak-smoke-$(date +%s)-$$"
tmp="$(mktemp -d)"
id=""

cleanup() {
  if [ -n "$id" ]; then
    curl -fsS -X DELETE -b "$tmp/admin" "$base/api/users/$id" > /dev/null || echo "Could not delete test user $username" >&2
  fi
  rm -f "$tmp/admin" "$tmp/user"
  rmdir "$tmp"
}
trap cleanup EXIT

login() {
  curl -fsS -c "$3" -H 'X-Requested-With: XMLHttpRequest' \
    --data-urlencode "username=$1" --data-urlencode "password=$2" "$base/login.do" |
    jq -e '.success == true' > /dev/null
}

login "$admin" "$password" "$tmp/admin"
curl -fsS -b "$tmp/admin" "$base/api/brokers/cluster/stats" | jq -e 'has("totalNodes")' > /dev/null
created="$(curl -fsS -b "$tmp/admin" -H 'Content-Type: application/json' \
  -d "$(jq -nc --arg name "$username" '{username:$name, roles:"ROLE_USER"}')" "$base/api/users")"
user_password="$(echo "$created" | jq -er '.generatedPassword')"
id="$(curl -fsS -G -b "$tmp/admin" --data-urlencode "search=$username" "$base/api/users/page" |
  jq -er --arg name "$username" '.users[] | select(.username == $name) | .id')"

login "$username" "$user_password" "$tmp/user"
curl -fsS -b "$tmp/user" "$base/api/users/current" > /dev/null
status="$(curl -sS -o /dev/null -w '%{http_code}' -b "$tmp/user" \
  -H 'Content-Type: application/json' -d '{}' "$base/api/users")"
[ "$status" = 403 ]
status="$(curl -sS -o /dev/null -w '%{http_code}' -X PUT -b "$tmp/user" \
  -H 'Content-Type: application/json' -d '{}' "$base/api/users/$id")"
[ "$status" = 403 ]
curl -fsS -b "$tmp/user" -H 'Content-Type: application/json' \
  -d "$(jq -nc --arg current "$user_password" '{currentPassword:$current, newPassword:"smoke-test-password"}')" \
  "$base/api/users/$id/reset-password" > /dev/null
login "$username" "smoke-test-password" "$tmp/user"
echo "HTTP login, broker stats and user authorization checks passed"
