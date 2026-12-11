# FitTrack: Nutrition & Exercise Planner (Multi-Cloud Terraform)

**Final Project: Cloud Application and Multi-Cloud Terraform**

FitTrack is a web app. You enter your height, weight, age, sex, activity level and goal (**cut**, **maintain**, or **bulk**). It then gives you:

- a **daily calorie target** (Mifflin-St Jeor BMR × activity level, ±goal adjustment)
- a **macro split** (protein / carbs / fat in grams)
- a **weekly workout plan** based on your goal, experience level, training days (3–5) and equipment (gym or home)
- a **daily log** for weight, calories eaten and workouts, with a weight-trend chart and a comparison against your calorie target

The Azure Terraform was run against my **Azure for Students** subscription and created part of the environment. The web app itself was blocked because the subscription has **0 App Service quota in every region**, and Azure rejected my quota request (details in [Deployment status](#deployment-status)). There is also Terraform (written, not deployed) for **AWS** and **Google Cloud**.

| Deliverable | Location |
|---|---|
| App source code | [`app/`](app/) |
| Terraform: Azure (run; partially deployed, see below) | [`terraform/azure/`](terraform/azure/) |
| Terraform: AWS (written only) | [`terraform/aws/`](terraform/aws/) |
| Terraform: GCP (written only) | [`terraform/gcp/`](terraform/gcp/) |
| Azure deploy scripts | [`scripts/`](scripts/) |

---

## Repository layout

```
fittrack/
├── app/                          # Node.js 22 app (no npm dependencies)
│   ├── server.js                 # HTTP server + API routes
│   ├── package.json
│   ├── lib/
│   │   ├── calculator.js         # BMR / TDEE / calorie target / macros
│   │   └── exercisePlans.js      # weekly workout plan generator
│   ├── public/                   # frontend (HTML/CSS/vanilla JS)
│   │   ├── index.html
│   │   ├── styles.css
│   │   └── app.js
│   └── test/app.test.js          # unit tests (node --test)
├── terraform/
│   ├── azure/                    # App Service (Linux), deployed
│   │   ├── providers.tf  variables.tf  main.tf  outputs.tf
│   │   └── environments/dev.tfvars, prod.tfvars
│   ├── aws/                      # Elastic Beanstalk, written only
│   └── gcp/                      # App Engine Standard, written only
├── scripts/
│   ├── deploy-azure.ps1          # Windows: zip + az webapp deploy
│   └── deploy-azure.sh           # macOS/Linux: zip + az webapp deploy
├── .vscode/settings.json         # format Terraform on save
└── .gitignore                    # keeps state, plans, zips out of git
```

---

## How the app works

### Architecture

```
Browser ──HTTPS──▶ server.js (Node 22, built-in http module)
                     ├── GET  /            → public/ (static frontend)
                     ├── GET  /api/health  → {"status":"ok"} for health probes
                     ├── GET  /api/config  → which environment (dev/prod)
                     └── POST /api/plan    → calculator.js + exercisePlans.js
Daily log ──▶ browser localStorage (no database needed)
```

- **No npm dependencies.** The server uses only Node's built-in `http` module. Deployment just copies files, with no `npm install` step that could fail on the cloud.
- **Stateless server.** The server stores no user data. The daily log lives in the browser's `localStorage`, so the app needs no database (and no database cost). The trade-off is that the log doesn't sync between devices. See *Future improvements*.
- **12-factor config.** `PORT` and `ENVIRONMENT` come from environment variables. Terraform sets them as App Settings (Azure), Beanstalk environment properties (AWS) and `env_variables` (GCP), so the same code runs unchanged on all three clouds.

### The math (`app/lib/calculator.js`)

| Step | Formula |
|---|---|
| BMR (Mifflin-St Jeor) | men: `10·kg + 6.25·cm − 5·age + 5`; women: `… − 161` |
| TDEE | BMR × activity factor (1.2 sedentary → 1.9 athlete) |
| Target | cut: TDEE − 500 (≈1 lb/week loss); maintain: TDEE; bulk: TDEE + 300 (lean bulk) |
| Protein | 2.0 g/kg cut, 1.6 g/kg maintain, 1.8 g/kg bulk |
| Fat | 25% of calories |
| Carbs | the remaining calories |

**Safety guardrails:** targets are never set below 1,500 kcal (men) or 1,200 kcal (women); the app warns instead. A cut is flagged if BMI is already underweight. Age must be 18+. The footer says this is general information, not medical advice.

> The assignment asked for height and weight. I added age, sex and activity level because a calorie estimate from height and weight alone would be inaccurate. Every standard BMR formula needs them.

### Workout plans (`app/lib/exercisePlans.js`)

Rather than hand-writing 18 plans (3 goals × 2 levels × 3 day counts), the code combines:
- **a split**: beginners get full-body days; intermediates get push/pull/legs or upper/lower
- **a goal prescription**: cut = 3×10–12, 60 s rest, more cardio; maintain = 3×8–12; bulk = 4×6–10, 2–3 min rest, minimal cardio
- **an equipment swap**: each exercise has a home/no-equipment alternative

### Run locally

```bash
cd app
npm start          # http://localhost:3000
npm test           # 8 unit tests
```

---

## Deploying to Azure (Terraform + Azure CLI)

Follows the class guides `terraform-azure-webapp-guide.md` and `azure-for-students-cli-deploy.md`.

### What Terraform creates (per environment)

| Resource | Name | Purpose |
|---|---|---|
| Resource group | `rg-fittrack-<env>` | container for everything |
| Log Analytics workspace | `law-fittrack-<env>` | log storage, 30-day retention |
| Application Insights | `appi-fittrack-<env>` | request/error monitoring → Log Analytics |
| App Service plan (Linux) | `asp-fittrack-<env>` | **F1 (free) in dev, B1 in prod** |
| Linux Web App | `app-fittrack-<env>-xxxxx` | runs `node server.js`, Node 22 LTS, HTTPS only |
| Storage account | `stfittrack<env>xxxxx` | LRS, TLS 1.2, no public blobs (reserved for future backups) |

Dev and prod use the **same code**. They are separated by **Terraform workspaces** (separate state) and **`.tfvars` files**. A `precondition` on the resource group stops you from applying `prod.tfvars` while in the `dev` workspace.

### Steps

```powershell
# 0. One-time: sign in and point Terraform at your subscription
az login
az account set --subscription "Azure for Students"
$env:ARM_SUBSCRIPTION_ID = (az account show --query id -o tsv)      # PowerShell
# export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)   # bash/zsh

# 1. Set an allowed region in environments/dev.tfvars (and prod.tfvars)
#    Portal → Policy → Assignments → "Allowed resource deployment regions"

# 2. Build the infrastructure (dev)
cd terraform/azure
terraform init
terraform fmt
terraform validate
terraform workspace select -or-create dev
terraform plan -var-file="environments/dev.tfvars" -out="dev.tfplan"
terraform apply "dev.tfplan"

# 3. Ship the code (from the repo root)
cd ../..
.\scripts\deploy-azure.ps1          # Windows
# ./scripts/deploy-azure.sh         # macOS/Linux

# 4. (Optional) Promote to prod: B1, billed hourly!
cd terraform/azure
terraform workspace select -or-create prod
terraform plan -var-file="environments/prod.tfvars" -out="prod.tfplan"
terraform apply "prod.tfplan"
cd ../.. ; .\scripts\deploy-azure.ps1 prod
```

### Tear down (do this after grading so it doesn't use credit)

```powershell
cd terraform/azure
terraform workspace select prod; terraform destroy -var-file="environments/prod.tfvars"
terraform workspace select dev;  terraform destroy -var-file="environments/dev.tfvars"
# If state is lost: az group delete --name rg-fittrack-dev --yes
```

### Deployment status

**Result: partially deployed.** On 12/11/2026 I ran the Azure Terraform from VS Code on my Mac against my Azure for Students subscription. Terraform successfully created these resources in **Canada Central**:

- ✅ Resource group `rg-fittrack-dev`
- ✅ Log Analytics workspace `law-fittrack-dev`
- ✅ Storage account `stfittrackdev03o4f`
- ❌ App Service plan `asp-fittrack-dev`: **blocked by quota**
- ❌ Linux Web App: never created, because it depends on the plan

Because the web app couldn't be created, the code was never uploaded to Azure. The app does run locally (`npm start`, all 8 tests pass), and the Terraform itself is valid: `init`, `validate` and `plan` all succeeded, and the plan showed the expected 7 resources.

#### What happened, step by step

Each problem below came up in order. Each fix got me one step further.

| # | Problem | Cause | What I did |
|---|---|---|---|
| 1 | `az` and `terraform` were "command not found" in VS Code | The tools weren't installed, or VS Code was opened before they were | Installed them with Homebrew and restarted VS Code |
| 2 | `az login` subscription picker said "Invalid selection" | The prompt only accepts the bare number from the list | Pressed Enter to skip it, then used `az account set --subscription ...` |
| 3 | `terraform plan` failed: `403 AuthorizationFailed ... Microsoft.HDInsight/register/action` (and ~40 more) | azurerm tries to register every Azure resource provider, and my account wasn't allowed to | Added `resource_provider_registrations = "none"` to `providers.tf` |
| 4 | `terraform apply` failed: `403 ... resourceGroups/read` | The CLI was using a **university IT subscription (UITS-VDI)**, not my Azure for Students one. My account can see it but has no rights there | Switched to Azure for Students and re-exported `ARM_SUBSCRIPTION_ID` |
| 5 | `Saved plan is stale` | The failed apply changed the state after the plan was saved | Re-ran `terraform plan ... -out` and applied the new plan |
| 6 | App Service plan failed: `401 ... Current Limit (F1 App Service instances): 0` in **North Central US** | No free-tier App Service quota in that region | Tried the paid **B1** tier with `-var="app_service_sku=B1"` |
| 7 | Same error for **B1**: `Current Limit (B1 App Service instances): 0` | No Basic-tier quota either | Changed regions (the class guide suggests this for quota errors) |
| 8 | My region policy allowed **no US regions**. Moved to **Canada Central** and still got `F1 ... Current Limit: 0`, plus two temporary `404` errors | Azure for Students decides which regions each subscription can use. The 404s came from Azure still recreating resources during the region move | Checked quotas directly in the portal |
| 9 | Azure Portal → Quotas → App Service showed **F1 VMs: 0 of 0 in all 51 regions** | The subscription has no App Service quota anywhere | Submitted a quota request for 1 F1 instance in Canada Central. **Azure rejected it automatically** ("Unsuccessful: 1") and said to open a support ticket, which takes days |

#### What I would do next

- **Open a support ticket** for App Service quota. Once it's granted, `terraform plan` + `terraform apply` + `scripts/deploy-azure.sh` should finish the deployment with no code changes.
- **Use a different Azure compute service with its own quota.** Azure Container Apps (consumption plan) or Azure Static Web Apps (free tier) are the most likely options. The app has no dependencies, so it would run on either with small Terraform changes.

#### Cleanup

The resources that were created cost little or nothing, but I'll remove them after grading:
```
cd terraform/azure
terraform destroy -var-file="environments/dev.tfvars"
# or: az group delete --name rg-fittrack-dev --yes
```

---

## AWS and GCP (written, not deployed)

Both versions copy the Azure design (same app, same `ENVIRONMENT` setting, same dev/prod workspace + tfvars pattern, same workspace guard) and use each cloud's closest equivalent of App Service: a managed platform that runs a Node.js zip without containers.

| Concept | Azure | AWS | GCP |
|---|---|---|---|
| Grouping | Resource group | Tags (`default_tags`) | Project (one per env) |
| Compute service | App Service (Linux Web App) | Elastic Beanstalk | App Engine Standard |
| Dev tier | F1 (free) | `t3.micro`, SingleInstance | `F1`, scales to 0 |
| Prod tier | B1 + Always On | `t3.small`, LoadBalanced, max 2 | `F2`, min 1 / max 3 |
| How code is shipped | `az webapp deploy` (script) | `archive_file` → S3 → app version | `archive_file` → GCS → app version |
| Logs / monitoring | Log Analytics + App Insights | CloudWatch Logs + enhanced health | Cloud Logging/Monitoring (built in) |
| Storage | Storage account (LRS) | S3 bucket | Cloud Storage bucket |
| Identity | Managed by App Service | IAM instance profile + service role | Default App Engine service account |
| HTTPS | `https_only = true` | Needs ALB + ACM cert (see notes) | Automatic on `*.appspot.com` |
| Auth for Terraform | `az login` + `ARM_SUBSCRIPTION_ID` | `aws configure` | `gcloud auth application-default login` |

**Design difference:** on AWS and GCP, Terraform also deploys the code: the `archive` provider zips `app/` and uploads it as a new app version. On Azure I used the CLI step the class guide teaches, which keeps infrastructure and code deploys separate.

---

## Known gaps / what might not work

I couldn't run `terraform plan` against AWS or GCP (no deployment required), so these are the places I'd check first:

1. **AWS HTTPS:** a SingleInstance Beanstalk environment serves plain HTTP. Matching Azure's `https_only` needs a load balancer, an ACM certificate and a custom domain, so I left it as a comment.
2. **AWS health check in LoadBalanced mode:** I set `Application Healthcheck URL`. With an Application Load Balancer, the target-group health path may also need `aws:elasticbeanstalk:environment:process:default → HealthCheckPath`.
3. **AWS service role:** brand-new accounts sometimes need the Beanstalk service-linked role created first. I made the service role in Terraform to avoid this.
4. **GCP App Engine is one-per-project and can't be deleted:** `terraform destroy` won't fully remove it, so dev and prod need separate projects. The `project_id` values in the tfvars are placeholders.
5. **GCP traffic split:** `google_app_engine_service_split_traffic` may conflict with the version's own traffic migration on the very first deploy. If so, removing that resource should still work, because the first version gets 100% of traffic by default.
6. **Azure for Students region policy:** each student subscription only allows certain regions, and mine allowed no US regions. Set `location` in `environments/dev.tfvars` to an allowed region (I used `canadacentral`). A region outside the list fails with `RequestDisallowedByAzure`.
7. **Resource provider registration (hit and fixed):** see step 3 in [Deployment status](#deployment-status). Fixed with `resource_provider_registrations = "none"`. If a provider this app needs (e.g. `Microsoft.Web`) were unregistered, the fix would be `az provider register --namespace Microsoft.Web`.
8. **App Service quota (hit, not fixed):** see steps 6–9 in [Deployment status](#deployment-status). This is a subscription limit, not a code problem.
9. **F1 cold starts:** the free Azure tier sleeps when idle, so the first request after a while can take 30+ seconds. This is expected.

---

## Using AI on this project

I built this whole project with Claude (Anthropic) as my AI assistant.

**How I used it:**
1. **Setting the rules.** I pasted in the assignment and gave it the three class guides (Terraform Azure web app guide, Azure for Students CLI deploy guide, GitHub push/PR guide). That way the code followed the course conventions: `<abbr>-<project>-<env>` naming, F1 for dev and B1 for prod, Terraform workspaces + `.tfvars`, and zipping the app with files at the top level.
2. **Describing the app.** I told it what I wanted: a nutrition and exercise tracker where you enter your height and weight, choose cut, maintain or bulk, and get calorie goals and workout plans. It built the Node.js app, a frontend, unit tests, and Terraform for Azure, AWS and GCP. It tested the app before handing it over, by running the tests, calling the API, and taking screenshots of the pages.
3. **GitHub.** I connected my GitHub account and it pushed the files to this repo with the right folder structure, including hidden files like `.gitignore` that I didn't know about at first.
4. **Troubleshooting the deployment.** This took the most time. Every time a command failed, I pasted the error into the chat. It explained what the error meant and gave me the next command to try. It couldn't run Terraform itself, so I ran every Terraform and Azure CLI command on my own computer. Near the end, it looked at the Azure portal in a browser on my computer, checked my App Service quota in all 51 regions, and submitted the quota request (with my OK).

**What I learned:**
- **Errors tell you what's wrong if you read them.** Each one had a specific cause: a missing tool, the wrong subscription, a provider-registration permission, a stale plan, a region policy, a quota. Once I understood each one, the fix was usually one command. The table in [Deployment status](#deployment-status) is the full list.
- **"It works in Terraform" isn't the same as "it deploys."** `terraform plan` succeeded, which proved the code was valid, but `apply` still failed on account limits (permissions and quota) that only the real cloud knows about.
- **Subscriptions and permissions matter.** My school account could see a university IT subscription where I had no rights. Terraform used it by accident until I checked `az account show`.
- **The AI added things I didn't ask for, and explained why.** It added age, sex and activity level because the standard calorie formulas (Mifflin-St Jeor) need them, and a minimum-calorie safety floor. That taught me how the BMR/TDEE math works.
- **Clouds aren't 1:1.** Translating Azure to AWS and GCP showed me that GCP allows only one App Engine app per project, and that AWS needs IAM roles written out that Azure handles automatically.
- **Where AI helped most, and where it didn't.** It was fastest at writing code and explaining errors. It couldn't fix account-level limits like quota. Some things still needed a person: signing in, choosing the right subscription, and running commands on my own machine.

---

## Future improvements

- User accounts + a database (Azure PostgreSQL Flexible Server is already a module option in the class guide) so the daily log syncs across devices
- Food search with nutrition data from an API
- CI/CD with GitHub Actions: run `npm test` + `terraform plan` on every pull request
- Remote Terraform state (Azure Storage backend) so a team can share state
