#!/usr/bin/env bash
set -euo pipefail

image="${1:-efak6-validation-eagle}"
network=""
redis=""
app=""

cleanup() {
  if [ -n "$app" ]; then docker rm -fv "$app" > /dev/null; fi
  if [ -n "$redis" ]; then docker rm -f "$redis" > /dev/null; fi
  if [ -n "$network" ]; then docker network rm "$network" > /dev/null; fi
}
trap cleanup EXIT

network="$(docker network create "efak-placeholder-test-$$-$RANDOM")"
redis="$(docker run -d --network "$network" --network-alias redis redis:7-alpine)"
for _ in {1..30}; do
  if [ "$(docker exec "$redis" redis-cli ping 2>/dev/null || true)" = PONG ]; then break; fi
  sleep 1
done
[ "$(docker exec "$redis" redis-cli ping)" = PONG ]

check_password() {
  local description="$1" input="$2" expected="$3" started=false
  app="$(docker run -d --network "$network" -v /opt/efak/db \
    -e "EFAK_DB_PASSWORD=$input" -e 'EFAK_TEST_NESTED=nested: # value' \
    -e 'JAVA_OPTS=-Xms128m -Xmx512m' "$image")"
  for _ in {1..120}; do
    if docker logs "$app" 2>&1 | grep -qE 'Started .* in [0-9.]+ seconds'; then
      started=true
      break
    fi
    if [ "$(docker inspect -f '{{.State.Running}}' "$app")" != true ]; then break; fi
    sleep 2
  done
  if [ "$started" != true ]; then
    docker logs --tail 100 "$app" >&2
    echo "EFAK failed to start: $description" >&2
    return 1
  fi
  docker exec "$app" cmp /tmp/application.yml.template /opt/efak/config/application.yml
  docker stop "$app" > /dev/null

  docker run --rm --volumes-from "$app" -e "EXPECTED_PASSWORD=$expected" --entrypoint bash "$image" -ec '
    cd /tmp
    h2jar="$(jar tf /opt/efak/KafkaEagle.jar | grep -E "^BOOT-INF/lib/h2-[^/]+[.]jar$")"
    jar xf /opt/efak/KafkaEagle.jar "$h2jar"
    output="$(java -cp "$h2jar" org.h2.tools.Shell -url "$EFAK_DB_URL" -user "$EFAK_DB_USERNAME" -password "$EXPECTED_PASSWORD" -sql "SELECT '"'"'PASSWORD_MATCHED'"'"' AS result" 2>&1)"
    if ! echo "$output" | grep -qx PASSWORD_MATCHED; then
      echo "Database rejected the expected password:" >&2
      echo "$output" >&2
      exit 1
    fi
    output="$(java -cp "$h2jar" org.h2.tools.Shell -url "$EFAK_DB_URL" -user "$EFAK_DB_USERNAME" -password "incorrect-password" -sql "SELECT '"'"'PASSWORD_MATCHED'"'"' AS result" 2>&1 || true)"
    if echo "$output" | grep -qx PASSWORD_MATCHED; then
      echo "Database unexpectedly accepted an incorrect password" >&2
      exit 1
    fi
  '
  docker rm -v "$app" > /dev/null
  app=""
  echo "Passed: $description"
}

special=$'first: # comment\nsecond: [a, "b"]\n\'quoted\' \\\\ $cash'
check_password "YAML-special characters and newline" "$special" "$special"
check_password "nested Spring placeholder" '${EFAK_TEST_NESTED}' 'nested: # value'
