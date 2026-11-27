---
audience: operator, maintainer
last-verified: 2026-11-27 @ 8b4fa2c
---

# Instance

An instance is one Pocket ID process. The image runs two from one template
unit, `pocket-id@public` and `pocket-id@local`
(`rootfs/etc/systemd/system/pocket-id@.service`).

| Instance | Origin                       | Listener         | Controller |
| -------- | ---------------------------- | ---------------- | ---------- |
| `public` | `https://id.vinkies.net`     | `127.0.0.1:1411` | yes        |
| `local`  | `https://id.local.localhost` | `127.0.0.1:1412` | no         |

Each instance reads its settings from `rootfs/etc/pocket-id/<instance>.env`
and keeps its state in `/var/lib/pocket-id/<instance>`.

## Why two instances

Pocket ID builds every URL it hands out from `APP_URL`, and passkeys are bound
to that origin. A passkey registered at one origin does not work at the other.
So each origin needs its own instance, with its own users.

## Keys generated on first boot

`ExecStartPre` writes two files into the state directory if they are missing:

- `encryption-key` encrypts Pocket ID's token signing keys.
- `static-api-key` is the admin key the [controller](./controller.md) uses.

Neither is baked into the image, so every deployment gets its own. An
instance only accepts the API key when its env file sets
`STATIC_API_KEY_FILE`. Only `public.env` sets it.

## The static API user

Pocket ID creates an admin user called "Static API User" the first time a
request uses the static key. Requests with the key act as that user. If the
env file stops setting the key, Pocket ID deletes that user at startup.

## Adding a controller to `local`

**Not built.** It needs three things: `rootfs/etc/pocket-id-controller/local.env`
with `POCKET_ID_URL=http://127.0.0.1:1412`, a `local/` directory of
[client](./client.md) files, and `STATIC_API_KEY_FILE` in `local.env` for
Pocket ID. Then enable `pocket-id-controller@local` in the Containerfile.
