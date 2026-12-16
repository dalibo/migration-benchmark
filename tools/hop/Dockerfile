# Apache Hop from its official image, with Oracle JDBC driver from Maven
# Central, psql to create tables and GNU time.
#
# Oracle driver has its own license: build the image locally, do not publish
# it.

ARG VERSION=2.20.0

FROM apache/hop:${VERSION}
ARG VERSION=2.20.0
ARG OJDBC_VERSION=23.26.4.0.0
ARG OJDBC_SHA256=df977e9291499cd4ceee7d577462c285987dd2ad0216637c0865eb98956a9e6e
LABEL org.opencontainers.image.title="migbench hop" \
	org.opencontainers.image.description="Apache Hop for migbench" \
	org.opencontainers.image.version="${VERSION}" \
	org.opencontainers.image.source="https://hop.apache.org" \
	migbench.tool="hop" \
	migbench.tool.drivers="ojdbc11 ${OJDBC_VERSION}"
USER root
RUN apk add --no-cache jq postgresql18-client time
ADD --checksum=sha256:${OJDBC_SHA256} --chmod=644 \
	https://repo1.maven.org/maven2/com/oracle/database/jdbc/ojdbc11/${OJDBC_VERSION}/ojdbc11-${OJDBC_VERSION}.jar \
	/opt/hop/lib/jdbc/
USER hop
# Scripts of the bench run directly, not through the image entrypoint.
ENTRYPOINT []
WORKDIR /work
