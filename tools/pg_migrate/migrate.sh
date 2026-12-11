#!/bin/bash
# Migrate source to target with pg_migrate, after setup.sh and audit.sh.
#
# Usage: migrate.sh [PG_MIGRATE_OPTION…]
#
# Prints measures on stdout. Writes project/idiomatisms.json, the Oracle
# idioms found by the audit: an object with the count of each idiom,
#
#   {"large datatype: BLOB": 1, "missing precision": 1}
#
# built from the annotations of project/.pg_migrate/Source.json.

set -eu

rc=0
/usr/bin/time \
    --format '{"exit": %x, "time": %e, "mem": %M, "cpu": "%P"}' \
    --output /dev/fd/1 \
    pg_migrate -C project dump --force --refresh-stats=false --binary-threshold=512MB "$@" || rc=$?

source=project/.pg_migrate/Source.json
if [ -s "$source" ]; then
    jq '[.. | objects | .Annotations? // [] | .[]] | group_by(.) | map({key: .[0], value: length}) | from_entries' \
        "$source" >idiomatisms.json
fi
exit "$rc"
