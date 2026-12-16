# Sling CLI, from the binary of its GitHub release, without token: free
# features only. Pure Go Oracle driver, no Oracle client needed.
#
#   docker compose build sling

ARG DEBIAN=trixie-slim

FROM debian:${DEBIAN}
ARG VERSION=1.6.9
ARG SHA256=094f3f3c00af6adf580192cdd5946ba676b093619f5116412d6cd3bf19c0e253
LABEL org.opencontainers.image.title="migbench sling" \
	org.opencontainers.image.description="Sling CLI for migbench" \
	org.opencontainers.image.version="${VERSION}" \
	org.opencontainers.image.source="https://github.com/slingdata-io/sling-cli" \
	migbench.tool="sling"
ENV SLING_DISABLE_TELEMETRY=true
ADD --checksum=sha256:${SHA256} \
	https://github.com/slingdata-io/sling-cli/releases/download/v${VERSION}/sling_linux_amd64.tar.gz \
	/tmp/sling.tar.gz
# GNU time measures the tool, until bench-measure wraps it. jq writes the
# configuration in setup.sh.
RUN apt-get update \
	&& apt-get install --yes --no-install-recommends ca-certificates jq time \
	&& rm -rf /var/lib/apt/lists/* \
	&& tar --extract --gzip --file=/tmp/sling.tar.gz --directory=/usr/local/bin sling \
	&& rm /tmp/sling.tar.gz
# Fail build on a wrong version or a missing tool.
RUN sling --version 2>&1 | grep --fixed-strings "${VERSION}" \
	&& /usr/bin/time --version && jq --version
RUN useradd --create-home --shell /bin/bash migbench \
	&& install --directory --owner=migbench /work
USER migbench
WORKDIR /work
