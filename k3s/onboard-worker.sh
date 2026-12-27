#!/bin/bash
set -euo pipefail

if [[ $# != 1 || $1 == -* ]]; then
    printf 'Usage: %s root@worker-tailnet-name\n' "$0" >&2
    exit 2
fi
worker=$1
script_dir=$(cd -- "$(dirname -- "$0")" && pwd)
worker_ssh=(ssh -o BatchMode=yes -o StrictHostKeyChecking=yes -o ConnectTimeout=5 -- "$worker")

server_ip=$(tailscale ip -4)
server_name=$(hostname -s)
k3s_version=$(sudo k3s --version | awk 'NR == 1 {print $3}')
if [[ ! $server_ip =~ ^100\.[0-9]+\.[0-9]+\.[0-9]+$ || ! $k3s_version =~ ^v[0-9]+\.[0-9]+\.[0-9]+\+k3s[0-9]+$ ]]; then
    printf '%s\n' 'Expected a Tailscale IPv4 address and a stable K3s version on this server.' >&2
    exit 1
fi
server_url=$(sudo -n k3s kubectl config view --minify -o jsonpath='{.clusters[0].cluster.server}')
read -r backend overlay_ip < <(sudo -n k3s kubectl get node "$server_name" -o go-template='{{index .metadata.annotations "flannel.alpha.coreos.com/backend-type"}} {{index .metadata.annotations "flannel.alpha.coreos.com/public-ip"}}{{"\n"}}')
agent_token=/var/lib/rancher/k3s/server/agent-token
if [[ $server_url != "https://$server_ip:6443" || $backend != vxlan || $overlay_ip != "$server_ip" ]] || ! sudo -n test -f "$agent_token" || sudo -n test -L "$agent_token"; then
    printf '%s\n' 'Configure the Tailscale API endpoint, Flannel VXLAN, and a dedicated agent token on the server first.' >&2
    exit 1
fi

worker_name=$("${worker_ssh[@]}" 'test "$(id -u)" -eq 0 && hostname -s')
[[ $worker_name =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?$ ]]
if [[ $worker_name == "$server_name" ]]; then
    printf '%s\n' 'Choose a worker with a different hostname from the server.' >&2
    exit 1
fi
stage=$("${worker_ssh[@]}" 'umask 077; mktemp -d /tmp/k3s-worker.XXXXXX')
[[ $stage =~ ^/tmp/k3s-worker\.[a-zA-Z0-9]+$ ]]
cleanup() {
    "${worker_ssh[@]}" "rm -rf -- '$stage'" </dev/null >/dev/null 2>&1 || true
}
trap cleanup EXIT

for file in worker-bootstrap.sh pi-pod-firewall.sh tailscale-vxlan.conf; do
    "${worker_ssh[@]}" "umask 077; cat > '$stage/$file'" < "$script_dir/$file"
done
sudo -n cat "$agent_token" | "${worker_ssh[@]}" "umask 077; cat > '$stage/agent-token'"
"${worker_ssh[@]}" "sh '$stage/worker-bootstrap.sh' '$server_url' '$k3s_version'"
cleanup
trap - EXIT

for attempt in {1..36}; do
    if "${worker_ssh[@]}" 'grep -qw memory /sys/fs/cgroup/cgroup.controllers && systemctl is-active --quiet k3s-agent' </dev/null 2>/dev/null; then
        sudo -n k3s kubectl wait --for=condition=Ready "node/$worker_name" --timeout=90s
        sudo -n k3s kubectl get node "$worker_name" -o wide
        exit 0
    fi
    sleep 5
done
printf '%s\n' 'The worker did not come back with memory cgroups and an active K3s agent. Check its boot and service logs.' >&2
exit 1
