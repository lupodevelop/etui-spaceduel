//// Pixel art in the terminal. Each cell shows two pixels, one above the
//// other, as `▀` with the top pixel in the foreground and the bottom one in
//// the background. A picture is a function from pixel to colour.

import etui/buffer.{type Buffer}
import etui/geometry.{type Position, Position}
import etui/style.{type Color, Rgb}
import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import spaceduel/duel.{type Mark, type Side, Blocked, Hit, Player}
import spaceduel/layout
import spaceduel/ship.{type Ship}

pub type Picture =
  fn(Int, Int) -> Option(Color)

/// Paint `w` × `h` cells at `x`, `y`. Cells with no pixel at all are left as
/// they are.
pub fn paint(
  buf: Buffer,
  x: Int,
  y: Int,
  w: Int,
  h: Int,
  pic: Picture,
) -> Buffer {
  use buf, cy <- int.range(0, h, buf)
  use buf, cx <- int.range(0, w, buf)
  let at = Position(x + cx, y + cy)
  case pic(cx, cy * 2), pic(cx, cy * 2 + 1) {
    None, None -> buf
    Some(top), None -> cell(buf, at, "▀", top, style.Default)
    None, Some(bottom) -> cell(buf, at, "▄", bottom, style.Default)
    Some(top), Some(bottom) -> cell(buf, at, "▀", top, bottom)
  }
}

fn cell(
  buf: Buffer,
  at: Position,
  glyph: String,
  fg: Color,
  bg: Color,
) -> Buffer {
  let st = style.default_style() |> style.with_fg(fg) |> style.with_bg(bg)
  buffer.set_string(buf, at, glyph, st)
}

// ─── The ships ───────────────────────────────────────────────────

const last_u = 46

const wall = Rgb(34, 36, 46)

/// One ship, in cells of the ship drawing: `u` from 0 to 46 left to right,
/// `v` from 0 to 23 in pixels top to bottom. The player's ship faces right,
/// the enemy's is the same hull mirrored.
pub fn ship(side: Side, s: Ship, time: Int, marks: List(Mark)) -> Picture {
  let #(gx, gy) = layout.grid_offset(side)
  let blasts =
    list.filter_map(marks, fn(m) {
      case m.side == side && m.outcome == Hit {
        True -> Ok(#(m.room, time - m.at))
        False -> Error(Nil)
      }
    })
  let flash =
    list.any(marks, fn(m) {
      m.side == side && m.outcome == Blocked && time - m.at < 300
    })
  let palette = colours(side)
  fn(u, v) {
    let hu = case side {
      Player -> u
      _ -> last_u - u
    }
    let gu = u - gx
    let top = gy * 2
    let bottom = top + 2 * 2 * layout.room_height
    let in_grid =
      gu >= 0 && gu < 3 * layout.room_width && v >= top && v < bottom
    case in_grid, gu == 3 * layout.room_width && v >= top && v <= bottom {
      _, True -> Some(wall)
      True, _ -> Some(floor(s, gu, v - top, u, v, time, blasts))
      False, False ->
        case v == bottom && gu >= 0 && gu <= 3 * layout.room_width {
          True -> Some(wall)
          False -> outside(hu, v, s, time, flash, palette)
        }
    }
  }
}

type Palette {
  Palette(light: Color, dark: Color, edge: Color, accent: Color)
}

fn colours(side: Side) -> Palette {
  case side {
    Player ->
      Palette(
        light: Rgb(170, 178, 196),
        dark: Rgb(132, 140, 160),
        edge: Rgb(72, 78, 96),
        accent: Rgb(90, 190, 255),
      )
    _ ->
      Palette(
        light: Rgb(150, 126, 128),
        dark: Rgb(116, 96, 100),
        edge: Rgb(64, 48, 52),
        accent: Rgb(255, 110, 90),
      )
  }
}

/// A pixel of the room grid. `gu`, `gv` count from the grid's top left.
fn floor(
  s: Ship,
  gu: Int,
  gv: Int,
  u: Int,
  v: Int,
  time: Int,
  blasts: List(#(Int, Int)),
) -> Color {
  let col = gu / layout.room_width
  let row = gv / { 2 * layout.room_height }
  let is_wall =
    gu % layout.room_width == 0 || gv % { 2 * layout.room_height } == 0
  case is_wall, list.find(s.rooms, fn(r) { r.col == col && r.row == row }) {
    True, _ -> wall
    False, Error(Nil) -> wall
    False, Ok(room) -> {
      let base = room_pixel(s, room, u, v, time)
      case list.key_find(blasts, room.id) {
        Ok(age) -> {
          // Distance from the room's centre, in pixels of the grid.
          let du = gu - { col * layout.room_width + layout.room_width / 2 }
          let dv = gv - { row * 2 * layout.room_height + layout.room_height }
          blast(du * du + dv * dv, age, base)
        }
        Error(Nil) -> base
      }
    }
  }
}

/// An explosion growing out of a room's centre: a hot ring that cools from
/// white to red as it spreads, with smoke left behind it.
fn blast(distance2: Int, age: Int, base: Color) -> Color {
  let r = 1 + age / 70
  let inner = int.max(r - 2, 0)
  case distance2 <= r * r, distance2 >= inner * inner {
    True, True ->
      case age {
        a if a < 250 -> Rgb(255, 248, 210)
        a if a < 500 -> Rgb(255, 170, 60)
        _ -> Rgb(210, 70, 40)
      }
    True, False if age > 200 -> Rgb(74, 64, 66)
    _, _ -> base
  }
}

fn room_pixel(s: Ship, room: ship.Room, u: Int, v: Int, time: Int) -> Color {
  let tile = { u + v / 2 } % 2 == 0
  let damaged = case room.system {
    Some(kind) ->
      case ship.system(s, kind) {
        Ok(sys) -> sys.damage > 0
        Error(Nil) -> False
      }
    None -> False
  }
  case room.fire, room.breach, damaged {
    True, _, _ ->
      case { u + v + time / 120 } % 3 {
        0 -> Rgb(255, 120, 30)
        1 -> Rgb(255, 196, 70)
        _ -> Rgb(196, 56, 30)
      }
    _, True, _ ->
      case { u * 7 + v * 13 } % 11 == 0 {
        True -> Rgb(190, 200, 255)
        False -> Rgb(16, 22, 50)
      }
    _, _, True ->
      case tile {
        True -> Rgb(98, 52, 58)
        False -> Rgb(88, 46, 52)
      }
    _, _, _ -> room_floor(tile)
  }
}

pub fn room_floor(tile: Bool) -> Color {
  case tile {
    True -> Rgb(62, 66, 84)
    False -> Rgb(54, 58, 74)
  }
}

/// Hull, engine flames and the shield bubble, in the hull's own facing.
fn outside(
  u: Int,
  v: Int,
  s: Ship,
  time: Int,
  flash: Bool,
  p: Palette,
) -> Option(Color) {
  case hull(u, v), flame(u, v) {
    True, _ -> Some(hull_pixel(u, v, p))
    False, True ->
      Some(case { v + time / 90 } % 3 {
        0 -> Rgb(255, 230, 120)
        1 -> Rgb(255, 150, 40)
        _ -> Rgb(220, 80, 30)
      })
    False, False -> bubble(u, v, s, flash)
  }
}

fn hull(u: Int, v: Int) -> Bool {
  let body =
    u >= 6
    && u <= 39
    && v >= 2
    && v <= 21
    && !{ { u <= 7 || u >= 38 } && { v <= 3 || v >= 20 } }
  let nose =
    u >= 40
    && u <= last_u
    && int.absolute_value(2 * v - 23) <= { last_u - u } * 3
  let pods =
    u >= 1 && u <= 6 && { { v >= 3 && v <= 8 } || { v >= 15 && v <= 20 } }
  let core = u >= 3 && u <= 6 && v >= 9 && v <= 14
  let fins =
    { v <= 1 && u >= 12 && u <= 22 && { v == 1 || { u >= 14 && u <= 20 } } }
    || {
      v >= 22 && u >= 12 && u <= 22 && { v == 22 || { u >= 14 && u <= 20 } }
    }
  body || nose || pods || core || fins
}

fn flame(u: Int, v: Int) -> Bool {
  u == 0 && { { v >= 4 && v <= 7 } || { v >= 16 && v <= 19 } }
}

fn hull_pixel(u: Int, v: Int, p: Palette) -> Color {
  let edge =
    !hull(u - 1, v) || !hull(u + 1, v) || !hull(u, v - 1) || !hull(u, v + 1)
  let stripe = u >= 36 && { v == 11 || v == 12 }
  let tips = v == 0 || v == 23 || { u >= 1 && u <= 6 && { v == 3 || v == 15 } }
  case edge, stripe || tips {
    True, _ -> p.edge
    False, True -> p.accent
    False, False ->
      case v < 12 {
        True -> p.light
        False -> p.dark
      }
  }
}

/// A glow hugging the hull, one pixel deep per shield layer, brighter just
/// after it stopped a shot.
fn bubble(u: Int, v: Int, s: Ship, flash: Bool) -> Option(Color) {
  let near = fn(r) {
    use found, du <- int.range(-r, r + 1, False)
    use found, dv <- int.range(-r, r + 1, found)
    found || hull(u + du, v + dv)
  }
  case s.layers > 0 && near(1), flash {
    True, True -> Some(Rgb(210, 236, 255))
    True, False -> Some(Rgb(80, 150, 255))
    False, _ ->
      case s.layers >= 2 && near(2) {
        True -> Some(Rgb(44, 86, 170))
        False -> None
      }
  }
}
