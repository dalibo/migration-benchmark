# PostgreSQL Migrator, from the .deb of its GitLab release.
#
# Build context is tools/, for tools/lib/:
#
#   docker compse build pg_migrate

ARG DEBIAN=trixie-slim

FROM curlimages/curl AS fetch
ARG PGM_VERSION=1.5.0-alpha.2
WORKDIR /tmp/pgm
# Checksums come from the same release: they catch a corrupted or truncated
# download. sha256sum fails if the .deb is not listed.
RUN url="https://gitlab.com/dalibo/pg_migrate/-/releases/v${PGM_VERSION}/downloads" \
	&& curl --fail --silent --show-error --location --remote-name "${url}/pg-migrate_${PGM_VERSION}_linux_amd64.deb" \
	&& curl --fail --silent --show-error --location --remote-name "${url}/pg_migrate_${PGM_VERSION}_checksums.txt" \
	&& (grep .deb "pg_migrate_${PGM_VERSION}_checksums.txt" | sha256sum -c) \
	&& mv "pg-migrate_${PGM_VERSION}_linux_amd64.deb" pg-migrate.deb

FROM debian:${DEBIAN}
ARG PGM_VERSION=1.5.0-alpha.2
LABEL org.opencontainers.image.title="migbench pg_migrate" \
	org.opencontainers.image.description="PostgreSQL Migrator for migbench" \
	org.opencontainers.image.version="${PGM_VERSION}" \
	org.opencontainers.image.source="https://postgresql-migrator.readthedocs.io" \
	migbench.tool="pg_migrate" \
	migbench.tool.version="${PGM_VERSION}"
# GNU time measures the tool, until bench-measure wraps it. jq builds
# idiomatisms.json in migrate.sh.
RUN --mount=type=bind,from=fetch,source=/tmp/pgm/pg-migrate.deb,target=/tmp/pg-migrate.deb \
	apt-get update \
	&& apt-get install --yes --no-install-recommends jq time /tmp/pg-migrate.deb \
	&& rm -rf /var/lib/apt/lists/*
# Fail build on a wrong version or a missing tool. pg_migrate prints its
# version on stderr.
RUN pg_migrate --version 2>&1 | grep --fixed-strings "v${PGM_VERSION}" \
	&& /usr/bin/time --version && jq --version
RUN useradd --create-home --shell /bin/bash migbench
USER migbench
