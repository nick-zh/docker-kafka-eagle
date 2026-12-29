#!/usr/bin/env bash
set -euo pipefail

image="${1:-efak6-validation-eagle}"
root="$(cd "$(dirname "$0")/.." && pwd)"

docker run --rm --entrypoint bash \
  -v "$root/init-db.sql:/tmp/init-db.sql.template:ro" "$image" -ec '
    export EFAK_CLUSTER_ID=cluster-1 EFAK_CLUSTER_NAME=default EFAK_CLUSTER_TYPE=dev
    export EFAK_BROKER_ID=1 EFAK_BROKER_HOST=kafka EFAK_BROKER_PORT=9092 EFAK_BROKER_JMX_PORT=9999
    vars='"'"'$EFAK_CLUSTER_ID $EFAK_CLUSTER_NAME $EFAK_CLUSTER_TYPE $EFAK_BROKER_ID $EFAK_BROKER_HOST $EFAK_BROKER_PORT $EFAK_BROKER_JMX_PORT'"'"'
    mkdir -p /tmp/h2-test
    cd /tmp/h2-test
    h2jar="$(jar tf /opt/efak/KafkaEagle.jar | grep -E "^BOOT-INF/lib/h2-[^/]+[.]jar$")"
    jar xf /opt/efak/KafkaEagle.jar "$h2jar"
    envsubst "$vars" < /tmp/init-db.sql.template > init.sql
    url="jdbc:h2:file:/tmp/h2-test/ke;MODE=MySQL;DATABASE_TO_LOWER=TRUE;DB_CLOSE_ON_EXIT=FALSE;NON_KEYWORDS=VALUE;CASE_INSENSITIVE_IDENTIFIERS=TRUE"
    run_sql() { java -cp "$h2jar" org.h2.tools.Shell -url "$url" -user SA -password "" -sql "$1"; }
    init() { java -cp "$h2jar" org.h2.tools.RunScript -url "$url" -user SA -password "" -script init.sql; }
    init
    result="$(run_sql "SELECT COUNT(*) AS enabled FROM ke_task_scheduler WHERE task_type = '"'"'consumer_monitor'"'"' AND status = '"'"'enabled'"'"';")"
    echo "$result" | grep -Eq "^1$"
    run_sql "UPDATE ke_users_info SET password = '"'"'changed-hash'"'"' WHERE username = '"'"'admin'"'"'; UPDATE ke_task_scheduler SET status = '"'"'disabled'"'"' WHERE task_name IN ('"'"'Cluster Health Check'"'"', '"'"'Consumer Group Monitor'"'"'); DROP TABLE ke_collect_round; ALTER TABLE ke_topics_metrics DROP COLUMN collect_round; ALTER TABLE ke_broker_metrics DROP COLUMN collect_round; ALTER TABLE ke_topic_instant_metrics DROP COLUMN collect_round;" > /dev/null
    init
    result="$(run_sql "SELECT (SELECT COUNT(*) FROM ke_users_info WHERE username = '"'"'admin'"'"' AND password = '"'"'changed-hash'"'"') AS users_ok, (SELECT COUNT(*) FROM ke_task_scheduler WHERE task_name = '"'"'Cluster Health Check'"'"' AND status = '"'"'disabled'"'"') AS tasks_ok, (SELECT COUNT(*) FROM ke_broker_info) AS brokers, (SELECT COUNT(*) FROM information_schema.columns WHERE table_name IN ('"'"'ke_topics_metrics'"'"', '"'"'ke_broker_metrics'"'"', '"'"'ke_topic_instant_metrics'"'"') AND column_name = '"'"'collect_round'"'"') AS columns_ok, (SELECT COUNT(*) FROM information_schema.tables WHERE table_name = '"'"'ke_collect_round'"'"') AS tables_ok;")"
    echo "$result"
    echo "$result" | grep -Eq "^1 +\\| 1 +\\| 1 +\\| 3 +\\| 1$"
    result="$(run_sql "SELECT COUNT(*) AS disabled FROM ke_task_scheduler WHERE task_type = '"'"'consumer_monitor'"'"' AND status = '"'"'disabled'"'"';")"
    echo "$result" | grep -Eq "^1$"
    init
    echo "H2 migration and restart checks passed"
  '
