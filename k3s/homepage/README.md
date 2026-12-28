# Homepage

Open [Home Lab](https://dashboard.home.eduardocouto.dev/) while connected to Tailscale. Homepage uses the [shared private DNS and HTTPS proxy](../private-tls/README.md) on `rpi-5`.

The [service list](config/services.yaml) groups the existing app URLs under Daily apps, Development, and Infrastructure. Miniflux, Karakeep, and Grafana have HTTP status checks against their cluster Services. Paperless-ngx uses its private browser URL. The Docker tiles use the addresses from their Compose files, including Pi-hole’s home LAN address. Use the Grafana Home Lab Overview tile for workload and backup status.

## Deploy and update

Run on the K3s control plane after the shared private HTTPS controller is installed.

```bash
k() { sudo k3s kubectl "$@"; }
k apply -k k3s/homepage
k -n homepage rollout status deployment/homepage --timeout=180s
k apply -f k3s/private-tls/certificates/dashboard.yaml
k -n miniflux wait --for=condition=Ready certificate/dashboard-home --timeout=300s
k apply -k k3s/private-tls/ingress
k -n miniflux rollout status deployment/miniflux-private-dns --timeout=120s
k -n miniflux rollout status deployment/miniflux-private-https --timeout=120s
```

After editing the service list or dashboard settings, run `k apply -k k3s/homepage` to roll out the new configuration.

```bash
dig @100.77.151.23 dashboard.home.eduardocouto.dev A +short
curl --fail https://dashboard.home.eduardocouto.dev/api/healthcheck
```
