# A Flowering Apocalypse

A zombie survival sandbox, being revived as a fresh Godot project. The design
and roadmap are in [docs/design.md](docs/design.md).

## Layout

| Path | What |
| --- | --- |
| `game/` | The Godot 4.5 project (open `game/project.godot` in the editor) |
| `game/sim/` | Pure simulation code, no nodes |
| `game/data/` | JSON game data |
| `game/scenes/` | Scenes and their scripts |
| `game/tests/` | GUT tests |
| `game/addons/gut/` | [GUT](https://github.com/bitwes/Gut) 9.5.0, vendored |
| `Resources/` | Source art (.vox, .xcf, .aup3) |

## Running the game

You need Godot 4.5 (`godot` on your PATH).

```sh
godot --path game
```

You start on a placeholder test field. WASD moves, the mouse looks, Shift
sprints, Space jumps, and Esc frees the mouse (click to capture it again).
Sprinting drains stamina and raises your scent.

F3 shows the scent overlay: an outline on the ground where each smell ends, and
a map from above with the wind. While it's on, 1 to 5 drop a cooking fire, a
corpse, spoiled food, waste or a bloomed dead at your feet.
6 puts strong perfume on you and 7 makes you 10 m sweatier.

A zombie that tracks you by smell is on its own test map:

```sh
godot --path game res://scenes/maps/scent_test.tscn
```

You start there sweaty enough for it to smell you. The overlay shows what each
zombie is doing and where it's heading, and 8 adds one in front of you.

## Running the tests

One command runs every test headlessly:

```sh
sh game/tests/run.sh
```

It exits 0 when every test passes and non-zero otherwise, including when a test
file has a syntax error or no tests ran. GitHub Actions runs the same command on
every PR (`.github/workflows/tests.yml`), then `sh game/tests/test_run.sh`, which
tests the command itself. Pass GUT options after it, for example:

```sh
sh game/tests/run.sh -gselect=test_sample   # only files matching test_sample
sh game/tests/run.sh -gdisable_colors       # plain output for logs
GODOT=/path/to/godot sh game/tests/run.sh   # a Godot that isn't on PATH
```

Tests are GDScript files named `test_*.gd` under `game/tests/` that extend
`GutTest`. `game/tests/unit/test_sample.gd` is the smallest one to copy. In the
editor, the GUT panel (bottom dock) runs them too.

## Simulation

`game/sim/simulation.gd` runs the world in fixed ticks, 10 per second, with no
nodes. `game/scenes/main.gd` runs it; the game doesn't save yet. The player's
stamina is in `game/sim/player_body.gd`, with the numbers to tune at the top.

Scent is in two files, tuned the same way. `game/sim/body_scent.gd` is what a
body smells of (sweat, blood) and what hides it (flowers, perfume).
`game/sim/scent_field.gd` holds the smelly things in the world and the wind, and
answers what can be smelled from a point:

```gdscript
var fire := scent.add_source("cooking_fire", position)
scent.smell_at(nose)          # {total, strongest, strength, position}
scent.reach(fire, direction)  # metres, after masks and wind
```

`sh game/tests/run.sh -gselect=test_scent_field` prints how far each source, mask
and wind effect moves the distance something is smelled from.

```gdscript
var sim := Simulation.new(world_seed)
sim.add_system("scent", ScentField.new())   # ticks in the order added
sim.advance(delta)                          # once per frame

SaveFile.write("user://world.save", sim)    # both return OK or an error
SaveFile.read("user://world.save", sim)     # on an error, sim is unchanged
```

To add a feature, extend `SimSystem` (`game/sim/sim_system.gd`) and override
`tick`, `to_dict` and `from_dict`. Keep its state to plain data and take random
numbers only from `sim.rng`, so a loaded world carries on exactly as the saved
one would. When the shape of any saved state changes, raise `SaveFile.VERSION`:
older saves are then refused, not upgraded.
