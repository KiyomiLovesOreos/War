-- Attrition gamemode: 100 HP replaces lives.
-- Failing a non-PvP blind costs HP proportional to the log-score gap between
-- the blind target and what you scored.  PvP blinds cost the loser HP
-- proportional to the log-score gap between the two players (relay-computed).
-- Reaching 0 HP ends the match.
WAR.GAMEMODES["attrition"] = {
    key             = "attrition",
    starting_lives  = 100,          -- HP pool; feeds WAR.LOBBY.config.lives → relay
    pvp_start_ante  = 3,
    hud_lives_label = "war_hud_hp", -- replaces "Lives" label in the ante-counter HUD
}

WAR.ATTRITION = {}

-- HP per order-of-magnitude score difference (must match ATTRITION_HP_SCALE in relay.py).
local SCALE = 10

-- Damage taken for failing a non-PvP blind.
-- `chips` is what the player scored; `target` is the blind's chip requirement.
-- Returns 0 when the blind was beaten, otherwise at least 1.
function WAR.ATTRITION.blind_damage(chips, target)
    chips  = tonumber(chips)  or 0
    target = tonumber(target) or 0
    if chips >= target then return 0 end
    local log_t = target > 0 and math.log(target + 1) / math.log(10) or 0
    local log_c = chips  > 0 and math.log(chips  + 1) / math.log(10) or 0
    return math.max(1, math.floor((log_t - log_c) * SCALE))
end

-- Dev / crossmod hook: subtract HP from the local player and sync to the relay.
-- Clamps to 0 and does nothing outside a live match.
function WAR.ATTRITION.apply_damage(amount)
    if not (WAR.GAME.active and WAR.NET.connected()) then return end
    amount = math.max(0, math.floor(tonumber(amount) or 0))
    if amount == 0 then return end
    local new_hp = math.max(0, (WAR.GAME.my_lives or 0) - amount)
    WAR.NET.send({ action = "setLives", my_lives = new_hp })
end

WAR.log("[WAR] gamemode: attrition loaded")
