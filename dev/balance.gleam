//// Plays 200 duels with each of three player plans and prints how often and
//// how fast the player wins. `gleam run -m balance`
////
//// - passive: every weapon on the enemy shields, never evades
//// - sensible: missile on their shields, lasers on their weapons
//// - attentive: sensible, and evades just before each enemy volley

import gleam/int
import gleam/io
import gleam/list
import gleam/option.{None, Some}
import spaceduel/duel.{type Duel, Player}
import spaceduel/ship

type Plan {
  Passive
  Sensible
  Attentive
}

fn aim(d: Duel, plan: Plan) -> Duel {
  let assert Ok(shields) = ship.room_of(d.enemy, ship.Shields)
  let assert Ok(weapons) = ship.room_of(d.enemy, ship.Weapons)
  let lasers = case plan {
    Passive -> shields.id
    _ -> weapons.id
  }
  list.index_fold(d.player.weapons, d, fn(d, w, i) {
    case ship.is_missile(w.kind) {
      True -> duel.target(d, i, Some(shields.id))
      False -> duel.target(d, i, Some(lasers))
    }
  })
}

fn play(seed: Int, plan: Plan) -> Duel {
  watch(aim(duel.new(seed), plan), plan)
}

fn watch(d: Duel, plan: Plan) -> Duel {
  case d.winner, d.time >= 300_000 {
    None, False -> {
      let soon = case duel.next_volley(d.enemy) {
        Ok(ms) -> ms <= 200
        Error(Nil) -> False
      }
      let d = case plan == Attentive && soon {
        True -> duel.evade(d, Player)
        False -> d
      }
      watch(duel.advance(d, 100), plan)
    }
    _, _ -> d
  }
}

pub fn main() -> Nil {
  report("passive", Passive)
  report("sensible", Sensible)
  report("attentive", Attentive)
}

fn report(name: String, plan: Plan) -> Nil {
  let games =
    list.repeat(Nil, 200)
    |> list.index_map(fn(_, i) { play(i + 1, plan) })
  let won = list.filter(games, fn(d) { d.winner == Some(Player) })
  let average = fn(ds: List(Duel), f: fn(Duel) -> Int) {
    case ds {
      [] -> 0
      _ -> list.fold(ds, 0, fn(n, d) { n + f(d) }) / list.length(ds)
    }
  }
  let long = list.filter(games, fn(d) { d.time > 120_000 })
  io.println(
    name
    <> ": wins "
    <> int.to_string(list.length(won))
    <> "/200, hull left "
    <> int.to_string(average(won, fn(d) { d.player.hull }))
    <> "/"
    <> int.to_string(ship.player().max_hull)
    <> ", "
    <> int.to_string(average(games, fn(d) { d.time / 1000 }))
    <> " s per duel, "
    <> int.to_string(list.length(long))
    <> " over 2 min",
  )
}
