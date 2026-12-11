#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# deploy-azure.sh - zip the app and push it to the Azure Web App (macOS/Linux)
#
# Run from the repo root AFTER `terraform apply` succeeded:
#   ./scripts/deploy-azure.sh          # deploys to dev
#   ./scripts/deploy-azure.sh prod     # deploys to prod
# -----------------------------------------------------------------------------
set -euo pipefail

ENVIRONMENT="${1:-dev}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ZIP="$ROOT/app.zip"

# 1. Read resource names from Terraform outputs (for the right workspace)
cd "$ROOT/terraform/azure"
terraform workspace select "$ENVIRONMENT"
RG=$(terraform output -raw resource_group_name)
APP=$(terraform output -raw web_app_name)
URL=$(terraform output -raw web_app_url)

# 2. Zip the app with files at the TOP LEVEL of the zip (not inside app/).
rm -f "$ZIP"
cd "$ROOT/app"
zip -r "$ZIP" . -x "test/*" "node_modules/*" > /dev/null

# 3. Deploy
echo "Deploying to $APP in $RG ..."
az webapp deploy --resource-group "$RG" --name "$APP" --src-path "$ZIP" --type zip

echo
echo "Done! Open $URL  (the first request can take 30+ seconds on F1)"
echo "Health check: $URL/api/health"
