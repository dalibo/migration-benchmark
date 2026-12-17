#!/bin/bash
# Migrate source to target with Apache SeaTunnel, after setup.sh.
#
# Usage: migrate.sh [SEATUNNEL_OPTION…]
#
# Prints measures on stdout, SeaTunnel logs on stderr.
#
# Environment:
#
#   SEATUNNEL_HEAP  JVM maximum heap, default 4g.
set -euo pipefail
shopt -s inherit_errexit

# Zeta engine in the client JVM. Its default heap is 512 MB. After an
# OutOfMemoryError, the JVM hangs: exit instead, without heap dump.
exec 3>&1
/usr/bin/time \
	--format '{"exit": %x, "time": %e, "mem": %M, "cpu": "%P"}' \
	--output /dev/fd/3 \
	/opt/seatunnel/bin/seatunnel.sh --master local --config project/job.conf \
	"-DJvmOption=-Xmx${SEATUNNEL_HEAP:-4g} -XX:+ExitOnOutOfMemoryError -XX:-HeapDumpOnOutOfMemoryError" "$@" >&2 || :
