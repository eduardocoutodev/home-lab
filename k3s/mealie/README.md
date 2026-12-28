# Mealie

Open [Mealie](https://mealie.home.eduardocouto.dev/) from a Tailscale-connected device or from **Daily apps** in Homepage. On first startup, sign in with the [upstream initial credentials](https://mealie.io/documentation/getting-started/installation/installation-checklist/#step-4-startup) and replace them in the setup wizard before sharing the URL. Keep public access off in the wizard for private recipes.

Mealie stores its SQLite database and recipe assets on the local `mealie-data` claim. Create and download a full site backup from the admin panel and keep it off the node. To recover on a new claim, restore the ZIP during initial setup or from the admin panel. [Mealie backup and restore guide](https://mealie.io/documentation/getting-started/usage/backups-and-restoring/)
