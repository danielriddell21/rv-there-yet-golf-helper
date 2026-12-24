# RV There Yet? Golf Helper

A small mod for Golf Heaven in *RV There Yet?* — get a lost ball back.

**Download:** https://github.com/danielriddell21/rv-there-yet-golf-helper/releases/latest

## Using it

| Control | What it does |
|---|---|
| F6 | Puts your own ball back where you last hit it from. The lost shot still counts. |
| Automatic | Does the same if your ball falls 200 m below where you hit it. |

- Each player who wants to reset their own ball needs the mod. It hasn't been tested for friends who join yet.

## Install

1. Close the game.
2. Install [UE4SS](https://github.com/UE4SS-RE/RE-UE4SS/releases) (a build that supports Unreal Engine 5.6) into the game's `Ride\Binaries\Win64` folder.
3. Copy the `GolfBallReset` folder from the download into `Win64\ue4ss\Mods`.

To uninstall, delete that `GolfBallReset` folder.

Tested with game build 23622 and UE4SS `v4.0.0-78-g1d204159`. Unofficial and fan-made. Use at your own risk.

## Development

It's plain Lua with no build step. The tests run without the game, using Lua 5.1 from this folder: `lua5.1 tests/reset_test.lua`.
