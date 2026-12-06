import gleam/list
import gleam/option.{None, Some}
import spaceduel/duel.{type Duel, Duel, Enemy, Player}
import spaceduel/ship.{
  type Ship, Engines, HeavyLaser, LanceMissile, PulseLaser, Shields, Ship,
  Weapon, Weapons,
}

// A duel where the enemy gives no orders and cannot dodge: its engines are
// broken, and they take longer to mend than any shot here takes to land.
fn duel() -> Duel {
  let d = duel.new(42)
  let enemy = ship.damage_system(d.enemy, Engines, 99)
  Duel(..d, enemy:, enemy_ai: False)
}

// Long enough for a volley fired in the first step to land, too short for a
// weapon to charge again or a system to mend.
const flight = 2000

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

fn unshielded(s: Ship) -> Ship {
  Ship(..s, layers: 0) |> ship.damage_system(Shields, 99)
}

pub fn weapons_charge_only_while_armed_test() {
  let d = duel()
  let d =
    Duel(..d, player: ship.damage_system(d.player, Weapons, 99))
    |> duel.advance(1000)
  assert list.all(d.player.weapons, fn(w) { w.charge == 0 })
}

pub fn a_weapon_without_a_target_holds_its_charge_test() {
  let d = duel()
  let held = Weapon(kind: PulseLaser, charge: 0, target: None)
  let d = Duel(..d, player: arm(d.player, [held])) |> duel.advance(20_000)
  let assert [w] = d.player.weapons
  assert w.charge == ship.charge_time(PulseLaser)
  assert d.shots == []
  assert d.enemy.hull == d.enemy.max_hull
}

pub fn a_volley_waits_for_every_aimed_weapon_test() {
  let d = duel()
  let target = room_id(d.enemy, Weapons)
  let slow = Weapon(kind: HeavyLaser, charge: 0, target: Some(target))
  let player = arm(d.player, [charged(PulseLaser, target), slow])
  let d = Duel(..d, player:, enemy: unshielded(d.enemy)) |> duel.advance(1000)
  assert d.shots == []
  let d = duel.advance(d, ship.charge_time(HeavyLaser) - 1000)
  let shots = ship.shots(PulseLaser) + ship.shots(HeavyLaser)
  assert list.length(d.shots) == shots
}

pub fn a_shot_takes_time_to_land_test() {
  let d = duel()
  let target = room_id(d.enemy, Weapons)
  let d =
    Duel(
      ..d,
      enemy: unshielded(d.enemy),
      player: arm(d.player, [charged(PulseLaser, target)]),
    )
    |> duel.advance(200)
  assert d.enemy.hull == d.enemy.max_hull
  assert d.shots != []
  let d = duel.advance(d, flight)
  assert d.enemy.hull < d.enemy.max_hull
  assert d.shots == []
}

pub fn each_shield_layer_stops_one_laser_shot_test() {
  let d = duel()
  let target = room_id(d.enemy, Weapons)
  let player =
    arm(d.player, [charged(PulseLaser, target), charged(HeavyLaser, target)])
  let d = Duel(..d, player:) |> duel.advance(flight)
  // Three shots against two layers: the pulse laser's two take the layers
  // down, the heavy laser lands.
  assert d.enemy.layers == 0
  assert d.enemy.hull == d.enemy.max_hull - ship.shot_damage(HeavyLaser)
}

pub fn a_hit_damages_hull_and_the_room_system_test() {
  let d = duel()
  let target = room_id(d.enemy, Weapons)
  let d =
    Duel(
      ..d,
      enemy: unshielded(d.enemy),
      player: arm(d.player, [charged(HeavyLaser, target)]),
    )
    |> duel.advance(flight)
  assert d.enemy.hull == d.enemy.max_hull - ship.shot_damage(HeavyLaser)
  assert ship.intact(d.enemy, Weapons) == ship.intact(ship.enemy(), Weapons) - 1
}

pub fn a_missile_ignores_shields_and_uses_ammo_test() {
  let d = duel()
  let target = room_id(d.enemy, Shields)
  let player =
    Ship(..arm(d.player, [charged(LanceMissile, target)]), missiles: 1)
  let d = Duel(..d, player:) |> duel.advance(flight)
  assert d.enemy.hull == d.enemy.max_hull - ship.shot_damage(LanceMissile)
  assert ship.intact(d.enemy, Shields) == 0
  assert d.player.missiles == 0
}

pub fn without_missiles_the_rest_still_fire_test() {
  let d = duel()
  let target = room_id(d.enemy, Weapons)
  let player =
    Ship(
      ..arm(d.player, [
        charged(PulseLaser, target),
        charged(LanceMissile, target),
      ]),
      missiles: 0,
    )
  let d = Duel(..d, player:) |> duel.advance(200)
  assert list.length(d.shots) == ship.shots(PulseLaser)
}

pub fn a_ship_that_evades_everything_is_never_hit_test() {
  let d = duel()
  let dodger =
    unshielded(d.enemy)
    |> ship.update_system(Engines, fn(s) {
      ship.System(..s, level: 20, damage: 0)
    })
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

pub fn evading_makes_a_ship_dodge_test() {
  let d = duel() |> duel.evade(Player)
  assert ship.evasion(d.player, d.time) > ship.evasion(ship.player(), 0)
}

pub fn shields_regrow_up_to_their_maximum_test() {
  let d = duel()
  let d = Duel(..d, enemy: Ship(..d.enemy, layers: 0)) |> duel.advance(20_000)
  assert d.enemy.layers == ship.max_layers(d.enemy)
}

pub fn damaged_systems_mend_by_themselves_test() {
  let d = duel()
  let d =
    Duel(..d, player: ship.damage_system(d.player, Weapons, 2))
    |> duel.advance(20_000)
  assert ship.intact(d.player, Weapons) == ship.intact(ship.player(), Weapons)
}

pub fn the_duel_ends_when_a_hull_breaks_test() {
  let d = duel()
  let d = Duel(..d, enemy: Ship(..d.enemy, hull: 0)) |> duel.advance(100)
  assert d.winner == Some(Player)
  let d = duel()
  let d = Duel(..d, player: Ship(..d.player, hull: 0)) |> duel.advance(100)
  assert d.winner == Some(Enemy)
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
  let d = duel.target(d, 1, Some(target))
  let assert [_, w, ..] = d.player.weapons
  assert w.target == Some(target)
}

// Seeds come from the clock, which may be negative on the BEAM. A negative
// seed would give negative rolls, and every roll would count as a success.
pub fn any_seed_is_made_usable_test() {
  assert duel.new(-123_456_789).seed >= 0
}
