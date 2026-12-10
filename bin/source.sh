#!/bin/bash
# Describe the source database as JSON on stdout: software, version and size
# in bytes of the user's segments (tables, LOBs, indexes), as reported by the
# database itself. Works on any Oracle server, local or
# remote, and does not use Docker.
#
# Usage: bin/source.sh > results/source.json
#
# Requires jq and sqlplus. Any user can connect: the queries read
# PRODUCT_COMPONENT_VERSION, which is public, and the user's own segments.
#
# Environment:
#
#   ORACLE_CONNECT  sqlplus connect string, default BIGCOPY on the local
#                   FREEPDB1 with password from secrets/oracle-password,
#                   e.g. "user/…@//oracle.example.com:1521/SERVICE".
set -euo pipefail
shopt -s inherit_errexit

cd "$(dirname "$0")/.."

if [ -z "${ORACLE_CONNECT-}" ]; then
	ORACLE_CONNECT="BIGCOPY/$(<secrets/oracle-password)@//localhost:1521/FREEPDB1"
fi

# Product, full version and size. Connect string goes through stdin, so as not to
# show the password in the process list.
if ! line="$(
	sqlplus -S -L /nolog <<SQL
WHENEVER SQLERROR EXIT FAILURE
CONNECT $ORACLE_CONNECT
SET HEADING OFF FEEDBACK OFF PAGESIZE 0 LINESIZE 200
SELECT (SELECT product || '|' || version_full FROM product_component_version FETCH FIRST 1 ROWS ONLY) || '|' || (SELECT TO_CHAR(NVL(SUM(bytes), 0), 'TM9') FROM user_segments) FROM dual;
EXIT
SQL
)"; then
	# sqlplus reports errors on stdout. Password is not part of them.
	echo "$line" >&2
	exit 1
fi
IFS='|' read -r software version size <<<"$line"

jq --null-input --arg software "$software" --arg version "$version" \
	--argjson size "$size" \
	'{software: $software, version: $version, size_bytes: $size}'
