#!/bin/bash
# Write Sling connections and replication in project/, from SOURCE and
# TARGET.
#
# Usage: setup.sh SOURCE TARGET
#
#   SOURCE  oracle://user[:password]@host[:port]/service[?schemas=SCHEMA]
#   TARGET  postgresql://user[:password]@host[:port]/dbname
#
# Without password in SOURCE, reads /run/secrets/oracle-password. Schema
# defaults to user, uppercased. Tables and their primary keys are those of
# the bigcopy dataset.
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
# Connections hold passwords.
umask 077

# JSON is YAML: jq quotes every value safely, passwords included.
jq --null-input \
	--arg ora_host "$ora_host" --argjson ora_port "$ora_port" \
	--arg ora_user "$ora_user" --arg ora_password "$ora_password" \
	--arg ora_service "$ora_service" \
	--arg pg_host "$pg_host" --argjson pg_port "$pg_port" \
	--arg pg_user "$pg_user" --arg pg_password "$pg_password" \
	--arg pg_dbname "$pg_dbname" \
	'{connections: {
		ORACLE: {type: "oracle", host: $ora_host, port: $ora_port,
		  user: $ora_user, password: $ora_password,
		  service_name: $ora_service},
		POSTGRES: {type: "postgres", host: $pg_host, port: $pg_port,
		  user: $pg_user, password: $pg_password, database: $pg_dbname,
		  sslmode: "disable"}
	}}' >project/env.yaml

# Defaults of Sling, plus primary keys: the free version does not read them
# from source. Other constraints (NOT NULL) need a paid version: not
# corrected, it is a finding of the benchmark.
jq --null-input --arg schema "$schema" --arg tables "${MIGBENCH_TABLES-}" \
	'(if $tables == "" then "bigblobs,bigclobs,meanrows,smallrows" else $tables end
	  | ascii_downcase | split(",")) as $tables
	| {
		source: "ORACLE",
		target: "POSTGRES",
		defaults: {
			mode: "full-refresh",
			object: "\($schema | ascii_downcase).{stream_table_lower}",
			primary_key: ["ID"],
			target_options: {column_casing: "snake", table_keys: {primary: ["id"]}}
		},
		streams: ([$tables[] | {key: "\($schema).\(ascii_upcase)", value: {}}] | from_entries)
	}' >project/replication.yaml
