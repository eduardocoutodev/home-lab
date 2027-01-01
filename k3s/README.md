# Private K3s cluster

`oracle-eduardo-vm` hosts the control plane and also runs workloads. `rpi-4` and `rpi-5` run the K3s agent. All three are ARM64 and use Tailscale for node addresses. The internal HTTP test app `homelab-smoke/hello` runs on an ARM64 worker and is defined in [smoke/](smoke/).

See the [Flux deployment guide](clusters/homelab/README.md) to bootstrap GitOps, adopt existing workloads, or add an app.

## Add a worker

Enroll the machine in Tailscale, give it a unique hostname, and verify its SSH host key through a trusted session. Save the verified key in `known_hosts` using the same name or address you pass to the script. The script uses existing root access over SSH and requires an active `tailscale0` interface on the worker.

Run from the control plane:

```bash
./k3s/onboard-worker.sh root@rpi-6
```

The script installs the control plane's K3s version, checks for an active memory cgroup and updates Raspberry Pi boot arguments if needed, and waits for the worker to become `Ready`. A Pi that needs the boot change automatically reboots. Boot arguments are backed up to `cmdline.txt.pre-k3s`. You can rerun the script against a worker with matching configuration.

The join uses the dedicated K3s agent credential. The script sends it through verified SSH to a private temporary directory and the worker stores it in `/etc/rancher/k3s/agent-token` with mode `0600`. If you need to recover from a failed join, check the worker boot options and `journalctl -u k3s-agent` there.

## Firewall and addressing

The control plane uses its Tailscale IPv4 address for `bind-address`, `advertise-address`, `node-ip`, and a TLS SAN. The remote API is on TCP `6443`, with local loopback listeners for K3s. The workers use their Tailscale IP for both `node-ip` and `bind-address`.

The control plane uses Flannel VXLAN with `flannel-iface: tailscale0` and `agent-token-file: /etc/rancher/k3s/agent-secret`. That file is a root-only random secret, separate from the K3s server token. K3s writes the CA-pinned worker credential to `/var/lib/rancher/k3s/server/agent-token`. Use the default K3s IPv4 pod CIDR, `10.42.0.0/16`, with these scripts.

The systemd drop-in in `tailscale-vxlan.conf` applies the inbound VXLAN guard for UDP `8472` on IPv4 and IPv6. Workers install it under `/etc/systemd/system/k3s-agent.service.d/`. For a replacement control plane using this setup, install it under `/etc/systemd/system/k3s.service.d/` before starting K3s. Tailnet policy must allow worker-to-server TCP `6443`, node-to-node UDP `8472`, and TCP `10250` between nodes for metrics. [K3s networking requirements](https://docs.k3s.io/installation/requirements#networking)

On the Pis, `pi-pod-firewall.sh` validates and updates the existing `inet pi_firewall` nftables policy. The rule permits traffic within the pod CIDR between `cni0` and `flannel.1`. The script saves the original policy at `/etc/nftables.conf.pre-k3s` when it first changes it. You can also run the script directly as root on a Pi to apply the rule. Use a reviewed equivalent rule for a worker with a different default-deny firewall.

When migrating an existing server from a LAN-backed overlay to Tailscale, check `/run/flannel/subnet.env` for `FLANNEL_MTU`. This cluster uses `1230` over Tailscale's `1280` MTU. On Ubuntu we set the existing `cni0` bridge to `1230` and rolled its existing deployments so their pod interfaces picked up the new MTU. Fresh nodes pick up the MTU during pod creation.

## Verify

```bash
sudo k3s kubectl get nodes -o wide
sudo k3s kubectl top nodes
sudo k3s kubectl -n homelab-smoke port-forward svc/hello 18080:8080
```

The port-forward serves `Hello from K3s on ARM64` at `http://127.0.0.1:18080/` on the control plane. For cross-node verification, schedule a test pod on each node and check HTTP directly between the pod IPs in both directions. Check cluster DNS and a `ClusterIP` Service from each node as well.
