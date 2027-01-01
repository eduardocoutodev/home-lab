# Private Miniflux HTTPS

The private hostname is `miniflux.home.eduardocouto.dev`. CoreDNS and nginx listen on the Tailscale address of `rpi-5` (`100.77.151.23`). Nginx forwards requests to the Miniflux cluster Service. The Ubuntu VM’s Tailscale Serve route remains available as a fallback.

## Cluster setup

The commands below deploy the base ingress without Headlamp. If Flux already manages the shared proxy, make routing changes in Git so it can apply the [overlay with Headlamp](ingress-with-headlamp/).

Create a Cloudflare token scoped to `eduardocouto.dev` with **DNS Edit** and **Zone Read**. Store it as key `api-token` in the `cloudflare-dns-token` Secret in the `cert-manager` namespace. Keep the token valid for certificate renewals.

```bash
k() { sudo k3s kubectl "$@"; }
k apply -k k3s/private-tls/controller
k -n cert-manager rollout status deployment/cert-manager-webhook
k apply -f k3s/private-tls/certificates/miniflux.yaml
k -n miniflux wait --for=condition=Ready certificate/miniflux-home --timeout=300s
k apply -k k3s/private-tls/ingress
k -n miniflux rollout status deployment/miniflux-private-https
```

Cert-manager uses public DNS resolvers to check its Cloudflare DNS-01 challenge. It can issue and renew the certificate with the legacy DuckDNS wildcard in place. Nginx reads the renewed certificate from the mounted Secret.

## Tailnet DNS

In the Tailscale admin console, configure one custom nameserver, `100.77.151.23`, restricted to `home.eduardocouto.dev`. This covers the parent name and all app hostnames below it. The tailnet policy must allow clients to reach that address on UDP/TCP 53 for DNS and TCP 443 for HTTPS.

Opt an app into private HTTPS by adding its exact hostname to the Corefile, its virtual host to nginx, and its certificate to cert-manager. An exact private DNS block takes precedence over the shared zone. Other lookups under the shared zone go to public DNS, including legacy DuckDNS aliases. The Tailscale DNS setting is shared by all apps.

These commands test the resolver directly and bypass client DNS configuration when checking HTTPS:

```bash
dig @100.77.151.23 miniflux.home.eduardocouto.dev A
curl --fail --resolve miniflux.home.eduardocouto.dev:443:100.77.151.23 \
  https://miniflux.home.eduardocouto.dev/healthcheck
```

After adding the restricted nameserver, open [Miniflux](https://miniflux.home.eduardocouto.dev/) on a Tailscale-connected device.

[Karakeep](https://karakeep.home.eduardocouto.dev/) uses the same restricted nameserver and its own certificate. Its [deployment guide](../karakeep/README.md) covers the initial administrator and R2 recovery.
