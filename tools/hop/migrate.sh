#!/bin/bash
# Copy tables with Apache Hop, then add primary keys with psql, after
# setup.sh.
#
# Usage: migrate.sh
#
# Prints measures on stdout, Hop logs on stderr.
#
# Environment:
#
#   HOP_HEAP  JVM maximum heap, default 4g.
set -euo pipefail
shopt -s inherit_errexit

target="$(<project/target)"
export target
export HOP_CONFIG_FOLDER=/work/project/config
export HOP_AUDIT_FOLDER=/work/project/audit
# Replaces -XX:+AggressiveHeap of the image.
export HOP_OPTIONS="-Xmx${HOP_HEAP:-4g} -DHOP_METADATA_FOLDER=/work/project/metadata"

exec 3>&1
/usr/bin/time \
	--format '{"exit": %x, "time": %e, "mem": %M, "cpu": "%P"}' \
	--output /dev/fd/3 \
	bash -c '/opt/hop/hop-run.sh --file=/migtool/copy.hwf --runconfig=local &&
		psql --no-psqlrc --quiet --set=ON_ERROR_STOP=1 --dbname="$target" \
			--file=/migtool/keys.sql' >&2 || :
