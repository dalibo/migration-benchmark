#!/bin/bash
# Create BIGCOPY user, tables and data in Oracle source, then print dataset
# manifest as JSON on stdout. Existing rows are replaced. Progress goes to
# stderr.
#
# Usage: dataset/bigcopy/oracle-setup.sh > results/datasets/bigcopy/manifest.json
#
# Requires sqlplus. Runs from the project, either on the host or in the
# Oracle container where compose bind mounts it:
#
#   docker compose exec -T oracle /migbench/dataset/bigcopy/oracle-setup.sh
#
# Environment:
#
#   ORACLE_CONNECT  SYSDBA connect string to the CDB, default "/ as sysdba",
#                   e.g. "sys/…@//localhost:1521/FREE as sysdba" on host.
#   BIGCOPY_PASSWORD  password of BIGCOPY, default read from
#                   secrets/oracle-password.
set -euo pipefail

# Seed of pseudo-random generators, recorded in manifest.
seed=42

# SQL scripts hold UTF-8 literals. Without NLS_LANG, sqlplus on host
# replaces non-ASCII characters.
export NLS_LANG=.AL32UTF8

here="$(cd "$(dirname "$0")" && pwd)"
root="$here/../.."
connect="${ORACLE_CONNECT:-/ as sysdba}"
if [ -z "${BIGCOPY_PASSWORD-}" ]; then
	BIGCOPY_PASSWORD="$(<"$root/secrets/oracle-password")"
fi
scripts=(00-user.sql 10-tables.sql 20-generate.sql)

# Identify generator by its code, without git: this script and SQL scripts.
generator_sha256="$(
	cd "$here"
	cat oracle-setup.sh "${scripts[@]}" | sha256sum
)"
generator_sha256="${generator_sha256%% *}"

run_sql() {
	{
		printf 'DEFINE bigcopy_password = "%s"\n' "$BIGCOPY_PASSWORD"
		printf 'DEFINE seed = %d\n' "$seed"
		printf 'DEFINE generator_sha256 = "%s"\n' "$generator_sha256"
		cat "$here/$1"
		printf '\nEXIT\n'
	} | sqlplus -S -L "$connect"
}

for script in "${scripts[@]}"; do
	echo "Running $script." >&2
	run_sql "$script" >&2
done

run_sql 30-manifest.sql
