//// Pixel art in the terminal. Each cell shows two pixels, one above the
//// other, as `▀` with the top pixel in the foreground and the bottom one in
//// the background. A picture is a function from pixel to colour.

import etui/buffer.{type Buffer}
import etui/geometry.{type Position, Position}
import etui/style.{type Color, Rgb}
import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/string
import spaceduel/duel.{type Mark, type Side, Blocked, Hit, Player}
import spaceduel/layout
import spaceduel/ship.{type Ship, type SystemKind, Engines, Shields, Weapons}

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
  let evading = time < s.evading_until
  let palette = colours(side)
  let top = gy * 2
  let bottom = top + 2 * layout.room_height
  let width = list.length(s.rooms) * layout.room_width
  fn(u, v) {
    let hu = case side {
      Player -> u
      _ -> last_u - u
    }
    let gu = u - gx
    let gv = v - top
    let in_grid = gu >= 0 && gu <= width && v >= top && v <= bottom
    case in_grid {
      True -> Some(grid(s, side, gu, gv, width, time, blasts))
      False -> outside(hu, v, s, time, flash, evading, palette)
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

/// A pixel of the row of rooms. `gu`, `gv` count from its top left corner.
fn grid(
  s: Ship,
  side: Side,
  gu: Int,
  gv: Int,
  width: Int,
  time: Int,
  blasts: List(#(Int, Int)),
) -> Color {
  let id = gu / layout.room_width
  let x = gu % layout.room_width
  let is_wall = x == 0 || gu == width || gv == 0 || gv == 2 * layout.room_height
  case is_wall, ship.room(s, id) {
    True, _ | _, Error(Nil) -> wall
    False, Ok(room) -> {
      let base = room_pixel(s, side, room.system, x, gv, gu, time)
      case list.key_find(blasts, id) {
        Ok(age) -> {
          let du = x - layout.room_width / 2
          let dv = gv - layout.room_height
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

/// Floor, and the system's icon drawn on it in a colour that shows its state.
fn room_pixel(
  s: Ship,
  side: Side,
  kind: SystemKind,
  x: Int,
  gv: Int,
  gu: Int,
  time: Int,
) -> Color {
  let level = case ship.system_of(s, kind) {
    Ok(sys) -> sys.level
    Error(Nil) -> 0
  }
  let working = ship.intact(s, kind)
  let tile = { gu + gv / 2 } % 2 == 0
  let floor = case working < level, tile {
    True, True -> Rgb(92, 50, 56)
    True, False -> Rgb(82, 44, 50)
    False, True -> Rgb(62, 66, 84)
    False, False -> Rgb(54, 58, 74)
  }
  // The icon fills rows 4 to 11 of the room, columns 2 to 8.
  let ix = case side, kind {
    Player, _ | _, Shields | _, Engines -> x - 2
    _, Weapons -> 8 - x
  }
  case icon(kind, ix, gv - 4) {
    "." -> floor
    pixel -> icon_colour(kind, pixel, working, level, x + gv + time / 150)
  }
}

fn icon_colour(
  kind: SystemKind,
  pixel: String,
  working: Int,
  level: Int,
  flicker: Int,
) -> Color {
  case working, pixel {
    0, _ ->
      case flicker % 5 {
        0 -> Rgb(255, 200, 80)
        _ -> Rgb(110, 36, 36)
      }
    w, _ if w < level -> Rgb(235, 140, 60)
    _, "*" -> Rgb(255, 170, 60)
    _, _ ->
      case kind {
        Shields -> Rgb(110, 180, 255)
        Weapons -> Rgb(255, 214, 90)
        Engines -> Rgb(140, 230, 150)
      }
  }
}

/// One pixel of a system's 7 × 8 icon, "." where there is none.
fn icon(kind: SystemKind, x: Int, y: Int) -> String {
  let rows = case kind {
    Shields -> [
      ".#####.", "#######", "#######", "#######", ".#####.", ".#####.",
      "..###..", "...#...",
    ]
    Weapons -> [
      ".......", "##.....", "###....", "#######", "#######", "###....",
      "##.....", ".......",
    ]
    Engines -> [
      "..###..", ".#####.", ".#####.", "..###..", "..***..", "..***..",
      "...*...", ".......",
    ]
  }
  case x >= 0 && x < 7 && y >= 0 && y < 8 {
    False -> "."
    True ->
      case list.drop(rows, y) {
        [row, ..] -> string.slice(row, x, 1)
        [] -> "."
      }
  }
}

/// Hull, engine flames and the shield glow, in the hull's own facing.
fn outside(
  u: Int,
  v: Int,
  s: Ship,
  time: Int,
  flash: Bool,
  evading: Bool,
  p: Palette,
) -> Option(Color) {
  case hull(u, v), flame(u, v) {
    True, _ -> Some(hull_pixel(u, v, p))
    False, True ->
      Some(case { v + u + time / 90 } % 3, evading {
        0, _ -> Rgb(255, 240, 150)
        1, True -> Rgb(255, 255, 255)
        1, False -> Rgb(255, 150, 40)
        _, _ -> Rgb(220, 80, 30)
      })
    False, False -> glow(u, v, s, flash)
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

/// Engine flames behind the pods. They burn white during an evasive
/// manoeuvre.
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
fn glow(u: Int, v: Int, s: Ship, flash: Bool) -> Option(Color) {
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
