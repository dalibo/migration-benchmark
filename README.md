# migbench

Benchmark comparing Oracle to PostgreSQL migration tools:
[ora2pg](https://ora2pg.darold.net/),
[credativ-pg-migrator](https://github.com/credativ/credativ-pg-migrator) and
PostgreSQL Migrator.

Each tool migrates the same Oracle dataset (`BIGCOPY.BIG*`) to PostgreSQL; we
measure time, resource usage, errors and fidelity of the result.


## Requirements

- Docker with Compose
- bash
- jq


## Create Oracle and Postgres services

``` console
$ docker compose up -d --wait
```

Oracle Free listens on `127.0.0.1:1521`, service `FREEPDB1`; tool containers
reach it as `oracle` on the `bench` network. `SYSTEM` password is read from
`secrets/oracle-password`, ignored by git.


## Setup dataset

``` console
$ bin/dataset.sh
```

## Build tools

``` console
$ docker compose build pg_migrate
```

Images pin tool version in a build argument, also exposed as labels, and
run as an unprivileged user in an empty `/work` directory.


## Run benchmark

``` console
$ bin/run-tool.sh pg_migrate
```
