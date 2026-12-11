# FitTrack: Nutrition & Exercise Planner (Multi-Cloud Terraform)

**Final Project: Cloud Application and Multi-Cloud Terraform**

FitTrack is a web app. You enter your height, weight, age, sex, activity level and goal (**cut**, **maintain**, or **bulk**). It then gives you:

- a **daily calorie target** (Mifflin-St Jeor BMR × activity level, ±goal adjustment)
- a **macro split** (protein / carbs / fat in grams)
- a **weekly workout plan** based on your goal, experience level, training days (3–5) and equipment (gym or home)
- a **daily log** for weight, calories eaten and workouts, with a weight-trend chart and a comparison against your calorie target

The app is deployed to **Microsoft Azure** with Terraform. There is also Terraform (written, not deployed) for **AWS** and **Google Cloud**.

| Deliverable | Location |
|---|---|
| App source code | [`app/`](app/) |
| Terraform: Azure (deployed) | [`terraform/azure/`](terraform/azure/) |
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

<!-- ✏️ JACK: update this after you deploy. Example:
Deployed dev to https://app-fittrack-dev-xxxxx.azurewebsites.net on 12/11/2026 (region: eastus2).
Or, if Azure for Students wouldn't cooperate, describe what happened and the exact error. -->
_To be filled in after deployment._

---

## AWS and GCP (written, not deployed)

Both versions copy the Azure design (same app, same `ENVIRONMENT` setting, same dev/prod workspace + tfvars pattern, same workspace guard) and use each cloud's closest equivalent of App Service: a managed platform that runs a Node.js zip without containers.

| Concept | Azure (deployed) | AWS | GCP |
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
6. **Azure for Students region policy:** `centralus` in the tfvars is a placeholder. A region outside your allowed list fails with `RequestDisallowedByAzure`.
7. **Azure for Students can't register resource providers (hit this one, and fixed it):** the first `terraform plan` failed with `403 AuthorizationFailed ... Microsoft.HDInsight/register/action` (and ~40 more). The azurerm provider tries to register every Azure service it supports, and the student subscription isn't allowed to. Fix: `resource_provider_registrations = "none"` in `providers.tf`. If a resource's own provider (e.g. `Microsoft.Web`) were unregistered, the fix would be `az provider register --namespace Microsoft.Web`.
8. **F1 cold starts:** the free Azure tier sleeps when idle, so the first request after a while can take 30+ seconds. This is expected.

---

## Using AI on this project

<!-- ✏️ JACK: rewrite this section in your own words. Your instructor said this part matters most. -->

I built this project with Claude (Anthropic) as a coding assistant. My process:

1. I gave it the assignment prompt and the three class guides (Terraform Azure web app guide, Azure for Students CLI deploy guide, GitHub push/PR guide) so the code would follow the course's conventions: naming (`<abbr>-<project>-<env>`), F1/B1 tiers, workspaces + tfvars, and zip-at-top-level deploys.
2. I described the app I wanted: a nutrition and exercise tracker that takes height, weight and a cut/maintain/bulk goal and returns calorie goals and exercise plans.
3. The AI wrote the app, unit tests, and Terraform for all three clouds, and tested the app (unit tests, API calls, screenshots of the UI).

**What I learned / observations:**
- The AI added inputs I hadn't asked for (age, sex, activity) and explained why. That taught me how BMR formulas work.
- It couldn't run Terraform in its own environment, so I ran `terraform validate`/`plan` myself. That's where real errors showed up. _(note any errors you hit and how you fixed them)_
- Translating Azure to AWS and GCP showed me the clouds aren't 1:1. For example, GCP allows only one App Engine app per project, and AWS needs explicit IAM roles that Azure handles for you.

---

## Future improvements

- User accounts + a database (Azure PostgreSQL Flexible Server is already a module option in the class guide) so the daily log syncs across devices
- Food search with nutrition data from an API
- CI/CD with GitHub Actions: run `npm test` + `terraform plan` on every pull request
- Remote Terraform state (Azure Storage backend) so a team can share state
