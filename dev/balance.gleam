//// Plays many duels with simple player plans and prints how often and how
//// easily the player wins with each. The passive plans never touch power or
//// crew; the attentive one runs its ship like the enemy captain does and
//// switches the laser to the enemy weapons once their shields are down.
//// `gleam run -m balance`

import gleam/int
import gleam/io
import gleam/list
import gleam/option.{None, Some}
import spaceduel/ai
import spaceduel/duel.{type Duel, Duel, Player}
import spaceduel/ship

/// Aim every laser at one enemy room and every missile launcher at another.
fn aim(d: Duel, laser: ship.SystemKind, missile: ship.SystemKind) -> Duel {
  let assert Ok(a) = ship.room_of(d.enemy, laser)
  let assert Ok(b) = ship.room_of(d.enemy, missile)
  list.index_fold(d.player.weapons, d, fn(d, w, i) {
    case ship.is_missile(w.kind) {
      True -> duel.target(d, i, b.id)
      False -> duel.target(d, i, a.id)
    }
  })
}

fn play(seed: Int, laser: ship.SystemKind, missile: ship.SystemKind) -> Duel {
  duel.new(seed) |> aim(laser, missile) |> duel.advance(300_000)
}

fn attentive(seed: Int) -> Duel {
  think(duel.new(seed))
}

fn think(d: Duel) -> Duel {
  case d.winner, d.time >= 300_000 {
    None, False -> {
      let player = ai.orders(d.player, d.enemy)
      let laser = case d.enemy.layers == 0 {
        True -> ship.Weapons
        False -> ship.Shields
      }
      Duel(..d, player:)
      |> aim(laser, ship.Shields)
      |> duel.advance(1000)
      |> think
    }
    _, _ -> d
  }
}

pub fn main() -> Nil {
  summary("attentive", list.map(seeds(), attentive))
  report("both on shields", ship.Shields, ship.Shields)
  report("laser on shields, missile on weapons", ship.Shields, ship.Weapons)
  report("laser on weapons, missile on shields", ship.Weapons, ship.Shields)
}

fn seeds() -> List(Int) {
  list.repeat(Nil, 200) |> list.index_map(fn(_, i) { i + 1 })
}

fn report(name: String, laser: ship.SystemKind, missile: ship.SystemKind) {
  summary(name, list.map(seeds(), play(_, laser, missile)))
}

fn summary(name: String, games: List(Duel)) -> Nil {
  io.println(name)
  let won = list.filter(games, fn(d) { d.winner == Some(Player) })
  let average = fn(ds: List(Duel), f: fn(Duel) -> Int) {
    case ds {
      [] -> 0
      _ -> list.fold(ds, 0, fn(n, d) { n + f(d) }) / list.length(ds)
    }
  }
  io.println("  player wins " <> int.to_string(list.length(won)) <> " of 200")
  io.println(
    "  hull left when winning "
    <> int.to_string(average(won, fn(d) { d.player.hull }))
    <> "/"
    <> int.to_string(ship.player().max_hull),
  )
  let long = list.filter(games, fn(d) { d.time > 120_000 })
  let stuck = list.filter(games, fn(d) { d.winner == None })
  io.println(
    "  over 2 min "
    <> int.to_string(list.length(long))
    <> ", never ended "
    <> int.to_string(list.length(stuck)),
  )
  io.println(
    "  seconds per duel "
    <> int.to_string(average(games, fn(d) { d.time / 1000 })),
  )
}
