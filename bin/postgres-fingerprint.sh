#!/bin/bash
# Print control fingerprint of a PostgreSQL schema, to compare with
# bin/oracle-fingerprint.sh output by diff.
#
# Usage: PGSCHEMA=bench bin/postgres-fingerprint.sh > postgres.txt
#
# Same lines and controls as bin/oracle-fingerprint.sh, chosen by the
# PostgreSQL type of each column, so that a lossless conversion gives the
# same fingerprint and a lossy one does not:
#
#   number    smallint, integer, bigint, numeric; boolean as 0 and 1
#   float     real, double precision
#   text      character, character varying: length and hash
#   clob      text: hash only, as Oracle CLOB
#   binary    bytea; uuid as its 16 bytes, as Oracle RAW(16)
#   datetime  date, timestamp, timestamp with time zone in UTC
#
# Names are lowercased, as on Oracle side. Leaves nothing in the database:
# helpers live in pg_temp.
#
# Requires psql. Runs from the project, either on the host or in the
# PostgreSQL container where compose bind mounts it:
#
#   docker compose exec -T -u postgres -e PGDATABASE=… -e PGSCHEMA=… \
#     postgres /migbench/bin/postgres-fingerprint.sh
#
# Environment:
#
#   PGSCHEMA  schema to fingerprint, default bench.
#   PG*       libpq connection variables.
set -euo pipefail
shopt -s inherit_errexit

schema="${PGSCHEMA:-bench}"

# Generate one query per table, then run them with \gexec.
psql --no-psqlrc --quiet --no-align --tuples-only \
	--set=ON_ERROR_STOP=1 --set=schema="$schema" <<'EOF' |
-- Canonical decimal text of a number expression, as Oracle TO_CHAR(TM9):
-- no trailing zero, NULL as null.
CREATE FUNCTION pg_temp.num(e text) RETURNS text
LANGUAGE sql IMMUTABLE
RETURN format('coalesce(trim_scale((%s)::numeric)::text, ''null'')', e);

-- Round a number expression to 6 significant digits.
CREATE FUNCTION pg_temp.sig(e text) RETURNS text
LANGUAGE sql IMMUTABLE
RETURN format(
  'CASE WHEN (%1$s)::numeric = 0 THEN 0 ELSE round((%1$s)::numeric, 5 - floor(log(abs((%1$s)::numeric)))::int) END',
  e);

CREATE FUNCTION pg_temp.family(t text) RETURNS text
LANGUAGE sql IMMUTABLE
RETURN CASE
  WHEN t IN ('smallint', 'integer', 'bigint', 'numeric', 'boolean') THEN 'number'
  WHEN t IN ('real', 'double precision') THEN 'float'
  WHEN t IN ('character', 'character varying') THEN 'text'
  WHEN t = 'text' THEN 'clob'
  WHEN t IN ('bytea', 'uuid') THEN 'binary'
  WHEN t IN ('date', 'timestamp without time zone', 'timestamp with time zone') THEN 'datetime'
END;

-- Number expression of a column: boolean as 0 and 1.
CREATE FUNCTION pg_temp.n(col text, t text) RETURNS text
LANGUAGE sql IMMUTABLE
RETURN CASE WHEN t = 'boolean' THEN col || '::int' ELSE col END;

-- Text of a non-NULL value, for key and hash. character drops trailing
-- blanks on cast to text, as Oracle RTRIM.
CREATE FUNCTION pg_temp.text(col text, t text) RETURNS text
LANGUAGE sql IMMUTABLE
RETURN CASE
  WHEN pg_temp.family(t) IN ('number', 'float') THEN pg_temp.num(pg_temp.n(col, t))
  WHEN pg_temp.family(t) IN ('text', 'clob') THEN col || '::text'
  WHEN t = 'bytea' THEN 'encode(' || col || ', ''hex'')'
  WHEN t = 'uuid' THEN 'replace(' || col || '::text, ''-'', '''')'
  WHEN t = 'timestamp with time zone' THEN
    'to_char(' || col || ' AT TIME ZONE ''UTC'', ''YYYY-MM-DD"T"HH24:MI:SS.US'') || ''Z'''
  WHEN pg_temp.family(t) = 'datetime' THEN
    'to_char(' || col || '::timestamp, ''YYYY-MM-DD"T"HH24:MI:SS.US'')'
END;

-- Hex MD5 of a non-NULL value: bytes for binary, UTF-8 text otherwise.
CREATE FUNCTION pg_temp.md5(col text, t text) RETURNS text
LANGUAGE sql IMMUTABLE
RETURN CASE
  WHEN t = 'bytea' THEN 'md5(' || col || ')'
  WHEN t = 'uuid' THEN 'md5(uuid_send(' || col || '))'
  ELSE 'md5(' || pg_temp.text(col, t) || ')'
END;

-- Sum of the first 60 bits of MD5(key|MD5(value)) over non-NULL rows.
CREATE FUNCTION pg_temp.hash(col text, t text, key text) RETURNS text
LANGUAGE sql IMMUTABLE
RETURN pg_temp.num(format(
  'sum(CASE WHEN %s IS NOT NULL THEN (''x'' || substr(md5(%s || ''|'' || %s), 1, 15))::bit(60)::bigint END)',
  col, key, pg_temp.md5(col, t)));

-- Controls of a column, as SQL expressions of fingerprint lines.
CREATE FUNCTION pg_temp.controls(name text, col text, t text, key text) RETURNS SETOF text
LANGUAGE sql IMMUTABLE
BEGIN ATOMIC
  SELECT format('rtrim(concat(%L, %s))', name || ' ' || control || ' ', value)
  FROM (VALUES
    (0, 'nulls', format('sum(CASE WHEN %s IS NULL THEN 1 ELSE 0 END)', col)),
    (1, 'min', CASE pg_temp.family(t)
      WHEN 'number' THEN pg_temp.num(format('min(%s)', pg_temp.n(col, t)))
      WHEN 'float' THEN pg_temp.num(pg_temp.sig(format('min(%s)', col)))
      WHEN 'datetime' THEN format('coalesce(%s, ''null'')', pg_temp.text(format('min(%s)', col), t))
    END),
    (2, 'max', CASE pg_temp.family(t)
      WHEN 'number' THEN pg_temp.num(format('max(%s)', pg_temp.n(col, t)))
      WHEN 'float' THEN pg_temp.num(pg_temp.sig(format('max(%s)', col)))
      WHEN 'datetime' THEN format('coalesce(%s, ''null'')', pg_temp.text(format('max(%s)', col), t))
    END),
    -- avg keeps 16 significant digits only: divide with 12 decimals, as
    -- Oracle with 38 digits, before rounding.
    (3, 'avg', CASE pg_temp.family(t)
      WHEN 'number' THEN pg_temp.num(format(
        'round(sum(%1$s) * 1.000000000000 / nullif(count(%1$s), 0), 6)', pg_temp.n(col, t)))
      WHEN 'float' THEN pg_temp.num(pg_temp.sig(format('avg(%s::numeric)', col)))
    END),
    (4, 'length', CASE
      WHEN pg_temp.family(t) = 'text' THEN pg_temp.num(format('sum(char_length(%s::text))', col))
      WHEN t = 'bytea' THEN pg_temp.num(format('sum(octet_length(%s))', col))
      WHEN t = 'uuid' THEN pg_temp.num(format('sum(CASE WHEN %s IS NOT NULL THEN 16 END)', col))
    END),
    (5, 'hash', CASE
      WHEN pg_temp.family(t) IN ('text', 'clob', 'binary', 'datetime') THEN pg_temp.hash(col, t, key)
    END)
  ) AS c(rank, control, value)
  WHERE value IS NOT NULL
  ORDER BY rank;
END;

CREATE TEMPORARY VIEW columns AS
SELECT c.oid AS table_oid, lower(c.relname) AS table_name,
  lower(c.relname) || '.' || lower(a.attname) AS name,
  quote_ident(a.attname) AS col,
  -- Base type of domains, without modifiers.
  format_type(CASE WHEN t.typtype = 'd' THEN t.typbasetype ELSE a.atttypid END, NULL) AS type,
  a.attnotnull, a.attnum
FROM pg_class c
JOIN pg_namespace s ON s.oid = c.relnamespace
JOIN pg_attribute a ON a.attrelid = c.oid AND a.attnum > 0 AND NOT a.attisdropped
JOIN pg_type t ON t.oid = a.atttypid
WHERE s.nspname = :'schema' AND c.relkind IN ('r', 'p') AND NOT c.relispartition;

CREATE TEMPORARY VIEW keys AS
SELECT i.indrelid AS table_oid,
  string_agg(lower(a.attname), ',' ORDER BY k.n) AS pk,
  string_agg(pg_temp.text(quote_ident(a.attname),
    format_type(CASE WHEN t.typtype = 'd' THEN t.typbasetype ELSE a.atttypid END, NULL)),
    ' || ''|'' || ' ORDER BY k.n) AS key
FROM pg_index i
CROSS JOIN LATERAL unnest(i.indkey) WITH ORDINALITY AS k(attnum, n)
JOIN pg_attribute a ON a.attrelid = i.indrelid AND a.attnum = k.attnum
JOIN pg_type t ON t.oid = a.atttypid
WHERE i.indisprimary
GROUP BY i.indrelid;

-- Metadata lines, from catalog.
SELECT DISTINCT table_name || ' pk ' || k.pk
FROM columns JOIN keys k USING (table_oid);
SELECT name || ' notnull ' || attnotnull FROM columns;

-- All controls of a table in one scan.
SELECT format('SELECT unnest(ARRAY[%s]) FROM %I.%I',
  concat_ws(', ', format('%L || count(*)', c.table_name || ' rows '),
    string_agg(e, ', ' ORDER BY c.attnum)),
  :'schema', t.relname)
FROM columns c
JOIN pg_class t ON t.oid = c.table_oid
LEFT JOIN keys k USING (table_oid)
CROSS JOIN LATERAL pg_temp.controls(c.name, c.col, c.type, coalesce(k.key, '''''')) AS e
GROUP BY c.table_oid, c.table_name, t.relname
\gexec
EOF
	grep -v '^$' | LC_ALL=C sort
