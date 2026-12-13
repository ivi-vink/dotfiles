# Design docs

These docs describe how the hub signs people in and how it keeps the state it
owns in line with its sources. A doc belongs here only if it describes one of
the **seven primitives**, or says which primitive it **enables**. The
primitives are the concepts you work with when you add an app, change who can
sign in, or change what the site serves:

| Primitive        | What it is                                                         |
| ---------------- | ------------------------------------------------------------------ |
| **Instance**     | One Pocket ID process with its own origin, state and admin key     |
| **Client**       | One JSON file that is a Pocket ID OIDC client with a fixed ID      |
| **Secret**       | The single client secret the controller owns for each client       |
| **Manager**      | `hub-ctrl-man`, the one process that runs every controller         |
| **Controller**   | A reconcile loop the manager runs; Pocket ID and the site have one |
| **Forward auth** | oauth2-proxy in front of routes whose app cannot do OIDC itself    |
| **Site**         | The blog, rebuilt on the hub from its git repo and served by its own unit |

**Not built.** The manager, the site controller and the site are a design.
The image still runs `pocket-id-controller@public`. Each doc that describes
the new design says so in its first section.

A subsystem gets a doc under `enablers/` only if it answers "what does this do
so that primitive X works?" and names that primitive in its header. Anything
that can't name a primitive gets one line in [operations.md](./operations.md)
or no doc at all. Rationale that matters goes in a short _Why_ section inside
the doc it explains. Git history holds the rest.

## Layout

```
design/
  README.md          this file
  architecture.md    the story across the five primitives, top down
  operations.md      one line each for parts of the hub that get no design doc
  primitives/        the five primitives
  enablers/          subsystems that exist because a primitive needs them
```

Every doc starts with a header:

```yaml
---
audience: operator | maintainer | everyone # comma list allowed
enables: [controller, secret] # enablers only; no primitive, no doc
last-verified: 2026-11-27 @ 8b4fa2c # date and commit someone checked it
---
```

`last-verified` means a person checked the doc against the files at that
commit. A change to what a part of the hub does should bump the date on its
doc.

## Writing style

Write in plain English:

- One idea per sentence. Keep most sentences short.
- No dash asides or nested brackets. Give the point its own sentence or cut it.
- Say things literally. Avoid metaphors.
- Say each thing once, in the doc that owns it. Link to it from everywhere
  else.
- Put file paths at the end of a sentence, not in the middle.
- Paths are relative to the hub directory, `.local/src/bootc/hub/`.
- Don't copy config keys or flags that the upstream docs already list. Name
  the key, say why it is set, and link the upstream page.
- Mark anything not built or not tested with **Not built** or **Not
  verified**, in its own sentence.

## Index

### Primitives

| Doc                                          | Notes                                                       |
| -------------------------------------------- | ----------------------------------------------------------- |
| [instance](./primitives/instance.md)         | Only `public` has a controller                              |
| [client](./primitives/client.md)             | Deleting a file does not delete the client                  |
| [secret](./primitives/secret.md)             | No rotation command; delete the file and restart            |
| [manager](./primitives/manager.md)           | Controller contract, loops, readiness. Not built            |
| [controller](./primitives/controller.md)     | The Pocket ID controller's pass and pages                   |
| [forward-auth](./primitives/forward-auth.md) | Homepage only; Radicale keeps Traefik basicAuth             |
| [site](./primitives/site.md)                 | The site controller and `site.service`. Not built           |

### Enablers

| Doc                                                        | Enables            | Notes                                        |
| ---------------------------------------------------------- | ------------------ | -------------------------------------------- |
| [erlang-runtime](./enablers/erlang-runtime.md)             | manager, site      | RabbitMQ el10 RPM, Gleam in the image        |
| [systemd-credentials](./enablers/systemd-credentials.md)   | secret, instance   | Not verified on the VM yet                   |

## Reading order

1. [architecture.md](./architecture.md)
2. `primitives/`, in this order: instance → client → secret → manager →
   controller → forward-auth → site
3. `pocket-id-controller/src/pocket_id_controller.gleam`, which is short
4. `enablers/` as needed, following the `enables:` links
