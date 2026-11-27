---
audience: maintainer, operator
last-verified: 2026-11-27 @ 8b4fa2c
---

# Controller

The controller makes an [instance](./instance.md) match its
[client](./client.md) files. One runs per instance as
`pocket-id-controller@<instance>.service`. It is a Gleam program on the
Erlang VM (`pocket-id-controller/`).

## Inputs

| Input                   | Source                                                      |
| ----------------------- | ----------------------------------------------------------- |
| `POCKET_ID_URL`         | `rootfs/etc/pocket-id-controller/<instance>.env`            |
| `HUB_DOMAIN`            | `rootfs/etc/hub.env`, put into the client files             |
| `CLIENTS_DIRECTORY`     | the unit, `/etc/pocket-id-controller/<instance>`            |
| `STATE_DIRECTORY`       | systemd, from `StateDirectory=`                             |
| `$CREDENTIALS_DIRECTORY/api-key` | systemd, from `LoadCredential=` on the instance's `static-api-key` |
| `PAGES_DIRECTORY`       | the unit, `/usr/share/pocket-id-controller/<instance>`      |
| `PAGES_PORT`            | `rootfs/etc/pocket-id-controller/<instance>.env`            |

A missing input stops the program at startup with a message that names it.

The controller talks to Pocket ID over plain HTTP on loopback. So it needs
no certificate and does not depend on Traefik or DNS.

## One pass

For every `*.json` file in `CLIENTS_DIRECTORY`, in name order:

1. Read `id` from the file.
2. `GET /api/oidc/clients/<id>`. On 404, `POST` the file. On 200, `PUT` it.
3. Reconcile the client's [secret](./secret.md).

A failure in one client does not stop the others. The pass succeeds only if
every client succeeded. Every call sends the `X-API-Key` header.

## The loop

After a pass that succeeds, the controller waits five minutes. After a pass
that fails, it logs one line per failed client to stderr and waits ten
seconds. stdout and stderr go to the journal.

The loop is level-triggered. It does not watch for changes; it compares
desired and actual state on every pass. A change made in the admin UI is undone on
the next pass.

## Readiness

The unit is `Type=notify`. After the first pass that succeeds, the controller
sends `READY=1` to `$NOTIFY_SOCKET` from a small Erlang function
(`pocket-id-controller/src/pocket_id_controller_ffi.erl`). The shipment's
`entrypoint.sh` uses `exec`, so the Erlang VM is the unit's main process and
the default `NotifyAccess=main` accepts the message.

Until it is ready, the apps ordered after it wait. `TimeoutStartSec=5min`
bounds that wait. If Pocket ID is still down after five minutes, the unit
fails, systemd restarts it, and the apps start anyway. An app whose secret
file does not exist yet then fails at its credential step.

## Pages

The controller also serves the static files in `PAGES_DIRECTORY` on
`127.0.0.1:$PAGES_PORT` with [mist](https://hex.pm/packages/mist)
(`pocket-id-controller/src/pocket_id_controller/pages.gleam`). Traefik routes
chosen paths of an app's host there, so a page runs on that app's origin. A
path ending in a segment without a dot serves that directory's `index.html`.
Paths with empty, dot-leading or backslash segments get 404; percent escapes
are not decoded. Every file is sent with a CSP that allows only scripts from
the same origin.

| Page                                   | URL                                  | Does                                                                                         |
| -------------------------------------- | ------------------------------------ | -------------------------------------------------------------------------------------------- |
| `public/vikunja/setup/` (`index.html`, `app.js`) | `https://vikunja.$HUB_DOMAIN/setup/` | Makes, lists and deletes a user's Vikunja API key for `/api/v2/mcp`, and shows the setup to copy |
| `public/calendar/setup/` (`index.html`, `app.js`) | `https://calendar.$HUB_DOMAIN/setup/` | Tells users how to add the CalDAV/CardDAV account to their apps, with the basic-auth login the admin shares |
| `public/headscale/setup/` (`index.html`, `app.js`) | `https://headscale.$HUB_DOMAIN/setup/` | Tells users how to join the tailnet with the Tailscale app, signing in through Pocket ID |

Each host's Traefik router adds the host's directory as a prefix
(`addPrefix`), so every app keeps its page at `/setup/`.

The MCP page reads the Vikunja web app's login (`localStorage` `token`), so a
user must be logged in to Vikunja in the same browser. Its keys get every
permission group from `/api/v1/routes` except `tokens`. Vikunja's MCP lists
tools only for API keys, not for login tokens (v2.8.0), which is why the page
exists.

Files are read on every request, so a changed page needs no restart.

## Why a plain loop

The reconcile pass is one recursive function, not an OTP actor tree. Pass
state is rebuilt from Pocket ID and the files each time, so there is nothing
to supervise. The pages listener is mist's own supervisor, linked to the main
process. A crash ends the process and systemd's `Restart=on-failure`
restarts it.

## Sandbox

The unit runs as a `DynamicUser` with `ProtectSystem=strict`. It can write
only its state directory. The syscall filter and other options match the
hub's other units.

## Tests

- `pocket-id-controller/test/` has unit tests for the secret ownership check
  and the pages path resolver. They run in the image build.
- The reconcile pass was tested against a Pocket ID v2.19.2 container: it
  created a client, restored a renamed one, and deleted a secret it did not
  own. Pocket ID accepted the stored secret at its token endpoint.
- **Not verified.** The boot on the VM, including `LoadCredential=`.
