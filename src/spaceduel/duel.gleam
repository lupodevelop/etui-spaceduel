//// Two ships and the time between them. `advance` moves the duel forward in
//// fixed 100 ms steps, so the outcome depends only on the seed and on the
//// orders given, not on how often the screen is drawn.

import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import spaceduel/ai
import spaceduel/ship.{type Ship, type WeaponKind, Ship, Weapon}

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

pub type Duel {
  Duel(
    player: Ship,
    enemy: Ship,
    seed: Int,
    time: Int,
    spare: Int,
    winner: Option(Side),
    marks: List(Mark),
    shots: List(Shot),
    enemy_ai: Bool,
  )
}

const step = 100

const shield_regen_ms = 3000

const repair_ms = 5000

/// How long the screen shows where a shot landed.
pub const mark_ms = 900

const volley_gap = 200

/// Time in flight.
pub fn flight(kind: WeaponKind) -> Int {
  case kind {
    ship.PulseLaser -> 600
    ship.HeavyLaser -> 700
    ship.LanceMissile -> 1100
  }
}

pub fn new(seed: Int) -> Duel {
  Duel(
    player: ship.player(),
    enemy: ship.enemy(),
    seed: int.absolute_value(seed) % 2_147_483_648,
    time: 0,
    spare: 0,
    winner: None,
    marks: [],
    shots: [],
    enemy_ai: True,
  )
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

/// Aim the player's weapon at `index` at a room of the enemy, or stop it.
pub fn target(d: Duel, index: Int, room: Option(Int)) -> Duel {
  let weapons =
    list.index_map(d.player.weapons, fn(w, i) {
      case i == index {
        True -> Weapon(..w, target: room)
        False -> w
      }
    })
  Duel(..d, player: Ship(..d.player, weapons:))
}

pub fn evade(d: Duel, side: Side) -> Duel {
  put(d, side, ship.evade(get(d, side), d.time))
}

/// Weapons that will fire in the next volley: running, aimed, and with
/// ammunition if they need it.
pub fn in_volley(s: Ship) -> List(Bool) {
  list.zip(s.weapons, ship.armed(s))
  |> list.map(fn(pair) {
    let #(w, on) = pair
    on
    && option.is_some(w.target)
    && { !ship.is_missile(w.kind) || s.missiles > 0 }
  })
}

/// Time until the next volley, in ms, or `Error(Nil)` when nothing is aimed.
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
    |> charge(Player)
    |> charge(Enemy)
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

// ─── Weapons ─────────────────────────────────────────────────────

/// Charge the running weapons. Once every weapon in the volley is full, they
/// all fire, one shot after another.
fn charge(d: Duel, side: Side) -> Duel {
  let s = get(d, side)
  let weapons =
    list.zip(s.weapons, ship.armed(s))
    |> list.map(fn(pair) {
      let #(w, on) = pair
      case on {
        True ->
          Weapon(
            ..w,
            charge: int.min(w.charge + step, ship.charge_time(w.kind)),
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
    shot(d, other(s.from), s.kind, s.room)
  })
}

fn shot(d: Duel, side: Side, kind: WeaponKind, room_id: Int) -> Duel {
  let s = get(d, side)
  let #(r, seed) = roll(d.seed)
  let d = Duel(..d, seed:)
  let mark = fn(d: Duel, outcome, damage) {
    Duel(..d, marks: [
      Mark(side:, room: room_id, outcome:, damage:, at: d.time),
      ..d.marks
    ])
  }
  case r < ship.evasion(s, d.time), !ship.is_missile(kind) && s.layers > 0 {
    True, _ -> mark(d, Miss, 0)
    False, True ->
      put(d, side, Ship(..s, layers: s.layers - 1, regen: 0))
      |> mark(Blocked, 0)
    False, False -> {
      let damage = ship.shot_damage(kind)
      let levels = case ship.is_missile(kind) {
        True -> 2
        False -> 1
      }
      let s = Ship(..s, hull: int.max(s.hull - damage, 0))
      let s = case ship.room(s, room_id) {
        Ok(room) -> ship.damage_system(s, room.system, levels)
        Error(Nil) -> s
      }
      put(d, side, s) |> mark(Hit, damage)
    }
  }
}

// ─── Upkeep ──────────────────────────────────────────────────────

/// Shields regrow a layer at a time and damaged systems mend a level at a
/// time.
fn upkeep(d: Duel, side: Side) -> Duel {
  let s = get(d, side)
  let max = ship.max_layers(s)
  let s = case s.layers >= max {
    True -> Ship(..s, layers: max, regen: 0)
    False if s.regen + step >= shield_regen_ms ->
      Ship(..s, layers: s.layers + 1, regen: 0)
    False -> Ship(..s, regen: s.regen + step)
  }
  let s =
    list.fold(s.systems, s, fn(s, sys) {
      case sys.damage > 0, sys.repair + step >= repair_ms {
        False, _ -> s
        True, True -> ship.repair_system(s, sys.kind)
        True, False ->
          ship.update_system(s, sys.kind, fn(x) {
            ship.System(..x, repair: x.repair + step)
          })
      }
    })
  put(d, side, s)
}

fn judge(d: Duel) -> Duel {
  case d.player.hull <= 0, d.enemy.hull <= 0 {
    True, _ -> Duel(..d, winner: Some(Enemy))
    False, True -> Duel(..d, winner: Some(Player))
    False, False -> d
  }
}
