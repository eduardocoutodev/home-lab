# Homer

Open [Home Lab](https://dashboard.home.eduardocouto.dev/) while connected to Tailscale. Homer uses the [shared private DNS and HTTPS proxy](../private-tls/README.md) on `rpi-5`. The Flux Kustomization, namespace, Deployment and Service retain the name `homepage` so Homer rolls out in place behind the existing proxy.

Edit [config.yml](config/config.yml) to change dashboard links or settings. The ConfigMap name changes with the config so Flux rolls out a new pod. Use the Grafana Home Lab Overview card for workload and backup status.

## Verify the rollout

After Flux reconciles the dashboard, check the Deployment from a machine with cluster access and the HTTPS endpoints from a Tailscale-connected device.

```bash
kubectl -n homepage rollout status deployment/homepage --timeout=180s
curl --fail https://dashboard.home.eduardocouto.dev/
curl --fail https://dashboard.home.eduardocouto.dev/assets/config.yml
```
