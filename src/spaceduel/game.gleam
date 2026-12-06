//// The game around the duel: pause, the help card, the picked weapon, and
//// what keys and clicks do. `update` is given the current time, so it stays
//// pure and testable.

import etui/backend.{
  type InputEvent, KeyPress, MouseLeft, MousePress, MouseRight, Resize,
}
import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import spaceduel/duel.{type Duel}
import spaceduel/layout.{EnemyRoom, EvadeButton, Nowhere, WeaponSlot}
import spaceduel/ship

pub type Game {
  Game(
    duel: Duel,
    paused: Bool,
    help: Bool,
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

/// A new game opens paused on the help card.
pub fn new(seed: Int, now: Int) -> Game {
  Game(
    duel: duel.new(seed),
    paused: True,
    help: True,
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
    KeyPress("esc") -> Game(..g, weapon: None)
    KeyPress("n") if g.duel.winner != None ->
      Game(
        ..new(g.duel.seed, now),
        width: g.width,
        height: g.height,
        paused: False,
        help: False,
      )
    _ if g.duel.winner != None -> g
    KeyPress("e") -> Game(..g, duel: duel.evade(g.duel, duel.Player))
    KeyPress(key) ->
      case int.parse(key) {
        Ok(n) -> number(g, n)
        Error(Nil) -> g
      }
    MousePress(x, y, button) ->
      click(
        g,
        layout.pick(layout.layout(g.width, g.height), g.duel, x, y),
        button,
      )
    _ -> g
  }
}

fn elapse(g: Game, now: Int) -> Game {
  let ms = int.clamp(now - g.last, 0, max_step)
  case g.paused {
    True -> Game(..g, last: now)
    False -> Game(..g, last: now, duel: duel.advance(g.duel, ms))
  }
}

/// A number picks a weapon, or with a weapon picked, the enemy room to aim
/// it at. Rooms are numbered from 1; 0 stops the weapon.
fn number(g: Game, n: Int) -> Game {
  case g.weapon {
    Some(i) if n == 0 -> aim(g, i, None)
    Some(i) ->
      case ship.room(g.duel.enemy, n - 1) {
        Ok(room) -> aim(g, i, Some(room.id))
        Error(Nil) -> g
      }
    None -> pick_weapon(g, n - 1)
  }
}

fn aim(g: Game, index: Int, room: Option(Int)) -> Game {
  Game(..g, weapon: None, duel: duel.target(g.duel, index, room))
}

fn pick_weapon(g: Game, index: Int) -> Game {
  case index >= 0 && index < list.length(g.duel.player.weapons) {
    True -> Game(..g, weapon: Some(index))
    False -> g
  }
}

fn click(g: Game, spot: layout.Spot, button) -> Game {
  case spot, button, g.weapon {
    WeaponSlot(i), MouseLeft, _ -> pick_weapon(g, i)
    WeaponSlot(i), MouseRight, _ -> aim(g, i, None)
    EnemyRoom(room), MouseLeft, Some(i) -> aim(g, i, Some(room))
    EvadeButton, MouseLeft, _ ->
      Game(..g, duel: duel.evade(g.duel, duel.Player))
    Nowhere, _, _ -> Game(..g, weapon: None)
    _, _, _ -> g
  }
}
