---
audience: operator, maintainer
last-verified: 2026-11-27 @ 8b4fa2c
---

# Forward auth

Forward auth signs people in through Pocket ID before Traefik passes a
request to an app that cannot do OIDC. oauth2-proxy does the sign-in. It is
the `oauth2-proxy` [client](./client.md) of the `public`
[instance](./instance.md).

Only Homepage uses it, on `hub.$HUB_DOMAIN`.

## The request path

1. Traefik's `forward-auth` middleware sends each request's headers to
   oauth2-proxy at `http://127.0.0.1:4180`.
2. With a valid session cookie, oauth2-proxy answers 202, and Traefik passes
   the request on with `X-Auth-Request-User` and `X-Auth-Request-Email`
   added.
3. Without one, oauth2-proxy redirects the browser to Pocket ID. Pocket ID
   sends it back to `/oauth2/callback` on the same host, which a separate
   Traefik router forwards to oauth2-proxy. The `/oauth2` router has the
   longer rule, so it wins over Homepage's router.

The middleware calls the bare root, not `/oauth2/auth`. The root redirects a
browser with no session instead of only answering 401. `upstreams =
static://202` makes the root answer 202 when the session is valid. The files
are `rootfs/etc/traefik/config/oauth2-proxy.yaml` and
`rootfs/etc/oauth2-proxy/oauth2-proxy.cfg`.

## Secrets

The config file holds no secrets.

- The client secret comes from the [secret](./secret.md) credential, through
  `--client-secret-file=%d/client-secret`.
- The cookie key is generated on first boot into
  `/var/lib/oauth2-proxy/cookie-secret`. A stable key keeps people signed in
  across restarts.

## Why oauth2-proxy runs natively

The image copies the static binary from the official image, as it does for
Traefik and Headscale. The service then gets `DynamicUser` and
`LoadCredential` like the other units. A podman container would run as uid
65532 and could not read the root-owned credential files.

## Why Radicale is not behind it

oauth2-proxy can check `Authorization: Basic` against an htpasswd file. But
its 401 has no `WWW-Authenticate` header. CalDAV clients such as iOS and
DAVx5 wait for that challenge before they send credentials, so they would
never prompt. Radicale keeps Traefik `basicAuth` ([operations](../operations.md)).

## Caveats

- Every user of the `public` instance can reach Homepage. No allowed groups
  are set.
- oauth2-proxy fetches OIDC discovery from `https://id.$HUB_DOMAIN` at
  startup, through Traefik, so the image trusts the hub's local CA. If that
  name does not resolve from the hub (`make run` adds it to `/etc/hosts`),
  it exits and systemd restarts it.
