#!/bin/bash
# Write ora2pg configuration in project/, from SOURCE and TARGET.
#
# Usage: setup.sh SOURCE TARGET
#
#   SOURCE  oracle://user[:password]@host[:port]/service[?schemas=SCHEMA]
#   TARGET  postgresql://user[:password]@host[:port]/dbname
#
# Without password in SOURCE, reads /run/secrets/oracle-password. Schema
# defaults to user, uppercased. ora2pg exports one schema per run.
#
# Environment:
#
#   MIGBENCH_TABLES  comma separated tables to migrate, empty for all.
set -euo pipefail
shopt -s inherit_errexit

if [ $# -ne 2 ]; then
	echo "usage: $0 SOURCE TARGET" >&2
	exit 2
fi

# Never print URLs: they may hold passwords.
re='^oracle://([^:@/]+)(:([^@]*))?@([^:/?]+)(:([0-9]+))?/([^?]+)(\?schemas=([^&]+))?$'
if ! [[ $1 =~ $re ]]; then
	echo "invalid SOURCE, expected oracle://user[:password]@host[:port]/service[?schemas=SCHEMA]" >&2
	exit 2
fi
ora_user=${BASH_REMATCH[1]}
ora_password=${BASH_REMATCH[3]}
ora_host=${BASH_REMATCH[4]}
ora_port=${BASH_REMATCH[6]:-1521}
ora_service=${BASH_REMATCH[7]}
schema=${BASH_REMATCH[9]:-${ora_user^^}}
if [[ $schema == *,* ]]; then
	echo "ora2pg exports one schema per run, got $schema" >&2
	exit 2
fi
if [ -z "$ora_password" ]; then
	ora_password="$(</run/secrets/oracle-password)"
fi

re='^postgres(ql)?://(([^:@/]+)(:([^@]*))?@)?([^:/?]*)(:([0-9]+))?(/([^?]*))?$'
if ! [[ $2 =~ $re ]]; then
	echo "invalid TARGET, expected postgresql://user[:password]@host[:port]/dbname" >&2
	exit 2
fi
pg_user=${BASH_REMATCH[3]:-postgres}
pg_password=${BASH_REMATCH[5]}
pg_host=${BASH_REMATCH[6]:-localhost}
pg_port=${BASH_REMATCH[8]:-5432}
pg_dbname=${BASH_REMATCH[10]:-$pg_user}

rm -rf project
mkdir project
# Configuration and target hold passwords.
umask 077

# psql loads generated SQL.
printf '%s\n' "$2" >project/target

# Defaults of ora2pg, plus what it takes to go through:
#
# - USER_GRANTS 1: read ALL_* views, source user not being a DBA.
# - DEFAULT_NUMERIC numeric: NUMBER without precision holds decimals, the
#   bigint default aborts COPY.
# - EXPORT_SCHEMA and CREATE_SCHEMA: a target schema named after the
#   Oracle schema, as other tools do.
# - STOP_ON_ERROR 0: psql keeps loading after an error, as ora2pg would.
# - FILE_PER_*: load indexes and constraints after data.
# - PG_DSN: COPY data directly into target.
cat >project/ora2pg.conf <<EOF
ORACLE_HOME	${ORACLE_HOME:-/opt/oracle/instantclient}
ORACLE_DSN	dbi:Oracle:host=$ora_host;service_name=$ora_service;port=$ora_port
ORACLE_USER	$ora_user
ORACLE_PWD	$ora_password
SCHEMA	$schema
USER_GRANTS	1
EXPORT_SCHEMA	1
CREATE_SCHEMA	1
PG_DSN	dbi:Pg:dbname=$pg_dbname;host=$pg_host;port=$pg_port
PG_USER	$pg_user
PG_PWD	$pg_password
PG_VERSION	18
DEFAULT_NUMERIC	numeric
STOP_ON_ERROR	0
OUTPUT_DIR	$PWD/project
FILE_PER_CONSTRAINT	1
FILE_PER_INDEX	1
FILE_PER_FKEYS	1
EOF
if [ -n "${MIGBENCH_TABLES-}" ]; then
	printf 'ALLOW\t%s\n' "${MIGBENCH_TABLES//,/ }" >>project/ora2pg.conf
fi
