# TREK

Open [TREK](https://trek.home.eduardocouto.dev/) from a Tailscale-connected device or from **Daily apps** in Homepage. TREK creates an initial administrator with a random password. On first startup, use `kubectl -n trek logs deployment/trek` to retrieve the credentials, then change the password after signing in. [TREK first-time setup](https://github.com/liketrek/TREK/wiki/Quick-Start)

TREK keeps SQLite and generated keys on `trek-data` and attachments on `trek-uploads`. Create and download a full backup under **Admin → Backup** and keep the ZIP off the node. That archive includes the database, uploads and the encryption key. Restore the ZIP from the same screen on a replacement instance. [TREK backup and restore guide](https://github.com/liketrek/TREK/wiki/Backups)
