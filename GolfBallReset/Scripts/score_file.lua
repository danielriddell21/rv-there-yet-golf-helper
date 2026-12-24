-- Reads and writes score files. Doesn't touch the game.
--
-- A round is a table: { id, hole, players = { { id, name, strokes = { ... } } } }
-- hole is the hole to play next, or "finished".
-- strokes[n] is a number, or false when the player has no score for that hole.

local scoreFile = {}

local HEADER = [[
# Golf Heaven scores, saved by GolfBallReset.
# Ring the bell to start a round, then press F7 twice to load this file.
# hole: the hole to play next. It needs one score per player for every earlier hole.
# player: ID | name | strokes on hole 1, hole 2, and so on. Use - for no score.
]]

local function cleanName(name)
    return (name:gsub("[|%c]", " "):gsub("^%s+", ""):gsub("%s+$", ""))
end

function scoreFile.format(round)
    local lines = { HEADER .. "round: " .. round.id, "hole: " .. tostring(round.hole) }
    for _, player in ipairs(round.players) do
        local strokes = {}
        for hole, count in ipairs(player.strokes) do
            strokes[hole] = count and string.format("%d", count) or "-"
        end
        lines[#lines + 1] = string.format("player: %s | %s | %s",
            player.id, cleanName(player.name), table.concat(strokes, " "))
    end
    return table.concat(lines, "\n") .. "\n"
end

local function parseStrokes(text)
    local strokes = {}
    for word in text:gmatch("%S+") do
        if word == "-" then
            strokes[#strokes + 1] = false
        elseif word:match("^%d%d?$") then
            strokes[#strokes + 1] = tonumber(word)
        else
            return nil
        end
    end
    return strokes
end

-- Returns the round, or nil and what is wrong.
function scoreFile.parse(text)
    local round = { players = {} }
    local seen = {}
    local number = 0
    for line in (text:gsub("^\239\187\191", ""):gsub("\r", "") .. "\n"):gmatch("(.-)\n") do
        number = number + 1
        local where = "line " .. number .. ": "
        if line:match("%S") and not line:match("^%s*#") then
            local key, value = line:match("^%s*(%a+):%s*(.-)%s*$")
            if key == "round" and not round.id and value ~= "" then
                round.id = value
            elseif key == "hole" and not round.hole and value == "finished" then
                round.hole = value
            elseif key == "hole" and not round.hole and value:match("^%d%d?$") then
                round.hole = tonumber(value)
            elseif key == "player" then
                local id, name, list = value:match("^([^|]-)%s*|%s*([^|]-)%s*|%s*([^|]*)$")
                local strokes = list and parseStrokes(list)
                if not strokes or id == "" then
                    return nil, where .. "can't read this player"
                end
                if seen[id] then
                    return nil, where .. "player listed twice"
                end
                seen[id] = true
                round.players[#round.players + 1] = { id = id, name = name, strokes = strokes }
            else
                return nil, where .. "not understood"
            end
        end
    end
    if not round.id or not round.hole or #round.players == 0 then
        return nil, "needs a round, a hole and at least one player"
    end
    return round
end

function scoreFile.read(path)
    local file = io.open(path, "r")
    if not file then
        return nil, "no score file yet"
    end
    local text = file:read("*a")
    file:close()
    return scoreFile.parse(text)
end

function scoreFile.write(path, round)
    local file = assert(io.open(path, "w"))
    assert(file:write(scoreFile.format(round)))
    assert(file:close())
end

-- A new round only replaces a saved unfinished round once it has got as far.
function scoreFile.mayReplace(saved, round)
    return saved.id == round.id
        or saved.hole == "finished"
        or round.hole == "finished"
        or round.hole >= saved.hole
end

return scoreFile
