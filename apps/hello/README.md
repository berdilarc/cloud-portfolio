# hello

A small HTTP server for the GKE workload, written in Go with the standard library only.

| Path | Response |
| --- | --- |
| `GET /` | `Hello from <hostname>, version <version>`, where the hostname is the Pod name on Kubernetes |
| `GET /healthz` | `200 OK`, for liveness and readiness probes |

The server listens on the port in `PORT`, or on `8080` if it isn't set.

## Image

The [`app-hello`](../../.github/workflows/app-hello.yml) workflow builds the image on pull requests that change this directory. On merges to `main` it also pushes the image to the `containers` repository of the `dev-gke` project, signed in through Workload Identity Federation as the image push account of [`2-project-factory`](../../gcp/landing-zone/2-project-factory/README.md#cicd-accounts):

```text
us-east1-docker.pkg.dev/<prefix>-dev-gke-0/containers/hello:<commit-sha>
```

The tag and the version that the server reports are the commit SHA. The repository's tags are immutable, so a re-run for the same commit doesn't push the image again.

The final image is [distroless](https://github.com/GoogleContainerTools/distroless) `static-debian13:nonroot`: the server binary only, with no shell or package manager, run as a non-root user.

## Kubernetes

`k8s/` holds the manifests for the `apps` cluster of [`gke-app`](../../gcp/projects/gke-app/), all in the `hello` namespace:

| Kind | Name | Settings |
| --- | --- | --- |
| Namespace | `hello` | |
| Deployment | `hello` | 2 replicas; requests of 50m CPU and 64 MiB memory, with a 64 MiB memory limit; readiness and liveness probes on `/healthz`; non-root, read-only root filesystem, no Linux capabilities |
| Service | `hello` | Port 80 to the Pods' port 8080 |
| Gateway | `hello` | Class `gke-l7-global-external-managed`, a global external Application Load Balancer, with an HTTP listener on port 80 |
| HTTPRoute | `hello` | Sends all requests on the Gateway to the Service |

Autopilot bills and schedules Pods by their requests, and without requests it assumes 0.5 vCPU and 2 GiB of memory per Pod. See [Resource requests in Autopilot](https://docs.cloud.google.com/kubernetes-engine/docs/concepts/autopilot-resource-requests). The load balancer sends health checks and traffic straight to the Pods; the Gateway's default health check is `GET /` on the serving port. See [Gateway API in GKE](https://docs.cloud.google.com/kubernetes-engine/docs/concepts/gateway-api).

## Deployment

On merges to `main`, after the image job, the `deploy` job of the workflow waits for approval in the `dev-gke-0` environment and signs in as the deploy account of [`2-project-factory`](../../gcp/landing-zone/2-project-factory/README.md#cicd-accounts). It gets credentials for the cluster's DNS-based endpoint, pins the image by digest with `kustomize edit set image`, applies `k8s/`, and waits for the rollout. Pull requests only check that the manifests render.

To reach the app, read the Gateway's address and send a request to it. The load balancer takes a few minutes to start after the first deployment:

```sh
gcloud container clusters get-credentials apps --location us-east1 --project $TF_VAR_prefix-dev-gke-0 --dns-endpoint
kubectl get gateway hello --namespace hello
curl http://<address>/
```

## Undeployment

The [`app-hello-undeploy`](../../.github/workflows/app-hello-undeploy.yml) workflow runs only when started by hand on `main`. Like the `deploy` job, it waits for approval in the `dev-gke-0` environment and signs in as the deploy account. It deletes everything in `k8s/`, namespace included, and waits until the deletion has finished.

Undeploy the app before destroying the cluster. The GKE Gateway controller, not Terraform, creates the load balancer, its network endpoint groups, and its health checks, so a cluster destroyed first leaves them behind.

## Running locally

```sh
go run .
curl localhost:8080
```
