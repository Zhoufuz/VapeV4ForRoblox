# Timer slowdown regression

The old below-1 implementation interpolated the root's position and velocity back toward the pre-physics snapshot. In a Studio reproduction, 0.5x never left the floor. The offline tests only tested interpolation and missed the native Humanoid jump failure.

Slowdown now scales walking and takeoff speed by `r`, and compensates character gravity to `g * r^2` with a local VectorForce. This preserves the ballistic height while extending travel time. JumpHeight scales by `r^2` because Roblox derives takeoff speed from height and world gravity. A takeoff-only velocity limit prevents the Humanoid's ground support from adding excessive lift under reduced gravity. No position rewinding or anchoring is used.

This is local walking/jumping/falling slowdown, not an engine-wide clock change. Native Humanoid state durations are not scaled, so measured jump height and duration are approximate. Animation clocks, server logic, and arbitrary game-specific forces are not retimed. See the official [Humanoid reference](https://create.roblox.com/docs/reference/engine/classes/Humanoid) and [VectorForce reference](https://create.roblox.com/docs/reference/engine/classes/VectorForce).

## Offline checks

```powershell
node scripts/test-timer.mjs .git/validation/luau/luau.exe
node scripts/test-stuck.mjs .git/validation/luau/luau.exe
node scripts/build.mjs --check
```

The Timer checks cover both jump settings, float32 property round trips over 600 frames, ballistic formulas, changing rates in midair, changed mass/gravity, external property changes, teleports, death, seats, anchoring, Stuck, replacement characters, unload, and the existing acceleration failure cleanup. These checks do not simulate the Roblox Humanoid controller.

## Studio checks

```powershell
node scripts/build-timer-studio-test.mjs
```

Open the generated `.git/validation/TimerRegression.rbxlx` in a separate Studio window and press Play. The place contains the actual Timer source in a ModuleScript and the client harness in `Timer.studio.client.luau`. Only the Vape UI/entity adapters are substituted; physics, Humanoid, inputs and server respawning run in Roblox. Read `ReplicatedStorage.TimerResults.Value` on the server or the `TIMER_TEST` output. Success ends with `"complete":true,"ok":true` (JSON key order may differ). It does not run the above-1 executor-only stepping path.

Verified on 2026-12-06 in an isolated R15 Studio play session, with default gravity 196.2, WalkSpeed 16, JumpPower 50 and JumpHeight 7.2:

| Rate | Walking speed (studs/s) | JumpPower height (studs) | JumpPower flight (s) | JumpHeight height (studs) | JumpHeight flight (s) | Fall from Y=60 (s) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 15.933 | 7.265 | 0.571 | 7.307 | 0.617 | 0.779 |
| 0.5 | 7.967 | 6.974 | 1.083 | 7.258 | 1.125 | 1.538 |
| 0.1 | 1.594 | 6.412 | 4.954 | 7.215 | 5.333 | 7.592 |
| 0.9 | 14.400 | 7.244 | 0.621 | 7.335 | 0.675 | — |

Durations sum PostSimulation delta times; jump flight ends on descending to within 0.5 studs of the starting height. Each test uses a short jump press. Moving jump at 0.5x also passed, followed by midair rate changes, disabling, entity notifications and an actual server `LoadCharacterAsync` respawn while Timer remained enabled. The new character slowed correctly and disabling restored its settings and removed the force. R6 and third-party game/executor behavior were not tested in this run.
