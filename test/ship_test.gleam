import gleam/list
import spaceduel/ship.{Crew, Engines, Helm, Shields, Weapons}

fn free_power(s: ship.Ship) -> Int {
  s.reactor - list.fold(s.systems, 0, fn(sum, sys) { sum + sys.power })
}

fn without_crew(s: ship.Ship) -> ship.Ship {
  ship.Ship(..s, crew: [])
}

fn with_crew_in(s: ship.Ship, kind: ship.SystemKind) -> ship.Ship {
  let assert Ok(room) = ship.room_of(s, kind)
  let crew = Crew(id: 99, name: "Test", room: room.id, health: 100, walk: 0)
  ship.Ship(..s, crew: [crew, ..s.crew])
}

pub fn power_is_capped_by_the_system_level_test() {
  let s = ship.player()
  let assert Ok(shields) = ship.system(s, Shields)
  let full = ship.Ship(..s, reactor: 99)
  let topped =
    list.fold(list.repeat(Nil, 10), full, fn(s, _) {
      ship.add_power(s, Shields)
    })
  assert ship.usable(topped, Shields) == shields.level
}

pub fn power_is_capped_by_the_free_reactor_test() {
  let s = ship.player()
  let free = free_power(s)
  let s = ship.remove_power(s, Engines)
  assert free_power(s) == free + 1
  let s = ship.add_power(s, Engines)
  assert free_power(s) == free
  let before = ship.usable(s, Shields)
  let s = ship.add_power(ship.Ship(..s, reactor: s.reactor - free), Shields)
  assert ship.usable(s, Shields) == before
}

pub fn damage_cuts_power_and_blocks_it_test() {
  let s = ship.player()
  let assert Ok(shields) = ship.system(s, Shields)
  let s = ship.damage_system(s, Shields, 1)
  assert ship.usable(s, Shields) == shields.level - 1
  let s = ship.Ship(..s, reactor: 99) |> ship.add_power(Shields)
  assert ship.usable(s, Shields) == shields.level - 1
  let s = ship.damage_system(s, Shields, 99)
  assert ship.usable(s, Shields) == 0
}

pub fn repairing_does_not_restore_power_by_itself_test() {
  let s = ship.player() |> ship.damage_system(Shields, 1)
  let before = ship.usable(s, Shields)
  let s = ship.repair_system(s, Shields)
  assert ship.usable(s, Shields) == before
}

pub fn one_shield_layer_per_two_power_test() {
  let s = ship.Ship(..ship.player(), reactor: 99)
  let s =
    list.fold(list.repeat(Nil, 4), s, fn(s, _) { ship.add_power(s, Shields) })
  assert ship.max_layers(s) == ship.usable(s, Shields) / 2
  let s = ship.remove_power(s, Shields)
  assert ship.max_layers(s) == ship.usable(s, Shields) / 2
}

pub fn no_pilot_means_no_evasion_test() {
  let s = ship.player() |> without_crew |> with_crew_in(Engines)
  assert ship.evasion(s) == 0
}

pub fn evasion_comes_from_engines_and_crew_test() {
  let piloted = ship.player() |> without_crew |> with_crew_in(Helm)
  let base = ship.usable(piloted, Engines) * 5
  assert ship.evasion(piloted) == base
  assert ship.evasion(with_crew_in(piloted, Engines)) == base + 5
}

pub fn a_broken_helm_means_no_evasion_test() {
  let s =
    ship.player()
    |> without_crew
    |> with_crew_in(Helm)
    |> ship.damage_system(Helm, 99)
  assert ship.evasion(s) == 0
}

pub fn a_walking_crew_member_mans_nothing_test() {
  let s = ship.player() |> without_crew |> with_crew_in(Helm)
  let s = ship.Ship(..s, crew: list.map(s.crew, fn(c) { Crew(..c, walk: 500) }))
  assert ship.evasion(s) == 0
}

pub fn weapons_get_power_in_order_test() {
  let s = ship.player()
  let costs = list.map(s.weapons, fn(w) { ship.cost(w.kind) })
  let total = list.fold(costs, 0, fn(a, b) { a + b })
  assert list.all(ship.powered_weapons(s), fn(on) { on })
    == { ship.usable(s, Weapons) >= total }
  let s = ship.remove_power(s, Weapons)
  let assert [first, ..] = s.weapons
  let assert [first_on, ..] = ship.powered_weapons(s)
  assert first_on == { ship.usable(s, Weapons) >= ship.cost(first.kind) }
  let s = ship.damage_system(s, Weapons, 99)
  assert list.all(ship.powered_weapons(s), fn(on) { !on })
}

pub fn moving_crew_takes_time_test() {
  let s = ship.player()
  let assert [c, ..] = s.crew
  let assert Ok(target) = ship.room_of(s, Engines)
  let s = ship.send_crew(s, c.id, target.id)
  let assert Ok(moved) = list.find(s.crew, fn(m) { m.id == c.id })
  assert moved.room == target.id
  assert moved.walk > 0
}

pub fn sending_crew_to_their_own_room_is_free_test() {
  let s = ship.player()
  let assert [c, ..] = s.crew
  let s = ship.send_crew(s, c.id, c.room)
  let assert Ok(same) = list.find(s.crew, fn(m) { m.id == c.id })
  assert same.walk == 0
}
