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

You need Godot 4.5 (`godot` on your PATH). The PR tests run on 4.5.1-stable. When
you move to another version, update GUT (`game/addons/gut`) with it.

```sh
godot --path game
```

You start in the wilderness: an island 2 km across, new each time. To go back to
a world, give its seed (F3 shows it), which can also be a word:

```sh
godot --path game -- --seed=42
```

To start in the street of the nearest hamlet, town or city instead of in the wild:

```sh
godot --path game -- --seed=42 --at=town
```

WASD moves, the mouse looks, Shift
sprints, Space jumps, and Esc frees the mouse (click to capture it again).
Sprinting drains stamina and raises your scent.

Look at a cupboard, shelf, desk or the like from close by and E searches it. The
mouse wheel then picks, E takes one, R takes everything, and Esc or walking away
closes it.

F3 shows the scent overlay: an outline on the ground where each smell ends, as
walls shape it, and a map from above with the wind. Indoors it names what the
building's walls are made of and how much they let through. While it's on, 1 to 5 drop a cooking fire, a
corpse, spoiled food, waste or a bloomed dead at your feet.
6 puts strong perfume on you and 7 makes you 10 m sweatier. In the wilderness
and on the zombie test map, the overlay shows what each zombie is doing and where
it's heading, and 8 adds one in front of you.

Zombies walk straight at what they smell, over hills and through rivers. In
hamlets, towns and cities they walk round buildings, and in and out through
doorways, past the furniture. The map they walk by is made a square at a time
as you get near. Once you're far enough away that their ground unloads, they
carry on without a body, and walls don't stop them.

There's a flat field for trying out movement and scents:

```sh
godot --path game res://scenes/maps/field.tscn
```

The zombie test map has a building for one to find its way round:

```sh
godot --path game res://scenes/maps/scent_test.tscn
```

You start there sweaty enough for it to smell you.

## World generation

`game/sim/world_generator.gd` makes the whole wilderness from a seed, as plain
data in a `WorldMap` (`game/sim/world_map.gd`): the ground, the water and the
biome every 4 m. The same seed always gives the same world. The numbers to tune
are at the top. `game/scenes/world/terrain.gd` draws it and makes it solid
around the player.

Two more steps then add what people left behind:

- `game/sim/settlement_planner.gd` picks the spawn, places the hamlets, towns and
  cities (`map.settlements`) and levels their ground. How many there are, how far
  apart, and how far from the spawn each size starts are at the top.
- `game/sim/road_builder.gd` joins them with roads (`map.roads`) and bridges
  (`map.bridges`). A road goes through cheap ground, so tune the costs at the top.

`map.settlement_of(cell)`, `map.nearest_settlement(place)` and
`map.road_distance[cell]` say what is where. F3 in the game names the nearest
settlement, with its distance and danger, and the district, building and room
you're in.

Each settlement then gets streets (`street_planner.gd`), a city gets districts, and
`building_placer.gd` puts up buildings along the streets. They're made from
templates in `game/data`:

- `buildings.json`: each building's floor plan, drawn in letters. Each letter is a
  room's 2 m tiles; `-` and `|` are walls, `W` a window, `D` a doorway and `G` a
  wide opening. The bottom line is the front. `material` and `thickness` (in
  metres) say what the outside walls are made of, which sets how much scent they
  hold in.
- `rooms.json`: ways to furnish each type of room. A building's rooms are each
  filled with one that fits.
- `furniture.json`: each piece's size, and the boxes it's drawn with.

`test_building_templates.gd` says what's wrong with a plan. `map.building_at(place)`,
`building.room_at(place)` and `map.district_at(place)` say where you are. Only the
ground floor can be entered.

### Loot

What's in a container depends on where it is. `game/data/loot.json` has the numbers:

- `containers`: the furniture you can search, how many things fit (`rolls`) and which
  categories of item it can hold.
- `rooms`: how likely each category is in each type of room.
- `districts`: what a city district multiplies those by.
- `settlements`: for each size, how often a container is `empty`, what the `amount` is
  multiplied by, and how likely each rarity is. Settlements further from the spawn
  have more rare things.

`game/data/items.json` lists the items with their category and rarity.
`game/sim/loot_table.gd` does the rolling, and `game/sim/containers.gd` keeps what's
left in each container. To see the average loot by settlement, district and room:

```sh
sh game/tests/run.sh -gselect=test_containers
```

### Doors and barricades

Every doorway can have a door, and doorways and wide openings can be barricaded.
Look at one from close by:

- **E** opens or shuts a door. Hold it to take a barricade down, for its planks.
- **Hold B** builds a door in an empty doorway, or a barricade, from planks and nails.
- **Left click** breaks it. It tires you and makes you sweat; a crowbar or hammer
  in your pack halves the work.

`game/sim/doors.gd` has the rules and the numbers, and says what's in each opening.
It tells each building how much scent gets through (`Building.held`), which
`Building.crossings` uses. Only doors that changed are saved.

To see a world from above (north is up), with its settlements listed:

```sh
godot --headless --path game -s res://tools/world_map_image.gd -- --seed=42 --out=/tmp/world.png
```

Add `--of=<its name>` for a close-up of one settlement, with its rooms.

A save holds only the seed, not the land, so changing the generator changes the
land in every saved world. `test_world_generator.gd` fails when that happens:
raise `SaveFile.VERSION` and update the fingerprint in the test.

## Running the tests

One command runs every test headlessly:

```sh
sh game/tests/run.sh
```

It exits 0 when every test passes and non-zero otherwise, including when a test
file has a syntax error or no tests ran. Jarvis runs the same command on every PR,
then `sh game/tests/test_run.sh`, which tests the command itself. The two together
must finish within 15 minutes. Nothing runs on `main` after a merge.

Pass GUT options after the command, for example:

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
scent.reach(fire, direction)  # metres, after masks, wind and walls
scent.outline(fire)           # where it ends, all the way round
scent.add_wall("fence", ScentWall.new(from, to, "sealed", 0.2))
```

Walls hold scent in. It goes straight out from where it is, and each wall on the
way lets through part of the distance it has left: the share per 10 cm of each
material is in `MATERIALS` at the top of `scent_field.gd`, and a wall twice as
thick lets through that share of that share. Open doorways and gates let all of
it through, shut doors and barricades part of it, windows count as wall, and the
walls between rooms count as thin plaster. `scent.world` says whose buildings
there are. Single walls added with `add_wall` aren't saved: whoever builds them
adds them again after a load.

`sh game/tests/run.sh -gselect=test_scent_field` prints how far each source, mask
wind effect and wall moves the distance something is smelled from.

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
