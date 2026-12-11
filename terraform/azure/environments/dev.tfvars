# Dev environment - free tier
# Use with: terraform workspace select -or-create dev
#           terraform plan -var-file="environments/dev.tfvars" -out="dev.tfplan"

environment     = "dev"
app_service_sku = "F1"

# IMPORTANT: replace with a region YOUR Azure for Students subscription allows.
# Portal -> Policy -> Assignments -> "Allowed resource deployment regions".
# A disallowed region fails with RequestDisallowedByAzure.
location = "centralus"
