//// A ship: its systems, rooms, crew and weapons, and the rules that follow
//// from them alone. Time and combat live in `spaceduel/duel`.

import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}

pub type SystemKind {
  Shields
  Weapons
  Engines
  Oxygen
  Helm
}

/// `level` is the most power the system takes, `damage` takes levels away.
/// Power stays assigned while damaged, so a repaired level works again at
/// once. The helm draws no reactor power: it works while it is not broken.
pub type System {
  System(kind: SystemKind, level: Int, power: Int, damage: Int)
}

/// A room on the ship's grid. `work` is the crew effort, in ms, already spent
/// on the room's current problem: fire first, then a breach, then damage.
pub type Room {
  Room(
    id: Int,
    system: Option(SystemKind),
    col: Int,
    row: Int,
    fire: Bool,
    breach: Bool,
    work: Int,
  )
}

/// `walk` is how long, in ms, the crew member still needs to reach `room`.
pub type Crew {
  Crew(id: Int, name: String, room: Int, health: Int, walk: Int)
}

pub type WeaponKind {
  PulseLaser
  LanceMissile
  HeavyLaser
}

pub type Weapon {
  Weapon(kind: WeaponKind, charge: Int, target: Option(Int))
}

pub type Ship {
  Ship(
    name: String,
    hull: Int,
    max_hull: Int,
    reactor: Int,
    systems: List(System),
    rooms: List(Room),
    crew: List(Crew),
    weapons: List(Weapon),
    layers: Int,
    regen: Int,
    oxygen: Int,
    missiles: Int,
  )
}

const walk_ms = 1500

pub fn player() -> Ship {
  Ship(
    name: "Halcyon",
    hull: 30,
    max_hull: 30,
    reactor: 10,
    systems: [
      System(Shields, level: 4, power: 4, damage: 0),
      System(Weapons, level: 4, power: 4, damage: 0),
      System(Engines, level: 2, power: 1, damage: 0),
      System(Oxygen, level: 1, power: 1, damage: 0),
      System(Helm, level: 1, power: 0, damage: 0),
    ],
    rooms: [
      room(0, Some(Helm), 0, 0),
      room(1, Some(Shields), 1, 0),
      room(2, Some(Weapons), 2, 0),
      room(3, Some(Engines), 0, 1),
      room(4, Some(Oxygen), 1, 1),
      room(5, None, 2, 1),
    ],
    crew: [
      Crew(id: 1, name: "Ines", room: 0, health: 100, walk: 0),
      Crew(id: 2, name: "Tomas", room: 2, health: 100, walk: 0),
      Crew(id: 3, name: "Wren", room: 3, health: 100, walk: 0),
      Crew(id: 4, name: "Oriel", room: 1, health: 100, walk: 0),
    ],
    weapons: [
      Weapon(PulseLaser, charge: 0, target: None),
      Weapon(HeavyLaser, charge: 0, target: None),
      Weapon(LanceMissile, charge: 0, target: None),
    ],
    layers: 1,
    regen: 0,
    oxygen: 100,
    missiles: 10,
  )
}

/// The enemy of the `round`th duel: each win brings a sturdier one.
pub fn enemy_for(round: Int) -> Ship {
  let s = enemy()
  let hull = s.max_hull + 4 * int.max(round - 1, 0)
  Ship(..s, hull:, max_hull: hull)
}

pub fn enemy() -> Ship {
  Ship(
    name: "Grey Lantern",
    hull: 30,
    max_hull: 30,
    reactor: 10,
    systems: [
      System(Shields, level: 4, power: 4, damage: 0),
      System(Weapons, level: 4, power: 4, damage: 0),
      System(Engines, level: 1, power: 1, damage: 0),
      System(Oxygen, level: 1, power: 1, damage: 0),
      System(Helm, level: 1, power: 0, damage: 0),
    ],
    rooms: [
      room(0, Some(Weapons), 0, 0),
      room(1, Some(Shields), 1, 0),
      room(2, Some(Helm), 2, 0),
      room(3, Some(Oxygen), 0, 1),
      room(4, Some(Engines), 1, 1),
      room(5, None, 2, 1),
    ],
    crew: [
      Crew(id: 1, name: "Vask", room: 2, health: 100, walk: 0),
      Crew(id: 2, name: "Murr", room: 0, health: 100, walk: 0),
      Crew(id: 3, name: "Sel", room: 1, health: 100, walk: 0),
    ],
    weapons: [
      Weapon(HeavyLaser, charge: 0, target: None),
      Weapon(PulseLaser, charge: 0, target: None),
      Weapon(HeavyLaser, charge: 0, target: None),
    ],
    layers: 1,
    regen: 0,
    oxygen: 100,
    missiles: 0,
  )
}

fn room(id: Int, system: Option(SystemKind), col: Int, row: Int) -> Room {
  Room(id:, system:, col:, row:, fire: False, breach: False, work: 0)
}

// ─── Weapons ─────────────────────────────────────────────────────

/// Weapon power needed to run it.
pub fn cost(kind: WeaponKind) -> Int {
  case kind {
    PulseLaser -> 2
    LanceMissile -> 1
    HeavyLaser -> 1
  }
}

/// Time to charge, in ms.
pub fn charge_time(kind: WeaponKind) -> Int {
  case kind {
    PulseLaser -> 9000
    LanceMissile -> 11_000
    HeavyLaser -> 12_000
  }
}

pub fn shots(kind: WeaponKind) -> Int {
  case kind {
    PulseLaser -> 2
    _ -> 1
  }
}

/// Damage of one shot.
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
    LanceMissile -> "Lance missile"
    HeavyLaser -> "Heavy laser"
  }
}

/// Which weapons run, in order: each takes its cost from the usable weapons
/// power until there is not enough left.
pub fn powered_weapons(s: Ship) -> List(Bool) {
  let #(_, on) =
    list.map_fold(s.weapons, usable(s, Weapons), fn(left, w) {
      case cost(w.kind) <= left {
        True -> #(left - cost(w.kind), True)
        False -> #(left, False)
      }
    })
  on
}

// ─── Systems and power ───────────────────────────────────────────

pub fn system(s: Ship, kind: SystemKind) -> Result(System, Nil) {
  list.find(s.systems, fn(sys) { sys.kind == kind })
}

pub fn room_of(s: Ship, kind: SystemKind) -> Result(Room, Nil) {
  list.find(s.rooms, fn(r) { r.system == Some(kind) })
}

/// Power the system can use now. The helm counts as one level while it works.
pub fn usable(s: Ship, kind: SystemKind) -> Int {
  case system(s, kind) {
    Ok(System(kind: Helm, level:, damage:, ..)) -> int.max(level - damage, 0)
    Ok(sys) -> int.min(sys.power, sys.level - sys.damage)
    Error(Nil) -> 0
  }
}

fn free_power(s: Ship) -> Int {
  s.reactor - list.fold(s.systems, 0, fn(sum, sys) { sum + sys.power })
}

fn update_system(s: Ship, kind: SystemKind, f: fn(System) -> System) -> Ship {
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

pub fn add_power(s: Ship, kind: SystemKind) -> Ship {
  let free = free_power(s)
  update_system(s, kind, fn(sys) {
    case kind != Helm && free > 0 && sys.power < sys.level - sys.damage {
      True -> System(..sys, power: sys.power + 1)
      False -> sys
    }
  })
}

pub fn remove_power(s: Ship, kind: SystemKind) -> Ship {
  update_system(s, kind, fn(sys) {
    System(..sys, power: int.max(sys.power - 1, 0))
  })
}

pub fn damage_system(s: Ship, kind: SystemKind, amount: Int) -> Ship {
  update_system(s, kind, fn(sys) {
    System(..sys, damage: int.min(sys.damage + amount, sys.level))
  })
}

/// Mends one level.
pub fn repair_system(s: Ship, kind: SystemKind) -> Ship {
  update_system(s, kind, fn(sys) {
    System(..sys, damage: int.max(sys.damage - 1, 0))
  })
}

pub fn max_layers(s: Ship) -> Int {
  usable(s, Shields) / 2
}

// ─── Crew ────────────────────────────────────────────────────────

/// Crew standing in a room, not on their way to it.
pub fn crew_in(s: Ship, room_id: Int) -> List(Crew) {
  list.filter(s.crew, fn(c) { c.room == room_id && c.walk == 0 })
}

pub fn manned(s: Ship, kind: SystemKind) -> Bool {
  case room_of(s, kind) {
    Ok(r) -> crew_in(s, r.id) != []
    Error(Nil) -> False
  }
}

/// Chance, in percent, that an incoming shot misses.
pub fn evasion(s: Ship) -> Int {
  case manned(s, Helm) && usable(s, Helm) > 0 {
    False -> 0
    True ->
      usable(s, Engines)
      * 5
      + case manned(s, Engines) {
        True -> 5
        False -> 0
      }
  }
}

pub fn send_crew(s: Ship, crew_id: Int, room_id: Int) -> Ship {
  Ship(
    ..s,
    crew: list.map(s.crew, fn(c) {
      case c.id == crew_id && c.room != room_id {
        True -> Crew(..c, room: room_id, walk: walk_ms)
        False -> c
      }
    }),
  )
}
