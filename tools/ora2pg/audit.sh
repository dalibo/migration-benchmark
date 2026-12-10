#!/bin/bash
# Audit source with ora2pg migration report, after setup.sh.
#
# Usage: audit.sh [ORA2PG_OPTION…]
#
# Writes report in project/report.json. Prints measures on stdout, ora2pg
# logs on stderr.
set -euo pipefail
shopt -s inherit_errexit

exec 3>&1
/usr/bin/time \
	--format '{"exit": %x, "time": %e, "mem": %M, "cpu": "%P"}' \
	--output /dev/fd/3 \
	ora2pg --conf project/ora2pg.conf --type SHOW_REPORT \
	--estimate_cost --dump_as_json "$@" \
	>project/report.json || :
