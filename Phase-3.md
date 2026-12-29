# Tidy 7.0 • Phase 3 release checks

## Design and scope

On 29 December, the installed CleanMyMac 5.7.2 and Tidy 6.1 were compared using macOS accessibility geometry and app-window captures across the eight module tabs. The reference had existing results for several tabs. No reference cleanup, account connection or rescan was performed. Tidy keeps its own Blender artwork and storage semantics. The new Files layout uses a tall duplicate card and two stacked cards for large files and editing outputs. The original screen captures stay out of Git.

The 7.0 archive includes 506 WebP assets, comprising eight 9 × 7 viewpoint grids and two card images. The editable scenes were exported with Blender 5.3 and the angles rendered offline in Cycles with Metal. Poster-first transitions delay texture decoding by 180 ms on navigation. The active texture cache is bounded to 28 MiB and trims to at most four entries after 1.5 seconds. A key-window loss, occlusion, reduced motion, power and thermal gates stop tracking. The sky and halo pause while idle and resume when the user moves the pointer. These effects use Core Animation, separately from the Metal artwork.

## Measurement

Apple M1 Pro, 120 Hz maximum, connected to AC throughout. The offscreen release-mode fixture used the display clock and synthetic 60 Hz input. Values are medians per condition. Six-point-one used two trials, Automatic used three, Economy used two. The first three columns refer to a 12-second pointer sweep. The last two refer to 10 consecutive module switches including the settling period. Some tests overlapped other work on the machine. Results are indicative.

| Build / mode | Metal submissions/s | CPU s | Energy J | 10 switches J | Switch p95 overhead ms |
|---|---:|---:|---:|---:|---:|
| 6.1 | 78.75 | 1.708 | 4.186 | 2.733 | 39.19 |
| 7.0 Automatic | 109.33 | 1.965 | 4.291 | 4.040 | 15.72 |
| 7.0 Economy | 58.70 | 1.732 | 3.367 | 4.188 | 15.34 |

Automatic delivered more frame submissions during movement with a small increase in estimated process energy. Economy reduced sweep energy by about 20% relative to 6.1. Rapid switching used more energy in both modes. Stationary and hidden five-second samples showed zero new pose updates or angle loads. Peak fixture footprints reached approximately 116, 122 and 106 MiB respectively. The app-level samples of the installed builds over about 20 seconds showed 12 ms CPU and 18 mJ for 6.1, 20 ms CPU and 24 mJ for 7.0. Window state and monitoring activity can vary and the samples were brief.

Metal submissions are not presented frame rates. Switch overhead measures time beyond the 125 ms input interval. Process counters do not include all work done by WindowServer or other services. These tests do not measure battery life, physical trackpad smoothness, or unplugged behaviour. The power policy limits were unit checked. Use TIDY_DISPLAY_TEST=1 ./profile.sh . 3 5 12 and repeat with TIDY_TEST_MODE=Economy. Raw measurements are stored locally in Performance/Phase-3.

## Behaviour verified

- Native fixture navigation, staged motion and resize checks across eight modules and both gallery destinations. Thirty manager routes rendered at 970 × 654 and 1512 × 982. Other checks cover standard-size results, both review appearances, simulated access outcomes, missing scope and saved scans.
- The isolated test exercised a newly created folder, an open child file, protected paths, root policy, symlink and hard-link rejection, nested changes and confirmation safeguards. Two generated folders were moved to Finder Trash and restored using their receipts. The check did not move personal files.
- Live process checks are scoped to the current user. They cannot detect every dependency or protect against all changes between check and move. Roots, package contents, protected folders and known sync paths remain restricted. External hardware and remote provider permissions were not tested.
- Quick Look was exercised on generated PNG, MOV and WAV fixtures. Duplicate byte comparisons, retained references, saved index, incremental journal replay, failure recovery and reopen fixture passed. No physical listening or playback-quality claim is implied.

## 7.0.1 follow-up

A live restart successfully launched Tidy but left the helper displaying its recovery alert. The helper now checks the replacement bundle path and PID, waits before warning and exits when the replacement is detected. Even a delayed error alert is bounded. The native relaunch fixture passed. Power measurements above apply to 7.0. The motion code is unchanged.

The partial indicator propagates from skipped children. The inspector now counts cloud placeholders, separate volumes and read failures in a selected folder on demand using the in-memory index. No cloud content is downloaded to calculate this breakdown. The new fixture checks these categories separately. A successful protected-directory probe only describes the tested paths.
