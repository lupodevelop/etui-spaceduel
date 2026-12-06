#!/usr/bin/env python3
"""Break one game rule at a time in a temporary copy and check a test notices.

Run with: python3 dev/check_mutations.py
A mutant is killed only by a failed assertion. A mutant that compiles badly,
times out or passes the suite fails the check. The working tree is never
edited.
"""

import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ANSI = re.compile(r"\x1b\[[0-?]*[ -/]*[@-~]")
SHIP = "src/spaceduel/ship.gleam"
DUEL = "src/spaceduel/duel.gleam"
AI = "src/spaceduel/ai.gleam"
GAME = "src/spaceduel/game.gleam"
LAYOUT = "src/spaceduel/layout.gleam"

# (name, file, before, after)
MUTATIONS = [
    ("damage stops counting", SHIP,
     "Ok(sys) -> int.min(sys.power, sys.level - sys.damage)", "Ok(sys) -> sys.power"),
    ("fly without a pilot", SHIP,
     "case manned(s, Helm) && usable(s, Helm) > 0 {", "case usable(s, Helm) > 0 {"),
    ("missiles stop at shields", SHIP,
     "  kind == LanceMissile\n", "  False\n"),
    ("shields need two layers to block", DUEL,
     "!ship.is_missile(kind) && s.layers > 0", "!ship.is_missile(kind) && s.layers > 1"),
    ("a volley does not wait", DUEL,
     "!pair.1 || { pair.0 }.charge >= ship.charge_time({ pair.0 }.kind)", "True"),
    ("fires never go out", DUEL,
     "_, _ if r.fire && work >= fire_out_ms ->", "_, _ if r.fire && work >= 999_999 ->"),
    ("air thins fast without an oxygen system", DUEL,
     "ship.usable(s, ship.Oxygen) == 0 && time % 2000 == 0", "ship.usable(s, ship.Oxygen) == 0"),
    ("a crewless ship fights on", DUEL,
     "s.hull <= 0 || s.crew == []", "s.hull <= 0"),
    ("negative seeds kept", DUEL,
     "seed: int.absolute_value(seed) % 2_147_483_648,", "seed:,"),
    ("enemy aims at weapons first", AI,
     "[Shields, Weapons, Helm]", "[Weapons, Shields, Helm]"),
    ("a win replays the same duel", GAME,
     "Some(duel.Player) -> g.round + 1", "Some(duel.Player) -> g.round"),
    ("time runs while paused", GAME,
     "True -> Game(..g, last: now)",
     "True -> Game(..g, last: now, duel: duel.advance(g.duel, ms))"),
    ("a stall skips the fight", GAME,
     "int.clamp(now - g.last, 0, max_step)", "int.max(now - g.last, 0)"),
    ("numbers no longer pick a weapon", GAME,
     "None, None -> pick_weapon(g, n - 1)", "None, None -> g"),
    ("rooms numbered from 0", GAME,
     "r.id + 1 == n", "r.id == n"),
    ("crew cannot be clicked in their room", LAYOUT,
     "    fn() { find(crew_marks(l, Player, d.player), OwnCrew) },\n", ""),
]


def run_tests(work):
    try:
        result = subprocess.run(
            ["gleam", "test"], cwd=work, stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT, text=True, timeout=120,
        )
    except subprocess.TimeoutExpired:
        return "timeout", ""
    output = ANSI.sub("", result.stdout)
    if result.returncode == 0 and re.search(r"\b\d+ passed, no failures\b", output):
        return "passed", output
    if re.search(r"\b\d+ passed, [1-9]\d* failures?\b", output):
        return "assertion failure", output
    return "invalid run", output


def main():
    failed = False
    with tempfile.TemporaryDirectory(prefix="spaceduel-mutations-") as tmp:
        work = Path(tmp) / "spaceduel"
        for name in ("src", "test", "dev", "build"):
            if (ROOT / name).exists():
                shutil.copytree(ROOT / name, work / name)
        for name in ("gleam.toml", "manifest.toml"):
            shutil.copy2(ROOT / name, work / name)
        status, output = run_tests(work)
        if status != "passed":
            print(f"baseline failed: {status}\n{output[-4000:]}")
            return 1
        print("baseline passed", flush=True)
        for name, file, before, after in MUTATIONS:
            path = work / file
            original = path.read_text()
            if original.count(before) != 1:
                print(f"stale mutation: {name}", flush=True)
                failed = True
                continue
            try:
                path.write_text(original.replace(before, after))
                status, output = run_tests(work)
                killed = status == "assertion failure"
                print(f"{'killed' if killed else f'FAILED ({status})'}: {name}", flush=True)
                if not killed:
                    failed = True
                    print(output[-3000:], flush=True)
            finally:
                path.write_text(original)
    return int(failed)


if __name__ == "__main__":
    sys.exit(main())
