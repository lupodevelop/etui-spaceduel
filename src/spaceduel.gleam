//// A duel between two ships in the terminal, built on etui.

import etui/app
import etui/backend/erlang
import gleam/option.{None}
import spaceduel/game
import spaceduel/ui

type Unit {
  Millisecond
}

@external(erlang, "erlang", "monotonic_time")
fn monotonic(unit: Unit) -> Int

@external(erlang, "erlang", "system_time")
fn system_time(unit: Unit) -> Int

pub fn main() -> Nil {
  let now = monotonic(Millisecond)
  let _ =
    app.run_buffered(
      erlang.new_with_mouse(),
      game.new(system_time(Millisecond), now),
      ui.view,
      fn(event, g) { game.update(g, event, monotonic(Millisecond)) },
      fn(g) { g.quit },
      // 20 steps a second while the fight runs; a paused or finished duel
      // only needs to wake for input.
      fn(g: game.Game) {
        case g.paused || g.duel.winner != None {
          True -> 60_000
          False -> 50
        }
      },
    )
  Nil
}
