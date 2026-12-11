# -----------------------------------------------------------------------------
# outputs.tf - values printed after `terraform apply`. The deploy script
# reads these with `terraform output -raw <name>`.
# -----------------------------------------------------------------------------

output "resource_group_name" {
  description = "Resource group holding this environment."
  value       = azurerm_resource_group.rg.name
}

output "web_app_name" {
  description = "Web app name (used by az webapp deploy)."
  value       = azurerm_linux_web_app.app.name
}

output "web_app_url" {
  description = "Public URL of the app."
  value       = "https://${azurerm_linux_web_app.app.default_hostname}"
}

output "app_service_sku" {
  description = "Plan tier in use (F1 = free)."
  value       = azurerm_service_plan.asp.sku_name
}

output "storage_account_name" {
  value = azurerm_storage_account.st.name
}

output "application_insights_connection_string" {
  description = "App Insights connection string (sensitive: hidden unless requested)."
  value       = azurerm_application_insights.appi.connection_string
  sensitive   = true
}
