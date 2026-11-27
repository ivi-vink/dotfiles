---
audience: operator, maintainer
last-verified: 2026-11-27 @ 8b4fa2c
---

# Instance

An instance is one Pocket ID process. The image runs one, `pocket-id@public`,
from a template unit (`rootfs/etc/systemd/system/pocket-id@.service`).

| Instance | Origin                    | Listener         | Controller |
| -------- | ------------------------- | ---------------- | ---------- |
| `public` | `https://id.$HUB_DOMAIN`  | `127.0.0.1:1411` | yes        |

An instance reads its settings from `rootfs/etc/pocket-id/<instance>.env`
and keeps its state in `/var/lib/pocket-id/<instance>`.

## One origin, switched by `HUB_DOMAIN`

Pocket ID builds every URL it hands out from `APP_URL`, and passkeys are bound
to that origin. The unit sets `APP_URL=https://id.${HUB_DOMAIN}` from
`/etc/hub.env`. The image bakes `vinkies.net`; `make run` mounts
`local.localhost` over it. Everything else that names the origin follows the
same variable: Traefik's route rules, the apps' issuer URLs and the
[client](./client.md) callback URLs. So the whole sign-in chain moves in one
switch.

Users survive a switch, but a passkey works only under the domain it was
registered at.

## Keys generated on first boot

`ExecStartPre` writes two files into the state directory if they are missing:

- `encryption-key` encrypts Pocket ID's token signing keys.
- `static-api-key` is the admin key the [controller](./controller.md) uses.

Neither is baked into the image, so every deployment gets its own. An
instance only accepts the API key when its env file sets
`STATIC_API_KEY_FILE`. `public.env` sets it.

## The static API user

Pocket ID creates an admin user called "Static API User" the first time a
request uses the static key. Requests with the key act as that user. If the
env file stops setting the key, Pocket ID deletes that user at startup.
