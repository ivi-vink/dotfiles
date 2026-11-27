import gleeunit
import pocket_id_controller.{Secret, owns}

pub fn main() -> Nil {
  gleeunit.main()
}

pub fn owns_matching_active_prefix_test() {
  assert owns("abcdef123456", Secret(id: "1", prefix: "abcd", is_active: True))
}

pub fn not_owns_other_prefix_test() {
  assert !owns("abcdef123456", Secret(id: "1", prefix: "zzzz", is_active: True))
}

pub fn not_owns_inactive_test() {
  assert !owns(
    "abcdef123456",
    Secret(id: "1", prefix: "abcd", is_active: False),
  )
}

// Secrets migrated from Pocket ID's single-secret column have no prefix.
pub fn not_owns_empty_prefix_test() {
  assert !owns("abcdef123456", Secret(id: "1", prefix: "", is_active: True))
}
