# -----------------------------------------------------------------------------
# main.tf - FitTrack on Google App Engine Standard (written, NOT deployed)
#
# Why App Engine Standard? Like Azure App Service, it runs Node.js code from
# a zip with no servers or containers to manage, it has a free tier (F1
# instances), and it scales to zero when nobody is using the app.
# (Cloud Run would be the other option, but it needs a Docker image.)
#
# Azure -> GCP mapping used here:
#   Subscription + resource group -> GCP project (everything lives in a project)
#   App Service plan (F1/B1)      -> instance_class (F1/F2) + scaling limits
#   Linux Web App                 -> App Engine application + "default" service
#   Log Analytics / App Insights  -> Cloud Logging + Cloud Monitoring (automatic)
#   Storage account               -> Cloud Storage bucket (holds the code zip)
#   az webapp deploy              -> google_app_engine_standard_app_version
#
# IMPORTANT DIFFERENCES I found:
#   * A project can only ever have ONE App Engine application, and its region
#     can never be changed. So dev and prod must be separate GCP projects
#     (project_id in each .tfvars), not just separate resource groups.
#   * `terraform destroy` can't delete the App Engine application itself;
#     you'd have to shut down the whole project to remove it completely.
#
# Commands (if this were deployed):
#   gcloud auth application-default login
#   terraform init
#   terraform workspace select -or-create dev
#   terraform plan  -var-file="environments/dev.tfvars" -out="dev.tfplan"
#   terraform apply "dev.tfplan"
# -----------------------------------------------------------------------------

locals {
  name_base = "${var.project}-${var.environment}"
  labels = {
    project     = var.project
    environment = var.environment
    managed_by  = "terraform"
  }
}

# Same guard as the Azure version: workspace must match environment.
resource "terraform_data" "workspace_guard" {
  lifecycle {
    precondition {
      condition     = terraform.workspace == var.environment
      error_message = "Workspace and environment do not match: workspace '${terraform.workspace}', environment '${var.environment}'."
    }
  }
}

resource "random_string" "suffix" {
  length  = 5
  upper   = false
  special = false
}

# ---------------------------------------------------------------------------
# 1. Turn on the APIs this needs (new GCP projects start with most APIs off;
#    this is like Azure's `az provider register`).
#    App Engine Standard uses Cloud Build behind the scenes to run
#    `npm install` on the uploaded code.
# ---------------------------------------------------------------------------
resource "google_project_service" "apis" {
  for_each = toset([
    "appengine.googleapis.com",
    "cloudbuild.googleapis.com",
    "storage.googleapis.com",
  ])
  service            = each.value
  disable_on_destroy = false
}

# ---------------------------------------------------------------------------
# 2. The App Engine application (one per project, region is permanent).
# ---------------------------------------------------------------------------
resource "google_app_engine_application" "app" {
  location_id = var.app_engine_location
  depends_on  = [google_project_service.apis, terraform_data.workspace_guard]
}

# ---------------------------------------------------------------------------
# 3. Upload the code. archive_file zips ../../app (files at the top level).
#    Object name includes the hash, so a code change = a new upload.
# ---------------------------------------------------------------------------
data "archive_file" "app" {
  type        = "zip"
  source_dir  = "${path.module}/../../app"
  output_path = "${path.module}/build/app-${var.environment}.zip"
  excludes    = ["test", "node_modules"]
}

resource "google_storage_bucket" "source" {
  name                        = "${local.name_base}-source-${random_string.suffix.result}" # globally unique
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = true
  labels                      = local.labels

  # Delete old code zips after 30 days to keep storage cost at ~$0.
  lifecycle_rule {
    condition { age = 30 }
    action { type = "Delete" }
  }

  depends_on = [google_project_service.apis]
}

resource "google_storage_bucket_object" "app" {
  name   = "app-${data.archive_file.app.output_md5}.zip"
  bucket = google_storage_bucket.source.name
  source = data.archive_file.app.output_path
}

# ---------------------------------------------------------------------------
# 4. The app version that actually runs. The first service in a project
#    must be named "default". App Engine sets PORT=8080 automatically, and
#    server.js already reads process.env.PORT.
# ---------------------------------------------------------------------------
resource "google_app_engine_standard_app_version" "app" {
  service    = "default"
  version_id = "v-${substr(data.archive_file.app.output_md5, 0, 8)}"
  runtime    = "nodejs22"

  entrypoint {
    shell = "node server.js"
  }

  deployment {
    zip {
      source_url = "https://storage.googleapis.com/${google_storage_bucket.source.name}/${google_storage_bucket_object.app.name}"
    }
  }

  # Same ENVIRONMENT variable as Azure app_settings / Beanstalk env vars.
  env_variables = {
    ENVIRONMENT = var.environment
  }

  instance_class = var.instance_class

  automatic_scaling {
    standard_scheduler_settings {
      min_instances = var.min_instances
      max_instances = var.max_instances
    }
  }

  # The "default" service can't be deleted, so on destroy Terraform just
  # stops tracking it instead of failing.
  noop_on_destroy           = true
  delete_service_on_destroy = false

  depends_on = [google_app_engine_application.app]
}

# Route 100% of traffic to the version we just deployed.
resource "google_app_engine_service_split_traffic" "app" {
  service         = google_app_engine_standard_app_version.app.service
  migrate_traffic = false

  split {
    shard_by = "IP"
    allocations = {
      (google_app_engine_standard_app_version.app.version_id) = 1
    }
  }
}

# App Engine serves HTTPS on *.appspot.com automatically. To force HTTPS
# like Azure's https_only, you'd add a handler with `secure = "SECURE_ALWAYS"`
# to the app version above.
