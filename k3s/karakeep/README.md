# Karakeep on K3s

Open [Karakeep](https://karakeep.home.eduardocouto.dev/) while connected to Tailscale. The initial local administrator is `admin@karakeep.home.eduardocouto.dev`. Retrieve its initial password from a private terminal on the control plane, then change it in Karakeep’s user settings.

```bash
sudo k3s kubectl -n karakeep get secret karakeep-bootstrap -o jsonpath='{.data.password}' | base64 --decode
```

Signups are disabled. The admin can create additional accounts. Karakeep, headless Chrome, and Meilisearch run on the VM. Chrome needs outbound web access to capture pages. Karakeep uses VM-local retained storage for its SQLite database and assets. The PVC storage requests do not enforce filesystem quotas.

## Cluster setup

Apply the app manifests after creating the namespace and provisioning the secrets. Preserve these credentials independently of the VM for recovery.

| Secret | Key | Purpose |
|---|---|---|
| `karakeep-auth` | `auth-secret` | Application authentication signing secret |
| `karakeep-meili` | `master-key` | Meilisearch master key |
| `karakeep-bootstrap` | `password` | Initial administrator password |
| `karakeep-r2` | env keys from the [R2 guide](../miniflux/backup/README.md) | Bucket access and the restic repository password |

A new empty database requires initial administrator registration. Enable signups only for that bootstrap, reach the app privately, and set `DISABLE_SIGNUPS` back to `true` before making the shared tailnet route available. The first registered user is the administrator.

```bash
k() { sudo k3s kubectl "$@"; }
k apply -k k3s/infrastructure/storage
k apply -k k3s/karakeep
k apply -f k3s/private-tls/certificates/karakeep.yaml
k -n miniflux wait --for=condition=Ready certificate/karakeep-home --timeout=300s
k apply -k k3s/private-tls/ingress
```

The shared Tailscale DNS rule for `home.eduardocouto.dev` covers the Karakeep hostname. See the [private HTTPS guide](../private-tls/README.md#tailnet-dns).

## Backups and recovery

The CronJob writes an encrypted snapshot to the `karakeep` prefix of the R2 backup bucket at 03:45 UTC. It takes an online SQLite backup and checks the files for each asset referenced by the snapshot before uploading. It uses the same R2 bucket credential and restic password as Miniflux, with a separate repository. Snapshot pruning is manual.

Restore the selected snapshot into a separate directory or temporary pod. The snapshot contains `/backup/db.db` and the associated `/backup/assets/` when assets exist. Point the pinned Karakeep image at the restored directory and verify login, a saved bookmark, and an asset before switching over. Meilisearch is rebuilt via **Admin Settings → Background Jobs → Reindex All Bookmarks**. The worker queue is recreated empty, so requeue unfinished background work as needed.
