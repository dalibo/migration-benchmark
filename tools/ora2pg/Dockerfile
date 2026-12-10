# ora2pg from PGDG, with DBD::Oracle built from CPAN against Oracle Instant
# Client, and psql to load generated SQL.
#
# Instant Client is proprietary: build the image locally, do not publish it.
# Build context is tools/, for tools/lib/:
#
#   docker build -t migbench/ora2pg -f tools/ora2pg/Dockerfile tools/

ARG DEBIAN=trixie-slim

FROM debian:${DEBIAN} AS fetch
ARG INSTANTCLIENT_VERSION=23.26.4.0.0
# Published on Oracle Instant Client download page.
ARG INSTANTCLIENT_BASICLITE_SHA256=d049e593bba0041feb15c14ea894e2f1a437377462b99d9bdb6b7ab30b2dd660
ARG INSTANTCLIENT_SDK_SHA256=75b7b72c378693eca8f3e0502f2d035612baec43be1e75760839cc87c437fb01
ARG DBD_ORACLE_VERSION=1.95
# Published on MetaCPAN.
ARG DBD_ORACLE_SHA256=42b8836256d57e6b4fe4307d3b5a89d563ee1a066acae1a93582365c87f739b0
RUN apt-get update \
	&& apt-get install --yes --no-install-recommends ca-certificates curl unzip \
	&& rm -rf /var/lib/apt/lists/*
WORKDIR /tmp/fetch
RUN dir="$(echo "${INSTANTCLIENT_VERSION}" | awk -F. '{ printf "%d%d%d00", $1, $2, $3 }')" \
	&& url="https://download.oracle.com/otn_software/linux/instantclient/${dir}" \
	&& curl --fail --silent --show-error --location --remote-name "${url}/instantclient-basiclite-linux.x64-${INSTANTCLIENT_VERSION}.zip" \
	&& curl --fail --silent --show-error --location --remote-name "${url}/instantclient-sdk-linux.x64-${INSTANTCLIENT_VERSION}.zip" \
	&& curl --fail --silent --show-error --location --remote-name "https://cpan.metacpan.org/authors/id/Z/ZA/ZARQUON/DBD-Oracle-${DBD_ORACLE_VERSION}.tar.gz" \
	&& printf '%s  %s\n' \
	"${INSTANTCLIENT_BASICLITE_SHA256}" "instantclient-basiclite-linux.x64-${INSTANTCLIENT_VERSION}.zip" \
	"${INSTANTCLIENT_SDK_SHA256}" "instantclient-sdk-linux.x64-${INSTANTCLIENT_VERSION}.zip" \
	"${DBD_ORACLE_SHA256}" "DBD-Oracle-${DBD_ORACLE_VERSION}.tar.gz" \
	| sha256sum --check --strict
RUN install --directory /opt/oracle \
	&& unzip -q -d /opt/oracle "instantclient-basiclite-linux.x64-${INSTANTCLIENT_VERSION}.zip" -x 'META-INF/*' \
	&& unzip -q -d /opt/oracle "instantclient-sdk-linux.x64-${INSTANTCLIENT_VERSION}.zip" -x 'META-INF/*' \
	&& mv /opt/oracle/instantclient_* /opt/oracle/instantclient \
	&& tar --extract --gzip --file "DBD-Oracle-${DBD_ORACLE_VERSION}.tar.gz" \
	&& mv "DBD-Oracle-${DBD_ORACLE_VERSION}" DBD-Oracle
# PGDG signing key, for ora2pg and psql 18.
RUN curl --fail --silent --show-error --location --output pgdg.asc https://www.postgresql.org/media/keys/ACCC4CF8.asc

FROM debian:${DEBIAN} AS base
COPY --from=fetch /opt/oracle/instantclient /opt/oracle/instantclient
# Instant Client links libaio.so.1, named libaio.so.1t64 since trixie.
RUN apt-get update \
	&& apt-get install --yes --no-install-recommends libaio1t64 libdbi-perl perl \
	&& rm -rf /var/lib/apt/lists/* \
	&& ln -s libaio.so.1t64 /usr/lib/x86_64-linux-gnu/libaio.so.1 \
	&& echo /opt/oracle/instantclient > /etc/ld.so.conf.d/instantclient.conf \
	&& ldconfig
ENV ORACLE_HOME=/opt/oracle/instantclient

FROM base AS dbd-oracle
RUN apt-get update \
	&& apt-get install --yes --no-install-recommends gcc libc6-dev make \
	&& rm -rf /var/lib/apt/lists/*
WORKDIR /tmp/DBD-Oracle
RUN --mount=type=bind,from=fetch,source=/tmp/fetch/DBD-Oracle,target=/tmp/DBD-Oracle,rw \
	perl Makefile.PL \
	&& make \
	&& make install

FROM base
ARG ORA2PG_VERSION=25.0
ARG INSTANTCLIENT_VERSION=23.26.4.0.0
ARG DBD_ORACLE_VERSION=1.95
ARG PSQL_MAJOR=18
LABEL org.opencontainers.image.title="migbench ora2pg" \
	org.opencontainers.image.description="ora2pg for migbench" \
	org.opencontainers.image.version="${ORA2PG_VERSION}" \
	migbench.tool="ora2pg" \
	migbench.tool.drivers="DBD::Oracle ${DBD_ORACLE_VERSION}, Instant Client ${INSTANTCLIENT_VERSION}"
COPY --from=dbd-oracle /usr/local /usr/local
COPY --from=fetch /tmp/fetch/pgdg.asc /usr/share/postgresql-common/pgdg/apt.postgresql.org.asc
# ora2pg depends on a DBD::MySQL or DBD::Oracle package: MySQL driver
# satisfies it, Oracle driver comes from CPAN above. GNU time measures the
# tool, until bench-measure wraps it.
RUN printf '%s\n' \
	'Types: deb' \
	'URIs: https://apt.postgresql.org/pub/repos/apt' \
	'Suites: trixie-pgdg' \
	'Components: main' \
	'Signed-By: /usr/share/postgresql-common/pgdg/apt.postgresql.org.asc' \
	>/etc/apt/sources.list.d/pgdg.sources \
	&& apt-get update \
	&& apt-get install --yes --no-install-recommends ca-certificates \
	&& apt-get update \
	&& apt-get install --yes --no-install-recommends \
	"ora2pg=${ORA2PG_VERSION}-*" "postgresql-client-${PSQL_MAJOR}" jq time \
	&& rm -rf /var/lib/apt/lists/*
ENV PATH=/opt/migbench:$PATH
# Fail build on a wrong version, a missing driver or a broken script.
RUN ora2pg --version | grep --fixed-strings "v${ORA2PG_VERSION}" \
	&& perl -MDBD::Oracle -e 'exit($DBD::Oracle::VERSION ne $ARGV[0])' "${DBD_ORACLE_VERSION}" \
	&& psql --version | grep --fixed-strings " ${PSQL_MAJOR}." \
	&& /usr/bin/time --version
RUN useradd --create-home --shell /bin/bash migbench \
	&& install --directory --owner=migbench /work
USER migbench
WORKDIR /work
