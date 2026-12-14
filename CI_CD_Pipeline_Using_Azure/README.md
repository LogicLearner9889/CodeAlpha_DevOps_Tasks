<p align="center">
  <img src="https://readme-typing-svg.demolab.com?font=Fira+Code&weight=600&size=24&pause=1000&color=00B4FF&center=true&vCenter=true&width=700&lines=Azure+CI%2FCD+Pipeline;Azure+Pipelines+%E2%86%92+ACR+%E2%86%92+App+Service;Automated+Build+%C2%B7+Test+%C2%B7+Deploy+%C2%B7+Monitor" alt="Typing animation" />
</p>

<p align="center"><img src="docs/pipeline.svg" alt="Animated pipeline diagram" width="100%"/></p>

<p align="center">
  <img src="https://img.shields.io/badge/Azure-Pipelines-0078D4?logo=azuredevops&logoColor=white"/>
  <img src="https://img.shields.io/badge/Azure-Container%20Registry-0078D4?logo=microsoftazure&logoColor=white"/>
  <img src="https://img.shields.io/badge/Azure-App%20Service-0078D4?logo=microsoftazure&logoColor=white"/>
  <img src="https://img.shields.io/badge/Docker-multi--stage-2496ED?logo=docker&logoColor=white"/>
  <img src="https://img.shields.io/badge/Python-3.12-3776AB?logo=python&logoColor=white"/>
</p>

#  Task 1 – CI/CD Pipeline using Azure

A production-style, fully automated pipeline: every push to `main` is **linted, tested, containerised, pushed to Azure Container Registry, deployed to an App Service staging slot, smoke-tested, and swapped to production with zero downtime**.

##  Features

| Requirement | How it is delivered |
|---|---|
| Automated CI/CD with **Azure Pipelines** | Multi-stage `azure-pipelines.yml` (Test → Build → Staging → Production) |
| **Azure Container Registry** | Docker image tagged with `BuildId` + `latest`, pushed via service connection |
| Auto-deploy to **Azure App Service** | `AzureWebAppContainer@1` to a staging slot, then slot swap |
| **Monitoring** | Application Insights (telemetry), Log Analytics, 5xx metric alert, pipeline test & coverage reports |
| **Error handling** | JSON error handlers, input validation, request IDs, safe monitoring init, retrying smoke tests, idempotent provisioning script with `trap` |
| **Security** | Non-root container, managed-identity ACR pull (no registry passwords), security headers, request size cap |

##  Project structure

```
.
├── app/                    # Flask web app (factory pattern)
│   ├── __init__.py         # routes, logging, error handling, monitoring
│   └── wsgi.py             # gunicorn entry point
├── tests/test_app.py       # unit tests (success + failure paths)
├── infra/provision.sh      # one-command Azure resource provisioning
├── docs/pipeline.svg       # animated diagram
├── Dockerfile              # multi-stage, non-root, healthcheck
├── azure-pipelines.yml     # the CI/CD pipeline
└── requirements*.txt
```

##  Pipeline flow

```mermaid
flowchart LR
  A[git push main] --> B[Lint + pytest<br/>coverage ≥ 80%]
  B --> C[Docker build]
  C --> D[(Azure Container Registry)]
  D --> E[Deploy to staging slot]
  E --> F{Smoke test<br/>/health = 200?}
  F -- yes --> G[Swap to production]
  F -- no --> H[ Pipeline fails<br/>production untouched]
  G --> I[Post-swap health check]
  I --> J[(App Insights + Alerts)]
```

##  Getting started

### Prerequisites
Azure subscription · [Azure CLI](https://aka.ms/installazurecli) · an [Azure DevOps](https://dev.azure.com) organisation & project · Docker (optional, for local runs)

### 1. Run locally
```bash
python -m venv .venv && source .venv/bin/activate      # Windows: .venv\Scripts\activate
pip install -r requirements-dev.txt
pytest                                                  # run tests
flask --app app.wsgi run --port 8000                    # http://localhost:8000
# or with Docker
docker build -t cicd-demo . && docker run -p 8000:8000 cicd-demo
```

### 2. Provision Azure resources
```bash
az login
./infra/provision.sh <unique-suffix> centralindia
```
Creates: Resource Group, ACR, Log Analytics, Application Insights, Linux App Service Plan (S1, needed for slots), Web App + `staging` slot, `AcrPull` role assignment, health-check path, and a 5xx alert. The script prints the values for the next step.

### 3. Create service connections (Azure DevOps → Project Settings → Service connections)
| Name | Type |
|---|---|
| `azure-service-connection` | Azure Resource Manager (Workload identity federation) |
| `acr-service-connection` | Docker Registry → Azure Container Registry |

### 4. Configure and run the pipeline
1. Edit the `variables:` block in `azure-pipelines.yml` (`acrName`, `webAppName`, `resourceGroup`).
2. Push the repo to Azure Repos/GitHub → **Pipelines → New pipeline → Existing YAML**.
3. (Optional) **Pipelines → Environments → production → Approvals and checks** to add a manual approval gate.
4. Push a commit and watch the stages light up. Open `https://<webAppName>.azurewebsites.net`.

> **Note:** a new Azure DevOps organisation may need a free parallelism grant request for Microsoft-hosted agents: https://aka.ms/azpipelines-parallelism-request

##  API

| Method | Path | Description |
|---|---|---|
| GET | `/` | Animated status page |
| GET | `/health` | Liveness/readiness probe |
| GET | `/api/info` | Version, build ID, monitoring status |
| POST | `/api/echo` | `{"message": "text"}` – validated JSON demo (400/422 on bad input) |

All errors return `{"error": {"code", "message", "request_id"}}`.

##  Monitoring

- **Pipeline:** run history, test results and coverage tabs in Azure DevOps; failed smoke test blocks the swap.
- **App:** Application Insights → Live Metrics, Failures, Performance; logs in Log Analytics.
- **Alerts:** `alert-http-5xx` fires on more than 5 server errors in 5 minutes (attach an Action Group for email/SMS/Teams).

Useful KQL (Application Insights → Logs):
```kusto
requests | where timestamp > ago(1h) | summarize count(), avg(duration) by resultCode
exceptions | order by timestamp desc | take 20
```

##  Troubleshooting

| Symptom | Fix |
|---|---|
| `No hosted parallelism has been purchased or granted` | Request the free grant (link above) |
| Staging smoke test times out | Check the slot's **Log stream**; confirm `WEBSITES_PORT=8000` |
| `ImagePullFailure` | Verify the `AcrPull` role assignment and `acrUseManagedIdentityCreds=true` |
| Slot creation fails | The plan must be Standard (S1) or higher |
| Coverage gate fails | Add tests or lower `--cov-fail-under` |

##  DevOps concepts demonstrated

**Continuous Integration · Continuous Delivery · Infrastructure as Code · Containerisation · Immutable artifacts (versioned images) · Blue/green deployment (slot swap) · Quality gates · Least-privilege identity · Observability**

## 🧹 Cleanup
```bash
az group delete -n rg-cicd-demo --yes --no-wait
```

---
<p align="center">Built with ❤️ using Azure DevOps · ACR · App Service</p>
