#!/bin/bash
# Usage: run.sh TABLE SLICES CONNECTION RUNCONFIG
set -euo pipefail
cd /home/bersace/src/dalibo/migration-benchmark
python3 -I results/hop-tune/gen.py tools/hop/$1.hpl $2 $3 results/hop-tune/variants/$1.hpl
psql_() { docker compose exec -T postgres psql -XqAt -U postgres -d migbench "$@"; }
psql_ -c "TRUNCATE bigcopy.$1" -c CHECKPOINT
echo 'ALTER SYSTEM FLUSH BUFFER_CACHE;' | docker compose exec -T oracle sqlplus -S -L / as sysdba >/dev/null
docker compose run --rm -T --user "$(id -u):$(id -g)" -v $PWD/results/hop-tune:/work hop bash -c '
  export HOP_CONFIG_FOLDER=/work/project/config HOP_AUDIT_FOLDER=/work/project/audit HOP_OPTIONS="-Xmx4g -DHOP_METADATA_FOLDER=/work/project/metadata"
  /usr/bin/time -f "MEASURE %es %MkB %P" /opt/hop/hop-run.sh -f /work/variants/'$1'.hpl -r '$4 >results/hop-tune/last.log 2>&1 || :
rows=$(psql_ -c "SELECT count(*) FROM bigcopy.$1")
echo "$1 slices=$2 conn=$3 rc=$4 rows=$rows $(grep -oE 'MEASURE.*' results/hop-tune/last.log) $(grep -m1 -oE 'ORA-[0-9]+|OutOfMemory' results/hop-tune/last.log || :)"
