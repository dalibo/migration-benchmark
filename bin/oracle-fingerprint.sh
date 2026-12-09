#!/bin/bash
# Print control fingerprint of an Oracle schema, to compare with
# bin/postgres-fingerprint.sh output by diff.
#
# Usage: bin/oracle-fingerprint.sh > oracle.txt
#
# One sorted line per control, lowercase names:
#
#   <table> rows <count>
#   <table> pk <column>[,<column>…]
#   <table>.<column> <control> <value>
#
# Controls by column type:
#
#   all       notnull, nulls
#   number    min, max, avg rounded to 6 decimals
#   float     min, max, avg rounded to 6 significant digits
#   text      length in code points (except CLOB), hash
#   binary    length in bytes, hash
#   datetime  min, max, hash, as ISO 8601, in UTC with Z suffix if zoned
#
# Hash is the sum of the first 60 bits of MD5(key|MD5(value)) over non-NULL
# rows, key being primary key values joined by |. Text is hashed as UTF-8,
# CHAR without trailing blanks.
#
# Requires sqlplus. Runs from the project, either on the host or in the
# Oracle container where compose bind mounts it:
#
#   docker compose exec -T oracle /migbench/bin/oracle-fingerprint.sh
#
# Environment:
#
#   ORACLE_CONNECT  SYSDBA connect string to the CDB, default "/ as sysdba",
#                   e.g. "sys/…@//localhost:1521/FREE as sysdba" on host.
#   ORACLE_SCHEMA   schema to fingerprint, default BIGCOPY.
set -euo pipefail

# Hash text as UTF-8, whatever the client.
export NLS_LANG=.AL32UTF8

connect="${ORACLE_CONNECT:-/ as sysdba}"
schema="${ORACLE_SCHEMA:-BIGCOPY}"

# sqlplus prints errors on stdout: print output only on success.
if ! output="$(sqlplus -S -L "$connect" <<EOF
WHENEVER SQLERROR EXIT FAILURE
SET FEEDBACK OFF VERIFY OFF HEADING OFF PAGESIZE 0 LINESIZE 32767 TRIMOUT ON
ALTER SESSION SET CONTAINER = FREEPDB1;
SET SERVEROUTPUT ON SIZE UNLIMITED FORMAT WRAPPED
ALTER SESSION SET NLS_NUMERIC_CHARACTERS = '.,';
DECLARE
  c_schema CONSTANT VARCHAR2(128) := '$schema';
  c_iso    CONSTANT VARCHAR2(64) := '''YYYY-MM-DD"T"HH24:MI:SS.FF6''';
  TYPE strings_t IS TABLE OF VARCHAR2(32767) INDEX BY PLS_INTEGER;
  l_items  strings_t;
  l_key    VARCHAR2(32767);
  l_pk     VARCHAR2(32767);
  l_sql    CLOB;
  l_cursor INTEGER;
  l_ignore INTEGER;
  l_line   VARCHAR2(4000);

  -- SQL expression of canonical decimal text: no exponent, no trailing
  -- zero, leading zero before the point, NULL as null.
  FUNCTION num(e VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN 'NVL(REGEXP_REPLACE(TO_CHAR(' || e || ', ''TM9''), ''^(-?)\.'', ''\10.''), ''null'')';
  END;

  -- SQL expression rounding e to 6 significant digits.
  FUNCTION sig(e VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN 'CASE WHEN ' || e || ' = 0 THEN 0 ELSE ROUND(' || e || ', 5 - FLOOR(LOG(10, ABS(' || e || ')))) END';
  END;

  FUNCTION family(data_type VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE
      WHEN data_type = 'NUMBER' THEN 'number'
      WHEN data_type IN ('FLOAT', 'BINARY_FLOAT', 'BINARY_DOUBLE') THEN 'float'
      WHEN data_type IN ('CHAR', 'NCHAR', 'VARCHAR2', 'NVARCHAR2') THEN 'text'
      WHEN data_type IN ('CLOB', 'NCLOB') THEN 'clob'
      WHEN data_type = 'RAW' THEN 'raw'
      WHEN data_type = 'BLOB' THEN 'blob'
      WHEN data_type = 'DATE' OR data_type LIKE 'TIMESTAMP%' THEN 'datetime'
    END;
  END;

  -- SQL expression of a non-NULL value as text, for key and datetime hash.
  FUNCTION text(col VARCHAR2, data_type VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE
      WHEN family(data_type) IN ('number', 'float') THEN num(col)
      WHEN data_type IN ('CHAR', 'NCHAR') THEN 'RTRIM(TO_CHAR(' || col || '))'
      WHEN family(data_type) = 'text' THEN 'TO_CHAR(' || col || ')'
      WHEN data_type = 'RAW' THEN 'LOWER(RAWTOHEX(' || col || '))'
      WHEN data_type = 'DATE' THEN 'TO_CHAR(CAST(' || col || ' AS TIMESTAMP), ' || c_iso || ')'
      WHEN data_type LIKE '%WITH LOCAL TIME ZONE' THEN
        'TO_CHAR(SYS_EXTRACT_UTC(CAST(' || col || ' AS TIMESTAMP WITH TIME ZONE)), ' || c_iso || ') || ''Z'''
      WHEN data_type LIKE '%WITH TIME ZONE' THEN
        'TO_CHAR(SYS_EXTRACT_UTC(' || col || '), ' || c_iso || ') || ''Z'''
      WHEN data_type LIKE 'TIMESTAMP%' THEN 'TO_CHAR(' || col || ', ' || c_iso || ')'
    END;
  END;

  -- SQL expression of hex MD5 of a non-NULL value.
  FUNCTION md5(col VARCHAR2, data_type VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE family(data_type)
      WHEN 'clob' THEN 'LOWER(RAWTOHEX(DBMS_CRYPTO.HASH(src => TO_CLOB(' || col || '), typ => 2)))'
      WHEN 'blob' THEN 'LOWER(RAWTOHEX(DBMS_CRYPTO.HASH(src => ' || col || ', typ => 2)))'
      WHEN 'raw' THEN 'LOWER(RAWTOHEX(STANDARD_HASH(' || col || ', ''MD5'')))'
      ELSE 'LOWER(RAWTOHEX(STANDARD_HASH(' || text(col, data_type) || ', ''MD5'')))'
    END;
  END;

  -- SQL expression of the hash control of a column.
  FUNCTION hash(col VARCHAR2, data_type VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN num('SUM(CASE WHEN ' || col || ' IS NOT NULL THEN TO_NUMBER(SUBSTR(RAWTOHEX(STANDARD_HASH('
      || l_key || ' || ''|'' || ' || md5(col, data_type)
      || ', ''MD5'')), 1, 15), ''XXXXXXXXXXXXXXX'') END)');
  END;

  PROCEDURE add_control(name VARCHAR2, control VARCHAR2, value VARCHAR2) IS
  BEGIN
    l_items(l_items.COUNT + 1) := '''' || name || ' ' || control || ' '' || ' || value;
  END;
BEGIN
  FOR t IN (
    SELECT table_name FROM all_tables
    WHERE owner = c_schema AND temporary = 'N' AND nested = 'NO'
    ORDER BY table_name
  ) LOOP
    -- Primary key, as metadata line and as hash key.
    l_key := NULL;
    l_pk := NULL;
    FOR k IN (
      SELECT LOWER(cc.column_name) AS name, '"' || cc.column_name || '"' AS col, tc.data_type
      FROM all_constraints c
      JOIN all_cons_columns cc ON cc.owner = c.owner AND cc.constraint_name = c.constraint_name
      JOIN all_tab_columns tc ON tc.owner = c.owner AND tc.table_name = c.table_name AND tc.column_name = cc.column_name
      WHERE c.owner = c_schema AND c.table_name = t.table_name AND c.constraint_type = 'P'
      ORDER BY cc.position
    ) LOOP
      l_pk := l_pk || CASE WHEN l_pk IS NOT NULL THEN ',' END || k.name;
      l_key := l_key || CASE WHEN l_key IS NOT NULL THEN ' || ''|'' || ' END || text(k.col, k.data_type);
    END LOOP;
    l_key := NVL(l_key, '''''');
    IF l_pk IS NOT NULL THEN
      DBMS_OUTPUT.PUT_LINE(LOWER(t.table_name) || ' pk ' || l_pk);
    END IF;

    l_items.DELETE;
    add_control(LOWER(t.table_name), 'rows', 'COUNT(*)');
    FOR c IN (
      SELECT LOWER(table_name) || '.' || LOWER(column_name) AS name,
        '"' || column_name || '"' AS col,
        REGEXP_REPLACE(data_type, '\(\d+\)', '') AS data_type,
        nullable
      FROM all_tab_columns
      WHERE owner = c_schema AND table_name = t.table_name
      ORDER BY column_id
    ) LOOP
      DBMS_OUTPUT.PUT_LINE(c.name || ' notnull ' || CASE c.nullable WHEN 'N' THEN 'true' ELSE 'false' END);
      add_control(c.name, 'nulls', 'SUM(CASE WHEN ' || c.col || ' IS NULL THEN 1 ELSE 0 END)');
      CASE family(c.data_type)
        WHEN 'number' THEN
          add_control(c.name, 'min', num('MIN(' || c.col || ')'));
          add_control(c.name, 'max', num('MAX(' || c.col || ')'));
          add_control(c.name, 'avg', num('ROUND(AVG(' || c.col || '), 6)'));
        WHEN 'float' THEN
          add_control(c.name, 'min', num(sig('TO_NUMBER(MIN(' || c.col || '))')));
          add_control(c.name, 'max', num(sig('TO_NUMBER(MAX(' || c.col || '))')));
          add_control(c.name, 'avg', num(sig('AVG(TO_NUMBER(' || c.col || '))')));
        WHEN 'text' THEN
          add_control(c.name, 'length', num('SUM(LENGTH4(' || text(c.col, c.data_type) || '))'));
          add_control(c.name, 'hash', hash(c.col, c.data_type));
        WHEN 'clob' THEN
          -- No length: CLOB lengths count UTF-16 code units, LENGTH4 rejects CLOB.
          add_control(c.name, 'hash', hash(c.col, c.data_type));
        WHEN 'raw' THEN
          add_control(c.name, 'length', num('SUM(UTL_RAW.LENGTH(' || c.col || '))'));
          add_control(c.name, 'hash', hash(c.col, c.data_type));
        WHEN 'blob' THEN
          add_control(c.name, 'length', num('SUM(DBMS_LOB.GETLENGTH(' || c.col || '))'));
          add_control(c.name, 'hash', hash(c.col, c.data_type));
        WHEN 'datetime' THEN
          add_control(c.name, 'min', 'NVL(' || text('MIN(' || c.col || ')', c.data_type) || ', ''null'')');
          add_control(c.name, 'max', 'NVL(' || text('MAX(' || c.col || ')', c.data_type) || ', ''null'')');
          add_control(c.name, 'hash', hash(c.col, c.data_type));
        ELSE
          NULL;
      END CASE;
    END LOOP;

    -- All controls of a table in one scan.
    l_sql := 'SELECT ';
    FOR i IN 1 .. l_items.COUNT LOOP
      l_sql := l_sql || CASE WHEN i > 1 THEN ', ' END || l_items(i);
    END LOOP;
    l_sql := l_sql || ' FROM "' || c_schema || '"."' || t.table_name || '"';

    l_cursor := DBMS_SQL.OPEN_CURSOR;
    DBMS_SQL.PARSE(l_cursor, l_sql, DBMS_SQL.NATIVE);
    FOR i IN 1 .. l_items.COUNT LOOP
      DBMS_SQL.DEFINE_COLUMN(l_cursor, i, l_line, 4000);
    END LOOP;
    l_ignore := DBMS_SQL.EXECUTE_AND_FETCH(l_cursor);
    FOR i IN 1 .. l_items.COUNT LOOP
      DBMS_SQL.COLUMN_VALUE(l_cursor, i, l_line);
      DBMS_OUTPUT.PUT_LINE(l_line);
    END LOOP;
    DBMS_SQL.CLOSE_CURSOR(l_cursor);
  END LOOP;
END;
/
EXIT
EOF
)"; then
	echo "$output" >&2
	exit 1
fi
grep -v '^$' <<<"$output" | LC_ALL=C sort
