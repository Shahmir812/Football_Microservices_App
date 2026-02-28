variable "project_id" { default = "football-api-microservices" }
variable "region"     { default = "us-central1" }
variable "zone"       { default = "us-central1-a" }

provider "google" {
  project = var.project_id
  region  = var.region
}

output "redis_ip" {
  value = google_redis_instance.cache.host
}

resource "google_project_service" "apis" {
  for_each = toset(["container.googleapis.com", "redis.googleapis.com", "artifactregistry.googleapis.com"])
  service  = each.key
}

resource "google_artifact_registry_repository" "repo" {
  location      = var.region
  repository_id = "football-repo"
  format        = "DOCKER"
  depends_on    = [google_project_service.apis]
}

resource "google_container_cluster" "primary" {
  name     = "football-cluster"
  location = var.zone
  deletion_protection = false
  initial_node_count = 1
  node_config {
    machine_type = "e2-medium"
  }
}

resource "google_redis_instance" "cache" {
  name           = "football-cache"
  tier           = "BASIC"
  memory_size_gb = 1
  region         = var.region
  authorized_network = "default"
}