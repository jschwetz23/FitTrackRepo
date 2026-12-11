# -----------------------------------------------------------------------------
# main.tf - FitTrack on AWS Elastic Beanstalk (written, NOT deployed)
#
# Why Elastic Beanstalk? It's AWS's closest match to Azure App Service:
# you hand it a zip of Node.js code and it runs it on managed servers. I
# don't have to write a Dockerfile or set up EC2 by hand.
#
# Azure -> AWS mapping used here:
#   Resource group            -> tags (AWS has no resource groups in the same sense)
#   App Service plan (F1/B1)  -> EC2 instance type (t3.micro / t3.small)
#   Linux Web App             -> Elastic Beanstalk application + environment
#   Log Analytics / App Ins.  -> CloudWatch Logs + Beanstalk "enhanced health"
#   Storage account           -> S3 bucket (here it also holds the code zip)
#   az webapp deploy          -> aws_elastic_beanstalk_application_version
#   Managed identity / RBAC   -> IAM roles + instance profile
#
# Commands (if this were deployed):
#   terraform init
#   terraform workspace select -or-create dev
#   terraform plan  -var-file="environments/dev.tfvars" -out="dev.tfplan"
#   terraform apply "dev.tfplan"
# -----------------------------------------------------------------------------

locals {
  name_base = "${var.project}-${var.environment}"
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
# 1. Package the code. archive_file zips ../../app so the files sit at the
#    top level of the zip, where Beanstalk expects package.json.
#    Beanstalk's Node platform runs `npm start` -> `node server.js` and sets
#    PORT=8080 behind an nginx proxy. server.js already reads PORT.
# ---------------------------------------------------------------------------
data "archive_file" "app" {
  type        = "zip"
  source_dir  = "${path.module}/../../app"
  output_path = "${path.module}/build/app-${var.environment}.zip"
  excludes    = ["test", "node_modules"]
}

# S3 bucket that holds each version of the app zip (bucket names are global).
resource "aws_s3_bucket" "artifacts" {
  bucket        = "${local.name_base}-artifacts-${random_string.suffix.result}"
  force_destroy = true # allow `terraform destroy` to delete it even with zips inside
}

resource "aws_s3_bucket_public_access_block" "artifacts" {
  bucket                  = aws_s3_bucket.artifacts.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Object key includes the zip's hash, so any code change uploads a new
# version and Beanstalk redeploys it.
resource "aws_s3_object" "app" {
  bucket = aws_s3_bucket.artifacts.id
  key    = "app-${data.archive_file.app.output_md5}.zip"
  source = data.archive_file.app.output_path
  etag   = data.archive_file.app.output_md5
}

# ---------------------------------------------------------------------------
# 2. IAM. Beanstalk needs two roles:
#    - an instance role/profile the EC2 servers run as (to write logs, etc.)
#    - a service role Beanstalk itself uses to manage health and updates
# ---------------------------------------------------------------------------
resource "aws_iam_role" "ec2" {
  name = "${local.name_base}-eb-ec2-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ec2_web_tier" {
  role       = aws_iam_role.ec2.name
  policy_arn = "arn:aws:iam::aws:policy/AWSElasticBeanstalkWebTier"
}

resource "aws_iam_instance_profile" "ec2" {
  name = "${local.name_base}-eb-ec2-profile"
  role = aws_iam_role.ec2.name
}

resource "aws_iam_role" "service" {
  name = "${local.name_base}-eb-service-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "elasticbeanstalk.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "service_health" {
  role       = aws_iam_role.service.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSElasticBeanstalkEnhancedHealth"
}

resource "aws_iam_role_policy_attachment" "service_updates" {
  role       = aws_iam_role.service.name
  policy_arn = "arn:aws:iam::aws:policy/AWSElasticBeanstalkManagedUpdatesCustomerRolePolicy"
}

# ---------------------------------------------------------------------------
# 3. Elastic Beanstalk application, version, and environment
# ---------------------------------------------------------------------------

# Look up the newest "Node.js 22 on Amazon Linux 2023" platform instead of
# hard-coding a version string that AWS retires over time.
data "aws_elastic_beanstalk_solution_stack" "node22" {
  most_recent = true
  name_regex  = "^64bit Amazon Linux 2023 (.*) running Node.js 22$"
}

resource "aws_elastic_beanstalk_application" "app" {
  name        = local.name_base
  description = "FitTrack calorie + workout planner (${var.environment})"
}

resource "aws_elastic_beanstalk_application_version" "app" {
  name        = "v-${data.archive_file.app.output_md5}"
  application = aws_elastic_beanstalk_application.app.name
  bucket      = aws_s3_bucket.artifacts.id
  key         = aws_s3_object.app.key
}

resource "aws_elastic_beanstalk_environment" "env" {
  name                = "${local.name_base}-env"
  application         = aws_elastic_beanstalk_application.app.name
  solution_stack_name = data.aws_elastic_beanstalk_solution_stack.node22.name
  version_label       = aws_elastic_beanstalk_application_version.app.name
  tier                = "WebServer"

  depends_on = [terraform_data.workspace_guard]

  # --- Compute ---
  setting {
    namespace = "aws:autoscaling:launchconfiguration"
    name      = "IamInstanceProfile"
    value     = aws_iam_instance_profile.ec2.name
  }
  setting {
    namespace = "aws:ec2:instances"
    name      = "InstanceTypes"
    value     = var.instance_type
  }
  setting {
    namespace = "aws:elasticbeanstalk:environment"
    name      = "EnvironmentType"
    value     = var.environment_type
  }
  setting {
    namespace = "aws:elasticbeanstalk:environment"
    name      = "ServiceRole"
    value     = aws_iam_role.service.name
  }
  setting {
    namespace = "aws:autoscaling:asg"
    name      = "MaxSize"
    value     = var.environment_type == "LoadBalanced" ? tostring(var.max_instances) : "1"
  }

  # --- App settings (same ENVIRONMENT variable as Azure app_settings) ---
  setting {
    namespace = "aws:elasticbeanstalk:application:environment"
    name      = "ENVIRONMENT"
    value     = var.environment
  }

  # --- Health check: use the app's /api/health endpoint ---
  setting {
    namespace = "aws:elasticbeanstalk:application"
    name      = "Application Healthcheck URL"
    value     = "/api/health"
  }
  setting {
    namespace = "aws:elasticbeanstalk:healthreporting:system"
    name      = "SystemType"
    value     = "enhanced"
  }

  # --- Logging: stream to CloudWatch (like Log Analytics on Azure) ---
  setting {
    namespace = "aws:elasticbeanstalk:cloudwatch:logs"
    name      = "StreamLogs"
    value     = "true"
  }
  setting {
    namespace = "aws:elasticbeanstalk:cloudwatch:logs"
    name      = "RetentionInDays"
    value     = tostring(var.log_retention_days)
  }
  setting {
    namespace = "aws:elasticbeanstalk:cloudwatch:logs"
    name      = "DeleteOnTerminate"
    value     = "true"
  }
}

# Note on HTTPS: a SingleInstance environment serves plain HTTP on the
# *.elasticbeanstalk.com URL. To match Azure's https_only = true, prod would
# need LoadBalanced + an ACM certificate + an HTTPS listener on the ALB
# (aws:elbv2:listener:443 settings). I left that out because it needs a custom
# domain to issue the certificate.
