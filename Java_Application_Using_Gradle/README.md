<p align="center">
  <img src="https://readme-typing-svg.demolab.com?font=Fira+Code&weight=600&size=24&pause=1000&color=02A6C4&center=true&vCenter=true&width=760&lines=Java+Application+using+Gradle;Automated+Build+%7C+Test+%7C+Package+%7C+Deliver;Efficient+Dependency+Management+%2B+CI%2FCD" alt="Typing animation" />
</p>

<p align="center"><img src="docs/pipeline.svg" alt="Animated CI/CD pipeline" width="100%"/></p>

<p align="center">
  <img src="https://img.shields.io/badge/Java-17-ED8B00?logo=openjdk&logoColor=white"/>
  <img src="https://img.shields.io/badge/Gradle-8.10-02303A?logo=gradle&logoColor=white"/>
  <img src="https://img.shields.io/badge/Tests-JUnit%205-25A162"/>
  <img src="https://img.shields.io/badge/CI-GitHub%20Actions%20%7C%20Jenkins-2088FF"/>
  <img src="https://img.shields.io/badge/Docker-ready-2496ED?logo=docker&logoColor=white"/>
</p>

# Task 3 - Java Application using Gradle

A production-style Java 17 REST service (a small task tracker) whose build, test, packaging, containerisation and delivery are fully automated with **Gradle** and **CI/CD pipelines**. The app uses only the JDK HTTP server plus Jackson and SLF4J, so the focus stays on the build and delivery workflow.

## Requirements covered

| Requirement | How it is delivered |
|---|---|
| Automate builds with Gradle | `build.gradle.kts` (Kotlin DSL): compile with strict lint, test, coverage report and gate, packaging via the `application` plugin, version stamping |
| Manage dependencies efficiently | Version catalog (`gradle/libs.versions.toml`), BOMs for Jackson and JUnit, build cache, configuration cache, parallel execution, Dependabot updates |
| Integrate CI/CD | GitHub Actions workflow (build, test, image, release) plus an alternative `Jenkinsfile` |
| Streamline build and deployment | One command to build, multi-stage Docker image, versioned tags, `deploy.sh` with health-gated rollback |
| Understand core DevOps principles | See the principles table below |

## Project structure

```
.
|-- build.gradle.kts                 # build logic
|-- settings.gradle.kts              # project name + JDK toolchain auto-download
|-- gradle.properties                # performance settings (cache, parallel)
|-- gradle/
|   |-- libs.versions.toml           # version catalog (single source of dependency versions)
|   `-- wrapper/gradle-wrapper.properties
|-- src/main/java/com/devops/taskapi/
|   |-- Main.java                    # entry point, graceful shutdown, --healthcheck mode
|   |-- AppConfig.java               # validated environment configuration
|   |-- BuildInfo.java               # version stamped by Gradle
|   |-- model/Task.java
|   |-- service/{TaskService,ApiException}.java
|   `-- web/ApiServer.java           # routes + centralised error handling
|-- src/test/java/...                # 21 unit and integration tests
|-- Dockerfile                       # multi-stage, non-root, health check
|-- Jenkinsfile                      # alternative CI pipeline
|-- .github/workflows/ci-cd.yml      # CI/CD pipeline
|-- .github/dependabot.yml           # automated dependency updates
|-- deploy/docker-compose.yml        # hardened runtime definition
|-- scripts/deploy.sh                # deploy with rollback
`-- docs/pipeline.svg                # animated diagram
```

## Getting started

**Prerequisites:** JDK 17+ and [Gradle 8.10+](https://gradle.org/install/) (only needed once, to create the wrapper). Docker is optional.

```bash
# 1. Generate the Gradle wrapper once, then commit gradlew, gradlew.bat and gradle/wrapper/gradle-wrapper.jar
gradle wrapper --gradle-version 8.10.2

# 2. Build, test and check coverage
./gradlew build

# 3. Run the app
./gradlew run                      # http://localhost:8080/health
PORT=9090 ./gradlew run            # custom port
```

Without the wrapper you can use any installed Gradle directly (`gradle build`). The CI pipeline does this, so it works even before the wrapper is committed.

### Try the API

```bash
curl -s localhost:8080/health
curl -s -X POST localhost:8080/api/tasks -H 'Content-Type: application/json' -d '{"title":"Learn Gradle"}'
curl -s localhost:8080/api/tasks
curl -s -X POST localhost:8080/api/tasks/1/complete
curl -s -X DELETE localhost:8080/api/tasks/1 -o /dev/null -w '%{http_code}\n'
```

| Method | Path | Result |
|---|---|---|
| GET | `/health` | `200` status, version, uptime |
| GET / POST | `/api/tasks` | list tasks / create (`201`) |
| GET / DELETE | `/api/tasks/{id}` | read / delete (`204`) |
| POST | `/api/tasks/{id}/complete` | mark done |

Errors always look like `{"error":{"status":422,"message":"..."}}` with the right status: `400` malformed JSON or bad id, `404` unknown task or path, `405` wrong method, `413` body over 64 KB, `415` wrong content type, `422` validation failure, `500` unexpected error (details are logged, never leaked).

## Gradle features used

| Feature | Where | Benefit |
|---|---|---|
| Kotlin DSL | `build.gradle.kts` | Type-safe build scripts with IDE completion |
| Version catalog | `gradle/libs.versions.toml` | Versions in one place, shared by all modules |
| BOM platforms | `platform(libs.jackson.bom)` | Related libraries stay on compatible versions |
| Dependency scopes | `implementation`, `runtimeOnly`, `testImplementation` | Smaller compile classpath, faster builds |
| Toolchains | `java { toolchain { ... } }` + Foojay resolver | Same JDK 17 everywhere, auto-downloaded |
| Build cache and parallelism | `gradle.properties` | Skip unchanged work, use all cores |
| Configuration cache | `gradle.properties` | Faster repeat invocations |
| JaCoCo gate | `jacocoTestCoverageVerification` | Build fails below 75% coverage |
| Resource filtering | `processResources` | Version is stamped into the app at build time |
| Custom task | `printVersion` | Scriptable metadata for CI |

Useful commands:

```bash
./gradlew build                          # compile + test + coverage gate
./gradlew test --tests '*ApiServerTest'  # run selected tests
./gradlew dependencies --configuration runtimeClasspath
./gradlew dependencyInsight --dependency jackson-databind
./gradlew installDist                    # runnable app in build/install/task-api
./gradlew distZip                        # distributable archive
./gradlew build --scan                   # shareable build scan
./gradlew -q printVersion
```

To reproduce exact dependency versions in CI, enable dependency locking later with `./gradlew dependencies --write-locks`.

## CI/CD pipeline

```mermaid
flowchart LR
  A[Push or PR] --> B[Gradle build<br/>compile + lint]
  B --> C[JUnit 5 tests]
  C --> D{Coverage >= 75%?}
  D -- no --> X[Fail the build]
  D -- yes --> E[distZip artifact]
  E --> F[Docker build]
  F --> G[(GHCR image<br/>sha + semver tags)]
  G --> H[GitHub Release on v* tag]
  G --> I[deploy.sh<br/>health check + rollback]
```

- **Pull requests:** build, test and coverage only. Nothing is published.
- **Push to `main`:** also builds and pushes the image tagged `sha-xxxxxxx` and `latest`.
- **Tag `v1.2.3`:** the app reports version `1.2.3`, the image gets the `1.2.3` tag, and a GitHub Release with the zip is created.
- **Jenkins users:** point a Pipeline job at the `Jenkinsfile` (needs the Docker Pipeline plugin).
- No secrets are required: the workflow uses the built-in `GITHUB_TOKEN` and least-privilege `permissions`.

### Deploying

On the target server (Docker and Compose v2 installed, logged in to the registry if the image is private):

```bash
./scripts/deploy.sh ghcr.io/<owner>/<repo>:1.2.3
```

The script pulls the image, starts it, waits for the container health check, and **rolls back automatically** to the previous image if the new one never becomes healthy.

### Docker

```bash
docker build -t task-api --build-arg APP_VERSION=1.0.0 .
docker run --rm -p 8080:8080 task-api
```

Multi-stage build, dependency layer caching, non-root user, and a built-in `--healthcheck` mode so the runtime image needs no curl.

## Error handling built in

- Environment configuration validated at startup with clear messages and distinct exit codes (`2` bad config, `1` cannot bind).
- Centralised exception handler: expected errors become precise JSON responses, unexpected ones return a generic `500` and are logged with a stack trace.
- Input limits: body size cap, content-type check, title length, task count cap.
- Graceful shutdown hook, thread pool for concurrent requests, thread-safe storage.
- Pipeline guards: timeouts, concurrency cancellation, failure-safe report upload, coverage gate, health-gated deployment with rollback.

## Testing

21 tests: configuration validation, service rules, a full HTTP lifecycle against a real server on a random port, every error status, and the health-check mode.

```bash
./gradlew test            # reports in build/reports/tests/test
./gradlew jacocoTestReport   # build/reports/jacoco/test/html/index.html
```

## Core DevOps principles demonstrated

| Principle | Where you see it |
|---|---|
| Automation | One command builds, tests and packages; the pipeline does it on every push |
| Continuous Integration | Every change is compiled and tested before merge |
| Continuous Delivery | Tagged, versioned images and releases are produced automatically |
| Infrastructure and config as code | Dockerfile, compose file, workflow and Jenkinsfile live in the repo |
| Reproducibility | Version catalog, JDK toolchain, pinned Gradle version |
| Shift-left quality | Lint warnings enabled and coverage gate in the build itself |
| Fast feedback | Build cache, parallel tasks, dependency layer caching |
| Observability | Health endpoint, structured logs, container health check |
| Safe releases | Health-gated deploy with automatic rollback |
| Least privilege and security | Non-root container, read-only filesystem, dropped capabilities, Dependabot |

## Troubleshooting

| Symptom | Fix |
|---|---|
| `Toolchain ... Java 17` not found | Install JDK 17, or keep the Foojay resolver and allow network access so Gradle downloads it |
| `./gradlew: No such file` | Run `gradle wrapper --gradle-version 8.10.2` once and commit the generated files |
| Coverage gate fails | Add tests, or lower the limit in `jacocoTestCoverageVerification` |
| `Address already in use` | Set another port: `PORT=9090 ./gradlew run` |
| Docker image push denied | Ensure the repository allows Actions to write packages (Settings > Actions > General > Workflow permissions) |
| Container shows unhealthy | `docker logs task-api` and check the `PORT` value |
