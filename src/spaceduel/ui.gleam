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
import spaceduel/duel.{type Duel, type Side, Enemy, Player}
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
      |> arms_panel(l, g)
      |> prompt(l, g)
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

fn bold(c: Color) -> Style {
  fg(c) |> style.add_modifier(style.bold())
}

fn put(buf: Buffer, x: Int, y: Int, s: String, st: Style) -> Buffer {
  buffer.set_string(buf, Position(x, y), s, st)
}

fn frame(buf: Buffer, b: Box, name: String, colour: Color) -> Buffer {
  block.block_new()
  |> block.with_border(block.Rounded)
  |> block.with_colors(colour, style.Default)
  |> block.with_title(name, block.Top)
  |> block.render(buf, geometry.rect_new(b.x, b.y, b.w, b.h), _)
}

fn bar(value: Int, max: Int, width: Int) -> String {
  let filled = case max {
    0 -> 0
    _ -> int.clamp(value * width / max, 0, width)
  }
  string.repeat("█", filled) <> string.repeat("░", width - filled)
}

fn seconds(ms: Int) -> String {
  int.to_string({ ms + 99 } / 1000)
  <> "."
  <> int.to_string({ ms + 99 } % 1000 / 100)
  <> "s"
}

fn accent(side: Side) -> Color {
  case side {
    Player -> ours
    Enemy -> theirs
  }
}

fn room_number(s: Ship, kind: ship.SystemKind) -> String {
  case ship.room_of(s, kind) {
    Ok(r) -> int.to_string(r.id + 1)
    Error(Nil) -> "?"
  }
}

// ─── Top of the screen ───────────────────────────────────────────

fn too_small(buf: Buffer, g: Game) -> Buffer {
  let need =
    "Make the terminal at least "
    <> int.to_string(layout.min_width)
    <> "×"
    <> int.to_string(layout.min_height)
    <> " (now "
    <> int.to_string(g.width)
    <> "×"
    <> int.to_string(g.height)
    <> "). q quits."
  put(buf, 1, 1, need, fg(pick))
}

fn title(buf: Buffer, g: Game) -> Buffer {
  let state = case g.duel.winner, g.paused {
    Some(Player), _ -> #("VICTORY", good)
    Some(Enemy), _ -> #("DEFEAT", bad)
    None, True -> #("PAUSED", pick)
    None, False -> #("", text)
  }
  put(buf, 1, 0, "SPACEDUEL", bold(ours))
  |> put(12, 0, state.0, bold(state.1))
}

// ─── Ships ───────────────────────────────────────────────────────

fn ship_panel(buf: Buffer, l: Layout, g: Game, side: Side) -> Buffer {
  let d = g.duel
  let s = duel.get(d, side)
  let p = layout.panel(l, side)
  let x = p.x + 2
  let who = case side {
    Player -> " YOU · "
    Enemy -> " ENEMY · "
  }
  let hull_colour = case s.hull * 3 < s.max_hull {
    True -> bad
    False -> good
  }
  let max = ship.max_layers(s)
  let layers = case max {
    0 -> #("down", bad)
    _ -> #(
      string.repeat("◆", int.min(s.layers, max))
        <> string.repeat("◇", int.max(max - s.layers, 0)),
      shield,
    )
  }
  let #(volley, volley_colour) = case duel.next_volley(s) {
    Ok(ms) -> #(
      bar(volley_wait(s) - ms, volley_wait(s), 10) <> " " <> seconds(ms),
      accent(side),
    )
    Error(Nil) ->
      case ship.intact(s, ship.Weapons) {
        0 -> #("weapons down", bad)
        _ -> #("no target", pick)
      }
  }
  let evade = case now(g) < s.evading_until {
    True -> #("EVADING", pick)
    False -> #("Evade " <> int.to_string(ship.evasion(s, now(g))) <> "%", text)
  }
  let buf =
    frame(buf, p, who <> s.name <> " ", accent(side))
    |> put(x, p.y + 1, "Hull", fg(grey))
    |> put(x + 9, p.y + 1, bar(s.hull, s.max_hull, 16), fg(hull_colour))
    |> put(
      x + 26,
      p.y + 1,
      int.to_string(s.hull) <> "/" <> int.to_string(s.max_hull),
      bold(text),
    )
    |> put(x + 33, p.y + 1, "Shields", fg(grey))
    |> put(x + 41, p.y + 1, layers.0, fg(layers.1))
    |> put(x, p.y + 2, "Volley", fg(grey))
    |> put(x + 9, p.y + 2, volley, fg(volley_colour))
    |> put(x + 33, p.y + 2, evade.0, fg(evade.1))
  let #(ox, oy) = layout.ship_origin(l, side)
  let pic = art.ship(side, s, now(g), d.marks)
  let buf = art.paint(buf, ox, oy, layout.ship_width, layout.ship_height, pic)
  // Words drawn over the picture take the colour of the floor beneath them.
  let under = fn(x, y) {
    pic(x - ox, { y - oy } * 2 + 1) |> option.unwrap(style.Default)
  }
  list.fold(layout.rooms(l, side, s), buf, fn(buf, pair) {
    let #(id, b) = pair
    case ship.room(s, id) {
      Ok(r) -> room(buf, b, r, s, side, g, under)
      Error(Nil) -> buf
    }
  })
}

/// The longest charge among the weapons in the volley: the bar's full width.
fn volley_wait(s: Ship) -> Int {
  list.zip(s.weapons, duel.in_volley(s))
  |> list.filter_map(fn(pair) {
    case pair.1 {
      True -> Ok(ship.charge_time({ pair.0 }.kind))
      False -> Error(Nil)
    }
  })
  |> list.max(int.compare)
  |> result.unwrap(1)
}

/// A room's number and system on top, its working levels at the bottom, and
/// on enemy rooms the numbers of the player's weapons aimed there.
fn room(
  buf: Buffer,
  b: Box,
  r: ship.Room,
  s: Ship,
  side: Side,
  g: Game,
  under: fn(Int, Int) -> Color,
) -> Buffer {
  let on = fn(buf, x, y, words, st: Style) {
    put(buf, x, y, words, st |> style.with_bg(under(x, y)))
  }
  let level = case ship.system_of(s, r.system) {
    Ok(sys) -> sys.level
    Error(Nil) -> 0
  }
  let working = ship.intact(s, r.system)
  let pips = string.repeat("■", working) <> string.repeat("×", level - working)
  let label = int.to_string(r.id + 1) <> " " <> ship.system_name(r.system)
  let buf =
    on(buf, b.x + 1, b.y + 1, label, bold(text))
    |> on(
      b.x + 1,
      b.y + 6,
      pips,
      fg(case working < level {
        True -> bad
        False -> good
      }),
    )
  case side {
    Player -> buf
    Enemy -> {
      let aimed =
        g.duel.player.weapons
        |> list.index_map(fn(w, i) { #(w.target, i) })
        |> list.filter(fn(pair) { pair.0 == Some(r.id) })
        |> list.map(fn(pair) { "◎" <> int.to_string(pair.1 + 1) })
        |> string.join("")
      on(buf, b.x + b.w - 1 - string.length(aimed), b.y + 6, aimed, bold(pick))
    }
  }
}

// ─── Shots and impacts ───────────────────────────────────────────

/// Middle cell of a room on screen.
fn room_centre(l: Layout, d: Duel, side: Side, room_id: Int) -> #(Int, Int) {
  case list.key_find(layout.rooms(l, side, duel.get(d, side)), room_id) {
    Ok(b) -> layout.centre(b)
    Error(Nil) -> layout.centre(layout.panel(l, side))
  }
}

/// Draw `glyph` over whatever is there, keeping the colour beneath so the
/// ships still show around it.
fn over(buf: Buffer, x: Int, y: Int, glyph: String, colour: Color) -> Buffer {
  let beneath = buffer.get_cell(buf, Position(x, y)) |> buffer.cell_bg
  put(buf, x, y, glyph, bold(colour) |> style.with_bg(beneath))
}

/// Shots in flight, from the firing ship's weapons room to the room aimed at.
/// Lasers are bright streaks, missiles a head with a trail of smoke.
fn shots(buf: Buffer, l: Layout, g: Game) -> Buffer {
  let d = g.duel
  let t = now(g)
  list.fold(d.shots, buf, fn(buf, shot) {
    let from = shot.from
    let #(sx, sy) = case ship.room_of(duel.get(d, from), ship.Weapons) {
      Ok(r) -> room_centre(l, d, from, r.id)
      Error(Nil) -> layout.centre(layout.panel(l, from))
    }
    let #(tx, ty) = room_centre(l, d, duel.other(from), shot.room)
    let span = int.max(shot.lands - shot.fired, 1)
    // Where the shot was `back` thousandths of its flight ago.
    let at = fn(back) {
      let f = int.clamp({ t - shot.fired } * 1000 / span - back, 0, 1000)
      #(sx + { tx - sx } * f / 1000, sy + { ty - sy } * f / 1000)
    }
    case t < shot.fired, shot.kind {
      True, _ -> buf
      False, ship.LanceMissile -> {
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
      False, kind -> {
        let #(hot, cool) = case from {
          Player -> #(Rgb(180, 255, 190), Rgb(70, 200, 110))
          Enemy -> #(Rgb(255, 170, 160), Rgb(220, 60, 60))
        }
        let cells = case kind {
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
  })
}

/// What happened where each shot landed: the damage in the room that was
/// hit, or BLOCKED or MISS at the bow of the ship shot at.
fn impacts(buf: Buffer, l: Layout, g: Game) -> Buffer {
  list.fold(g.duel.marks, buf, fn(buf, m) {
    let #(x, y) = room_centre(l, g.duel, m.side, m.room)
    let #(ox, _) = layout.ship_origin(l, m.side)
    let bow = case m.side {
      Player -> ox + layout.ship_width - 9
      Enemy -> ox + 1
    }
    let #(word, colour, x) = case m.outcome {
      duel.Hit -> #("−" <> int.to_string(m.damage), Rgb(255, 90, 70), x)
      duel.Blocked -> #("BLOCKED", Rgb(170, 215, 255), bow)
      duel.Miss -> #("MISS", Rgb(210, 210, 220), bow)
    }
    string.to_graphemes(word)
    |> list.index_fold(buf, fn(buf, ch, i) { over(buf, x + i, y, ch, colour) })
  })
}

// ─── Your weapons ────────────────────────────────────────────────

fn arms_panel(buf: Buffer, l: Layout, g: Game) -> Buffer {
  let s = g.duel.player
  let buf = frame(buf, l.arms, " Your weapons ", grey)
  let rows = layout.weapon_rows(l, s)
  let buf =
    list.zip(rows, list.zip(s.weapons, ship.armed(s)))
    |> list.fold(buf, fn(buf, pair) {
      let #(#(i, b), #(w, on)) = pair
      let picked = g.weapon == Some(i)
      let name = case ship.is_missile(w.kind) {
        True -> ship.weapon_name(w.kind) <> " ×" <> int.to_string(s.missiles)
        False -> ship.weapon_name(w.kind)
      }
      let marker = case picked {
        True -> "▶ "
        False -> "  "
      }
      let #(status, status_colour) = case on, w.target {
        False, _ -> #("down: its weapons level is damaged", bad)
        True, _ if s.missiles == 0 && w.kind == ship.LanceMissile -> #(
          "no missiles left",
          bad,
        )
        True, None -> #(
          "no target: press " <> int.to_string(i + 1) <> ", then a room",
          pick,
        )
        True, Some(id) ->
          case ship.room(g.duel.enemy, id) {
            Ok(r) -> #(
              "→ " <> int.to_string(id + 1) <> " " <> ship.system_name(r.system),
              text,
            )
            Error(Nil) -> #("→ ?", text)
          }
      }
      put(
        buf,
        b.x,
        b.y,
        marker <> int.to_string(i + 1) <> " " <> name,
        case picked {
          True -> bold(pick)
          False -> fg(text)
        },
      )
      |> put(
        b.x + 22,
        b.y,
        bar(w.charge, ship.charge_time(w.kind), 12),
        fg(case on {
          True -> good
          False -> dim
        }),
      )
      |> put(b.x + 36, b.y, status, fg(status_colour))
    })
  let e = layout.evade_row(l, s)
  let t = now(g)
  let #(state, colour) = case
    t < s.evading_until,
    ship.evade_ready(s, t),
    ship.intact(s, ship.Engines)
  {
    True, _, _ -> #("EVADING", pick)
    _, _, 0 -> #("engines down", bad)
    _, True, _ -> #("ready: dodges most of the next volley", good)
    _, False, _ -> #("again in " <> seconds(s.evade_at - t), grey)
  }
  put(buf, e.x, e.y, "  e Evade", fg(text))
  |> put(e.x + 36, e.y, state, fg(colour))
}

// ─── What to do next ─────────────────────────────────────────────

fn prompt(buf: Buffer, l: Layout, g: Game) -> Buffer {
  let d = g.duel
  let s = d.player
  let rooms = "1–" <> int.to_string(list.length(d.enemy.rooms))
  let idle = !list.contains(duel.in_volley(s), True)
  let incoming = case duel.next_volley(d.enemy) {
    Ok(ms) -> ms <= 2500
    Error(Nil) -> False
  }
  let #(line, colour) = case d.winner, g.weapon {
    Some(Player), _ -> #("Victory! Press n for a new duel, q to quit.", good)
    Some(Enemy), _ -> #(
      "Your ship is lost. Press n for a new duel, q to quit.",
      bad,
    )
    None, Some(i) -> #(
      "Aim weapon "
        <> int.to_string(i + 1)
        <> ": press an enemy room number ("
        <> rooms
        <> ") or click the room. 0 stops it, esc cancels.",
      pick,
    )
    None, None if idle -> #(
      "Pick a weapon with 1, 2 or 3, then press the number of the enemy room to hit.",
      pick,
    )
    None, None if incoming ->
      case ship.evade_ready(s, now(g)) {
        True -> #("Enemy volley coming: press e to evade!", bad)
        False -> #("Enemy volley coming.", bad)
      }
    None, None -> #(
      "Your weapons fire together once all are charged.   e evade   space pause   h help",
      text,
    )
  }
  put(buf, 1, l.prompt, line, bold(colour))
}

// ─── Help card ───────────────────────────────────────────────────

/// The card over the ships that explains the game, shown at the start and
/// whenever `h` is pressed.
fn card(buf: Buffer, l: Layout, g: Game) -> Buffer {
  case g.help {
    False -> buf
    True -> {
      let d = g.duel
      let lines = [
        #("Destroy the enemy ship before it destroys yours.", bold(text)),
        #("", fg(text)),
        #("Each ship has three rooms: SHIELDS, WEAPONS, ENGINES.", fg(ours)),
        #(
          "A hit damages the hull and the system in the room it hits.",
          fg(text),
        ),
        #("Damaged systems mend by themselves after a while.", fg(text)),
        #("", fg(text)),
        #(
          "1 2 3   pick one of your weapons, then press an enemy room",
          fg(text),
        ),
        #(
          "        number to aim it there. Aimed weapons charge and fire",
          fg(text),
        ),
        #("        together as one volley.", fg(text)),
        #(
          "e       evade: dodge most of the next volley. Then the engines",
          fg(text),
        ),
        #("        need time before the next evade.", fg(text)),
        #("", fg(text)),
        #(
          "Each shield layer stops one laser shot. The missile flies through:",
          fg(pick),
        ),
        #(
          "aim it at their SHIELDS (room "
            <> room_number(d.enemy, ship.Shields)
            <> "), your lasers at their WEAPONS (room "
            <> room_number(d.enemy, ship.Weapons)
            <> ").",
          fg(pick),
        ),
      ]
      let lines =
        list.append(lines, [
          #("space start · h this card · q quit", bold(grey)),
        ])
      let w = 74
      let h = list.length(lines) + 2
      let x = l.player.x + { l.player.w * 2 + 1 - w } / 2
      let y = l.player.y
      let box = layout.Box(x, y, w, h)
      let buf =
        buffer.clear(buf, geometry.rect_new(x, y, w, h))
        |> frame(box, " SPACEDUEL · how to play ", pick)
      list.index_fold(lines, buf, fn(buf, line, i) {
        put(buf, x + 2, y + 1 + i, line.0, line.1)
      })
    }
  }
}
