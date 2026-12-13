---
audience: maintainer, operator
enables: [secret, instance]
last-verified: 2026-11-27 @ 8b4fa2c
---

# systemd credentials

Files that hold secrets are written by one service and read by another.
systemd's `LoadCredential=` moves them between the two without either
service needing read access to the other's state. It serves two
primitives:

- [instance](../primitives/instance.md): the controller loads the
  instance's `static-api-key` as `api-key`.
- [secret](../primitives/secret.md): each app loads its client's secret as
  `client-secret`.

## How it works

When a unit starts, systemd reads each source file as root. It copies the
file into `/run/credentials/<unit>/`, readable only by the unit's user, and
sets `$CREDENTIALS_DIRECTORY` to that directory. The source file can stay
mode 0600 under a different user. The upstream reference is
`systemd.exec(5)`, under "Credentials".

## How each consumer finds the file

| Unit                      | Credential      | How the path is given                                   |
| ------------------------- | --------------- | ------------------------------------------------------- |
| `pocket-id-controller@`   | `api-key`       | The program reads `$CREDENTIALS_DIRECTORY/api-key`. Becomes `hub-ctrl-man` ([manager](../primitives/manager.md)) |
| `vikunja`                 | `client-secret` | `clientsecret.file: ${CREDENTIALS_DIRECTORY}/client-secret`; Vikunja expands env vars in the path |
| `headscale`               | `client-secret` | `client_secret_path: ${CREDENTIALS_DIRECTORY}/client-secret`; Headscale expands env vars too |
| `oauth2-proxy`            | `client-secret` | `--client-secret-file=%d/client-secret`; `%d` is systemd's specifier for the directory |
| `vaultwarden`             | `client-secret` | `Environment=SSO_CLIENT_SECRET_FILE=%d/client-secret`; Vaultwarden reads any `<KEY>_FILE` |

Vikunja, Headscale and Vaultwarden trim a trailing newline from the file. The controller
writes none.

## Failure

If the source file is missing, the unit fails at its credential step with
status 243/CREDENTIALS. That is why the apps are ordered after the
controller. After the first boot the files exist, and the apps no longer
depend on the controller being up.

## Not verified

systemd 257 inside a podman container on an EL9 host could not set up any
credential, even `SetCredential=`. It logged `Failed to set up credentials:
Protocol error`. The VM boots the image's own EL10 kernel, so this is
expected to be specific to the container test. Check it on the first VM
boot with `systemctl status vikunja headscale oauth2-proxy vaultwarden`.
