# etui-spaceduel

A real-time duel between two starships in the terminal, drawn in pixel art
with [etui](https://hex.pm/packages/etui). A small demo, not a full game.

```sh
gleam run
```

Needs Erlang/OTP and a terminal of at least 102×24 with true colour. The
mouse is optional.

## Playing

Destroy the enemy ship before it destroys yours. The game opens paused on a
card that explains it.

Each ship has three rooms: shields, weapons and engines. A hit damages the
hull and the system in the room it lands in; damaged systems mend by
themselves after a while.

| Key | Order |
| --- | --- |
| `1` `2` `3` | pick one of your weapons, then an enemy room number to aim it (`0` stops it) |
| `e` | evade: dodge most of the next volley, then wait for the engines |
| space | pause, resume, close the help card |
| `h` | help card |
| `n` | new duel, once this one is over |
| `q` | quit |

With the mouse: click a weapon, then an enemy room. Right click a weapon to
stop it, click Evade to evade.

Aimed weapons charge and fire together as one volley. Each shield layer
stops one laser shot; the missile flies through. Hit their shields with the
missile and their weapons with the lasers, and evade when their volley bar
is about to fill.

## Development

```sh
gleam test
gleam run -m balance           # 200 duels per player plan, win rates
python3 dev/check_mutations.py # break one rule at a time, a test must fail
```
