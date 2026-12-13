---
audience: maintainer
enables: [manager, site]
last-verified: 2026-11-27 @ 8b4fa2c
---

# Erlang runtime

The [manager](../primitives/manager.md) and its controllers are Gleam
compiled to Erlang. The image needs an Erlang runtime to run them and a Gleam
compiler to build them. The [site](../primitives/site.md) is rebuilt on the
hub, so the image also carries the Gleam toolchain at runtime.

## Build

A build stage, `FROM ghcr.io/gleam-lang/gleam:v1.19.2-erlang-alpine`, builds
`hub-ctrl-man/`. It copies `pocket-id-controller/` in too, because the
manager imports the Pocket ID package by path. It runs `apk add git` first,
because the site controller is a git dependency
([site](../primitives/site.md#local-repo)). It runs `gleam test` in both
packages and then `gleam export erlang-shipment`. The output is BEAM files
plus `entrypoint.sh`. The image copies it to `/usr/lib/hub-ctrl-man/`.
`manifest.toml` pins the Hex dependencies and the git commit.
`.containerignore` keeps the local `build/` directories out of the build
context.

## Toolchain at runtime

The site controller runs `gleam` on the hub. The image adds three things for
it:

- `gleam` from the build image's `/bin/gleam`. It is a static binary, so it
  runs on EL10 unchanged.
- `rebar3` from the build image's `/usr/local/bin/rebar3`, to `/usr/bin`,
  because the image turns `/usr/local` into a link to `/var`. It is an
  escript, so it runs on the installed Erlang. Gleam needs it for Erlang packages
  such as mist's `hpack_erl`.
- `git-core`, installed with dnf, for the fetch.

Copying `gleam` from the build image keeps the image build and the hub's
rebuild on the same Gleam version. A site built on the hub is compiled by
the hub's own OTP, so the version rule below does not apply to it.

## Runtime

Neither AlmaLinux 10 nor EPEL 10 packages Erlang. The image installs
RabbitMQ's zero-dependency Erlang RPM for el10 instead. The Containerfile
pins its URL and SHA-256, in `ERLANG_RPM` and `ERLANG_SHA256`. The RPM needs
only glibc, OpenSSL and the other base libraries.

## Version rule

BEAM files run on the OTP version they were compiled with or a newer one. So
the build image's OTP major must not be newer than the RPM's. Both are OTP 29
today. When you bump either, check the other: run `erl -noshell -eval
'io:format("~s~n",[erlang:system_info(otp_release)]),halt().'` in the
build image.

## Why not a single binary

Gleam's JavaScript target with `deno compile` would give one static binary,
like the hub's Go services. It would lose OTP and `gleam_httpc`, and the
controller would need a different HTTP client and a different way to send
`sd_notify`. The RPM costs one checksum-pinned download.

## Architecture

The RPM URL names `x86_64`. The image's default platform is `linux/amd64`. An
arm64 build needs the `aarch64` RPM and its checksum.
