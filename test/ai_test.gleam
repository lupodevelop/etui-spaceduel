import gleam/list
import gleam/option.{Some}
import spaceduel/ai
import spaceduel/duel.{Duel}
import spaceduel/ship.{type Ship, Helm, Room, Shields, Ship, Weapons}

fn room_id(s: Ship, kind: ship.SystemKind) -> Int {
  let assert Ok(r) = ship.room_of(s, kind)
  r.id
}

fn targets(s: Ship) -> List(option.Option(Int)) {
  list.map(s.weapons, fn(w) { w.target })
}

pub fn aims_at_shields_first_test() {
  let me = ai.orders(ship.enemy(), ship.player())
  let shields = Some(room_id(ship.player(), Shields))
  assert list.all(targets(me), fn(t) { t == shields })
}

pub fn aims_at_weapons_once_shields_are_down_test() {
  let foe = ship.player() |> ship.damage_system(Shields, 99)
  let me = ai.orders(ship.enemy(), foe)
  let weapons = Some(room_id(foe, Weapons))
  assert list.all(targets(me), fn(t) { t == weapons })
}

pub fn sends_crew_to_a_fire_test() {
  let me = ship.enemy()
  let fire = room_id(me, ship.Oxygen)
  let me =
    Ship(
      ..me,
      rooms: list.map(me.rooms, fn(r) {
        case r.id == fire {
          True -> Room(..r, fire: True)
          False -> r
        }
      }),
    )
  let me = ai.orders(me, ship.player())
  assert list.any(me.crew, fn(c) { c.room == fire })
}

pub fn keeps_the_helm_manned_test() {
  let me = ship.enemy()
  let helm = room_id(me, Helm)
  let me =
    Ship(..me, crew: list.map(me.crew, fn(c) { ship.Crew(..c, room: 5) }))
  let me = ai.orders(me, ship.player())
  assert list.any(me.crew, fn(c) { c.room == helm })
}

pub fn leaves_settled_crew_alone_test() {
  let me = ship.enemy()
  let ordered = ai.orders(me, ship.player())
  assert list.all(ordered.crew, fn(c) { c.walk == 0 })
}

pub fn powers_repaired_systems_again_test() {
  let me = ship.enemy() |> ship.damage_system(Shields, 99)
  let me = ship.repair_system(me, Shields) |> ship.repair_system(Shields)
  let me = ai.orders(me, ship.player())
  assert ship.usable(me, Shields) == 2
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
