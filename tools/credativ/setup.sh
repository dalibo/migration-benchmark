#!/bin/bash
# Write credativ-pg-migrator configuration in project/, from SOURCE and
# TARGET.
#
# Usage: setup.sh SOURCE TARGET
#
#   SOURCE  oracle://user[:password]@host[:port]/service[?schemas=SCHEMA]
#   TARGET  postgresql://user[:password]@host[:port]/dbname
#
# Without password in SOURCE, reads /run/secrets/oracle-password. Schema
# defaults to user, uppercased. credativ migrates one schema per run.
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
	echo "credativ migrates one schema per run, got $schema" >&2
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
# Configuration holds passwords.
umask 077

# JSON is YAML: jq quotes every value safely, passwords included.
pg() {
	jq --null-input --arg host "$pg_host" --argjson port "$pg_port" \
		--arg user "$pg_user" --arg password "$pg_password" \
		--arg dbname "$pg_dbname" --arg schema "$1" \
		'{type: "postgresql", host: $host, port: $port, username: $user,
		  password: $password, database: $dbname, schema: $schema}'
}

# Defaults of credativ, plus what it takes to go through:
#
# - names_case_handling lower: Oracle names are upper case, other tools
#   migrate them lower case.
# - target schema named after the Oracle schema, as other tools do.
# - on_error continue: keep migrating after an error, as ora2pg would.
# - parallel_workers 4: tables copied concurrently, a table is never split
#   (chunk_size would make it slower). The dataset has four tables.
# - batch_size 10000, rows per round trip (default 100000): a batch
#   is held in memory, MEANROWS rows weigh 2.6 KB.
# - table_settings: tables holding LOB, rows of 1 MB or more, get batches of
#   20 rows, else 4 workers exhaust the 4 GB of the container.
# - maintenance_work_mem on target: index and constraint creation.
# - DATE stays converted to date, time of day is lost: not corrected, it is
#   a finding of the benchmark.
jq --null-input \
	--argjson migrator "$(pg migrator)" \
	--argjson target "$(pg "${schema,,}")" \
	--arg host "$ora_host" --argjson port "$ora_port" \
	--arg user "$ora_user" --arg password "$ora_password" \
	--arg service "$ora_service" --arg schema "$schema" \
	--arg tables "${MIGBENCH_TABLES-}" \
	'{
		workflow: "standard",
		pre_migration_analysis: {
			top_n_tables: {by_rows: 10, by_size: 10, by_columns: 10, by_indexes: 10, by_constraints: 10}
		},
		migrator: $migrator,
		source: {
			type: "oracle", host: $host, port: $port, username: $user,
			password: $password, database: $service, schema: $schema,
			connectivity: "native", oracle_thick_mode: false
		},
		target: ($target | .settings = {maintenance_work_mem: "1GB"}),
		table_settings: [
			{table_name: ["BIGBLOBS", "BIGCLOBS"], batch_size: 20}
		],
		migration: {
			drop_schema: true, drop_tables: true, truncate_tables: true,
			create_tables: true, migrate_data: true, migrate_indexes: true,
			migrate_constraints: true, migrate_funcprocs: true,
			migrate_triggers: true, migrate_views: true, set_sequences: true,
			on_error: "continue", parallel_workers: 4, batch_size: 10000,
			names_case_handling: "lower"
		},
		include_tables: (if $tables == "" then "all" else ($tables | split(",")) end),
		exclude_tables: [],
		include_views: "all", exclude_views: [],
		include_funcprocs: "all", exclude_funcprocs: []
	}' >project/config.yaml
