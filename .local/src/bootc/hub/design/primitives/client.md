---
audience: operator, maintainer
last-verified: 2026-11-27 @ 8b4fa2c
---

# Client

A client is one OIDC client in an [instance](./instance.md). It is defined by
one JSON file in `rootfs/etc/pocket-id-controller/<instance>/`.

## The file is the request body

The file is sent unchanged to Pocket ID. It is the body of `POST
/api/oidc/clients` when the client is missing and of `PUT
/api/oidc/clients/<id>` when it exists. Pocket ID ignores `id` in a `PUT`.
The fields are those of `OidcClientCreateDto` in Pocket ID's
`backend/internal/dto/oidc_dto.go`.

```json
{
  "id": "headscale",
  "name": "Headscale",
  "callbackURLs": ["https://headscale.${HUB_DOMAIN}/oidc/callback"],
  "pkceEnabled": true
}
```

Only `id` and `name` are required. `id` is 2 to 128 characters of letters,
digits, `.`, `_` and `-`. The [controller](./controller.md) only reads `id`;
it never parses or re-encodes the rest. It does replace the text
`${HUB_DOMAIN}` with `$HUB_DOMAIN` from `/etc/hub.env` before sending the file,
so the URLs follow the [instance](./instance.md)'s origin.

## The file is the whole truth

`PUT` replaces the whole client. A field missing from the file is reset to
its default on the next pass, whatever was set in the admin UI. To keep a
setting, put it in the file. The controller overwrites a client on every pass,
so a change made in the UI lasts at most five minutes.

## Fixed IDs

The caller chooses the client ID, and the ID can never change after the
client is created. So the app's config names its client ID directly, for
example `client_id: headscale` in `rootfs/etc/headscale/config.yaml`. Only
the [secret](./secret.md) is created on the hub.

## The clients

| File                       | Callback URL                                         | PKCE |
| -------------------------- | ---------------------------------------------------- | ---- |
| `public/vikunja.json`      | `https://vikunja.${HUB_DOMAIN}/auth/openid/pocketid` | no   |
| `public/headscale.json`    | `https://headscale.${HUB_DOMAIN}/oidc/callback`      | yes  |
| `public/oauth2-proxy.json` | `https://hub.${HUB_DOMAIN}/oauth2/callback`          | no   |
| `public/vaultwarden.json`  | `https://vault.${HUB_PRIVATE_DOMAIN}/identity/connect/oidc-signin` | yes |

Vikunja's callback ends in its provider key, `pocketid`, from
`rootfs/etc/vikunja/config.yml`. The two must match.
Its second callback, `https://vikunja.${HUB_DOMAIN}/setup/`, is the
assistant-key page ([controller](./controller.md#pages)): it logs the user in
through Pocket ID itself and hands the code to Vikunja's callback API, so the
login comes back to the page instead of into the Vikunja app.

## Adding a client

1. Add `<id>.json` to the instance's directory.
2. Point the app at issuer `https://id.${HUB_DOMAIN}` and client ID `<id>`:
   `EnvironmentFile=/etc/hub.env` in its unit, with the URL on the command
   line (systemd expands variables there, not in `Environment=`).
3. Give the app's unit
   `LoadCredential=client-secret:/var/lib/pocket-id-controller/public/<id>.secret`
   and `Wants=`/`After=pocket-id-controller@public.service`. Under the
   [manager](./manager.md) design this becomes `hub-ctrl-man.service`.
4. Make the app read its secret from `$CREDENTIALS_DIRECTORY/client-secret`.

## What is not managed

- **Not built.** Removing a file does not delete the client from Pocket ID.
  Delete it in the admin UI.
- **Not built.** Allowed user groups are not set, so every user of the
  instance can sign in to every client. Pocket ID sets them with `PUT
  /api/oidc/clients/<id>/allowed-user-groups`, which takes group IDs, not
  names.
- Logos are not uploaded. `hasLogo` is reset by each `PUT` unless the file
  sets it.
