# ---------- Stage 1: build with Gradle ----------
FROM gradle:8.10.2-jdk17 AS build
WORKDIR /home/gradle/src
# Copy build definition first so the dependency layer is cached until it changes.
COPY settings.gradle.kts build.gradle.kts gradle.properties ./
COPY gradle ./gradle
RUN gradle --no-daemon dependencies > /dev/null 2>&1 || true
COPY src ./src
ARG APP_VERSION=1.0.0
RUN gradle --no-daemon installDist -x test -PappVersion=${APP_VERSION}

# ---------- Stage 2: minimal runtime ----------
FROM eclipse-temurin:17-jre-jammy
RUN useradd --system --uid 10001 --no-create-home appuser
WORKDIR /opt/app
COPY --from=build /home/gradle/src/build/install/task-api/ ./
USER appuser
ENV PORT=8080
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
  CMD ["/opt/app/bin/task-api", "--healthcheck"]
ENTRYPOINT ["/opt/app/bin/task-api"]
