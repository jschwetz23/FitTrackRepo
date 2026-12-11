# GCP prod: bigger F2 instance, 1 always warm (like Azure B1 + Always On)
environment    = "prod"
project_id     = "fittrack-prod-REPLACE-ME" # a SEPARATE project (one App Engine app per project)
instance_class = "F2"
min_instances  = 1
max_instances  = 3
