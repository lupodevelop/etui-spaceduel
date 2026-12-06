//// Where everything sits on the screen, and what lies under a click. The
//// drawing in `spaceduel/ui` and the mouse handling in `spaceduel/game` both
//// read positions from here, so they always agree.

import gleam/int
import gleam/list
import gleam/result
import spaceduel/duel.{type Duel, type Side, Enemy, Player}
import spaceduel/ship.{type Ship, type SystemKind}

pub const min_width = 92

pub const min_height = 30

pub const room_width = 13

pub const room_height = 5

pub const power_systems = [ship.Shields, ship.Weapons, ship.Engines, ship.Oxygen]

/// A rectangle in screen cells.
pub type Box {
  Box(x: Int, y: Int, w: Int, h: Int)
}

pub type Layout {
  Layout(
    fits: Bool,
    player: Box,
    enemy: Box,
    power: Box,
    arms: Box,
    log: Box,
    help: Int,
  )
}

pub type Spot {
  OwnCrew(Int)
  OwnRoom(Int)
  EnemyRoom(Int)
  PowerBar(SystemKind)
  WeaponSlot(Int)
  Nowhere
}

pub fn layout(width: Int, height: Int) -> Layout {
  let ship_w = { width - 3 } / 2
  let bottom = 17
  let bottom_h = height - bottom - 1
  Layout(
    fits: width >= min_width && height >= min_height,
    player: Box(1, 1, ship_w, 16),
    enemy: Box(2 + ship_w, 1, ship_w, 16),
    power: Box(1, bottom, 30, bottom_h),
    arms: Box(32, bottom, 34, bottom_h),
    log: Box(67, bottom, width - 68, bottom_h),
    help: height - 1,
  )
}

pub fn panel(l: Layout, side: Side) -> Box {
  case side {
    Player -> l.player
    Enemy -> l.enemy
  }
}

/// The room boxes of one ship, centred in its panel under three stat lines.
pub fn rooms(l: Layout, side: Side, s: Ship) -> List(#(Int, Box)) {
  let p = panel(l, side)
  let cols = list.fold(s.rooms, 0, fn(n, r) { int.max(n, r.col + 1) })
  let x0 = p.x + { p.w - cols * room_width } / 2
  let y0 = p.y + 5
  list.map(s.rooms, fn(r) {
    #(
      r.id,
      Box(
        x0 + r.col * room_width,
        y0 + r.row * room_height,
        room_width,
        room_height,
      ),
    )
  })
}

/// Two cells per crew member on the third line of their room.
pub fn crew_marks(l: Layout, side: Side, s: Ship) -> List(#(Int, Box)) {
  let boxes = rooms(l, side, s)
  list.flat_map(boxes, fn(pair) {
    let #(id, b) = pair
    s.crew
    |> list.filter(fn(c) { c.room == id })
    |> list.index_map(fn(c, i) { #(c.id, Box(b.x + 1 + i * 3, b.y + 2, 2, 1)) })
  })
}

pub fn power_rows(l: Layout) -> List(#(SystemKind, Box)) {
  list.index_map(power_systems, fn(kind, i) {
    #(kind, Box(l.power.x + 1, l.power.y + 1 + i, l.power.w - 2, 1))
  })
}

pub fn weapon_rows(l: Layout, s: Ship) -> List(#(Int, Box)) {
  list.index_map(s.weapons, fn(_, i) {
    #(i, Box(l.arms.x + 1, l.arms.y + 1 + i, l.arms.w - 2, 1))
  })
}

/// Crew list under the weapons, one line each.
pub fn crew_rows(l: Layout, s: Ship) -> List(#(Int, Box)) {
  let top = l.arms.y + 2 + list.length(s.weapons)
  list.index_map(s.crew, fn(c, i) {
    #(c.id, Box(l.arms.x + 1, top + i, l.arms.w - 2, 1))
  })
}

pub fn inside(b: Box, x: Int, y: Int) -> Bool {
  x >= b.x && x < b.x + b.w && y >= b.y && y < b.y + b.h
}

/// What a click at `x`, `y` lands on. Crew come before the room they stand in.
pub fn pick(l: Layout, d: Duel, x: Int, y: Int) -> Spot {
  let find = fn(boxes: List(#(a, Box)), wrap: fn(a) -> Spot) {
    case list.find(boxes, fn(pair) { inside(pair.1, x, y) }) {
      Ok(#(key, _)) -> Ok(wrap(key))
      Error(Nil) -> Error(Nil)
    }
  }
  [
    fn() { find(crew_marks(l, Player, d.player), OwnCrew) },
    fn() { find(crew_rows(l, d.player), OwnCrew) },
    fn() { find(rooms(l, Player, d.player), OwnRoom) },
    fn() { find(rooms(l, Enemy, d.enemy), EnemyRoom) },
    fn() { find(power_rows(l), PowerBar) },
    fn() { find(weapon_rows(l, d.player), WeaponSlot) },
  ]
  |> list.find_map(fn(try) { try() })
  |> result.unwrap(Nowhere)
}

/// The middle cell of a box, where a test would click.
pub fn centre(b: Box) -> #(Int, Int) {
  #(b.x + b.w / 2, b.y + b.h / 2)
}
