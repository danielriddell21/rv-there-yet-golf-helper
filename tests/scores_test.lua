-- Saving and loading scores, with a stand-in for the game. Run from the project folder.
package.path = "GolfBallReset/Scripts/?.lua;" .. package.path

local realOpen, realDate, realPrint = io.open, os.date, print
local passed, failed = 0, 0

local function check(name, ok, detail)
    if ok then passed = passed + 1 else failed = failed + 1 end
    realPrint((ok and "PASS " or "FAIL ") .. name .. (ok and "" or "\n  " .. tostring(detail)))
end

-- Unknown members raise an error, so a misspelled game name fails the test.
local address = 0
local function object(fields, fullName)
    address = address + 1
    local own = address
    fields.IsValid = fields.IsValid or function() return true end
    fields.GetAddress = function() return own end
    fields.GetFullName = function() return fullName or "Thing /Game/Ride/Maps/GolfLevel.GolfLevel:X" end
    local store = fields
    return setmetatable({}, {
        __index = function(_, key)
            if store[key] == nil and key ~= "CurrentHole" and key ~= "PlayerState" then
                error("unexpected member " .. tostring(key))
            end
            if store[key] == nil then return setmetatable({}, { __index = function(_, k)
                if k == "IsValid" then return function() return false end end error("nil object " .. k) end }) end
            return store[key]
        end,
        __newindex = function(_, key, value) store[key] = value end,
    })
end

local function text(value) return { ToString = function() return value end } end

-- Lua 5.1 has no length metamethod for tables, but userdata has one.
local function array(values)
    local proxy = newproxy(true)
    local meta = getmetatable(proxy)
    meta.__len = function() return #values end
    meta.__index = function(_, key)
        if key == "Empty" then return function() for i = #values, 1, -1 do values[i] = nil end end end
        assert(key <= #values, "read past the end")
        return values[key]
    end
    meta.__newindex = function(_, key, value)
        if values.broken and value == values.broken then return end
        for i = #values + 1, key do values[i] = 0 end
        values[key] = value
    end
    return proxy
end

local function newWorld(options)
    options = options or {}
    local w = { files = options.files or {}, logs = {}, shown = {}, calls = {}, clock = 100, date = 0 }
    local function call(name) w.calls[#w.calls + 1] = name end

    w.holes = {}
    for i = 1, 9 do w.holes[i] = object({ HoleNumber = i, HolePar = 4 }) end
    w.cards = {}
    function w.join(name, id)
        local player = object({ GetPlayerName = function() return text(name) end })
        local strokes = {}
        w.cards[#w.cards + 1] = object({ PlayerState = player, PlayerId = id, StrokesPerHole = array(strokes),
            bFinishedCurrentHole = true, PendingBall = 1 })
        local entry = { player = player, strokes = strokes, card = w.cards[#w.cards] }
        w[name] = entry
        return entry
    end
    w.join("Ann", "id-a")
    w.join("Bob", "id-b")
    w.manager = object({
        CurrentHole = w.holes[1], MaxStrokesOverPar = 10, Scorecards = array(w.cards),
        PlayersFinishedCurrentHole = array({ 1, 2 }),
        HasAuthority = function() return not options.client end,
        IsRoundInProgress = function() return w.playing ~= false end,
        IsPlayoffInProgress = function() return w.playoff == true end,
        OnRep_Scorecards = function() call("scorecards") w.redraw(w.shownCard) end,
        OnRep_CurrentHole = function() call("hole") end,
        NextPlayerTurn = function() call("turn") w.turnHole = w.manager.CurrentHole.HoleNumber end,
        UnregisterBallInFlight = function() call("notflying") end,
        UnregisterGolfBall = function() call("unregister") end,
    })
    w.ball = object({ OwningPlayerState = w.Ann.player, K2_DestroyActor = function() call("destroy") end })
    local hud = object({ PlayersTurn = 1,
        PlayerTurnNotificationText = object({ SetText = function(_, t)
            if options.noHud then error("no hud") end
            w.shown[#w.shown + 1] = t end }),
        PlayAnimation = function() end }, "WG /Engine/Transient.X")

    -- What the game's scorecard does on every PC: when a player's total changes,
    -- it fills in the box for the current hole, unless that score is 0.
    w.shownCard, w.friendsCard = {}, {}
    function w.redraw(card)
        for _, name in ipairs({ "Ann", "Bob" }) do
            local shown = card[name] or { total = 0, boxes = {} }
            card[name] = shown
            local total, hole = 0, w.manager.CurrentHole.HoleNumber
            for _, count in ipairs(w[name].strokes) do total = total + count end
            if total ~= shown.total and (w[name].strokes[hole] or 0) > 0 then
                shown.boxes[hole], shown.out = w[name].strokes[hole], total
            end
            shown.total = total
        end
    end
    function w.boxes(card, name)
        local list = {}
        for hole = 1, 9 do list[hole] = card[name] and card[name].boxes[hole] or "." end
        return table.concat(list, " ")
    end
    w.toPar = {}
    local function row(name)
        return object({ PlayerStateToRepresent = w[name].player,
            UpdateTotalRelativeToPar = function(_, total) w.toPar[name] = total end })
    end
    w.rows = { row("Ann"), row("Bob") }
    ExecuteInGameThread = function(run) run() end
    LoopAsync = function(_, run) w.loop = run end
    -- Runs the steps of a load. The friend's PC catches up after each one.
    function w.finish(steps)
        for _ = 1, steps or 50 do
            if not w.loop then return end
            if w.loop() then w.loop = nil end
            if w.manager then w.redraw(w.friendsCard) end
        end
    end

    FText = function(t) return t end
    FindFirstOf = function() return w.manager end
    FindAllOf = function(class)
        if class == "BP_GolfHole_C" then return w.holes end
        if class == "BP_Interactable_GolfBall_C" then return { w.ball } end
        if class == "WG_PlayerHUD_Golf_C" then return { hud } end
        if class == "WG_ScoreCardRow_PlayerScore_C" then return w.rows end
        return {}
    end
    StaticFindObject = function()
        if options.noIds then return nil end
        return { Conv_FUniqueNetIdReplToString = function(_, id) return text(id) end }
    end
    io.open = function(path, mode)
        assert(path:sub(1, 4) == "mod/", path)
        local name = path:sub(5)
        if mode == "r" then
            local body = w.files[name]
            return body and { read = function() return body end, close = function() end }
        end
        w.files[name] = ""
        return { write = function(_, body) w.files[name] = body return true end, close = function() return true end }
    end
    os.date = function() w.date = w.date + 1 return (options.prefix or "round") .. w.date end
    print = function(line) w.logs[#w.logs + 1] = line end

    for _, module in ipairs({ "game", "score_file", "round_restore" }) do package.loaded[module] = nil end
    w.restore = require("round_restore")
    w.restore.setFolder("mod/")
    function w.tick() w.restore.check() end
    function w.press(wait) w.clock = w.clock + (wait or 2) w.restore.onKey(w.clock) w.finish(w.hold and 0) return w.shown[#w.shown] end
    function w.play(hole, ann, bob)
        w.Ann.strokes[hole], w.Bob.strokes[hole] = ann, bob
        w.manager.CurrentHole = w.holes[hole + 1]
        w.tick()
    end
    function w.log() return table.concat(w.logs) end
    w.tick()
    return w
end

local MAIN = "golf-scores.txt"
local function file(hole, ...)
    return "round: old\nhole: " .. hole .. "\nplayer: " .. table.concat({ ... }, "\nplayer: ") .. "\n"
end
local GOOD = file(4, "id-a | Ann | 9 10 11", "id-b | Bob | 12 13 14")
local function strokes(entry) return table.concat(entry.strokes, " ") end

-- Saving
local w = newWorld()
w.play(1, 5, 6) w.play(2, 7, 8)
check("saves after each hole", w.files[MAIN]:find("hole: 3", 1, true) and w.files[MAIN]:find("id-a | Ann | 5 7", 1, true)
    and w.files[MAIN]:find("id-b | Bob | 6 8", 1, true), w.files[MAIN] .. w.log())
check("keeps a file per round", w.files["golf-scores round1.txt"] == w.files[MAIN])
local savedFiles = w.files

-- The crash story: new session, bell, then F7 twice.
w = newWorld({ files = savedFiles, prefix = "later" })
local first = w.press()
check("first press only asks", first == "Press again to load: hole 3, scores for 2" and #w.calls == 0 and strokes(w.Ann) == "", first)
local second = w.press()
check("second press loads scores and hole", second == "Loaded hole 3, scores for 2" and strokes(w.Ann) == "5 7"
    and strokes(w.Bob) == "6 8" and w.manager.CurrentHole.HoleNumber == 3, second .. w.log())
check("starts one turn, on the loaded hole", table.concat(w.calls, " ") == "notflying unregister destroy" .. (" hole scorecards"):rep(3) .. " turn" and w.turnHole == 3, table.concat(w.calls, " "))
check("clears the finished marks", w.Ann.card.bFinishedCurrentHole == false and #w.manager.PlayersFinishedCurrentHole == 0)
w.play(3, 4, 4)
check("keeps saving after a load", w.files[MAIN]:find("Ann | 5 7 4", 1, true) ~= nil, w.files[MAIN])
check("old round's own file is untouched", w.files["golf-scores round1.txt"]:find("hole: 3", 1, true) ~= nil)

w = newWorld({ files = { [MAIN] = GOOD } })
w.press() local late = w.press(11)
check("asks again after 10 s", late:find("Press again", 1, true) == 1 and #w.calls == 0, late)

-- What the scorecards show. Going straight to the hole left them blank.
w = newWorld()
w.Ann.strokes[1], w.Bob.strokes[1] = 8, 14 w.manager:OnRep_Scorecards()
w.files[MAIN] = GOOD
w.press() w.press()
check("host's scorecard shows every loaded hole", w.boxes(w.shownCard, "Ann") == "9 10 11 . . . . . ."
    and w.boxes(w.shownCard, "Bob") == "12 13 14 . . . . . .", w.boxes(w.shownCard, "Ann"))
check("a friend's scorecard does too", w.boxes(w.friendsCard, "Ann") == "9 10 11 . . . . . ."
    and w.boxes(w.friendsCard, "Bob") == "12 13 14 . . . . . .", w.boxes(w.friendsCard, "Bob"))
check("totals are right", w.shownCard.Ann.out == 30 and w.friendsCard.Bob.out == 39 and w.toPar.Ann == 18 and w.toPar.Bob == 27)

-- Things that happen halfway through a load
w = newWorld({ files = { [MAIN] = GOOD } }) w.hold = true
w.press() w.press() w.finish(2) w.tick()
check("no saving halfway", w.files[MAIN] == GOOD and w.manager.CurrentHole.HoleNumber == 2, w.log())
check("ignores F7 while loading", w.press() == "Still loading")
w.Bob.card.PlayerState = nil w.finish()
check("a friend leaving halfway undoes the load", w.shown[#w.shown]:find("a player left", 1, true) and (w.Ann.strokes[1] or 0) == 0
    and w.manager.CurrentHole.HoleNumber == 1 and w.turnHole == 1 and w.files[MAIN] == GOOD, w.log())
w = newWorld({ files = { [MAIN] = GOOD } }) w.hold = true
w.press() w.press() w.finish(1) w.calls = {} w.manager = nil w.finish()
check("leaving the level stops the load", #w.calls == 0 and w.loop == nil and w.log():find("the round is over", 1, true), w.log())
w = newWorld({ files = { [MAIN] = GOOD } }) w.rows = { {} }
w.press() w.press()
check("still loads if the totals can't show", w.manager.CurrentHole.HoleNumber == 4 and strokes(w.Ann) == "9 10 11", w.log())

-- A new round must not overwrite a lost one
w = newWorld({ files = { [MAIN] = GOOD } })
w.play(1, 5, 5)
check("new round leaves the lost round alone", w.files[MAIN] == GOOD and w.files["golf-scores round1.txt"] ~= nil, w.files[MAIN])
w.play(2, 5, 5) w.play(3, 5, 5)
check("new round takes over once as far", w.files[MAIN]:find("Ann | 5 5 5", 1, true) ~= nil, w.files[MAIN])
w = newWorld({ files = { [MAIN] = "oops" } })
w.play(1, 5, 5)
check("a file with a mistake isn't overwritten", w.files[MAIN] == "oops")

-- Ending
local function lastHole(world)
    for hole = 1, 8 do world.play(hole, 5, 5) end
    world.Ann.strokes[9], world.Bob.strokes[9] = 6, 6
end
w = newWorld() lastHole(w) w.calls = {}
w.playing = false w.manager.CurrentHole = nil w.tick()
check("normal ending is saved as finished", w.files[MAIN]:find("hole: finished", 1, true) and w.files[MAIN]:find("5 5 5 5 5 5 5 5 6", 1, true), w.files[MAIN] .. w.log())
check("normal ending isn't touched", #w.calls == 0 and w.holes[1].HoleNumber == 1)
w.playing = true w.manager.CurrentHole = w.holes[1]
check("finished round can't be loaded", w.press() == "That saved round is finished")
w = newWorld({ files = { [MAIN] = GOOD } })
w.press() w.press()
for hole = 4, 8 do w.play(hole, 5, 5) end
w.Ann.strokes[9], w.Bob.strokes[9] = 6, 6 w.calls = {} w.playing = false w.manager.CurrentHole = nil w.tick()
check("loaded round ends normally too", #w.calls == 0 and w.files[MAIN]:find("hole: finished", 1, true) ~= nil, w.log())
w = newWorld() lastHole(w) w.playoff = true w.manager.CurrentHole = w.holes[9] w.tick()
local before = w.files[MAIN] w.manager.CurrentHole = w.holes[1] w.tick()
check("playoff doesn't start a new save", before:find("finished", 1, true) and w.files[MAIN] == before and w.date == 1)
w = newWorld() for hole = 1, 8 do w.play(hole, 5, 5) end
w.playing = false w.tick()
check("dropped round isn't called finished", w.files[MAIN]:find("hole: 9", 1, true) ~= nil)

-- Refusals. Nothing may change.
local function refuses(name, want, body, setup, options)
    options = options or {}
    options.files = { [MAIN] = body }
    local world = newWorld(options)
    if setup then setup(world) end
    local a, b = strokes(world.Ann), strokes(world.Bob)
    world.press() local got = world.press()
    check("refuses " .. name, got and got:find(want, 1, true) and #world.calls == 0
        and strokes(world.Ann) == a and strokes(world.Bob) == b, tostring(got) .. "\n" .. world.log())
end
refuses("when not the host", "Only the host", GOOD, nil, { client = true })
refuses("without a round", "Ring the bell", GOOD, function(x) x.playing = false end)
refuses("outside Golf Heaven", "Not in Golf Heaven", GOOD, function(x) x.manager = nil end)
refuses("in a playoff", "playoff", GOOD, function(x) x.playoff = true end)
refuses("no file", "no score file yet", nil)
refuses("0 strokes", "hole 2: use 1 to 99", file(4, "id-a | Ann | 9 0 9", "id-b | Bob | 9 9 9"))
refuses("100 strokes", "can't read", file(4, "id-a | Ann | 9 9 100", "id-b | Bob | 9 9 9"))
refuses("half strokes", "can't read", file(4, "id-a | Ann | 9 9 1.5", "id-b | Bob | 9 9 9"))
refuses("negative strokes", "can't read", file(4, "id-a | Ann | 9 9 -5", "id-b | Bob | 9 9 9"))
refuses("too few scores", "Ann needs 3 scores", file(4, "id-a | Ann | 9 9", "id-b | Bob | 9 9 9"))
refuses("a score for the target hole", "Ann needs 3 scores", file(4, "id-a | Ann | 9 9 9 9", "id-b | Bob | 9 9 9"))
refuses("hole 1", "hole must be 2 to 9", file(1, "id-a | Ann | "))
refuses("hole 10", "hole must be 2 to 9", file(10, "id-a | Ann | 9 9 9 9 9 9 9 9 9"))
refuses("a blank score", "Bob needs a score for hole 2", file(4, "id-a | Ann | 9 9 9", "id-b | Bob | 9 - 9"))
refuses("a player who isn't in the file", "No scores in the file for Bob", file(4, "id-a | Ann | 9 9 9"))
refuses("a player listed twice", "listed twice", file(4, "id-a | Ann | 9 9 9", "id-a | Bob | 9 9 9"))
refuses("a hole already in play", "already has strokes", GOOD, function(x) x.Ann.strokes[4] = 1 x.Ann.strokes[1] = 1 x.Ann.strokes[2] = 1 x.Ann.strokes[3] = 1 end)

w = newWorld({ files = { [MAIN] = file(4, "id-a | Ann | 1 15 99", "id-b | Bob | 9 9 9") } })
w.press() w.press()
check("loads scores from 1 to 99", strokes(w.Ann) == "1 15 99", w.log())

-- Players
w = newWorld({ files = { [MAIN] = file(4, "id-a | Old name | 9 10 11", "name:Bob | Bob | 12 13 14", "id-c | Cat | 8 8 8") } })
check("matches by ID, then by typed name", w.press() == "Press again to load: hole 4, scores for 2, 1 not here", w.log())
w.press()
check("loads the right scores", strokes(w.Ann) == "9 10 11" and strokes(w.Bob) == "12 13 14", w.log())
check("keeps a missing player's scores", w.files[MAIN]:find("id-c | Cat | 8 8 8", 1, true) ~= nil, w.files[MAIN])
w = newWorld({ noIds = true }) w.play(1, 5, 6)
check("falls back to names without IDs", w.files[MAIN]:find("name:Ann | Ann | 5", 1, true) ~= nil, w.files[MAIN])
w = newWorld({ files = { [MAIN] = GOOD } }) w.Bob.card.PlayerState = nil
w.press() w.press()
check("skips a player who left", strokes(w.Ann) == "9 10 11" and strokes(w.Bob) == "" and w.files[MAIN]:find("12 13 14", 1, true), w.log() .. w.files[MAIN])

w.Bob.card.PlayerState = w.Bob.player
for hole = 1, 3 do w.Bob.strokes[hole] = 0 end
w.play(4, 5, 6)
check("a friend who comes back keeps their scores", w.files[MAIN]:find("Bob | 12 13 14 6", 1, true) ~= nil, w.files[MAIN])

-- Failures
w = newWorld({ files = { [MAIN] = GOOD } }) w.Ann.strokes[1] = 3
w.Bob.strokes.broken = 14
w.press() local result = w.press()
check("puts scores back if one doesn't stick", result:find("Loading failed", 1, true) and w.Ann.strokes[1] == 3
    and (w.Ann.strokes[2] or 0) == 0 and (w.Bob.strokes[1] or 0) == 0 and w.manager.CurrentHole.HoleNumber == 1 and w.turnHole == 1, result .. strokes(w.Ann))
w = newWorld({ files = { [MAIN] = GOOD }, noHud = true })
w.press() w.press()
check("still works if the message can't show", strokes(w.Ann) == "9 10 11" and w.log():find("couldn't show", 1, true), w.log())

io.open, os.date, print = realOpen, realDate, realPrint
print(passed .. "/" .. (passed + failed) .. " passed")
if failed > 0 then error("failures") end
