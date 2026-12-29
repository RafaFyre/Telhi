# Studio load test at 300,000 troops

## Visible battle comparison

For a ground-level run use `$env:TELHI_STUDIO_OUTPUT='TelhiBattleRigProfile.rbxl'; node tools/studio-load.mjs --close`. This includes the battle settings below and positions the camera six studs above ground near a front file. In the generated copy only, a point in the detail grid wakes troops near the camera as it would near a hero. It adds no combat target. RIGVIEW counts staged soldiers actually posed on the sampled frame, those whose body centers project into the viewport, and total animated parts submitted. AnimSubmit is included in BugAnim. The sampled rig count may differ from the pose count when an update is deferred or a rig leaves view.

Play Solo shares resources between the server and the client. Compare full frame intervals, especially after the live count reaches about 2,450. When the server splits a tick, Bugs.step covers only the initial call. Bugs.active and the frame intervals still include work on the next heartbeat. Do not interpret the decrease in Bugs.step alone as a reduction in total work.

Run `$env:TELHI_STUDIO_OUTPUT='TelhiBattleProfile.rbxl'; node tools/studio-load.mjs --battle` in PowerShell. Open the generated local test place and press F5. Keep only one Studio process running. The stress scene places 150,000 troops per side six studs apart, seeds unit selection, and delays regiment merging until after the test. Only the generated test copy uses these overrides. The camera looks at the front near the stash and the main menu hides until cleanup. Stop after TELHILOAD complete.

Check BATTLEVIEW alongside TELHILOAD client and server. The viewport count projects row centers and does not test occlusion. A row may depict multiple soldiers. Rig counts can be zero in this overview. Use CPROF for frame intervals and script cost. Compare deployment separately from the following twelve five-second reports. Match viewport size, Studio focus and machine load. Real-time scheduling changes casualty counts between runs.

## Check Studio render throttling before comparing client FPS

Keep the playtest viewport in the foreground. After a run, use PowerShell from the project root.

```powershell
$log = Get-ChildItem "$env:LOCALAPPDATA\Roblox\logs" -Filter '*Studio*log' | Sort-Object LastWriteTime -Descending | Select-Object -First 1
node tools/profile-client.mjs $log.FullName
```

Confirm the selected log belongs to the intended playtest. The tool intersects consecutive CPROF reports with Studio's render throttle counts. Exclude rows marked `throttled` from foreground comparisons, even when Studio resumed before the report. The first report has no known start. Compare startup separately, and match camera, visible rigs, flips and population before drawing performance conclusions. The current CPROF uses actual elapsed seconds. PreRender intervals include waits between frames.

On December 29 the 06:13:04 UTC sample (14 FPS, 83.49 ms p95) overlapped 4.766 seconds of throttling in 5.088 seconds. A foreground load test at 06:40:46 UTC reached 60 FPS and 18.55 ms p95 with zero visible rigs and flips. This does not establish dense battlefield performance. The latter run also had a startup TierChanges peak of 386.9 ms.

Rebuild from the repository root with Node and Rojo using `node tools/studio-load.mjs`. Add `--contact` to reduce the initial line separation from 300 to 6 studs in the generated copy. Open TelhiStudioLoad2.rbxl locally in Roblox Studio, press F5 and wait for TELHILOAD complete, then stop with Shift+F5. Keep other Studio instances closed for future measurements. The test uses the normal Stress command and requests cleanup after 65 seconds. It leaves the default project unchanged.

[Samples](studio-load-samples.txt) start with run number and UTC time. These are local Play Solo runs with one client sharing a machine with the server. The requested population is split across two armies. The troop counter sums block membership and regiment counts, including ordinary formations. Live is a separate active list that overlaps the population. Fighting counts blocks flagged at sample time.

TELHILOAD reports actual elapsed rates for server Heartbeat and client PreRender. KBps measures BugView snapshot buffers in KiB/s and excludes other traffic. The first run's extra client monitor failed during startup because Client had not replicated. The built-in CPROF still logged frames and timings. The monitor now waits for Client and BugView.

The historical CPROF used for these samples divided by a nominal five seconds even during stalls. Use ratios within a window for attribution. Layout, tiers, meshes and bulk are included in BugView. Server timings can also nest. Engine work, GPU time, paging and network latency are not isolated here. Setup, cleanup and steady play should be evaluated separately.

## Findings

| Run | Server median Hz | Client median FPS | Peak fighting blocks | Worst server interval | Worst client interval |
|---|---:|---:|---:|---:|---:|
| 1, normal spacing | 7.35 | roughly 7–8 once settled | 0 | 2.70 s | 3.73 s including startup |
| 2, close start | 0.50 | 0.45 | 565 | 8.05 s | 13.45 s |
| 3, close repeat | 1.00 | 1.00 | 843 | 7.57 s | 7.52 s |

Medians use unweighted TELHILOAD windows, except the approximate run 1 client range from CPROF. Run 3 fell to 292,995 troops by the last server sample. Three Studio processes were present during close testing. Different resource conditions and setup times make this unsuitable for isolating the cost of combat. No run reached thousands of simultaneous fighting blocks.

* Across runs 2 and 3 respectively, mesh updates consumed 43% and 56% of accumulated BugView time, layout 30% and 22%. First test a bounded update queue for distant formations and limit distance sorting to nearby candidates.
* Bugs.all constructs an array by traversing members. Its peak calls took 87, 484 and 317 ms across the three runs. Blocks.contact peaked at 11, 24 and 68 ms. Profile Director and General callers and replace repeated scans with maintained counts or spatial queries where possible. Bugs.step also consumed 178 ms/s in a settled run 1 window.
* The script timings do not account for all multi-second stalls. Repeat with an isolated server and client and capture engine, memory and GPU traces before extrapolating to production.

## Client rendering rerun

[Rendering samples](studio-render-samples.txt) use separate run numbers. All three runs requested 300,000 troops at six studs on GlassView outskirts. Compare the first five TELHILOAD windows per side after setup (about 25 seconds). Run 2 cleared the army by 30.5 seconds. Later, lightly loaded readings are excluded. The baseline used the previous instrumented place. Both repeats used the new build.

| Metric | 1 baseline | 2 optimized | 3 optimized |
|---|---:|---:|---:|
| Median client FPS | 2.2 | 17.9 | 19.1 |
| Median server Heartbeat Hz | 2.3 | 17.7 | 19.3 |
| Worst client interval, ms | 1818 | 788 | 822 |
| Peak fighting blocks | 909 | 865 | 839 |
| Troops in fifth window | 295378 | 293315 | 293047 |
| Approximate mesh ms/frame | 148.9 | 7.7 | 7.5 |
| Approximate layout ms/frame | 27.8 | 4.2 | 4.0 |

Per-frame estimates divide summed CPROF phase times by summed rounded CPROF FPS for the first five reports after setup. These estimates are especially imprecise at low FPS. The baseline had a slower setup and reached 13,888 live entries versus at most 2,499 in the optimized windows. Studio instances also overlapped during baseline startup. These differences limit attribution of the observed speedup. No server code changed for this comparison.

The distant queue targets four milliseconds per Heartbeat, checked every eight entries, with a maximum of 800 entries. Nearby mesh work and BulkMoveTo are separate. With 15,000 distant entries a sweep would take at least 19 frames, about a second at 18 FPS, and longer when the time limit binds. Expect slower initial appearance and less frequent updates at distance. Run `node tools/test-render.mjs` with luau-web to check scheduling and model selection.

### Sustained comparison

Across all TELHILOAD windows in runs 1 and 3, the client median rose from 3.0 to 17.1 FPS and server median from 3.0 to 15.7 Hz. Worst measured client intervals were 2,548 and 822 ms. Estimated mesh cost fell from 83.4 to 7.7 ms per frame and layout from 25.4 to 4.3 ms. The last server sample still counted 290,691 troops, and client performance fell to 12 FPS near the end. The baseline live list peaked at 14,643 versus 2,500 on the repeat. Investigate this discrepancy before assigning the entire gain to rendering.

## Server population management

[Population samples](studio-population-samples.txt) cover a preliminary run and a final build. Both used the six-stud scenario. Run 1 peaked at 2,496 with zero over-cap observations and lost its stress army by 47 seconds. Its later frames are excluded. A separate test ran concurrently during part of that preliminary pass. Run 2 includes the preallocated snapshot and stops retrying denied wakes within the same block. Population monitoring samples every Heartbeat and after every spawn and wake. Denials are attempts, not distinct troops.

Scheduled wakes formerly relied on desired shares, even while pending sleeps occupied slots. Attacks explicitly bypassed the budget. The new scheduler checks actual occupancy, reserves 38 slots for near-term demand, and allows an attack at capacity to exchange distant, eligible members for local targets. If no safe exchange remains, additional numerical targets stay asleep and attacks relying on the live list can miss them. Direct spawns reclaim a slot when possible. If all occupants are protected or lack a numerical representation, a required direct spawn can still exceed the cap.

The General now checks for deployable units before collecting threats and avoids creating a population snapshot. Clean sleeping blocks use bulk copies and constant-time counts per block. Dirty and mixed blocks retain member checks. The optional baseline argument to `node tools/test-population.mjs` is a saved pre-change Bugs.luau. It compares snapshot order and runs both wake implementations against the same dense fixture. The previous Studio logs did not record which call caused the historical peak.

### Final results

Compared with run 3 of the rendering samples, full-run median Heartbeat rose from 15.7 to 18.15 Hz (+15.6%). Worst server interval fell from 445.8 to 327.1 ms. Median client FPS fell from 17.1 to 16.1. Worst client interval fell from 821.8 to 794.7 ms. Studio logged one nil CFrame access in BugAnim.client.luau at line 649 during the run. The code assumes the rig has a Foot. This limits interpretation of client timings.

At 60.6 seconds the server counted 290,414 troops. Run 2 recorded 4,925 scheduled wakes, 3,112 attack wakes, 329 direct spawns and 821 immediate sleeps. Peak occupancy was exactly 2,500 with zero over-cap observations. One final snapshot of 290,451 entries took 15.37 ms in Studio. Bugs.all appeared in 13 previous server profile windows and zero during the final measured battle before the explicit snapshot.

The separate luau-web comparison used seven calls per version on the same 300,000-member fixture and verified entry order. Median Bugs.all time fell from 32.30 to 9.06 ms. The old wake implementation grew from 2,462 to 14,462 live members when 12,000 targets were in range. The new one held at 2,500. This reproduces a mechanism for the earlier excess without proving the exact historical trigger.

## Formation stepping and rig fallback

[Step samples](studio-step-samples.txt) use UTC times. Run 1 was on December 20 and runs 2–5 on December 21. All used the 300,000 request on GlassView outskirts with a six-stud start. The reference is run 2 of the [population samples](studio-population-samples.txt).

* Run 1 reused clean live ranks, cached target positions per tick, and staggered distant ground marches. Server median was 17.3 Hz, client median 17.0 FPS and startup included a 2.76-second server interval.
* Runs 2–5 also grouped marching audio and snapshot selection by formation ID. Run 2 overlapped a third Studio process and included a 37.45-second server interval. Run 3 overlapped shutdown of that process and Roblox startup timeouts. Both are retained for transparency and excluded from the comparison.
* Run 4 began after confirming the previous test process exited. Run 5 repeated the same build. The reference and both final runs had two Studio processes and one local player. AI and machine load varied.

Distant marching blocks outside 400 studs in bands 5 and 6 can defer up to two movement ticks. They consume accumulated time on the next update, including on entry to combat. March sounds are checked every fifth simulation tick. Incomplete rigs use basic animation when keyed walking lacks a valid head, lower leg or foot. The regression tests cover missing and partial feet, unchanged live ranks, promotion to combat, removal during targeting, and target cache expiry.

Server milliseconds per call are estimates from consecutive PROF timestamps. Multiply each reported ms/s by the elapsed window and divide the summed milliseconds by summed calls, excluding the first partial report. The formation timer is part of Bugs.step. Rate medians and worst intervals use all TELHILOAD windows.

| Metric | Population reference | Step run 4 | Step run 5 |
|---|---:|---:|---:|
| Estimated Bugs.step ms/call | 42.65 | 32.47 | 31.16 |
| Estimated formation ms/call | 21.17 | 14.66 | 14.39 |
| Median server Hz | 18.15 | 16.50 | 17.25 |
| Median client FPS | 16.1 | 18.4 | 15.5 |
| Worst server interval ms | 327 | 6855 | 7034 |
| Worst client interval ms | 795 | 5647 | 2749 |
| Active peak | 2500 | 2500 | 2492 |
| Peak fighting formations | 849 | 899 | 930 |

Both final runs logged zero over-cap observations and zero BugAnim errors. The last server samples counted 289,913 and 289,520 troops. Script time improved, but overall rates and stalls did not consistently improve. The worst server pauses were in the first window. The median of the five-second server window maxima also worsened from 106 to 288 and 367 ms. Isolate startup, engine and memory costs with separate server and client profiling before attributing the stalls to specific scripts.
