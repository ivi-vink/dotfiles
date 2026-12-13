//// Runs every hub controller as a level-triggered reconcile loop, each in its
//// own linked process (see hub-ctrl-man.service and design/primitives/manager.md).
////
//// A controller's `new` reads its inputs and returns one pass. A pass that
//// succeeds waits the interval; one that fails logs each line to stderr,
//// prefixed with the controller's name, and waits the retry delay. READY=1 is
//// sent once every controller that gates readiness has had one pass that
//// succeeds. A crash in any loop ends the VM and systemd restarts the unit.

import gleam/erlang/process.{type Subject}
import gleam/io
import gleam/list
import pocket_id_controller
import site_controller

type Controller {
  Controller(
    name: String,
    new: fn() -> Result(fn() -> Result(Nil, List(String)), String),
    interval_ms: Int,
    retry_ms: Int,
    gates_readiness: Bool,
  )
}

const controllers = [
  Controller(
    name: "pocket-id",
    new: pocket_id_controller.new,
    interval_ms: 300_000,
    retry_ms: 10_000,
    gates_readiness: True,
  ),
  Controller(
    name: "site",
    new: site_controller.new,
    interval_ms: 300_000,
    retry_ms: 60_000,
    gates_readiness: False,
  ),
]

pub fn main() -> Nil {
  // Every `new` runs before any loop, so a missing input stops startup.
  let passes =
    list.map(controllers, fn(c) {
      case c.new() {
        Ok(pass) -> #(c, pass)
        Error(e) -> {
          io.println_error(c.name <> ": " <> e)
          halt(1)
        }
      }
    })
  let ready = process.new_subject()
  list.each(passes, fn(p) {
    process.spawn(fn() { loop(p.0, p.1, ready, !{ p.0 }.gates_readiness) })
  })
  // Each gating loop sends once, after its first pass that succeeds.
  list.each(list.filter(controllers, fn(c) { c.gates_readiness }), fn(_) {
    process.receive_forever(ready)
  })
  io.println("ready")
  notify("READY=1")
  process.sleep_forever()
}

fn loop(
  c: Controller,
  pass: fn() -> Result(Nil, List(String)),
  ready: Subject(Nil),
  sent: Bool,
) -> Nil {
  case pass() {
    Ok(Nil) -> {
      case sent {
        True -> Nil
        False -> process.send(ready, Nil)
      }
      process.sleep(c.interval_ms)
      loop(c, pass, ready, True)
    }
    Error(lines) -> {
      list.each(lines, fn(line) { io.println_error(c.name <> ": " <> line) })
      process.sleep(c.retry_ms)
      loop(c, pass, ready, sent)
    }
  }
}

@external(erlang, "hub_ctrl_man_ffi", "notify")
fn notify(state: String) -> Nil

@external(erlang, "erlang", "halt")
fn halt(status: Int) -> a
