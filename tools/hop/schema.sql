-- Target tables of the bigcopy dataset, written by hand from
-- dataset/bigcopy/10-tables.sql. Keys come after the copy, see keys.sql.
CREATE SCHEMA bigcopy;

CREATE TABLE bigcopy.bigblobs (
    id           integer,
    name         varchar(255) NOT NULL,
    mime_type    varchar(100) NOT NULL,
    created      timestamp(0) NOT NULL,
    content_size bigint NOT NULL,
    content      bytea NOT NULL
);

CREATE TABLE bigcopy.bigclobs (
    id   integer,
    body text NOT NULL
);

CREATE TABLE bigcopy.smallrows (
    id          bigint,
    customer_id integer NOT NULL,
    store_id    smallint NOT NULL,
    status      char(1) NOT NULL,
    quantity    integer NOT NULL,
    unit_price  numeric(10,2) NOT NULL,
    amount      numeric(12,2) NOT NULL,
    discount    numeric(5,4),
    weight      double precision,
    reference   varchar(20) NOT NULL,
    ordered     timestamp(0) NOT NULL,
    shipped     timestamp(6)
);

CREATE TABLE bigcopy.meanrows (
    id        integer,
    n_small   smallint,
    n_int     integer,
    n_big     bigint,
    n_integer numeric(38),
    n_bare    numeric,
    n_dec     numeric(15,4),
    n_flag    smallint,
    bf        real,
    bd        double precision,
    fl        double precision,
    yesno     char(1),
    code      char(10),
    label     varchar(50),
    name      varchar(100),
    email     varchar(255),
    address   varchar(500),
    descr     varchar(4000),
    bigstr0   varchar(4000),
    bigstr1   varchar(4000),
    note      text,
    d         timestamp(0),
    ts        timestamp(6),
    ts3       timestamp(3),
    tstz      timestamptz,
    tsltz     timestamptz,
    guid      bytea,
    digest    bytea
);
