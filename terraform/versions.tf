terraform {
  required_version = ">= 1.5"
  required_providers {
    google  = { source = "hashicorp/google", version = "~> 6.0" }
    archive = { source = "hashicorp/archive", version = "~> 2.4" }
  }
  # Le bucket du state est créé à la main (œuf et poule) :
  #   terraform init -backend-config="bucket=<project>-tfstate"
  backend "gcs" {
    prefix = "fitness-capstone"
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}
