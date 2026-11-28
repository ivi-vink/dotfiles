# duplicity backups to Exoscale SOS, encrypted to the YubiKey key

Research note, 2026-11-28. Covers duplicity 3.2.1 (the version the
`Containerfile` pins) against Exoscale Simple Object Storage (SOS), with
public-key encryption to the user's YubiKey-backed key. No code was changed.

Sources:

- duplicity: the `rel.3.2.1` tarball from
  <https://gitlab.com/duplicity/duplicity/-/archive/rel.3.2.1/duplicity-rel.3.2.1.tar.gz>.
  References like `man:449` point into `man/duplicity.1`, and `gpg.py:215`
  points into `duplicity/gpg.py`.
- botocore: the `botocore` 1.44.13 wheel from PyPI. The image installs an
  unpinned `boto3 botocore` (`Containerfile:77-78`), so treat these line
  numbers as current-release behaviour.
- Exoscale: the markdown copies of the community docs, `<page URL>index.md`.
- GnuPG: <https://www.gnupg.org/documentation/manuals/gnupg/>.
- systemd: <https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html>.
- Repo paths are relative to `.local/src/bootc/hub/`.

## Findings

### 1. Exoscale SOS as the target

**Endpoint.** Each zone has its own endpoint, `https://sos-<zone>.exo.io`
([llms.txt](https://community.exoscale.com/llms.txt);
[AWS CLI guide](https://community.exoscale.com/product/storage/object-storage/how-to/awscli/)).
For this hub that is `https://sos-ch-gva-2.exo.io`, the same host `SOS_URL`
already uses (`Makefile:66-68`). Exoscale's own duplicity recipe passes only
`--s3-endpoint-url=https://sos-de-fra-1.exo.io` and no region
([recipe](https://community.exoscale.com/product/storage/object-storage/recipes/duplicity/)).

**Region.** Exoscale's AWS CLI guide sets the region to the zone name
(`S3_REGION="ch-gva-2"`), and the SKS mountpoint guide sets it to avoid region
auto-detection errors. duplicity passes `--s3-region-name` straight to
`boto3.resource(region_name=...)` (`s3_boto3_backend.py:134-139`; `man:981-983`).
Proposal: pass `--s3-region-name ch-gva-2`. It costs nothing, and the AWS CLI
guide does the same.

**Path-style vs virtual-host.** SOS serves both
`https://sos-ch-dk-2.exo.io/my-new-bucket/` and
`https://my-new-bucket.sos-ch-dk-2.exo.io`
([quick start](https://community.exoscale.com/product/storage/object-storage/quick-start/), line 95 of the md).
duplicity's man page says the boto3 backend supports only virtual-host buckets
(`man:2209-2212`; docstring `s3_boto3_backend.py:62-64`). That is not what
happens in practice. When `endpoint_url` is set, botocore forces path-style
unless `addressing_style == 'virtual'` (`botocore/args.py:832-836`), and
duplicity never sets an addressing style. So both RustFS and SOS get
path-style. No change is needed.

**`--s3-unencrypted-connection` does nothing here.** duplicity maps it to
`use_ssl=False` (`s3_boto3_backend.py:137`). botocore only rewrites
`https://`→`http://` when it resolved the endpoint itself, that is when
`'Endpoint' not in provider_params` (`botocore/regions.py:539-547`). With
`--s3-endpoint-url`, the URL scheme alone decides. So the flag can go, and
`S3_ENDPOINT=http://rustfs:9000` and `https://sos-...` both behave correctly.

**Checksum env workaround: not needed, harmless.** duplicity prints the hint
for any non-amazonaws endpoint when boto3/botocore >= 1.36
(`s3_boto3_backend.py:108-126`; `man:2224-2240`). SOS supports the
CRC32/CRC32C/CRC64NVME checksums that newer boto3 sends
([checksum how-to](https://community.exoscale.com/product/storage/object-storage/how-to/checksum/)).
`when_required` only stops boto3 from adding checksums it isn't required to
send, so keeping the exports (`rootfs/usr/bin/duplicity-backup:32-36`) for
RustFS's sake is fine. *(I inferred "harmless" from the boto3 setting
semantics and did not test it against SOS.)*

**Bucket creation / LocationConstraint.** duplicity's boto3 backend creates
no buckets on purpose. The man page also advises against giving the backup
role bucket-creation rights (`man:2201-2207`), and the backend fails fatally
when `head_bucket` returns 404 (`s3_boto3_backend.py:141-150`). The wrapper's
python creates the bucket with `region_name="us-east-1"` and no
`CreateBucketConfiguration` (`rootfs/usr/bin/duplicity-backup:47-70`). The
Exoscale docs never mention `LocationConstraint`, because their examples
create buckets with `aws s3 mb`, `s3cmd mb` or `exo storage mb --zone`. I
could not confirm from Exoscale docs whether a bare `CreateBucket` signed for
`us-east-1` works. Proposal: create the SOS bucket out of band with
`exo storage mb sos://BUCKET --zone ch-gva-2`, the way `make template`
already does (`Makefile:300-301`), and give the hub key no `create-bucket`.
The python then only ever runs `head_bucket` on SOS, and its create path stays
for RustFS. If `head_bucket` fails for any reason, the python tries to create
the bucket, gets a 403, and the script exits 1 (`:61-69`), which is the right
outcome.

**IAM: an API key limited to one bucket.** IAM policies are CEL rules that
are evaluated in order, and the first matching rule wins
([policy guide](https://community.exoscale.com/product/security/iam/how-to/policy-guide/), "Rules").
`parameters.bucket` restricts rules to one bucket (policy guide, "Object
Storage (SOS)"). The SOS operations duplicity's backend uses, mapped through
the [SOS IAM reference](https://community.exoscale.com/reference/iam/sos/):

| duplicity call (`s3_boto3_backend.py`) | S3 API | IAM operation |
| --- | --- | --- |
| `reset_connection` `head_bucket` (:142) | HeadBucket | `head-bucket` |
| `_list` (:273) | ListObjects | `list-objects` |
| `_put` `upload_file` (:220), multipart over 20 MB (`man:952`) | PutObject, CreateMultipartUpload, UploadPart, CompleteMultipartUpload | `put-object` (it includes all four) |
| `_query` `s3_obj.load()` (:311), used to check the size after every upload (`backend.py:615-634`, `:717`) | HeadObject | `head-object` |
| `_get` (:251): restore, metadata sync | GetObject | `get-object` |
| `_delete` (:293): `remove-older-than`, cleanup of partial sets (`dup_main.py:1116-1118`, `:1761-1764`) | DeleteObject(s) | `delete-object` |
| failed multipart (boto3 aborts it) | AbortMultipartUpload | `abort-multipart-upload` |

`exo iam role create NAME --policy -` reads the policy from stdin, and
`exo iam api-key create NAME ROLE` prints the key and secret once
(`exo iam role create --help` and `exo iam api-key create --help`, exo
1.102.1). The commands are under Proposed changes.

**Append-only.** Can the hub hold a key that cannot destroy backups?

- If the key has no `delete-object`, the hub cannot delete anything. But
  `remove-older-than` on the hub then fails. So does duplicity's automatic
  cleanup of a partial set after an interrupted run, which calls
  `last_backup.delete()` (`dup_main.py:1761-1764`). Without versioning,
  `put-object` can still overwrite existing objects, so this alone is not
  append-only.
- Versioning: "If an object is deleted, SOS will instead keep the object and
  add the delete marker", and an overwrite creates a new version
  ([versioning](https://community.exoscale.com/product/storage/object-storage/how-to/versioning/), "Versioning").
  `delete-object` takes `parameters.version_id` (IAM reference, `delete-object`),
  and a delete that names a version removes that version outright. A policy
  that allows `delete-object` only without a version id would let
  `remove-older-than` hide old chains while keeping them recoverable. *Not
  verified:* how SOS binds an absent `version_id` in CEL.
- Object lock: lock can only be enabled when the bucket is created, it turns
  versioning on, and it supports both Governance and Compliance retention.
  "A version locked in Compliance mode cannot be deleted by any user until its
  retention date", and "Bucket lifecycle rules never delete a locked version"
  ([versioning](https://community.exoscale.com/product/storage/object-storage/how-to/versioning/), "Object Lock").
  `exo storage mb` has no lock flag, so the bucket has to be created with
  `mc mb --with-lock` (that is how the doc does it) or with
  `aws s3api create-bucket --object-lock-enabled-for-bucket`.
- Lifecycle: SOS supports Expiration (Days), `NewerNoncurrentVersions`,
  `ExpiredObjectDeleteMarker` and `AbortIncompleteMultipartUpload`. It does
  not support transitions, `Filter` is mandatory, and the rules run daily at
  midnight UTC
  ([lifecycle](https://community.exoscale.com/product/storage/object-storage/how-to/bucketlifecycle/)).
  The doc lists no `NoncurrentDays`, so noncurrent versions can only be
  limited by count. An `Expiration.Days` rule is a poor replacement for
  `remove-older-than`. It expires each object by its own age, so a chain's
  full backup expires before that chain's last incrementals, and the leftover
  incrementals become orphans.
- **Result:** a bucket created with Compliance-mode default retention of N
  days, with `delete-object` kept in the hub's key, is ransomware-resistant
  and still lets `remove-older-than` run unchanged. Deletes only add delete
  markers, and the locked versions survive for N days. A lifecycle rule with
  `NewerNoncurrentVersions: 0` plus `ExpiredObjectDeleteMarker` then cleans up
  once retention ends. Two trade-offs: you pay for N extra days of storage,
  and the bucket has to be recreated. A simpler v1 is the bucket-scoped key
  with `delete-object` and no lock.

**Where the production credentials go.** At every boot `hub-secrets`
decrypts every file under the baked `/usr/share/hub/secretfs` to the same
path under `/` (`rootfs/usr/bin/hub-secrets:6-15`, `Containerfile:102`). It
writes `$dst.tmp`, then `mv`s it over `$dst` with umask 027, so the file ends
up 0640 root:root. A sops file at `secretfs/etc/duplicity/backup.env`
therefore replaces the baked `rootfs/etc/duplicity/backup.env` on any host
that has `/etc/hub/age.key`. That covers the Exoscale VM after
`install-age-key` or `deploy` (`Makefile:128-134`, `:333`). It is encrypted
to the PGP key and the hub's age key by the `^secretfs/.*` rule
(`.sops.yaml:19-22`), and sops-encrypted dotenv works as usual (`sops edit`).
The unit's `EnvironmentFile=-/etc/duplicity/backup.env`
(`duplicity-backup.service:9`) reads it, and the service starts long after
`hub-secrets.service` (`Before=sysinit.target`, `hub-secrets.service:7`).

**Effect on the compose test stack.** compose mounts `./output/age.key` as
`/etc/hub/age.key` (`compose.yaml:52-53`), so `hub-secrets` would decrypt the
*production* `backup.env` inside the test stack too, and the stack would back
up to SOS. `make run` mounts the age key the same way (`Makefile:221`). The
commented-out compose bind mount of an override at `/etc/duplicity/backup.env`
(`compose.yaml:54-56`, `backup.env:4-5`) would also clash with
`hub-secrets`. Its `mv` onto a bind-mounted file is expected to fail with
EBUSY (I did not test this). That would fail the whole `hub-secrets` unit,
since it runs `set -e`. Fix: point compose at RustFS with a unit drop-in. Per
systemd.exec, "If the empty string is assigned to this option, the list of
files to read is reset", and settings from these files override
`Environment=`. The drop-in therefore has to reset `EnvironmentFile=`, not set
`Environment=`. See Proposed changes.

### 2. GPG public-key encryption in duplicity 3.2.1

**Options.** `--encrypt-key KEY` can be given more than once and replaces
symmetric encryption (`man:443-449`). `--hidden-encrypt-key` maps to gpg
`--hidden-recipient`, and on restore gpg tries every secret key
(`man:664-671`). Both just append the string to the recipient list
(`cli_util.py:481-504`). gpginterface renders each entry as
`--recipient X` (`gpginterface.py:531-536`), so GnuPG's `FPR!` syntax passes
through. `--hidden-encrypt-key` only hides the key id inside each volume.
The bucket stays private either way, so plain `--encrypt-key` is simpler.

**No PASSPHRASE needed for backups.** The man page lists asymmetric
`full`/`inc` without `--sign-key`, and `remove-older-than`, among the cases
that need no passphrase (`man:1401-1424`). In code, `get_passphrase` returns
`""` for `remove-older-than`/`cleanup`/`collection-status`
(`dup_main.py:150-157`), and for `full`/`inc` when recipients are set and
there is no sign key (`:161-166`). The `backup` action becomes `inc`
(`cli_main.py:378-381`). The symmetric confirmation prompt only runs when
there are no recipients (`dup_main.py:1838-1841`). An empty `PASSPHRASE=` in
the env file is harmless, because environment values are returned first
(`dup_main.py:105-112`).

**Incrementals and the archive dir.** Local signatures are stored
unencrypted in the archive dir. The remote copies are encrypted
(`man:3160-3173`). Incrementals read the local `duplicity-*-signatures` and
manifests, so they need no secret key. The remote manifest check is skipped
when the passphrase is empty (`dup_main.py:1504-1506`). The catch is metadata
sync. Every action except `full`, `remove-older-than`, `collection-status`
and the `remove-all-*` actions syncs first (`dup_main.py:71-77`, `:1736-1737`).
If the local cache is missing a needed file, the remote copy is downloaded
and decrypted (`dup_main.py:1466-1476`, `backend.py:856-873`), which needs
the secret key, and the hub does not have it. The wrapper avoids this. Its
`last-full-*` stamp lives in the archive dir (`duplicity-backup:94-103`), so
when the cache is lost (a fresh VM from `make deploy`, or a wiped
`/var/cache`), the first run of each chain is `full`, which skips sync. After
that, partial sync mode (`config.py:293`) only needs the new chain's metadata
(`dup_main.py:1247-1263`). *(I traced this but did not run it.)* So
`/var/cache/duplicity` has to persist. It does on bootc, since it is created
by `rootfs/usr/lib/tmpfiles.d/duplicity.conf:3`.

**Trust: nothing to do.** For gpg (not gpgsm), duplicity always sets
`always_trust = 1` (`gpg.py:212-215`), which emits `--always-trust`
(`gpginterface.py:609-610`). GnuPG documents that as "Identical to
--trust-model always"
([GPG-Configuration-Options](https://www.gnupg.org/documentation/manuals/gnupg/GPG-Configuration-Options.html)).
Importing ownertrust or passing `--gpg-options "--trust-model always"` is
unnecessary.

**Keyring / GNUPGHOME under the sandbox.** duplicity never sets a homedir.
`gpginterface` only adds `--homedir` when `options.homedir` is set
(`gpginterface.py:582-583`), and `gpg.py` never sets it. So gpg uses
`$GNUPGHOME`, or `~/.gnupg` when that is unset
([`--homedir`](https://www.gnupg.org/documentation/manuals/gnupg/GPG-Configuration-Options.html)).
With `HOME=/var/cache/duplicity` (`duplicity-backup.service:13`), that makes
it `/var/cache/duplicity/.gnupg`. This is the only writable path in the
unit (`ReadWritePaths`, line 24, under `ProtectSystem=strict`).
`ProtectHome=true` hides `/run/user` (systemd.exec). That also hides the
`/run/user/0/gnupg` agent socket that `make portforward` forwards
(`Makefile:57`, `:263`), and root's keyring that portforward imports keys
into (`Makefile:260-261`). So portforward's imported keys **are not visible
to the unit**.

The GNUPGHOME has to be **writable**, not just readable. Before every
encrypted run, duplicity runs a loopback `--symmetric` self-test
(`gpg.py:148-178`), and any non-zero exit raises a FatalError
(`gpginterface.py:672-680`). I tested this on this host (EL9, gpg 2.3.3)
with `systemd-run` and the unit's exact sandbox properties:

- `HOME=/var/cache/duptest`, importing an armored pubkey, then
  `gpg --always-trust -r <primary FPR> --encrypt`: works, and the agent
  socket is created in the homedir.
- A read-only `--homedir` (outside ReadWritePaths): `--encrypt` still works
  (with warnings), but the symmetric self-test fails with
  `can't connect to the gpg-agent: Read-only file system`, so duplicity
  would abort.

So a keyring under `/etc/duplicity/gnupg` or `/usr/share` is ruled out
unless it is copied into a writable home at runtime. A home at
`/var/lib/duplicity/gnupg` would need another `ReadWritePaths=`. The
existing `/var/cache/duplicity/.gnupg` works as is. (The image runs gnupg2
from AlmaLinux 10, which is likely a newer 2.4.x. The test ran 2.3.3.)

**The YubiKey key.** `.sops.yaml:21`'s `2DC703F3C6A10B29FA5FF66A086EBC0D7040B10B`
is not a primary key. It is an **encryption subkey**
(`sub:u:086EBC0D7040B10B ... :e`) of primary
`95B594256E6684F46B337254CE5CD59ACAB73E44`, and it expires on 2028-09-05.
The primary has a second valid encryption subkey,
`B90E42F7E58D90F96D6A6CC76550DB38E1949A2C`, created the same day. Most
likely that is a second YubiKey (unverified). Source:
`gpg --with-colons --list-keys` on this machine. GnuPG: "an exclamation mark
(!) may be appended to force using the specified primary or secondary key"
([Specify-a-User-ID](https://www.gnupg.org/documentation/manuals/gnupg/Specify-a-User-ID.html)).
Without the `!`, gpg works out which encryption subkey to use itself. In the
sandbox test, encrypting to a primary fingerprint picked its `[E]` subkey,
and `--list-packets` showed the subkey's keyid. To be sure **every** YubiKey
can restore, encrypt to each subkey explicitly, with `--encrypt-key FPR!`
repeated once per subkey. When a subkey expires, encryption to it fails, so
re-export or re-bake the public key after extending its expiry.

**Restore happens off-hub.** Restore needs the secret key (`man:1383-1392`),
so it runs on the laptop with the YubiKey. Without `--use-agent`, duplicity
forces `--pinentry-mode=loopback` and feeds `PASSPHRASE` on a pipe
(`gpg.py:225-231`, `:301-314`). `--use-agent` skips that and lets
gpg-agent's pinentry ask for the card PIN (`man:1256-1275`;
`dup_main.py:146-147`). Passing `--encrypt-key` as well avoids the
"--use-agent is unsafe with symmetric encryption" warning
(`cli_main.py:366-375`). The command is under Proposed changes.

### 3. Getting the public key to the hub: install target vs baking

A public key is not secret. Baking it into the image (`rootfs/etc/duplicity/backup-key.asc`)
gives you:

- Versioned, reproducible state. Rebuilding or redeploying always carries the
  key, the same way `rootfs/etc/pki/.../hub-ca.crt` is carried.
- Nothing to forget after `make deploy`. `deploy` already chains
  `install_age_key` (`Makefile:318-333`), and an install target would be one
  more step there.
- Re-importing on every run (idempotent, a few ms), so wiping
  `/var/cache/duplicity` cannot leave backups failing with "No public key".
  It has to be imported into the writable home anyway (see §2).
- Works in compose and `make run` with no extra step.

An install target (`gpg --export | ssh hub gpg --import` into
`/var/cache/duplicity/.gnupg`) puts host state outside the image. That state
is lost when `/var/cache` is cleared, and backups then fail. Its only upside
is rotating the key without a rebuild, which a subkey renewal every two years
does not justify.

**Recommendation:** bake it. Add a small `make backup-key` that exports the
`.asc` from the local keyring and commit the result. The `install-backup-key`
sketch is below because you asked for one.

## Proposed changes

Applied with the baked key, the compose drop-in and a CHANGEME template in
`secretfs/`. Only the `2DC703F3…7040B10B!` subkey (the `.sops.yaml` one) is
used; `B90E42F7…` is deprecated. The `install-backup-key` sketch was not applied.

### `rootfs/usr/bin/duplicity-backup`

```diff
-S3_HOST=${S3_HOST:-rustfs}
-S3_PORT=${S3_PORT:-9000}
+S3_ENDPOINT=${S3_ENDPOINT:-http://rustfs:9000}
+S3_REGION=${S3_REGION:-us-east-1}
 S3_BUCKET=${S3_BUCKET:-backups}
 ...
 PASSPHRASE=${PASSPHRASE:-}
+# Space-separated key ids to encrypt to (public-key encryption; wins over
+# PASSPHRASE). Suffix a subkey fingerprint with ! to pin that subkey.
+ENCRYPT_KEY=${ENCRYPT_KEY:-}
+ENCRYPT_KEY_FILE=${ENCRYPT_KEY_FILE:-/etc/duplicity/backup-key.asc}
 ...
-export S3_ENDPOINT="http://${S3_HOST}:${S3_PORT}"
+export S3_ENDPOINT S3_REGION
 ...
-if [ -n "${PASSPHRASE}" ]; then
+if [ -n "${ENCRYPT_KEY}" ]; then
+    # duplicity's gpg self-test needs a writable GNUPGHOME: ~/.gnupg under
+    # HOME=/var/cache/duplicity. Re-imported every run; trust is not needed
+    # (duplicity passes --always-trust).
+    gpg --batch --quiet --import "${ENCRYPT_KEY_FILE}"
+    encryption=
+    for k in ${ENCRYPT_KEY}; do encryption="${encryption} --encrypt-key ${k}"; done
+elif [ -n "${PASSPHRASE}" ]; then
     export PASSPHRASE
     encryption=
 else
     encryption=--no-encryption
 fi
 ...
-    region_name="us-east-1",
+    region_name=os.environ["S3_REGION"],
 ...
         --s3-endpoint-url "${S3_ENDPOINT}" \
-        --s3-unencrypted-connection \
+        --s3-region-name "${S3_REGION}" \
         ${encryption} \
 ...
     duplicity remove-older-than "${KEEP_FOR}" --force \
         --archive-dir "${ARCHIVE_DIR}" \
         --s3-endpoint-url "${S3_ENDPOINT}" \
-        --s3-unencrypted-connection \
+        --s3-region-name "${S3_REGION}" \
         "$target"
```

`remove-older-than` needs no `--encrypt-key` (`dup_main.py:150-157`). The
unit file needs no change.

### `rootfs/etc/duplicity/backup.env` (baked test config)

```diff
-S3_HOST=rustfs
-S3_PORT=9000
+# http:// selects plain HTTP; the scheme alone decides (botocore ignores
+# use_ssl when an endpoint URL is given).
+S3_ENDPOINT=http://rustfs:9000
+S3_REGION=us-east-1
```

Rewrite the header's "bind-mount a replacement" advice to point at
`secretfs/etc/duplicity/backup.env`.

### `secretfs/etc/duplicity/backup.env` (new, `sops edit`)

```sh
S3_ENDPOINT=https://sos-ch-gva-2.exo.io
S3_REGION=ch-gva-2
S3_BUCKET=hub-backups          # created out of band, see below
S3_PREFIX=hub
S3_ACCESS_KEY=EXO...
S3_SECRET_KEY=...
# Both [E] subkeys of 95B594256E6684F46B337254CE5CD59ACAB73E44 (one per YubiKey?)
ENCRYPT_KEY=2DC703F3C6A10B29FA5FF66A086EBC0D7040B10B! B90E42F7E58D90F96D6A6CC76550DB38E1949A2C!
SOURCES=/var/lib/radicale /var/lib/vikunja /var/lib/vaultwarden
FULL_AFTER=7D
KEEP_FOR=90D
```

### Compose keeps using RustFS

Add `compose/duplicity-rustfs.conf`:

```ini
# The age key is mounted, so hub-secrets installs the production
# backup.env; read the baked RustFS config instead.
[Service]
EnvironmentFile=
EnvironmentFile=/etc/duplicity/rustfs.env
```

```diff
       - ./output/age.key:/etc/hub/age.key:ro
-      # Optional: override the duplicity configuration baked into the
-      # image (rootfs/etc/duplicity/backup.env), e.g. for real keys.
-      # - ./duplicity-backup.env:/etc/duplicity/backup.env:ro
+      # Back up to the rustfs service below, not the production SOS
+      # config hub-secrets decrypts into /etc/duplicity/backup.env.
+      - ./rootfs/etc/duplicity/backup.env:/etc/duplicity/rustfs.env:ro
+      - ./compose/duplicity-rustfs.conf:/etc/systemd/system/duplicity-backup.service.d/rustfs.conf:ro
```

The compose restore comment (`compose.yaml:21-24`) drops
`--s3-unencrypted-connection`. `make run` has no RustFS, so its timer would
use the production config. See open questions.

### Bucket, IAM role and key (one-off, laptop)

```sh
exo storage mb sos://hub-backups --zone ch-gva-2
exo storage bucket versioning enable sos://hub-backups   # optional, see §1

exo iam role create hub-backup --description 'duplicity on the hub' --policy - <<'EOF'
{
  "default-service-strategy": "deny",
  "services": {
    "sos": {
      "type": "rules",
      "rules": [
        { "expression": "parameters.bucket != 'hub-backups'", "action": "deny" },
        { "expression": "operation in ['head-bucket', 'list-objects', 'head-object', 'get-object', 'put-object', 'abort-multipart-upload', 'delete-object']", "action": "allow" }
      ]
    }
  }
}
EOF
exo iam api-key create hub-backup hub-backup   # prints Key/Secret once -> sops edit secretfs/etc/duplicity/backup.env
```

Ransomware-resistant variant: create the bucket with object lock, for
example `aws --endpoint-url https://sos-ch-gva-2.exo.io --region ch-gva-2 s3api create-bucket --bucket hub-backups --object-lock-enabled-for-bucket`.
Set a COMPLIANCE default retention of N days, and add a lifecycle rule
`{"Filter": {}, "NoncurrentVersionExpiration": {"NewerNoncurrentVersions": 0}, "Expiration": {"ExpiredObjectDeleteMarker": true}}`
with `exo storage bucket lifecycle set sos://hub-backups FILE -z ch-gva-2`.

### Makefile

Recommended, a baked key:

```make
# The [E] subkeys duplicity encrypts the hub's backups to (ENCRYPT_KEY in
# secretfs/etc/duplicity/backup.env); restores need one of the YubiKeys.
BACKUP_KEY      ?= 95B594256E6684F46B337254CE5CD59ACAB73E44
BACKUP_KEY_FILE ?= rootfs/etc/duplicity/backup-key.asc

# Public, so committed and baked. Re-run after extending the subkeys' expiry.
backup-key:
	GNUPGHOME='$(GNUPGHOME)' $(GPG) --armor --export-options export-minimal \
		--export $(BACKUP_KEY) > $(BACKUP_KEY_FILE)
```

Sketch you asked for, an install target. It needs the script to skip
`gpg --import` when the file is absent:

```make
# Imports into the unit's own GNUPGHOME (HOME=/var/cache/duplicity in
# duplicity-backup.service): it must be writable, so not /etc. No ownertrust:
# duplicity passes --always-trust.
VM_BACKUP_GNUPGHOME ?= /var/cache/duplicity/.gnupg
install_backup_key = GNUPGHOME='$(GNUPGHOME)' $(GPG) --export $(BACKUP_KEY) | \
	$(SSH) $(1) 'install -d -m 700 $(VM_BACKUP_GNUPGHOME) && \
	GNUPGHOME=$(VM_BACKUP_GNUPGHOME) gpg --batch --import'

install-backup-key:
	$(call install_backup_key,$(SSH_DEST))
```

Add both to `.PHONY` and the header list. `deploy` would also need
`$(call install_backup_key,root@$$ip)`.

### Restore (laptop, YubiKey inserted)

```sh
export AWS_ACCESS_KEY_ID=EXO... AWS_SECRET_ACCESS_KEY=...   # a read-only (get/head/list) key, or the hub's
duplicity restore --use-agent \
    --encrypt-key 95B594256E6684F46B337254CE5CD59ACAB73E44 \
    --s3-endpoint-url https://sos-ch-gva-2.exo.io --s3-region-name ch-gva-2 \
    s3://hub-backups/hub/_var_lib_radicale ./restore/radicale
```

A fresh laptop archive dir syncs and decrypts the remote metadata first
(`dup_main.py:1466-1476`). That needs the card. Pruning can also run here
(`remove-older-than` needs no passphrase) if the hub key drops `delete-object`.

## Open questions

1. Does SOS accept a SigV4 `CreateBucket`/`HeadBucket` signed for region
   `us-east-1`, or does it need `ch-gva-2`? It is moot if the bucket is made
   with `exo storage mb` and the region is passed, but worth one test.
2. Which YubiKey holds which `[E]` subkey (`gpg --card-status` on each)?
   Should backups encrypt to both, or to one?
3. Append-only now (an object-lock bucket, which means recreating it, with
   N-day storage overhead) or later? And how does SOS IAM bind an absent
   `parameters.version_id`, for the "delete markers only" policy?
4. `make run` mounts the age key, so its daily timer would back up dev state
   to the production bucket. It most likely fails, because there is no
   secret key to sync the remote metadata, but it is noisy. Mask
   `duplicity-backup.timer` in `make run` with `--volume /dev/null:...`, or
   add the same compose drop-in there?
5. Should `make deploy` restore state from SOS to a new VM, or does the new
   VM start a fresh chain under the same prefix? The stamp logic makes the
   first run a `full`, which works, but the old VM's chains stay in the same
   prefix until `KEEP_FOR` prunes them.
6. My sandbox test ran gpg 2.3.3 on EL9 and systemd 252. Re-check the
   writable-GNUPGHOME result on the AlmaLinux 10 image
   (`systemctl start duplicity-backup` with `ENCRYPT_KEY` set).
