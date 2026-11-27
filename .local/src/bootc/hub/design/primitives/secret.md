---
audience: operator, maintainer
last-verified: 2026-11-27 @ 8b4fa2c
---

# Secret

Each [client](./client.md) has exactly one secret, owned by the
[controller](./controller.md). It lives in
`/var/lib/pocket-id-controller/<instance>/<id>.secret`, and the app reads it
as a systemd credential.

## Why the hub generates it

Pocket ID returns a secret's value only once, in the response that creates
it. Listing secrets later gives only metadata. But Pocket ID lets the caller
supply the value. So the controller generates the value, writes it to disk,
and only then sends it to Pocket ID. Nothing ever has to be read back.

## Generating

When the file is missing, the controller takes 32 random bytes from
`crypto:strong_rand_bytes`, encodes them as unpadded base64url, and writes
the 43 characters to `<id>.secret.tmp`. It then renames that file over
`<id>.secret`, so a crash never leaves a truncated secret. The unit's
`UMask=0077` makes the file readable only by the controller's dynamic user.

## Ownership by prefix

Pocket ID stores a hash of each secret plus its first few characters in
clear text as `prefix`. A secret in Pocket ID belongs to the controller when
all three hold:

- it is active,
- its prefix is not empty,
- the stored secret starts with that prefix.

Secrets migrated from Pocket ID's old single-secret column have an empty
prefix, so they never match. The check does not depend on the prefix length
(`owns` in `pocket-id-controller/src/pocket_id_controller.gleam`).

## Reconciling

On each pass the controller lists the client's secrets. It deletes every
secret it does not own. If none is left that it owns, it posts its stored
value. When the controller creates a client, Pocket ID may add a secret of
its own; the same pass deletes it.

## Delivery to the app

Each app's unit has
`LoadCredential=client-secret:/var/lib/pocket-id-controller/public/<id>.secret`.
systemd copies the file in as root, so the app does not need read access to
the controller's state directory
([systemd-credentials](../enablers/systemd-credentials.md)).

## Rotation and loss

**Not built.** There is no rotation command. To rotate, delete the secret
file, restart the controller, then restart the app. The same happens when the
state directory is lost: the controller writes a new secret and deletes the
old one in Pocket ID, and the app fails to sign people in until it restarts.
