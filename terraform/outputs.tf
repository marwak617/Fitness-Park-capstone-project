output "ingest_function_url" {
  value = google_cloudfunctions2_function.ingest.url
}

output "raw_bucket" {
  value = google_storage_bucket.raw.name
}

output "landing_dataset" {
  value = google_bigquery_dataset.landing.dataset_id
}

output "airflow_uri" {
  value = var.enable_composer ? google_composer_environment.fitness[0].config[0].airflow_uri : "composer désactivé"
}
