resource "google_compute_instance_template" "web" {
  name_prefix             = "web-"
  project                 = var.project_id
  region                  = var.region
  machine_type            = "e2-micro"
  metadata_startup_script = file("${path.module}/startup.sh")
  metadata = {
    enable-oslogin = "TRUE"
  }
  resource_manager_tags = var.resource_manager_tags

  disk {
    source_image = "debian-cloud/debian-13"
    auto_delete  = true
    boot         = true
  }

  network_interface {
    subnetwork = var.subnet_ids["${var.region}/dev-default"]
  }

  service_account {
    email  = var.service_accounts["web-vm"]
    scopes = ["cloud-platform"]
  }

  shielded_instance_config {
    enable_secure_boot          = true
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "google_compute_health_check" "web" {
  name                = "web"
  project             = var.project_id
  check_interval_sec  = 10
  timeout_sec         = 5
  healthy_threshold   = 2
  unhealthy_threshold = 3

  http_health_check {
    port         = 80
    request_path = "/"
  }
}

resource "google_compute_region_instance_group_manager" "web" {
  name               = "web"
  project            = var.project_id
  region             = var.region
  base_instance_name = "web"

  version {
    instance_template = google_compute_instance_template.web.id
  }

  named_port {
    name = "http"
    port = 80
  }

  auto_healing_policies {
    health_check      = google_compute_health_check.web.id
    initial_delay_sec = 120
  }

  # A regional group's surge must be 0 or at least its number of zones.
  update_policy {
    type                  = "PROACTIVE"
    minimal_action        = "REPLACE"
    max_surge_fixed       = 3
    max_unavailable_fixed = 0
  }
}

resource "google_compute_region_autoscaler" "web" {
  name    = "web"
  project = var.project_id
  region  = var.region
  target  = google_compute_region_instance_group_manager.web.id

  autoscaling_policy {
    min_replicas    = 2
    max_replicas    = 3
    cooldown_period = 90

    cpu_utilization {
      target = 0.6
    }
  }
}
