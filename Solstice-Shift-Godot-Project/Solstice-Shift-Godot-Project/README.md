# Solstice Shift: the Godot project built by Gemini 4 Carbon

A 2D endless runner for PC in which the player switches between three forms (fox, moth, pangolin) while running. Every
part of it is code: GDScript and shaders, with no image, audio or font files. It was written by an AI model for an AI
Vice video in which two models were given the same task and the same two reference videos.

- Model: Google Gemini 4 Carbon, reasoning level High.
- Tool: Google Antigravity IDE, Turbo mode.
- Built on 2026-11-11 from two prompts: the game prompt, then one follow-up prompt.
- This is the project as it stood after the follow-up prompt, which asked for the creatures to match the reference
  videos (white fox, moth, pangolin) with a glow around the character. The first build is not included: the follow-up
  edited the same files in place, so no separate copy of the first build exists.
- The prompts, the reference videos and the concept images are in the separate download
  "Prompts-And-Reference-Inputs".

## What is inside

- `solstice_shift/`: the Godot project, 31 files, no binary assets.
  - `project.godot` and `scenes/main.tscn` (a single node that runs `scripts/game_world.gd`; everything else is created
    by code at start-up).
  - `scripts/`: 11 GDScript files, 5,309 lines, with their 11 `.uid` files.
  - `shaders/`: 4 shader files, 244 lines, with 3 `.uid` files
    (`character_glow.gdshader` has none; Godot writes it the first time the project is opened).
  - The `.godot/` cache folder is not included; Godot rebuilds it on first open.
- `Reports/`: the model's own write-ups, as privacy-edited copies (see "Privacy edits").
  - `final-report-first-build.md`: the model's closing message for the first build: how it says it built the game, and
    the time, token and cost figures quoted below. It describes the first build, which is not in this download.
  - `final-report-follow-up.md`: the model's closing message after the follow-up prompt.
  - `walkthrough.md`: the model's illustrated walkthrough in its post-follow-up version (the model overwrote the
    first-build version). The `carousel` block is the IDE's own format; the pictures it lists are in `screenshots/`.
  - `screenshots/`: 10 PNG files the model captured from its own automated playtest of this build: nine frames at
    3456 x 1978 and one 1560 x 780 close-up sheet.
  - `playtest_report.json`: the telemetry file written by that same automated playtest.
- `MANIFEST.json`: every file with its size and SHA-256.

## How to open and run

Use Godot 4.7.2, the version this download was tested with (the standard build; the .NET build is not needed).
`project.godot` declares feature level 4.6, and Godot 4.6.3 passed the same test. The model's report says it ran
the game in both versions.

1. Unzip the download.
2. Start Godot, choose Import in the Project Manager, pick `solstice_shift/project.godot` and open it. Wait for the first
   scan to finish, then press F5 (Run Project).

From a terminal (replace `godot` with the path of your Godot 4.7.2 binary):

```sh
godot --headless --path solstice_shift --import    # once, to build the .godot cache
godot --path solstice_shift                        # play
```

Do the import step (or open the project once in the editor) before running from a terminal. The scripts refer to each
other by class name, and Godot only learns those names when it scans the project. In the release test, a fresh unzip
started with `godot --path solstice_shift` alone failed to load the main script (parse errors such as
`Could not find type "ChunkBuilder"`) and the game did not start.

Tested before release: this ZIP was unzipped into an empty folder and run headless with Godot 4.7.2 on macOS (Apple
silicon), with an empty user-data folder. The import finished without errors or warnings; the title screen booted and
ran for 600 frames; then the game's own automated playtest (`-- --playtest <folder>`, a bot that plays the game) ran
through all four biomes to 1,110 m and the game quit by itself with exit code 0. None of these runs printed a script or
parse error. Godot 4.6.3 gave the same result.

The game saves progress and settings to `solstice_shift_save.json` in Godot's user-data folder for "Solstice Shift"
(Project > Open User Data Folder in the editor). Delete that file to reset records and unlocks; the game has no reset
button.

## Controls

Keyboard, plus mouse clicks on the on-screen buttons. Read from `scripts/game_world.gd` and `scripts/hud_controller.gd`.

| Action | Keys |
| :--- | :--- |
| Start a run (title screen) | Space or Enter, or click PLAY |
| Jump (fox), wing flap in the air (moth), short hop (pangolin) | Space, W or Up |
| Slide on the ground (fox), dive (moth), fall faster (pangolin) | S, Down or Ctrl (hold) |
| Change to fox / moth / pangolin | 1 / 2 / 3, or J / K / L, or Z / X / C, or click the three cards at the top |
| Next form / previous form | E or Tab / Q |
| Pause and resume | Esc or P |
| Quick restart | R |
| Back to the title screen | T while paused, T or Esc on the results screen |
| Run again (results screen) | Space, Enter or R |
| Title screen: change scarf colour ("aspect"), once others are unlocked | A / D or Left / Right |
| Title screen: milestones panel / comfort and audio panel | M / O (the settings inside are clicked with the mouse) |

What the forms do, as the title screen puts it: Spirit Fox "Fast Sprint · [SPACE] Leap · [S] Slide", Luna Moth "Soaring
Glide · Updrafts · [S] Dive", Pangolin "Slope Overdrive · Shatter Monoliths". The moth glides and rises in updrafts; only
the pangolin breaks the stone monoliths; low arches need the fox's slide or the pangolin. A run starts with three
"spirit flames"; a hit or a fall costs one, and the run ends when none are left. The personal best is the distance reached.

## Measured facts

Time, tokens and cost were **self-measured**: the model computed them from its own session log and reported them in
its closing message for the first build (`Reports/final-report-first-build.md`). No outside meter was used. The rates
are the ones the model stated; they were not checked against a price list here.

| First build (first prompt only) | As reported by the model |
| :--- | ---: |
| Wall-clock time | 46 minutes 48 seconds (2026-11-11T12:54:32-06:00 to 2026-11-11T13:41:20-06:00) |
| Uncached input tokens | ~546,820 |
| Cached input tokens | ~7,292,769 |
| Output + thinking tokens | ~163,324 |
| Total tokens processed | ~8,002,913 |
| Cost at the introductory API rate ($2.00 / $0.10 / $10.00 per 1M uncached input / cached input / output, active 2026-11-11 through 2026-11-30) | $3.46 |
| Cost at the standard API rate ($4.00 / $0.20 / $20.00 per 1M, from 2026-12-01) | $6.91 |

- Recomputed for this release from those token counts and rates: $3.4562 and $6.9123, which round to $3.46 and
  $6.91 and match the reported figures to the cent.
- The totals are marked "~" because the model estimated its last turn; the part it read from the log (through step 54:
  546,170 / 7,054,269 / 161,174) equals the sums in the IDE's session log exactly.
- Follow-up prompt: the IDE showed "Worked for 38m" and then "Worked for 6m". The model gave no token or cost report
  for it, so the figures above cover the first build only.
- Size of the first build, as the model reported it: 4,779 lines across 11 GDScript files and 3 shaders.
- Size of this build, counted for this release: 5,553 lines (5,309 in 11 GDScript files, 244 in 4 shader
  files), plus the 6-line scene file and `project.godot`.
- The model's own playtest of this build (self-measured; `Reports/playtest_report.json`, a bot at double game speed): 1,110 m in
  80.2 s of game time, 22 monoliths broken, 128 form changes.

## Known limits (verified for this release)

- The release test ran headless only. Headless Godot uses a dummy renderer and a dummy audio driver, so the test exercised every script but did not compile the four shaders, draw a frame or play sound, and no windowed run was made from this ZIP. The project files are byte-identical to the model's project, whose last change predates the captures in `Reports/screenshots/`. Only macOS was tested; Windows and Linux were not.
- Running from a terminal needs the import step first (see "How to open and run").
- Keyboard and mouse only. There is no gamepad or touch input and no key remapping; the keys are fixed in `scripts/game_world.gd`.
- The window opens maximized (`window/size/mode=2` in `project.godot`). The in-game settings panel offers screen shake, glow strength, game pace (100% or 85%) and volume, and nothing else.
- The playtest mode (`godot --path solstice_shift -- --playtest <folder>`) is the model's test harness. It runs the game at double speed and saves its bot run into the normal save file: after one run in the release test the save held a best distance of 1,110 m, six of the eight milestones, all four scarf colours unlocked and the first-run hints switched off. Delete the save file afterwards for a fresh profile. In headless mode it also logs one engine error for each of its ten screenshots (the dummy renderer has no picture to save) and still writes `playtest_report.json`.
- When the game quits, Godot prints a warning that ObjectDB instances were leaked: the generated audio streams that were still playing. It appeared each time the game ran in the release test and does not affect play.
- A text mismatch in the milestones panel: "Monolith Breaker" is described as unlocking "Crimson Eclipse", while the code unlocks the scarf colour named "Solar Silk" (`scripts/save_manager.gd`).

## Privacy edits

Every shipped file was scanned for personal paths, names, e-mail addresses, IDs and host names. The project files
needed no edit and are byte-for-byte what the model wrote. The screenshots carry no metadata. Three report files were
edited (`MANIFEST.json` marks them `privacy_edited` and gives the SHA-256 of the original):

- `Reports/walkthrough.md`: file links into the project folder (absolute, with the user name) now point to the project copy in this download (5x); image paths into the IDE session folder (user name and session ID) now point to Reports/screenshots/ (7x).
- `Reports/final-report-first-build.md`: file links into the project folder (absolute, with the user name) now point to the project copy in this download (15x); links into the IDE session folder (user name and session ID) now point to the copy next to this file (1x); project path in the launch command (absolute, with the user name) is now /path/to/solstice_shift (1x).
- `Reports/final-report-follow-up.md`: file links into the project folder (absolute, with the user name) now point to the project copy in this download (6x); image paths into the IDE session folder (user name and session ID) now point to Reports/screenshots/ (1x); links into the IDE session folder (user name and session ID) now point to the copy next to this file (1x); project path in the launch command (absolute, with the user name) is now /path/to/solstice_shift (1x).

Not included: the IDE's session log and working files, the screen recordings, and the Godot cache and save data.

License: Creator terms (AI Vice Community)
