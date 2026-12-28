# Home Assistant

Home Assistant Container runs on `rpi-5`. It shares the Pi's network so it can reach devices on `192.168.1.0/24` and use LAN discovery. The `home-assistant-config` claim stores `/config` on that Pi. Home Assistant Container supports integrations and automations. Home Assistant OS apps require a Home Assistant OS installation. [Home Assistant Container documentation](https://www.home-assistant.io/installation/linux/#install-home-assistant-container)

## Open Home Assistant

From a Tailscale-connected device, open [Home Assistant](https://home-assistant.home.eduardocouto.dev/) and create the owner account. The same link is under **Daily apps** in Homepage. You can also use a temporary loopback tunnel from a machine with cluster access.

```bash
sudo k3s kubectl -n home-assistant port-forward deployment/home-assistant 8123:8123
```

With the tunnel running, open `http://127.0.0.1:8123/`.

The [private HTTPS proxy](../private-tls/README.md) connects to Home Assistant over loopback on `rpi-5`. The running instance trusts that proxy. For a fresh install, complete onboarding through the temporary tunnel. In **Settings → System → Network → HTTP server → Reverse proxy**, enable **Trust X-Forwarded-For** and add `127.0.0.1/32` to **Trusted proxies**. Apply the change and confirm it from the HTTPS URL. [Home Assistant HTTP server documentation](https://www.home-assistant.io/integrations/http/)

## Add the devices

In Home Assistant, go to **Settings → Devices & services → Add integration**. Enter any account credentials in the setup screen.

- **Mitsubishi Electric AC**. Choose **MELCloud Home** and sign in with the account that already has the AC registered. Home Assistant controls it through the Mitsubishi cloud. [MELCloud Home documentation](https://www.home-assistant.io/integrations/melcloud_home/)
- **Tapo smart plug**. Choose **TP-Link Smart Home** and authenticate with your TP-Link account. If the plug is missing from Discovered, enter its LAN IP from the router's device list. If the plug rejects the connection, check **Tapo Lab → Third-Party Compatibility** in the Tapo app. The integration controls the plug over the LAN. [TP-Link Smart Home documentation](https://www.home-assistant.io/integrations/tplink/)

After pairing, verify that the plug's switch and the AC's climate controls appear in Home Assistant.

## Back up and restore

Use **Settings → System → Backups** to create and download a backup. Keep the backup and its emergency kit away from the Pi. If the Pi or its disk fails, start Home Assistant with a fresh claim on a working LAN node and upload the backup during onboarding. [Home Assistant backup documentation](https://www.home-assistant.io/common-tasks/general/#backups)
