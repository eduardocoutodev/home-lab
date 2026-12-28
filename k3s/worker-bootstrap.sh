#!/bin/sh
set -eu
umask 077

server_url=${1:?K3s server URL required}
k3s_version=${2:?K3s version required}
stage=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
node_ip=$(tailscale ip -4)
node_config=/etc/rancher/k3s/config.yaml
node_token=/etc/rancher/k3s/agent-token

if [ "$(id -u)" -ne 0 ] || ! ip -4 addr show dev tailscale0 | grep -Fq "$node_ip/"; then
    printf '%s\n' 'The worker needs root access and an active tailscale0 interface.' >&2
    exit 1
fi
if systemctl is-active --quiet k3s || [ -d /var/lib/rancher/k3s/server ]; then
    printf '%s\n' 'This host is already a K3s server.' >&2
    exit 1
fi
grep -Eq '^K10[0-9a-f]{64}::' "$stage/agent-token"

cat > "$stage/config.yaml" <<CONFIG
server: $server_url
token-file: $node_token
node-ip: $node_ip
bind-address: $node_ip
flannel-iface: tailscale0
CONFIG
if [ -e "$node_config" ] && ! cmp -s "$node_config" "$stage/config.yaml"; then
    printf '%s\n' "Existing K3s configuration differs at $node_config." >&2
    exit 1
fi
if [ -e "$node_token" ] && ! cmp -s "$node_token" "$stage/agent-token"; then
    printf '%s\n' 'Existing K3s agent credential differs. Review the worker before changing it.' >&2
    exit 1
fi

modprobe vxlan
sh "$stage/pi-pod-firewall.sh"
install -d -m 0755 /etc/rancher/k3s /etc/systemd/system/k3s-agent.service.d
drop_in=/etc/systemd/system/k3s-agent.service.d/tailscale.conf
restart_agent=false
if ! cmp -s "$stage/tailscale-vxlan.conf" "$drop_in"; then
    restart_agent=true
fi
install -m 0600 "$stage/config.yaml" "$node_config"
install -m 0600 "$stage/agent-token" "$node_token"
install -m 0644 "$stage/tailscale-vxlan.conf" "$drop_in"

installed_version=$(k3s --version 2>/dev/null | awk 'NR == 1 {print $3}')
if [ "$installed_version" != "$k3s_version" ] || [ ! -f /etc/systemd/system/k3s-agent.service ]; then
    curl -fsSL --retry 2 --connect-timeout 10 https://get.k3s.io -o "$stage/install.sh"
    INSTALL_K3S_VERSION="$k3s_version" INSTALL_K3S_SKIP_ENABLE=true INSTALL_K3S_SKIP_START=true sh "$stage/install.sh" agent
    restart_agent=true
fi
systemctl daemon-reload
systemctl enable k3s-agent
if grep -qw memory /sys/fs/cgroup/cgroup.controllers; then
    if [ "$restart_agent" = true ] && systemctl is-active --quiet k3s-agent; then
        systemctl restart k3s-agent
    else
        systemctl start k3s-agent
    fi
    exit 0
fi

boot_options=/boot/firmware/cmdline.txt
if [ ! -f "$boot_options" ]; then
    boot_options=/boot/cmdline.txt
fi
if [ ! -f "$boot_options" ]; then
    printf '%s\n' 'Enable memory cgroups with the host bootloader, reboot, and retry.' >&2
    exit 1
fi
python3 - "$boot_options" <<'PY'
import os
import shutil
import sys
from pathlib import Path

path = Path(sys.argv[1])
lines = path.read_text().splitlines()
if len(lines) != 1 or not lines[0].strip():
    raise SystemExit(f"Expected a single kernel command line in {path}")
backup = path.with_name(path.name + '.pre-k3s')
if not backup.exists():
    shutil.copyfile(path, backup)
flags = [flag for flag in lines[0].split()
         if not flag.startswith('cgroup_memory=')
         and flag not in ('cgroup_enable=memory', 'cgroup_disable=memory')]
flags.extend(('cgroup_memory=1', 'cgroup_enable=memory'))
replacement = path.with_name(path.name + '.k3s-tmp')
with replacement.open('w') as stream:
    stream.write(' '.join(flags) + '\n')
    stream.flush()
    os.fsync(stream.fileno())
replacement.replace(path)
PY
sync
systemd-run --on-active=8s --unit=k3s-memory-cgroup-reboot /usr/bin/systemctl reboot
