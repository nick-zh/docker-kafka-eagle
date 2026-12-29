# docker-kafka-eagle
[Eagle for Apache Kafka](https://www.kafka-eagle.org/) for docker  
EFAK is an easy and high-performance Kafka monitoring system.

## Announcement :loudspeaker:
I have created a new [dockerhub repo](https://hub.docker.com/r/nickzurich/efak) with the new name (EFAK)  
There is no hurry to migrate, i will keep kafka-eagle alive as long as there are image pulls.  
For now both repos will receive the same images / updates.

The upstream `v6.0.0` tag currently points to the same commit as `v5.1.0`, so
some upstream version strings still report 5.1.0.

## Supported tags
You can find the pre-built docker images [on dockerhub](https://hub.docker.com/r/nickzurich/kafka-eagle)  
Supported tags are:
- [latest](https://github.com/nick-zh/docker-kafka-eagle/blob/main/Dockerfile)
- 6.0.0 ([6.0.0](https://github.com/nick-zh/docker-kafka-eagle/blob/6.0.0/Dockerfile))
- [5.0.0](https://github.com/nick-zh/docker-kafka-eagle/blob/5.0.0/Dockerfile)
- [3.0.1](https://github.com/nick-zh/docker-kafka-eagle/blob/3.0.1/Dockerfile)
- [2.1.0](https://github.com/nick-zh/docker-kafka-eagle/blob/2.1.0/Dockerfile)
- [2.0.9](https://github.com/nick-zh/docker-kafka-eagle/blob/2.0.9/Dockerfile)
- [2.0.8](https://github.com/nick-zh/docker-kafka-eagle/blob/2.0.8/Dockerfile)
- [2.0.7](https://github.com/nick-zh/docker-kafka-eagle/blob/2.0.7/Dockerfile)
- [2.0.6](https://github.com/nick-zh/docker-kafka-eagle/blob/2.0.6/Dockerfile)
- [2.0.5](https://github.com/nick-zh/docker-kafka-eagle/blob/2.0.5/Dockerfile)
- [2.0.4](https://github.com/nick-zh/docker-kafka-eagle/blob/2.0.4/Dockerfile)

## Configurations
This image uses an embedded, file-based H2 database and requires Redis. See
[`application.yml`](application.yml) and the environment defaults in the
[`Dockerfile`](Dockerfile) for configuration. The bundled initialization script
is H2-specific; changing the database driver or URL to MySQL is not supported by
this image's initialization.

Spring resolves placeholders after parsing the YAML. Values are not parsed as
YAML, but nested `${...}` expressions in environment values are resolved too.

The initial cluster and broker are seeded from the `EFAK_CLUSTER_*` and
`EFAK_BROKER_*` variables. Existing entries are not overwritten on restart;
manage them in EFAK after initial setup. EFAK 6.0's `EFAK_ROLE` defaults to
`all`, and `EFAK_NODE_ID` is optional. The embedded H2 database is intended for
a single instance, not a shared distributed deployment.

Persist `/opt/efak/db` to keep users, cluster configuration and metrics across
container recreation. The example Compose file uses a named volume. Before
upgrading an existing deployment, back up its database while EFAK is stopped.
The new Compose volume does not automatically copy data from an old container
or a differently named volume; migrate that data explicitly before starting.

The default login is **admin / password**. Change it immediately and do not
expose the example deployment to untrusted networks. Upstream stores the
original user password in its database, so protect database backups and access
as sensitive data. Upstream also disables CSRF protection. The image restricts
user-management API access to administrators while allowing users to change
their own passwords. The example Kafka and ZooKeeper ports are exposed on the
host and the example services have no transport security.

## Test locally
1. Install Docker and Docker Compose.
2. Run:
```
docker compose up --build
```
Then visit:
```
http://localhost:8048/
Test user/password:  admin/password
```

### Smoke tests

With the example stack running, run:

```sh
bash tests/h2-init.sh <built-image-name>
bash tests/http-smoke.sh
bash tests/env-placeholder.sh <built-image-name>
```

To check a collected consumer group and its trend, wait for **Consumer Group
Monitor** to complete a collection, and run:

```sh
bash tests/consumer-smoke.sh <group> <topic> [expected-lag]
```

For dashboard metric checks, enable **Topic Monitor**, wait for topic metrics
to be collected, and run `bash tests/topic-metrics-smoke.sh`. Both monitoring
tests also accept `EFAK_TEST_URL` and `EFAK_TEST_CLUSTER`.

The H2 test uses a disposable database in a temporary container. The HTTP test
creates and deletes a temporary user; it requires `curl` and `jq`. Set
`EFAK_TEST_URL`, `EFAK_TEST_ADMIN`, and `EFAK_TEST_PASSWORD` to test a different
address or administrator account. The placeholder test starts disposable
EFAK and Redis containers and verifies the H2 password they receive.
