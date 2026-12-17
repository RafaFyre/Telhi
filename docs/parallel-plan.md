# Parallel plan: Bugs.step on more than one core

Refactor 5 of [the lightweight plan](lightweight-plan.md). Unlike 1-4, it **changes behaviour**, slightly: see "What
changes" below. Every stage is behind a switch, so the old serial path stays one setting away until the play-tests
say the new one is as good. Its own branch (`parallel`, cut from `cleanup` once 1-4 are play-tested).

## Why it's not free

- **Actors don't share Lua tables.** Each Actor runs its own Lua VM. Bug state is thousands of tables (`Bugs.list`),
  so an Actor can't read it; the hot fields have to live somewhere Actors can reach.
- **The tick is order-dependent.** In the per-bug pass, `shove()` moves other bugs' `px, pz` as it goes, and bugs
  later in `Bugs.list` scan and collide against those moved positions. Split across threads, each slice would see
  a frozen copy, so shoves would only reach other bugs' scans on the next tick.
- **Parallel code can't touch the data model** (the [multithreading docs](https://create.roblox.com/docs/scripting/multithreading)):
  no `require()`, no "Unsafe" members, and Instance writes only after `task.synchronize()`. Fx, Humanoid damage
  and remotes stay serial.

## What the docs say, and what they leave open

| | Source |
|---|---|
| `SharedTable`: shared state for "a large amount of data"; updates are atomic and visible to every actor at once; sending one to another actor doesn't copy it. API: `new`, `clone`, `clear`, `increment`, `update`, `size` | [multithreading](https://create.roblox.com/docs/scripting/multithreading), [SharedTable](https://create.roblox.com/docs/reference/engine/datatypes/SharedTable) |
| `Actor:SendMessage` is asynchronous, and the sender doesn't wait | [Actor](https://create.roblox.com/docs/reference/engine/classes/Actor) |
| "Use more Actors" for load balancing, but split by logic, not by arbitrary count | multithreading |
| **Unknown:** whether `SendMessage` copies a `buffer` or shares it | not documented |
| **Unknown:** how fast `SharedTable` reads are next to plain tables | not documented |
| **Unknown:** whether `RemoteEvent:FireClient` may run in parallel (check its thread-safety tag) | not documented on those pages |

Stage 0 answers all three before anything else is built.

## The passes, and which can run in parallel

| Pass (Bugs.step / Bugs.send) | Parallel? | Why |
|---|---|---|
| Hit grid build | No | One cheap pass; Actors need its result |
| Blocks: drop the fallen, march | **Yes, as it stands** | Each block writes only itself and its members |
| Per-bug target scan, attack decision, goal | **Yes, with the change** | Reads others, writes only itself, but must read frozen start-of-tick positions |
| Per-bug collision and shove | Not at first | Writes other bugs; a parallel version (every push from frozen positions, applied together) is the biggest change, so it comes last and only if needed |
| Hero hitboxes | No | A handful of heroes |
| Swing queue, Fx, damage | No | Data model |
| Bugs.send: per-player selection and `BugNet.pack` | **Yes, as it stands** | Each player's packet depends on shared reads and their own `sentTo` only; `FireClient` stays serial unless Stage 0 says it's safe |

## Data: hot fields as flat arrays

Bug tables stay the API for every other module. Next to them, Bugs.luau keeps **slot arrays** for the fields the
parallel passes read, one entry per live bug, indexed by its place in `Bugs.list`:
`x, z, px, pz, hp, faction, radius, mass, block id, rank, phase, aggro, range`. Stored as `buffer`s (f32 for
positions, matching what refactor 1 replaced, and u8/u16 for the rest) or a `SharedTable`, whichever Stage 0 shows is
cheaper to hand to Actors each tick.

They're **rebuilt from the tables at the start of every tick**, in one serial pass (the hit grid's pass already
walks every live bug). That way nothing has to keep them in step. Other modules write fields the scan reads
(Director sets `retreat` and `march`, Field sets `foe`, `post` and block membership, Abilities sets `dmgMul`,
`rangeMul` and `rush`), and a per-tick copy picks all of them up without those modules changing. Stage 0 times
the copy; if it's too dear, the fallback is writing through to the arrays at each of those places.

Results come back the same way: each Actor writes its slice's `target index, goal x, goal z, attack yes/no` into
an output array, and the serial phase applies them **in `Bugs.list` order**, so the result is deterministic and
doesn't depend on which core finished first.

## Stages

Each one is its own commit with its own play-test, behind `Config.Parallel` (`{ blocks = false, scan = false,
send = false, actors = 4 }`), so it can be switched off live and compared side by side.

0. **Measure and prototype, no game change.** `debug.profilebegin` labels around each pass above, so the
   MicroProfiler shows what each costs at `/stress 20000`. A throwaway script: one Actor, `SendMessage` a 64 KB
   buffer and a 2,500-entry SharedTable 100 times, timing the round trip and checking whether the buffer arrives
   copied; check `FireClient`'s tag. **Go/no-go:** go on only if the passes marked Yes cost more than the
   hand-off would.
1. **Slot arrays, serial.** Rebuild the arrays each tick, but nothing reads them yet except a check (in Studio
   only) that they match the tables. No behaviour change; it costs one copy a tick, which Stage 0 has priced.
2. **Blocks in parallel** (`Parallel.blocks`). Needs block arrays too (`cx, cz, tx, tz, speed, retreat`, and
   each member's `hp` and live flag), built the same way. Same results, by construction.
3. **Send in parallel** (`Parallel.send`). Same packets, by construction; compare a recorded packet from each path.
4. **Scan in parallel** (`Parallel.scan`). **The behaviour change.** Scans read start-of-tick positions.
5. **Collision in parallel**, only if Stage 0's numbers still say collision is the cost after 1-4.

## What changes (Stage 4 on)

- A bug's target scan sees other bugs where they stood at the start of the tick, not after this tick's earlier
  shoves. A shoved bug is still pushed the same tick; others just notice it one tick (0.1 s) later.
- What you might notice: crowds pushing through each other pick targets a hair differently, nothing more. Damage,
  speeds, ranges and the snapshot format don't change.
- Play-test with the switch on and off in the same build: a 20-vs-20 melee by the stash, a block charge into a
  block, a War Snail through fleas, and `/stress 20000`. If you can't tell them apart, it stays on.

## Not doing

- One Actor per bug (Roblox staff's advice for 1,000 NPCs with their own Instances): our bugs are rows in arrays,
  so a few Actors each owning a slice of rows fits better.
- Moving Fx, damage or remotes off the main thread: they touch the data model.
