-- Small helpers shared by the other files.

local game = {}

function game.log(message)
    print("[GolfBallReset] " .. message .. "\n")
end

function game.isValid(object)
    return object ~= nil and object:IsValid()
end

function game.sameObject(a, b)
    return game.isValid(a) and game.isValid(b) and a:GetAddress() == b:GetAddress()
end

function game.findLocalController()
    for _, controller in pairs(FindAllOf("BP_FirstPersonPlayerController_C") or {}) do
        if game.isValid(controller) and controller:IsLocalPlayerController() then
            return controller
        end
    end
    return nil
end

function game.isGolfHeaven(object)
    return string.find(object:GetFullName(), "GolfLevel", 1, true) ~= nil
end

function game.findManager()
    local manager = FindFirstOf("BP_GolfGameManager_C")
    if game.isValid(manager) and game.isGolfHeaven(manager) then
        return manager
    end
    return nil
end

-- Shows a line in the game's own "It's Your Turn" text, and always logs it.
function game.tell(message)
    game.log(message)
    local ok, problem = pcall(function()
        for _, hud in pairs(FindAllOf("WG_PlayerHUD_Golf_C") or {}) do
            if game.isValid(hud) and string.find(hud:GetFullName(), "/Engine/Transient", 1, true) then
                hud.PlayerTurnNotificationText:SetText(FText(message))
                hud:PlayAnimation(hud.PlayersTurn, 0, 1, 0, 1, false)
            end
        end
    end)
    if not ok then
        game.log("couldn't show that on screen: " .. tostring(problem))
    end
end

return game
