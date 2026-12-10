#!/bin/bash
# Audit source with credativ-pg-migrator dry run, after setup.sh.
#
# Usage: audit.sh [CREDATIV_OPTION…]
#
# Prints measures on stdout, credativ logs on stderr, and keeps the report
# in project/audit.out and project/audit.log.
set -euo pipefail
shopt -s inherit_errexit

cd project
exec 3>&1
/usr/bin/time \
	--format '{"exit": %x, "time": %e, "mem": %M, "cpu": "%P"}' \
	--output /dev/fd/3 \
	credativ-pg-migrator --config config.yaml --dry-run \
	--log-file audit.log --log-level INFO "$@" \
	>audit.out || :
