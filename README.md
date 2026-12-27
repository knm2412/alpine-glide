# Alpine Glide

A skiing game for the MacBook trackpad. Each finger is a ski.

Alpine Glide is a fun game for all ages where you can ski different mountains and slopes of different difficulties and heights.

**Status:** early. Right now this is the **Trackpad Lab**, a test app that proves the two-finger controls before the full game is built. See [PLAN.md](PLAN.md) for what comes next.

## Controls

| Fingers | Skis |
| --- | --- |
| Slide both left or right | Carve a turn |
| Spread apart | Snowplow, which brakes |
| One forward, one back | Stagger your stance |
| Lift one | That ski comes off the snow |
| Throw both forward and off | Jump. Faster throws go higher |

Wherever your two fingers land becomes "straight ahead". Gravity supplies the speed.

| Key | Action |
| --- | --- |
| Space | Start |
| Esc | Pause and release the pointer |
| C | Switch between third person and first person |
| T | Change to the next trail mood |
| J | Practise jumps |
| R | Run the full control test |
| N | Skip a test step |
| H | Hide or show the panels |
| Command-Q | Quit |

While you ski, the game is set up to block the system swipes that switch screens or open Mission Control and Notification Center. They return when you press Esc or quit. Your Mac's trackpad settings are never changed.

## Build and run

Needs a Mac with Apple silicon, macOS 14 or later, a trackpad, and the Xcode Command Line Tools (`xcode-select --install`). Full Xcode is not required.

```sh
./build.sh          # builds build/Alpine Glide.app
open "build/Alpine Glide.app"
swift run SelfTest  # checks the finger tracking and control logic
```

The guided test saves its measurements to `TestResults/latest.json`, and jump practice to `TestResults/jumps.json`.

## Code

- `Sources/SkiInput`: finger tracking, ski controls, motion and the guided test. No UI.
- `Sources/AlpineGlide`: the app, Metal renderer and on-screen panels.
- `Sources/SelfTest`: automated tests for `SkiInput`.
