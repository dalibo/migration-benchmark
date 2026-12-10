#!/bin/bash
# Migrate source to target with credativ-pg-migrator, after setup.sh.
#
# Usage: migrate.sh [CREDATIV_OPTION…]
#
# Prints measures on stdout, credativ logs on stderr, and keeps the report
# in project/migrate.out and project/migrate.log.
set -euo pipefail
shopt -s inherit_errexit

cd project
exec 3>&1
/usr/bin/time \
	--format '{"exit": %x, "time": %e, "mem": %M, "cpu": "%P"}' \
	--output /dev/fd/3 \
	credativ-pg-migrator --config config.yaml \
	--log-file migrate.log --log-level INFO "$@" \
	>migrate.out || :
