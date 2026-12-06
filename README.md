# etui-spaceduel

A real-time duel between two starships in the terminal, drawn in pixel art
with [etui](https://hex.pm/packages/etui). A small demo, not a full game.

```sh
gleam run
```

Needs Erlang/OTP and a terminal of at least 102×28 with true colour. The
mouse is optional: every order also works from the keyboard.

## Playing

Bring the enemy hull to zero before it does the same to yours. The game
opens paused on a card that explains it; the fight then runs in real time,
and you can pause whenever you like and give orders while paused.

| Key | Order |
| --- | --- |
| space | pause or resume, close the help card |
| `h` | open the help card |
| `1` `2` | pick a weapon, then an enemy room number to aim it (`0` stops it) |
| tab | pick a crew member, then one of your room numbers to send them |
| `a` `s` `d` `f` | more power to shields, weapons, engines, oxygen |
| `z` `x` `c` `v` | less power to the same |
| esc | drop the selection |
| `n` | once a duel is over: the next one after a win, against a sturdier enemy, or the same one again after a loss |
| `q` | quit |

With the mouse: click a weapon and then an enemy room, click a crew member
and then a room, left or right click a power bar for more or less power.

- Two points of shield power make one layer; a layer stops one laser shot.
  Missiles fly through shields but are limited.
- A hit damages the hull and the system in the room, and may start a fire or
  open a breach.
- Crew standing in a room run its system better and repair it: fire first,
  then a breach, then damage. Someone has to stay at the helm, or the ship
  cannot dodge.

## Development

```sh
gleam test
gleam run -m balance           # 200 duels per simple plan, win rates
python3 dev/check_mutations.py # break one rule at a time, a test must fail
```
