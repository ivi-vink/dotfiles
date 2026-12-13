---
audience: maintainer, operator
last-verified: not built
---

# Manager

The manager is `hub-ctrl-man`, one Gleam program on the Erlang VM that runs
every [controller](./controller.md) on the hub. It runs as
`hub-ctrl-man.service`. Its source is `hub-ctrl-man/`.

The program is built. **Not built.** The image still runs
`pocket-id-controller@public.service`, which is the Pocket ID controller with
its own loop.

The idea comes from Kubernetes' controller-runtime: one manager process, many
controllers, each a level-triggered reconcile loop. The hub keeps only that
idea. There is no API server, no watch, no cache and no work queue. Each
controller reads its desired state from files or git and its actual state
from the system it manages, on every pass.

## Packages

Each controller is its own Gleam package. The manager imports them as
dependencies in `hub-ctrl-man/gleam.toml`:

| Package                | Source                                   | How it is imported                          |
| ---------------------- | ---------------------------------------- | ------------------------------------------- |
| `pocket_id_controller` | `pocket-id-controller/` in this repo     | path dependency, `../pocket-id-controller`  |
| `site_controller`      | the root of the site's repo              | git dependency on its `main` branch         |

`manifest.toml` pins the git dependency's commit. Bumping the site controller
means running `gleam update site_controller` in `hub-ctrl-man/` and
rebuilding the image. A new post does not need that. The [site](./site.md)
rebuilds content and server code from the repo at runtime.

**Not built.** The site's GitHub repo. The git URL is a local checkout,
`file:///Users/ivi/.local/src/site`, because Gleam does not accept a relative
git URL. The image build cannot reach that path.

The controller packages are libraries. They have no `main`, do not send
`sd_notify` and do not loop. The manager owns all three.

All packages resolve into one `manifest.toml`. So a controller package
keeps its dependencies small. The site's own package, with Blogatto and
Lustre, is not a dependency of the manager. The manager imports only the
site's controller package ([site](./site.md#the-site-repo)), and the site is
built on the hub at runtime.

## The controller contract

A controller package exports one function:

```gleam
pub fn new() -> Result(fn() -> Result(Nil, List(String)), String)
```

`new` reads the controller's inputs from the environment and starts anything
the controller serves. It returns `Error` with a message that names a missing
input. It returns `Ok` with the reconcile function.

The reconcile function does one full pass. `Ok(Nil)` means the actual state
matched or was made to match. `Error` carries one line per failure.

The contract uses only standard Gleam types. So the site repo does not depend
on the hub repo, and no shared package is needed.

## What the manager adds

`hub-ctrl-man/src/hub_ctrl_man.gleam` lists the controllers with the settings
the manager owns:

| Controller  | Interval | Retry | Gates readiness |
| ----------- | -------- | ----- | --------------- |
| `pocket-id` | 5 min    | 10 s  | yes             |
| `site`      | 5 min    | 1 min | no              |

The manager calls every `new` before it starts any loop. A `new` that returns
`Error` stops the program with exit status 1. The message goes to stderr,
prefixed with the controller's name.

## The loops

Each controller runs in its own process. After a pass that succeeds, it waits
its interval. After a pass that fails, it logs each line to stderr, prefixed
with the controller's name, and waits its retry delay. stdout and stderr go
to the journal.

Separate processes keep a slow pass from delaying another controller. A site
build can take minutes. The Pocket ID pass must not wait for it.

## Readiness

The unit is `Type=notify`. The manager sends `READY=1` once every controller
that gates readiness has had one pass that succeeds. The site does not gate
it, so a slow or failing build never delays the apps that wait for their
client secrets. The manager also prints `ready` to stdout. The `sd_notify`
FFI is in `hub-ctrl-man/src/hub_ctrl_man_ffi.erl`.

`TimeoutStartSec=5min` and the apps' ordering stay as
[controller](./controller.md#readiness) describes.

## Failure

The controller processes are linked to the main process. A crash in any of
them ends the VM, and systemd's `Restart=on-failure` restarts the unit. All
state is rebuilt on the next pass, so there is nothing to supervise. An OTP
supervisor tree would add restart bookkeeping for no gain.

## The unit

`hub-ctrl-man.service` replaces `pocket-id-controller@.service`. It keeps the
Pocket ID controller's paths, so no app unit changes:

- `EnvironmentFile=` loads `/etc/hub.env`,
  `/etc/pocket-id-controller/public.env` and `/etc/hub-ctrl-man/site.env`.
- `LoadCredential=api-key:/var/lib/pocket-id/public/static-api-key` stays.
- `StateDirectory=pocket-id-controller/public hub-ctrl-man` keeps the client
  secrets where the apps' `LoadCredential=` lines look. With two entries,
  `$STATE_DIRECTORY` becomes a colon list. So each controller gets its
  directory from its own variable: `SECRETS_DIRECTORY` for Pocket ID and
  `SITE_WORK_DIRECTORY` for the site.

- `ReadWritePaths=/var/lib/site` lets the site controller publish releases.

The unit runs as the static user `hub-ctrl-man` from
`rootfs/usr/lib/sysusers.d/hub-ctrl-man.conf`, not as a `DynamicUser`. The
site's release directory is shared with `site.service` through the `site`
group, and `tmpfiles.d` can only name a static user
([site](./site.md#releases)). `UMask=0027` makes released files readable by
that group. The state directories stay mode 0700, so the group cannot reach
the client secrets.

**Not verified.** systemd moves `/var/lib/private/pocket-id-controller` back
to `/var/lib/pocket-id-controller` and re-owns it when `DynamicUser=` is
turned off. If that fails, the controller writes new secrets and the apps
need one restart ([secret](./secret.md#rotation-and-loss)).

The sandbox options stay as they are. The site build adds outbound HTTPS to
GitHub and hex.pm, which `RestrictAddressFamilies=` already allows.

## Adding a controller

1. Write a Gleam package with `new` as above.
2. Add it to `hub-ctrl-man/gleam.toml` and to the list in
   `hub_ctrl_man.gleam`, with an interval, a retry delay and whether it gates
   readiness.
3. Add its inputs to an env file that the unit loads.
4. Add the directories it writes to the unit.
