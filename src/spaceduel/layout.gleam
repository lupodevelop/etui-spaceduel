//// Where everything sits on the screen, and what lies under a click. The
//// drawing in `spaceduel/ui` and the mouse handling in `spaceduel/game` both
//// read positions from here, so they always agree.

import gleam/list
import gleam/result
import spaceduel/duel.{type Duel, type Side, Enemy, Player}
import spaceduel/ship.{type Ship}

pub const min_width = 102

pub const min_height = 24

pub const room_width = 10

pub const room_height = 8

/// The ship drawing, in cells. Each cell holds two pixels, one above the other.
pub const ship_width = 47

pub const ship_height = 12

/// A rectangle in screen cells.
pub type Box {
  Box(x: Int, y: Int, w: Int, h: Int)
}

pub type Layout {
  Layout(fits: Bool, player: Box, enemy: Box, arms: Box, prompt: Int)
}

pub type Spot {
  WeaponSlot(Int)
  EvadeButton
  EnemyRoom(Int)
  Nowhere
}

pub fn layout(width: Int, height: Int) -> Layout {
  let ship_w = { width - 3 } / 2
  Layout(
    fits: width >= min_width && height >= min_height,
    player: Box(1, 1, ship_w, 16),
    enemy: Box(2 + ship_w, 1, ship_w, 16),
    arms: Box(1, 17, width - 2, 6),
    prompt: 23,
  )
}

pub fn panel(l: Layout, side: Side) -> Box {
  case side {
    Player -> l.player
    Enemy -> l.enemy
  }
}

/// Top left cell of a ship drawing, centred in its panel under two stat
/// lines.
pub fn ship_origin(l: Layout, side: Side) -> #(Int, Int) {
  let p = panel(l, side)
  #(p.x + { p.w - ship_width } / 2, p.y + 3)
}

/// Where the row of rooms starts inside the drawing. The player's ship faces
/// right and the enemy's left, so the rooms sit one cell further right on
/// the enemy, mirroring the hull around them.
pub fn grid_offset(side: Side) -> #(Int, Int) {
  case side {
    Player -> #(8, 2)
    Enemy -> #(9, 2)
  }
}

/// The room boxes of one ship, side by side.
pub fn rooms(l: Layout, side: Side, s: Ship) -> List(#(Int, Box)) {
  let #(ox, oy) = ship_origin(l, side)
  let #(gx, gy) = grid_offset(side)
  list.map(s.rooms, fn(r) {
    #(r.id, Box(ox + gx + r.id * room_width, oy + gy, room_width, room_height))
  })
}

pub fn weapon_rows(l: Layout, s: Ship) -> List(#(Int, Box)) {
  list.index_map(s.weapons, fn(_, i) {
    #(i, Box(l.arms.x + 2, l.arms.y + 1 + i, l.arms.w - 4, 1))
  })
}

pub fn evade_row(l: Layout, s: Ship) -> Box {
  Box(l.arms.x + 2, l.arms.y + 1 + list.length(s.weapons), l.arms.w - 4, 1)
}

pub fn inside(b: Box, x: Int, y: Int) -> Bool {
  x >= b.x && x < b.x + b.w && y >= b.y && y < b.y + b.h
}

/// What a click at `x`, `y` lands on.
pub fn pick(l: Layout, d: Duel, x: Int, y: Int) -> Spot {
  let find = fn(boxes: List(#(Int, Box)), wrap: fn(Int) -> Spot) {
    list.find(boxes, fn(pair) { inside(pair.1, x, y) })
    |> result.map(fn(pair) { wrap(pair.0) })
  }
  let evade = case inside(evade_row(l, d.player), x, y) {
    True -> Ok(EvadeButton)
    False -> Error(Nil)
  }
  find(rooms(l, Enemy, d.enemy), EnemyRoom)
  |> result.lazy_or(fn() { find(weapon_rows(l, d.player), WeaponSlot) })
  |> result.or(evade)
  |> result.unwrap(Nowhere)
}

/// The middle cell of a box, where a test would click.
pub fn centre(b: Box) -> #(Int, Int) {
  #(b.x + b.w / 2, b.y + b.h / 2)
}
