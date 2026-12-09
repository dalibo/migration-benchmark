-- Tables of the benchmark dataset.
--
-- Run as SYSDBA or BIGCOPY, after 00-user.sql.
--
-- Copied from pg_migrate test/fixtures/oracle/91-extra-relations.sql, lines
-- 144 to 213 (commit c984d2be): schema renamed BIGCOPY, IF NOT EXISTS added
-- so that rerunning keeps generated data.

WHENEVER SQLERROR EXIT FAILURE

ALTER SESSION SET CONTAINER = FREEPDB1;

-- BIGBLOBS is a document store with LOBs of all sizes.
CREATE TABLE IF NOT EXISTS BIGCOPY.BIGBLOBS (
    ID           NUMBER(10) PRIMARY KEY,
    NAME         VARCHAR2(255) NOT NULL,
    MIME_TYPE    VARCHAR2(100) NOT NULL,
    CREATED      DATE NOT NULL,
    CONTENT_SIZE NUMBER(12) NOT NULL,
    CONTENT      BLOB NOT NULL
)
/


-- BIGCLOBS holds character document (like big markdown)
CREATE TABLE IF NOT EXISTS BIGCOPY.BIGCLOBS (
    ID     NUMBER(10) PRIMARY KEY,
    BODY   CLOB NOT NULL
)
/

-- SMALLROWS is a narrow OLTP table with many small rows.
CREATE TABLE IF NOT EXISTS BIGCOPY.SMALLROWS (
    ID          NUMBER(18) PRIMARY KEY, -- bigint
    CUSTOMER_ID NUMBER(9) NOT NULL,     -- integer
    STORE_ID    NUMBER(4) NOT NULL,     -- smallint
    STATUS      CHAR(1) NOT NULL,
    QUANTITY    NUMBER(6) NOT NULL,
    UNIT_PRICE  NUMBER(10,2) NOT NULL,  -- numeric
    AMOUNT      NUMBER(12,2) NOT NULL,
    DISCOUNT    NUMBER(5,4),
    WEIGHT      BINARY_DOUBLE,
    REFERENCE   VARCHAR2(20) NOT NULL,
    ORDERED     DATE NOT NULL,
    SHIPPED     TIMESTAMP(6)
)
/

-- MEANROWS is a wide legacy table with all scalar types, many NULLs and
-- some rows close to VARCHAR2 limit.
CREATE TABLE IF NOT EXISTS BIGCOPY.MEANROWS (
    ID          NUMBER(10) PRIMARY KEY,
    N_SMALL     NUMBER(4),     -- smallint
    N_INT       NUMBER(9),     -- integer
    N_BIG       NUMBER(18),    -- bigint
    N_INTEGER   INTEGER,       -- numeric(38)
    N_BARE      NUMBER,        -- numeric, variable scale
    N_DEC       NUMBER(15,4),  -- numeric(15,4)
    N_FLAG      NUMBER(1),     -- 0/1 boolean candidate
    BF          BINARY_FLOAT,  -- real
    BD          BINARY_DOUBLE, -- double precision
    FL          FLOAT,         -- double precision
    YESNO       CHAR(1),       -- Y/N boolean candidate
    CODE        CHAR(10),      -- blank-padded
    LABEL       VARCHAR2(50),
    NAME        NVARCHAR2(100),
    EMAIL       VARCHAR2(255),
    ADDRESS     VARCHAR2(500),
    DESCR       VARCHAR2(4000),
    BIGSTR0     VARCHAR2(4000),
    BIGSTR1     VARCHAR2(4000),
    NOTE        CLOB,          -- inline LOB
    D           DATE,
    TS          TIMESTAMP(6),
    TS3         TIMESTAMP(3),
    TSTZ        TIMESTAMP WITH TIME ZONE,
    TSLTZ       TIMESTAMP WITH LOCAL TIME ZONE,
    GUID        RAW(16),       -- uuid
    DIGEST      RAW(20)        -- bytea
)
/
