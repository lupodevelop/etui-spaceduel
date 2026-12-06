import etui/backend.{KeyPress, MouseLeft, MousePress, MouseRight, Resize, Tick}
import gleam/int
import gleam/list
import gleam/option.{None, Some}
import spaceduel/duel.{Duel, Enemy, Player}
import spaceduel/game.{type Game, Game}
import spaceduel/layout
import spaceduel/ship.{Engines, Shields, Ship}

const width = 120

const height = 40

// A running game, past the help card, with an enemy that gives no orders.
fn start() -> Game {
  let g =
    game.new(5, 0)
    |> game.update(Resize(width, height), 0)
    |> game.update(KeyPress(" "), 0)
    |> game.update(KeyPress(" "), 0)
  Game(..g, duel: Duel(..g.duel, enemy_ai: False))
}

fn click(g: Game, b: layout.Box, button) -> Game {
  let #(x, y) = layout.centre(b)
  game.update(g, MousePress(x, y, button), g.last)
}

fn screen() -> layout.Layout {
  layout.layout(width, height)
}

fn room_box(g: Game, side, kind) -> layout.Box {
  let s = duel.get(g.duel, side)
  let assert Ok(room) = ship.room_of(s, kind)
  let assert Ok(#(_, b)) =
    layout.rooms(screen(), side, s) |> list.find(fn(p) { p.0 == room.id })
  b
}

fn power_box(kind) -> layout.Box {
  let assert Ok(#(_, b)) =
    layout.power_rows(screen()) |> list.find(fn(p) { p.0 == kind })
  b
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

pub fn a_weapon_is_aimed_by_two_clicks_test() {
  let g = start()
  let assert Ok(#(_, slot)) =
    layout.weapon_rows(screen(), g.duel.player) |> list.first
  let g = click(g, slot, MouseLeft)
  assert g.weapon == Some(0)
  let g = click(g, room_box(g, Enemy, Shields), MouseLeft)
  let assert Ok(room) = ship.room_of(g.duel.enemy, Shields)
  let assert [w, ..] = g.duel.player.weapons
  assert w.target == Some(room.id)
  assert g.weapon == None
}

pub fn a_number_key_picks_a_weapon_test() {
  let g = start() |> game.update(KeyPress("2"), 0)
  assert g.weapon == Some(1)
}

pub fn right_clicking_a_weapon_stops_it_test() {
  let g = start()
  let assert Ok(room) = ship.room_of(g.duel.enemy, Shields)
  let g = Game(..g, duel: duel.target(g.duel, 0, room.id))
  let assert Ok(#(_, slot)) =
    layout.weapon_rows(screen(), g.duel.player) |> list.first
  let g = click(g, slot, MouseRight)
  let assert [w, ..] = g.duel.player.weapons
  assert w.target == None
}

pub fn crew_are_sent_by_two_clicks_test() {
  let g = start()
  let assert [first, ..] = g.duel.player.crew
  let assert Ok(#(_, mark)) =
    layout.crew_marks(screen(), Player, g.duel.player)
    |> list.find(fn(p) { p.0 == first.id })
  let g = click(g, mark, MouseLeft)
  assert g.crew == Some(first.id)
  let g = click(g, room_box(g, Player, Engines), MouseLeft)
  let assert Ok(engines) = ship.room_of(g.duel.player, Engines)
  let assert Ok(moved) =
    list.find(g.duel.player.crew, fn(c) { c.id == first.id })
  assert moved.room == engines.id
}

pub fn clicking_a_power_bar_moves_power_test() {
  let g = start()
  let before = ship.usable(g.duel.player, Engines)
  let g = click(g, power_box(Engines), MouseRight)
  assert ship.usable(g.duel.player, Engines) == before - 1
  let g = click(g, power_box(Engines), MouseLeft)
  assert ship.usable(g.duel.player, Engines) == before
}

pub fn power_keys_move_power_test() {
  let g = start()
  let before = ship.usable(g.duel.player, Engines)
  let g = game.update(g, KeyPress("c"), 0)
  assert ship.usable(g.duel.player, Engines) == before - 1
  let g = game.update(g, KeyPress("d"), 0)
  assert ship.usable(g.duel.player, Engines) == before
}

pub fn clicking_nothing_drops_the_selection_test() {
  let g = start() |> game.update(KeyPress("1"), 0)
  let g = game.update(g, MousePress(0, 0, MouseLeft), 0)
  assert g.weapon == None
}

pub fn orders_still_work_while_paused_test() {
  let g = start() |> game.update(KeyPress(" "), 0)
  let before = ship.usable(g.duel.player, Engines)
  let g = game.update(g, KeyPress("c"), 0)
  assert ship.usable(g.duel.player, Engines) == before - 1
}

pub fn a_new_duel_only_after_the_end_test() {
  let g = start()
  let g = game.update(g, KeyPress("n"), 0)
  assert g.duel.time == 0
  let over =
    Game(..g, duel: Duel(..g.duel, enemy: Ship(..g.duel.enemy, hull: 0)))
    |> game.update(Tick, 100)
  assert over.duel.winner == Some(Player)
  let again = game.update(over, KeyPress("n"), 100)
  assert again.duel.winner == None
  assert again.duel.enemy.hull == again.duel.enemy.max_hull
}

pub fn q_quits_test() {
  let g = start() |> game.update(KeyPress("q"), 0)
  assert g.quit
}

fn key_for_room(s: ship.Ship, kind) -> String {
  let assert Ok(room) = ship.room_of(s, kind)
  int.to_string(room.id + 1)
}

pub fn with_a_weapon_picked_a_number_aims_it_test() {
  let g = start() |> game.update(KeyPress("1"), 0)
  let g = game.update(g, KeyPress(key_for_room(g.duel.enemy, Shields)), 0)
  let assert Ok(room) = ship.room_of(g.duel.enemy, Shields)
  let assert [w, ..] = g.duel.player.weapons
  assert w.target == Some(room.id)
  assert g.weapon == None
}

pub fn with_a_weapon_picked_zero_stops_it_test() {
  let g = start()
  let assert Ok(room) = ship.room_of(g.duel.enemy, Shields)
  let g = Game(..g, duel: duel.target(g.duel, 0, room.id))
  let g = g |> game.update(KeyPress("1"), 0) |> game.update(KeyPress("0"), 0)
  let assert [w, ..] = g.duel.player.weapons
  assert w.target == None
}

pub fn tab_walks_through_the_crew_test() {
  let assert [first, second, ..] = start().duel.player.crew
  let g = start() |> game.update(KeyPress("tab"), 0)
  assert g.crew == Some(first.id)
  let g = game.update(g, KeyPress("tab"), 0)
  assert g.crew == Some(second.id)
}

pub fn with_crew_picked_a_number_sends_them_test() {
  let g = start() |> game.update(KeyPress("tab"), 0)
  let assert Some(id) = g.crew
  let g = game.update(g, KeyPress(key_for_room(g.duel.player, Engines)), 0)
  let assert Ok(engines) = ship.room_of(g.duel.player, Engines)
  let assert Ok(moved) = list.find(g.duel.player.crew, fn(c) { c.id == id })
  assert moved.room == engines.id
  assert g.crew == None
}

pub fn escape_drops_the_selection_test() {
  let g = start() |> game.update(KeyPress("tab"), 0)
  let g = game.update(g, KeyPress("esc"), 0)
  assert g.crew == None
}

pub fn a_new_game_opens_on_the_title_then_the_help_card_test() {
  let g = game.new(5, 0) |> game.update(Tick, 1000)
  assert g.intro
  assert g.paused
  assert g.duel.time == 0
  let g = game.update(g, KeyPress(" "), 1000)
  assert !g.intro
  assert g.help
  assert g.paused
  let g = game.update(g, KeyPress(" "), 1000)
  assert !g.help
  assert !g.paused
}

pub fn h_brings_the_help_back_and_pauses_test() {
  let g = start() |> game.update(KeyPress("h"), 0)
  assert g.help
  assert g.paused
}

fn won(g: Game) -> Game {
  Game(..g, duel: Duel(..g.duel, enemy: Ship(..g.duel.enemy, hull: 0)))
  |> game.update(Tick, g.last + 100)
}

fn lost(g: Game) -> Game {
  Game(..g, duel: Duel(..g.duel, player: Ship(..g.duel.player, hull: 0)))
  |> game.update(Tick, g.last + 100)
}

pub fn a_win_leads_to_a_tougher_duel_test() {
  let g = start()
  let first = g.duel.enemy.max_hull
  let next = won(g) |> game.update(KeyPress("n"), 200)
  assert next.round == g.round + 1
  assert next.duel.enemy.max_hull > first
  assert next.duel.winner == None
  assert !next.paused
}

pub fn a_loss_replays_the_same_duel_test() {
  let g = start()
  let again = lost(g) |> game.update(KeyPress("n"), 200)
  assert again.round == g.round
  assert again.duel.enemy.max_hull == g.duel.enemy.max_hull
  assert again.duel.player.hull == again.duel.player.max_hull
}
