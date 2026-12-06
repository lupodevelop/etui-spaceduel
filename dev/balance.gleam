//// Plays many duels with two simple player plans that never touch power or
//// crew, and prints how often and how easily the player wins with each.
//// `gleam run -m balance`

import gleam/int
import gleam/io
import gleam/list
import gleam/option.{Some}
import spaceduel/duel.{type Duel, Player}
import spaceduel/ship

fn play(seed: Int, laser: ship.SystemKind, missile: ship.SystemKind) -> Duel {
  let d = duel.new(seed)
  let assert Ok(a) = ship.room_of(d.enemy, laser)
  let assert Ok(b) = ship.room_of(d.enemy, missile)
  let d = duel.target(d, 0, a.id) |> duel.target(1, b.id)
  duel.advance(d, 300_000)
}

pub fn main() -> Nil {
  report("both on shields", ship.Shields, ship.Shields)
  report("laser on shields, missile on weapons", ship.Shields, ship.Weapons)
  report("laser on weapons, missile on shields", ship.Weapons, ship.Shields)
}

fn report(name: String, laser: ship.SystemKind, missile: ship.SystemKind) {
  let seeds = list.repeat(Nil, 200) |> list.index_map(fn(_, i) { i + 1 })
  let games = list.map(seeds, play(_, laser, missile))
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
  io.println(
    "  seconds per duel "
    <> int.to_string(average(games, fn(d) { d.time / 1000 })),
  )
}
