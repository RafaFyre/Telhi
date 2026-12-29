# The band plan: six bands, instancing and block battles

Goal: 300,000 bugs in one battle, playable on phones, with 12 heroes on the server.

Every number here is a first guess, to be replaced by measurements (build step 0). Studs are measured flat (x, z).

## The bands at a glance

A bug's **look** comes from its distance to *your* camera (each client decides). Its **AI** comes from its distance
to the *nearest* hero (the server decides, since it runs one battle for everybody). Every edge has a margin: a bug
moves to a closer band at the edge's distance and back out only past edge + margin, so nothing flickers at the line.

| Band | Range (enter / leave) | Look | AI | What's sent |
|---|---|---|---|---|
| 1 | the player | the hero | the player | as now |
| 2 | 0-50 / 60 | full rigs, up to a server-shared cap | live bug | bug record, 10 Hz |
| 3 | 51-120 / 140 | bug meshes | live bug | bug record, 2 Hz |
| 4 | 121-300 / 330 | bug meshes near, block meshes past the mesh cap | block math, 1 Hz | block record, 0.5 Hz and on new orders |
| 5 | 301-1,000 / 1,100 | low-poly block meshes | path and fight formulas, per event | block record on new orders; counts in steps of 4, at most every 5 s |
| 6 | 1,000+ | one card per regiment | wing formula, per event | regiment record on change, refresh every 30 s |

## 1. Blocks are the truth

Every bug belongs to a block, always: enemy armies, Carnage, Onslaught camps, the General's creeps and each hero's
creeps. Comrades makes platoons, and the stash's creep waves fill platoons. A bug outside a block (a hero's loose
creep today) becomes a block of one.

A block (new `src/server/Blocks.luau`):

| Field | What |
|---|---|
| `id` | u16, 65,535 blocks = 1.3 million bugs |
| `army` | the army (or hero) it belongs to; its general gives the orders |
| `kinds` | 20 bytes, each member's kind (platoons mix gunners and swords) |
| `hp` | 20 numbers, each member's HP; 0 = dead |
| `x, z, fx, fz` | centre of its front rank, and facing |
| `vx, vz, t0` | velocity and the server time it was set: position = start + velocity × (now − t0) |
| `order` | see section 5 |
| `state` | forming, marching, fighting, routed |
| `band` | 2-6: the closest any hero has it (section 2) |
| `live` | which members are live bugs right now (bit mask) |

Members stand in ranks of `Config.Field.files` (10) across, `spacing` (2.5) apart. Member *i*'s place is fixed by its
slot: file `(i − 1) % 10`, rank `(i − 1) // 10`, plus a small jitter from a hash of (block id, i). The server and every
client work out the same places from the block alone, so a member can go live or back to numbers without moving.

## 2. Which band each block is in (server, 2 Hz)

- **A grid of heroes.** Twice a second, the server puts the heroes (12 at most) in a grid of 300-stud cells. Each block
  checks only the cells around it for the nearest hero, then takes its band from the table, with the margins. The
  blocks are spread over the ticks (`id % 5`), so each tick checks a fifth of them.
- **Band 6 is per wing.** A wing army whose every block has been past 1,100 studs from every hero for 10 seconds
  merges into one regiment (section 4). A hero coming within 1,000 of the wing's front splits it again.

## 3. Live bugs: bands 2 and 3

### Bringing members to life

- **What makes a member live.** It's in a block in band 2 or 3 that has a free share of the **live cap**: 2,500 server
  wide (what `Bugs.step` holds at 10 Hz; to measure).
- **Sharing the live cap evenly.** Each hero gets `2,500 / heroes` and fills it with the members nearest it first.
  Whatever a hero leaves unused goes to the others. A member near two heroes counts once.
- **The rate limit.** At most 150 members go live a second, nearest first, and 150 go back. A live member keeps its HP
  both ways.
- **Inside 120 studs but past the cap.** The member stays numbers. It's drawn the same, so nobody sees the
  difference.

### What a live bug does

- **It follows its block's order** (section 5) and runs in `Bugs.step` as bugs do today: walking, hitboxes, knockback,
  hits, shots.
- **It never scans the area for a target.** It takes the nearest *living* member of the block it was ordered to attack
  (20 at most), or the hero it was ordered at.
- **Mixed fights.** If the member it's fighting isn't live, the hit lands on that member's HP in the block. If a whole
  block of numbers is fighting live bugs, block math (section 4) deals its damage to the live bugs as hits.
- **Heroes hit the numbers too.** A hero's swing, shots and abilities (Smash reaches 100 studs) hit live bugs and also
  block members inside the area, through a grid of blocks (60-stud cells), at those members' places.

### Band 2's render cap, shared out by the server

- **The player's setting.** "Nearby detail", 30 to 150, defaulting by device (phone 40, PC 100). It's sent to the
  server.
- **The server's budget.** 1,200 bugs on 10 Hz updates in all (12 × 100). Each player gets `min(setting, 1,200 /
  players)`, and whatever a player leaves unused goes to the others. The server sends each player 10 Hz records for
  exactly that many of their nearest live bugs, and the client draws exactly those as full rigs. So the server's
  cap is a real limit: it's the bandwidth for 10 Hz records.
- **Band 3.** The rest of a player's live bugs within 120 studs get records at 2 Hz.

## 4. Numbers: bands 4, 5 and 6

### Band 4: block math, once a second

Each block in band 4 that is fighting steps once a second, spread over the ten ticks (`id % 10`).

- **Melee.** A block in contact with its target, `f` of its front rank alive, deals:
  `f × damage × Rules.damage factor (its ap vs the target's armour)` per second, times
  `(1 + its We Hold Here bonus)`. It lands on the target's front-rank members first, then the next rank.
- **Shooters.** A block's shooters in range fire
  `alive shooters × damage × 0.6 hit share / attackCooldown` a second at their ordered block. Each second the server
  also sends "block A shot n shells at block B", so clients draw a volley (at most 12 tracers).
- **Moving.** Its position follows `vx, vz` from `t0`; a new order resets them (section 5).
- **Rout.** A block that loses half its members within 30 seconds routs: it retreats to its army's line, as Field's
  relief does today.

### Band 5: formulas, worked out per event

Nothing in band 5 steps on a timer. The server keeps a queue of events, sorted by time (a binary heap):

- **Marching.** An order gives a block its velocity once. Its position at any time is a formula. One event is queued:
  when it arrives, or when its path first comes within contact of an enemy block's path, whichever is sooner.
- **Fighting.** Two blocks meeting in band 5 fight by Lanchester's square law. With `a` and `b` the damage per second
  each side's bug deals over the other side's HP per bug:
  `A(t) = A0·cosh(kt) − √(b/a)·B0·sinh(kt)`, with `k = √(ab)` (B the same way round).
  The server solves once for when one side falls to half (bisection, about 30 steps) and queues that as the event.
  Members' HP are cut in proportion when it fires, or when the block changes band.
- **Cost.** It grows with events, not with bugs or ticks. 100,000 bugs marching in order cost a few events each.

### Band 6: regiments

- **A wing becomes one regiment.** Its front line (two end points), a count, an HP pool and its slowest kind's speed.
- **Fighting.** Two regiments that meet fight by the same Lanchester law, scheduled the same way. A regiment falling
  to 60% routs its wing, as Carnage's retreat rule does today.
- **Splitting again.** It splits back into blocks laid out from its seed, with losses shared evenly, and every member's
  HP set to the pool's average.

## 5. Generals give the targets

Bugs stop searching for targets on their own. Generals do it for their blocks.

- **Thinking.** Each general thinks once a second, staggered across the armies. A hero is the general of its own
  creeps (Rally and Follow already are orders).
- **The map it reads.** A grid of the enemy's blocks in 40-stud cells: count, kinds and strength (alive × damage).
  It's built once a second per side, not per general.
- **Orders.** One small record per block, re-issued only when it changes:

| Order | Fields | Meaning |
|---|---|---|
| move | `x, z, fx, fz` | go there, face that way |
| attack | `block id` or `hero` | close on it and fight it |
| hold | `x, z, fx, fz` | stand, fight what comes within reach |
| relieve | `block id` | take a worn front block's place (Field does this today) |
| retreat | `x, z` | fall back without fighting |

- **Assigning targets.** A front block gets the nearest enemy block in its own file's lane (a lane is `Field.PITCH`
  wide, straight ahead). If its lane is empty, it gets the nearest enemy within 80 studs. A hero inside a lane counts
  as a target worth `hero hp / 20` blocks, so a few blocks go for a hero, not the whole line. Shooters take the
  strongest enemy block or hero in range. The Swarm's own heroes are targets the same way, and a line that sees no
  enemy marches on a hero nearer than any block or its goal.
- **What's left in `Bugs.step`.** Only live bugs, choosing among 20 members. Its 3×3 grid scan for the nearest enemy
  goes; the hitbox grid stays.

## 6. The network

All snapshots go in one packet per player per tick, on the existing `RemoteEvent` (`BugNet`). Each packet's header
carries the server time.

| Record | Bytes | Layout | Sent |
|---|---|---|---|
| live bug | 14 | today's 11, plus u16 block id and u8 slot (so a client hands it over to the layout at the right place) | band 2 at 10 Hz, band 3 at 3 Hz, only to players it's in band 2 or 3 for |
| block | 16 | u16 id, u8 army, u8 alive count, u8 kind, u8 second kind (0 none), i16 x, i16 z (quarter studs), i8 vx, i8 vz (quarter studs a second), u8 facing (256 steps), u8 state, u16 ms since the header's time | see the trims below |
| regiment | 18 | u16 id, u8 army, u24 count, i16 × 4 front line ends, i8 vx, i8 vz, u8 state, u16 ms | on change, refresh every 30 s |
| volley | 6 | u16 from block, u16 at block, u8 shells, u8 kind | per second, for blocks within 300 studs |

- **Dead reckoning.** Clients move blocks and regiments from their velocity between records, so a block marching
  straight needs no record until its order or speed changes.
- **Ids.** Bug ids (u16) are only for live bugs, a few thousand, so 65,535 is plenty. Blocks have their own u16 ids.

### The trims

A full 300,000 battle (15,000 blocks) has far more blocks near a player than a small one. The ring from 300 to 1,000
studs covers most of the field, and next to the front band 4 can hold 1,500 blocks. These rules keep it in budget:

1. **Band 3 at 3 Hz** (not 5). Clients already glide bugs between records.
2. **Band 4 at 0.5 Hz** (not 1), plus at once whenever a block gets a new order or speed, so turns and charges don't
   lag.
3. **Band 5 counts in steps.** A fighting block loses members every second, so "send on change" would mean every
   second. Instead its alive count is sent only when it crosses a step of 4 members (20, 16, 12...), and at most once
   every 5 seconds per block. New orders and speeds still go at once.
4. **Refresh every 30 seconds** (not 10) for band 5 blocks and band 6 regiments, staggered by id so they don't all go
   in one tick. The refresh only fixes drift; dead reckoning does the work.

### Bytes per player, at the front of a full 300,000 battle

Assumes 12 heroes, 15,000 blocks on a field about 2,400 × 1,000 studs (a block per 160 square studs on average).

| What | Count near one player | Before the trims | After |
|---|---|---|---|
| Band 2 | 100 bugs (1,200 / 12) | 14 KB/s at 10 Hz | 14 KB/s |
| Band 3 | 100-300 bugs | 7-21 KB/s at 5 Hz | 4-13 KB/s at 3 Hz |
| Band 4 | 400-1,500 blocks | 6-24 KB/s at 1 Hz | 3-12 KB/s at 0.5 Hz |
| Band 5 | about 10,000 blocks | 20-30 KB/s | 8-10 KB/s |
| Band 6 and volleys | dozens of regiments, about 300 shooting blocks | 2-3 KB/s | 2-3 KB/s |
| **Total** | | **50-95 KB/s** | **about 31-52 KB/s** |

- **The budget is 50 KB/s per player** (roughly what Roblox is comfortable with). The worst case, a packed front,
  sits right at it. A player away from the front sees fewer bugs in bands 3 and 4, and sits well under it.
- **For the whole server** that's about 0.4-0.6 MB/s out to 12 players.
- **If the front still runs over,** the next trims, in this order: band 4 records without facing and state when only
  the position moved (10 bytes instead of 16), then band 3 at 2 Hz, then the band 2 budget down from 1,200. (The first two are done, and the PC default for Nearby detail is 60.)
- **Not known yet:** whether Roblox compresses buffers sent over a RemoteEvent. If it does, all of this drops. Step 0
  logs bytes per player so these become measurements.

## 7. Drawing (BugView)

Every look is drawn from pools of parts made once and reused (no `Instance.new` per bug), and moved with
`BulkMoveTo`.

- **Band 2: full rigs.** As today (BugAnim), exactly the bugs the server picked for this player.
- **Band 3 and near band 4: bug meshes.**
  - **What:** one MeshPart per bug, one mesh per kind and team, baked from its rig in Blender. Roblox batches identical
    MeshParts into one instanced draw.
  - **Cap:** 1,500 on a phone, 4,000 on a PC. Past it, the farthest drop to block meshes.
  - **Animation:** procedural, with no limbs. Walking bobs (`BOB`), leans forward and sways with the stride; an attack
    lunges 0.4 studs forward and back over `Config.AttackWindup` × 2; a hit flashes as today.
  - **Updates:** every frame, moved toward the record's position.
- **The rest of band 4, and band 5: block meshes.**
  - **What:** one MeshPart showing a whole block of 20 in its ranks, per kind and team, in three versions: standing,
    marching and fighting (scattered). Plus a low-poly version for band 5.
  - **Worn blocks:** a block mesh always shows a full block (shortcut: no worn versions yet). A block down to a
    quarter of its members or fewer draws as bug meshes instead, if the cap has room.
  - **Updates:** band 4 at 15 Hz, band 5 at 3 Hz, gliding along the block's velocity.
- **Band 6: cards.** One camera-facing Part with a Decal per regiment, painted with a crowd and the team's colour,
  stretched along its front line. Updated once a second.
- **The handover.** A member going from live bug to numbers, or a bug mesh to a block mesh, is drawn at its slot's
  place (section 1) in both looks, so nothing jumps.
- **Assets to make:**
  - per kind and team: a bug mesh, a low-poly mesh, and three block meshes
  - one crowd card per side
  - MeshParts can't change their mesh while the game runs, so each version is a ready-made MeshPart, kept in
    `ReplicatedStorage.Shared.Models` and cloned into the pools

## 8. Settings

- **Nearby detail** (the band 2 cap, 30 to 150): sent to the server, which has the final say (section 3).
- **Model distance** (the bug mesh cap: Low 1,000, Medium 2,500, High 4,000): client only.

## 9. What changes where

| File | Change |
|---|---|
| `src/server/Blocks.luau` (new) | the block store, bands, block math, event queue, regiments, Lanchester |
| `src/shared/Rules.luau` | Lanchester solve and the block melee and volley formulas, with self-checks |
| `src/server/Bugs.luau` | live bugs only; going live and back; targets from orders; hits on block members |
| `src/server/Field.luau`, `General.luau` | attack orders and lane targeting; heroes as targets |
| `src/server/Director.luau` | spawns blocks, not bugs; Carnage and Onslaught matches spawn whole armies as blocks (no `fieldCap` needed) |
| `src/server/Abilities.luau`, `Main.server.luau` | hits and abilities reach block members; Comrades and creep waves fill platoons |
| `src/shared/BugNet.luau` | the four record types |
| `src/client/BugView.luau` | bands, pools, bug meshes, block meshes, cards, dead reckoning |
| `src/client/Settings.client.luau` | the two settings |

## 10. Build order

Each step has a check that says it's done.

0. **Baseline.** `/stress` at 2,000, 5,000 and 10,000 on a PC and a phone: server ms a tick, client FPS, bytes a second.
   Also: how many MeshParts a phone moves at 15 Hz at 30 FPS. That sets the bug mesh cap.
1. **Generals give targets.** Orders and lane targeting; live bugs choose among their ordered block. Check:
   `Bugs.step` time at 5,000 falls versus step 0.
2. **Blocks are the truth.** Every bug in a block, slots and layout, block records on the network, clients laying
   bugs out from blocks. Check: 5,000 bugs look the same as before.
3. **Bands 2-4 on the server.** Going live and back, the caps shared out, block math. Check: 20,000 bugs, server under
   30 ms a tick, 12 heroes at the front.
4. **Drawing.** Pools, bug meshes, block meshes, the settings. Check: a phone holds 30 FPS at the front of a 20,000
   battle.
5. **Bands 5 and 6.** The event queue, Lanchester, regiments, cards. Check: 100,000, then 300,000, with bytes per
   player under 50 KB/s.

### Step 0 measurements so far

Studio Play on a PC (server and client share one process, so FPS reads low). Onslaught, not `/stress`.

| When | Live bugs | Rigs / flips / dots | FPS | Snapshots | Server tick |
|---|---|---|---|---|---|
| Wave 10, strategic view | ~2,743 | 30 / 383 / 2,330 | 55 | 199 KB/s | (hidden) |
| Victory, strategic view | ~2,259 | 30 / 278 / 1,951 | 42 | 177 KB/s | (hidden) |
| Hero view | 3,361 | 30 / 857 / 2,474 | 53 | 68 KB/s | 20 ms |
| `/stress 2000`, hero view at the stash | 2,062 | 30 / 366 / 1,666 | 60 | 182 KB/s | 11.1 ms |
| `/stress 5000`, hero view at the stash | 5,135 | 30 / 936 / 4,169 | 45 | 395 KB/s | 24 ms |
| `/stress 10000`, hero view at the stash | 9,553 | 30 / 1,601 / 7,922 | 11 | 605 KB/s | 80 ms |
| **After steps 1-5**: `/stress 20000`, hero view | 20,324 troops, 2,487 drawn, 1,018 blocks (892 whole) | 100 / 141 / 2,246 | 31 | 75 KB/s | 18.2 ms |
| **After the client draw fixes** (9d61b22): `/stress 20000`, hero view at the front | 20,876 troops, 2,986 drawn, 1,130 blocks (991 whole) | 30 / 53 / 2,903 | 38 | 65 KB/s | 18.6 ms |

- Bytes follow the camera: today's BugNet sends 10 Hz for bugs within `NEAR` (150) of the camera focus and 2 Hz for
  the rest, so the strategic view, which looks at the whole battle, costs about 3× the hero view. Both are over 50 KB/s.
- Server tick grows faster than the bug count past 5,000 (1.9× the bugs, 3.3× the ms), so 10,000 sits at 80% of the
  100 ms tick. Packed in 200 studs, each bug's grid scans find more neighbours: step 1 (generals give targets) is aimed
  right at this.
- Bytes: about 75 bytes per bug per second, 4-12× the 50 KB/s budget.
- The 11 FPS at 10,000 is mostly the server's 80 ms sharing Studio's process; a phone on a live server will tell.
- **After steps 1-5**, 20,000 costs the server less than 5,000 did before (18 ms against 24), and bytes fall to
  65-75 KB/s: still over the 50 KB/s budget, and that count leaves out the server's effects (`Fx.luau` builds Parts and
  tweens on the server, which replicate on their own). Step 3's check (server under 30 ms at 20,000) holds in a solo
  test, not yet with 12 heroes.
- **The client is now the limit.** The draw fixes (flipbooks capped at 300 phone / 800 PC, the camera read once a frame,
  culling without `WorldToViewportPoint`, rigs reused) took 31 to 38 FPS, though the run before had 100 rigs and this
  one 30, so not all of it is the fixes.
- **Dots are nearly everything drawn** (2,903 of 2,986). Only 53 flipbooks: most kinds have no flipbook frames, so
  past the 30 rigs they draw as dots. Next: fewer dots (a lower Model distance cap, so more blocks draw whole) or the
  baked bug and block meshes.
- Still to measure: a phone; 12 heroes; the MeshPart test; 100,000 and 300,000 (step 5's checks).

## Build status (2026-12-17)

Steps 1-5 are written in one pass and have run at `/stress 20000` in Studio (see the measurements above); not yet on a
phone, with 12 heroes, or past 20,000. Where each lives:

| Step | Code |
|---|---|
| 1 Generals give targets | `Field.target` (lane, then nearest within 80, shooters the strongest in range); `Bugs.step` picks among its ordered block's members |
| 2 Blocks are the truth | block ids, `Bugs.place`, live vs numbers members (`Bugs.spawnNumber`, `wake`, `sleep`); the new packet (`BugNet`); `BugView` lays out members from block records |
| 3 Bands 2-4 | `Blocks.luau`: bands with margins, the live cap shared by heroes, wake/sleep at 150/s, block math; `Bugs.send`: band 2 budget per player, band 3 at 2 Hz, block records with the trims (short 10-byte records when only position, speed or count changed) |
| 4 Drawing | `BugView`: layout entries up to the Model distance cap, block meshes, cards, volleys; Settings: Nearby detail, Model distance |
| 5 Bands 5-6 | `Blocks.luau`: event heap, Lanchester (`Rules.lanchester`, `lanchesterHalf`), regiments merging, marching, fighting, routing and splitting |

`/stress` now fields two armies of blocks (up to 300,000), all starting as numbers.

Shortcuts taken (each has a `shortcut:` comment in the code):

- Loose bugs (a hero's guard, its first 100 creeps at most, `Config.Creep.guard`; stash-runners; generals) aren't blocks of one: they stay live, but take a target from
  `Field.target` once a second like blocks do (nearest enemy block, loose bug or hero in aggro). No bug scans the area.
- No bug or block meshes yet (Blender): layout members use the flipbooks and sprites; whole blocks and regiments
  are rows of soldiers facing the camera, the flipbook frames tiled along each row, with their flagbearers' team flags over them.
- Lanchester kills whole members instead of cutting every member's HP in proportion.
- No per-block rout rule; Field's relief swaps worn fronts as before.
- The hero grid is in (`Field.grid`: 300-stud cells for bands 2-4, 1,100 for 5-6 and regiment splits), but the
  `id % 5` spread for bands is skipped: every block checks its 3x3 cells twice a second.
- Regiments still look at every block to see if an enemy is within 60 studs.
- Onslaught matches and Carnage still spawn their reinforcements live (Blocks puts far ones to sleep at once); `fieldCap` raised,
  not removed.

## Open questions

- **Band distances:** do they scale with the settings, or stay fixed for everyone?
- **Block meshes:** should they show the alive count (several meshes per block size), or swap to bug meshes when a
  block is worn?
- **Rout and morale:** keep the "half lost in 30 s" rule from Field, or port RafasConquest's shocks (flank, a nearby
  rout, army losses)?
