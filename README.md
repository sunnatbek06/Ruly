<img src="Ruly/Assets.xcassets/AppIcon.appiconset/icon.png" alt="Ruly app icon" width="100">

# Ruly · 1.1

An offline arcade game for iPhone by [@sunnatbek06](https://github.com/sunnatbek06).

Drag a glowing ball through a field of obstacles. Just as you get comfortable, gravity flips, your ball doubles in size or a ghost starts tracing your last few moves. Learn each rule on its own, then try to survive when they combine.

Built with Swift, SpriteKit and SwiftUI for iOS 17 and later. Four modes, 33 challenge stages and a daily challenge all work offline. No accounts, ads or downloads are needed to play.

## Play

Choose a mode and tap Play. Drag anywhere. Lift your finger to freeze time. The first 0.15 seconds of a lift are free, so you can reposition your thumb. Tap pause for a longer break. On return, drag to continue.

| Mode | New rule | Maximum | What changes |
| --- | ---: | ---: | --- |
| Classic | 15s | 4 | One hit ends the run. Freezing costs 90 points per second. |
| Chaos | 8s | 4 | The first pair arrives at 1:12. |
| Hardcore | 12s | 4 | Faster, denser obstacles, less collision forgiveness and double the freeze cost. |
| Zen | 20s | 2 | Slower hazards and free freezes. A hit costs 120 points and gives 1.5 seconds of protection. Pause and choose End run to bank the score. |

Each free play run opens with one interval to warm up. Then every rule gets a turn on its own, in a shuffled order. A two-second warning announces each switch. After the solo rounds, you play four different pairs and four different trios before reaching four rules. At each level the oldest rule leaves when a new one takes its place. Zen uses five solo rules and stays at pairs.

| Mode | First solo | First pair | First trio | First four |
| --- | ---: | ---: | ---: | ---: |
| Classic | 0:15 | 2:15 | 3:15 | 4:15 |
| Chaos | 0:08 | 1:12 | 1:44 | 2:16 |
| Hardcore | 0:12 | 1:48 | 2:36 | 3:24 |
| Zen | 0:20 | 2:00 | — | — |

Freezing or pausing stops this clock. The ghost replays your path from 2.2 seconds ago and becomes dangerous after fading in. Keep Moving measures distance traveled, including short loops. When a red ring closes, move the ball to reset it.

**Play again** starts a fresh set of hazards. **Same seed** repeats the random starting sequence in the same mode. Your movements still affect aimed obstacles and later spawns.

## Challenges and progress

All 11 courses are available offline. Each has three stages. Clear a stage to unlock the next one in that course, or replay any unlocked stage to improve its best score. The results screen offers the next stage immediately after a win. The first stages of the original six courses retain their layout seeds, wins and best scores.

| Course | Stage 1 | Stage 2 | Stage 3 |
|---|---|---|---|
| Going up | 20s | 28s | 36s |
| Just a whisker | 3 close calls | 5 close calls | 7 close calls |
| In my shadow | 1,500 points | 2,400 points | 3,300 points |
| Full house | 4 solo rounds | 6 solo rounds | 8 solo rounds |
| Night flight | 30s | 36s | 42s |
| Ricochet | 2,500 points | 3,300 points | 4,200 points |
| Switchback | 4 sides | 6 sides | 8 sides |
| Steady hand | 14s | 22s | 30s |
| Spin cycle | 16s | 24s | 32s |
| Hot streak | Chain 2 close calls | Chain 3 | Chain 4 |
| Four alarm | 24s | 32s | 40s |

- In Switchback, keep the ball’s center inside the lit strip for one second. The target then switches sides. In Steady hand, a freeze beyond the 0.15-second grace period resets the timer.
- In Hot streak, skim a different obstacle within six seconds of each close call to keep the chain alive. Freezing stops the countdown.
- Challenges introduce the listed rules in order, one at a time. Full house uses eight-second rounds. Four alarm cycles through four rules, each lasting six, eight or ten seconds depending on the stage.
- The daily course has three stages of its own. Its layout depends on the local date. Replaying a stage or finishing additional stages on the same date still counts as one daily win.
- Stats tracks runs, play time, close calls, longest runs, mode bests and nine achievements. Earn Unruly by clearing all 33 permanent stages. Daily and course scores stay separate from free play.
- Sound, selected mode and records stay on the device. The game saves at the results screen. If iOS closes the app during a run, that attempt is lost.

## Skins and trails

Open **Skins** beside the sound button. Pick **Balls** or **Trails**, tap an item to preview it with the other equipped piece, then tap **Equip**. Use the filter to see only unlocked items. The original Sunbeam ball and Afterglow trail are always available. The Skins button shows your equipped ball.

Every permanent stage has a different reward. A first clear adds the item to the collection and offers **Equip** on the results screen. You can keep your current look and equip it later. Cleared stages from earlier builds count automatically. Tap a locked item and choose **View stages** to see its goal. Replaying a stage can improve its best score.

| Course | Stage 1 | Stage 2 | Stage 3 |
|---|---|---|---|
| Going up | Cloud nine ball | Jetstream trail | Liftoff ball |
| Just a whisker | Paw prints trail | Mochi ball | Confetti trail |
| In my shadow | Boo ball | Echoes trail | Eclipse ball |
| Full house | Lucky stars trail | Eight ball | Royal flush trail |
| Night flight | Moonstone ball | Aurora trail | Saturn ball |
| Ricochet | Pop rocks trail | Hoops ball | Voltage trail |
| Switchback | Flip side ball | Twin fins trail | Bit bot ball |
| Steady hand | Heartbeat trail | Matcha ball | Petals trail |
| Spin cycle | Peppermint ball | Helix trail | Vortex ball |
| Hot streak | Embers trail | Sunny side ball | Meteor trail |
| Four alarm | Overdrive ball | Prism trail | Ruly ball |

Each local day's three stages award a dated trail, a ball and a star ball. The colors and patterns rotate and can recur. Daily editions stay in your collection after the date changes. The daily challenge and its rewards use the same local calendar day, including when you travel.

All rewards and choices are saved offline. Changing appearance leaves the collision radius, speed, scores, rules, ghost and seeded course layouts unchanged.

## Open on your iPhone

1. Open **Ruly.xcodeproj** in Xcode. Choose the Ruly app scheme.
2. Under Signing & Capabilities choose your team. The original bundle identifier is retained so installing over v1.0 with the same team can preserve its data. To keep both apps installed side by side, assign a different identifier to the new target. That starts a separate save.
3. Connect your iPhone, select it in Xcode, and press Run. Follow the trust and Developer Mode prompts if needed.
4. If you use Xcode's free Personal Team, account for its [seven-day provisioning period](https://developer.apple.com/help/account/basics/about-your-developer-account) on both legs of your trip. Test a cold launch in airplane mode before departure.

## Development

Run `sh tools/test.sh` from this folder. The script uses the Swift package to run the game logic, migration tests, collision regressions and bot simulations. It keeps DEBUG enabled for the test player. The Xcode app target builds independently of that test package.

In a Debug simulator launch, `-autoplay YES -course up` runs the first challenge with the test player. Use `-course switch-s2` for the second stage of Switchback. `-autoplay YES -rules 2 -idleAt 0.8` demonstrates a Keep Moving loss. Remove the arguments for normal play. The release build excludes the automated player.

Game logic, course definitions and saved records are in `Ruly/Core`. The SpriteKit scene, SwiftUI menus and sound playback are in `Ruly/Game`. The finished 1024 × 1024 icon lives in `Ruly/Assets.xcassets/AppIcon.appiconset`. Sounds are bundled with the app and can be regenerated with `tools/make_sounds.py`.
