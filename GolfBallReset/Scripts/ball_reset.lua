-- Puts your own lost golf ball back where you last hit it from.
--
-- Repeats what the game does when a ball drops into the wrong hole's cup.
-- The lost shot still counts as a stroke. No penalty stroke is added.

local game = require("game")

-- Tees and cups sit between about 4 m and 59 m, so a drop of 100 m (in cm)
-- can't be a ball that is simply resting downhill.
local FALLEN_DEPTH = 10000
-- The automatic reset waits for a bigger drop, and only acts during your shot.
local AUTO_DEPTH = 20000

local lastAutoError = nil

local function readVector(vector)
    return { X = vector.X, Y = vector.Y, Z = vector.Z }
end

local function describe(v)
    return string.format("(%.0f, %.0f, %.0f)", v.X, v.Y, v.Z)
end

local function findOwnBall(playerState)
    for _, ball in pairs(FindAllOf("BP_Interactable_GolfBall_C") or {}) do
        if game.isValid(ball) and game.sameObject(ball.OwningPlayerState, playerState) then
            return ball
        end
    end
    return nil
end

local function resetBall(automatic)
    local controller = game.findLocalController()
    if not controller then
        return "refused: no local player found"
    end
    if not game.isGolfHeaven(controller) then
        return "refused: not in Golf Heaven"
    end
    if not game.isValid(controller.PlayerState) then
        return "refused: no player state yet"
    end

    local ball = findOwnBall(controller.PlayerState)
    if not ball then
        return "refused: you have no ball in the world (it may have been deleted)"
    end

    local target = readVector(ball.CachedLocationBeforeHit)
    local current = readVector(ball:K2_GetActorLocation())
    local shotActive = ball.IsLocalHitInProgess -- the game's own spelling
    local depth = target.Z - current.Z
    local hasTarget = target.X ~= 0 or target.Y ~= 0 or target.Z ~= 0
    if automatic and not (shotActive and depth >= AUTO_DEPTH and hasTarget and not ball.BallIsInCup) then
        return nil -- nothing to rescue, so stay quiet
    end
    game.log(string.format(
        "state: ball %s, last hit from %s, depth %.0f, shotActive=%s, inFlight=%s, inCup=%s",
        describe(current), describe(target), depth, tostring(shotActive),
        tostring(ball.GolfBallInFlight), tostring(ball.BallIsInCup)))

    if ball.BallIsInCup then
        return "refused: ball is in the cup"
    end
    if not hasTarget then
        return "refused: no last hit location stored"
    end
    if not shotActive and depth < FALLEN_DEPTH then
        return "refused: ball isn't in flight and hasn't fallen through the map"
    end

    -- Same calls, in the same order, as the game's wrong-cup path.
    ball.IsLocalHitInProgess = false
    ball:EnableFlightCam(false)
    ball:SetBallLocationAndClearForces(target)
    controller:Server_ResetBallAtLocation(ball, target)
    return "reset: ball sent back to " .. describe(target)
end

local ballReset = {}

function ballReset.onKey()
    local ok, result = pcall(resetBall, false)
    game.log(ok and result or ("error: " .. tostring(result)))
end

function ballReset.automaticCheck()
    local ok, result = pcall(resetBall, true)
    if not ok and tostring(result) ~= lastAutoError then
        lastAutoError = tostring(result)
        game.log("automatic check error: " .. lastAutoError)
    elseif ok and result and string.find(result, "reset:", 1, true) == 1 then
        game.log("automatic " .. result)
    end
end

return ballReset
