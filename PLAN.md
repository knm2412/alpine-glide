# Alpine Glide: plan

A skiing game for the MacBook trackpad. Each finger is one ski on a macbook trackpad.

## Decisions
- **Controls:** direct skis. Each ski follows its finger. Slide both to carve, spread to snowplow, one ahead to stagger, throw both forward and off to jump. Gravity gives speed.
- **Camera:** third person and first person, switchable. No person is ever shown, only the skis.
- **Trails:** each has a top and a bottom. A chairlift takes you up, and at the bottom you choose to ride it to a different trail.
- **Modes, picked from a menu:** Free Ride, Slalom, Tricks, Explore.
- **Tech:** native Swift + Metal, no engine. Lowest input lag, and suits an M2 with 8 GB.

## Milestones
1. **Trackpad Lab (passed 9/9 on 2026-12-27).** Prove two-finger tracking, with a guided test and measurements. Includes the first version of the renderer.
2. **Ski feel (now).** Jumps, tricks with catching, Ski School, 36 mountain trails, Hills (mounds), ski jumps, trees you can hit, bendy flags, wipeouts and the start screen added. Tune turning, edging, braking and speed from real test results.
3. **Trails (built, being tuned).** Winding runs with gates, a timer and best times, the chairlift, and the choice at the bottom. Also rails, poles, powder, stacked points, coins and the title screen.
4. **Menu and Free Ride.** Obstacles, crashes, score.
5. **Slalom, Tricks, Explore.**
6. **Sound and polish.** Wind, edge sound, haptics, music, performance pass.

Milestone 2 should not start until the Trackpad Lab passes on the real trackpad. 
make ski jumps (done)
