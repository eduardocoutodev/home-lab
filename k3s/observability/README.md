# Home Lab observability

Open [Home Lab Overview](https://grafana.home.eduardocouto.dev/d/home-lab-overview/home-lab-overview) while connected to Tailscale. Sign in as `admin`. Retrieve the initial Grafana password in a private terminal on the VM.

```bash
sudo k3s kubectl -n observability get secret grafana-admin +  -o jsonpath='{.data.password}' | base64 --decode
```

The repo provisions one dashboard. It covers node readiness, CPU, memory, and root disk space, pod status and restarts, workload capacity, scrape health, application backup results, and recent application errors. Edit `config/home-lab.json` to change the provisioned dashboard.

## Telemetry and retention

Grafana queries Mimir for metrics, Loki for logs, and Tempo for traces. Alloy scrapes kubelets, node exporters, and kube-state-metrics, and reads selected pod logs through the Kubernetes API. The kubelet connections validate the K3s CA. Services stay internal to the cluster, with Grafana available through the existing private HTTPS ingress.

| Component | Retention | VM-local PVC request |
|---|---:|---:|
| Mimir | 14 days | 6 GiB |
| Loki | 7 days | 8 GiB |
| Tempo | 3 days | 4 GiB |
| Grafana | Configuration and users | 2 GiB |
| Alloy | Collector state | 1 GiB |

These are storage requests on the VM filesystem. Monitor actual disk use on the dashboard and adjust retention or enforce filesystem quotas if necessary.

Tempo’s OTLP pipeline is ready at the internal `alloy.observability.svc.cluster.local` Service on port `4317` for gRPC and `4318` for HTTP. The application workloads need their own instrumentation to emit traces. The default dashboard focuses on systems and workloads that already report data.

## Deploy

Create the namespace and provision the `grafana-admin` Secret with a `password` key before applying the workload. Then apply the monitoring resources and wait for the Grafana certificate before applying the shared ingress.

```bash
k() { sudo k3s kubectl "$@"; }
k apply -f k3s/observability/namespace.yaml
k apply -k k3s/infrastructure/storage
k apply -k k3s/observability
k apply -f k3s/private-tls/certificates/grafana.yaml
k -n miniflux wait --for=condition=Ready certificate/grafana-home --timeout=300s
k apply -k k3s/private-tls/ingress
```
