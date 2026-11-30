resource "google_compute_health_check" "web_lb" {
  name                = "web-lb"
  project             = var.project_id
  check_interval_sec  = 5
  timeout_sec         = 5
  healthy_threshold   = 2
  unhealthy_threshold = 2

  http_health_check {
    port         = 80
    request_path = "/"
  }
}

resource "google_compute_backend_service" "web" {
  name                  = "web"
  project               = var.project_id
  load_balancing_scheme = "EXTERNAL_MANAGED"
  protocol              = "HTTP"
  port_name             = "http"
  health_checks         = [google_compute_health_check.web_lb.id]

  backend {
    group          = google_compute_region_instance_group_manager.web.instance_group
    balancing_mode = "UTILIZATION"
  }
}

resource "google_compute_url_map" "web" {
  name            = "web"
  project         = var.project_id
  default_service = google_compute_backend_service.web.id
}

resource "google_compute_target_http_proxy" "web" {
  name    = "web"
  project = var.project_id
  url_map = google_compute_url_map.web.id
}

resource "google_compute_global_address" "web" {
  name         = "web"
  project      = var.project_id
  address_type = "EXTERNAL"
  ip_version   = "IPV4"
}

resource "google_compute_global_forwarding_rule" "web" {
  name                  = "web"
  project               = var.project_id
  ip_address            = google_compute_global_address.web.id
  ip_protocol           = "TCP"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  port_range            = "80"
  target                = google_compute_target_http_proxy.web.id
}
