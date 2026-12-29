# The mobility plan: bugs on every surface

Goal: bugs walk, form up and fight on the ground, on walls, on roofs, under ceilings and along wires, turned to match
the surface they stand on, without giving up the band plan's budget (docs/band-plan.md: 300,000 bugs, phones).

What it's for: terrain tactics. A ranger platoon on a rooftop over an alley. A shield platoon holding the alley that
leads to an objective. A general pushing his swarm up a few wires to take the clump next to an objective, a stream of
bugs crossing each wire like ants. In the lore the wires are the Telhi's air sidewalks, how they get to their homes.

Every number here is a first guess, to be replaced by measurements. Studs, as in the band plan.

## Where we are

Step 0 is in (`src/server/Nav.luau`, 2026-12-17): a 2D grid of 4-stud cells built when the map loads. Solid parts over
4 studs tall block, so clumps are walls and the gaps between them chokepoints. Blocks path round them (A*, capped per
tick), single bugs slide along them, and loose waves follow a distance field to the stash. Bugs still live at y = 0.

Step 1 is in (`src/shared/Surfaces.luau`, 2026-12-17): surfaces, covered cells, links and Terrain heights, made on the
server (World.build) and on every client (`SurfaceView.client.luau`), which checks its surfaces match the server's
(a checksum the server puts on the Map) and, with `Config.ShowSurfaces` in Studio, draws them. Faces covered
everywhere (a home's bottom on the ground) give no surface. Every part is read as a box, wedges and meshes included.
Only grounded parts count (loose ones move under physics), so World.build anchors every part of the battle map
first: GlassView's fortress and towers were loose, so nothing could climb them.

Measured on Glassview outskirts: 9,887 surfaces and about 55,000 links from 1,856 parts, in about 800 ms on the
server and about the same on a client. That answers the open question below: clients can make them. But clients
can't read the parts themselves: Roblox sends a turned part's rotation rounded, and clumps are turned at random, so
a few links near the tolerance came out differently. So the server sends its box list once on join (60 bytes a
part, about 110 KB here) and both sides make the surfaces from it.

Step 2 is in (2026-12-17): every bug and block has a surface `s` (0 is the ground). On the ground a bug's `x, z` stay
world `x, z`, so all of today's movement code is right as long as every unit is a ground unit; on any other surface
they're its `u, v` (`Surfaces.frame` turns either into a world CFrame). Packets carry the `onto` and `ontoB` sections
and live heights in half studs. Clients stand bugs on their surface, at the Terrain's height and turned to its slope,
and roll a bug to its new up over 0.15 s when it crosses onto another surface. Two shortcuts: the surface goes out
with every record of a bug off the ground, not only on change (so clients remember nothing), and sprites and
flipbooks still face the camera. Nothing changes surface yet, so it plays as before; step 3 is the first to move
bugs off the ground.

Step 3 is in (`src/server/Climb.luau`, 2026-12-17), with one change to step 2: a bug's `x, z` are now always its
world `x, z`, and a bug off the ground also has `u, v`, its spot on its surface (sent in its live record's `x, z`), so
targeting, generals and the snapshot grids work on climbing bugs unchanged. A climber whose step runs into a wall
(a blocked Nav cell on the ground, a covered cell on a roof) climbs the wall standing there. With no routes yet (step
4) it steers toward its goal along the surface, and where the goal is behind the surface, up it, so it goes up and
over a clump and down the far side. Edges carry it on through their links, at the speeds in section 3. A knocked bug
on a surface falls off (thrown out from a wall) and takes 1 damage for every 10 studs of its fall. Shortcuts: a
falling bug lands on the ground, not a roof below it; bugs off the ground bump no one; heroes don't take fall damage
yet (step 9).

Step 4 is in (`src/server/Routes.luau`, 2026-12-17), for the stash. Every link is a portal, and when the map loads each
gets its cost to the stash: where it touches the ground, Nav's ground distance from there; then out over walls, roofs
and undersides by a Dijkstra, each leg its distance over the speed on that surface (section 3). A climbing wave bug on
the ground takes the walk round unless walking to a wall's foot within 32 studs plus that portal's cost saves 8
studs; on a surface it heads just past the portal with the least distance plus cost, skipping portals whose way on
comes back across that surface (they only tie), and going back down only if that saves 8 too. Ground units never use
it. On GlassView outskirts: 55,085 portals costed in 251 ms.

Step 5 is in (2026-12-17). Every part named `Wire` or `Pole` is a wire surface: a line along its longest side, 0.2
studs wide, its normal as near world up as it goes, the stretch inside a solid (a wire starts inside its home) cut
off. Only its ends link: to the roof or wall it comes out of, to its pole's top, and a pole's foot to the ground.
Poles are no longer solids for surfaces (Nav still walks round them). Bugs on a wire move only along it at 0.8x, single
file: one waits behind the bug ahead going its way. A bug gets on where its route's goal is a wire's end (Routes aims
there), from within a stud on a roof or wall, or from the ground within 6 studs of a pole's foot (Nav keeps bugs that
far off it), so it jumps that gap. Routes costs wires like any surface. GlassView outskirts: 10,130 surfaces (243
wires and poles), 55,819 links. Shortcuts: a bug coming the other way passes through; the single file only holds for
bugs that step every tick; clicking a wire in Strategic View sends bugs below it, not onto it; blocks' time across a
wire (members times spacing) waits for step 7.
Shortcuts: only the stash has a field, so blocks' routes to any goal (the A* over portals in section 4) wait for step
7, when blocks can stand on surfaces; a leg across a surface is a straight line, through covered cells; Nav's
distance counts a diagonal step as one cell, so it runs short and the choice leans to walking round.

Step 6 is in (2026-12-17). Bugs' reach and aggro are 3D: each live bug's feet height (`b.py`) is worked out once a
tick, and a numbers member's from its place. A bite needs the two on the same surface or on two linked across an
edge (`Surfaces.touching`); a shot needs a clear line (`Surfaces.clear`, a walk every stud through the solids'
buckets the surfaces were made with). Both are checked when a bug is about to swing, not every tick; a bug that can't
hit closes in for a second. Shooters firing down get `range × (1 + 0.5 × min(1, drop / 20))`, bugs and shooting blocks
alike (a block's drop is its front rank's). A knocked bug flies in 3D: it stops at a solid at its height (so it can
sail over a low one) and lands on the first roof under it (`Surfaces.below`), its fall damage counted from there. That
ends step 3's shortcut of landing on the ground. A hero's strike reaches 3 studs above or below its blade (or its
root's height). Shortcut: bugs off the ground still bump no one.

Step 7 is in (2026-12-17). A block's `s` is the surface its front rank's centre stands on, with `u, v` and its
facing `ufx, ufz` along it; `cx, cz` stay world x, z (as for bugs in step 3), so generals, bands and grids read it
unchanged. Members are placed by `Surfaces.place`, shared by server and clients: ranks on the surface's plane, single
file on a wire, and a rank past an edge carried over it (`Surfaces.wrap`, at most two edges). A block of climbers
sent onto a surface (`ts`) gets a route by an A* over the portals (`Routes.route`, its legs costed per surface, a
wire's also members × spacing over its speed, capped at 4,000 portals a tick) and follows it, its front stepped like
a climbing bug (`Routes.steer`). Its record goes out on its surface (`x, z` its `u, v`, facing along it) and again each
time it crosses onto another: the event per portal of section 8. Clients lay slabs in the surface's plane. On a wire,
band 4 fights with the front member only. Shortcuts: a block's route starts from the ground only within 48 studs
of its goal (it walks nearer first) and climbs once; a block with a ground goal walks round clumps, never over;
slabs don't bend over edges; band 5 (Lanchester) and band 6 regiments have no terrain.

Step 8 is in (`src/server/Tactics.luau`, 2026-12-17). After each general's orders: climbing shooter blocks take the
nearest free roof (6 studs a side, 4 high) within 30 studs of where their general put them and hold it while it
stays within 45; during an Onslaught objective (`Bugs.objective`, set by Director) the stash's General sends its shield
blocks (Armored units, now formed apart from shooters and melee) to the alley on the way from the nearest enemy block,
the narrowest point within 80 studs of the objective where the open ground across the way is 24 studs or less; and
the attacking army whose line is nearest the objective sends two climbing melee blocks from its queues onto the roof
by it, by wires where those are the quick way. Shortcut: roofs are a walk over the list, per shooter block.

Step 9 is in (2026-12-17), with one change to section 9: no ControllerManager. Its ground controller still falls
under world gravity on a wall, so it needs a hold of its own anyway. Instead a climbing hero that walks into a wall
(a ray ahead hitting a wall surface, `Surfaces.find`) or steps onto a wire's end is held on the surface by an
AlignPosition and an AlignOrientation (the Humanoid standing aside), stepped by the same `Climb.step` as bugs (now in
`src/shared`), its up the surface's normal (`src/client/HeroClimb.client.luau`). Since
2026-12-28 the camera tips all the way over with the surface (`HeroArm.up`), so a wall works like a floor: forward goes
up, back goes down, at full walking speed. Up on a roof or back
on the ground the Humanoid walks it again; jump to leap off. Heroes take fall damage (`HeroBody.falls`, a ray down at
10 Hz; the client tells the server when it's on a surface). AI heroes path round clumps on Nav's grid instead of
straight MoveTo lines. Shortcuts: AI heroes don't climb; a hero on a surface bumps no bugs. Tried in Studio (2026-12-17): Kett walks
up GlassView's fortress wall and onto its roof.

## 1. Surfaces

A **surface** is a flat rectangle bugs can stand on, or a line for a wire. They're made from the map once, when it
loads, on the server and on every client alike, so both agree on every surface's id without sending them.

| Field | What |
|---|---|
| `id` | u16, in the order they're made from the map (the same everywhere) |
| `kind` | ground, roof, wall, under (a ceiling or underside), wire |
| `cf` | CFrame of its corner: X and Z run along it, Y is its normal (straight out of it). A wire's X runs along it |
| `w, d` | its size along X and Z (a wire: its length, and `d` = 0) |
| `cells` | its own small grid of open and blocked cells (the 2D grid of step 0, per surface) |
| `links` | its edges: for each stretch of each edge, the surface and edge it carries on to |

**Made from parts.** Every solid part gives up to six faces: its top is a roof, its sides walls, its bottom an under.
The map's Ground is one big ground surface. A face pressed flat against another part (a home sitting on a home) is
covered there: those cells are blocked on both faces, so bugs don't walk between two homes. Parts too small to stand on
(under 2 studs a side) give no surface. Wires (the clump parts named `Wire`) become wire surfaces.

**Links** are found by testing each face's edges against the other faces near it:

- **Corners round a part** (wall to roof, wall to wall): two faces of the same part sharing an edge.
- **Corners into a part** (ground to wall, roof to the wall of a home stacked on it): an edge lying along another face.
- **Wire ends**: a wire's two ends join the roof or wall it touches and the top of its pole.

**Roblox Terrain.** Some maps use it. Terrain has no faces to read, so it's sampled instead: a ray straight down every
cell (4 studs) gives the ground surface a height per cell, and its normal from the heights around it. Bugs on Terrain
stand at that height and turn to that slope. A map with a `Hills` value (GlassView; `src/shared/Hills.luau`) isn't
sampled: its Terrain is painted from those heights, and the server and clients read the same ones. Slopes steeper than 60 degrees count as walls (climbable by climbers,
section 3). Overhangs and caves in Terrain aren't covered by a height grid: they wait for a later step.

## 2. Where a bug is

A bug is `surface, u, v` (its spot along the surface's X and Z), plus `h`, its height off the surface while it jumps or
is knocked back. Its world position is `surface.cf * (u, h, v)`, and its "up" is the surface's normal.

**Moving stays 2D.** `Bugs.step` moves a bug in `u, v` exactly as it moves `x, z` today, hitboxes and all. Stepping past
an edge looks up that edge's link and carries the bug onto the next surface, its `u, v` mapped across the corner.

**Hitboxes across surfaces.** The hit grid holds bugs by world position in 3D cells (`HIT` studs), so two bugs on either
side of a corner still bump.

**Falling.** A bug knocked off a wall or roof, or one on a ceiling that can't hold on, leaves its surface: it flies in
world space (as knockback does today) and lands on the first surface below it, taking 1 damage for every 10 studs it
fell (armor doesn't cut it). Heroes take the same.

## 3. What each unit can climb

It comes from the unit's **keywords** (`src/shared/Keywords.luau`, in place since 2026-12-17). Every unit and hero has
exactly one type, one size, and any roles:

- **Types:** Insect, Mammal, Robot, Reptile, Mollusk.
- **Sizes:** Small, Medium, Large, Huge, Gargantuan, Kaiju.
- **Roles:** Armored, Heavily Armored, Sieger, Gunner (medium-ranged), Runner (pulls away to recharge after attacking; a
  Gunner Runner repositions instead), Sniper, Artillery, Cavalry, Shocktroop, Mortar, Monstrum (a wild animal, without the human mind of the Telhi).

**Insect, Reptile and Mollusk units climb every surface:** walls, roofs, undersides and wires (`Keywords.climbs`). Mammals and
Robots stay on the ground and on roofs they can step onto (a step of up to 1 stud), so a clump is a wall for them and a
chokepoint for everyone they escort. Every unit today is an Insect, except the War Snail (a Mollusk), so for now every unit climbs.

| Surface | Speed (first guess) |
|---|---|
| ground, roof | 1x |
| wall | 0.6x |
| underside | 0.4x |
| wire | 0.8x, single file |

Sizes are there to build on: a Huge unit on a wire, or a Kaiju on a roof, will likely need its own rules.

## 4. Paths

**Inside a surface**, a path is step 0's A* on that surface's cells.

**Across surfaces**, the general paths over a graph of **portals**, the stretches of edge where one surface links to
another, made once when the map loads. A* over portals, costed by distance over the unit's speed on each surface it
crosses, gives a route: a list of `(surface, entry, exit)` legs, and inside each leg an A* on its cells.

- **A unit only uses portals it can cross.** A ground unit's graph is the ground and what it can step onto, which is
  step 0's grid again.
- **Wires are narrow portals.** A wire carries one file of bugs, so a block's time across it is its members times their
  spacing over its speed. The cost tells a general that one wire is slow for a big block and five wires are fast.
- **Searches are cheap because they're rare.** As in step 0, a block keeps its route until its goal moves to another
  portal region, and the A* work is capped per tick.

## 5. Blocks on surfaces

A block's front-rank centre is a surface spot too: `surface, u, v`, and its facing `fx, fz` is in that surface's
`u, v`. Members are laid out in ranks on the surface's plane, as today. A rank that runs past an edge carries on over
it through the link, so a block can stand wrapped round a roof's edge. Server and clients both work out each member's
place from the block and the shared surfaces, so a member going live or back to numbers still doesn't move.

**On a wire** a block's ranks become a single file along it: member `i` stands `i × spacing` behind the front.
That's the ants-on-a-wire look, and it's also why a wire is a bad place to be caught.

## 6. Fighting on surfaces

- **Reach is 3D.** Melee range and aggro are measured between world positions, not across the ground.
- **No hitting through solids.** A melee hit needs the two bugs on the same surface, or on surfaces linked across one
  edge (a bug on a roof hits one climbing over its edge). Shots need a clear line: a ray against the map's parts, in a
  coarse 3D grid made at load. Checked when a bug picks its target (half the bugs per tick, as now), not every hit.
- **High ground.** Shooters firing down get more range: `range × (1 + 0.5 × min(1, drop / 20))` (a first guess).
  Bugs below shooting up get no bonus, and climbing toward a roof under fire is slow (section 3). That's the rooftop
  ranger platoon's edge.
- **Knockback off a ledge.** A hit that knocks a bug off a roof or wall drops it (section 2), so heroes' knockback is
  stronger up high.
- **Fights between numbers (bands 4 to 6).** Block math and Lanchester stay as they are. A block on a wire fights with
  its front member only. A shooting block's high-ground bonus is its front rank's drop.

## 7. Turning to match the surface

**On the server** nothing extra: a bug's up is its surface's normal.

**On the network** records keep their sizes. A live record's `x, z` become `u, v` on its surface, and its height byte
moves to half studs, because a bug knocked off the top of a tall clump falls further than today's 64-stud limit. The
surface itself goes out only when it changes, in a new packet section:

| Section | Bytes each | When |
|---|---|---|
| `onto` | 4: u16 bug id, u16 surface | a live bug crosses an edge (and for every live bug a client sees for the first time) |
| `ontoB` | 4: u16 block id, u16 surface | a block's front crosses an edge (and in its first full record) |

Adding a u16 surface to every record instead would cost about 10% more at the band plan's packed front (its
section 6): about 57 KB/s against the 50 KB/s budget it already sits at. Sent on change, it costs only the crossings,
and most bugs stay on one surface for seconds at a time.

**On clients** a bug's model is turned so its up matches its surface's normal and its front its heading on that
surface. Crossing an edge, the turn is blended over 0.15 seconds, so bugs visibly roll from a wall onto a roof. Sprites
and flipbooks (the far render tiers) are turned the same way; regiment cards stay flat.

## 8. The bands

- **Bands 2 and 3** (live bugs): sections 2 and 6, all of it.
- **Band 4** (block math): as today, a block now on its surface.
- **Band 5** (formulas per event): a march is a route of straight legs, so a block's position stays a formula per leg,
  with one event queued per portal it reaches.
- **Band 6** (regiments): a regiment marches the cheapest route for its slowest unit's mobility. Regiments fighting
  regiments stay Lanchester, with no terrain.

## 9. Heroes

Heroes have keywords too, and climb by the same rule: an Insect, Reptile or Mollusk hero walks on walls, undersides and wires
like its bugs do. Every hero today is an Insect.

That's the biggest change on the hero side. A hero is a Roblox character walked by a Humanoid, and a Humanoid only
stands upright. Wall walking needs a character controller whose "up" can turn: Roblox's ControllerManager (with
its ground and climb controllers) has an `UpDirection` for this. `HeroBody.luau` moves onto it, and the client
turns the camera and controls to match the surface the hero is on. A hero's surface comes from the same surface table
as the bugs' (a ray from the hero along its own down).

They hit bugs by 3D distance (section 6), so a hero on a roof reaches the bugs climbing over its edge, and bugs reach a
hero on a roof by climbing up or by shooting it. AI heroes path over the same surface graph as generals (section 4)
instead of Roblox's PathfindingService, which only knows upright walking.

## 10. Build order

1. **Surfaces from the map**, on server and client, with a debug view in Studio that draws each surface and its links,
   and Terrain sampled into the ground's heights. Measure: how many surfaces and links Glassview outskirts makes, and
   how long making them takes.
2. **Bugs on surfaces**: `surface, u, v` in `Bugs.step`, the `onto` sections, and clients turning bugs. Every unit is
   still a ground unit, so nothing plays differently yet.
3. **Climbing**: `Keywords.climbs`, links crossed in `Bugs.step`, falling and its damage.
4. **Routes across surfaces**: the portal graph and the generals' A* over it, costed per mobility.
5. **Wires**: wire surfaces, single file, wire costs.
6. **Fighting in 3D**: reach, sight checks, high ground, knockback off ledges.
7. **Blocks on surfaces**: ranks laid out on surfaces and wrapped over edges, and the band 4 to 6 changes.
8. **Generals' tactics**: holding roofs with shooters, sending shields to alleys before objectives, pushing up wires.
9. **Heroes on surfaces**: HeroBody on ControllerManager, camera and controls that turn with the surface, AI heroes on
   the surface graph.

## Open questions

- Answered 2026-12-17: Insects, Reptiles and Mollusks climb everything (section 3), falls deal 1 damage per 10 studs (section 2),
  heroes climb by the same keywords (section 9), and some maps use Roblox Terrain (section 1).
- Answered 2026-12-17: a full map makes about 10,000 surfaces, and clients can make them at load in under a second,
  from the server's box list (see "Where we are").
