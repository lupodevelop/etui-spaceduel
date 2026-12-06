//// A ship: three systems in three rooms, its weapons, and the rules that
//// follow from them alone. Time and combat live in `spaceduel/duel`.

import gleam/int
import gleam/list
import gleam/option.{type Option, None}

pub type SystemKind {
  Shields
  Weapons
  Engines
}

/// `damage` takes levels away; `repair` is the time, in ms, already spent
/// mending the next one.
pub type System {
  System(kind: SystemKind, level: Int, damage: Int, repair: Int)
}

/// Rooms sit in a row; `id` is also the room's place from the left.
pub type Room {
  Room(id: Int, system: SystemKind)
}

pub type WeaponKind {
  PulseLaser
  HeavyLaser
  LanceMissile
}

pub type Weapon {
  Weapon(kind: WeaponKind, charge: Int, target: Option(Int))
}

/// `evading_until` and `evade_at` are duel times in ms: the end of the
/// current evasive manoeuvre, and when the next one may start.
pub type Ship {
  Ship(
    name: String,
    hull: Int,
    max_hull: Int,
    systems: List(System),
    rooms: List(Room),
    weapons: List(Weapon),
    layers: Int,
    regen: Int,
    missiles: Int,
    evading_until: Int,
    evade_at: Int,
  )
}

/// How long an evasive manoeuvre lasts, and how long until the next one.
pub const evade_ms = 2000

pub const evade_cooldown = 12_000

const evade_bonus = 35

pub fn player() -> Ship {
  Ship(
    name: "Halcyon",
    hull: 30,
    max_hull: 30,
    systems: [system(Shields, 2), system(Weapons, 3), system(Engines, 2)],
    rooms: [Room(0, Engines), Room(1, Shields), Room(2, Weapons)],
    weapons: [weapon(PulseLaser), weapon(HeavyLaser), weapon(LanceMissile)],
    layers: 2,
    regen: 0,
    missiles: 8,
    evading_until: 0,
    evade_at: 0,
  )
}

pub fn enemy() -> Ship {
  Ship(
    name: "Grey Lantern",
    hull: 32,
    max_hull: 32,
    systems: [system(Shields, 2), system(Weapons, 4), system(Engines, 1)],
    rooms: [Room(0, Weapons), Room(1, Shields), Room(2, Engines)],
    weapons: [weapon(PulseLaser), weapon(HeavyLaser), weapon(PulseLaser)],
    layers: 2,
    regen: 0,
    missiles: 0,
    evading_until: 0,
    evade_at: 0,
  )
}

fn system(kind: SystemKind, level: Int) -> System {
  System(kind:, level:, damage: 0, repair: 0)
}

fn weapon(kind: WeaponKind) -> Weapon {
  Weapon(kind:, charge: 0, target: None)
}

// ─── Weapons ─────────────────────────────────────────────────────

/// Time to charge, in ms.
pub fn charge_time(kind: WeaponKind) -> Int {
  case kind {
    PulseLaser -> 8000
    HeavyLaser -> 10_000
    LanceMissile -> 12_000
  }
}

pub fn shots(kind: WeaponKind) -> Int {
  case kind {
    PulseLaser -> 2
    _ -> 1
  }
}

/// Hull damage of one shot. A shot also takes one level off the system in
/// the room it hits, a missile two.
pub fn shot_damage(kind: WeaponKind) -> Int {
  case kind {
    PulseLaser -> 1
    _ -> 2
  }
}

/// Missiles pass through shields and use ammunition.
pub fn is_missile(kind: WeaponKind) -> Bool {
  kind == LanceMissile
}

pub fn weapon_name(kind: WeaponKind) -> String {
  case kind {
    PulseLaser -> "Pulse laser"
    HeavyLaser -> "Heavy laser"
    LanceMissile -> "Missile"
  }
}

/// Which weapons run: the first ones, one per intact weapons level.
pub fn armed(s: Ship) -> List(Bool) {
  let working = intact(s, Weapons)
  list.index_map(s.weapons, fn(_, i) { i < working })
}

// ─── Systems ─────────────────────────────────────────────────────

pub fn system_of(s: Ship, kind: SystemKind) -> Result(System, Nil) {
  list.find(s.systems, fn(sys) { sys.kind == kind })
}

pub fn room_of(s: Ship, kind: SystemKind) -> Result(Room, Nil) {
  list.find(s.rooms, fn(r) { r.system == kind })
}

pub fn room(s: Ship, id: Int) -> Result(Room, Nil) {
  list.find(s.rooms, fn(r) { r.id == id })
}

/// Levels of a system that still work.
pub fn intact(s: Ship, kind: SystemKind) -> Int {
  case system_of(s, kind) {
    Ok(sys) -> sys.level - sys.damage
    Error(Nil) -> 0
  }
}

pub fn update_system(
  s: Ship,
  kind: SystemKind,
  f: fn(System) -> System,
) -> Ship {
  Ship(
    ..s,
    systems: list.map(s.systems, fn(sys) {
      case sys.kind == kind {
        True -> f(sys)
        False -> sys
      }
    }),
  )
}

pub fn damage_system(s: Ship, kind: SystemKind, amount: Int) -> Ship {
  update_system(s, kind, fn(sys) {
    System(..sys, damage: int.min(sys.damage + amount, sys.level))
  })
}

/// Mends one level.
pub fn repair_system(s: Ship, kind: SystemKind) -> Ship {
  update_system(s, kind, fn(sys) {
    System(..sys, damage: int.max(sys.damage - 1, 0), repair: 0)
  })
}

pub fn max_layers(s: Ship) -> Int {
  intact(s, Shields)
}

pub fn system_name(kind: SystemKind) -> String {
  case kind {
    Shields -> "SHIELDS"
    Weapons -> "WEAPONS"
    Engines -> "ENGINES"
  }
}

// ─── Evasion ─────────────────────────────────────────────────────

/// Chance, in percent, that an incoming shot misses at `time`.
pub fn evasion(s: Ship, time: Int) -> Int {
  let bonus = case time < s.evading_until {
    True -> evade_bonus
    False -> 0
  }
  intact(s, Engines) * 10 + bonus
}

pub fn evade_ready(s: Ship, time: Int) -> Bool {
  time >= s.evade_at && intact(s, Engines) > 0
}

/// Start an evasive manoeuvre at `time`, if the engines are ready for one.
pub fn evade(s: Ship, time: Int) -> Ship {
  case evade_ready(s, time) {
    True ->
      Ship(..s, evading_until: time + evade_ms, evade_at: time + evade_cooldown)
    False -> s
  }
}
