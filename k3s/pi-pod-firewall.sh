#!/bin/sh
set -eu

if [ "$(id -u)" -ne 0 ]; then
    printf '%s\n' 'Run this script as root on the worker.' >&2
    exit 1
fi

config=/etc/nftables.conf
if ! systemctl is-active --quiet nftables; then
    exit 0
fi

candidate=$(mktemp /etc/nftables.conf.k3s.XXXXXX)
trap 'rm -f "$candidate"' EXIT
python3 - "$config" "$candidate" <<'PY'
import re
import sys
from pathlib import Path

source, destination = map(Path, sys.argv[1:])
contents = source.read_text()
table = re.search(r"(?ms)^table inet pi_firewall \{\n(.*?)^\}", contents)
if not table:
    raise SystemExit("Active nftables firewall needs a manual review of its pod forwarding policy")

forward = re.search(r"(?m)^([ \t]*)chain forward \{\s*\n([ \t]*)type filter hook forward priority filter; policy drop;", table[1])
if not forward:
    raise SystemExit("Could not find the Pi's default-deny forward chain")

rule = ('iifname { "cni0", "flannel.1" } oifname { "cni0", "flannel.1" } '
        'ip saddr 10.42.0.0/16 ip daddr 10.42.0.0/16 counter accept')
if rule not in table[1]:
    insertion = table.start(1) + forward.end()
    indent = forward[2]
    contents = (contents[:insertion] + '\n\n' + indent
                + '# Allow K3s pod traffic through the private overlay.\n'
                + indent + rule + contents[insertion:])
destination.write_text(contents)
PY

nft -c -f "$candidate"
if ! cmp -s "$config" "$candidate"; then
    if [ ! -e "$config.pre-k3s" ]; then
        cp -p "$config" "$config.pre-k3s"
    fi
    chmod --reference="$config" "$candidate"
    nft -f "$candidate"
    mv "$candidate" "$config"
fi
nft list chain inet pi_firewall forward
