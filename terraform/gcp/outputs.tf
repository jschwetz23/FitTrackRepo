output "app_url" {
  description = "Public URL of the App Engine app."
  value       = "https://${google_app_engine_application.app.default_hostname}"
}

output "version_id" {
  value = google_app_engine_standard_app_version.app.version_id
}

output "source_bucket" {
  value = google_storage_bucket.source.name
}
