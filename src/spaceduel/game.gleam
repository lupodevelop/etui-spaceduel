//// The game around the duel: pause, selection, and what keys and clicks do.
//// `update` is given the current time, so it stays pure and testable.

import etui/backend.{
  type InputEvent, KeyPress, MouseLeft, MousePress, MouseRight, Resize,
}
import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/result
import spaceduel/duel.{type Duel}
import spaceduel/layout.{
  EnemyRoom, Nowhere, OwnCrew, OwnRoom, PowerBar, WeaponSlot,
}
import spaceduel/ship.{type SystemKind, Engines, Oxygen, Shields, Weapons}

pub type Game {
  Game(
    duel: Duel,
    round: Int,
    paused: Bool,
    help: Bool,
    crew: Option(Int),
    weapon: Option(Int),
    last: Int,
    width: Int,
    height: Int,
    quit: Bool,
  )
}

/// The most time one update moves the duel, in ms. After a stall the fight
/// resumes where it was instead of jumping ahead.
pub const max_step = 250

pub fn new(seed: Int, now: Int) -> Game {
  Game(
    duel: duel.new(seed),
    round: 1,
    paused: True,
    help: True,
    crew: None,
    weapon: None,
    last: now,
    width: 0,
    height: 0,
    quit: False,
  )
}

pub fn update(g: Game, event: InputEvent, now: Int) -> Game {
  let g = elapse(g, now)
  case event {
    Resize(width, height) -> Game(..g, width:, height:)
    KeyPress("q") -> Game(..g, quit: True)
    KeyPress(" ") if g.help -> Game(..g, help: False, paused: False)
    KeyPress(" ") -> Game(..g, paused: !g.paused)
    KeyPress("h") -> Game(..g, help: True, paused: True)
    KeyPress("esc") if g.help -> Game(..g, help: False)
    KeyPress("esc") -> deselect(g)
    KeyPress("n") if g.duel.winner != None -> next_duel(g, now)
    _ if g.duel.winner != None -> g
    KeyPress(key) -> key_order(g, key)
    MousePress(x, y, button) ->
      click(
        g,
        layout.pick(layout.layout(g.width, g.height), g.duel, x, y),
        button,
      )
    _ -> g
  }
}

/// After a win, the next round against a sturdier enemy; after a loss, the
/// same round again.
fn next_duel(g: Game, now: Int) -> Game {
  let round = case g.duel.winner {
    Some(duel.Player) -> g.round + 1
    _ -> g.round
  }
  Game(
    ..new(g.duel.seed, now),
    duel: duel.new_round(g.duel.seed, round),
    round:,
    width: g.width,
    height: g.height,
    paused: False,
    help: False,
  )
}

fn elapse(g: Game, now: Int) -> Game {
  let ms = int.clamp(now - g.last, 0, max_step)
  case g.paused {
    True -> Game(..g, last: now)
    False -> Game(..g, last: now, duel: duel.advance(g.duel, ms))
  }
}

fn deselect(g: Game) -> Game {
  Game(..g, crew: None, weapon: None)
}

fn key_order(g: Game, key: String) -> Game {
  case key {
    "a" -> power(g, Shields, ship.add_power)
    "z" -> power(g, Shields, ship.remove_power)
    "s" -> power(g, Weapons, ship.add_power)
    "x" -> power(g, Weapons, ship.remove_power)
    "d" -> power(g, Engines, ship.add_power)
    "c" -> power(g, Engines, ship.remove_power)
    "f" -> power(g, Oxygen, ship.add_power)
    "v" -> power(g, Oxygen, ship.remove_power)
    "tab" -> next_crew(g)
    _ ->
      case int.parse(key) {
        Ok(n) -> number(g, n)
        Error(Nil) -> g
      }
  }
}

/// A number means what the selection asks for: a room for a picked weapon or
/// crew member, otherwise a weapon. Rooms are numbered from 1; 0 stops the
/// picked weapon.
fn number(g: Game, n: Int) -> Game {
  let d = g.duel
  case g.weapon, g.crew {
    Some(i), _ if n == 0 ->
      Game(..deselect(g), duel: duel.aim(d, duel.Player, i, None))
    Some(i), _ ->
      case room_numbered(d.enemy, n) {
        Ok(room) -> Game(..deselect(g), duel: duel.target(d, i, room))
        Error(Nil) -> g
      }
    None, Some(id) ->
      case room_numbered(d.player, n) {
        Ok(room) ->
          Game(
            ..deselect(g),
            duel: duel.Duel(..d, player: ship.send_crew(d.player, id, room)),
          )
        Error(Nil) -> g
      }
    None, None -> pick_weapon(g, n - 1)
  }
}

fn room_numbered(s: ship.Ship, n: Int) -> Result(Int, Nil) {
  list.find(s.rooms, fn(r) { r.id + 1 == n })
  |> result.map(fn(r) { r.id })
}

/// Select the crew member after the selected one, or the first.
fn next_crew(g: Game) -> Game {
  let ids = list.map(g.duel.player.crew, fn(c) { c.id })
  let after = case g.crew {
    Some(id) -> list.drop_while(ids, fn(x) { x != id }) |> list.drop(1)
    None -> ids
  }
  case after, ids {
    [id, ..], _ | [], [id, ..] -> Game(..g, crew: Some(id), weapon: None)
    [], [] -> g
  }
}

fn power(
  g: Game,
  kind: SystemKind,
  change: fn(ship.Ship, SystemKind) -> ship.Ship,
) -> Game {
  let d = g.duel
  Game(..g, duel: duel.Duel(..d, player: change(d.player, kind)))
}

fn pick_weapon(g: Game, index: Int) -> Game {
  let count = list.length(g.duel.player.weapons)
  case index >= 0 && index < count {
    True -> Game(..g, weapon: Some(index), crew: None)
    False -> g
  }
}

fn click(g: Game, spot: layout.Spot, button) -> Game {
  case spot, button {
    PowerBar(kind), MouseLeft -> power(g, kind, ship.add_power)
    PowerBar(kind), MouseRight -> power(g, kind, ship.remove_power)
    WeaponSlot(i), MouseLeft -> pick_weapon(g, i)
    WeaponSlot(i), MouseRight ->
      Game(..g, duel: duel.aim(g.duel, duel.Player, i, None))
    OwnCrew(id), MouseLeft -> Game(..g, crew: Some(id), weapon: None)
    OwnRoom(room), MouseLeft ->
      case g.crew {
        Some(id) -> {
          let d = g.duel
          Game(
            ..deselect(g),
            duel: duel.Duel(..d, player: ship.send_crew(d.player, id, room)),
          )
        }
        None -> g
      }
    EnemyRoom(room), MouseLeft ->
      case g.weapon {
        Some(i) -> Game(..deselect(g), duel: duel.target(g.duel, i, room))
        None -> g
      }
    Nowhere, _ -> deselect(g)
    _, _ -> g
  }
}
