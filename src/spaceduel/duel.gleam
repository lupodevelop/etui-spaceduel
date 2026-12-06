//// Two ships and the time between them. `advance` moves the duel forward in
//// fixed 100 ms steps, so the outcome depends only on the seed and on the
//// orders given, not on how often the screen is drawn.

import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/string
import spaceduel/ai
import spaceduel/ship.{type Ship, type WeaponKind, Crew, Room, Ship, Weapon}

pub type Side {
  Player
  Enemy
}

pub type Outcome {
  Hit
  Miss
  Blocked
}

/// Where a shot landed, for the screen to animate. `side` is the ship shot
/// at, `damage` what a hit took off its hull.
pub type Mark {
  Mark(side: Side, room: Int, outcome: Outcome, damage: Int, at: Int)
}

/// A shot on its way. It is resolved, hit, miss or blocked, when it lands.
pub type Shot {
  Shot(from: Side, kind: WeaponKind, room: Int, fired: Int, lands: Int)
}

/// Whose news a log line is: good for the player, bad, or neither.
pub type Tone {
  Good
  Bad
  Plain
}

pub type Line {
  Line(text: String, tone: Tone)
}

pub type Duel {
  Duel(
    player: Ship,
    enemy: Ship,
    seed: Int,
    time: Int,
    spare: Int,
    winner: Option(Side),
    log: List(Line),
    marks: List(Mark),
    shots: List(Shot),
    enemy_ai: Bool,
  )
}

const step = 100

const shield_regen_ms = 2000

const fire_out_ms = 2500

const breach_patch_ms = 4000

const repair_ms = 3000

/// How long the screen shows where a shot landed.
pub const mark_ms = 900

/// Time in flight, and the gap between the shots of one volley.
pub fn flight(kind: WeaponKind) -> Int {
  case kind {
    ship.PulseLaser -> 600
    ship.HeavyLaser -> 700
    ship.LanceMissile -> 1100
  }
}

const volley_gap = 200

const log_lines = 6

pub fn new(seed: Int) -> Duel {
  Duel(
    player: ship.player(),
    enemy: ship.enemy(),
    seed: int.absolute_value(seed) % 2_147_483_648,
    time: 0,
    spare: 0,
    winner: None,
    log: [],
    marks: [],
    shots: [],
    enemy_ai: True,
  )
}

/// A duel against the enemy of the `round`th duel.
pub fn new_round(seed: Int, round: Int) -> Duel {
  Duel(..new(seed), enemy: ship.enemy_for(round))
}

pub fn get(d: Duel, side: Side) -> Ship {
  case side {
    Player -> d.player
    Enemy -> d.enemy
  }
}

pub fn put(d: Duel, side: Side, s: Ship) -> Duel {
  case side {
    Player -> Duel(..d, player: s)
    Enemy -> Duel(..d, enemy: s)
  }
}

pub fn other(side: Side) -> Side {
  case side {
    Player -> Enemy
    Enemy -> Player
  }
}

/// Aim the player's weapon at `index` at a room of the enemy ship.
pub fn target(d: Duel, index: Int, room_id: Int) -> Duel {
  aim(d, Player, index, Some(room_id))
}

pub fn aim(d: Duel, side: Side, index: Int, target: Option(Int)) -> Duel {
  let s = get(d, side)
  let weapons =
    list.index_map(s.weapons, fn(w, i) {
      case i == index {
        True -> Weapon(..w, target:)
        False -> w
      }
    })
  put(d, side, Ship(..s, weapons:))
}

pub fn advance(d: Duel, ms: Int) -> Duel {
  case d.winner {
    Some(_) -> d
    None -> run(Duel(..d, spare: d.spare + ms))
  }
}

fn run(d: Duel) -> Duel {
  case d.winner, d.spare >= step {
    None, True -> run(tick(Duel(..d, spare: d.spare - step)))
    _, _ -> d
  }
}

fn tick(d: Duel) -> Duel {
  let d = Duel(..d, time: d.time + step)
  let d = case d.enemy_ai && d.time % 1000 == 0 {
    True -> Duel(..d, enemy: ai.orders(d.enemy, d.player))
    False -> d
  }
  let d =
    d
    |> attack(Player)
    |> attack(Enemy)
    |> land
    |> upkeep(Player)
    |> upkeep(Enemy)
    |> judge
  Duel(..d, marks: list.filter(d.marks, fn(m) { d.time - m.at < mark_ms }))
}

// ─── Randomness ──────────────────────────────────────────────────

/// A roll from 0 to 99 and the next seed.
fn roll(seed: Int) -> #(Int, Int) {
  let next = { seed * 1_103_515_245 + 12_345 } % 2_147_483_648
  #(next / 65_536 % 100, next)
}

fn chance(d: Duel, percent: Int) -> #(Bool, Duel) {
  let #(r, seed) = roll(d.seed)
  #(r < percent, Duel(..d, seed:))
}

fn say(d: Duel, text: String, tone: Tone) -> Duel {
  Duel(..d, log: list.take([Line(text:, tone:), ..d.log], log_lines))
}

// ─── Weapons ─────────────────────────────────────────────────────

/// Weapons in the next volley: powered, aimed, and with ammunition if they
/// need it.
pub fn in_volley(s: Ship) -> List(Bool) {
  list.zip(s.weapons, ship.powered_weapons(s))
  |> list.map(fn(pair) {
    let #(w, on) = pair
    on
    && option.is_some(w.target)
    && { !ship.is_missile(w.kind) || s.missiles > 0 }
  })
}

/// Time until a ship's next volley, in ms, or `Error(Nil)` when no weapon is
/// aimed and running.
pub fn next_volley(s: Ship) -> Result(Int, Nil) {
  list.zip(s.weapons, in_volley(s))
  |> list.filter_map(fn(pair) {
    case pair.1 {
      True -> Ok(ship.charge_time({ pair.0 }.kind) - { pair.0 }.charge)
      False -> Error(Nil)
    }
  })
  |> list.max(int.compare)
}

/// Charge the powered weapons, faster with someone in the weapons room. The
/// aimed ones hold their charge until all of them are full, then fire
/// together, so their shots arrive close enough to overwhelm the shields.
fn attack(d: Duel, side: Side) -> Duel {
  let s = get(d, side)
  let bonus = case ship.manned(s, ship.Weapons) {
    True -> step / 5
    False -> 0
  }
  let weapons =
    list.zip(s.weapons, ship.powered_weapons(s))
    |> list.map(fn(pair) {
      let #(w, on) = pair
      case on {
        True ->
          Weapon(
            ..w,
            charge: int.min(w.charge + step + bonus, ship.charge_time(w.kind)),
          )
        False -> Weapon(..w, charge: 0)
      }
    })
  let s = Ship(..s, weapons:)
  let volley = in_volley(s)
  let ready =
    list.zip(s.weapons, volley)
    |> list.all(fn(pair) {
      !pair.1 || { pair.0 }.charge >= ship.charge_time({ pair.0 }.kind)
    })
  case ready && list.contains(volley, True) {
    False -> put(d, side, s)
    True -> fire(d, side, s, volley)
  }
}

fn fire(d: Duel, side: Side, s: Ship, volley: List(Bool)) -> Duel {
  let #(#(shots, missiles), weapons) =
    list.zip(s.weapons, volley)
    |> list.map_fold(#([], s.missiles), fn(acc, pair) {
      let #(shots, missiles) = acc
      case pair {
        #(Weapon(target: Some(room), ..) as w, True) -> {
          let first = list.length(shots)
          let new =
            list.repeat(Nil, ship.shots(w.kind))
            |> list.index_map(fn(_, i) {
              let fired = d.time + { first + i } * volley_gap
              Shot(
                from: side,
                kind: w.kind,
                room:,
                fired:,
                lands: fired + flight(w.kind),
              )
            })
          let missiles = case ship.is_missile(w.kind) {
            True -> missiles - 1
            False -> missiles
          }
          #(#(list.append(shots, new), missiles), Weapon(..w, charge: 0))
        }
        #(w, _) -> #(acc, w)
      }
    })
  let d = put(d, side, Ship(..s, weapons:, missiles:))
  Duel(..d, shots: list.append(d.shots, shots))
}

/// Resolve the shots that arrive in this step.
fn land(d: Duel) -> Duel {
  let #(due, flying) = list.partition(d.shots, fn(s) { s.lands <= d.time })
  list.fold(due, Duel(..d, shots: flying), fn(d, s) {
    shot(d, s.from, s.kind, s.room)
  })
}

fn shot(d: Duel, from: Side, kind: WeaponKind, room_id: Int) -> Duel {
  let side = other(from)
  let s = get(d, side)
  let #(missed, d) = chance(d, ship.evasion(s))
  let mark = fn(d: Duel, outcome, damage) {
    Duel(..d, marks: [
      Mark(side:, room: room_id, outcome:, damage:, at: d.time),
      ..d.marks
    ])
  }
  let weapon = ship.weapon_name(kind)
  let #(whose, aimed) = case from {
    Player -> #("Your ", "enemy ")
    Enemy -> #("Enemy ", "your ")
  }
  let good_for_player = fn(good) {
    case good == { from == Player } {
      True -> Good
      False -> Bad
    }
  }
  case missed, !ship.is_missile(kind) && s.layers > 0 {
    True, _ ->
      mark(d, Miss, 0)
      |> say(whose <> weapon <> " misses", good_for_player(False))
    False, True ->
      put(d, side, Ship(..s, layers: s.layers - 1, regen: 0))
      |> mark(Blocked, 0)
      |> say(
        string.capitalise(aimed)
          <> "shields stop "
          <> string.lowercase(whose)
          <> weapon,
        good_for_player(False),
      )
    False, False -> {
      let damage = ship.shot_damage(kind)
      hit(d, side, kind, room_id)
      |> mark(Hit, damage)
      |> say(
        whose
          <> weapon
          <> " hits "
          <> aimed
          <> room_name(s, room_id)
          <> " −"
          <> int.to_string(damage),
        good_for_player(True),
      )
    }
  }
}

fn room_name(s: Ship, room_id: Int) -> String {
  case list.find(s.rooms, fn(r) { r.id == room_id }) {
    Ok(Room(system: Some(kind), ..)) ->
      case kind {
        ship.Shields -> "shields"
        ship.Weapons -> "weapons"
        ship.Engines -> "engines"
        ship.Oxygen -> "oxygen"
        ship.Helm -> "helm"
      }
    _ -> "hull"
  }
}

fn fire_chance(kind: WeaponKind) -> Int {
  case kind {
    ship.PulseLaser -> 6
    ship.HeavyLaser -> 12
    ship.LanceMissile -> 10
  }
}

fn breach_chance(kind: WeaponKind) -> Int {
  case kind {
    ship.PulseLaser -> 0
    ship.HeavyLaser -> 5
    ship.LanceMissile -> 15
  }
}

fn hit(d: Duel, side: Side, kind: WeaponKind, room_id: Int) -> Duel {
  let damage = ship.shot_damage(kind)
  let s = get(d, side)
  let s = Ship(..s, hull: int.max(s.hull - damage, 0))
  let s = case list.find(s.rooms, fn(r) { r.id == room_id }) {
    Ok(Room(system: Some(kind), ..)) -> ship.damage_system(s, kind, damage)
    _ -> s
  }
  let s = hurt(s, fn(c) { c.room == room_id && c.walk == 0 }, 10)
  let #(burns, d) = chance(d, fire_chance(kind))
  let #(breaks, d) = chance(d, breach_chance(kind))
  let s =
    update_rooms(s, fn(r) {
      case r.id == room_id {
        True -> Room(..r, fire: r.fire || burns, breach: r.breach || breaks)
        False -> r
      }
    })
  put(d, side, s)
}

fn hurt(s: Ship, who: fn(ship.Crew) -> Bool, amount: Int) -> Ship {
  Ship(
    ..s,
    crew: list.map(s.crew, fn(c) {
      case who(c) {
        True -> Crew(..c, health: c.health - amount)
        False -> c
      }
    }),
  )
}

fn update_rooms(s: Ship, f: fn(ship.Room) -> ship.Room) -> Ship {
  Ship(..s, rooms: list.map(s.rooms, f))
}

// ─── Upkeep: shields, crew, fire, air ────────────────────────────

fn upkeep(d: Duel, side: Side) -> Duel {
  let s = get(d, side)
  let s =
    s
    |> shields
    |> walk
    |> crew_work
    |> burn(d.time)
    |> breathe(d.time)
  let #(alive, dead) = list.partition(s.crew, fn(c) { c.health > 0 })
  let d = put(d, side, Ship(..s, crew: alive))
  list.fold(dead, d, fn(d, c) {
    case side {
      Player -> say(d, c.name <> " of your crew is lost", Bad)
      Enemy -> say(d, "Enemy crew " <> c.name <> " is lost", Good)
    }
  })
}

fn shields(s: Ship) -> Ship {
  let max = ship.max_layers(s)
  let rate = case ship.manned(s, ship.Shields) {
    True -> step * 3 / 2
    False -> step
  }
  case s.layers >= max {
    True -> Ship(..s, layers: max, regen: 0)
    False if s.regen + rate >= shield_regen_ms ->
      Ship(..s, layers: s.layers + 1, regen: 0)
    False -> Ship(..s, regen: s.regen + rate)
  }
}

fn walk(s: Ship) -> Ship {
  Ship(
    ..s,
    crew: list.map(s.crew, fn(c) { Crew(..c, walk: int.max(c.walk - step, 0)) }),
  )
}

/// Crew in a room work on its worst problem: fire, then a breach, then damage
/// to its system. More crew work faster.
fn crew_work(s: Ship) -> Ship {
  list.fold(s.rooms, s, fn(s, r) {
    let hands = list.length(ship.crew_in(s, r.id))
    let work = r.work + step * hands
    let damaged = case r.system {
      Some(kind) ->
        case ship.system(s, kind) {
          Ok(sys) -> sys.damage > 0
          Error(Nil) -> False
        }
      None -> False
    }
    let set = fn(s, room: ship.Room) {
      update_rooms(s, fn(x) {
        case x.id == room.id {
          True -> room
          False -> x
        }
      })
    }
    case hands, r.system {
      0, _ -> set(s, Room(..r, work: 0))
      _, _ if r.fire && work >= fire_out_ms ->
        set(s, Room(..r, fire: False, work: 0))
      _, _ if r.fire -> set(s, Room(..r, work:))
      _, _ if r.breach && work >= breach_patch_ms ->
        set(s, Room(..r, breach: False, work: 0))
      _, _ if r.breach -> set(s, Room(..r, work:))
      _, Some(kind) if damaged && work >= repair_ms ->
        set(s, Room(..r, work: 0)) |> ship.repair_system(kind)
      _, _ if damaged -> set(s, Room(..r, work:))
      _, _ -> set(s, Room(..r, work: 0))
    }
  })
}

/// Fire burns the crew in its room every step and its system every 4 s, and
/// dies down when the air runs out.
fn burn(s: Ship, time: Int) -> Ship {
  let burning = list.filter(s.rooms, fn(r) { r.fire })
  let s =
    hurt(
      s,
      fn(c) { c.walk == 0 && list.any(burning, fn(r) { r.id == c.room }) },
      1,
    )
  let s = case time % 4000 == 0 {
    True ->
      list.fold(burning, s, fn(s, r) {
        case r.system {
          Some(kind) -> ship.damage_system(s, kind, 1)
          None -> s
        }
      })
    False -> s
  }
  case s.oxygen < 10 {
    True -> update_rooms(s, fn(r) { Room(..r, fire: False) })
    False -> s
  }
}

/// Every half second the oxygen system adds air, breaches and fires take it,
/// and crew lose health while it is thin. With no working oxygen system the
/// air also thins by itself, one point every 2 s.
fn breathe(s: Ship, time: Int) -> Ship {
  case time % 500 == 0 {
    False -> s
    True -> {
      let count = fn(f) { list.length(list.filter(s.rooms, f)) }
      let delta =
        ship.usable(s, ship.Oxygen)
        * 2
        - count(fn(r: ship.Room) { r.breach })
        * 3
        - count(fn(r: ship.Room) { r.fire })
        - case ship.usable(s, ship.Oxygen) == 0 && time % 2000 == 0 {
          True -> 1
          False -> 0
        }
      let s = Ship(..s, oxygen: int.clamp(s.oxygen + delta, 0, 100))
      case s.oxygen < 20 {
        True -> hurt(s, fn(_) { True }, 5)
        False -> s
      }
    }
  }
}

fn judge(d: Duel) -> Duel {
  let broken = fn(s: Ship) { s.hull <= 0 || s.crew == [] }
  case broken(d.player), broken(d.enemy) {
    True, _ ->
      Duel(..d, winner: Some(Enemy))
      |> say("Your ship is lost", Bad)
    False, True ->
      Duel(..d, winner: Some(Player))
      |> say("The enemy ship is beaten", Good)
    False, False -> d
  }
}
