<div align="center">

<img src="assets/banner.svg" alt="CodeAlpha DevOps Internship banner" width="100%">

# CodeAlpha DevOps Internship Projects

**CI/CD on Azure | Jenkins Remoting | Gradle Java Build | Dockerized Web Server**

![Azure DevOps](https://img.shields.io/badge/Azure%20DevOps-0078D7?style=for-the-badge&logo=azuredevops&logoColor=white)
![Jenkins](https://img.shields.io/badge/Jenkins-D24939?style=for-the-badge&logo=jenkins&logoColor=white)
![Gradle](https://img.shields.io/badge/Gradle-02303A?style=for-the-badge&logo=gradle&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-2496ED?style=for-the-badge&logo=docker&logoColor=white)
![Java](https://img.shields.io/badge/Java-ED8B00?style=for-the-badge&logo=openjdk&logoColor=white)
![Nginx](https://img.shields.io/badge/Nginx-009639?style=for-the-badge&logo=nginx&logoColor=white)
![Python](https://img.shields.io/badge/Python-3776AB?style=for-the-badge&logo=python&logoColor=white)

*Completed as part of the DevOps Internship at [CodeAlpha](https://www.codealpha.tech)*

[Overview](#overview) | [Task 1](#task-1-CI_CD_Pipeline_Using_Azure) | [Task 2](#task-2-Jenkins_Remoting_Project) | [Task 3](#task-3-Java_Application_Using_Gradle) | [Task 4](#task-4-Web_Server_Using_Docker) | [Skills](#skills-demonstrated)

</div>

---

## Overview

This repository brings together four hands-on DevOps projects. Each one is self-contained, documented, and focused on a core area of modern software delivery: automated pipelines, distributed builds, dependency and build automation, and containerized deployment.

| # | Project | Core Technology | Focus |
|:-:|---------|-----------------|-------|
| 1 | CI/CD Pipeline using Azure | Azure Pipelines, ACR, App Service | Automated build and release |
| 2 | Jenkins Remoting | Jenkins, Remoting agents | Distributed and isolated builds |
| 3 | Java Application using Gradle | Gradle, Java, JUnit | Build and dependency automation |
| 4 | Web Server using Docker | Docker, Compose, Nginx, Gunicorn | Containerized deployment and monitoring |

### Repository Layout

```text
.
|-- task1-azure-cicd/          Azure Pipelines, Dockerfile, App Service deployment
|-- task2-jenkins-remoting/    Jenkins agent setup, Jenkinsfile, node configuration
|-- task3-gradle-java/         Java application built with Gradle
|-- task4-docker-webserver/    Flask + Gunicorn + Nginx stack with Docker Compose
|-- assets/                    Project diagrams (SVG)
`-- README.md
```

---

## Task 1: CI/CD Pipeline using Azure

<p align="center"><img src="assets/task1-azure-cicd.svg" alt="Azure CI/CD pipeline diagram" width="100%"></p>

Automated pipeline that builds a container image, stores it in Azure Container Registry, and deploys it to Azure App Service on every push.

### Pipeline Flow

```text
 Git Push --> Azure Pipelines --> Build & Test --> Docker Image --> Azure Container Registry --> Azure App Service
                  |                                                                                   |
                  `-------------------------- Pipeline monitoring and logs ---------------------------'
```

### Key Features

| Feature | Description |
|---------|-------------|
| Automated trigger | Pipeline runs on every commit to the main branch |
| Build stage | Compiles the application and runs automated tests |
| Container registry | Images are tagged with the build ID and pushed to ACR |
| Continuous deployment | App Service pulls the new image automatically |
| Monitoring | Run history, stage logs, and failure notifications in Azure DevOps |

### Pipeline Definition (excerpt)

```yaml
trigger:
  branches:
    include: [ main ]

variables:
  imageName: webapp
  tag: $(Build.BuildId)

stages:
  - stage: Build
    jobs:
      - job: BuildAndPush
        pool: { vmImage: ubuntu-latest }
        steps:
          - task: Docker@2
            inputs:
              command: buildAndPush
              containerRegistry: <acr-service-connection>
              repository: $(imageName)
              tags: $(tag)

  - stage: Deploy
    dependsOn: Build
    jobs:
      - job: DeployToAppService
        pool: { vmImage: ubuntu-latest }
        steps:
          - task: AzureWebAppContainer@1
            inputs:
              azureSubscription: <azure-service-connection>
              appName: <app-service-name>
              containers: <acr-name>.azurecr.io/$(imageName):$(tag)
```

### Setup Summary

1. Create an Azure DevOps project and import the repository.
2. Create an Azure Container Registry and an App Service for containers.
3. Add service connections for ACR and the Azure subscription.
4. Create the pipeline from `azure-pipelines.yml` and run it.

---

## Task 2: Jenkins Remoting

<p align="center"><img src="assets/task2-jenkins-remoting.svg" alt="Jenkins controller and remote agents diagram" width="100%"></p>

Distributed build setup in which a Jenkins controller delegates jobs to remote agent nodes using Jenkins Remoting, so that builds run on separate and isolated machines.

### Architecture

```text
                      +----------------------+
                      |  Jenkins Controller  |
                      |  (scheduling only)   |
                      +----------+-----------+
                                 |  Remoting (TCP / WebSocket)
              +------------------+------------------+
              |                                     |
     +--------v---------+                  +--------v---------+
     |  Agent: linux    |                  |  Agent: windows  |
     |  label: linux    |                  |  label: windows  |
     +------------------+                  +------------------+
```

### Key Features

| Feature | Description |
|---------|-------------|
| Remote agents | Agents connect to the controller using `agent.jar` |
| Label based routing | Jobs run on the node that matches their label and architecture |
| Load distribution | Several executors and nodes share the build queue |
| Node isolation | Controller executors set to zero; builds never run on the controller |
| Secure connection | Per-node secret and restricted agent permissions |

### Connecting an Agent

```bash
java -jar agent.jar \
  -url http://<jenkins-host>:8080/ \
  -name linux-agent-1 \
  -secret <node-secret> \
  -workDir /opt/jenkins-agent
```

### Pipeline Using a Remote Node

```groovy
pipeline {
  agent { label 'linux' }
  stages {
    stage('Build') {
      steps { sh 'uname -a && echo "Running on remote agent"' }
    }
    stage('Test') {
      steps { sh 'echo "Executing tests"' }
    }
  }
}
```

### Security Practices

* Set the controller to 0 executors so that it only orchestrates.
* Use a dedicated low-privilege user on each agent.
* Keep node secrets in Jenkins credentials, never in source control.
* Restrict network access between controller and agents to required ports only.

---

## Task 3: Java Application using Gradle

<p align="center"><img src="assets/task3-gradle-java.svg" alt="Gradle build lifecycle diagram" width="100%"></p>

Java application with a fully automated Gradle build: dependency management, testing, packaging, and CI integration.

### Build Lifecycle

```text
 Compile --> Test --> Package (JAR) --> Publish / Deploy
    |          |            |
 Dependencies  JUnit    Gradle wrapper (reproducible builds)
```

### Key Features

| Feature | Description |
|---------|-------------|
| Gradle wrapper | Same Gradle version on every machine and CI runner |
| Dependency management | Declared in `build.gradle`, resolved from Maven Central |
| Automated testing | JUnit tests run on every build |
| Packaging | Executable JAR produced by the `jar` task |
| CI integration | Pipeline runs `./gradlew build` on each commit |

### build.gradle (excerpt)

```groovy
plugins {
    id 'java'
    id 'application'
}

group = 'com.codealpha'
version = '1.0.0'

repositories {
    mavenCentral()
}

dependencies {
    testImplementation 'org.junit.jupiter:junit-jupiter:5.10.2'
}

application {
    mainClass = 'com.codealpha.App'
}

test {
    useJUnitPlatform()
}
```

### Commands

| Purpose | Command |
|---------|---------|
| Build and test | `./gradlew clean build` |
| Run tests only | `./gradlew test` |
| Run the application | `./gradlew run` |
| Show dependencies | `./gradlew dependencies` |
| Create the JAR | `./gradlew jar` |

---

## Task 4: Web Server using Docker

<p align="center"><img src="assets/task4-docker-webserver.svg" alt="Docker web server architecture diagram" width="100%"></p>

A production-style web server stack: a Flask application served by Gunicorn, placed behind an Nginx reverse proxy, orchestrated with Docker Compose. It includes health checks, structured logging, centralized error handling, monitoring scripts, and unit tests.

### Architecture

```text
              Host port 8080
                    |
           +--------v---------+
           |  proxy (Nginx)   |   rate limiting, custom error pages,
           |  unprivileged    |   security headers
           +--------+---------+
                    |   Docker bridge network
           +--------v---------+
           |  app (Gunicorn   |   JSON logs, /health and /ready probes,
           |  + Flask)        |   validated API, request IDs
           +------------------+
```

### Key Features

| Area | Implementation |
|------|----------------|
| Images | Multi-stage build, non-root user, pinned versions |
| Orchestration | Docker Compose with `service_healthy` start ordering |
| Hardening | Read-only filesystem, dropped capabilities, `no-new-privileges`, CPU and memory limits |
| Health checks | Docker `HEALTHCHECK` on both containers, liveness and readiness endpoints |
| Error handling | JSON errors for APIs, HTML for browsers, 400/415/422 validation, custom 429 and 50x pages |
| Observability | JSON logs with request IDs, log rotation, monitoring script |
| Troubleshooting | Diagnostic report generator with automatic findings |
| Quality | 14 automated tests with pytest |

### Quick Start

```bash
cd task4-docker-webserver
cp .env.example .env
./scripts/deploy.sh          # or: make up
```

Open `http://localhost:8080`.

### Endpoints

| Path | Method | Description |
|------|--------|-------------|
| `/` | GET | Landing page |
| `/health` | GET | Liveness probe |
| `/ready` | GET | Readiness probe, returns 503 when a check fails |
| `/api/info` | GET | Hostname, version, uptime, counters |
| `/api/echo` | POST | JSON validation example |

### Container Lifecycle Commands

| Stage | Command |
|-------|---------|
| Build | `docker compose build` |
| Start | `docker compose up -d` |
| Status | `docker compose ps` |
| Logs | `docker compose logs -f --tail=100` |
| Shell access | `docker exec -it webserver-app sh` |
| Restart | `docker compose restart app` |
| Stop | `docker compose stop` |
| Remove | `docker compose down` |

### Monitoring and Troubleshooting

```bash
make health            # one-time health report
make monitor           # continuous monitoring every 10 seconds
make troubleshoot      # writes a diagnostics report file
make test              # runs the unit test suite
```

| Symptom | Likely Cause | Resolution |
|---------|--------------|------------|
| Port already allocated | Host port in use | Change `HOST_PORT` in `.env` |
| Container restarting | Application crash | Check `docker logs webserver-app` |
| Exit code 137 | Memory limit reached | Raise the memory limit or reduce workers |
| 502 Bad Gateway | Application not ready | Check `docker compose ps` and app logs |
| 429 Too Many Requests | Rate limit reached | Lower request rate or tune Nginx limits |

---

## Skills Demonstrated

| Category | Skills |
|----------|--------|
| CI/CD | Azure Pipelines, multi-stage YAML, automated deployment |
| Containers | Dockerfile authoring, image optimization, Docker Compose, health checks |
| Build Automation | Gradle, dependency management, automated testing |
| Distributed Systems | Jenkins controller and agent architecture, node isolation |
| Cloud | Azure Container Registry, Azure App Service |
| Reliability | Health probes, restart policies, graceful shutdown, structured logging |
| Security | Non-root containers, least privilege, secrets management, rate limiting |

## Prerequisites

| Tool | Version |
|------|---------|
| Docker Engine and Compose v2 | 24 or later |
| Java JDK | 17 or later |
| Jenkins | LTS release |
| Azure subscription and Azure DevOps organization | Required for Task 1 |
| Python | 3.10 or later (Task 4 tests) |

## Author

**Kartik Patra**
DevOps Intern, CodeAlpha
[LinkedIn](https://www.linkedin.com/in/kartik-patra-2401a63a8) | [GitHub](https://github.com/LogicLearner9889)

---

<div align="center">

Built during the CodeAlpha DevOps Internship

</div>
