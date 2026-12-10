#!/bin/bash
# Describe the target database as JSON on stdout: software and version, as
# reported by the server itself. Works on any PostgreSQL server, local or
# remote, and does not use Docker.
#
# Usage: bin/target.sh > results/target.json
#
# Requires jq and psql.
#
# Environment:
#
#   PG*  libpq connection variables. Default connects as postgres to
#        127.0.0.1:5432, where compose publishes the target.
set -euo pipefail
shopt -s inherit_errexit

export PGHOST="${PGHOST-127.0.0.1}"
export PGUSER="${PGUSER-postgres}"

version="$(psql --no-psqlrc --tuples-only --no-align --command='SHOW server_version')"

jq --null-input --arg version "$version" \
	'{software: "PostgreSQL", version: $version}'
