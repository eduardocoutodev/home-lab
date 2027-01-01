# Headlamp

Open [Headlamp](https://headlamp.home.eduardocouto.dev/) while connected to Tailscale. Headlamp shows Kubernetes workloads, pods, events, and logs. The Flux tab shows Git sources, Kustomizations, and Helm releases.

Generate a short-lived sign-in token in a private terminal on the K3s server and paste it into Headlamp's token sign-in form.

```bash
sudo k3s kubectl -n headlamp create token headlamp-viewer --duration=1h
```

The viewer can inspect workloads, cluster nodes, and Flux status. It has read-only access and cannot read Secrets or trigger deployments.

Flux installs the chart and waits for the private certificate before updating the shared DNS and HTTPS proxy.
