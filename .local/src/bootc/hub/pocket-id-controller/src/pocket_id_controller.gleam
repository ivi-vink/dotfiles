//// Reconciles Pocket ID OIDC clients against JSON files. A library that
//// hub-ctrl-man runs through `new`; the manager owns the loop and readiness.
////
//// Every `*.json` file in $CLIENTS_DIRECTORY is a Pocket ID client body
//// (OidcClientCreateDto) with a fixed "id"; "${HUB_DOMAIN}" and
//// "${HUB_PRIVATE_DOMAIN}" in it are replaced from /etc/hub.env. On every pass the
//// controller creates the client or PUTs the file over it (PUT is a full replace, so the
//// file is the whole truth), then makes sure the client has exactly one
//// secret: the one in $SECRETS_DIRECTORY/<id>.secret, generated on first use.
//// Apps read that file through systemd LoadCredential=.
////
//// It also serves the static pages in $PAGES_DIRECTORY (see
//// pocket_id_controller/pages.gleam).

import envoy
import gleam/bit_array
import gleam/dynamic/decode
import gleam/http
import gleam/http/request.{type Request}
import gleam/http/response.{type Response}
import gleam/httpc
import gleam/int
import gleam/json
import gleam/list
import gleam/option
import gleam/result
import gleam/string
import pocket_id_controller/pages
import simplifile

pub type Config {
  Config(
    base: Request(String),
    api_key: String,
    domain: String,
    private_domain: String,
    clients_dir: String,
    secrets_dir: String,
  )
}

pub type Secret {
  Secret(id: String, prefix: String, is_active: Bool)
}

/// Reads the inputs, starts the pages listener and returns one pass.
pub fn new() -> Result(fn() -> Result(Nil, List(String)), String) {
  use url <- result.try(env("POCKET_ID_URL"))
  use base <- result.try(
    request.to(url) |> result.replace_error("POCKET_ID_URL is not a URL"),
  )
  use creds <- result.try(env("CREDENTIALS_DIRECTORY"))
  use api_key <- result.try(
    simplifile.read(creds <> "/api-key")
    |> result.replace_error(
      "cannot read $CREDENTIALS_DIRECTORY/api-key (LoadCredential=api-key:...)",
    ),
  )
  use domain <- result.try(env("HUB_DOMAIN"))
  use private_domain <- result.try(env("HUB_PRIVATE_DOMAIN"))
  use clients_dir <- result.try(env("CLIENTS_DIRECTORY"))
  use secrets_dir <- result.try(env("SECRETS_DIRECTORY"))
  use pages_dir <- result.try(env("PAGES_DIRECTORY"))
  use pages_port <- result.try(
    result.try(env("PAGES_PORT"), fn(p) {
      int.parse(p) |> result.replace_error("PAGES_PORT is not a port number")
    }),
  )
  // The listener's supervisor is linked to the caller: if either dies, the
  // VM exits and systemd restarts the unit.
  use _ <- result.try(pages.start(pages_dir, pages_port))
  let config =
    Config(
      base:,
      api_key: string.trim(api_key),
      domain:,
      private_domain:,
      clients_dir:,
      secrets_dir:,
    )
  Ok(fn() { reconcile(config) |> result.replace(Nil) })
}

fn env(name: String) -> Result(String, String) {
  envoy.get(name) |> result.replace_error(name <> " not set")
}

/// One pass over all client files; every client is tried even if one fails.
pub fn reconcile(config: Config) -> Result(Int, List(String)) {
  use files <- result.try(
    simplifile.read_directory(config.clients_dir)
    |> result.map_error(fn(e) {
      [config.clients_dir <> ": " <> string.inspect(e)]
    }),
  )
  let results =
    files
    |> list.filter(string.ends_with(_, ".json"))
    |> list.sort(string.compare)
    |> list.map(fn(file) {
      reconcile_client(config, config.clients_dir <> "/" <> file)
      |> result.map_error(fn(e) { file <> ": " <> e })
    })
  case result.partition(results) {
    #(ok, []) -> Ok(list.length(ok))
    #(_, errors) -> Error(list.reverse(errors))
  }
}

fn reconcile_client(config: Config, path: String) -> Result(Nil, String) {
  use body <- result.try(
    simplifile.read(path)
    |> result.map(string.replace(_, "${HUB_DOMAIN}", config.domain))
    |> result.map(string.replace(
      _,
      "${HUB_PRIVATE_DOMAIN}",
      config.private_domain,
    ))
    |> result.map_error(string.inspect),
  )
  use id <- result.try(
    json.parse(body, decode.at(["id"], decode.string))
    |> result.replace_error("no string \"id\" field"),
  )
  let client_path = "/api/oidc/clients/" <> id
  use found <- result.try(call(config, http.Get, client_path, ""))
  use _ <- result.try(case found.status {
    200 -> call(config, http.Put, client_path, body) |> expect(200)
    404 -> call(config, http.Post, "/api/oidc/clients", body) |> expect(201)
    _ -> unexpected(found)
  })
  use secret <- result.try(ensure_secret_file(
    config.secrets_dir <> "/" <> id <> ".secret",
  ))
  use secrets <- result.try(list_secrets(config, client_path <> "/secrets"))
  let #(ours, stale) = list.partition(secrets, owns(secret, _))
  use _ <- result.try(
    list.try_each(stale, fn(s) {
      call(config, http.Delete, client_path <> "/secrets/" <> s.id, "")
      |> expect(204)
    }),
  )
  case ours {
    [] ->
      call(
        config,
        http.Post,
        client_path <> "/secrets",
        json.to_string(json.object([#("secret", json.string(secret))])),
      )
      |> expect(201)
      |> result.replace(Nil)
    _ -> Ok(Nil)
  }
}

/// Pocket ID keeps only a clear-text prefix of each secret; an active secret
/// whose prefix starts our secret is ours.
pub fn owns(secret: String, s: Secret) -> Bool {
  s.is_active && s.prefix != "" && string.starts_with(secret, s.prefix)
}

fn list_secrets(config: Config, path: String) -> Result(List(Secret), String) {
  use resp <- result.try(call(config, http.Get, path, "") |> expect(200))
  let secret = {
    use id <- decode.field("id", decode.string)
    use prefix <- decode.field("prefix", decode.string)
    use is_active <- decode.field("isActive", decode.bool)
    decode.success(Secret(id:, prefix:, is_active:))
  }
  // Go encodes an empty slice as null.
  json.parse(
    resp.body,
    decode.optional(decode.list(secret)) |> decode.map(option.unwrap(_, [])),
  )
  |> result.map_error(fn(e) { path <> ": " <> string.inspect(e) })
}

/// Read the stored secret, or generate and store a new one. Written to a
/// temporary file and renamed, so a crash never leaves a truncated secret.
fn ensure_secret_file(path: String) -> Result(String, String) {
  case simplifile.read(path) {
    Ok(secret) -> Ok(string.trim(secret))
    Error(simplifile.Enoent) -> {
      let secret = bit_array.base64_url_encode(random_bytes(32), False)
      simplifile.write(path <> ".tmp", secret)
      |> result.try(fn(_) { simplifile.rename(path <> ".tmp", path) })
      |> result.replace(secret)
      |> result.map_error(fn(e) { path <> ": " <> string.inspect(e) })
    }
    Error(e) -> Error(path <> ": " <> string.inspect(e))
  }
}

fn call(
  config: Config,
  method: http.Method,
  path: String,
  body: String,
) -> Result(Response(String), String) {
  config.base
  |> request.set_method(method)
  |> request.set_path(path)
  |> request.set_header("x-api-key", config.api_key)
  |> request.set_header("content-type", "application/json")
  |> request.set_body(body)
  |> httpc.send
  |> result.map_error(fn(e) {
    http.method_to_string(method) <> " " <> path <> ": " <> string.inspect(e)
  })
}

fn expect(
  resp: Result(Response(String), String),
  status: Int,
) -> Result(Response(String), String) {
  use resp <- result.try(resp)
  case resp.status == status {
    True -> Ok(resp)
    False -> unexpected(resp)
  }
}

fn unexpected(resp: Response(String)) -> Result(a, String) {
  Error("HTTP " <> int.to_string(resp.status) <> ": " <> resp.body)
}

@external(erlang, "pocket_id_controller_ffi", "random_bytes")
fn random_bytes(n: Int) -> BitArray
