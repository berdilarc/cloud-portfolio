# 2-project-factory

The project factory stage. It manages the team folders under the Teams folder, the workload projects in them, and the automation and monitoring projects that serve them.

## What it manages

### Folders

Each team gets a folder under Teams, with a Development and a Production folder inside it.

| Folder | Key |
| --- | --- |
| Teams/Platform | `platform` |
| Teams/Platform/Development | `platform/dev` |
| Teams/Platform/Production | `platform/prod` |

### Projects

Project IDs are built from `prefix` as described in [ADR 0001](../../../docs/decisions/0001-name-resources-with-prefix-environment-purpose-counter.md). Each project's display name equals its project ID.

| Project | Folder | APIs | Shared VPC host | Subnets | Purpose |
| --- | --- | --- | --- | --- | --- |
| `<prefix>-dev-gke-0` | Teams/Platform/Development | Artifact Registry, Compute Engine, Kubernetes Engine, IAM, Cloud Logging | `<prefix>-dev-net-spoke-0` | `us-east1/dev-default` | GKE app |
| `<prefix>-dev-web-0` | Teams/Platform/Development | Compute Engine, IAM | `<prefix>-dev-net-spoke-0` | `us-east1/dev-default` | Web tier |

Each entry of `local.projects` in `locals.tf` is one workload project. Adding an entry also creates the project's workload accounts, its Shared VPC attachment and subnet grants, its tag grants, its group roles, its automation accounts with their roles, its state bucket, its output files, its CI/CD accounts, and its membership in the metrics scope.

Each key of a project's `service_accounts` is a workload account: a service account in the project that its workloads, such as VMs, run as. Each workload gets its own account. This stage, not the workload's own Terraform, grants the accounts their roles: the `roles` of each account lists its roles on its project, and its `repository_roles` its roles on the project's `containers` repository.

| Project | Workload account | Used by | Roles |
| --- | --- | --- | --- |
| `<prefix>-dev-gke-0` | `gke-node` | GKE nodes | Kubernetes Engine Default Node Service Account (`roles/container.defaultNodeServiceAccount`); Artifact Registry Reader (`roles/artifactregistry.reader`) on `containers` |
| `<prefix>-dev-web-0` | `web-vm` | Web tier VMs | None |

Kubernetes Engine Default Node Service Account holds the permissions that GKE nodes need to write logs and metrics. See [Service accounts in GKE](https://docs.cloud.google.com/kubernetes-engine/docs/how-to/service-accounts). The nodes pull images as the account they run as, so `gke-node` also reads the project's repository. See [Integrate with GKE](https://docs.cloud.google.com/artifact-registry/docs/integrate-gke).

The projects are linked to `billing_account`. The `compute.skipDefaultNetworkCreation` organization policy of `0-org-setup` stops the default network. Removing an API from a project's list stops Terraform from managing it but leaves it enabled. A newly enabled API can take a while to work everywhere and to create its service agents, so Terraform waits two minutes after enabling the APIs of any project of this stage, the automation and monitoring projects included, before it creates the resources that use them.

### Container repositories

A project whose `enable_container_repository` is `true` in `local.projects` gets a Docker repository in Artifact Registry, named `containers`, in `region`. Its images are addressed as `<region>-docker.pkg.dev/<project-id>/containers/<image>`. Tags are immutable: a pushed tag can't be moved to another image or deleted, so each image is pushed under a new tag. See [Create standard repositories](https://docs.cloud.google.com/artifact-registry/docs/repositories/create-repos).

| Project | Repository |
| --- | --- |
| `<prefix>-dev-gke-0` | `containers` |

### Shared VPC

Each workload project is attached as a service project to one host project of [`2-networking`](../2-networking/). On each of its subnets, its Google APIs service agent (`<project_number>@cloudservices.gserviceaccount.com`) and its read-write automation account get Compute Network User: managed instance groups create their VMs as the service agent, and the automation account creates instance templates and VMs there. See [Provision Shared VPC](https://docs.cloud.google.com/vpc/docs/provisioning-shared-vpc).

In projects with the Kubernetes Engine API, the GKE service agent (`service-<project_number>@container-engine-robot.iam.gserviceaccount.com`) also gets Compute Network User on each of the project's subnets and Host Service Agent User (`roles/container.hostServiceAgentUser`) on the host project: GKE clusters in the project use the host project's network as this agent. See [Set up clusters with Shared VPC](https://docs.cloud.google.com/kubernetes-engine/docs/how-to/cluster-shared-vpc).

### Tags

Each project's `tag_values` in `local.projects` lists the Secure Tag values of [`0-org-setup`](../0-org-setup/#tags) that its VMs can carry. On each value, the project's read-write automation account and its Google APIs service agent get Tag User (`roles/resourcemanager.tagUser`). A managed instance group that tags its VMs needs the role for both: it checks the caller first and then the service agent, which creates the VMs. See [Create and manage tags](https://docs.cloud.google.com/resource-manager/docs/tags/tags-creating-and-managing).

In projects with the Kubernetes Engine API, the GKE service agent also gets Tag User and Tag Hold Administrator (`roles/resourcemanager.tagHoldAdmin`) on each value: GKE binds the tags to the nodes that it creates as this agent and holds each value so that it can't be deleted while nodes use it. GKE also reads the tag keys before it binds their values, so in these projects the GKE service agent and the Google APIs service agent get Tag Viewer (`roles/resourcemanager.tagViewer`) on the key of each value. See [Selectively enforce firewall policies in GKE](https://docs.cloud.google.com/kubernetes-engine/docs/how-to/tags-firewall-policies).

| Project | Tag values |
| --- | --- |
| `<prefix>-dev-gke-0` | `firewall/http-server` |
| `<prefix>-dev-web-0` | `firewall/http-server` |

### Group roles

People get roles on the workload projects only through the Cloud Identity groups in `groups`. The stage binds the groups but doesn't create them. Each project's `group_roles` in `local.projects` lists the roles of each group on that project, and the `user_groups` of each of its `service_accounts` lists the groups that get Service Account User on that workload account. The role is granted on the account itself, not on the project, where it would cover every service account in it.

| Group | Resource | Roles |
| --- | --- | --- |
| `developers` | `<prefix>-dev-gke-0` | Kubernetes Engine Viewer (`roles/container.viewer`), Logs Viewer (`roles/logging.viewer`) |
| `developers` | `<prefix>-dev-web-0` | Compute OS Login (`roles/compute.osLogin`), IAP-secured Tunnel User (`roles/iap.tunnelResourceAccessor`) |
| `developers` | `web-vm@<prefix>-dev-web-0.iam.gserviceaccount.com` | Service Account User (`roles/iam.serviceAccountUser`) |
| `iac_operators` | `dev-gke-0-ro@<prefix>-prod-teams-iac-0.iam.gserviceaccount.com` | Service Account Token Creator (`roles/iam.serviceAccountTokenCreator`) |
| `iac_operators` | `dev-web-0-ro@<prefix>-prod-teams-iac-0.iam.gserviceaccount.com` | Service Account Token Creator (`roles/iam.serviceAccountTokenCreator`) |

With these roles, developers connect to the project's VMs over SSH through IAP TCP forwarding and sign in through OS Login as users without administrator rights. OS Login also requires Service Account User on the service account that a VM runs as. See [Set up OS Login](https://docs.cloud.google.com/compute/docs/oslogin/set-up-oslogin) and [Use IAP for TCP forwarding](https://docs.cloud.google.com/iap/docs/using-tcp-forwarding).

In GKE projects, developers read the clusters and the Kubernetes objects in them, such as nodes, Pods, Services, and events, but can't change them or read Secrets. Kubernetes Engine Viewer doesn't cover `kubectl logs`, so developers read container logs in Cloud Logging, which collects a cluster's logs only while the project has the Cloud Logging API. See [GKE IAM roles](https://docs.cloud.google.com/kubernetes-engine/docs/how-to/iam) and [Troubleshoot missing logs in GKE](https://docs.cloud.google.com/kubernetes-engine/docs/troubleshooting/logging).

### Automation project

`<prefix>-prod-teams-iac-0`, directly under Teams, holds the resources that run Terraform for the workload projects. They live outside the projects they manage, so a workload project's own IAM can't reach them. The project is linked to `billing_account`, and Terraform enables its IAM, IAM Service Account Credentials, and Cloud Storage APIs. The CI/CD accounts call the IAM Service Account Credentials API to impersonate the automation accounts.

Each workload project gets two service accounts there, named after its project ID without the prefix: one for `terraform apply` and one for `terraform plan`.

Each workload project also gets a state bucket there, named after the automation project and the workload project. It is versioned and keeps up to five noncurrent versions of each object for 30 days, like the stage buckets of `0-org-setup`. On its state bucket, the read-write account gets Storage Object User (`roles/storage.objectUser`), which can also delete the state lock, and the read-only account gets Storage Object Viewer (`roles/storage.objectViewer`). See [IAM roles for Cloud Storage](https://docs.cloud.google.com/storage/docs/access-control/iam-roles).

| Project | Read-write account | Read-only account | State bucket |
| --- | --- | --- | --- |
| `<prefix>-dev-gke-0` | `dev-gke-0-rw` | `dev-gke-0-ro` | `<prefix>-prod-teams-iac-0-dev-gke-0-state` |
| `<prefix>-dev-web-0` | `dev-web-0-rw` | `dev-web-0-ro` | `<prefix>-prod-teams-iac-0-dev-web-0-state` |

Each project's `automation_roles` in `local.projects` lists the roles of its two automation accounts on that project. The read-write account also gets Service Account User on each of the project's workload accounts, which it needs to create VMs and instance groups that run as them. See [Compute Engine IAM roles and permissions](https://docs.cloud.google.com/compute/docs/access/iam).

| Project | Account | Roles |
| --- | --- | --- |
| `<prefix>-dev-gke-0` | `dev-gke-0-rw` | Compute Viewer (`roles/compute.viewer`), Kubernetes Engine Cluster Admin (`roles/container.clusterAdmin`) |
| `<prefix>-dev-gke-0` | `dev-gke-0-ro` | Compute Viewer (`roles/compute.viewer`), Kubernetes Engine Cluster Viewer (`roles/container.clusterViewer`) |
| `<prefix>-dev-web-0` | `dev-web-0-rw` | Compute Instance Admin (v1) (`roles/compute.instanceAdmin.v1`), Compute Load Balancer Admin (`roles/compute.loadBalancerAdmin`) |
| `<prefix>-dev-web-0` | `dev-web-0-ro` | Compute Viewer (`roles/compute.viewer`) |

Compute Instance Admin (v1) manages VMs, instance templates, instance groups, and autoscalers, but it can't create health checks; Compute Load Balancer Admin manages health checks and load balancers. Kubernetes Engine Cluster Admin creates, updates, and deletes clusters and their node pools, but it can't read or change the Kubernetes objects inside them. Both `dev-gke-0` accounts also get Compute Viewer because the Google provider lists the project's instance group managers when it reads a cluster's node pools, which needs `compute.instanceGroupManagers.list`. See [GKE IAM roles](https://docs.cloud.google.com/kubernetes-engine/docs/how-to/iam).

On each read-only account, the `iac_operators` group and `iac-agent` of `0-org-setup` get Service Account Token Creator (`roles/iam.serviceAccountTokenCreator`), so they can run local plans as it. On the read-write accounts, only the CI/CD apply accounts get that role. See [Service account impersonation](https://docs.cloud.google.com/iam/docs/service-account-impersonation).

The stage's read-only account `iac-pf-ro` gets the `storage_viewer` custom role of `0-org-setup` on the automation project. Viewer, which it holds on Teams, can't read bucket IAM policies. See [Basic roles](https://docs.cloud.google.com/storage/docs/access-control/iam-roles#basic-roles-modifiable).

### Output files

The stage writes the files that each workload project's Terraform needs to an `outputs` bucket in the automation project, `<prefix>-prod-teams-iac-0-outputs`, versioned like the state buckets. In the object names, `<name>` is the project ID without the prefix, such as `dev-web-0`.

| Object | Contents |
| --- | --- |
| `providers/<name>-providers.tf` | gcs backend on the project's state bucket and `google` provider, both impersonating its read-write automation account |
| `providers/<name>-ro-providers.tf` | The same for the read-only account |
| `tfvars/<name>.auto.tfvars.json` | `network_id` (the Shared VPC network), `project_id`, `resource_manager_tags`, `service_accounts` (workload account emails), and `subnet_ids` (keyed by `<region>/<name>`) |

`resource_manager_tags` maps the tag key of each of the project's tag values to the value, as `tagKeys/<number>` to `tagValues/<number>`: the form of the `resource_manager_tags` argument of VMs and instance templates. See [google_compute_instance_template](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_instance_template). A workload copies the files it needs into its directory; they hold identifiers, so `.gitignore` keeps them out of the repository. `iac-pf-ro` can read them through the `storage_viewer` custom role.

### CI/CD accounts

Each workload project gets three CI/CD accounts in the automation project, named after its project ID without the prefix. GitHub Actions runs for this repository sign in as them through the workload identity provider of [`0-org-setup`](../0-org-setup/): each account gets Workload Identity User (`roles/iam.workloadIdentityUser`) for one token subject only. Each account then gets Service Account Token Creator (`roles/iam.serviceAccountTokenCreator`) on one automation account, and Storage Object Viewer on the `outputs` bucket. See [Workload Identity Federation with deployment pipelines](https://docs.cloud.google.com/iam/docs/workload-identity-federation-with-deployment-pipelines).

| Account | Token subject | Impersonates | Runs |
| --- | --- | --- | --- |
| `dev-gke-0-cicd-pr` | `pull_request` | `dev-gke-0-ro` | Plans on pull requests |
| `dev-gke-0-cicd-merge` | `ref:refs/heads/main` | `dev-gke-0-ro` | Plans on merges to `main` |
| `dev-gke-0-cicd-apply` | `environment:dev-gke-0` | `dev-gke-0-rw` | Applies after approval in the `dev-gke-0` environment |
| `dev-web-0-cicd-pr` | `pull_request` | `dev-web-0-ro` | Plans on pull requests |
| `dev-web-0-cicd-merge` | `ref:refs/heads/main` | `dev-web-0-ro` | Plans on merges to `main` |
| `dev-web-0-cicd-apply` | `environment:dev-web-0` | `dev-web-0-rw` | Applies after approval in the `dev-web-0` environment |

Each project with a container repository also gets an image push account, such as `dev-gke-0-cicd-image`, in the automation project. Its Workload Identity User covers the `ref:refs/heads/main` subject only, so only workflow runs on `main` sign in as it. The account gets Artifact Registry Writer (`roles/artifactregistry.writer`) on the project's `containers` repository and nothing else: it pushes images but can't delete them or change the repository. See [Access control with IAM](https://docs.cloud.google.com/artifact-registry/docs/access-control).

| Account | Token subject | Role | Runs |
| --- | --- | --- | --- |
| `dev-gke-0-cicd-image` | `ref:refs/heads/main` | Artifact Registry Writer on `containers` | Image builds on merges to `main` |

Each project with the Kubernetes Engine API also gets a deploy account, such as `dev-gke-0-cicd-deploy`, in the automation project. Its Workload Identity User covers the project's environment subject, the same one as the apply account, so only jobs approved in that environment sign in as it. The account gets Kubernetes Engine Developer (`roles/container.developer`) on the project: it reaches the project's clusters through their DNS-based endpoints and creates, updates, and deletes Kubernetes objects in them, but can't change the clusters themselves. See [GKE IAM roles](https://docs.cloud.google.com/kubernetes-engine/docs/how-to/iam) and [Customize your network isolation](https://docs.cloud.google.com/kubernetes-engine/docs/how-to/latest/network-isolation).

| Account | Token subject | Role | Runs |
| --- | --- | --- | --- |
| `dev-gke-0-cicd-deploy` | `environment:dev-gke-0` | Kubernetes Engine Developer on `<prefix>-dev-gke-0` | Deploys after approval in the `dev-gke-0` environment |

The merge plan goes to a `cicd-plans` bucket in the automation project, `<prefix>-prod-teams-iac-0-cicd-plans`, which keeps no versions or soft-deleted objects and deletes objects after 7 days. Each workload project gets a managed folder there, such as `dev-web-0/`. On its folder, the merge account gets Storage Object Creator (`roles/storage.objectCreator`), so it can write new plans but not overwrite them, and the apply account gets Storage Object Viewer. See [Use IAM with managed folders](https://docs.cloud.google.com/storage/docs/access-control/using-iam-for-managed-folders).

### Monitoring project

`<prefix>-dev-monitoring-0`, in Teams/Platform/Development, is the scoping project for the metrics scope of the development workload projects. A scoping project stores the alerting policies, uptime checks, and dashboards that use the scope. It holds no other resources, so it stores no metrics itself, and charts and alerts there don't need filters to exclude it. The project is linked to `billing_account`, and Terraform enables its Cloud Monitoring API. Each workload project is added to its metrics scope. The metrics stay in the workload projects, and adding a project changes neither where its metrics are stored nor which project is charged for them. See [Metrics scopes overview](https://docs.cloud.google.com/monitoring/settings) and [Google Cloud Observability pricing](https://cloud.google.com/products/observability/pricing).

## Prerequisites

- Terraform 1.17.0 or later.
- [`0-org-setup`](../0-org-setup/) applied: it creates the Teams folder, the stage's service accounts and their roles, and the state managed folder.
- [`2-networking`](../2-networking/) applied: it creates the host projects and their subnets.
- The groups in `groups`, created by a super admin or a Groups Admin in the Admin console or with `gcloud identity groups create`. See [Create a group in your organization](https://knowledge.workspace.google.com/admin/groups/create-a-group-in-your-organization).
- For plans: membership in the `iac_operators` group of `0-org-setup`.

## Configuration

`prefix`, `billing_account`, `domain`, `github_repository`, `github_repository_id`, and `github_repository_owner_id` come from `TF_VAR_*` environment variables. See [Configuration](../README.md#configuration). `region` and `groups` are set in `terraform.tfvars`. `groups` holds the group names without the domain; the stage adds `@<domain>`.

`custom_roles`, `folder_ids`, `service_accounts`, `tag_keys`, `tag_values`, and `workload_identity_provider` come from the `0-org-setup` tfvars file, and `host_project_ids`, `network_ids`, and `subnet_ids` from the `2-networking` tfvars file. The `0-org-setup` file holds more values than the stage declares, so Terraform warns about the undeclared ones. See [Values for undeclared variables](https://developer.hashicorp.com/terraform/language/values/variables).

## Running

The state is in the `2-project-factory` managed folder of the `stage-state` bucket. To plan as `iac-pf-ro`, download its providers file and the `0-org-setup` and `2-networking` tfvars files. Only the `0-org-setup` accounts and the CI/CD accounts can read every file in the `outputs` bucket, so download them as `iac-org-ro`:

```sh
gcloud storage cp gs://$TF_VAR_prefix-prod-iac-core-0-outputs/providers/2-project-factory-ro-providers.tf . --impersonate-service-account iac-org-ro@$TF_VAR_prefix-prod-iac-core-0.iam.gserviceaccount.com
gcloud storage cp gs://$TF_VAR_prefix-prod-iac-core-0-outputs/tfvars/0-org-setup.auto.tfvars.json . --impersonate-service-account iac-org-ro@$TF_VAR_prefix-prod-iac-core-0.iam.gserviceaccount.com
gcloud storage cp gs://$TF_VAR_prefix-prod-iac-core-0-outputs/tfvars/2-networking.auto.tfvars.json . --impersonate-service-account iac-org-ro@$TF_VAR_prefix-prod-iac-core-0.iam.gserviceaccount.com
terraform init
terraform plan -lock=false
```

## CI/CD

Pull requests that change this stage get a plan, and merges to `main` apply it after approval in the `2-project-factory` environment. See [CI/CD](../README.md#cicd).
