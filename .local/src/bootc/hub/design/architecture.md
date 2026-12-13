---
audience: everyone
last-verified: 2026-11-27 @ 8b4fa2c
---

# Architecture

The hub is one bootc image. Traefik terminates TLS on ports 80 and 443 and
proxies each host name to a service on loopback. People sign in to the hub's
apps with passkeys through Pocket ID. The hub also serves a blog, the site,
that it rebuilds from git.

**Not built.** The [manager](./primitives/manager.md) and the
[site](./primitives/site.md) are a design. Today the Pocket ID controller runs
alone as `pocket-id-controller@public`.

## The story, top down

An [instance](./primitives/instance.md) is a Pocket ID process. The image runs
one, `public`, at `id.$HUB_DOMAIN`. `HUB_DOMAIN` comes from `/etc/hub.env`:
`vinkies.net` in the image, `local.localhost` under `make run`. The instance
generates its own admin API key on first boot.

Each app that signs people in needs an OIDC client in an instance. A
[client](./primitives/client.md) is a JSON file baked into the image. The file
is the Pocket ID request body itself, with a fixed ID that the app's config
names.

Each client needs a secret. The [secret](./primitives/secret.md) is generated
on the hub, stored in one file per client, and handed to the app as a systemd
credential. No secret is baked into the image or kept in git.

The [controller](./primitives/controller.md) connects these. The Pocket ID
controller runs for the `public` instance. It reads the client files, creates or overwrites each
client in Pocket ID, and makes sure each client has exactly its one secret. It
tells systemd it is ready after the first pass that fully succeeds. The apps
are ordered after it, so they start with their client and secret in place.

Some routes front an app that cannot do OIDC. [Forward
auth](./primitives/forward-auth.md) puts oauth2-proxy in front of those. It is
itself one of the controller's clients.

The [manager](./primitives/manager.md), `hub-ctrl-man`, runs every
controller in one process. Each controller is its own Gleam package. The
Pocket ID controller lives in this repo. The site controller is the root
package of the site's repo, and the image build imports it as a git
dependency. Blogatto and Lustre stay out of the manager's build.

The [site](./primitives/site.md) is a blog at `blog.$HUB_DOMAIN`. The site
controller fetches the site's repo, builds the static pages and the server
with the Gleam toolchain in the image, and publishes a release.
`site.service` serves that release: static files plus Lustre server
components over WebSockets. It runs as its own user with no credentials.

## Who uses which client

| App          | Client ID      | How it signs in                         | Secret read by                 |
| ------------ | -------------- | --------------------------------------- | ------------------------------ |
| Vikunja      | `vikunja`      | Its own OIDC login, next to local users | `clientsecret.file` in config  |
| Headscale    | `headscale`    | Its own OIDC login, with PKCE           | `oidc.client_secret_path`      |
| oauth2-proxy | `oauth2-proxy` | Forward auth for Homepage               | `--client-secret-file`         |
| Vaultwarden  | `vaultwarden`  | Its own OIDC login, with PKCE; master password still unlocks the vault | `SSO_CLIENT_SECRET_FILE` |
| Radicale     | none           | Traefik basicAuth                       | not applicable                 |

All four clients live in the `public` instance. Their issuer is
`https://id.$HUB_DOMAIN`, so each app reaches Pocket ID through Traefik over
the public name. The controller reaches it on loopback instead.

## Boot order

```
pocket-id@public          generates encryption-key and static-api-key
  └─ hub-ctrl-man          Type=notify, ready after the Pocket ID controller's first full pass
       ├─ vikunja                  LoadCredential=client-secret:…/vikunja.secret
       ├─ headscale                LoadCredential=client-secret:…/headscale.secret
       ├─ oauth2-proxy             LoadCredential=client-secret:…/oauth2-proxy.secret
       └─ vaultwarden              LoadCredential=client-secret:…/vaultwarden.secret

site                      starts once /var/lib/site/current exists
site-restart.path         restarts site after each release
```

The apps use `Wants=` and `After=` on the manager, not `Requires=`. Once
the secret files exist, an app still starts when the manager is down. The
site is not ordered after the manager. It serves the last release whether or
not the manager runs.

## Why a controller

Pocket ID returns a client secret only once, in the response that creates
it. Clicking clients together in the admin UI means copying that value into a
sops file by hand, and doing it again on every fresh deployment. The
controller lets the caller choose both the client ID and the secret, so the
image can name the IDs and the hub can keep the secrets. Terraform was ruled
out: it needs a separate run and state outside the image.
