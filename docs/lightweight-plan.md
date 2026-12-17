# Lightweight plan: the same game, cheaper per tick

Goal: the same behaviour, the same numbers on screen, less server and client time for each bug. This sits on top of
[the band plan](band-plan.md). Its decisions stand, and nothing here changes a rule, a stat or a wire format.

## What the big-battle games do, and where we already stand

| Technique (source) | Telhi today |
|---|---|
| The AI commands units and formations, never single soldiers; soldiers are part of the simulated world ([80.lv on Total War's AI](https://80.lv/articles/breakdown-the-ai-of-total-war)) | Done: generals give blocks their targets (`Field.target`), and no bug scans the area (band plan section 5) |
| Simulation runs at a fixed rate apart from rendering ([Game Developer, Warhammer II](https://gamedeveloper.com/design/designing-i-total-war-warhammer-ii-i-to-handle-tons-of-units-and-massive-battles)) | Done: the server steps at 10 Hz; clients draw from snapshots |
| Unit LOD: far soldiers aren't full models ([survey of crowd rendering](https://typeset.io/pdf/a-survey-of-real-time-crowd-rendering-3gvcfk2bo0.pdf)) | Done: bands 1-6, from rigs through flipbooks and sprites down to regiment cards |
| Far troops as aggregates, not individuals (forum reading of Total War and UEBS, [Unity thread](https://discussions.unity.com/t/how-does-uebs-get-a-million-troops-on-the-field-simultaneously/661025); unverified) | Done: numbers in blocks, Lanchester fights, regiments |
| Expensive checks batched and queued (Warhammer II article) | **Partly.** Hits are one `task.delay` thread each; the per-player send walks every bug |
| Work spread over threads (Warhammer II article; [Parallel Luau](https://create.roblox.com/docs/scripting/multithreading)) | **Not yet.** Everything runs on one thread |
| Soldiers as plain data, not engine objects (UEBS thread, unverified) | **Not yet.** Every live bug keeps an unparented `Part`, read and written every tick |

So the architecture is already the right one. What's left is the cost of each tick in the code itself.

## The refactors, biggest win first

Each one stays inside its own commit, keeps the behaviour the same, and lists what to play-test.

### 1. Bugs as numbers, not Parts
Status: done on the cleanup branch; needs the play-test below.
A live bug's position lives on `b.part` (`Position` read, `CFrame` written every tick). Each property read crosses
the Lua-to-engine bridge and makes a new Vector3. The send loop alone reads `b.part.Position` once per player per
live bug: 12 players x 2,500 = 30,000 reads a tick.
- Keep `b.x, b.z, b.yaw` on the bug table. `Bugs.step` writes those; `Bugs.posOf(b)` builds a Vector3 only for
  callers that want one.
- Callers outside Bugs.luau: 47 uses across Director (13), BugAnim (10), Abilities (7), Field (5), Main (5),
  AiHeroes (3), ProvingGrounds (2), General (1), BugFace (1). BugAnim and BugFace work on client models, not
  server bugs, so they may not need changing. Check each one.
- `makePart` goes, along with `Size`, which is only the template's Body size (already cached as `b.radius` and `b.y`).
- Play-test: bugs walk, turn and fight as before; knockback arcs; corpses fly; abilities hit the same bugs.

### 2. Send from the grid, not from every bug
Status: done on the cleanup branch, with its own grid of LIVE_NEAR cells built once a tick (the step's 4-stud grid is too fine for a 120-stud reach); records go out in the same order as before.
`Bugs.send` loops every live bug and every corpse for every player (the `shortcut:` comment there says so). Use the
cells `Bugs.step` already built: a player only needs the cells within `LIVE_NEAR`. The far loop (bugs outside a
block, on every 10th tick) still walks the whole list, but only on those ticks. The sort by distance stays, so the
same bugs get the budget.
- Play-test: `/stress 20000` with several players. The same bugs draw near you; the readout's server tick drops.

### 3. One queue for swings landing
Status: done on the cleanup branch for melee and ranged swings. Shots in flight (`Bugs.shoot`) still take a `task.delay` each: their flight times differ, so they would need a heap, not a queue.
Every attack starts a `task.delay(Config.AttackWindup, fn)`: one thread and one closure per swing, thousands a
second in a big fight. Push `{ at, bug, target, isBug, dmg }` onto a list instead, and drain what's due on Heartbeat.
`task.delay` itself resumes on a Heartbeat, so swings land on the same frame as before.
- Play-test: hits still land as the swing connects (BugAnim), ranged bugs still fire, and the stash still takes damage.

### 4. Reuse tables each tick
Status: done on the cleanup branch for the hit grid (its cell lists pooled), roots, dead ids, and all of Bugs.send's scratch, the packet included. Not `Bugs.blocks`: it is swapped for a new list each tick and other modules read it, so reusing it is not provably safe. Not `fixed` (a handful of heroes).
`Bugs.step` builds a new `hits` grid (a table per cell), `fixed`, `blocks`, `roots` and `dead` every tick. Keep them
between ticks and `table.clear` them. Same for the per-player `p` in `Bugs.send`. This is GC pressure, not
logic. Do it after 1-3, and only if the profiler still shows garbage collection.

### 5. Parallel Luau, last
Status: planned in [parallel-plan.md](parallel-plan.md), its own branch, starting with a measure-and-prototype stage.
Target scans and the hitbox pass are pure number work, which Parallel Luau handles well. But the data has to
live inside the Actors or be copied in every tick. Roblox's own guidance is one Actor per entity, which doesn't
fit 2,500 table-bugs. Only worth it after 1 (bugs as numbers, which can be packed into a `buffer`) and with
profiler numbers that show the step is still the bottleneck. Its own plan, its own branch.

## Not doing
- Changing band edges, caps or rates: those are the band plan's tuning, not code weight.
- GPU instancing or vertex animation: Roblox doesn't expose them to scripts. The client already draws far bands
  as flipbooks, sprites and slabs.
- Rewriting the AI as neural nets (Total War's Shogun era): it doesn't make anything cheaper here.

## How we'll know it worked
The stress readout already shows the server tick cost (`BugStepMs`), snapshot KB/s and fps. Before each refactor,
note those numbers at `/stress 20000`, then note them again after. Snapshot KB/s should stay the same: the bytes on
the wire don't change.
