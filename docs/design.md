# A Flowering Apocalypse: revival design

This is the design for the revived game. It keeps the story theme and replaces
the old voxel gameplay. Every number here is a **starting value to tune**.

## 1. Vision and pillars

An open-ended survival sandbox in a **procedurally generated, finite world**:
open wilderness with abandoned settlements (hamlets, towns, cities) spread
across it. You build a camp, gather in the wild, scavenge the settlements, and
improve your camp and gear to reach better resources, the way Don't Starve
Together works.

**Pillars**

1. **Scent is the threat.** The dead follow bad smells, not just people.
2. **People are the point.** NPCs are driven by needs, remember what you did
   and gossip about it.
3. **The dead can bloom.** Planting flowers in the dead pacifies them.
4. **Play your way.** Fighter, ghost, loner and leader are all valid, and none
   is the intended one.

**Shape of the project**

- Single-player by default, with optional multiplayer later (like Minecraft).
- Engine: the latest stable Godot 4.x (check the current version when M0
  starts), as a **fresh project**.
- Old gameplay is scrapped. Assets (models, flowers, sound effects, logo) can
  be reused.
- Not voxels: **settlements assembled from snap-together building pieces on
  fixed terrain**. Voxels may be reconsidered later if we feel we're losing
  something.

## 2. Story frame

The dead are drawn to bad smells, so sweating is dangerous. Flowers are
everywhere in daily life because they mask scent, and perfume is powerful and
precious. People plant flowers in the dead to pacify them.

The story comes through the world itself (found notes, the NPCs, the bosses),
not through a scripted campaign.

## 3. Core loop and progression

### The loop

1. Set up camp in the wilderness.
2. Gather the basics in the wild: wood, water, wild flowers, herbs, forage.
3. Prepare: wash, put on perfume, pick up flowers, choose your load.
4. Travel to a settlement and scavenge it.
5. Get home.
6. Craft and upgrade.
7. Reach bigger, more dangerous settlements.

### Difficulty comes from geography

There are **no scripted gates**. You can walk anywhere from the start.

| Place | Danger | Loot |
|---|---|---|
| Wilderness | Mostly safe, with scattered wandering dead | Basics |
| Hamlet or farm | Low | A little scavenging |
| Town | Medium | Good |
| City | Dense and dangerous | Best |

Danger also rises with distance from spawn.

### Workstations are the tech tiers

As in DST, each workstation is built from scavenged materials and unlocks
recipes. The list will grow:

workbench → machine shop → chemistry bench / perfumery → greenhouse →
infirmary

Wild materials cover the early tiers. Later tiers need scavenged parts
(electronics, chemicals, metal) that are only found in settlements.

### Resources

| Source | Resources |
|---|---|
| The wild | Wood, stone, water, wild flowers, herbs, foraged food, game |
| Settlements | Scrap metal, cloth, plastic, chemicals, electronics, medicine, canned food |
| Grown at camp | Flowers, crops, herbs |

### Perfumery

Perfumery is a main crafting tree:

- **Strong perfume:** masks well, wears off fast.
- **Light perfume:** masks weakly, lasts long.
- **Decoy rot:** thrown, it draws zombies to where it lands.
- **Calming scent:** for settlers.

### Skills improve through use

This applies to the player and NPCs alike, with no XP bar. For example,
careful movement makes you quieter, and carrying loads makes you sweat less.

### Play styles

- **Fighter:** combat is a real, viable path, but it always costs scent.
  Exertion means sweat and wounds mean blood.
- **Ghost:** stealth and masking.
- **Loner:** settlers are optional. Every workstation and recipe works with the
  player alone, and a smaller camp gives off less scent.
- **Leader:** grow a settlement.

### Pressure over time

- **Seasons:** summer heat means more sweat; spring means plenty of flowers;
  winter means scent spreads less but water is scarce.
- **Day and night.**
- **Hordes** drawn by the camp's scent footprint. They can wander out of
  settlements towards it.
- **Difficulty rises slowly** as time passes.

## 4. Scent system

Scent is the core mechanic, so it's built first.

### How it works

- Each entity has a **scent value**. The radius it can be smelled from grows
  with that value.
- Zombies add up the scent they sense, weaker with distance, and head for the
  strongest source.
- **Wind** carries scent downwind.
- Scent travels further over open ground than between buildings.
- **Walls hold scent in**, by what they're made of and how thick they are. It goes
  straight, so each wall on the way takes a share of the distance it has left.
  Open doorways and gates leak it all, as a beam; windows don't. A shut door or a
  barricade holds part of it in, and both together more. **Sealed** walls, the
  best at holding it in, are for camps to build.

### Sources

- **Sweat:** exertion, heat, carrying a heavy load.
- **Blood:** wounds.
- **Rot:** corpses, spoiled food, waste.
- **Cooking.**
- **Fighting.**

### Masks and removal

- **Flowers** worn or carried: a passive, weak mask.
- **Perfume:** a strong mask for a limited time.
- **Washing:** resets your scent.
- **Bloomed dead:** an area of masking scent around them.

A mask hides scent while it lasts. Washing removes it.

### Camp scent footprint

```
footprint = latrines + corpses + food storage + how dirty the settlers are
            − flower gardens
```

A big footprint draws hordes, including ones that wander out of nearby
settlements. So **where you put your camp matters**: near a city is convenient
but risky.

**Hygiene ties NPC needs to defence:** an unwashed settler raises the camp's
scent.

### Starting values (all to tune)

One unit of scent is one metre of smell radius.

| Thing | Starting value |
|---|---|
| Walking | +0.1 per second |
| Sprinting | +0.8 per second |
| Heavy load (near carry limit) | sweat × 1.5 |
| Summer heat | sweat × 1.5 |
| Open wound, bleeding | +1 per second |
| Melee swing | +0.5 |
| Cooking fire | 30 while lit |
| Corpse | 20, rising to 40 as it rots |
| Washing in water | −1 per second |
| Flower worn | −5 from effective scent |
| Strong perfume | −30 for 2 in-game hours |
| Light perfume | −10 for 12 in-game hours |
| Bloomed dead | masks within 8 m |
| Sense strength | scent ÷ distance, summed |
| Wind, downwind radius | up to × 1.5 (upwind down to × 0.5) |
| Through 10 cm of metal | × 0.59 of the distance left |
| Through 10 cm of wood | × 0.74 |
| Through 10 cm of plaster or stone | × 0.71 |
| Through 10 cm of brick | × 0.67 |
| Through 10 cm of concrete | × 0.63 |
| Through 10 cm of sealed wall | × 0.32 |
| Inside walls | as 10 cm of plaster |

A useful reference point from the old prototype: sprint scent rose with roughly
the **4.3rd power of speed** (`Game/entities/player/Player.gd`, `0.0002 ×
speed^4.3` per second, available at the `legacy-v1` tag after M0). Going a bit
faster costs a lot more.

### Debug overlay

A debug overlay draws the scent fields, so tuning is done by looking.

## 5. The world

### Generation

- **Finite, and procedurally generated for each save**, with world sizes like
  DST's.
- Mostly **open wilderness**: forest, meadow, farmland, rivers and lakes,
  hills.
- **Settlements are generated across it, with empty space between them.**
- Settlements are linked by roads, some of them overgrown.
- **Layout, buildings, loot and boss locations differ in every save.**

### Settlements

| Size | Contents |
|---|---|
| Hamlet or farmstead | A few buildings |
| Town | A main street, houses, a church, a few shops |
| City | Several districts: suburbs, industrial, downtown, hospital, mall, port/flooded |

- Size and danger scale with distance from spawn.
- The player always spawns in the wilderness, with **at least one hamlet
  nearby and no city close**.
- Settlements are assembled from **building and room templates**. Starting values:
  4 to 7 buildings in a hamlet, 20 to 30 in a town, about 75 to 130 in a city,
  which only has a port if it's on water. Only ground floors can be entered.
- Containers draw from loot tables: the room type and district decide what's
  likely, the piece of furniture what can be in it, and the settlement's size
  (and distance from spawn) how much there is and how rare. The same seed gives
  the same loot, and it never comes back once taken.
- Doors and barricades can be opened, broken or built. Outside doors start mostly
  shut, inside ones mostly open, and a few are broken. A door costs 4 planks and
  nails, a barricade 2 and nails. Zombies can't open them, but one that's after
  you breaks through: about 10 seconds for a door and 20 for a barricade.

### The camp

- **The camp can be anywhere in the wilderness.**
- It's built on a snap grid: walls, floors, workstations, and zones (garden,
  latrine, storage, beds).
- Outposts come later, for example in a reclaimed garden district.

### Getting around

On foot at first. Vehicles or carts are an open question.

## 6. Survival, death and respawn

**Player needs:** hunger, thirst, rest and hygiene, plus health and bleeding.

**Death by zombie**

- Your body rises as a zombie where you died, carrying your items.
- You respawn at your camp's bed if you have one, otherwise at the world spawn.
- To get your items back, track down your own zombie, then kill or pacify it.
  You can bloom your own corpse.

**Death by natural causes** (starvation, thirst, bleeding out and so on)

- Your items stay where you died for you to collect.
- You don't rise.

## 7. Zombies and the bloomed dead

### Where they are

Zombies are mostly in settlements, packed most tightly in cities. A few wander
the wilderness, and hordes migrate along the roads. Normal zombies sense scent
and wander.

### Planting flowers

1. **Subdue** a zombie. That's risky up close unless you're masked.
2. **Plant** a seed or flower in it.
3. Over a few in-game days it **blooms**: it becomes pacified, harmless, and
   gives off a masking scent around itself.

### Reclaiming ground

Bloom enough of the dead in a settlement (or a city district) and it becomes a
**garden**: safer ground, a place to set up outposts, and visibly changed on
the map. This is optional, not a requirement.

NPCs react to the bloomed dead with grief and ritual, and remember it if the
zombie was someone they knew.

## 8. NPC simulation (the Verium test bed)

### Purpose

This is the "world that remembers you" pillar of Verium's successor
(`successor/VISION.md` and `successor/PROTOTYPES.md` P1 in `verium-workspace`)
run inside a real game. **The architecture is shared, but no code is.**

Verium's plan is a plain Python prototype first, then headless Godot game
servers in GDScript with Python services. So the design (data files, log
formats, rules) must work outside this game.

### Needs

Hunger, thirst, rest, hygiene, safety, social and morale. Each is 0–1, rises
over time, and is lowered by actions.

### Choosing what to do

Utility AI: each NPC scores the actions available to it, using its needs, its
traits, what the camp has and its memories, and does the highest-scoring one.

### The "why" log

One plain-English line per decision, for example:

> Day 3 09:00 Mara fetches water because thirst is 0.82 and the barrel is
> empty.

It can be shown as an in-game overlay and exported to CSV.

### Memory and gossip

These are the core of what makes NPCs feel alive.

- An **append-only event log** per NPC, per subject (player or NPC), with decay
  curves.
- **Gossip** passes memories on when NPCs meet, weakening with each hop.
- **Reputation** is built from those memories.

### Settlers

- **Requests:** needs that can't be met in camp become requests the player can
  fulfil.
- **Joining:** refugees met in the wilderness or in settlements ask to join,
  based on your reputation.
- **Size:** the camp grows over time and levels off around **10** settlers
  through falling join chances and rising upkeep. **There is no hard max.**
- **Leaving:** settlers can leave, turn or die.
- **Jobs:** settlers take work from workstations and zones. The player doesn't
  micromanage them.

### Portability rules

- The simulation is plain GDScript classes with no scene dependencies, under
  `sim/`.
- Need, action and decay definitions are **JSON data**.
- It runs on a fixed tick and doesn't depend on frame rate.
- It runs and is tested without the game window.
- The two log formats are written down here.

**Event log entry** (append-only, one per thing an NPC learns):

| Field | Type | Meaning |
|---|---|---|
| `id` | string | Unique id of this entry |
| `npc` | string | Who holds the memory |
| `subject` | string | The player or NPC it's about |
| `event` | string | Event type, defined in JSON (`gave_food`, `stole`, …) |
| `time` | integer | Sim tick when it happened |
| `weight` | number | Strength before decay, −1 (bad) to 1 (good) |
| `hops` | integer | 0 if witnessed, +1 for each retelling |
| `source` | string or null | Who told this NPC |
| `origin` | string | `id` of the first-hand entry, so a story isn't counted twice |

Decay is computed when the log is read. Entries are never edited.

**"Why" log entry** (one per decision):

| Field | Type | Meaning |
|---|---|---|
| `time` | integer | Sim tick |
| `npc` | string | Who decided |
| `action` | string | Action id from JSON |
| `score` | number | The winning score |
| `reasons` | list of objects | Each `{factor, value}`, such as `thirst: 0.82` |
| `text` | string | The plain-English line |

### Success criteria (adapted from Verium P1)

- Of 20 random "why" lines, at least 16 explain the action believably.
- After 3 friendly interactions an NPC still remembers the player 7 in-game
  days later, and a single interaction fades in about 2 days.
- A notable event reaches most of the camp within 1–3 days, and minor events
  don't spread camp-wide.
- Requests are varied: no single item makes up more than 40% of them.

## 9. Bosses and the soft ending

### Main bosses

There are 8. **Each world draws a random 5** (a world-creation setting can turn
on all 8). Each has a home that suits it, either a type of settlement or
district, or a wilderness area. Each can be **killed or pacified**, with a
different reward for each path.

| Boss | What it does | Home | Notes |
|---|---|---|---|
| **Swarm Queen** | A fly or bee swarm drawn to flowers, so your masking works against you | A wild meadow or an orchard | |
| **Blight Gardener** | A corrupted bloom whose blight kills flowers and gardens | A greenhouse, park or farmstead | *Kill:* burn it. *Pacify:* graft a healthy cutting. |
| **Drowned** | Poisons the water downstream | A port, flooded district or lake | *Pacify:* purify the source and plant water lilies. |
| **Mimic** | Smells like a living settler | Wanders the wilderness near camps | Found through NPC gossip: "Mara saw Tom at the well, but Tom died last week." |
| **Collector** | Hoards dead survivors' items, your death drops included | A nest in a city | Found through rumours. |
| **Shepherd** | Leads the seasonal migrations | The roads between settlements | Beating it sends future hordes elsewhere. |
| **Hound** | Tracks your sweat trail | Roams the wilderness | *Pacify:* lead it along a long trail of flowers. |
| **Bloated** | A rot giant whose stench cloud draws other zombies | A city or industrial district | Gives off a toxic burst when killed. *Pacify:* soak it in perfume, then plant. |

### Mini-boss

**The Wedding Party:** a half-pacified horde in a town church. *Pacify:*
complete the bouquet ritual. *Kill:* clear the horde. Mini-bosses don't count
towards the ending.

### Fallen bosses

A settler or player with a strong reputation who dies to a zombie can rise as a
unique named boss, shaped by their memories and skills. NPCs who knew them
react. Fallen bosses don't count towards the ending.

### Soft ending

Beating all 5 drawn main bosses (killed or pacified, in any mix) plays the
ending. **The world stays cleared afterwards.** New Game+ (reset the world,
keep your camp) is a later roadmap item.

## 10. Survivor groups and traders (later)

Other groups camp in the wilderness or hold out in settlements, and trader
caravans travel the roads. Gossip spreads your reputation beyond your camp,
which affects trade prices, who joins, and whether groups are friendly or
hostile.

## 11. Multiplayer (later)

Single-player first. Game state lives in sim classes, not in nodes, so a
host-authoritative mode (like Minecraft's built-in server) can be added with
Godot's high-level multiplayer API. A player is just another settler with a
body.

## 12. Architecture

### Folder layout (applied at M0)

```
game/          the Godot project
game/sim/      pure logic: scent, needs, memory, gossip, world generation
game/data/     JSON definitions
game/scenes/   presentation
game/tests/    tests
```

### World generation

It runs in two passes:

1. **Macro layout:** terrain, biomes, where settlements go and how big they
   are, roads and boss homes, as pure, seeded, testable data.
2. **Settlements:** each one is built from templates.

Areas load in chunks as you approach them.

### Tests, CI and saves

- **Tests:** GUT, run headless with
  `godot --headless -s addons/gut/gut_cmdln.gd`. The simulation is test-first.
  World generation is seeded and deterministic, so it can be tested with
  snapshots.
- **CI:** a GitHub Actions workflow running the headless tests, submitted
  through Jarvis's `propose_workflow`.
- **Saves** are serialised from sim state.

## 13. Out of scope and open questions

**Out of scope**

- LLM dialogue
- Voxels (may be reconsidered later)
- A scripted campaign

**Open questions**

- Exact numbers (tuned during development)
- Art direction
- World size presets (2 km across for now) and how densely settlements are placed
  (7-9 hamlets, 3-4 towns and 1-2 cities for now)
- Vehicles or carts for travel
- How the ending is presented (cutscenes or otherwise)
- Whether settlers can be lost permanently

## 14. Roadmap

Each item is done when its condition holds and its evidence shows it. The live
state of each item is in the Jarvis plan "Revival roadmap".

### M0 Foundation

| # | Item | Done when | Evidence |
|---|---|---|---|
| M0.1 | Tag `main` as `legacy-v1`; fresh Godot project in `game/`; delete `Game/`; copy reusable assets into `game/assets/` | The new project opens with no errors and the tag exists | Screenshot of the running empty scene |
| M0.2 | GUT and a headless test command, documented in the README | One command runs a sample test | Test output |
| M0.3 | CI workflow (through `propose_workflow`) | Tests run on every PR | A green check on a PR |
| M0.4 | `sim/` tick loop and save serialisation skeleton | State saves and loads unchanged after N ticks | Test output |

### M1 Player and scent

| # | Item | Done when | Evidence |
|---|---|---|---|
| M1.1 | Player movement, stamina and sweat | Sprinting drains stamina and raises scent | Video of sprinting with the values shown |
| M1.2 | Scent model: sources, masks, wind | Each source, mask and wind effect changes what can be smelled | Test output |
| M1.3 | Scent debug overlay | The overlay draws each scent's reach and wind | Video |
| M1.4 | Zombie scent tracking on a test map | A zombie finds a sweaty player and loses a masked one | Video with the overlay on |

### M2 World generation

| # | Item | Done when | Evidence |
|---|---|---|---|
| M2.1 | Seeded finite wilderness terrain and biomes | The same seed gives the same world | Top-down images of two seeds; test output |
| M2.2 | Settlement placement, roads and a safe spawn | Settlements are spaced apart and scale with distance, with a hamlet near spawn and no city close | Maps of several seeds; test output |
| M2.3 | Building and room templates, city districts | Each settlement size is built from templates | Video walking a town |
| M2.4 | Loot tables and containers | Loot depends on settlement, district and room | Video of looting; test output |
| M2.5 | Doors and barricades | They can be opened, broken and built | Video |
| M2.6 | Wilderness resource nodes: trees, water, wild flowers, herbs, forage | Each can be gathered | Video |

### M3 Survival

| # | Item | Done when | Evidence |
|---|---|---|---|
| M3.1 | Player needs, health and bleeding | Needs rise, can be met, and hurt when ignored | Video with the HUD; test output |
| M3.2 | Inventory and carry weight | A heavy load makes you sweat more | Video |
| M3.3 | Death, rising corpse, natural death, respawn, item recovery | Both kinds of death behave as in section 6 | Video of each |

### M4 Camp and crafting

| # | Item | Done when | Evidence |
|---|---|---|---|
| M4.1 | Snap-grid building anywhere in the wilderness | Walls, floors and zones can be placed and are saved | Video |
| M4.2 | Workstation tiers and data-driven recipes | A workstation unlocks its recipes | Video; test output |
| M4.3 | Perfumery | Each perfume and decoy rot works as described | Video with the overlay on |
| M4.4 | Camp scent footprint | A dirty camp draws zombies and gardens reduce it | Video; test output |
| M4.5 | Weapons and armour (the fighter path) | A zombie can be fought and killed, at a scent cost | Video |

### M5 NPC needs

| # | Item | Done when | Evidence |
|---|---|---|---|
| M5.1 | Headless needs, utility AI and "why" log in `sim/` | A 30-day run completes with no stalls or loops | A "why" log excerpt; test output |
| M5.2 | Settlers in game, with jobs from workstations and zones | Settlers do jobs and meet their needs | Video |
| M5.3 | "Why" overlay and CSV export | Any settler's last decision can be read in game | Screenshot and a CSV sample |

### M6 Memory and gossip

| # | Item | Done when | Evidence |
|---|---|---|---|
| M6.1 | Event log and decay | 3 interactions last 7 days; 1 fades in about 2 | Chart of memory strength |
| M6.2 | Gossip propagation | Notable events spread in 1–3 days; minor ones don't | Chart of gossip reach |
| M6.3 | Reputation, requests, joining and leaving | Settlers join and leave on reputation, with a soft cap around 10 | Video; test output |
| M6.4 | Check against the Verium P1 success criteria | Each criterion has a measured result | A findings write-up |

### M7 Flowers in the dead

| # | Item | Done when | Evidence |
|---|---|---|---|
| M7.1 | Subdue, plant, bloom | A planted zombie blooms after a few days | Video |
| M7.2 | Bloomed dead's masking aura | Standing near one hides your scent | Video with the overlay on |
| M7.3 | Settlements and districts turning into gardens | Enough blooms turn a place into a garden, shown on the map | Before and after screenshots |
| M7.4 | NPC reactions | NPCs grieve and remember someone they knew | "Why" log excerpt and video |

### M8 Bosses

| # | Item | Done when | Evidence |
|---|---|---|---|
| M8.1 | Boss framework: random 5 of 8, homes, kill and pacify, soft ending | A placeholder world can be finished both ways | Video; test output |
| M8.2 | Swarm Queen | Can be killed or pacified | Video of both |
| M8.3 | Blight Gardener | Can be killed or pacified | Video of both |
| M8.4 | Drowned | Can be killed or pacified | Video of both |
| M8.5 | Mimic | Gossip leads to it; can be killed or pacified | Video of both |
| M8.6 | Collector | Rumours lead to it; can be killed or pacified | Video of both |
| M8.7 | Shepherd | Can be killed or pacified, and hordes change route | Video of both |
| M8.8 | Hound | Can be killed or pacified | Video of both |
| M8.9 | Bloated | Can be killed or pacified | Video of both |
| M8.10 | The Wedding Party mini-boss | Ritual and combat paths both work | Video of both |
| M8.11 | Fallen bosses | A dead settler with a strong reputation rises as a named boss | Video; test output |

### M9 World pressure

| # | Item | Done when | Evidence |
|---|---|---|---|
| M9.1 | Day/night | The cycle changes light and behaviour | Video |
| M9.2 | Seasons | Each season changes sweat, flowers, scent and water as described | Screenshots; test output |
| M9.3 | Hordes and migrations along roads | A horde travels a road and can be drawn to camp | Video |
| M9.4 | Difficulty rising over time | Later days are measurably harder | Chart |

### M10 Survivor groups and traders

| # | Item | Done when | Evidence |
|---|---|---|---|
| M10.1 | Survivor groups and traders | Caravans travel roads, and reputation changes prices and attitude | Video; test output |

### M11 Later

| # | Item | Done when | Evidence |
|---|---|---|---|
| M11.1 | Host-authoritative multiplayer | Two players share one world | Video of both screens |
| M11.2 | New Game+ | A new world starts with the old camp | Video |
