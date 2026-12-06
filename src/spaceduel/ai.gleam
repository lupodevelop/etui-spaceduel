//// The enemy captain. `orders` looks at both ships and returns the enemy
//// with its weapons aimed; the duel calls it once a second.

import gleam/list
import gleam/option.{Some}
import spaceduel/ship.{type Ship, Shields, Ship, Weapon, Weapons}

/// Every weapon on the foe's shields while they work, then on its weapons.
pub fn orders(me: Ship, foe: Ship) -> Ship {
  let pick = case ship.intact(foe, Shields) > 0 {
    True -> Shields
    False -> Weapons
  }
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
