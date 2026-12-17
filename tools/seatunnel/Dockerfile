# Apache SeaTunnel from its official binary archive, Zeta engine only, with
# the JDBC connector, Oracle and PostgreSQL drivers from Maven Central, and
# GNU time. The official image holds every engine and connector.
#
# Oracle driver has its own license: build the image locally, do not publish
# it.
#
#   docker compose build seatunnel

ARG DEBIAN=trixie-slim

FROM debian:${DEBIAN} AS dist
ARG VERSION=3.1.0
ARG SHA256=d063b63add81c32cf15221acfbee77e2eeb0bd60dcdf7ff4b034ee1c624ebd36
ADD --checksum=sha256:${SHA256} \
	https://archive.apache.org/dist/seatunnel/${VERSION}/apache-seatunnel-${VERSION}-bin.tar.gz \
	/tmp/seatunnel.tar.gz
# Flink and Spark engines are not used.
RUN mkdir /opt/seatunnel \
	&& tar --extract --gzip --file=/tmp/seatunnel.tar.gz \
		--directory=/opt/seatunnel --strip-components=1 \
		--exclude='*/seatunnel-flink-*' --exclude='*/seatunnel-spark-*'

FROM debian:${DEBIAN}
ARG VERSION=3.1.0
ARG CONNECTOR_SHA256=ad8ad6d5a8bd1eb77e414e38e87596399fde7d1a08cf8d28b85730d7f1406653
ARG OJDBC_VERSION=23.26.4.0.0
ARG OJDBC_SHA256=df977e9291499cd4ceee7d577462c285987dd2ad0216637c0865eb98956a9e6e
ARG PGJDBC_VERSION=42.7.15
ARG PGJDBC_SHA256=9776fca62dfc84f312d5c1aff9791f6f3cf56d518a8eca4a3a8dca7a95ef8881
LABEL org.opencontainers.image.title="migbench seatunnel" \
	org.opencontainers.image.description="Apache SeaTunnel for migbench" \
	org.opencontainers.image.version="${VERSION}" \
	org.opencontainers.image.source="https://seatunnel.apache.org" \
	migbench.tool="seatunnel" \
	migbench.tool.drivers="ojdbc11 ${OJDBC_VERSION}, postgresql ${PGJDBC_VERSION}"
# GNU time measures the tool, until bench-measure wraps it. jq writes the
# configuration in setup.sh.
RUN apt-get update \
	&& apt-get install --yes --no-install-recommends \
		ca-certificates jq openjdk-21-jre-headless postgresql-client time \
	&& rm -rf /var/lib/apt/lists/*
COPY --from=dist /opt/seatunnel /opt/seatunnel
ADD --checksum=sha256:${CONNECTOR_SHA256} --chmod=644 \
	https://repo1.maven.org/maven2/org/apache/seatunnel/connector-jdbc/${VERSION}/connector-jdbc-${VERSION}.jar \
	/opt/seatunnel/connectors/
ADD --checksum=sha256:${OJDBC_SHA256} --chmod=644 \
	https://repo1.maven.org/maven2/com/oracle/database/jdbc/ojdbc11/${OJDBC_VERSION}/ojdbc11-${OJDBC_VERSION}.jar \
	/opt/seatunnel/lib/
ADD --checksum=sha256:${PGJDBC_SHA256} --chmod=644 \
	https://repo1.maven.org/maven2/org/postgresql/postgresql/${PGJDBC_VERSION}/postgresql-${PGJDBC_VERSION}.jar \
	/opt/seatunnel/lib/
# Fail build on a missing part.
RUN test -f /opt/seatunnel/starter/seatunnel-starter.jar \
	&& java -version && /usr/bin/time --version && jq --version && psql --version
RUN useradd --create-home --shell /bin/bash migbench \
	&& install --directory --owner=migbench /work \
	&& install --directory --mode=1777 /opt/seatunnel/logs
USER migbench
WORKDIR /work
