# dbt possède les TABLES ; Terraform possède les DATASETS.
resource "google_bigquery_dataset" "dbt" {
  for_each                   = toset(["fitness_curated", "fitness_snapshots", "fitness_marts"])
  dataset_id                 = each.key
  location                   = var.bq_location
  delete_contents_on_destroy = true
  depends_on                 = [google_project_service.apis]
}

resource "google_service_account" "composer" {
  account_id   = "fitness-composer-sa"
  display_name = "Fitness Composer"
  depends_on   = [google_project_service.apis]
}

resource "google_bigquery_dataset_iam_member" "composer_dbt" {
  for_each   = google_bigquery_dataset.dbt
  dataset_id = each.value.dataset_id
  role       = "roles/bigquery.dataEditor"
  member     = "serviceAccount:${google_service_account.composer.email}"
}

resource "google_bigquery_dataset_iam_member" "composer_reads_landing" {
  dataset_id = google_bigquery_dataset.landing.dataset_id
  role       = "roles/bigquery.dataViewer"
  member     = "serviceAccount:${google_service_account.composer.email}"
}

resource "google_project_iam_member" "composer_roles" {
  for_each = toset(["roles/bigquery.jobUser", "roles/composer.worker"])
  project  = var.project_id
  role     = each.key
  member   = "serviceAccount:${google_service_account.composer.email}"
}

# Composer prouve son identité avec un ID token : la fonction reste privée
resource "google_cloud_run_service_iam_member" "composer_invoker" {
  location = google_cloudfunctions2_function.ingest.location
  service  = google_cloudfunctions2_function.ingest.name
  role     = "roles/run.invoker"
  member   = "serviceAccount:${google_service_account.composer.email}"
}

resource "google_composer_environment" "fitness" {
  count  = var.enable_composer ? 1 : 0
  name   = "fitness-composer"
  region = var.region

  config {
    environment_size = "ENVIRONMENT_SIZE_SMALL"
    software_config {
      image_version = var.composer_image_version
      env_variables = {
        CAPSTONE_PROJECT_ID = var.project_id
        BQ_LOCATION         = var.bq_location
        INGEST_FUNCTION_URL = google_cloudfunctions2_function.ingest.url
      }
    }
    node_config {
      service_account = google_service_account.composer.email
    }
  }

  depends_on = [google_project_iam_member.composer_roles]
}

locals {
  composer_bucket = var.enable_composer ? element(split("/", google_composer_environment.fitness[0].config[0].dag_gcs_prefix), 2) : ""
  dbt_files = var.enable_composer ? toset([
    for f in fileset("${path.module}/../transformation/dbt", "**") : f
    if !startswith(f, "target/") && !startswith(f, "logs/") && !startswith(f, "dbt_packages/")
  ]) : toset([])
}

resource "google_storage_bucket_object" "dag" {
  count  = var.enable_composer ? 1 : 0
  name   = "dags/fitness_pipeline_dag.py"
  bucket = local.composer_bucket
  source = "${path.module}/../transformation/dags/fitness_pipeline_dag.py"
}

resource "google_storage_bucket_object" "dbt" {
  for_each = local.dbt_files
  name     = "data/dbt/${each.value}"
  bucket   = local.composer_bucket
  source   = "${path.module}/../transformation/dbt/${each.value}"
}
