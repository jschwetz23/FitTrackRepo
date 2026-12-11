# GCP dev: free-quota F1 instance, scales to zero when idle (like Azure F1)
environment    = "dev"
project_id     = "fittrack-dev-REPLACE-ME" # your dev GCP project ID
instance_class = "F1"
min_instances  = 0
max_instances  = 1
