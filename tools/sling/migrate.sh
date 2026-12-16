#!/bin/bash
# Migrate source to target with Sling, after setup.sh.
#
# Usage: migrate.sh [SLING_OPTION…]
#
# Prints measures on stdout, Sling logs on stderr.
set -euo pipefail
shopt -s inherit_errexit

export SLING_HOME_DIR=/work/project

exec 3>&1
/usr/bin/time \
	--format '{"exit": %x, "time": %e, "mem": %M, "cpu": "%P"}' \
	--output /dev/fd/3 \
	sling run --replication project/replication.yaml "$@" >&2 || :
