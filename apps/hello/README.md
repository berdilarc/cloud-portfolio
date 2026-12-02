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

## Running locally

```sh
go run .
curl localhost:8080
```
