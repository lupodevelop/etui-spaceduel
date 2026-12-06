//// The enemy captain: power, targets and crew, once a second.

import gleam/list
import gleam/option.{Some}
import spaceduel/ship.{
  type Room, type Ship, type SystemKind, Crew, Engines, Helm, Oxygen, Shields,
  Ship, Weapon, Weapons,
}

pub fn orders(me: Ship, foe: Ship) -> Ship {
  me |> power |> aim(foe) |> crew
}

/// Use all free power, air first when it runs low.
fn power(me: Ship) -> Ship {
  let order = case me.oxygen < 40 {
    True -> [Oxygen, Shields, Weapons, Engines]
    False -> [Shields, Weapons, Engines, Oxygen]
  }
  list.fold(order, me, fill)
}

fn fill(me: Ship, kind: SystemKind) -> Ship {
  let more = ship.add_power(me, kind)
  case more == me {
    True -> me
    False -> fill(more, kind)
  }
}

/// Aim at shields, then weapons, then the helm.
fn aim(me: Ship, foe: Ship) -> Ship {
  let pick =
    [Shields, Weapons, Helm]
    |> list.find(fn(kind) { ship.usable(foe, kind) > 0 })
    |> option.from_result
    |> option.unwrap(Helm)
  case ship.room_of(foe, pick) {
    Ok(room) ->
      Ship(
        ..me,
        weapons: list.map(me.weapons, fn(w) {
          Weapon(..w, target: Some(room.id))
        }),
      )
    Error(Nil) -> me
  }
}

/// Rooms needing crew: fires, breaches, damage, then stations.
fn tasks(me: Ship) -> List(Room) {
  let damaged = fn(r: Room) {
    case r.system {
      Some(kind) ->
        case ship.system(me, kind) {
          Ok(sys) -> sys.damage > 0
          Error(Nil) -> False
        }
      _ -> False
    }
  }
  let stations =
    list.filter_map([Helm, Weapons, Shields, Engines], ship.room_of(me, _))
  list.flatten([
    list.filter(me.rooms, fn(r) { r.fire }),
    list.filter(me.rooms, fn(r) { r.breach }),
    list.filter(me.rooms, damaged),
    stations,
  ])
  |> list.unique
}

/// One crew member per task; whoever is already there stays.
fn crew(me: Ship) -> Ship {
  let #(_, moves) =
    list.fold(tasks(me), #(me.crew, []), fn(acc, room) {
      let #(free, moves) = acc
      case list.partition(free, fn(c) { c.room == room.id }) {
        #([here, ..], _) -> #(
          list.filter(free, fn(c) { c.id != here.id }),
          moves,
        )
        #([], [first, ..rest]) -> #(rest, [#(first.id, room.id), ..moves])
        #([], []) -> acc
      }
    })
  list.fold(moves, me, fn(me, move) {
    let #(id, room) = move
    case list.find(me.crew, fn(c) { c.id == id }) {
      Ok(Crew(walk: 0, ..)) -> ship.send_crew(me, id, room)
      _ -> me
    }
  })
}
