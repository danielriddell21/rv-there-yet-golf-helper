# RV There Yet? Golf Helper

A small mod for Golf Heaven in *RV There Yet?* — get a lost ball back, and pick a round up again after a crash.

**Download:** https://github.com/danielriddell21/rv-there-yet-golf-helper/releases/latest

**See also:** the [collectibles map](https://danielriddell21.github.io/rv-there-yet-collectibles/), with every hat, pair of glasses and tape, plus a stocked save for each checkpoint on the other three maps.

## Using it

| Control | What it does |
|---|---|
| F6 | Puts your own ball back where you last hit it from. The lost shot still counts. |
| Automatic | Does the same if your ball falls 200 m below where you hit it. |
| F7 | Loads the saved scores and hole. Host only: ring the bell, press F7, then press it again within 10 seconds. |

Scores save to `golf-scores.txt` in the mod folder after every hole. Edit it to set the scores or the next hole yourself. Every player in the round needs one score, from 1 to 99, for each hole before `hole`:

```
round: 2026-01-31 20-15-00
hole: 4
player: ID | Name | 5 6 4
```

- Loaded rounds end normally, so they can unlock achievements for you and your friends.
- Only the host needs the mod for F7. Friends need it only to reset their own ball, which hasn't been tested yet.
- Filling in a friend's scorecard after loading hasn't been tested in co-op yet.
- Score files hold player names and IDs, so remove those before sharing one.

## Install

1. Close the game.
2. Install [UE4SS](https://github.com/UE4SS-RE/RE-UE4SS/releases) (a build that supports Unreal Engine 5.6) into the game's `Ride\Binaries\Win64` folder.
3. Copy the `GolfBallReset` folder from the download into `Win64\ue4ss\Mods`.

To uninstall, delete that `GolfBallReset` folder. Your saved scores are in it.

Tested with game build 23622 and UE4SS `v4.0.0-78-g1d204159`. Unofficial and fan-made. Use at your own risk.

## Development

It's plain Lua with no build step. The tests run without the game, using Lua 5.1 from this folder: `lua5.1 tests/reset_test.lua` and `lua5.1 tests/scores_test.lua`.
