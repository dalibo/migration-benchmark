# credativ-pg-migrator from PGDG, with python3-oracledb (thin mode, no
# Oracle client needed).
#
#   docker compose build credativ

ARG DEBIAN=trixie-slim

FROM debian:${DEBIAN} AS fetch
RUN apt-get update \
	&& apt-get install --yes --no-install-recommends ca-certificates curl \
	&& rm -rf /var/lib/apt/lists/*
# PGDG signing key.
RUN curl --fail --silent --show-error --location --output /pgdg.asc https://www.postgresql.org/media/keys/ACCC4CF8.asc

FROM debian:${DEBIAN}
ARG VERSION=0.16.0
LABEL org.opencontainers.image.title="migbench credativ" \
	org.opencontainers.image.description="credativ-pg-migrator for migbench" \
	org.opencontainers.image.version="${VERSION}" \
	migbench.tool="credativ"
COPY --from=fetch /pgdg.asc /usr/share/postgresql-common/pgdg/apt.postgresql.org.asc
# GNU time measures the tool, until bench-measure wraps it.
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
	"credativ-pg-migrator=${VERSION}-*" python3-oracledb jq time \
	&& rm -rf /var/lib/apt/lists/*
# Fail build on a wrong version or a missing driver.
RUN dpkg-query --show --showformat='${Version}\n' credativ-pg-migrator | grep --fixed-strings "${VERSION}-" \
	&& python3 -c 'import oracledb; print(oracledb.__version__)' \
	&& /usr/bin/time --version
RUN useradd --create-home --shell /bin/bash migbench \
	&& install --directory --owner=migbench /work
USER migbench
WORKDIR /work
