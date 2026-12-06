//// Draws the game into an etui buffer. Positions come from
//// `spaceduel/layout`; this module only decides what each place looks like.

import etui/buffer.{type Buffer}
import etui/geometry.{type Rect, Position}
import etui/style.{type Color, type Style, Rgb}
import etui/widgets/block
import gleam/int
import gleam/list
import gleam/option.{None, Some}
import gleam/result
import gleam/string
import spaceduel/art
import spaceduel/duel.{type Side, Enemy, Player}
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
      |> shots(l, g)
      |> impacts(l, g)
      |> power_panel(l, g)
      |> arms_panel(l, g)
      |> log_panel(l, g)
      |> prompt(l, g)
      |> help(l)
      |> ending(l, g)
      |> card(l, g)
  }
}

/// Time to draw at: the duel's clock plus the part of a step already
/// waiting, so shots in flight move smoothly between steps.
fn now(g: Game) -> Int {
  g.duel.time + g.duel.spare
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

fn who(side: Side) -> String {
  case side {
    Player -> "YOU"
    Enemy -> "ENEMY"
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
  |> put(12, 0, "Duel " <> int.to_string(g.round), fg(text))
  |> put(21, 0, "t+" <> seconds <> "s", fg(grey))
  |> put(31, 0, state.0, fg(state.1) |> style.add_modifier(style.bold()))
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
  let volley = volley_status(s, side)
  let buf =
    frame(buf, p, " " <> who(side) <> " · " <> s.name <> " ", accent(side))
    |> put(x, p.y + 1, "Hull    ", fg(grey))
    |> put(x + 8, p.y + 1, bar(s.hull, s.max_hull, 12), fg(hull_colour))
    |> put(
      x + 21,
      p.y + 1,
      int.to_string(s.hull) <> "/" <> int.to_string(s.max_hull),
      fg(text),
    )
    |> put(x + 28, p.y + 1, "Volley ", fg(grey))
    |> put(x + 35, p.y + 1, volley.0, fg(volley.1))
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
  let #(ox, oy) = layout.ship_origin(l, side)
  let pic = art.ship(side, s, now(g), g.duel.marks)
  let buf = art.paint(buf, ox, oy, layout.ship_width, layout.ship_height, pic)
  // Text drawn over the picture takes the colour of the floor beneath it.
  let under = fn(x, y) {
    pic(x - ox, { y - oy } * 2 + 1) |> option.unwrap(style.Default)
  }
  let buf =
    list.fold(layout.rooms(l, side, s), buf, fn(buf, pair) {
      let #(id, b) = pair
      case list.find(s.rooms, fn(r) { r.id == id }) {
        Ok(r) -> room(buf, b, r, s, side, g, under)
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

/// The words on a room: its number and system, the system's power, what is
/// wrong with it, and on enemy rooms the player's weapons aimed there.
fn room(
  buf: Buffer,
  b: Box,
  r: ship.Room,
  s: Ship,
  side: Side,
  g: Game,
  under: fn(Int, Int) -> Color,
) -> Buffer {
  let on = fn(buf, x, y, words, colour) {
    put(buf, x, y, words, fg(colour) |> style.with_bg(under(x, y)))
  }
  let name = case r.system {
    Some(kind) -> " " <> tag(kind)
    None -> ""
  }
  let buf = on(buf, b.x + 1, b.y + 1, int.to_string(r.id + 1) <> name, text)
  let buf = case r.system {
    Some(kind) ->
      case ship.system(s, kind) {
        Ok(sys) -> on(buf, b.x + 1, b.y + 3, pips(s, sys), good)
        Error(Nil) -> buf
      }
    None -> buf
  }
  let hazard = case r.fire, r.breach {
    True, _ -> #("FIRE", Rgb(255, 240, 200))
    False, True -> #("HOLE", air)
    False, False -> #("", text)
  }
  let buf = on(buf, b.x + b.w - 4, b.y + 3, hazard.0, hazard.1)
  case side {
    Enemy -> targets(buf, b, r.id, g, on)
    Player -> buf
  }
}

fn tag(kind: ship.SystemKind) -> String {
  case kind {
    ship.Shields -> "SHLD"
    ship.Weapons -> "WEAP"
    ship.Engines -> "ENGN"
    ship.Oxygen -> "AIR"
    ship.Helm -> "HELM"
  }
}

/// Time to a ship's next volley, as a short bar and seconds.
fn volley_status(s: Ship, side: Side) -> #(String, Color) {
  case duel.next_volley(s) {
    Ok(ms) -> {
      let full =
        list.zip(s.weapons, duel.in_volley(s))
        |> list.filter_map(fn(pair) {
          case pair.1 {
            True -> Ok(ship.charge_time({ pair.0 }.kind))
            False -> Error(Nil)
          }
        })
        |> list.max(int.compare)
        |> result.unwrap(1)
      let tenths = { ms + 99 } / 100
      #(
        bar(full - ms, full, 5)
          <> " "
          <> int.to_string(tenths / 10)
          <> "."
          <> int.to_string(tenths % 10)
          <> "s",
        accent(side),
      )
    }
    Error(Nil) -> #("idle", grey)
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
fn targets(
  buf: Buffer,
  b: Box,
  room_id: Int,
  g: Game,
  on: fn(Buffer, Int, Int, String, Color) -> Buffer,
) -> Buffer {
  let numbers =
    g.duel.player.weapons
    |> list.index_map(fn(w, i) { #(w, i) })
    |> list.filter(fn(pair) { { pair.0 }.target == Some(room_id) })
    |> list.map(fn(pair) { int.to_string(pair.1 + 1) })
    |> string.join("")
  case numbers {
    "" -> buf
    _ -> on(buf, b.x + b.w - 3, b.y + 1, "◎" <> numbers, pick)
  }
}

/// A crew member: their initial on a patch of their side's colour.
fn crew_mark(buf: Buffer, b: Box, c: ship.Crew, side: Side, g: Game) -> Buffer {
  let patch = case side == Player && g.crew == Some(c.id), c.walk > 0 {
    True, _ -> pick
    False, True -> grey
    False, False ->
      case c.health < 40 {
        True -> bad
        False -> accent(side)
      }
  }
  let st =
    style.default_style()
    |> style.with_fg(Rgb(16, 18, 26))
    |> style.with_bg(patch)
    |> style.add_modifier(style.bold())
  put(buf, b.x, b.y, string.slice(c.name, 0, 1), st)
}

fn power_panel(buf: Buffer, l: Layout, g: Game) -> Buffer {
  let s = g.duel.player
  let used = list.fold(s.systems, 0, fn(n, x) { n + x.power })
  let title = " Power · " <> int.to_string(s.reactor - used) <> " free "
  let buf = frame(buf, l.power, title, grey)
  let keys = ["+a −z", "+s −x", "+d −c", "+f −v"]
  list.zip(layout.power_rows(l), keys)
  |> list.fold(buf, fn(buf, pair) {
    let #(#(kind, b), key) = pair
    case ship.system(s, kind) {
      Ok(sys) ->
        put(buf, b.x, b.y, long(kind), fg(text))
        |> put(b.x + 9, b.y, pips(s, sys), fg(good))
        |> put(b.x + b.w - 5, b.y, key, fg(grey))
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
      let #(aim, aim_colour) = case on, w.target {
        False, _ -> #("no power", dim)
        True, _ if s.missiles == 0 && w.kind == ship.LanceMissile -> #(
          "no ammo",
          bad,
        )
        True, None -> #("no target", pick)
        True, Some(id) ->
          case list.find(g.duel.enemy.rooms, fn(r) { r.id == id }) {
            Ok(ship.Room(system: Some(kind), ..)) -> #(
              "→ " <> short(kind),
              text,
            )
            _ -> #("→ hull", text)
          }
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
      |> put(b.x + 23, b.y, aim, fg(aim_colour))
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
    let colour = case line.tone {
      duel.Good -> good
      duel.Bad -> bad
      duel.Plain -> grey
    }
    let st = case i {
      0 -> fg(colour) |> style.add_modifier(style.bold())
      _ -> fg(colour)
    }
    put(
      buf,
      l.log.x + 1,
      l.log.y + 1 + i,
      string.slice(line.text, 0, l.log.w - 2),
      st,
    )
  })
}

// ─── Shots and impacts ───────────────────────────────────────────

/// Middle cell of a room on screen.
fn room_centre(
  l: Layout,
  d: duel.Duel,
  side: Side,
  room_id: Int,
) -> #(Int, Int) {
  let s = duel.get(d, side)
  case list.key_find(layout.rooms(l, side, s), room_id) {
    Ok(b) -> #(b.x + b.w / 2, b.y + b.h / 2)
    Error(Nil) -> layout.centre(layout.panel(l, side))
  }
}

/// Draw `glyph` over whatever is there, keeping the colour beneath so the
/// ships still show around it.
fn over(buf: Buffer, x: Int, y: Int, glyph: String, colour: Color) -> Buffer {
  let beneath = buffer.get_cell(buf, Position(x, y)) |> buffer.cell_bg
  put(
    buf,
    x,
    y,
    glyph,
    fg(colour) |> style.with_bg(beneath) |> style.add_modifier(style.bold()),
  )
}

/// Shots in flight, from the firing ship's weapons room to the room aimed at.
/// Lasers are short bright streaks, missiles a head with a trail of smoke.
fn shots(buf: Buffer, l: Layout, g: Game) -> Buffer {
  let d = g.duel
  let t = now(g)
  list.fold(d.shots, buf, fn(buf, shot) {
    let from = shot.from
    let source = case ship.room_of(duel.get(d, from), ship.Weapons) {
      Ok(r) -> room_centre(l, d, from, r.id)
      Error(Nil) -> layout.centre(layout.panel(l, from))
    }
    let #(tx, ty) = room_centre(l, d, duel.other(from), shot.room)
    let #(sx, sy) = source
    let span = int.max(shot.lands - shot.fired, 1)
    // Where the shot was `back` thousandths of its flight ago.
    let at = fn(back) {
      let f = int.clamp({ t - shot.fired } * 1000 / span - back, 0, 1000)
      #(sx + { tx - sx } * f / 1000, sy + { ty - sy } * f / 1000)
    }
    case t < shot.fired {
      True -> buf
      False ->
        case shot.kind {
          ship.LanceMissile -> {
            let head = case from {
              Player -> "▶"
              Enemy -> "◀"
            }
            let buf =
              [
                #(120, Rgb(90, 90, 100)),
                #(80, Rgb(150, 150, 160)),
                #(40, Rgb(255, 170, 60)),
              ]
              |> list.fold(buf, fn(buf, trail) {
                let #(x, y) = at(trail.0)
                over(buf, x, y, "•", trail.1)
              })
            let #(x, y) = at(0)
            over(buf, x, y, head, Rgb(255, 240, 200))
          }
          _ -> {
            let #(hot, cool) = case from {
              Player -> #(Rgb(180, 255, 190), Rgb(70, 200, 110))
              Enemy -> #(Rgb(255, 170, 160), Rgb(220, 60, 60))
            }
            let cells = case shot.kind {
              ship.HeavyLaser -> 9
              _ -> 6
            }
            // A solid streak from the head back `cells` cells along the path.
            let length = int.max(int.absolute_value(tx - sx), 1)
            let #(hx, hy) = at(0)
            let #(ex, ey) = at(cells * 1000 / length)
            let steps = int.max(int.absolute_value(hx - ex), 1)
            list.repeat(Nil, steps + 1)
            |> list.index_fold(buf, fn(buf, _, k) {
              let x = hx + { ex - hx } * k / steps
              let y = hy + { ey - hy } * k / steps
              over(buf, x, y, "━", case k < 2 {
                True -> hot
                False -> cool
              })
            })
          }
        }
    }
  })
}

/// What happened where each shot landed: the damage in the room that was
/// hit, or BLOCKED or MISS at the bow of the ship shot at, where the shot
/// stopped or flew past.
fn impacts(buf: Buffer, l: Layout, g: Game) -> Buffer {
  list.fold(g.duel.marks, buf, fn(buf, m) {
    let #(x, y) = room_centre(l, g.duel, m.side, m.room)
    let #(ox, _) = layout.ship_origin(l, m.side)
    let bow = case m.side {
      Player -> ox + layout.ship_width - 9
      Enemy -> ox + 1
    }
    let #(word, colour, x) = case m.outcome {
      duel.Hit -> #("−" <> int.to_string(m.damage), Rgb(255, 90, 70), x + 1)
      duel.Blocked -> #("BLOCKED", Rgb(170, 215, 255), bow)
      duel.Miss -> #("MISS", Rgb(210, 210, 220), bow)
    }
    string.to_graphemes(word)
    |> list.index_fold(buf, fn(buf, ch, i) { over(buf, x + i, y, ch, colour) })
  })
}

// ─── End of a duel ───────────────────────────────────────────────

/// The outcome of a finished duel and what comes next, over the ships.
fn ending(buf: Buffer, l: Layout, g: Game) -> Buffer {
  let d = g.duel
  let hull = fn(s: Ship) {
    int.to_string(s.hull) <> "/" <> int.to_string(s.max_hull)
  }
  let next = ship.enemy_for(g.round + 1)
  let content = case d.winner {
    None -> Error(Nil)
    Some(Player) ->
      Ok(
        #(" VICTORY ", good, [
          #("The " <> d.enemy.name <> " is destroyed.", bold(text)),
          #(
            "Duel "
              <> int.to_string(g.round)
              <> " won in "
              <> int.to_string(d.time / 1000)
              <> " s, your hull at "
              <> hull(d.player)
              <> ".",
            fg(text),
          ),
          #("", fg(text)),
          #(
            "n   next duel: a sturdier enemy, hull "
              <> int.to_string(next.max_hull),
            bold(pick),
          ),
          #("q   quit", fg(grey)),
        ]),
      )
    Some(Enemy) ->
      Ok(
        #(" DEFEAT ", bad, [
          #("Your ship is lost.", bold(text)),
          #("The enemy still had " <> hull(d.enemy) <> " hull.", fg(text)),
          #("", fg(text)),
          #("n   try this duel again", bold(pick)),
          #("q   quit", fg(grey)),
        ]),
      )
  }
  case content {
    Error(Nil) -> buf
    Ok(#(name, colour, lines)) -> {
      let w = 54
      let h = list.length(lines) + 2
      let x = l.player.x + { l.player.w * 2 + 1 - w } / 2
      let y = l.player.y + { l.player.h - h } / 2
      let buf =
        buffer.clear(buf, geometry.rect_new(x, y, w, h))
        |> frame(layout.Box(x, y, w, h), name, colour)
      list.index_fold(lines, buf, fn(buf, line, i) {
        put(buf, x + 2, y + 1 + i, line.0, line.1)
      })
    }
  }
}

fn bold(c: Color) -> Style {
  fg(c) |> style.add_modifier(style.bold())
}

// ─── Help card ───────────────────────────────────────────────────

/// The card over the ships that explains the game, shown at the start and
/// whenever `h` is pressed.
fn card(buf: Buffer, l: Layout, g: Game) -> Buffer {
  case g.help {
    False -> buf
    True -> {
      let d = g.duel
      let number = fn(s, kind) {
        case ship.room_of(s, kind) {
          Ok(r) -> int.to_string(r.id + 1)
          Error(Nil) -> "?"
        }
      }
      let lines = [
        #("Destroy the enemy ship before it destroys yours.", text),
        #("", text),
        #("WEAPONS fire by themselves once aimed and charged.", ours),
        #(
          "  "
            <> weapon_keys(d.player)
            <> "    pick a weapon, then press an enemy room number",
          text,
        ),
        #("  0        with a weapon picked: stop it", text),
        #("CREW run the room they stand in and repair it.", ours),
        #(
          "  tab      pick a crew member, then press one of your room numbers",
          text,
        ),
        #(
          "  Keep someone at the helm (your room "
            <> number(d.player, ship.Helm)
            <> ") or you cannot dodge.",
          text,
        ),
        #("POWER from the reactor runs your systems.", ours),
        #(
          "  a s d f  more to shields, weapons, engines, oxygen   z x c v  less",
          text,
        ),
        #("", text),
        #(
          "Tip: missiles fly through shields. Hit their shields (enemy room "
            <> number(d.enemy, ship.Shields)
            <> ")",
          pick,
        ),
        #(
          "first, then your laser gets through. Watch for fires and breaches.",
          pick,
        ),
        #("space start / resume    h this card    q quit", grey),
      ]
      let w = 76
      let h = list.length(lines) + 2
      let x = l.player.x + { l.player.w * 2 + 1 - w } / 2
      let y = l.player.y
      let box = layout.Box(x, y, w, h)
      let buf =
        buffer.clear(buf, rect(box))
        |> frame(box, " SPACEDUEL · how to play ", pick)
      list.index_fold(lines, buf, fn(buf, line, i) {
        put(buf, x + 2, y + 1 + i, line.0, fg(line.1))
      })
    }
  }
}

/// What to do next, for whatever is selected.
fn prompt(buf: Buffer, l: Layout, g: Game) -> Buffer {
  let d = g.duel
  let s = d.player
  let rooms = "1–" <> int.to_string(list.length(d.enemy.rooms))
  let idle = list.all(d.player.weapons, fn(w) { option.is_none(w.target) })
  let incoming = case duel.next_volley(d.enemy) {
    Ok(ms) -> ms <= 2500
    Error(Nil) -> False
  }
  let #(line, colour) = case d.winner, g.weapon, g.crew {
    Some(Player), _, _ -> #("Victory. Press n for a new duel, q to quit.", good)
    Some(Enemy), _, _ -> #(
      "Your ship is lost. Press n for a new duel, q to quit.",
      bad,
    )
    None, Some(i), _ -> #(
      "Aim the "
        <> weapon_label(d.player, i)
        <> ": press an enemy room number ("
        <> rooms
        <> ") or click it · 0 stops it · esc cancels",
      pick,
    )
    None, None, Some(id) -> #(
      "Move "
        <> crew_name(d.player, id)
        <> ": press one of your room numbers ("
        <> rooms
        <> ") or click it · tab next · esc cancels",
      pick,
    )
    None, None, None if idle -> #(
      "Your weapons have no target. Press "
        <> weapon_keys(s)
        <> " to pick one, then an enemy room number.",
      pick,
    )
    None, None, None if incoming -> #(
      "Enemy volley coming: keep shields powered, someone at the helm, or hit their WEAPONS.",
      bad,
    )
    None, None, None -> #(
      "space pause · "
        <> weapon_keys(s)
        <> " aim a weapon · tab pick crew · power +a s d f −z x c v · q quit",
      text,
    )
  }
  put(buf, 1, l.prompt, line, fg(colour))
}

/// The keys that pick a weapon, such as "1–3".
fn weapon_keys(s: Ship) -> String {
  "1–" <> int.to_string(list.length(s.weapons))
}

fn weapon_label(s: Ship, i: Int) -> String {
  case list.drop(s.weapons, i) {
    [w, ..] -> ship.weapon_name(w.kind)
    [] -> "weapon"
  }
}

fn crew_name(s: Ship, id: Int) -> String {
  case list.find(s.crew, fn(c) { c.id == id }) {
    Ok(c) -> c.name
    Error(Nil) -> "crew"
  }
}

fn help(buf: Buffer, l: Layout) -> Buffer {
  let line =
    "mouse: click a weapon, then an enemy room · click crew, then a room · power bar: left +, right −"
  put(buf, 1, l.help, line, fg(dim))
}
