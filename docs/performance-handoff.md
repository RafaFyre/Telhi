# Telhi performance handoff · December 22, 2026

Target 60 FPS in Roblox at 300,000 soldiers in Rusted Spires and 3,000,000 in Cinderveil. Preserve each soldier's identity, health, combat, casualty and reinforcement behavior. Keep the existing army and Shellrazer counts. Rendering detail may vary independently. Do not publish a benchmark place.

## Evidence before this pass

Local Studio log ending Studio_D6870_last.log, December 23 UTC, 00:08:53–00:09:08. Server and client ran at roughly 4–5 FPS with 16,696–18,379 blocks. Peaks included 65.9 ms for Tiers and 69.4 ms for Bugs.formations. These measurements include nested scopes and come from different windows. Do not sum them. Engine rendering, physics, GC and Studio contention need a MicroProfiler capture. Exclude the later long pause from steady-state comparisons.

## Implemented in the working tree

- src/client/BugView.luau queues visual changes with a soft 1.25 ms budget, retargets pending work in place, checks ID ownership, culls padded bounds, and reduces distant row count and motion frequency by projected size. Watch camera reversals for delayed appearances. A single expensive rig may exceed the budget.
- src/client/WarTurtles.client.luau detaches offscreen large rigs outside the hero safety radius and forces a pose on re-entry. Test deck collision, jump, boarding, detached cameras and repeated frustum crossings.
- src/server/Nav.luau packs A* state and parent direction into one word alongside float cost. At 3840 × 3200 cells the scratch buffers shrink from 187.5 to 93.75 MiB. Long clear marches use a revision-keyed tile prefix sum. Occupied rectangles fall back to the existing pathfinder.
- src/client/Prof.client.luau reports five-second client frame p95 and p99. CPROF now separates TierChanges, BulkMove and Shellrazers. BugView includes its subscopes.

## Verification and next work

1. Build with rojo build default.project.json -o <temporary-output.rbxl>. Tests use luau-web from the local temp telhi-tests/node_modules directory via NODE_PATH. Run node tools/test-tier-queue.mjs and node tools/bench-movement.mjs. Both passed. The movement tool compares against an older Git revision, so its timing difference cannot be attributed to this pass.
2. Run node tools/bench-integrated.mjs with TELHI_FIXED=1. The fixture now supplies the current 0.25 routLoss. Before and after this navigation patch, the scheduled run produced 175033 survivors and checksum 363719208. The existing assertion expects 133507 and 678080360 and fails. With TELHI_ALIGNED=1 the corrected fixture produced 175733 and 898645446. Trace the first divergent contact, damage resolution and snapshot tick before changing any expected values. Keep identical seeds and compare per-tick state. This harness measures 15000 blocks in WASM and excludes client rendering.
3. Run fresh Studio playtests on the synced project. Confirm world travel and hero change, then record deployment, marching, first contact, dense combat, camera reversal and riding at each scale. Repeat with the same resolution, graphics quality and camera route. Save three 60-second windows per scenario after warm-up. Compare client p95 to 16.67 ms, p99, worst frame, server tick latency, network delay and memory. Verify counts, flags and movement visually. No post-change Studio FPS has been recorded yet.
4. Capture client and server MicroProfiler frames. If rendering dominates, count visible SurfaceGuis, draw calls and bulk moves. Prototype pooled formation strips with a strict visible-work budget, preserving individual simulation and nearby detail. If movement dominates, separate distant position integration from spatial updates with deterministic commit order. Benchmark a packed-array chunk against the current index on identical orders. Keep combat and snapshot publication on consistent ticks. Only introduce Actors after measuring data transfer and synchronization overhead.

## Follow-up pass after the deployment and night changes

The same Studio log at 01:54:25–01:54:36 UTC shows 13,427 blocks and 16 regiments. Client windows ran at 6–8 FPS, with Shellrazers peaking at 61.9 ms and BulkMove at 22.4 ms. The server reported 19–26 FPS and an order slice peaking at 99.8 ms. The later 15 FPS lobby readings had zero blocks. These are pre-change samples.

- WarTurtles.client now caches a simplified standing model for each army Shellrazer size. Distant hulls translate and turn without per-limb animation. Full rigs return inside 1,000 camera studs or 550 hero studs. Demotion starts beyond 1,300 camera studs. Check imported meshes, tower silhouettes, team colors, boarding and camera jumps. Personal mounts stay full detail.
- BugView staggers tiny row updates under load and skips subpixel movement. Verify distant marching and check for popping when zooming. Field adds order checkpoints and FormationIndex skips wholly friendly cells for enemy searches. WarTurtle filters targets before allocating firing records.
- A synthetic 15,000-block test preserved enemy order across 1,156 comparisons including movement across cells. Scheduled combat still returned 175033 survivors and checksum 363719208. The historical unsliced assertion remains unresolved. No new Studio FPS measurement yet. Repeat the same battle views and compare CPROF Shellrazers, Rows, BulkMove and server Field.orderSlice.

## References

- [Roblox MicroProfiler](https://create.roblox.com/docs/performance-optimization/microprofiler)
- [Roblox performance guidance](https://create.roblox.com/docs/performance-optimization/improve)
- [Epic animation budgeting](https://dev.epicgames.com/documentation/en-us/unreal-engine/animation-budget-allocator?application_version=4.27)
- [MSquared crowd rendering](https://docs.msquared.io/creation/unreal-development/features-and-tutorials/the-animated-crowd)

## December 26 performance pass

The scheduled benchmark now loads the real Flight module and feeds it simulated time. The previous harness stopped on Flight.volley before producing metrics. Historical unsliced results above remain unresolved and are not comparable to delayed projectile damage. Before editing the scheduler, the corrected six-second fixture produced 152157 survivors and packet checksum 421428313, or 150787 and 1248346018 with dense heroes. Both matched after the changes, including 732 deliveries within five frames. Run tools/bench-integrated.mjs with TELHI_FIXED=1 and repeat with TELHI_DENSE_HEROES=1.

- Server targeting builds bounds on a second query of a large block within a tick. Keep the rank traversal order for ties. Expand bounds on any new code that moves px or pz during targeting. The full-scan comparison in tools/test-performance-sweep.mjs checks 16800 queries. A separate 30000-query run against 200 members took 472 ms for full scans and 122 ms for indexed searches in luau-web.
- Flight tracks direct shots and the next ballistic landing. Live shots still use swept collision. Network delivery restores record order by linear gather for crowded cells. Large volleys use a spatial index with an ordered fallback.
- BugView now schedules only moving rows in the current phase. Full, movement and regiment records wake sleeping rows. Individual sprites transfer from layout to live slots when kind and faction match. Formation flags stay in the row path. Slot placement shares frame time across layout, tier selection and rendering.
- Three alternating before/after pairs without other test jobs had median server frame p95 of 10.74 to 10.18 ms, movement tick p95 of 12.30 to 13.41 ms, projectile totals of 72.1 to 39.7 ms and delivery totals of 368.3 to 340.1 ms. Earlier overlapping runs were noisy with post-change frame p95 up to 48.63 ms. Do not extrapolate these WASM times to Studio FPS. The integrated fixture uses 15000 blocks of 20 and 12 observers. It does not simulate 3 million troops or full client rendering.
- All 25 test scripts and the Rojo build passed. In Studio check camera reversals, transitions between layout and live flagbearers, stationary formations starting to march, mixed direct fire and artillery, and tick spikes during first contact. Compare the same camera route and settings on Rusted Spires and Cinderveil.

## December 27 Clash architecture and production-size tests

Run tools/bench-integrated.mjs with TELHI_FIXED=1 and TELHI_POPULATION=300000 or 3000000. Each fixture now fields 200 distinct soldiers per block, including a bearer, using the real Clash roster builder and synthetic combat stats. The scene puts every block into contact with 12 network observers. TELHI_NO_BANNERS=1 isolates homogeneous ranks. Omitting population retains the original 20-member test. TELHI_WORKERS=1 runs the real lane kernel synchronously to verify answers, not parallel execution speed.

Median of three paired six-second luau-web runs against the pre-pass server snapshot, with packet checksums enabled. Times in milliseconds.

| Soldiers | Server frame p95 before / after | Movement tick p95 before / after | Total formation work before / after | Survivors | Packet checksum |
| --- | --- | --- | --- | --- | --- |
| 300,000 | 4.12 / 2.82 | 10.50 / 3.14 | 124.1 / 19.6 | 246989 | 970185278 |
| 3,000,000 | 16.79 / 10.14 | 57.76 / 11.12 | 807.5 / 141.6 | 2525250 | 2110584427 |

- Clash compiles each army roster by unit and banner. Individual tables keep identity and mutable HP. Prefix losses adjust a block offset, and the bearer trades seats with only one other soldier. Joins, promotion, non-prefix casualties and other mixed edits must set dirty=true before compaction. Keep the rank and identity checks when modifying this code.
- Two lane Actors now qualify at 8192 blocks. Packed grid links preserve cell traversal and original serial ties. Skip unchanged queries, and fall back locally on stale data or absent results. Movement balances two heartbeats from measured CPU costs. The standalone movement fixture uses a fixed split and the default benchmark uses serial targeting.
- Reuse aligned initial packet buffers only for matching deployment batches with no personal payloads. Keep sprite transform caches invalidated on pool return. The still-row cache excludes moving, flying, draped and fighting ranks and continues flag updates.
- The three-million runs still peaked at 20.34 to 23.19 ms after the pass. Studio validation remains necessary for actual parallel scheduling, client FPS, memory, frame spikes, network traffic, camera movement and banner handoff. Use the same battle and camera route at Rusted Spires and Cinderveil.

## December 27 follow-up, three passes

1. BugView shares orientation for unselected, unflagged cards deeper than 100 studs and smaller than 32 projected pixels. Both camera axes contribute to the 0.01 rotation threshold. Position and animation still update independently. The 600-frame synthetic slow pan in test-performance-sweep.mjs required 54 facing changes. Check camera roll, high zoom, fast reversals and flag alignment in Studio.
2. Tier allocation partitions numeric scratch with bounded fallback to a full sort. Exact distance thresholds matched 2005 sorted references. One 200-iteration 4000-distance run took 57.6 ms versus 89.7 ms for sorting. This excludes placement and rendering.
3. Unmodified Clash rosters cache ordinary and banner HP defaults. Raw per-member HP overrides take precedence. Mixed edits, live formations and non-Clash rosters retain the normal path. The integrated checks cover partial damage, healing, banner hits and isolation between rosters. Both population checksums and survivor counts remained unchanged. Two alternating pairs at three million averaged 108.2 ms of projectile work versus 132.3 ms before over six simulated seconds. Overall server frame p95 was mixed. No Studio FPS change established.

The artillery test now includes the same gunTip helper used by FxView. Run test-performance-sweep.mjs and test-lob.mjs alongside both fixed population checks above.

## December 27 follow-up, projectile grid, terrain and animation

- Flight bounds small direct-fire batches by swept grid cells. Every live body still records a sample for crossing shots. The sparse-fire test keeps 2501 unreachable bodies out of the grid and verifies an interception on the next step. Large batches retain the full grid path.
- BugView caches the last fixed terrain position per visual. Coordinates, height, surface identity and height buffer must match. Camera-dependent detail remains uncached. The 100k-position test with 75% stationary took 261 ms before and 97 ms after in one run.
- Repeated server stat lookup changes showed no consistent gain and were removed. BugAnim reuses verified per-rig part offsets and skips inactive swing evaluation. The synthetic idle lookup test with 120 parts and 40 pose entries took 60 ms before and 21 ms after across 5000 passes. It uses mocked transforms and checks reorder, shifted base, removal and timing boundaries.
- Run test-flight.mjs and test-performance-sweep.mjs. The fixed integrated fixtures preserved 246989 and 2525250 survivors and packet checksums 970185278 and 2110584427. These timings do not establish a Studio FPS change. Check live shots crossing grid edges, camera approach to Cinderveil, and switching weapons mid-swing in Studio.

## December 27 new systems and three follow-up passes

- Reuse atlas neighbor searches, Incursion membership and nest updates, flight offsets, flag transforms and sound cooldown slots. Keep camera collision queries live and invalidate completed journeys on both local route changes and replicated Trip changes.
- Terrain uses one scratch slice per paint operation and a byte-to-voxel lookup. The atlas test compares all 2,799,360 cells with the old formula. The server decodes vertex colors once per vertex.
- Map panning updates label position separately from style. Guided mode projects only Glasshollow. Check pan, zoom, border toggle, new trips and closing during painting in Studio.
- BattleNoise indexes centers before assignment and moves them afterward. The soundscape test checks ties and negative coordinates against an exhaustive scan. Median of three Luau Web runs for 4,004 synthetic fights was 160.7 ms for the scan and 6.8 ms for the grid, with 706 identical groups.
- All 32 tests and Rojo build passed. Fixed integrated frame p95 in ms went from 2.38 to 2.52 at 300k and 8.95 to 9.33 at 3M in single runs. Both checksums and survivor counts matched. These runs establish no overall speedup. Measure client and server separately in Studio.

## Nine follow-up passes

1. Index hero swing rows by part name and reuse the rig scan for chest membership.
2. Share fortress cloth bends at each row height and batch visible banners and planted flags into one move per frame.
3. Swap-remove dead nest entries and reuse Incursion player checks.
4. Cache WorldWar plans by staggered turns and caravan arrivals. Interpolate positions at query time.
5. Parent atlas miniatures after construction.
6. Skip unchanged battle marker reconciliation.
7. Reuse melee point records and release faded loops.
8. Connect Incursion frame callbacks only during flights and rides.
9. Share rotor and wing rotations within each ship pose.

The atlas comparison matched the prior implementation at 1,126 timestamps. Median time over three Luau Web runs of 2,000 refreshes was 132.3 ms before and 17.2 ms after. The atlas test covers forward and backward clock crossings. The flag test checks shared rows, distance culling and batching. All 32 suites and the Rojo build passed. Fixed 300k and 3M frame p95 measured 2.29 and 8.84 ms, with unchanged checksums. These are harness timings. In Studio check repeated drops, camera release on death, banner streaming and map transitions.

## Shellrazer architecture, December 28

1. Battery.fit compiles full and reserve firing lists in existing gun iteration order. Refit keeps cooldowns.
2. Each plan tracks two deadlines. Scan only for acquisition. Wake trained weapons independently and reschedule after each step or mode switch.
3. Reuse target positions within one scan. Keep per-gun random member selection and recheck life, aim, range and applicable cover at firing.
4. Recycle contact records per hull between scans. Drop old target references on return to the pool.
5. WarTurtle.tick sends a flat array of id, floor, aim and cooldown tuples once per active tick. Deploy server and client together. The new receiver also accepts old single events.
6. Both visual tiers use the same ten-entry circular pose history through promotions and demotions.
7. Equipment changes compile deck and barrel transforms. The lobby and horns bypass aiming.
8. Flash and ammunition visibility transitions control participation in movement updates.
9. Apply hull transforms first, then submit all noncolliding deck parts together. Boarding and rider support still read the physical deck.

Run test-shellrazer-loader.cjs for refits, target death, reserve scheduling, event batches and deck poses. Run test-shell-history.mjs for interpolation and wraparound. Check live multiplayer event delivery, occupied decks, camera transitions and simultaneous salvos in Studio before inferring FPS or bandwidth gains.

## Battle pipeline rewrite and 99 percent target

The target is a 99 percent drop in elapsed frame time with troop identity, simulation cadence, packet order and visual budgets held fixed. The measured changes fall short of that target.

- Bugs captures a decision plan per equivalent viewer history per bucket. Per-viewer history and cursors remain independent. Every distance-dependent decision is revalidated before replay. No packet or record lists survive via tokens. A divergent observer takes the original path. Byte reuse requires identical common sections and empty private sections.
- Field bypasses arbitration for an unchanged, already assigned ground lane with a valid geometry stamp and no nearby point targets. Blocks indexes wing files, tests live eligibility with early exit, and assembles an ordered list only when a merge is due.
- BugView publishes base transforms to BugAnim for tracked rigs. BugAnim moves the body once with the pose and still places hidden bodies. Untracked rigs fall back to direct movement. Removal clears staged bases before pool reuse. Sprite transforms are rebuilt when kind, position or orientation changes.
- The 3M spread and partial-front fixtures now separate armies by 6000 studs. The prior 2500-stud displacement overlapped the 4440-stud formation depth and entered the test harness's unsupported live wake path. TELHI_ROAM=1 moves cameras at capture boundaries, holding them fixed across deferred sends. Fixed checksums are 314475788 and 289053060.
- Three alternating A/B runs per population using TELHI_FIXED=1 and TELHI_NO_CHECKSUM=1, six simulated seconds each. Median 300K p95 frame time 2.05 to 1.84 ms and cumulative delivery 72.6 to 62.3 ms. Median 3M p95 8.99 to 8.90 ms and delivery 93.8 to 77.2 ms. Verify bytes separately with the checksum enabled. The simulation does not measure Roblox rendering, scheduler contention or client FPS.
- Studio follow-up should profile a stationary camera and a turning camera, offscreen rig re-entry, changing weapons, a busy front and split observer groups. Compare BugView, BulkMove, BugAnim, GPU frame time and server p95 independently.

## Battle start, December 29

Thirty sweeps over what runs when a battle begins, from a Studio log where the first ten seconds had frames of 300 to 1100 ms. Most of that time was outside every profiler scope: things built in one frame. None of this has been measured in Studio yet.

Changed:

1. AiHeroes.run adds one AI hero every 0.25 s, not eleven in a frame.
2. HeroBody.falls filters its rays by hero roots, not whole characters. Nothing else on a hero takes rays.
3. AI heroes search at most four paths a think between them, and take turns going first.
4. The two free outposts stand 3 and 6 seconds into the first break, not both in Director.start.
5. Structures.fire returns when no turret is ready and keeps only the five nearest foes per turret.
6. Hills.paint shares rows that are all ground or all air, and yields every 0.05 s. It used to hold one frame for the whole map.
7. BattleBackground builds its landmarks 4 ms a frame out of sight, then shows them whole.
8. It keeps the last landmark's model for the next battle there.
9. Hub's model is taken apart 2 ms a frame once it's out of the world.
10. Turtles.client builds one turtle a frame.
11. It keeps up to two of each kind that have left, for the next delivery.
12. BugView copies a rig that's already welded, once per kind and team.
13. HeroArm's camera cast filters the root, not the whole hero, every frame.
14. So does the gun's aim ray, twenty times a second.

Looked at and left alone: Field.target (its 122 ms slice fell in a frame the whole process stalled; 300,000 bugs peak at 3.5 ms offline), Director.tick, the live bug step, deploy bursts, creep pools and slots, General and Wing, client surfaces, the tier queue, BugAnim's tracking, the battle map's copy, WarTurtles.client, Fx batches, sounds, and the small per-frame hero loops. The log also has 160 "Unable to transcode" errors, one per runtime-baked mesh, and a few image or mesh IDs that no longer load; neither comes from a line of code that can be fixed here.

Offline, old against new with the same output: painting a 1536-stud map 803 to 403 ms, longest frame 803 to 117 ms; 35 turrets against 40 blocks and 900 loose bugs 7.9 to 3.1 ms a pass. Run test-battle-start.mjs after touching any of these.
