-- GolfBallReset: a golf helper for "RV There Yet?", Golf Heaven only.
-- Requires UE4SS. See the README for what each key does.

local game = require("game")
local ballReset = require("ball_reset")
local roundRestore = require("round_restore")

local VERSION = "0.2.1"
local RESET_KEY, RESET_KEY_NAME = Key.F6, "F6"
local LOAD_KEY, LOAD_KEY_NAME = Key.F7, "F7"
local AUTO_RESET = true
local DEBOUNCE_SECONDS = 1.0
local CHECK_MS = 2000

local function onKey(key, name, action)
    local lastPress = nil
    RegisterKeyBind(key, function()
        ExecuteInGameThread(function()
            local now = os.clock()
            if lastPress and now - lastPress < DEBOUNCE_SECONDS then
                game.log(name .. " pressed again too soon, ignored")
                return
            end
            lastPress = now
            game.log(name .. " pressed")
            action(now)
        end)
    end)
end

local scripts = debug.getinfo(1, "S").source:gsub("^@", ""):gsub("\\", "/")
roundRestore.setFolder((scripts:gsub("[^/]*/[^/]*$", "")))

onKey(RESET_KEY, RESET_KEY_NAME, ballReset.onKey)
onKey(LOAD_KEY, LOAD_KEY_NAME, roundRestore.onKey)

LoopAsync(CHECK_MS, function()
    ExecuteInGameThread(function()
        if AUTO_RESET then
            ballReset.automaticCheck()
        end
        roundRestore.check()
    end)
    return false -- keep looping
end)

game.log("v" .. VERSION .. " loaded, " .. RESET_KEY_NAME .. " resets your ball, " .. LOAD_KEY_NAME .. " loads saved scores")
