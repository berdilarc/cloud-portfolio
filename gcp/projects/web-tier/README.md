# web-tier

A web tier on Compute Engine: a regional managed instance group of small VMs that serve their hostname over HTTP, with autoscaling and autohealing, behind a global external Application Load Balancer. It runs in the `<prefix>-dev-web-0` project of [`2-project-factory`](../../landing-zone/2-project-factory/), on the `dev-default` subnet of the development Shared VPC.

## What it manages

| Resource | Name | Settings |
| --- | --- | --- |
| Instance template | `web-<suffix>` | e2-micro, Debian 13, no external IP, runs as `web-vm`, Shielded VM, OS Login, Secure Tag `firewall/http-server` |
| Health check | `web` | HTTP on port 80, path `/`, every 10 seconds with a 5-second timeout; healthy after 2 successes, unhealthy after 3 failures |
| Regional managed instance group | `web` | VMs spread over the region's zones, named port `http` (80), autohealing with the `web` health check after a 120-second initial delay |
| Autoscaler | `web` | 2 to 3 VMs, 60% target CPU utilization, 90-second initialization period |
| Health check | `web-lb` | HTTP on port 80, path `/`, every 5 seconds with a 5-second timeout; healthy after 2 successes, unhealthy after 2 failures |
| Backend service | `web` | Global external Application Load Balancer (`EXTERNAL_MANAGED`), HTTP to the group's named port `http`, utilization balancing, `web-lb` health check |
| URL map | `web` | Sends every request to the `web` backend service |
| Target HTTP proxy | `web` | Uses the `web` URL map |
| Global static external IP address | `web` | IPv4, Premium Tier |
| Global forwarding rule | `web` | HTTP on port 80 of the `web` address, to the `web` proxy |

The startup script, `startup.sh`, writes the VM's hostname to an index page and serves it with Python's `http.server` on port 80 as the `web` systemd unit, so the VMs need no packages from the internet. See [About startup scripts](https://docs.cloud.google.com/compute/docs/instances/startup-scripts).

The `firewall/http-server` tag lets the health check probes through the `allow-healthchecks` rule of [`2-networking`](../../landing-zone/2-networking/). See [Health checks overview](https://docs.cloud.google.com/load-balancing/docs/health-check-concepts).

The load balancer has its own health check, quicker than the autohealing one, so it stops sending requests to a VM before the group recreates it. See [Set up an application-based health check and autohealing](https://docs.cloud.google.com/compute/docs/instance-groups/autohealing-instances-in-migs). Its requests reach the VMs from `35.191.0.0/16` and `130.211.0.0/22`, which the same `allow-healthchecks` rule allows. See [External Application Load Balancer overview](https://docs.cloud.google.com/load-balancing/docs/https#firewall-rules).

Instance templates can't be changed. A change to the template creates a new one with a new name suffix before the old one is deleted, and the group replaces its VMs with a proactive rolling update: up to 3 extra VMs at a time and none unavailable. A regional group's surge must be 0 or at least its number of zones. See [Automatically apply VM configuration updates in a MIG](https://docs.cloud.google.com/compute/docs/instance-groups/rolling-out-updates-to-managed-instance-groups).

## Prerequisites

- Terraform 1.17.0 or later.
- [`2-project-factory`](../../landing-zone/2-project-factory/) applied: it creates the project, the `web-vm` account, the automation and CI/CD accounts with their roles, the state bucket, and the output files.
- For plans: membership in the `iac_operators` group of `0-org-setup`.

## Configuration

`region` is set in `terraform.tfvars`. `project_id`, `resource_manager_tags`, `service_accounts`, and `subnet_ids` come from the `dev-web-0` tfvars file of `2-project-factory`.

## Running

The state is in the `<prefix>-prod-teams-iac-0-dev-web-0-state` bucket. To plan as `dev-web-0-ro`, download its providers file and the tfvars file as `iac-pf-ro`:

```sh
gcloud storage cp gs://$TF_VAR_prefix-prod-teams-iac-0-outputs/providers/dev-web-0-ro-providers.tf . --impersonate-service-account iac-pf-ro@$TF_VAR_prefix-prod-iac-core-0.iam.gserviceaccount.com
gcloud storage cp gs://$TF_VAR_prefix-prod-teams-iac-0-outputs/tfvars/dev-web-0.auto.tfvars.json . --impersonate-service-account iac-pf-ro@$TF_VAR_prefix-prod-iac-core-0.iam.gserviceaccount.com
terraform init
terraform plan -lock=false
```

Before the first apply there is no state, so plan against an empty local state as described in [CI/CD](../../landing-zone/README.md#cicd).

## CI/CD

Pull requests that change this directory get a plan, and merges to `main` apply it after approval in the `dev-web-0` environment. The caller workflow passes `cicd_project: prod-teams-iac-0`, so the workflow uses the CI/CD accounts and buckets of the automation project. See [CI/CD](../../landing-zone/README.md#cicd).

To destroy the stack, run the [`project-web-tier`](../../../.github/workflows/project-web-tier.yml) workflow by hand on `main` with `destroy` ticked, and approve the apply in the `dev-web-0` environment. The project and its accounts stay, since [`2-project-factory`](../../landing-zone/2-project-factory/) manages them.
