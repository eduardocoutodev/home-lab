# Miniflux backups to Cloudflare R2

The CronJob takes a PostgreSQL custom-format dump and sends it to R2 in an encrypted restic repository. It runs daily at 03:25 UTC. The database role can read Miniflux data without using the PostgreSQL administrator credential.

## Set up R2

1. In Cloudflare, open **R2 Object Storage**, create a private Standard bucket such as `home-lab-backups`, and leave public access disabled.
2. Open **Manage API Tokens** and create an account R2 token with **Object Read & Write** scoped to this bucket. Copy the **Access Key ID**, **Secret Access Key**, and **S3 API endpoint** from the dashboard. Use the exact endpoint displayed there, including its jurisdiction if applicable.
3. Generate an independent restic repository password and save it in your password manager alongside the endpoint and bucket name. The password is required to restore the encrypted backups.

Enter the values on the control plane in a private Bash terminal. This creates the Kubernetes Secret without putting credential values in shell history or passing them as command-line arguments.

```bash
k() { sudo k3s kubectl -n miniflux "$@"; }
read -rp 'R2 S3 API endpoint (https://...): ' r2_endpoint
read -rp 'R2 bucket name: ' r2_bucket
read -rsp 'R2 Access Key ID: ' r2_access_key; printf '\n'
read -rsp 'R2 Secret Access Key: ' r2_secret_key; printf '\n'
read -rsp 'Restic repository password: ' r2_restic_password; printf '\n'
printf '%s\n' \
  "RESTIC_REPOSITORY=s3:${r2_endpoint%/}/$r2_bucket/miniflux" \
  "AWS_ACCESS_KEY_ID=$r2_access_key" \
  "AWS_SECRET_ACCESS_KEY=$r2_secret_key" \
  "AWS_DEFAULT_REGION=auto" \
  "RESTIC_PASSWORD=$r2_restic_password" |
  k create secret generic miniflux-r2 --from-env-file=/dev/stdin
unset r2_endpoint r2_bucket r2_access_key r2_secret_key r2_restic_password
```

## First snapshot

When bringing up a new cluster, set `suspend: true` in the CronJob before applying the backup resources from the repository root. If the R2 prefix is new, initialize it once with the pinned restic image from the CronJob.

```bash
sudo k3s kubectl apply -k k3s/miniflux/backup
k create job miniflux-r2-init --from=cronjob/miniflux-backup --dry-run=client -o json |
  jq '.spec.template.spec.containers |= map(select(.name == "upload"))
      | del(.spec.template.spec.containers[0].command)
      | .spec.template.spec.containers[0].args = ["--no-cache", "init"]' |
  k create -f -
k wait --for=condition=complete job/miniflux-r2-init --timeout=120s
k create job miniflux-r2-first --from=cronjob/miniflux-backup
k wait --for=condition=complete job/miniflux-r2-first --timeout=180s
k logs job/miniflux-r2-first -c upload
```

From a trusted recovery machine configured with the same restic repository and R2 credentials, download `/backup/miniflux.dump` from the snapshot with `restic dump latest /backup/miniflux.dump`. Redirect stdout to a restricted file. Restore it using the separate-database procedure in the [Miniflux guide](../README.md#test-recovery) and check the app. Once verified, set `suspend: false` in the CronJob manifest and apply it. Decide on snapshot retention before enabling pruning. An R2 lifecycle rule that deletes objects by age can break the repository.
