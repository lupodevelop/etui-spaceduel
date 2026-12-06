<p align="center"><img src="assets/title.png" alt="Space Duel" width="480"></p>

A real-time starship duel in the terminal, drawn in pixel art with
[etui](https://hex.pm/packages/etui). An FTL-like experience.

![A duel in progress](assets/duel.gif)

```sh
gleam run
```

Needs Erlang/OTP and a true-colour terminal of at least 102×29.

## Play

Aim your weapons at enemy rooms; aimed weapons fire together as one volley.
Each shield layer stops one laser shot, missiles fly through. Win and the
next enemy is tougher.

| Key | |
| --- | --- |
| `1`–`3`, then a room number | aim a weapon (`0` stops it) |
| `tab`, then a room number | move a crew member |
| `a s d f` / `z x c v` | more / less power to shields, weapons, engines, oxygen |
| space | pause |
| `h` | help |
| `n` | next duel |
| `q` | quit |

The mouse works too.
