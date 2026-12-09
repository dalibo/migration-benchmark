# migbench

Benchmark comparing Oracle to PostgreSQL migration tools:
[ora2pg](https://ora2pg.darold.net/),
[credativ-pg-migrator](https://github.com/credativ/credativ-pg-migrator) and
PostgreSQL Migrator (pgm).

Each tool migrates the same Oracle dataset (`XTRA.BIG*`) to PostgreSQL; we
measure time, resource usage, errors and fidelity of the result.


## Requirements

- [uv](https://docs.astral.sh/uv/)
- Docker with Compose


## Getting started

``` console
$ uv sync
$ uv run migbench --version
```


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
dataset/                     DDL, generator, expected checksums
images/<tool>/               image and step script for each tool
configs/<tool>/<config>/     default and tuned configurations
results/                     campaign outputs (ignored by git)
tests/                       Python and bats tests
```
