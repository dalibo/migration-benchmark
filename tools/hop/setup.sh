#!/bin/bash
# Write Hop connections and run configurations in project/, from SOURCE and
# TARGET, then create target tables with psql.
#
# Usage: setup.sh SOURCE TARGET
#
#   SOURCE  oracle://user[:password]@host[:port]/service
#   TARGET  postgresql://user[:password]@host[:port]/dbname
#
# Without password in SOURCE, reads /run/secrets/oracle-password. Pipelines
# are hardcoded for the bigcopy dataset: MIGBENCH_TABLES is not supported.
set -euo pipefail
shopt -s inherit_errexit

if [ $# -ne 2 ]; then
	echo "usage: $0 SOURCE TARGET" >&2
	exit 2
fi
if [ -n "${MIGBENCH_TABLES-}" ]; then
	echo "MIGBENCH_TABLES is not supported: pipelines are hardcoded" >&2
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
mkdir -p project/metadata/rdbms project/metadata/pipeline-run-configuration \
	project/metadata/workflow-run-configuration
printf '%s\n' "$2" >project/target

# Connection metadata holds passwords.
umask 077

# Arguments: name, type, host, port, database, user, password, attributes.
connection() {
	jq -n --arg name "$1" --arg type "$2" --arg host "$3" --arg port "$4" \
		--arg db "$5" --arg user "$6" --arg password "$7" --argjson attributes "$8" \
		'{name: $name, rdbms: {($type): {
			pluginId: $type, accessType: 0, hostname: $host, port: $port,
			databaseName: $db, username: $user, password: $password,
			attributes: $attributes}}}' >"project/metadata/rdbms/$1.json"
}

# Leading slash: database name is a service name. Default prefetch of the
# driver is 10 rows.
connection oracle ORACLE "$ora_host" "$ora_port" "/$ora_service" "$ora_user" "$ora_password" \
	'{"EXTRA_OPTION_ORACLE.defaultRowPrefetch": "1000"}'
connection postgres POSTGRESQL "$pg_host" "$pg_port" "$pg_dbname" "$pg_user" "$pg_password" '{}'

# Rows buffered between read and copy: few for LOB, up to 64 MB each.
pipeline_run() {
	jq -n --arg name "$1" --arg rowset "$2" \
		'{name: $name, engineRunConfiguration: {Local: {rowset_size: $rowset}},
		  configurationVariables: []}' \
		>"project/metadata/pipeline-run-configuration/$1.json"
}
pipeline_run local 10000
pipeline_run lob 20
jq -n '{name: "local", engineRunConfiguration: {Local: {safe_mode: false}}}' \
	>project/metadata/workflow-run-configuration/local.json

psql --no-psqlrc --quiet --set=ON_ERROR_STOP=1 --dbname="$2" \
	--file=/migtool/schema.sql >&2
