-- Saves everyone's scores after each hole, and loads them back into a new round.
-- Only works for the host, whose PC keeps the scores for everyone.
-- A loaded round ends like any other, so it can unlock achievements.

local game = require("game")
local scoreFile = require("score_file")

local CONFIRM_SECONDS = 10
local HIGHEST_STROKES = 99

local restore = {}

local folder = nil
local current = nil -- the round being saved: { manager, id, hole, finished }
local absent = {}   -- players from a loaded file who aren't in the game
local names = {}    -- last known name for each player ID
local confirm = nil -- { time, text } after the first key press
local lastError = nil

local function mainPath()
    return folder .. "golf-scores.txt"
end

-- Holes by number, and the last number.
local function findHoles()
    local holes, last = {}, 0
    for _, hole in pairs(FindAllOf("BP_GolfHole_C") or {}) do
        if game.isValid(hole) and game.isGolfHeaven(hole) then
            holes[hole.HoleNumber] = hole
            last = math.max(last, hole.HoleNumber)
        end
    end
    return holes, last
end

local function strokeLimit(manager, hole)
    if manager.MaxStrokesOverPar <= 0 then
        return HIGHEST_STROKES
    end
    return hole.HolePar + manager.MaxStrokesOverPar
end

-- Returns { card, player, id, name } for everyone with a scorecard.
local function readCards(manager)
    local library = StaticFindObject("/Script/OnlineSubsystemBlueprints.Default__OnlineHelpers")
    local cards, result = manager.Scorecards, {}
    for i = 1, #cards do
        local card = cards[i]
        local player = card.PlayerState
        local present = game.isValid(player)
        local name = present and player:GetPlayerName():ToString() or nil

        local ok, id = pcall(function()
            return library:Conv_FUniqueNetIdReplToString(card.PlayerId):ToString()
        end)
        if not ok or id == "" or id:find("[|%c]") then
            id = name and ("name:" .. name:gsub("[|%c]", " ")) or nil
        end
        if id then
            names[id] = name or names[id]
            result[#result + 1] = {
                card = card,
                player = present and player or nil,
                id = id,
                name = names[id] or "unknown",
            }
        end
    end
    return result
end

-- Reading past the end of a game array makes it longer, so check first.
local function strokesOn(card, hole)
    local list = card.StrokesPerHole
    local count = hole <= #list and list[hole] or 0
    return count > 0 and count
end

-- Someone from a loaded file who left may have a blank card, or come back with
-- one, so their saved scores fill the gaps.
local function snapshot(manager, id, holeToPlay, playedHoles)
    local round = { id = id, hole = holeToPlay, players = {} }
    local kept = {}
    for _, player in ipairs(absent) do
        kept[player.id] = player
    end

    local function add(playerId, name, card)
        local old, strokes = kept[playerId], {}
        for hole = 1, playedHoles do
            strokes[hole] = card and strokesOn(card, hole) or old and old.strokes[hole] or false
        end
        kept[playerId] = nil
        round.players[#round.players + 1] = { id = playerId, name = name, strokes = strokes }
    end
    for _, entry in ipairs(readCards(manager)) do
        local old = kept[entry.id]
        add(entry.id, not entry.player and old and old.name or entry.name, entry.card)
    end
    for _, player in ipairs(absent) do
        if kept[player.id] then
            add(player.id, player.name, nil)
        end
    end
    return round
end

local function save(manager, holeToPlay, playedHoles)
    local round = snapshot(manager, current.id, holeToPlay, playedHoles)
    if #round.players == 0 then
        return
    end
    -- Every round keeps its own file, so nothing is ever lost.
    scoreFile.write(folder .. "golf-scores " .. current.id .. ".txt", round)

    local saved, problem = scoreFile.read(mainPath())
    if saved and not scoreFile.mayReplace(saved, round) then
        game.log("saved this round separately, golf-scores.txt still has the earlier round")
        return
    end
    if not saved and problem ~= "no score file yet" then
        game.log("golf-scores.txt has a mistake and was left alone: " .. problem)
        return
    end
    scoreFile.write(mainPath(), round)
    game.log("scores saved, next hole: " .. tostring(holeToPlay))
end

local function anyStrokesOn(manager, hole)
    for _, entry in ipairs(readCards(manager)) do
        if strokesOn(entry.card, hole) then
            return true
        end
    end
    return false
end

-- Only counts as finished if the last hole was played, not if the round was dropped.
local function saveFinished(manager)
    local _, last = findHoles()
    if current and not current.finished and current.hole == last and anyStrokesOn(manager, last) then
        save(manager, "finished", last)
        current.finished = true
    end
end

local function removeBalls(manager)
    for _, ball in pairs(FindAllOf("BP_Interactable_GolfBall_C") or {}) do
        if game.isValid(ball) and game.isValid(ball.OwningPlayerState) then
            manager:UnregisterBallInFlight(ball)
            manager:UnregisterGolfBall(ball.OwningPlayerState)
            ball:K2_DestroyActor()
        end
    end
end

local function watchRound()
    local manager = game.findManager()
    if not manager or not manager:HasAuthority() then
        current, absent = nil, {}
        return
    end
    if manager:IsPlayoffInProgress() then
        saveFinished(manager) -- playoff strokes aren't part of the scores
        return
    end
    if not manager:IsRoundInProgress() then
        saveFinished(manager)
        current, absent = nil, {}
        return
    end

    local hole = manager.CurrentHole.HoleNumber
    if not current or not game.sameObject(current.manager, manager) or hole < current.hole then
        current = { manager = manager, id = os.date("%Y-%m-%d %H-%M-%S"), hole = hole }
        absent = {}
    elseif hole > current.hole then
        save(manager, hole, hole - 1)
        current.hole = hole
    end
end

-- Checks everything without changing anything. Returns a plan, or nil and why not.
local function plan(manager)
    if not manager then
        return nil, "Not in Golf Heaven"
    end
    if not manager:HasAuthority() then
        return nil, "Only the host can load scores"
    end
    if not manager:IsRoundInProgress() then
        return nil, "Ring the bell first"
    end
    if manager:IsPlayoffInProgress() then
        return nil, "Can't load during a playoff"
    end

    local round, problem = scoreFile.read(mainPath())
    if not round then
        return nil, "Score file: " .. problem
    end
    if round.hole == "finished" then
        return nil, "That saved round is finished"
    end

    local holes, last = findHoles()
    if round.hole < 2 or round.hole > last then
        return nil, "Score file: hole must be 2 to " .. last
    end
    for number = 1, last do
        if not holes[number] then
            return nil, "Can't find hole " .. number
        end
    end
    if anyStrokesOn(manager, round.hole) then
        return nil, string.format("Hole %d already has strokes", round.hole)
    end

    for _, player in ipairs(round.players) do
        if #player.strokes ~= round.hole - 1 then
            return nil, string.format("%s needs %d scores", player.name, round.hole - 1)
        end
        for number, count in ipairs(player.strokes) do
            local limit = strokeLimit(manager, holes[number])
            if count and (count < 1 or count > limit) then
                return nil, string.format("%s, hole %d: use 1 to %d", player.name, number, limit)
            end
        end
    end

    local saved, matches = {}, {}
    for _, player in ipairs(round.players) do
        saved[player.id] = player
    end
    for _, entry in ipairs(readCards(manager)) do
        -- Anyone who left the round has no player, so there is nothing to load.
        if entry.player then
            local id = saved[entry.id] and entry.id or "name:" .. entry.name
            local player = saved[id]
            -- A blank would count as 0 strokes and make an impossibly good total.
            if not player then
                return nil, "No scores in the file for " .. entry.name
            end
            for number, count in ipairs(player.strokes) do
                if not count then
                    return nil, string.format("%s needs a score for hole %d", entry.name, number)
                end
            end
            matches[#matches + 1] = { entry = entry, strokes = player.strokes }
            saved[id] = nil
        end
    end
    if #matches == 0 then
        return nil, "Nobody in the score file is here"
    end
    local missing = {}
    for _, player in ipairs(round.players) do
        if saved[player.id] then
            missing[#missing + 1] = player
        end
    end
    return { hole = round.hole, holes = holes, matches = matches, missing = missing }
end

local function describe(todo)
    local text = string.format("hole %d, scores for %d", todo.hole, #todo.matches)
    if #todo.missing > 0 then
        text = text .. string.format(", %d not here", #todo.missing)
    end
    return text
end

-- Only touches the holes in strokes, which are all before the hole to play.
local function setStrokes(card, strokes)
    local list = card.StrokesPerHole
    for hole, count in ipairs(strokes) do
        list[hole] = count
    end
end

local function hasStrokes(card, strokes)
    for hole, count in ipairs(strokes) do
        if (strokesOn(card, hole) or 0) ~= count then
            return false
        end
    end
    return true
end

-- Writes all the scores, or puts the old ones back and raises an error.
local function writeScores(matches)
    local before = {}
    for i, match in ipairs(matches) do
        before[i] = {}
        for hole = 1, #match.strokes do
            before[i][hole] = strokesOn(match.entry.card, hole) or 0
        end
    end

    local ok, problem = pcall(function()
        for _, match in ipairs(matches) do
            setStrokes(match.entry.card, match.strokes)
            assert(hasStrokes(match.entry.card, match.strokes), "scores didn't stick")
        end
    end)
    if not ok then
        for i, match in ipairs(matches) do
            setStrokes(match.entry.card, before[i])
        end
        error(problem, 0)
    end
end

-- The same steps the game takes when it moves on to another hole.
local function goToHole(manager, hole)
    removeBalls(manager)
    manager.CurrentHole = hole
    manager.PlayersFinishedCurrentHole:Empty()
    local cards = manager.Scorecards
    for i = 1, #cards do
        cards[i].bFinishedCurrentHole = false
        cards[i].PendingBall = nil
    end
    manager:OnRep_Scorecards()
    manager:OnRep_CurrentHole()
    manager:NextPlayerTurn()
end

local function load(now)
    local manager = game.findManager()
    local todo, problem = plan(manager)
    if not todo then
        confirm = nil
        return problem
    end

    -- Loading restarts the hole, so one stray key press must not do it.
    local text = describe(todo)
    if not confirm or confirm.text ~= text or now - confirm.time > CONFIRM_SECONDS then
        confirm = { time = now, text = text }
        return "Press again to load: " .. text
    end
    confirm = nil

    writeScores(todo.matches)
    goToHole(manager, todo.holes[todo.hole])
    current = { manager = manager, id = os.date("%Y-%m-%d %H-%M-%S"), hole = todo.hole }
    absent = todo.missing
    save(manager, todo.hole, todo.hole - 1)
    return "Loaded " .. text
end

function restore.setFolder(path)
    folder = path
end

function restore.onKey(now)
    local ok, result = pcall(load, now)
    game.tell(ok and result or ("Loading failed: " .. tostring(result)))
end

function restore.check()
    local ok, problem = pcall(watchRound)
    if not ok and tostring(problem) ~= lastError then
        lastError = tostring(problem)
        game.log("score saving error: " .. lastError)
    end
end

return restore
