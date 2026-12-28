# Flux deployments

This directory is the Git entry point for the homelab. [apps.yaml](apps.yaml) registers app directories and [backups.yaml](backups.yaml) registers the standalone backup jobs. [sync.yaml](sync.yaml) declares the Git source and Flux's root Kustomization.

## Bootstrap

Use a machine with `kubectl` and an admin kubeconfig for the homelab. The controller overlay pins Flux to a release and runs its controllers on the Oracle VM, where they can reach GitHub and chart registries. The Git source reads this public repository over HTTPS.

```bash
kubectl get nodes
kubectl apply --server-side -k k3s/infrastructure/flux
kubectl wait --for=condition=Established --timeout=120s \
  crd/gitrepositories.source.toolkit.fluxcd.io \
  crd/kustomizations.kustomize.toolkit.fluxcd.io
kubectl apply --server-side --field-manager=kustomize-controller \
  -f k3s/clusters/homelab/sync.yaml
kubectl -n flux-system get gitrepositories,kustomizations
```

The initial rollout follows `codex/homelab-flux`. After merging the PR, switch `spec.ref.branch` in [sync.yaml](sync.yaml) to `main`, land that change on `main`, and apply the updated sync manifest. Keep the rollout branch available until Flux reports a successful reconciliation from `main`.

Flux first reconciles the shared StorageClass, smoke test, and Homepage. The smoke pod requires an ARM64 worker. Check its response with `kubectl -n homelab-smoke port-forward svc/hello 18080:8080` and open `http://127.0.0.1:18080/`. Check Homepage at its current private URL.

## Adopt existing apps

Miniflux, Karakeep, Paperless, observability and the standalone backup jobs start suspended. For each app, verify its existing Secrets and PVCs using its deployment guide. Confirm a recent recoverable backup, review the rendered manifests against the live workload, then remove `suspend: true` from its entry and push the change. Wait for the app to become Ready before enabling its standalone backup entry. Paperless includes its backup job in the app manifests, so provision its backup Secret before enabling Paperless.

Flux uses the existing names and namespaces and starts with pruning disabled for every workload. Keep app credentials in Kubernetes Secrets. Flux manages [Headlamp](../../headlamp/README.md), its certificate, and the shared private DNS and HTTPS proxy. Other certificates and the issuer follow the [private HTTPS guide](../../private-tls/README.md). Host-level worker configuration follows the [cluster guide](../../README.md).

## Add an app

1. Create a directory under `k3s/` with a `kustomization.yaml` listing the app resources. For a maintained upstream Helm chart, include a Flux `HelmRelease` and an `OCIRepository` or `HelmRepository` as appropriate. Pin the chart version, confirm the selected images support ARM64, and reference existing Secrets for credentials. [Flux Helm guide](https://fluxcd.io/flux/guides/helmreleases/)
2. Register the directory in [apps.yaml](apps.yaml). Add `dependsOn: [{name: storage}]` if the app uses the shared `homelab-local-retain` StorageClass. For persistent data, record the backup and restore procedure in the app directory. Private HTTP apps can use the existing DNS and HTTPS proxy.
3. Review `kubectl kustomize k3s/<app>` and render the chart with its pinned version and app values if using Helm. Push the change and check `kubectl -n flux-system get kustomizations` and, for charts, `kubectl get helmreleases -A`.
