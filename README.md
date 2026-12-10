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
- sqlplus
- psql
- 30G of disk
- 8G of RAM
- Up to 2 hours.

## Quickstart

- Start databases: `docker compose up -d --wait`
- Generate dataset: `bin/dataset.sh`
- Build tools images: `docker compose build ora2pg credativ pg_migrate`
- Run benchmark: `bin/benchmark.sh`

`results/` holds all results.


## Contributing

We welcome contribution for fairer benchmarking:

- new migration tool
- tool tweaking
- new metrics
- improve dataset or new dataset

Feel free to get in touch via a GitHub issue or pull request.
