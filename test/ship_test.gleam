import gleam/list
import spaceduel/ship.{Engines, Shields, Weapons}

pub fn every_ship_has_one_room_per_system_test() {
  list.each([ship.player(), ship.enemy()], fn(s) {
    list.each([Shields, Weapons, Engines], fn(kind) {
      let assert Ok(_) = ship.room_of(s, kind)
    })
    assert list.length(s.rooms) == 3
  })
}

pub fn damage_takes_levels_away_test() {
  let s = ship.player()
  let before = ship.intact(s, Shields)
  let s = ship.damage_system(s, Shields, 1)
  assert ship.intact(s, Shields) == before - 1
  let s = ship.damage_system(s, Shields, 99)
  assert ship.intact(s, Shields) == 0
}

pub fn repair_gives_a_level_back_test() {
  let s = ship.player()
  let before = ship.intact(s, Weapons)
  let s = ship.damage_system(s, Weapons, 1) |> ship.repair_system(Weapons)
  assert ship.intact(s, Weapons) == before
  assert ship.repair_system(s, Weapons) == s
}

pub fn one_shield_layer_per_intact_level_test() {
  let s = ship.player()
  assert ship.max_layers(s) == ship.intact(s, Shields)
  let s = ship.damage_system(s, Shields, 1)
  assert ship.max_layers(s) == ship.intact(s, Shields)
}

pub fn engines_give_evasion_test() {
  let s = ship.player()
  let base = ship.evasion(s, 0)
  assert base == ship.intact(s, Engines) * 10
  assert ship.evasion(ship.damage_system(s, Engines, 99), 0) == 0
}

pub fn evading_adds_evasion_for_a_while_test() {
  let s = ship.player()
  let base = ship.evasion(s, 0)
  let s = ship.evade(s, 1000)
  assert ship.evasion(s, 1000) > base
  assert ship.evasion(s, 1000 + ship.evade_ms) == base
}

pub fn evading_has_to_wait_for_the_engines_test() {
  let s = ship.player() |> ship.evade(1000)
  let again = ship.evade(s, 2000)
  assert again == s
  assert ship.evade_ready(s, 1000 + ship.evade_cooldown)
}

pub fn weapons_run_while_their_levels_are_intact_test() {
  let s = ship.player()
  assert list.all(ship.armed(s), fn(on) { on })
  let s = ship.damage_system(s, Weapons, 1)
  let armed = ship.armed(s)
  assert list.length(list.filter(armed, fn(on) { on }))
    == ship.intact(s, Weapons)
  let assert Ok(last) = list.last(armed)
  assert !last
  let s = ship.damage_system(s, Weapons, 99)
  assert list.all(ship.armed(s), fn(on) { !on })
}
