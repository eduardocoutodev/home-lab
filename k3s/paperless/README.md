# Paperless-ngx

Paperless-ngx 3.6.3 is pinned to its immutable multi-platform image index. The index was checked to include Linux ARM64. Paperless, PostgreSQL 18, and Valkey 9 stay on `oracle-eduardo-vm`; the Pi nodes do not need outbound feed or document conversion requests. PostgreSQL and Valkey have their own retained VM-local volumes. The Paperless `data`, `media`, `consume`, and `export` volumes also stay on the VM.

## Storage and access

The app is reachable at `https://paperless.home.eduardocouto.dev` from the tailnet. The shared private DNS service maps the name to `rpi-5`; its HTTPS proxy forwards to the Paperless Service. cert-manager uses the existing Cloudflare DNS challenge to obtain the edge certificate. No public application route is created.

`media` is authoritative for original documents, generated archive versions, and thumbnails. PostgreSQL owns metadata and application records. `data` contains Paperless working state and search index. `consume` is the watched inbox and can contain files waiting to be imported. `export` is the native Paperless export used by backup and restore. The initial local-path requests are 40 GiB for media, 40 GiB for export, 10 GiB for consume, 5 GiB for data, 8 GiB for PostgreSQL, and 1 GiB for Valkey. The local-path driver does not impose filesystem quotas or support PVC expansion. Watch root disk use in Grafana. R2 backups are encrypted with restic.

Browser uploads work as soon as the app is ready. Files can also be imported by placing them in `consume`; no SMB, NFS, scanner integration, mail account, or LAN firewall rule is provisioned. Connect a scanner or network share only after choosing the source and its write permissions.

The app creates the initial `admin` superuser from the `paperless-auth` Secret. Retrieve that password in a private terminal:

```bash
sudo k3s kubectl -n paperless get secret paperless-auth -o jsonpath='{.data.admin-password}' | base64 --decode
```

After login, change the generated password and create normal accounts from **Settings → Users & Groups**. Keep the admin account for administration.

## Secrets

Create `paperless-auth` before applying the workload. This command generates distinct passwords and a Paperless signing key without putting their values in command arguments or history:

```bash
k() { sudo k3s kubectl -n paperless "$@"; }
db_admin_password=$(openssl rand -base64 48 | tr -d '\n')
database_password=$(openssl rand -base64 48 | tr -d '\n')
admin_password=$(openssl rand -base64 48 | tr -d '\n')
secret_key=$(openssl rand -base64 64 | tr -d '\n')
printf '%s\n' \
  "postgres-admin-password=$db_admin_password" \
  "database-password=$database_password" \
  "admin-password=$admin_password" \
  "secret-key=$secret_key" |
  k create secret generic paperless-auth --from-env-file=/dev/stdin
unset db_admin_password database_password admin_password secret_key
```

Copy the existing R2 credentials into a distinct Paperless repository Secret. This changes only the restic prefix and never prints credentials:

```bash
sudo k3s kubectl -n miniflux get secret miniflux-r2 -o json |
  jq 'del(.metadata.namespace, .metadata.uid, .metadata.resourceVersion, .metadata.creationTimestamp, .metadata.managedFields)
      | .metadata.name = "paperless-r2"
      | .data.RESTIC_REPOSITORY = (.data.RESTIC_REPOSITORY | @base64d | sub("/miniflux$"; "/paperless") | @base64)' |
  sudo k3s kubectl -n paperless create -f -
```

The R2 token must retain read/write permission to the same private bucket, and the restic password must be saved in the password manager. Do not configure an R2 lifecycle rule that deletes repository objects.

## Deploy and first backup

Apply the app resources, then request the certificate and wait for it before changing the shared HTTPS pod. The CronJob runs daily at 04:05 UTC after the first restore test has passed.

```bash
k() { sudo k3s kubectl "$@"; }
k apply -k k3s/infrastructure/storage
k apply -k k3s/paperless
k -n paperless wait --for=condition=Ready pod -l app=postgres --timeout=300s
k -n paperless wait --for=condition=Ready pod -l app=valkey --timeout=300s
k -n paperless rollout status deployment/paperless --timeout=600s
k apply -f k3s/private-tls/certificates/paperless.yaml
k -n miniflux wait --for=condition=Ready certificate/paperless-home --timeout=300s
k apply -k k3s/private-tls/ingress
```

Connect from Tailscale, retrieve the generated admin password, change it, and upload a harmless test PDF. Wait until it appears in the document list and its body text is searchable. The native exporter includes database records, original files, archive files, thumbnails, and metadata. The backup also saves files still in `consume`. Paperless advises that no document be actively consumed during an export, so run the first backup while intake is idle. `--delete` only reconciles the local export copy to match the current Paperless database; restic snapshots already uploaded to R2 remain intact. The backup Job runs the exporter from the pinned Paperless image with directory consumption disabled. Its only special network permissions are to the Paperless PostgreSQL and Valkey Services. The R2 upload container receives no application or Kubernetes API credentials.

```bash
k -n paperless create job paperless-r2-init --from=cronjob/paperless-backup --dry-run=client -o json |
  jq '.spec.template.spec.initContainers = []
      | del(.spec.template.spec.containers[0].command)
      | .spec.template.spec.containers[0].args = ["--no-cache", "init"]' |
  k create -f -
k -n paperless wait --for=condition=complete job/paperless-r2-init --timeout=180s
k -n paperless create job paperless-r2-first --from=cronjob/paperless-backup
k -n paperless wait --for=condition=complete job/paperless-r2-first --timeout=3600s
k -n paperless logs job/paperless-r2-first -c upload
```

The first restore test passed against a disposable empty PostgreSQL database using the same 3.6.3 image. It restored two canary documents, confirmed OCR content, and verified the original and archive files. The temporary restore namespace and canary documents were removed afterward. For later restore checks, create an isolated Paperless instance from the selected snapshot; never import into the live database. The regular CronJob runs at 04:05 UTC. Schedule it when nobody is uploading or consuming documents. Snapshots are not pruned automatically.

Take a clean baseline snapshot after deployment or a restore test:

```bash
k -n paperless create job paperless-r2-baseline --from=cronjob/paperless-backup
k -n paperless wait --for=condition=complete job/paperless-r2-baseline --timeout=3600s
k -n paperless logs job/paperless-r2-baseline -c upload
```

## Cutover and rollback

There is no old Paperless instance or source data to cut over. First use of the custom HTTPS name is the cutover. Verify the app's internal readiness before enabling the hostname, then complete login and the test-document check over HTTPS after the certificate is ready.

If the app fails before real documents are added, stop using its URL, retain its volumes, and fix or redeploy it. Once documents exist, app rollback keeps the same PostgreSQL, media, data, and consume volumes. Do not attach an older Paperless image to a database after it has run a newer migration. For a database-schema rollback, restore the matching-version R2 export into a separate instance first. Documents created after the last successful R2 snapshot remain in the live PVCs; they are not in that snapshot. Export a fresh backup before replacing those PVCs. Any files waiting in `consume` are separately included in R2, so the same caveat applies to new inbox files after the last successful backup.

## Upgrade rule

Change the Paperless tag and digest together only after reading release notes and checking ARM64. Take and restore-test an export first. Restore it with the same Paperless version that created it; the export includes a database image, and upstream cautions against restoring it into a different version.
