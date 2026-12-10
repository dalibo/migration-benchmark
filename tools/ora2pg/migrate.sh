#!/bin/bash
# Migrate source to target with ora2pg and psql, after setup.sh.
#
# Usage: migrate.sh
#
# Exports DDL, loads it with psql, copies data directly into target, then
# loads indexes and constraints. Prints measures of each step on stdout,
# logs on stderr. Keeps going after a failed step, as ora2pg with
# STOP_ON_ERROR 0.
set -euo pipefail
shopt -s inherit_errexit

cd project
target="$(<target)"

# Load existing SQL files with psql, after errors too.
loadsql() {
	local files=() file
	for file; do
		if [ -s "$file" ]; then
			files+=(--file="$file")
		fi
	done
	if [ ${#files[@]} -gt 0 ]; then
		psql --no-psqlrc --quiet --set=ON_ERROR_STOP=0 --dbname="$target" "${files[@]}"
	fi
}

migrate() {
    ora2pg --conf ora2pg.conf --type TABLE --out tables.sql
    ora2pg --conf ora2pg.conf --type SEQUENCE --out sequences.sql
    loadsql tables.sql sequences.sql
    ora2pg --conf ora2pg.conf --type COPY -j 4 -J 4 -P 4
    loadsql INDEXES_tables.sql CONSTRAINTS_tables.sql FKEYS_tables.sql
}

# GNU time runs programs, not functions.
export -f loadsql
export -f migrate
export target

exec 3>&1
/usr/bin/time \
	--format '{"exit": %x, "time": %e, "mem": %M, "cpu": "%P"}' \
	--output /dev/fd/3 \
	bash -c 'migrate' "$@" > migrate.out
