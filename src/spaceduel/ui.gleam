//// Draws the game into an etui buffer. Positions come from
//// `spaceduel/layout`; this module only decides what each place looks like.

import etui/buffer.{type Buffer}
import etui/geometry.{type Rect, Position}
import etui/style.{type Color, type Style, Rgb}
import etui/widgets/block
import gleam/int
import gleam/list
import gleam/option.{None, Some}
import gleam/string
import spaceduel/duel.{type Side, Blocked, Enemy, Hit, Miss, Player}
import spaceduel/game.{type Game}
import spaceduel/layout.{type Box, type Layout}
import spaceduel/ship.{type Ship}

const grey = Rgb(110, 116, 138)

const dim = Rgb(80, 84, 100)

const text = Rgb(214, 218, 230)

const ours = Rgb(110, 200, 255)

const theirs = Rgb(255, 124, 104)

const good = Rgb(120, 220, 130)

const bad = Rgb(235, 72, 72)

const shield = Rgb(96, 168, 255)

const flame = Rgb(255, 150, 40)

const air = Rgb(140, 170, 255)

const pick = Rgb(255, 214, 90)

pub fn view(g: Game, screen: Rect) -> Buffer {
  let buf = buffer.buffer_new(screen)
  let l = layout.layout(g.width, g.height)
  case l.fits {
    False -> too_small(buf, g)
    True ->
      buf
      |> title(g)
      |> ship_panel(l, g, Player)
      |> ship_panel(l, g, Enemy)
      |> power_panel(l, g)
      |> arms_panel(l, g)
      |> log_panel(l, g)
      |> help(l, g)
  }
}

// ─── Small helpers ───────────────────────────────────────────────

fn fg(c: Color) -> Style {
  style.default_style() |> style.with_fg(c)
}

fn put(buf: Buffer, x: Int, y: Int, s: String, st: Style) -> Buffer {
  buffer.set_string(buf, Position(x, y), s, st)
}

fn rect(b: Box) -> Rect {
  geometry.rect_new(b.x, b.y, b.w, b.h)
}

fn frame(buf: Buffer, b: Box, name: String, colour: Color) -> Buffer {
  block.block_new()
  |> block.with_border(block.Rounded)
  |> block.with_colors(colour, style.Default)
  |> block.with_title(name, block.Top)
  |> block.render(buf, rect(b), _)
}

fn bar(value: Int, max: Int, width: Int) -> String {
  let filled = case max {
    0 -> 0
    _ -> int.clamp(value * width / max, 0, width)
  }
  string.repeat("█", filled) <> string.repeat("░", width - filled)
}

fn short(kind: ship.SystemKind) -> String {
  case kind {
    ship.Shields -> "SHIELDS"
    ship.Weapons -> "WEAPONS"
    ship.Engines -> "ENGINES"
    ship.Oxygen -> "OXYGEN"
    ship.Helm -> "HELM"
  }
}

fn long(kind: ship.SystemKind) -> String {
  case kind {
    ship.Shields -> "Shields"
    ship.Weapons -> "Weapons"
    ship.Engines -> "Engines"
    ship.Oxygen -> "Oxygen"
    ship.Helm -> "Helm"
  }
}

fn accent(side: Side) -> Color {
  case side {
    Player -> ours
    Enemy -> theirs
  }
}

// ─── Parts of the screen ─────────────────────────────────────────

fn too_small(buf: Buffer, g: Game) -> Buffer {
  let need =
    "Make the terminal at least "
    <> int.to_string(layout.min_width)
    <> "×"
    <> int.to_string(layout.min_height)
  put(buf, 1, 1, need, fg(pick))
  |> put(
    1,
    2,
    "now "
      <> int.to_string(g.width)
      <> "×"
      <> int.to_string(g.height)
      <> ", q quits",
    fg(grey),
  )
}

fn title(buf: Buffer, g: Game) -> Buffer {
  let d = g.duel
  let seconds = int.to_string(d.time / 1000)
  let state = case d.winner, g.paused {
    Some(Player), _ -> #("  VICTORY", good)
    Some(Enemy), _ -> #("  DEFEAT", bad)
    None, True -> #("  PAUSED", pick)
    None, False -> #("", text)
  }
  put(buf, 1, 0, "SPACEDUEL", fg(ours) |> style.add_modifier(style.bold()))
  |> put(12, 0, "t+" <> seconds <> "s", fg(grey))
  |> put(22, 0, state.0, fg(state.1) |> style.add_modifier(style.bold()))
}

fn ship_panel(buf: Buffer, l: Layout, g: Game, side: Side) -> Buffer {
  let s = duel.get(g.duel, side)
  let p = layout.panel(l, side)
  let x = p.x + 2
  let hull_colour = case s.hull * 3 < s.max_hull {
    True -> bad
    False -> good
  }
  let max = ship.max_layers(s)
  let layers = case max {
    0 -> "down"
    _ ->
      string.repeat("◆", int.min(s.layers, max))
      <> string.repeat("◇", int.max(max - s.layers, 0))
  }
  let buf =
    frame(buf, p, " " <> s.name <> " ", accent(side))
    |> put(x, p.y + 1, "Hull    ", fg(grey))
    |> put(x + 8, p.y + 1, bar(s.hull, s.max_hull, 20), fg(hull_colour))
    |> put(
      x + 29,
      p.y + 1,
      int.to_string(s.hull) <> "/" <> int.to_string(s.max_hull),
      fg(text),
    )
    |> put(x, p.y + 2, "Shields ", fg(grey))
    |> put(x + 8, p.y + 2, layers, fg(shield))
    |> put(x + 14, p.y + 2, evade(s), fg(text))
    |> put(
      x + 26,
      p.y + 2,
      "Air " <> int.to_string(s.oxygen) <> "%",
      fg(case s.oxygen < 30 {
        True -> bad
        False -> text
      }),
    )
  let buf =
    list.fold(layout.rooms(l, side, s), buf, fn(buf, pair) {
      let #(id, b) = pair
      case list.find(s.rooms, fn(r) { r.id == id }) {
        Ok(r) -> room(buf, b, r, s, side, g)
        Error(Nil) -> buf
      }
    })
  list.fold(layout.crew_marks(l, side, s), buf, fn(buf, pair) {
    let #(id, b) = pair
    case list.find(s.crew, fn(c) { c.id == id }) {
      Ok(c) -> crew_mark(buf, b, c, side, g)
      Error(Nil) -> buf
    }
  })
}

fn room(
  buf: Buffer,
  b: Box,
  r: ship.Room,
  s: Ship,
  side: Side,
  g: Game,
) -> Buffer {
  let sys = case r.system {
    Some(kind) -> ship.system(s, kind) |> option.from_result
    None -> None
  }
  let damaged = case sys {
    Some(x) -> x.damage > 0
    None -> False
  }
  let border = case r.fire, damaged {
    True, _ -> flame
    False, True -> bad
    False, False -> grey
  }
  let name = case r.system {
    Some(kind) -> short(kind)
    None -> ""
  }
  let buf = frame(buf, b, name, border)
  let buf = case sys {
    Some(x) -> put(buf, b.x + 1, b.y + 1, pips(s, x), fg(text))
    None -> buf
  }
  let hazard = case r.fire, r.breach {
    True, True -> #("FIRE+BREACH", flame)
    True, False -> #("FIRE", flame)
    False, True -> #("BREACH", air)
    False, False -> #("", text)
  }
  let buf = put(buf, b.x + 1, b.y + 3, hazard.0, fg(hazard.1))
  let buf = case side {
    Enemy -> targets(buf, b, r.id, g)
    Player -> buf
  }
  case list.find(g.duel.marks, fn(m) { m.side == side && m.room == r.id }) {
    Ok(m) -> {
      let #(word, colour) = case m.outcome {
        Hit -> #("HIT", bad)
        Blocked -> #("BLOCK", shield)
        Miss -> #("MISS", grey)
      }
      put(
        buf,
        b.x + b.w - 1 - string.length(word),
        b.y + 3,
        word,
        fg(colour) |> style.add_modifier(style.bold()),
      )
    }
    Error(Nil) -> buf
  }
}

fn evade(s: Ship) -> String {
  case ship.manned(s, ship.Helm) {
    True -> "Evade " <> int.to_string(ship.evasion(s)) <> "%"
    False -> "no pilot"
  }
}

/// Power in use, power free to add, and levels lost to damage.
fn pips(s: Ship, sys: ship.System) -> String {
  case sys.kind {
    ship.Helm ->
      case ship.usable(s, ship.Helm) > 0 {
        True -> "online"
        False -> "broken"
      }
    _ -> {
      let used = ship.usable(s, sys.kind)
      string.repeat("■", used)
      <> string.repeat("□", sys.level - sys.damage - used)
      <> string.repeat("×", sys.damage)
    }
  }
}

/// Numbers of the player's weapons aimed at an enemy room.
fn targets(buf: Buffer, b: Box, room_id: Int, g: Game) -> Buffer {
  let marks =
    g.duel.player.weapons
    |> list.index_map(fn(w, i) { #(w, i) })
    |> list.filter(fn(pair) { { pair.0 }.target == Some(room_id) })
    |> list.map(fn(pair) { "◎" <> int.to_string(pair.1 + 1) })
    |> string.join("")
  put(buf, b.x + b.w - 1 - string.length(marks), b.y + 1, marks, fg(pick))
}

fn crew_mark(buf: Buffer, b: Box, c: ship.Crew, side: Side, g: Game) -> Buffer {
  let base = case c.walk > 0, c.health < 40 {
    True, _ -> fg(dim)
    False, True -> fg(bad)
    False, False -> fg(accent(side))
  }
  let st = case side == Player && g.crew == Some(c.id) {
    True ->
      style.default_style()
      |> style.with_fg(Rgb(20, 20, 28))
      |> style.with_bg(pick)
    False -> base |> style.add_modifier(style.bold())
  }
  put(buf, b.x, b.y, string.slice(c.name, 0, 2), st)
}

fn power_panel(buf: Buffer, l: Layout, g: Game) -> Buffer {
  let s = g.duel.player
  let used = list.fold(s.systems, 0, fn(n, x) { n + x.power })
  let title = " Power · " <> int.to_string(s.reactor - used) <> " free "
  let buf = frame(buf, l.power, title, grey)
  let keys = ["a/z", "s/x", "d/c", "f/v"]
  list.zip(layout.power_rows(l), keys)
  |> list.fold(buf, fn(buf, pair) {
    let #(#(kind, b), key) = pair
    case ship.system(s, kind) {
      Ok(sys) ->
        put(buf, b.x, b.y, long(kind), fg(text))
        |> put(b.x + 9, b.y, pips(s, sys), fg(good))
        |> put(b.x + b.w - 3, b.y, key, fg(dim))
      Error(Nil) -> buf
    }
  })
}

fn arms_panel(buf: Buffer, l: Layout, g: Game) -> Buffer {
  let s = g.duel.player
  let title = " Weapons · " <> int.to_string(s.missiles) <> " missiles "
  let buf = frame(buf, l.arms, title, grey)
  let powered = ship.powered_weapons(s)
  let buf =
    list.zip(layout.weapon_rows(l, s), list.zip(s.weapons, powered))
    |> list.fold(buf, fn(buf, pair) {
      let #(#(i, b), #(w, on)) = pair
      let label = int.to_string(i + 1) <> " " <> ship.weapon_name(w.kind)
      let st = case g.weapon == Some(i), on {
        True, _ -> fg(pick) |> style.add_modifier(style.bold())
        False, True -> fg(text)
        False, False -> fg(dim)
      }
      let aim = case w.target {
        Some(id) ->
          case list.find(g.duel.enemy.rooms, fn(r) { r.id == id }) {
            Ok(ship.Room(system: Some(kind), ..)) -> "→ " <> short(kind)
            _ -> "→ ?"
          }
        None -> ""
      }
      put(buf, b.x, b.y, label, st)
      |> put(
        b.x + 16,
        b.y,
        bar(w.charge, ship.charge_time(w.kind), 6),
        fg(case on {
          True -> good
          False -> dim
        }),
      )
      |> put(b.x + 23, b.y, aim, fg(pick))
    })
  let rows = layout.crew_rows(l, s)
  let buf = case rows {
    [#(_, first), ..] -> put(buf, first.x, first.y - 1, "Crew", fg(grey))
    [] -> buf
  }
  list.fold(rows, buf, fn(buf, pair) {
    let #(id, b) = pair
    case list.find(s.crew, fn(c) { c.id == id }) {
      Ok(c) -> {
        let where = case list.find(s.rooms, fn(r) { r.id == c.room }) {
          Ok(ship.Room(system: Some(kind), ..)) -> short(kind)
          _ -> "—"
        }
        let st = case g.crew == Some(c.id) {
          True -> fg(pick) |> style.add_modifier(style.bold())
          False -> fg(text)
        }
        put(buf, b.x, b.y, c.name, st)
        |> put(
          b.x + 8,
          b.y,
          bar(c.health, 100, 8),
          fg(case c.health < 40 {
            True -> bad
            False -> good
          }),
        )
        |> put(b.x + 18, b.y, where, fg(grey))
      }
      Error(Nil) -> buf
    }
  })
}

fn log_panel(buf: Buffer, l: Layout, g: Game) -> Buffer {
  let buf = frame(buf, l.log, " Log ", grey)
  g.duel.log
  |> list.take(l.log.h - 2)
  |> list.index_fold(buf, fn(buf, line, i) {
    put(
      buf,
      l.log.x + 1,
      l.log.y + 1 + i,
      string.slice(line, 0, l.log.w - 2),
      fg(case i {
        0 -> text
        _ -> grey
      }),
    )
  })
}

fn help(buf: Buffer, l: Layout, g: Game) -> Buffer {
  let line = case g.duel.winner {
    Some(_) -> "n new duel · q quit"
    None ->
      "space pause · crew → room · 1/2 or weapon → enemy room · right click: less power, stop weapon · q quit"
  }
  put(buf, 1, l.help, line, fg(dim))
}
