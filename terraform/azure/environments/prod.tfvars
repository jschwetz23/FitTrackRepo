# Prod environment - B1 Basic tier (billed hourly against your student credit!)
# Use with: terraform workspace select -or-create prod
#           terraform plan -var-file="environments/prod.tfvars" -out="prod.tfplan"
# Destroy it when you're done grading so it doesn't burn credit.

environment     = "prod"
app_service_sku = "B1"

# Same region rule as dev.tfvars: use one your subscription allows.
location = "centralus"
