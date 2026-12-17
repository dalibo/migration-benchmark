#!/bin/bash
# Write the SeaTunnel job in project/, from SOURCE and TARGET. SeaTunnel
# creates the target tables itself.
#
# Usage: setup.sh SOURCE TARGET
#
#   SOURCE  oracle://user[:password]@host[:port]/service[?schemas=SCHEMA]
#   TARGET  postgresql://user[:password]@host[:port]/dbname
#
# Without password in SOURCE, reads /run/secrets/oracle-password. Schema
# defaults to user, uppercased. Tables are those of the bigcopy dataset.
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
	echo "one schema per run, got $schema" >&2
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
# The job holds passwords.
umask 077

# JSON is HOCON: jq quotes every value safely, passwords included. ${…} are
# SeaTunnel placeholders.
#
# Plain INSERT: upsert, the default with a primary key, is useless on empty
# tables. Never use_copy_statement: it loads binaries as base64 text.
#
# Small batches, as LOB rows weigh 2 MB on average. The sink also queues up to
# 1024 rows per writer, not configurable.
jq --null-input \
	--arg ora_url "jdbc:oracle:thin:@//$ora_host:$ora_port/$ora_service" \
	--arg ora_user "$ora_user" --arg ora_password "$ora_password" \
	--arg pg_url "jdbc:postgresql://$pg_host:$pg_port/$pg_dbname?reWriteBatchedInserts=true" \
	--arg pg_user "$pg_user" --arg pg_password "$pg_password" \
	--arg pg_dbname "$pg_dbname" \
	--arg schema "$schema" --arg tables "${MIGBENCH_TABLES-}" \
	'(if $tables == "" then "bigblobs,bigclobs,meanrows,smallrows" else $tables end
	  | ascii_upcase | split(",")) as $tables
	| {
		env: {"job.mode": "BATCH", parallelism: 4},
		source: {Jdbc: {
			url: $ora_url, driver: "oracle.jdbc.OracleDriver",
			username: $ora_user, password: $ora_password,
			table_list: [$tables[] | {table_path: "\($schema).\(.)"}]
		}},
		sink: {Jdbc: {
			url: $pg_url, driver: "org.postgresql.Driver",
			username: $pg_user, password: $pg_password,
			generate_sink_sql: true,
			database: $pg_dbname,
			table: "\($schema | ascii_downcase).${table_name}",
			field_ide: "LOWERCASE",
			schema_save_mode: "CREATE_SCHEMA_WHEN_NOT_EXIST",
			enable_upsert: false,
			batch_size: 50
		}}
	}' >project/job.conf

# SeaTunnel creates tables, not their schema.
PGPASSWORD="$pg_password" psql --no-psqlrc --quiet --set=ON_ERROR_STOP=1 \
	--host="$pg_host" --port="$pg_port" --username="$pg_user" --dbname="$pg_dbname" \
	--command="CREATE SCHEMA IF NOT EXISTS \"${schema,,}\"" >&2
