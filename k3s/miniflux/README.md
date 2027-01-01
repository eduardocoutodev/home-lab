# Miniflux on K3s

Miniflux and PostgreSQL run on `oracle-eduardo-vm`. Miniflux requires outbound HTTPS for feed fetching, and the current Pi firewall forwards cluster traffic only. PostgreSQL uses a retained local volume. The 8 GiB PVC request does not enforce a filesystem quota. The app and database use cluster-internal Services.

## Install

Run from the control plane at the repository root. Create these secrets on the first install or restore their original values on a replacement cluster. Save the secret values with the recovery material. The database password is hex so it can be used in a PostgreSQL connection URL without escaping.

```bash
k() { sudo k3s kubectl "$@"; }
k apply -f k3s/miniflux/namespace.yaml
printf 'password=%s\n' "$(openssl rand -hex 32)" |
  k -n miniflux create secret generic postgres-admin --from-env-file=/dev/stdin
printf 'database-password=%s\nadmin-password=%s\n' "$(openssl rand -hex 32)" "$(openssl rand -hex 24)" |
  k -n miniflux create secret generic miniflux-auth --from-env-file=/dev/stdin
k apply -k k3s/infrastructure/storage
k apply -k k3s/miniflux
k -n miniflux rollout status statefulset/postgres
k -n miniflux rollout status deployment/miniflux
```

Kubernetes generates the ConfigMap name used by the PostgreSQL initialization script. PostgreSQL runs that script when initializing an empty data directory. Changing a Secret does not rotate existing PostgreSQL credentials or an existing Miniflux user's password.

## Sign in

Connect to Tailscale and open [Miniflux](https://oracle-eduardo-vm.tail283f21.ts.net/). Tailscale Serve terminates HTTPS on the VM and proxies to a loopback socket. Miniflux still requires its own login.

To recreate this route on the control plane, check the Service address with `sudo k3s kubectl -n miniflux get svc miniflux`. If the Service has been recreated with a different address, update the target in `homelab-miniflux-proxy.service` before installing the units.

```bash
sudo install -m 0644 k3s/miniflux/homelab-miniflux-proxy.{socket,service} /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now homelab-miniflux-proxy.socket
sudo tailscale serve --bg --https=443 http://127.0.0.1:18082
```

For direct Kubernetes troubleshooting, forward the Service and open `http://127.0.0.1:18080`.

```bash
sudo k3s kubectl -n miniflux port-forward svc/miniflux 18080:8080
```

The initial user is `admin`. Retrieve the initial password in a private terminal.

```bash
sudo k3s kubectl -n miniflux get secret miniflux-auth -o jsonpath='{.data.admin-password}' | base64 --decode
```

To change the password while signed in, open **Settings → Authentication**, fill in the password fields, and save. Miniflux stores the new password in PostgreSQL. The bootstrap Secret keeps its initial value, and Miniflux skips bootstrap account creation when the account already exists.

To reset the password from a private terminal if you are locked out, run the interactive command and enter your username and new password at the prompts.

```bash
sudo k3s kubectl -n miniflux exec -it deploy/miniflux -- miniflux -reset-password
```

## Test recovery

Create a restricted dump and restore it into a separate database. Use an unused name for each rehearsal. Keep production connected to the primary database.

```bash
umask 077
k() { sudo k3s kubectl "$@"; }
k -n miniflux exec postgres-0 -- pg_dump -U postgres -Fc miniflux > miniflux.dump
k -n miniflux exec postgres-0 -- createdb -U postgres --owner=miniflux miniflux_restore
k -n miniflux exec -i postgres-0 -- pg_restore -U postgres --exit-on-error -d miniflux_restore < miniflux.dump
```

To check the restored app, start an isolated Miniflux replica pointed at the restored database with the same pinned image. Keep the primary Service selector on the primary replica. Verify login, subscriptions, and entry state through a separate port-forward before considering the restore successful.

The [R2 backup guide](backup/README.md) covers the encrypted off-site backup job.
