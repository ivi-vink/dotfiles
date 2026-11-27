---
audience: maintainer
enables: [controller]
last-verified: 2026-11-27 @ 8b4fa2c
---

# Erlang runtime

The [controller](../primitives/controller.md) is Gleam compiled to Erlang. The
image needs an Erlang runtime to run it and a Gleam compiler to build it.

## Build

A build stage, `FROM ghcr.io/gleam-lang/gleam:v1.19.2-erlang-alpine`, runs
`gleam test` and then `gleam export erlang-shipment`. The output is BEAM
files plus `entrypoint.sh`. The image copies it to
`/usr/lib/pocket-id-controller/`. `manifest.toml` pins the Hex dependencies.
`.containerignore` keeps the local `build/` directory out of the build
context.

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
