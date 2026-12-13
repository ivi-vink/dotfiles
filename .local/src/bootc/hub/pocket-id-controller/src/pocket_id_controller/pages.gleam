//// Serves the static pages in $PAGES_DIRECTORY on 127.0.0.1:$PAGES_PORT.
//// Traefik routes selected paths of app hosts here, so a page shares its
//// app's origin (e.g. /setup/ on vikunja.$HUB_DOMAIN, which reads the
//// Vikunja login from localStorage).

import gleam/bytes_tree
import gleam/http
import gleam/http/request.{type Request}
import gleam/http/response.{type Response}
import gleam/list
import gleam/option
import gleam/result
import gleam/string
import mist

// The pages load their script and style from 'self' only; inline styles are
// allowed, inline scripts are not.
const csp =
  "default-src 'self'; style-src 'self' 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'"

pub fn start(root: String, port: Int) -> Result(Nil, String) {
  mist.new(handle(root, _))
  |> mist.bind("127.0.0.1")
  |> mist.port(port)
  |> mist.start
  |> result.replace(Nil)
  |> result.map_error(fn(e) {
    "cannot start the pages listener: " <> string.inspect(e)
  })
}

fn handle(
  root: String,
  req: Request(mist.Connection),
) -> Response(mist.ResponseData) {
  let file = case req.method {
    http.Get | http.Head -> resolve(root, req.path)
    _ -> Error(Nil)
  }
  let sent = case file {
    Ok(path) ->
      case mist.send_file(path, offset: 0, limit: option.None) {
        Ok(body) -> Ok(#(path, body))
        Error(_) -> Error(Nil)
      }
    Error(_) -> Error(Nil)
  }
  case sent {
    Ok(#(path, body)) ->
      response.new(200)
      |> response.set_header("content-type", content_type(path))
      |> response.set_header("cache-control", "no-cache")
      |> response.set_header("x-content-type-options", "nosniff")
      |> response.set_header("content-security-policy", csp)
      |> response.set_body(body)
    Error(_) ->
      response.new(404)
      |> response.set_header("content-type", "text/plain; charset=utf-8")
      |> response.set_body(mist.Bytes(bytes_tree.from_string("Not found\n")))
  }
}

/// Map a request path to a file under root. A last segment without a dot is
/// a directory and gets index.html. Paths with empty, dot-leading or
/// backslash segments are refused, so a request never leaves root; percent
/// escapes are not decoded, so "%2e%2e" is a literal (missing) file name.
pub fn resolve(root: String, path: String) -> Result(String, Nil) {
  let segments = case string.split(path, "/") {
    ["", ..rest] -> rest
    _ -> []
  }
  let #(dirs, last) = case list.reverse(segments) {
    [last, ..dirs] -> #(list.reverse(dirs), last)
    [] -> #([], "")
  }
  let file = case string.contains(last, ".") {
    True -> [last]
    False if last == "" -> ["index.html"]
    False -> [last, "index.html"]
  }
  let parts = list.append(dirs, file)
  case string.starts_with(path, "/") && list.all(parts, safe_segment) {
    True -> Ok(string.join([root, ..parts], "/"))
    False -> Error(Nil)
  }
}

fn safe_segment(segment: String) -> Bool {
  segment != ""
  && !string.starts_with(segment, ".")
  && !string.contains(segment, "\\")
  && !string.contains(segment, "\u{0}")
}

fn content_type(path: String) -> String {
  case list.last(string.split(path, ".")) {
    Ok("html") -> "text/html; charset=utf-8"
    Ok("js") -> "text/javascript; charset=utf-8"
    Ok("css") -> "text/css; charset=utf-8"
    Ok("svg") -> "image/svg+xml"
    _ -> "application/octet-stream"
  }
}
