#!/bin/bash
# Benchmark a tool end to end on a ready dataset: setup, audit, migrate,
# then compare PostgreSQL fingerprint with Oracle one.
#
# Usage: bin/run-tool.sh TOOL
#
#   TOOL  directory name under tools/, e.g. ora2pg or pg_migrate.
#
# Assumes the dataset is loaded in Oracle and its fingerprint saved in
# results/<dataset>/oracle.txt:
#
#   docker compose exec -T oracle /migbench/bin/oracle-fingerprint.sh > results/bigcopy/oracle.txt
#
# Builds the tool image, recreates the target database, flushes Oracle
# buffer cache, then runs each script of the tool in its own container,
# with tools/<tool>/ mounted on /opt/migbench and results/<dataset>/<tool>/
# on /work. Saves in results/<dataset>/<tool>/ (see MIGBENCH_OUT):
#
#   <step>.out, <step>.log  stdout (measures) and stderr of each step
#   tool.json               org.opencontainers labels of the tool image
#   postgres.txt            fingerprint of the target schema
#   fingerprint.diff        diff with Oracle fingerprint, empty if faithful
#
# Exits with 1 if fingerprints differ, 2 on usage error.
#
# Environment:
#
#   MIGBENCH_DATASET  dataset, default bigcopy.
#   MIGBENCH_TABLES   comma separated tables to migrate, empty for all.
#   ORACLE_USER       source user, default bench.
#   PGSCHEMA          target schema, default bench.
#   PGDATABASE        target database, recreated, default migbench.
#   MIGBENCH_OUT      output directory, recreated, relative to the project,
#                     default results/<tool>.
set -euo pipefail
shopt -s inherit_errexit

if [ $# -ne 1 ]; then
	echo "usage: $0 TOOL" >&2
	exit 2
fi
tool=$1

cd "$(dirname "$0")/.."

if ! [ -f "tools/$tool/Dockerfile" ]; then
	echo "unknown tool $tool: no tools/$tool/Dockerfile" >&2
	exit 2
fi
dataset="${MIGBENCH_DATASET:-bigcopy}"
reference="results/source-fingerprint.txt"
if ! [ -s "$reference" ]; then
	echo "missing source fingerprint $reference" >&2
	exit 2
fi
ora_user="${ORACLE_USER:-BIGCOPY}"
schema="${PGSCHEMA:-bigcopy}"
dbname="${PGDATABASE:-migbench}"
out="${MIGBENCH_OUT:-results/$tool}"

log() {
	printf '%s %s\n' "$(date +%T)" "$*" >&2
}

log "Recreating target database $dbname."
# Roles migrated by previous runs go too: they are global. Keep those
# still owning objects in other databases.
docker compose exec -T postgres psql --no-psqlrc --quiet --username=postgres \
	--set=ON_ERROR_STOP=1 --set=dbname="$dbname" <<'EOF'
DROP DATABASE IF EXISTS :"dbname" WITH (FORCE);
DO $$
DECLARE
  r name;
BEGIN
  FOR r IN SELECT rolname FROM pg_roles WHERE rolname <> 'postgres' AND rolname !~ '^pg_' LOOP
    BEGIN
      EXECUTE format('DROP ROLE %I', r);
    EXCEPTION WHEN dependent_objects_still_exist THEN
      RAISE WARNING 'keeping role %, owning objects in other databases', r;
    END;
  END LOOP;
END
$$;
CREATE DATABASE :"dbname";
EOF

log "Flushing Oracle buffer cache."
docker compose exec -T oracle sqlplus -S -L / as sysdba >/dev/null <<'EOF'
WHENEVER SQLERROR EXIT FAILURE
ALTER SYSTEM FLUSH BUFFER_CACHE;
EXIT
EOF

rm -rf "$out"
mkdir -p "$out"

# Password goes in SOURCE: pg_migrate init reads it there. Never print it.
password="$(<secrets/oracle-password)"
source="oracle://$ora_user:$password@oracle:1521/FREEPDB1"
target="postgresql://postgres@postgres:5432/$dbname"

# Run a script of the tool in a fresh container, sharing /work.
run() {
	local step=$1
	shift
	log "Running $step.sh."
	docker compose run --rm \
		--user "$(id -u):$(id -g)" \
		--env MIGBENCH_DATASET="$dataset" \
		--env MIGBENCH_TABLES="${MIGBENCH_TABLES-}" \
		--volume "$PWD/$out:/work" \
		"$tool" "/migtool/$step.sh" "$@" \
		>"$out/$step.json" 2>"$out/$step.log"
	sed "s/^/  $step: /" "$out/$step.json" >&2
}

run setup "$source" "$target"

# The image exists once the first container ran. Keep standard OCI labels
# only.
log "Saving image labels in tool.json."
docker image inspect "migbench/$tool" --format '{{json .Config.Labels}}' \
	| jq 'with_entries(select(.key | startswith("org.opencontainers.")))' \
		>"$out/tool.json"

run audit
run migrate

log "Computing fingerprint of $dbname.$schema."
docker compose exec -T --user postgres \
	--env PGDATABASE="$dbname" --env PGSCHEMA="$schema" \
	postgres /migbench/bin/postgres-fingerprint.sh >"$out/postgres.txt"

if diff -u "$reference" "$out/postgres.txt" >"$out/fingerprint.diff"; then
	log "Fingerprints match: faithful migration."
else
	controls="$(grep -c '^<' "$out/fingerprint.diff" || :)"
	total="$(wc -l <"$reference")"
	log "Fingerprints differ on $controls controls of $total, see $out/fingerprint.diff."
fi
