# -----------------------------------------------------------------------------
# deploy-azure.ps1 - zip the app and push it to the Azure Web App (Windows)
#
# Run from the repo root AFTER `terraform apply` succeeded:
#   .\scripts\deploy-azure.ps1            # deploys to dev
#   .\scripts\deploy-azure.ps1 prod       # deploys to prod
# -----------------------------------------------------------------------------
param([string]$Environment = "dev")
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $PSScriptRoot
$tfDir = Join-Path $root "terraform\azure"
$appDir = Join-Path $root "app"
$zip = Join-Path $root "app.zip"

# 1. Read resource names from Terraform outputs (for the right workspace)
Push-Location $tfDir
terraform workspace select $Environment
$rg = terraform output -raw resource_group_name
$app = terraform output -raw web_app_name
$url = terraform output -raw web_app_url
Pop-Location

# 2. Zip the app. Files must be at the TOP LEVEL of the zip (server.js,
#    package.json, lib/, public/), not inside an "app" folder, or App
#    Service can't find server.js and shows "Application Error".
#    Uses .NET ZipFile instead of Compress-Archive, because older
#    Compress-Archive versions write Windows "\" paths that Linux can't read.
if (Test-Path $zip) { Remove-Item $zip }
$staging = Join-Path $env:TEMP "fittrack-zip"
if (Test-Path $staging) { Remove-Item $staging -Recurse -Force }
Copy-Item $appDir $staging -Recurse
Remove-Item (Join-Path $staging "test"), (Join-Path $staging "node_modules") -Recurse -Force -ErrorAction SilentlyContinue
Add-Type -AssemblyName System.IO.Compression.FileSystem
[System.IO.Compression.ZipFile]::CreateFromDirectory($staging, $zip)
Remove-Item $staging -Recurse -Force

# 3. Deploy
Write-Host "Deploying to $app in $rg ..."
az webapp deploy --resource-group $rg --name $app --src-path $zip --type zip

Write-Host "`nDone! Open $url  (the first request can take 30+ seconds on F1)"
Write-Host "Health check: $url/api/health"
