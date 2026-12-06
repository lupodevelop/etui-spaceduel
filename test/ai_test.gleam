import gleam/list
import gleam/option.{type Option, Some}
import spaceduel/ai
import spaceduel/duel.{Duel}
import spaceduel/ship.{type Ship, Shields, Weapons}

fn room_id(s: Ship, kind: ship.SystemKind) -> Option(Int) {
  let assert Ok(r) = ship.room_of(s, kind)
  Some(r.id)
}

fn targets(s: Ship) -> List(Option(Int)) {
  list.map(s.weapons, fn(w) { w.target })
}

pub fn aims_at_shields_while_they_work_test() {
  let me = ai.orders(ship.enemy(), ship.player())
  let shields = room_id(ship.player(), Shields)
  assert list.all(targets(me), fn(t) { t == shields })
}

pub fn aims_at_weapons_once_shields_are_broken_test() {
  let foe = ship.player() |> ship.damage_system(Shields, 99)
  let me = ai.orders(ship.enemy(), foe)
  let weapons = room_id(foe, Weapons)
  assert list.all(targets(me), fn(t) { t == weapons })
}

pub fn the_duel_runs_the_enemy_every_second_test() {
  let d = duel.new(3)
  assert list.all(targets(d.enemy), option.is_none)
  let d = duel.advance(d, 1000)
  assert list.all(targets(d.enemy), option.is_some)
}

pub fn an_idle_enemy_gives_no_orders_test() {
  let d = Duel(..duel.new(3), enemy_ai: False) |> duel.advance(3000)
  assert list.all(targets(d.enemy), option.is_none)
}
