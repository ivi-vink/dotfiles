import pocket_id_controller/pages.{resolve}

pub fn resolve_directory_with_slash_test() {
  assert resolve("/r", "/vikunja/setup/") == Ok("/r/vikunja/setup/index.html")
}

pub fn resolve_directory_without_slash_test() {
  assert resolve("/r", "/vikunja/setup") == Ok("/r/vikunja/setup/index.html")
}

pub fn resolve_root_test() {
  assert resolve("/r", "/") == Ok("/r/index.html")
}

pub fn resolve_file_test() {
  assert resolve("/r", "/vikunja/setup/app.js") == Ok("/r/vikunja/setup/app.js")
}

pub fn refuse_parent_test() {
  assert resolve("/r", "/../etc/passwd") == Error(Nil)
  assert resolve("/r", "/vikunja/setup/../../x.js") == Error(Nil)
  assert resolve("/r", "/..") == Error(Nil)
}

pub fn refuse_hidden_and_empty_segments_test() {
  assert resolve("/r", "/.git/config") == Error(Nil)
  assert resolve("/r", "/a//b.js") == Error(Nil)
  assert resolve("/r", "/a\\..\\b.js") == Error(Nil)
}

pub fn refuse_relative_path_test() {
  assert resolve("/r", "x.js") == Error(Nil)
}
