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

`bin/postgres-fingerprint.sh` prints the same fingerprint for a PostgreSQL
schema. Controls depend on the PostgreSQL type of each column, so that a
lossless conversion, such as `RAW(16)` to `uuid`, gives the same lines,
and a lossy one does not.

``` console
$ docker compose exec -T -u postgres -e PGDATABASE=postgres -e PGSCHEMA=bench postgres /migbench/bin/postgres-fingerprint.sh > postgres.txt
$ diff oracle.txt postgres.txt
```

`bin/postgres-fingerprint.sh` prints the same fingerprint for a PostgreSQL
schema. Controls depend on the PostgreSQL type of each column, so that a
lossless conversion, such as `RAW(16)` to `uuid`, gives the same lines,
and a lossy one does not.

PostgreSQL listens on `127.0.0.1:5432` and trusts every connection; tool
containers reach it as `postgres` on the `bench` network. Its settings are fixed in `compose.yaml`, identical for every tool.


## Development

`bin/lint` checks Python (ruff) and bash (shfmt, shellcheck);
`bin/lint --fix` applies automatic fixes. The tools are development
dependencies installed by `uv sync`. Code style is defined in
`.editorconfig`.

`uv run pytest` runs the unit tests. GitHub Actions CI runs lint and tests on
every push.


## Layout

```
compose.yaml                 Oracle Free, PostgreSQL 18, bench network
src/migbench/                orchestration, verification, reporting
dataset/<dataset>/           DDL and generator of each dataset
images/<tool>/               image and step script for each tool
configs/<tool>/<config>/     default and tuned configurations
results/                     campaign outputs (ignored by git)
tests/                       Python and bats tests
```
