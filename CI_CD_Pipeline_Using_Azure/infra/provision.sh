#!/usr/bin/env bash
# Provision all Azure resources for the pipeline. Usage: ./infra/provision.sh <unique-suffix> [location]
set -Eeuo pipefail
trap 'echo "❌ Failed at line $LINENO (exit $?). Fix the error above and re-run; the script is idempotent." >&2' ERR

SUFFIX="${1:-}"; LOCATION="${2:-centralindia}"
[[ -z "$SUFFIX" ]] && { echo "Usage: $0 <unique-suffix> [location]" >&2; exit 1; }
[[ ! "$SUFFIX" =~ ^[a-z0-9]{3,12}$ ]] && { echo "Suffix must be 3-12 lowercase letters/digits." >&2; exit 1; }
command -v az >/dev/null || { echo "Azure CLI not found: https://aka.ms/installazurecli" >&2; exit 1; }
az account show >/dev/null 2>&1 || { echo "Run 'az login' first." >&2; exit 1; }

RG="rg-cicd-demo"; ACR="cicddemo${SUFFIX}"; PLAN="plan-cicd-demo"; APP="cicd-demo-${SUFFIX}"
AI="appi-cicd-demo"; LAW="law-cicd-demo"

echo "▶ Resource group";   az group create -n "$RG" -l "$LOCATION" -o none
echo "▶ Container registry"; az acr create -g "$RG" -n "$ACR" --sku Basic -o none
echo "▶ Log Analytics + Application Insights"
az monitor log-analytics workspace create -g "$RG" -n "$LAW" -l "$LOCATION" -o none
LAW_ID=$(az monitor log-analytics workspace show -g "$RG" -n "$LAW" --query id -o tsv)
az extension add -n application-insights --only-show-errors -y >/dev/null 2>&1 || true
az monitor app-insights component create -g "$RG" -a "$AI" -l "$LOCATION" --workspace "$LAW_ID" -o none
AI_CS=$(az monitor app-insights component show -g "$RG" -a "$AI" --query connectionString -o tsv)

echo "▶ App Service plan (S1 is required for deployment slots)"
az appservice plan create -g "$RG" -n "$PLAN" --is-linux --sku S1 -o none
echo "▶ Web App (container) + staging slot"
az webapp create -g "$RG" -p "$PLAN" -n "$APP" -i "mcr.microsoft.com/appsvc/staticsite:latest" -o none
az webapp deployment slot create -g "$RG" -n "$APP" --slot staging -o none

echo "▶ Managed-identity pull from ACR (no passwords)"
ACR_ID=$(az acr show -n "$ACR" --query id -o tsv)
for SLOT_ARGS in "" "--slot staging"; do
  PID=$(az webapp identity assign -g "$RG" -n "$APP" $SLOT_ARGS --query principalId -o tsv)
  az role assignment create --assignee-object-id "$PID" --assignee-principal-type ServicePrincipal \
    --role AcrPull --scope "$ACR_ID" -o none || true
  az webapp config set -g "$RG" -n "$APP" $SLOT_ARGS --generic-configurations '{"acrUseManagedIdentityCreds": true}' -o none
  az webapp config appsettings set -g "$RG" -n "$APP" $SLOT_ARGS --settings \
    WEBSITES_PORT=8000 WEBSITES_ENABLE_APP_SERVICE_STORAGE=false \
    APPLICATIONINSIGHTS_CONNECTION_STRING="$AI_CS" -o none
  az webapp config set -g "$RG" -n "$APP" $SLOT_ARGS --generic-configurations '{"healthCheckPath": "/health"}' -o none || true
done

echo "▶ Alert: failed requests (5xx) > 5 in 5 min"
APP_ID=$(az webapp show -g "$RG" -n "$APP" --query id -o tsv)
az monitor metrics alert create -g "$RG" -n "alert-http-5xx" --scopes "$APP_ID" \
  --condition "total Http5xx > 5" --window-size 5m --evaluation-frequency 1m --severity 2 -o none

cat <<OUT

✅ Done. Put these values in azure-pipelines.yml:
   acrName:     $ACR
   webAppName:  $APP
   resourceGroup: $RG
OUT
