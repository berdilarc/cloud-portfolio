# gke-app

A GKE Autopilot cluster for containerized apps. It runs in the `<prefix>-dev-gke-0` project of [`2-project-factory`](../../landing-zone/2-project-factory/), on the `dev-default` subnet of the development Shared VPC.

## What it manages

| Resource | Name | Settings |
| --- | --- | --- |
| GKE cluster | `apps` | Autopilot, regional; private nodes that run as `gke-node`; Pods and Services in the subnet's `pods` and `services` secondary ranges; nodes tagged `firewall/http-server`; control plane reachable only through the DNS-based endpoint; deletion protection off |

In Autopilot, GKE creates and manages the nodes for the Pods that run on the cluster. See [Autopilot overview](https://docs.cloud.google.com/kubernetes-engine/docs/concepts/autopilot-overview).

The nodes have internal IP addresses only. They reach Google APIs, such as Artifact Registry, through Private Google Access on `dev-default`, and the internet through the Cloud NAT of [`2-networking`](../../landing-zone/2-networking/).

The IP-based control plane endpoints are disabled. Clients connect through the DNS-based endpoint, which checks the `container.clusters.connect` IAM permission on every request, so no authorized networks list is needed. Kubernetes Engine Cluster Viewer and Kubernetes Engine Developer include the permission. `gcloud container clusters get-credentials` uses the DNS-based endpoint when the IP-based endpoints are disabled. See [About network isolation](https://docs.cloud.google.com/kubernetes-engine/docs/concepts/network-isolation).

GKE binds the `firewall/http-server` Secure Tag of [`0-org-setup`](../../landing-zone/0-org-setup/) to every node, so the `allow-healthchecks` rule of [`2-networking`](../../landing-zone/2-networking/) admits load balancer health checks and traffic to the Pods. In Autopilot, a change to the tags applies to the existing nodes too. See [Selectively enforce firewall policies in GKE](https://docs.cloud.google.com/kubernetes-engine/docs/how-to/tags-firewall-policies).

## Prerequisites

- Terraform 1.17.0 or later.
- [`2-project-factory`](../../landing-zone/2-project-factory/) applied: it creates the project, the `gke-node` account, the Shared VPC roles and tag roles of the project's GKE service agent, the automation and CI/CD accounts with their roles, the state bucket, and the output files. See [Configure clusters with Shared VPC](https://docs.cloud.google.com/kubernetes-engine/docs/how-to/cluster-shared-vpc).
- For plans: membership in the `iac_operators` group of `0-org-setup`.

## Configuration

`region` is set in `terraform.tfvars`. `network_id`, `project_id`, `resource_manager_tags`, `service_accounts`, and `subnet_ids` come from the `dev-gke-0` tfvars file of `2-project-factory`.

## Running

The state is in the `<prefix>-prod-teams-iac-0-dev-gke-0-state` bucket. To plan as `dev-gke-0-ro`, download its providers file and the tfvars file as `iac-pf-ro`:

```sh
gcloud storage cp gs://$TF_VAR_prefix-prod-teams-iac-0-outputs/providers/dev-gke-0-ro-providers.tf . --impersonate-service-account iac-pf-ro@$TF_VAR_prefix-prod-iac-core-0.iam.gserviceaccount.com
gcloud storage cp gs://$TF_VAR_prefix-prod-teams-iac-0-outputs/tfvars/dev-gke-0.auto.tfvars.json . --impersonate-service-account iac-pf-ro@$TF_VAR_prefix-prod-iac-core-0.iam.gserviceaccount.com
terraform init
terraform plan -lock=false
```

Before the first apply there is no state, so plan against an empty local state as described in [CI/CD](../../landing-zone/README.md#cicd).

## CI/CD

Pull requests that change this directory get a plan, and merges to `main` apply it after approval in the `dev-gke-0` environment. The caller workflow passes `cicd_project: prod-teams-iac-0`, so the workflow uses the CI/CD accounts and buckets of the automation project. See [CI/CD](../../landing-zone/README.md#cicd).

To destroy the stack, run the [`project-gke-app`](../../../.github/workflows/project-gke-app.yml) workflow by hand on `main` with `destroy` ticked, and approve the apply in the `dev-gke-0` environment. Undeploy the apps on the cluster first with [`app-hello-undeploy`](../../../apps/hello/README.md#undeployment): the GKE Gateway controller, not Terraform, owns their load balancers. The project and its accounts stay, since [`2-project-factory`](../../landing-zone/2-project-factory/) manages them.
