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
