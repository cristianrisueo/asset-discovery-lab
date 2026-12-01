# The flink-job image (spec §10.11): Maven builds the shaded job jar, which
# ships in a small image with bash, curl and jq. The submit script is
# infra/flink/submit-job.sh, mounted by compose.

FROM maven:3.9.16-eclipse-temurin-17 AS build
WORKDIR /workspace
# .mvn/maven.config widens Maven's retry window for HTTP 429 and 5xx from Maven
# Central (10 retries, 10 s apart), so a rate-limited CI runner waits instead
# of failing the build.
COPY .mvn ./.mvn
COPY pom.xml .
COPY --chmod=0755 mvn-retry.sh /usr/local/bin/mvn-retry.sh
# Step 1 resolves the dependencies and plugins from pom.xml alone, so this layer
# is reused while pom.xml is unchanged. mvn-retry.sh retries it with backoff
# (timeouts, a rate limit that outlasts Maven's own retries). `resolve` lets
# Maven resolve the project exactly as `package` does (go-offline mediates
# versions on its own and misses some); `resolve-plugins` fetches the build
# plugins. The plugin is named by its full coordinates: a prefix lookup would
# refresh the group metadata from Maven Central even with a warm cache. No -q:
# the e2e log must show any "Downloading from central" line.
RUN --mount=type=cache,target=/root/.m2 \
    mvn-retry.sh mvn -B \
      org.apache.maven.plugins:maven-dependency-plugin:3.11.0:resolve \
      org.apache.maven.plugins:maven-dependency-plugin:3.11.0:resolve-plugins
# Step 2 packages; a compile error is never retried. Unit tests run in
# `make test`; the image build only packages the jar.
COPY src ./src
RUN --mount=type=cache,target=/root/.m2 mvn -B -DskipTests package

FROM alpine:3.24.4
# GNU find and coreutils give sub-second modification times (restore choice).
RUN apk add --no-cache bash curl jq coreutils findutils \
 && addgroup -g 9999 flink \
 && adduser -D -u 9999 -G flink flink \
 && mkdir -p /flink-data /opt/adl \
 && chown 9999:9999 /flink-data
COPY --from=build /workspace/target/processor.jar /opt/adl/processor.jar
USER 9999:9999
ENTRYPOINT ["bash", "/opt/adl/submit-job.sh"]
