---
audience: maintainer, operator
last-verified: not built
---

# Site

The site is a blog with static files such as a CV, served at
`https://blog.$HUB_DOMAIN`. Its source is a git repo, separate from this
one. For now that repo is local ([local repo](#local-repo)). The hub rebuilds it from that repo
whenever the repo changes. The site controller does the rebuild and the
[manager](./manager.md) runs it. `site.service` serves the result.

**Not verified.** The site has not been built or served on the VM.

## The site repo

The repo holds two Gleam packages, both with the Erlang target:

| Package           | Where       | Dependencies                     | Imported by                     |
| ----------------- | ----------- | -------------------------------- | ------------------------------- |
| `site_controller` | repo root   | stdlib, simplifile, a shell-out  | the manager, at image build     |
| `site`            | `site/`     | Blogatto, Lustre, mist           | nothing; built on the hub       |

The controller sits at the root because a Gleam git dependency is the
package at the root of the repo. Gleam compiles only the root's `src/`, so
the manager's build never sees `site/` or its dependencies.

**Not verified.** Gleam has no option to take a git dependency from a
subdirectory. If one exists, the two packages can sit side by side instead.

`site_controller` exports `new`, the
[controller contract](./manager.md#the-controller-contract). The `site`
package provides three things:

| Module       | Does                                                                                  |
| ------------ | ------------------------------------------------------------------------------------- |
| `site/build` | `main` runs [Blogatto](https://hexdocs.pm/blogatto/) and writes the static site to `dist/` |
| `site`       | `main` is the server: static files from `dist/` plus Lustre server components          |
| `static/`    | Files Blogatto copies into `dist/` as they are, such as `cv.pdf`                       |

Blogatto turns Markdown posts, Lustre page views, feeds and the sitemap into
plain HTML. Blogatto already depends on Lustre and mist. The `site` package
still lists both in its `gleam.toml`, because it imports them directly and
Gleam warns about importing a transitive dependency. The ranges must stay
inside Blogatto's. A page that needs live state embeds a
[Lustre server component](https://hexdocs.pm/lustre/lustre/server_component.html).
The browser loads Lustre's small client runtime and opens a WebSocket to the
server. The component's state and its `update` run on the server.

The server is `site.main`, because an Erlang shipment's `entrypoint.sh run`
starts the root module. It is one [mist](https://hex.pm/packages/mist)
listener on `127.0.0.1:$PORT`. It serves files from `$DIST_DIRECTORY` and
the component WebSockets under `/ws/`. Lustre's client runtime is served
from Lustre's `priv` directory, so it always matches the server's Lustre
version.

So everything the site runs comes from the repo and is built by the Gleam
toolchain on the hub. The image holds none of the site's code except the
controller.

## The controller pass

The site controller's inputs:

| Input                 | Source                                                     |
| --------------------- | ---------------------------------------------------------- |
| `SITE_REPO`           | `rootfs/etc/hub-ctrl-man/site.env`, the repo's URL         |
| `SITE_REF`            | `rootfs/etc/hub-ctrl-man/site.env`, the branch to follow   |
| `SITE_WORK_DIRECTORY` | the unit, `/var/lib/hub-ctrl-man/site`                     |
| `SITE_DIRECTORY`      | the unit, `/var/lib/site`                                  |

One pass:

1. `git fetch --depth 1 $SITE_REPO $SITE_REF` into `checkout/` in the work
   directory. The first pass runs `git init` first. The checkout is a
   subdirectory so that `git clean` never touches Gleam's cache next to it.
2. Read the commit with `git rev-parse FETCH_HEAD`.
3. If it equals `/var/lib/site/revision` and that release still exists, the
   pass is done.
4. If it equals `failed-revision` in the work directory, the pass is done. A
   commit that failed to build is not retried until a new commit arrives.
5. Check out the commit with `--force` and run `git clean -ffdx -e
   /site/build`. Keeping `site/build/` keeps Gleam's incremental compile.
6. In `site/`, run `gleam run -m site/build`, then `gleam export
   erlang-shipment`.
7. Copy the shipment and `dist/` into a new release and switch to it
   ([releases](#releases)).

If step 6 fails, the controller writes the commit to `failed-revision`,
returns its output's last lines as the error, and leaves the running site
alone. Each command runs with a 15 minute limit. The limit kills only the
command itself, so an `erl` that `gleam` started can outlive it. Gleam's
package cache lives under the work directory through `XDG_CACHE_HOME`.

The build needs `rebar3` on `PATH` as well as `gleam`. Blogatto and mist pull
in Erlang packages, `fs` and `hpack_erl`, that build with rebar3.

The build inherits the manager's environment. `site/build` reads
`HUB_DOMAIN` from it for the absolute URLs in the feed and sitemap.

**Not verified.** Gleam honours `XDG_CACHE_HOME` on Linux. On macOS it
ignores it and uses `~/Library/Caches`.

One pass does the build and the copy in order, so the next build never
touches the checkout while a copy is still reading it.

The pass compares commits, not files. It is level-triggered like the
[Pocket ID controller](./controller.md#one-pass): a lost release directory or
a missing `revision` file causes a rebuild on the next pass.

## Releases

The controller writes to `/var/lib/site`:

```
/var/lib/site/
  releases/<commit>/server/   the erlang-shipment
  releases/<commit>/dist/     the static site
  current -> releases/<commit>
  revision                    the commit that current points to
```

It builds the release, then renames a new `current` symlink over the old
one, then writes `revision` through a temporary file and a rename. It keeps
the previous release and deletes older ones. Releases are copied with `cp
-R`, because Gleam's simplifile copies drop the executable bit on
`entrypoint.sh`.

`rootfs/usr/lib/tmpfiles.d/site.conf` creates `/var/lib/site` with mode 2750,
owned by `hub-ctrl-man` with group `site`. The setgid bit gives every file
and directory below it group `site`. The manager's `UMask=0027` makes them
group-readable. So `site.service` can read the releases and nothing else of
the manager's. This was tested in an AlmaLinux bootc 10 container.

## Serving

`site.service` runs `/var/lib/site/current/server/entrypoint.sh run` as the
static user `site`, with `DIST_DIRECTORY=/var/lib/site/current/dist` and
`PORT=1413`. It reads nothing else on the hub. It has no credentials and
cannot reach the Pocket ID admin key or any client secret. It runs code
pulled from git, which is why it is not a child of the manager.
`ConditionPathExists=/var/lib/site/current` keeps it from failing at boot
before the first build.

`site-restart.path` watches `/var/lib/site/revision` with `PathChanged=`. A
change starts `site-restart.service`, a oneshot that runs `systemctl restart
site.service`. So the manager never needs the right to restart a unit.

The image, the manager and the controller agree on this interface: the
paths under `/var/lib/site`, the `hub-ctrl-man` user and `site` group, and
the `revision` file as the restart signal.

A restart drops every open component WebSocket. The static pages keep
working through `current` while the server restarts.

`PathChanged=` also fires when a file is renamed over the watched path. This
was tested in an AlmaLinux bootc 10 container with systemd 257.

**Not verified.** Lustre's client runtime reconnects after the server
restarts. If it does not, a reader reloads the page.

Traefik routes `Host(blog.$HUB_DOMAIN)` to `127.0.0.1:1413`
(`rootfs/etc/traefik/config/site.yaml`). Traefik passes WebSocket upgrades
through without extra config. The site has no sign-in, so it has no
[client](./client.md). Its Let's Encrypt certificate needs a public DNS
record for `blog.$HUB_DOMAIN`. Homepage links to the site.

## Git credential

The repo is public, so the controller needs no credential and none is in
`secretfs/`. If the repo becomes private, three changes are needed:

1. Put a fine-grained, read-only token in
   `secretfs/etc/hub-ctrl-man/site-git-token`. `hub-secrets.service`
   decrypts it at boot.
2. Give `hub-ctrl-man.service`
   `LoadCredential=site-git-token:/etc/hub-ctrl-man/site-git-token`.
3. Make git read it through a `GIT_ASKPASS` script that prints
   `$CREDENTIALS_DIRECTORY/site-git-token`.

The image build would also need the token, through a build secret in the
manager's build stage, because the controller is a git dependency there.

## Local repo

For now the site repo is local, at `~/.local/src/site` on the build machine.
`hub-ctrl-man/gleam.toml` names it by that path as a `file://` URL, because
Gleam takes no relative git URLs. `make build` passes the repo as the build
context `site`. The build stage mounts it and points the URL at the mount
with git's `url.<base>.insteadOf`. Gleam fetches git dependencies with git,
so it follows that setting (`Containerfile`).

The hub cannot reach the build machine. So `make run` and `compose.yaml`
mount the repo read-only at `/var/srv/site`, and `SITE_REPO` defaults to
`file:///var/srv/site`. Podman cannot mount through the image's `/srv`
symlink, so the path is `/var/srv`. The mount is owned by another user, and
git refuses such a repo. So `site.env` marks it as a `safe.directory`
through `GIT_CONFIG_COUNT`. `SITE_REPO` in the `Makefile` overrides the
repo's path.

A real deployment needs a `SITE_REPO` the hub can reach, and a `gleam.toml`
URL the build can reach.

## Why rebuild on the hub

A post should go live without an image build and a bootc update. So content
and server code follow the branch. Only the controller is pinned in the
image, and it changes rarely.

The cost is the Gleam toolchain, `rebar3` and `git` in the image, and a
rebuild that depends on GitHub and hex.pm being up
([erlang-runtime](../enablers/erlang-runtime.md)). When either is down, the
build fails and the old release keeps serving.

## What is not managed

- **Not built.** No webhook. A push goes live within five minutes, on the
  next pass.
- **Not built.** No rollback command. To roll back, revert the commit in the
  repo.
- The site keeps no data. Nothing under `/var/lib/site` is backed up; the
  next pass rebuilds it.
