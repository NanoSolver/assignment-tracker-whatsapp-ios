# Private Assignment Sync

Run one isolated instance per owner. The listener stays connected to WhatsApp when your laptop sleeps. Use the web dashboard on iPhone for group selection, deadlines and Web Push. The optional native client handles Calendar and Reminders. No App Store submission is involved.

## Private hosting without a purchased domain

Use a fresh Linux VM with persistent disk and Docker Compose. For Oracle Cloud, select only Always Free eligible resources in your home region, check the cost estimate, and stay within the free allocation. Capacity is limited and idle VMs may be reclaimed. AI usage is separate.

1. Install [Tailscale](https://tailscale.com/download) on the server, iPhone and laptop using the same private network. Enable MagicDNS and HTTPS certificates. Pick a neutral machine name because certificate names are public. Keep inbound ports 80, 443 and 3000 closed to the internet.
2. Follow steps 1–3 below to create a private cloud.env. Leave LISTENER_DOMAIN alone. The helper uses the server's Tailscale DNS name.
3. Instead of step 4, run `sh private-up.sh` from the listener directory on the VM with permission to run Docker and Tailscale Serve. Authorize HTTPS if prompted. This starts only the listener, binds its port to loopback and uses private [Tailscale Serve](https://tailscale.com/docs/features/tailscale-serve). Do not enable Funnel or start the default public Caddy stack.
4. Continue at step 5 with the printed HTTPS address. Keep Tailscale connected to view the dashboard. For updates rerun the helper. To stop, use `tailscale serve --https=443 off` and `docker compose --env-file cloud.env -f compose.yaml -f compose.private.yaml stop listener`.

## Public HTTPS host with your own domain

Use a trusted always-on Linux server with Docker Compose, persistent disk, a DNS name pointing to it and TCP 80/443 reachable. A static site, sleeping function or temporary filesystem cannot run this listener reliably. The supplied Compose setup reserves ports 80 and 443 for Caddy. Never publish Node's port 3000 directly. The default PC mode has no authentication.

1. Clone this repository on the host and change into `listener`. Do not copy your laptop's credentials, .env, auth_info or assignments database to the host.
2. Prepare the cloud-only configuration in a private terminal. Keep the generated token in your password manager.

```sh
umask 077
cp cloud.env.example cloud.env
openssl rand -hex 32
```

3. Edit `cloud.env`. Set LISTENER_DOMAIN to the DNS hostname alone and CLOUD_TOKEN to the generated random value. Enter your own OpenRouter key and time zone. Use a separate capped key for this instance. No fallback account is provided. Restrict the file to the owner with `chmod 600 cloud.env`.
4. Validate silently and start the service.

```sh
docker compose --env-file cloud.env config --quiet
docker compose --env-file cloud.env up -d --build
docker compose --env-file cloud.env ps
```

5. Open the HTTPS address on a second screen. Sign in with the private token, then use WhatsApp → Settings → Linked devices → Link a device to scan the current QR. Choose groups and save. Selection starts empty. Confirm teacher mappings separately. History availability depends on WhatsApp. Export previews transmit the file to this instance. Confirming analysis sends selected message text to the configured AI provider.
6. In iPhone Safari open the same HTTPS address, choose Share → Add to Home Screen, and launch that icon. Sign in and tap Enable alerts. Confirm the test notification arrives. New future deadlines and revisions trigger generic notifications. There is no continuous background web polling on iOS. Open the dashboard to refresh. Use Turn off to unsubscribe before signing out. Sessions expire after seven days or on a server restart. Subscriptions remain until removed or expired.
7. In the updated xtool app use Settings → PC or private cloud. Enter the HTTPS origin without a trailing path, save the listener token in Keychain and tap Sync. The OpenRouter key is separate. The Home Screen web app works independently of native signing and cannot write directly to EventKit.

## Operations and privacy

The volume holds linked-device credentials, message excerpts, group metadata, teacher mappings, VAPID keys and push subscriptions. Anyone administering the machine or its backups can potentially read those files and process environment variables. Use a private host, protected disk and backups. Never let untrusted people share an instance. The web token grants full owner access. For a new owner create an independent stack with separate secrets, hostname, ports or reverse proxy and volume.

If a device is lost, unlink the cloud session in WhatsApp, rotate secrets and remove stored subscriptions. To disable cloud processing, stop the containers with `docker compose --env-file cloud.env down`. This retains the volume. Keep only one active processor per group to avoid duplicate AI charges. Stop the PC listener after verifying the cloud copy. The PC and server do not replicate old state.

For upgrades, back up the protected volume, pull updates and rerun the build command. Never commit cloud.env, logs, QR codes or backups.
