import gleam/list
import gleam/option.{None, Some}
import spaceduel/duel.{type Duel, Duel, Enemy, Player}
import spaceduel/ship.{
  type Ship, Crew, Engines, Helm, LanceMissile, Oxygen, PulseLaser, Room,
  Shields, Ship, System, Weapon, Weapons,
}

// A duel where the enemy gives no orders and its crew all stand in the room
// with no system: nobody pilots or repairs, so every shot no shield stops
// lands.
fn duel() -> Duel {
  let d = duel.new(42)
  let assert Ok(idle) = list.find(d.enemy.rooms, fn(r) { r.system == None })
  let crew = list.map(d.enemy.crew, fn(c) { Crew(..c, room: idle.id) })
  Duel(..d, enemy: Ship(..d.enemy, crew:), enemy_ai: False)
}

// Long enough for any shot fired in the first step to land, too short for a
// weapon to charge again.
const flight = 1500

fn arm(s: Ship, weapons: List(ship.Weapon)) -> Ship {
  Ship(..s, weapons:)
}

fn charged(kind: ship.WeaponKind, target: Int) -> ship.Weapon {
  Weapon(kind:, charge: ship.charge_time(kind), target: Some(target))
}

fn room_id(s: Ship, kind: ship.SystemKind) -> Int {
  let assert Ok(r) = ship.room_of(s, kind)
  r.id
}

fn room(s: Ship, id: Int) -> ship.Room {
  let assert Ok(r) = list.find(s.rooms, fn(r) { r.id == id })
  r
}

fn update_room(s: Ship, id: Int, f: fn(ship.Room) -> ship.Room) -> Ship {
  Ship(
    ..s,
    rooms: list.map(s.rooms, fn(r) {
      case r.id == id {
        True -> f(r)
        False -> r
      }
    }),
  )
}

fn level_damage(s: Ship, kind: ship.SystemKind) -> Int {
  let assert Ok(sys) = ship.system(s, kind)
  sys.damage
}

pub fn weapons_charge_only_while_powered_test() {
  let d = duel()
  let unpowered =
    Ship(
      ..d.player,
      systems: list.map(d.player.systems, fn(s) {
        case s.kind {
          Weapons -> System(..s, power: 0)
          _ -> s
        }
      }),
    )
  let d = Duel(..d, player: unpowered) |> duel.advance(1000)
  assert list.all(d.player.weapons, fn(w) { w.charge == 0 })
}

pub fn a_charged_weapon_waits_for_a_target_test() {
  let d = duel()
  let kind = PulseLaser
  let held = Weapon(kind:, charge: ship.charge_time(kind), target: None)
  let d = Duel(..d, player: arm(d.player, [held])) |> duel.advance(100)
  let assert [w] = d.player.weapons
  assert w.charge == ship.charge_time(kind)
  assert d.enemy.hull == d.enemy.max_hull
}

pub fn a_shield_layer_stops_one_laser_shot_test() {
  let d = duel()
  let target = room_id(d.enemy, Weapons)
  let enemy = Ship(..d.enemy, layers: 1)
  let d =
    Duel(..d, enemy:, player: arm(d.player, [charged(PulseLaser, target)]))
    |> duel.advance(flight)
  // Two shots: the first takes the only layer down, the second lands.
  assert d.enemy.layers == 0
  assert d.enemy.hull == d.enemy.max_hull - ship.shot_damage(PulseLaser)
  let assert [w] = d.player.weapons
  assert w.charge < ship.charge_time(PulseLaser)
}

pub fn an_unshielded_hit_damages_hull_and_system_test() {
  let d = duel()
  let target = room_id(d.enemy, Weapons)
  let enemy = Ship(..d.enemy, layers: 0, systems: d.enemy.systems)
  let d =
    Duel(..d, enemy:, player: arm(d.player, [charged(PulseLaser, target)]))
    |> duel.advance(flight)
  let shots = ship.shots(PulseLaser) * ship.shot_damage(PulseLaser)
  assert d.enemy.hull == d.enemy.max_hull - shots
  assert level_damage(d.enemy, Weapons) == shots
}

pub fn a_missile_ignores_shields_and_uses_ammo_test() {
  let d = duel()
  let target = room_id(d.enemy, Shields)
  let enemy = Ship(..d.enemy, layers: 2)
  let player =
    Ship(..arm(d.player, [charged(LanceMissile, target)]), missiles: 1)
  let d = Duel(..d, enemy:, player:) |> duel.advance(flight)
  assert d.enemy.hull == d.enemy.max_hull - ship.shot_damage(LanceMissile)
  assert d.player.missiles == 0
}

pub fn no_missiles_no_shot_test() {
  let d = duel()
  let target = room_id(d.enemy, Shields)
  let player =
    Ship(..arm(d.player, [charged(LanceMissile, target)]), missiles: 0)
  let d = Duel(..d, player:) |> duel.advance(100)
  assert d.enemy.hull == d.enemy.max_hull
}

pub fn a_ship_that_evades_everything_is_never_hit_test() {
  let d = duel.new(7)
  let dodger =
    Ship(
      ..d.enemy,
      layers: 0,
      reactor: 99,
      systems: list.map(d.enemy.systems, fn(s) {
        case s.kind {
          Engines -> System(..s, level: 30, power: 30)
          _ -> s
        }
      }),
      crew: [
        Crew(
          id: 1,
          name: "a",
          room: room_id(d.enemy, Helm),
          health: 100,
          walk: 0,
        ),
        Crew(
          id: 2,
          name: "b",
          room: room_id(d.enemy, Engines),
          health: 100,
          walk: 0,
        ),
      ],
    )
  let target = room_id(dodger, Weapons)
  let d =
    Duel(
      ..d,
      enemy: dodger,
      player: arm(d.player, [charged(PulseLaser, target)]),
    )
    |> duel.advance(flight)
  assert d.enemy.hull == d.enemy.max_hull
}

pub fn shields_regrow_up_to_their_maximum_test() {
  let d = duel()
  let enemy = Ship(..d.enemy, layers: 0)
  let d = Duel(..d, enemy:) |> duel.advance(20_000)
  assert d.enemy.layers == ship.max_layers(d.enemy)
}

pub fn crew_put_out_a_fire_test() {
  let d = duel()
  let id = room_id(d.player, Engines)
  let player = update_room(d.player, id, fn(r) { Room(..r, fire: True) })
  let d = Duel(..d, player:) |> duel.advance(5000)
  assert !room(d.player, id).fire
}

pub fn an_empty_room_keeps_burning_test() {
  let d = duel()
  let id = room_id(d.player, Oxygen)
  let player = update_room(d.player, id, fn(r) { Room(..r, fire: True) })
  let d = Duel(..d, player:) |> duel.advance(5000)
  assert room(d.player, id).fire
  assert level_damage(d.player, Oxygen) > 0
}

pub fn crew_patch_a_breach_test() {
  let d = duel()
  let id = room_id(d.player, Helm)
  let player = update_room(d.player, id, fn(r) { Room(..r, breach: True) })
  let d = Duel(..d, player:) |> duel.advance(6000)
  assert !room(d.player, id).breach
}

pub fn crew_repair_a_damaged_system_test() {
  let d = duel()
  let player = ship.damage_system(d.player, Weapons, 1)
  let d = Duel(..d, player:) |> duel.advance(5000)
  assert level_damage(d.player, Weapons) == 0
}

pub fn a_breach_drains_oxygen_test() {
  let d = duel()
  let id = room_id(d.player, Oxygen)
  let player =
    update_room(d.player, id, fn(r) { Room(..r, breach: True) })
    |> ship.damage_system(Oxygen, 99)
  let d = Duel(..d, player:) |> duel.advance(3000)
  assert d.player.oxygen < 100
}

pub fn the_oxygen_system_refills_the_air_test() {
  let d = duel()
  let player = Ship(..d.player, oxygen: 50)
  let d = Duel(..d, player:) |> duel.advance(3000)
  assert d.player.oxygen > 50
}

pub fn crew_suffocate_without_air_test() {
  let d = duel()
  let player = Ship(..d.player, oxygen: 0) |> ship.damage_system(Oxygen, 99)
  let d = Duel(..d, player:) |> duel.advance(3000)
  assert list.all(d.player.crew, fn(c) { c.health < 100 })
}

pub fn dead_crew_leave_the_ship_test() {
  let d = duel()
  let player =
    Ship(
      ..d.player,
      crew: list.map(d.player.crew, fn(c) { Crew(..c, health: 1) }),
      oxygen: 0,
    )
    |> ship.damage_system(Oxygen, 99)
  let d = Duel(..d, player:) |> duel.advance(1000)
  assert d.player.crew == []
}

pub fn the_duel_ends_when_a_hull_breaks_test() {
  let d = duel()
  let d = Duel(..d, enemy: Ship(..d.enemy, hull: 0)) |> duel.advance(100)
  assert d.winner == Some(Player)
  let d = duel()
  let d = Duel(..d, player: Ship(..d.player, hull: 0)) |> duel.advance(100)
  assert d.winner == Some(Enemy)
}

pub fn a_ship_without_crew_loses_test() {
  let d = duel.new(1)
  let d = Duel(..d, enemy: Ship(..d.enemy, crew: [])) |> duel.advance(100)
  assert d.winner == Some(Player)
}

pub fn time_stops_once_the_duel_is_over_test() {
  let d = duel()
  let d = Duel(..d, enemy: Ship(..d.enemy, hull: 0)) |> duel.advance(100)
  assert duel.advance(d, 5000) == d
}

pub fn time_is_split_into_fixed_steps_test() {
  let d = duel()
  assert duel.advance(duel.advance(d, 50), 50) == duel.advance(d, 100)
  assert duel.advance(d, 250).time == 200
}

pub fn targeting_sets_the_player_weapon_test() {
  let d = duel()
  let target = room_id(d.enemy, Shields)
  let d = duel.target(d, 1, target)
  let assert [_, w, ..] = d.player.weapons
  assert w.target == Some(target)
}

// Seeds come from the clock, which may be negative on the BEAM. A negative
// seed would give negative rolls, and every roll would count as a success.
pub fn any_seed_is_made_usable_test() {
  assert duel.new(-123_456_789).seed >= 0
}

// Without a working oxygen system the air thins slowly, so a fight is decided
// by weapons and not by the air running out on its own.
pub fn air_lasts_a_while_without_an_oxygen_system_test() {
  let d = duel()
  let player = ship.damage_system(d.player, Oxygen, 99)
  let d = Duel(..d, player:) |> duel.advance(20_000)
  assert d.player.oxygen >= 85
}

pub fn the_enemy_can_keep_its_air_running_test() {
  let e = ship.enemy()
  let used = list.fold(e.systems, 0, fn(n, s) { n + s.power })
  assert ship.usable(e, Oxygen) > 0
  assert used <= e.reactor
}

pub fn a_shot_takes_time_to_land_test() {
  let d = duel()
  let target = room_id(d.enemy, Weapons)
  let enemy = Ship(..d.enemy, layers: 0)
  let d =
    Duel(..d, enemy:, player: arm(d.player, [charged(PulseLaser, target)]))
    |> duel.advance(300)
  assert d.enemy.hull == d.enemy.max_hull
  assert d.shots != []
  let d = duel.advance(d, flight)
  assert d.enemy.hull < d.enemy.max_hull
  assert d.shots == []
}

pub fn a_volley_waits_for_every_aimed_weapon_test() {
  let d = duel()
  let target = room_id(d.enemy, Weapons)
  let slow = Weapon(kind: LanceMissile, charge: 0, target: Some(target))
  let player =
    Ship(..arm(d.player, [charged(PulseLaser, target), slow]), missiles: 1)
  let d = Duel(..d, player:) |> duel.advance(1000)
  assert d.shots == []
  let d = duel.advance(d, ship.charge_time(LanceMissile) + flight)
  assert d.player.missiles == 0
  assert d.enemy.hull < d.enemy.max_hull
}

pub fn an_idle_weapon_does_not_hold_the_volley_test() {
  let d = duel()
  let target = room_id(d.enemy, Weapons)
  let idle = Weapon(kind: LanceMissile, charge: 0, target: None)
  let d =
    Duel(..d, player: arm(d.player, [charged(PulseLaser, target), idle]))
    |> duel.advance(200)
  assert list.length(d.shots) == ship.shots(PulseLaser)
}

pub fn a_missile_without_ammo_does_not_hold_the_volley_test() {
  let d = duel()
  let target = room_id(d.enemy, Weapons)
  let empty = Weapon(kind: LanceMissile, charge: 0, target: Some(target))
  let player =
    Ship(..arm(d.player, [charged(PulseLaser, target), empty]), missiles: 0)
  let d = Duel(..d, player:) |> duel.advance(200)
  assert list.length(d.shots) == ship.shots(PulseLaser)
}

pub fn the_next_volley_counts_down_test() {
  let d = duel()
  assert duel.next_volley(d.player) == Error(Nil)
  let target = room_id(d.enemy, Weapons)
  let d = duel.target(d, 0, target)
  let assert Ok(first) = duel.next_volley(d.player)
  let assert Ok(later) = duel.next_volley(duel.advance(d, 1000).player)
  assert later < first
}
