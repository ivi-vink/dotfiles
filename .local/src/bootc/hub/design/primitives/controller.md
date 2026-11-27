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

## Why a plain loop

The program is one recursive function, not an OTP actor tree. Pass state is
rebuilt from Pocket ID and the files each time, so there is nothing to
supervise. A crash ends the process and systemd's `Restart=on-failure`
restarts it.

## Sandbox

The unit runs as a `DynamicUser` with `ProtectSystem=strict`. It can write
only its state directory. The syscall filter and other options match the
hub's other units.

## Tests

- `pocket-id-controller/test/` has unit tests for the secret ownership check.
  They run in the image build.
- The reconcile pass was tested against a Pocket ID v2.19.2 container: it
  created a client, restored a renamed one, and deleted a secret it did not
  own. Pocket ID accepted the stored secret at its token endpoint.
- **Not verified.** The boot on the VM, including `LoadCredential=`.
