import etui/backend.{KeyPress, MouseLeft, MousePress, MouseRight, Resize, Tick}
import gleam/int
import gleam/list
import gleam/option.{None, Some}
import spaceduel/duel.{Duel, Enemy, Player}
import spaceduel/game.{type Game, Game}
import spaceduel/layout
import spaceduel/ship.{Shields, Ship}

const width = 120

const height = 40

// A running game, past the help card, with an enemy that gives no orders.
fn start() -> Game {
  let g =
    game.new(5, 0)
    |> game.update(Resize(width, height), 0)
    |> game.update(KeyPress(" "), 0)
  Game(..g, duel: Duel(..g.duel, enemy_ai: False))
}

fn screen() -> layout.Layout {
  layout.layout(width, height)
}

fn click(g: Game, b: layout.Box, button) -> Game {
  let #(x, y) = layout.centre(b)
  game.update(g, MousePress(x, y, button), g.last)
}

fn enemy_room(g: Game, kind) -> #(Int, layout.Box) {
  let assert Ok(room) = ship.room_of(g.duel.enemy, kind)
  let assert Ok(b) =
    layout.rooms(screen(), Enemy, g.duel.enemy) |> list.key_find(room.id)
  #(room.id, b)
}

fn first_weapon(g: Game) -> layout.Box {
  let assert Ok(#(_, slot)) =
    layout.weapon_rows(screen(), g.duel.player) |> list.first
  slot
}

fn first_target(g: Game) {
  let assert [w, ..] = g.duel.player.weapons
  w.target
}

pub fn a_new_game_opens_paused_on_the_help_card_test() {
  let g = game.new(5, 0) |> game.update(Tick, 1000)
  assert g.help
  assert g.paused
  assert g.duel.time == 0
  let g = game.update(g, KeyPress(" "), 1000)
  assert !g.help
  assert !g.paused
}

pub fn h_brings_the_help_back_and_pauses_test() {
  let g = start() |> game.update(KeyPress("h"), 0)
  assert g.help
  assert g.paused
}

pub fn time_passes_while_running_test() {
  let g = start() |> game.update(Tick, 200)
  assert g.duel.time == 200
}

pub fn time_stands_still_while_paused_test() {
  let g = start() |> game.update(KeyPress(" "), 0) |> game.update(Tick, 2000)
  assert g.paused
  assert g.duel.time == 0
  let g = game.update(g, KeyPress(" "), 2000) |> game.update(Tick, 2100)
  assert g.duel.time == 100
}

pub fn a_long_stall_does_not_skip_the_fight_test() {
  let g = start() |> game.update(Tick, 60_000)
  assert g.duel.time <= game.max_step
}

pub fn a_weapon_is_aimed_by_two_numbers_test() {
  let #(id, _) = enemy_room(start(), Shields)
  let g =
    start()
    |> game.update(KeyPress("1"), 0)
    |> game.update(KeyPress(int.to_string(id + 1)), 0)
  assert first_target(g) == Some(id)
  assert g.weapon == None
}

pub fn zero_stops_the_picked_weapon_test() {
  let #(id, _) = enemy_room(start(), Shields)
  let g = start()
  let g = Game(..g, duel: duel.target(g.duel, 0, Some(id)))
  let g = g |> game.update(KeyPress("1"), 0) |> game.update(KeyPress("0"), 0)
  assert first_target(g) == None
}

pub fn a_weapon_is_aimed_by_two_clicks_test() {
  let g = start()
  let g = click(g, first_weapon(g), MouseLeft)
  assert g.weapon == Some(0)
  let #(id, room) = enemy_room(g, Shields)
  let g = click(g, room, MouseLeft)
  assert first_target(g) == Some(id)
  assert g.weapon == None
}

pub fn right_clicking_a_weapon_stops_it_test() {
  let g = start()
  let #(id, _) = enemy_room(g, Shields)
  let g = Game(..g, duel: duel.target(g.duel, 0, Some(id)))
  let g = click(g, first_weapon(g), MouseRight)
  assert first_target(g) == None
}

pub fn e_evades_test() {
  let g = start() |> game.update(KeyPress("e"), 0)
  assert ship.evasion(g.duel.player, g.duel.time)
    > ship.evasion(ship.player(), 0)
}

pub fn the_evade_button_evades_test() {
  let g = start()
  let g = click(g, layout.evade_row(screen(), g.duel.player), MouseLeft)
  assert ship.evasion(g.duel.player, g.duel.time)
    > ship.evasion(ship.player(), 0)
}

pub fn escape_and_empty_clicks_drop_the_selection_test() {
  let g = start() |> game.update(KeyPress("1"), 0)
  assert game.update(g, KeyPress("esc"), 0).weapon == None
  assert game.update(g, MousePress(0, 0, MouseLeft), 0).weapon == None
}

pub fn orders_still_work_while_paused_test() {
  let #(id, _) = enemy_room(start(), Shields)
  let g =
    start()
    |> game.update(KeyPress(" "), 0)
    |> game.update(KeyPress("1"), 0)
    |> game.update(KeyPress(int.to_string(id + 1)), 0)
  assert g.paused
  assert first_target(g) == Some(id)
}

pub fn a_new_duel_only_after_the_end_test() {
  let g = start()
  assert game.update(g, KeyPress("n"), 0).duel.time == g.duel.time
  let over =
    Game(..g, duel: Duel(..g.duel, enemy: Ship(..g.duel.enemy, hull: 0)))
    |> game.update(Tick, 100)
  assert over.duel.winner == Some(Player)
  let again = game.update(over, KeyPress("n"), 100)
  assert again.duel.winner == None
  assert again.duel.enemy.hull == again.duel.enemy.max_hull
  assert !again.paused
}

pub fn q_quits_test() {
  let g = start() |> game.update(KeyPress("q"), 0)
  assert g.quit
}
