variable "project_id" {
  type = string
}

variable "region" {
  type    = string
  default = "europe-west1"
}

variable "bq_location" {
  type    = string
  default = "EU"
}

variable "enable_composer" {
  type        = bool
  default     = false
  description = "Composer coûte cher : false pour développer, true une fois pour la démo."
}

variable "composer_image_version" {
  type        = string
  default     = "composer-3-airflow-2"
  description = "Alias d'image Composer 3 ; à remplacer par une version exacte si l'alias est refusé."
}
