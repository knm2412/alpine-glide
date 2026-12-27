# Alpine Glide

A skiing game for the MacBook trackpad. Each finger is a ski.

Alpine Glide is a fun game for all ages where you can ski different mountains and slopes of different difficulties and heights.

**Status:** early. You can free ski, do tricks and learn them in Ski School. Trails, slalom and the other modes are still to come. See [PLAN.md](PLAN.md) for what comes next.

## Controls

| Fingers | Skis |
| --- | --- |
| Slide both left or right | Carve a turn |
| Spread apart | Snowplow, which brakes |
| One forward, one back | Stagger your stance |
| Lift one | That ski comes off the snow |
| Throw both forward and off | Jump. Faster throws go higher |

Wherever your two fingers land becomes "straight ahead". Gravity supplies the speed.

## Tricks

Throw your fingers off to jump, then put them back down in the air and move them. Tricks in one jump combine for more points.

| In the air | Trick |
| --- | --- |
| Swipe both sideways | 360 Spin, keep going for a 720 |
| Pull both back | Backflip |
| Push both forward | Front Flip |
| Spread apart | Spread Eagle |
| Pinch together | Iron Cross |
| One forward, one back | Daffy |

| On the snow | Trick |
| --- | --- |
| Lift one finger | One-Ski Glide |
| Pull both back and hold | Tail Press |
| Push both forward and hold | Nose Press |
| Quick twist, one forward and one back | Butter 360 |

**Ski School** teaches all of these. Each lesson plays a demo, with blue and red dotted lines showing where each finger goes, then gives you a turn. Time slows down in the air while you learn.

## Keys

| Key | Action |
| --- | --- |
| Tab, arrows, Space | Choose in the menu. Clicking works too |
| Space | In a lesson: skip the demo, or watch it again |
| N | Next lesson, or skip a test step |
| C | Switch between third person and first person |
| T | Change to the next trail mood |
| H | Hide or show the panels |
| R | Restart the trackpad test |
| Esc | Menu, and release the pointer |
| Command-Q | Quit |

While you ski, the game is set up to block the system swipes that switch screens or open Mission Control and Notification Center. They return when you press Esc or quit. Your Mac's trackpad settings are never changed.

## Build and run

Needs a Mac with Apple silicon, macOS 14 or later, a trackpad, and the Xcode Command Line Tools (`xcode-select --install`). Full Xcode is not required.

```sh
./build.sh          # builds build/Alpine Glide.app
open "build/Alpine Glide.app"
swift run SelfTest  # checks the finger tracking and control logic
"build/Alpine Glide.app/Contents/MacOS/AlpineGlide" --autoplay  # the live game plays every trick itself
```

The trackpad test saves its measurements to `TestResults/latest.json`, and the speed of your throws goes to `TestResults/throws.json`.

## Code

- `Sources/SkiInput`: finger tracking, ski controls, motion, tricks, lessons and the trackpad test. No UI.
- `Sources/AlpineGlide`: the app, Metal renderer and on-screen panels.
- `Sources/SelfTest`: automated tests for `SkiInput`.
