# ---------- stockage ----------
resource "google_storage_bucket" "raw" {
  name                        = "${var.project_id}-fitness-landing-raw"
  location                    = var.region
  uniform_bucket_level_access = true
  force_destroy               = true
  depends_on                  = [google_project_service.apis]
}

resource "google_storage_bucket" "fn_source" {
  name                        = "${var.project_id}-fitness-fn-source"
  location                    = var.region
  uniform_bucket_level_access = true
  force_destroy               = true
  depends_on                  = [google_project_service.apis]
}

# ---------- BigQuery : landing + monitoring ----------
resource "google_bigquery_dataset" "landing" {
  dataset_id                 = "fitness_landing"
  location                   = var.bq_location
  delete_contents_on_destroy = true
  depends_on                 = [google_project_service.apis]
}

resource "google_bigquery_dataset" "monitoring" {
  dataset_id                 = "monitoring"
  location                   = var.bq_location
  delete_contents_on_destroy = true
  depends_on                 = [google_project_service.apis]
}

resource "google_bigquery_table" "landing" {
  for_each            = local.tables
  dataset_id          = google_bigquery_dataset.landing.dataset_id
  table_id            = each.key
  deletion_protection = false

  time_partitioning {
    type  = "DAY"
    field = "loaded_at"
  }

  schema = jsonencode(concat(
    [for c in each.value.columns : { name = c, type = "STRING", mode = "NULLABLE" }],
    local.extra_columns
  ))
}

resource "google_bigquery_table" "file_log" {
  dataset_id          = google_bigquery_dataset.monitoring.dataset_id
  table_id            = "file_log"
  deletion_protection = false
  schema = jsonencode([
    { name = "file_hash", type = "STRING", mode = "NULLABLE" },
    { name = "file_name", type = "STRING", mode = "NULLABLE" },
    { name = "club_code", type = "STRING", mode = "NULLABLE" },
    { name = "table_name", type = "STRING", mode = "NULLABLE" },
    { name = "status", type = "STRING", mode = "NULLABLE" },
    { name = "message", type = "STRING", mode = "NULLABLE" },
    { name = "rows_loaded", type = "INTEGER", mode = "NULLABLE" },
    { name = "processed_at", type = "TIMESTAMP", mode = "NULLABLE" },
  ])
}

# ---------- identité de la fonction (le strict nécessaire) ----------
resource "google_service_account" "ingest" {
  account_id   = "ingest-fitness-sa"
  display_name = "Fitness ingest function"
  depends_on   = [google_project_service.apis]
}

resource "google_storage_bucket_iam_member" "ingest_reads_raw" {
  bucket = google_storage_bucket.raw.name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${google_service_account.ingest.email}"
}

resource "google_bigquery_dataset_iam_member" "ingest_landing" {
  dataset_id = google_bigquery_dataset.landing.dataset_id
  role       = "roles/bigquery.dataEditor"
  member     = "serviceAccount:${google_service_account.ingest.email}"
}

resource "google_bigquery_dataset_iam_member" "ingest_monitoring" {
  dataset_id = google_bigquery_dataset.monitoring.dataset_id
  role       = "roles/bigquery.dataEditor"
  member     = "serviceAccount:${google_service_account.ingest.email}"
}

resource "google_project_iam_member" "ingest_jobs" {
  project = var.project_id
  role    = "roles/bigquery.jobUser"
  member  = "serviceAccount:${google_service_account.ingest.email}"
}

# ---------- code de la fonction ----------
data "archive_file" "ingest" {
  type        = "zip"
  output_path = "${path.module}/build/ingest.zip"

  source {
    content  = file("${path.module}/../ingest/main.py")
    filename = "main.py"
  }
  source {
    content  = file("${path.module}/../ingest/file_detect.py")
    filename = "file_detect.py"
  }
  source {
    content  = file("${path.module}/../ingest/requirements.txt")
    filename = "requirements.txt"
  }
  source {
    content  = file("${path.module}/../config/tables.yaml")
    filename = "tables.yaml"
  }
}

resource "google_storage_bucket_object" "ingest_zip" {
  name   = "ingest-${data.archive_file.ingest.output_md5}.zip"
  bucket = google_storage_bucket.fn_source.name
  source = data.archive_file.ingest.output_path
}

resource "google_cloudfunctions2_function" "ingest" {
  name     = "ingest-fitness-files"
  location = var.region

  build_config {
    runtime     = "python312"
    entry_point = "ingest"
    source {
      storage_source {
        bucket = google_storage_bucket.fn_source.name
        object = google_storage_bucket_object.ingest_zip.name
      }
    }
  }

  service_config {
    available_memory      = "1024M"
    timeout_seconds       = 900
    max_instance_count    = 1
    service_account_email = google_service_account.ingest.email
    environment_variables = {
      PROJECT_ID         = var.project_id
      RAW_BUCKET         = google_storage_bucket.raw.name
      LANDING_DATASET    = google_bigquery_dataset.landing.dataset_id
      MONITORING_DATASET = google_bigquery_dataset.monitoring.dataset_id
    }
  }

  depends_on = [google_project_iam_member.build_sa, google_bigquery_table.landing, google_bigquery_table.file_log]
}
