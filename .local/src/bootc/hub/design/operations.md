---
audience: maintainer
last-verified: 2026-11-27 @ 8b4fa2c
---

# Operations

Parts of the hub that are real config but neither a primitive nor an enabler
of one. Each gets one line and a pointer to its files. If one starts to
depend on a primitive, give it a doc under `enablers/`.

- **Traefik**: terminates TLS and routes host names to loopback services. A
  longer rule wins, so `Host && PathPrefix` routers beat a bare `Host` router
  on the same host (`rootfs/etc/traefik/`).
- **Tailnet-only routes**: the hub joins its own Headscale as node `hub`
  (`hub-tailnet-join.service`), and MagicDNS answers `vault.$HUB_PRIVATE_DOMAIN`
  with its tailnet address (`dns.extra_records_path`). Traefik's `tailnet-only`
  ipAllowList returns 403 to every other source. Its Let's Encrypt
  certificate comes from HTTP-01 on port 80, the name's only public route
  (`rootfs/etc/traefik/config/vaultwarden.yaml`, `rootfs/etc/traefik/traefik.yaml`).
- **Radicale basic auth**: Traefik's `basicAuth` middleware checks the
  bcrypt users and sets `X-Remote-User`, which Radicale trusts. It stays
  outside forward auth because CalDAV clients wait for a `WWW-Authenticate`
  challenge and oauth2-proxy does not send one
  (`rootfs/etc/traefik/config/radicale-middleware-chain.yaml`).
- **Homepage**: the dashboard, run in podman and seeded into
  `/var/lib/homepage` on boot (`rootfs/etc/systemd/system/homepage.service`).
- **Backups**: duplicity sends `/var/lib/radicale`, `/var/lib/vikunja` and
  `/var/lib/vaultwarden` to
  Exoscale SOS daily, encrypted to the YubiKey's gpg subkey (baked by
  `make backup-key`). Pocket ID, controller and site state are not backed up.
  The site is rebuilt from git on the next pass ([site](./primitives/site.md)). A lost secret
  file is regenerated, as [secret](./primitives/secret.md) describes; a lost
  Pocket ID instance loses its users and passkeys
  (`secretfs/etc/duplicity/backup.env`; compose backs up to RustFS instead).
- **DNS after a redeploy**: the Exoscale resolvers the hub gets from DHCP
  cache records, and kept answering `id.vinkies.net` with the old hub's
  address after the record moved. Until the cache expires, point the live
  connection at public resolvers. The change is runtime only: the saved
  profile is untouched, and `nmcli device reapply ens3` or a reboot undoes it.

  ```
  nmcli device modify ens3 ipv4.ignore-auto-dns yes ipv4.dns "9.9.9.9 1.1.1.1"
  ```
- **Image build**: `make build` builds the image. `secretfs/` goes in
  sops-encrypted; `hub-secrets.service` decrypts it at boot with the age key
  at `/etc/hub/age.key`, which `make install-age-key` puts on the host
  (`Makefile`).
