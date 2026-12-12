-- Peace gamemode: cooperative — both players go through every blind together.
-- Scores are combined to beat a scaled target. Deck changes are shared live.
-- All barriers (blind entry, shop exit, skips) require both players to agree.
WAR.GAMEMODES["peace"] = {
    key            = "peace",
    starting_lives = 1,
    pvp_start_ante = 999,  -- suppresses rival-blind logic entirely
    options = {
        { key = "peace_scale_chips", label = "war_opt_peace_scale",    default = true },
        { key = "peace_sync_deck",   label = "war_opt_peace_sync_deck", default = true },
    },
}

WAR.PEACE = {
    -- Number of players in a peace lobby (always 2 for now, expandable later).
    player_count = 2,
}

-- True when a peace match is active.
function WAR.PEACE.active()
    return WAR.GAME.active and WAR.LOBBY.config.gamemode == "peace"
end

-- One blind per player, so the requirement is the blind times the players. It
-- is scaled inside get_blind_amount: the select screen and Blind:set_blind both
-- read that function, which is the only way the number on the card can match the
-- number the blind is actually played against.
function WAR.PEACE.bl_chips_scale()
    if WAR.option_value("peace_scale_chips") == false then return 1 end
    return WAR.PEACE.player_count
end

local _orig_get_blind_amount = get_blind_amount
function get_blind_amount(ante)
    local amount = _orig_get_blind_amount(ante)
    if WAR.PEACE and WAR.PEACE.active and WAR.PEACE.active() then
        return math.floor(amount * WAR.PEACE.bl_chips_scale())
    end
    return amount
end

-- The scaled requirement for the current blind, as built. Returns 0 between
-- blinds.
function WAR.PEACE.chip_target()
    return WAR.PEACE._blind_base_target or 0
end

-- The number the relay is judging this blind against. The host computes it and
-- the relay echoes it back, so the two clients can't display different targets
-- even if a modded blind lands with a different requirement on each of them.
function WAR.PEACE.target()
    return WAR.PEACE._relay_target or WAR.PEACE.chip_target()
end

-- Combined team score for the blind. Both clients land on the same total: the
-- partner's half is the number the relay hands to both of them.
function WAR.PEACE.team_chips()
    local mine   = WAR.GAME.my_chips()
    -- While the partner's number is counting up, add the number on screen so the
    -- team total moves with it instead of jumping a hand ahead.
    local theirs = WAR.GAME._score_ease and WAR.GAME.enemy_score_display
                   or WAR.GAME.enemy_score
    return mine + (tonumber(theirs) or 0)
end

-- What the partner tooltip shows: their resources and what they're doing next.
-- Derived from local state only, so it needs no extra messages beyond the one
-- that carries it to the other client.
function WAR.PEACE.my_status()
    local s = { hands = 0, discards = 0, money = 0, state = "menu", ready = false, slot = nil }
    local cr = G.GAME and G.GAME.current_round
    if cr then
        s.hands    = cr.hands_left or 0
        s.discards = cr.discards_left or 0
    end
    local d = tonumber(G.GAME and G.GAME.dollars)
    if not d then
        local raw = G.GAME and G.GAME.dollars
        if raw ~= nil then
            local ok, v = pcall(function() return raw.number end)
            if ok and type(v) == "number" and v == v then d = v end
        end
    end
    s.money = math.floor(d or 0)

    if G.STAGE == G.STAGES.RUN then
        if G.STATE == G.STATES.BLIND_SELECT then
            s.state = "choosing"
        elseif G.STATE == G.STATES.SHOP then
            s.state = "shop"
        else
            s.state = "blind"
        end
    end

    -- A pending skip is reported before the screen it was asked from, or the
    -- partner sees "Choosing" while we are actually waiting on a skip.
    if WAR.PEACE._pending_skip_e then
        s.ready = true
        s.state = "skip"
    elseif s.state == "choosing" and WAR.GAME._pending_blind_e then
        s.ready = true
        s.slot  = WAR.GAME._pending_blind_slot
    elseif s.state == "shop" and WAR.PEACE._shop_ready_sent then
        s.ready = true
    end
    return s
end

-- One line for the tooltip's status row.
function WAR.PEACE.status_text(p)
    if not p then return localize('war_peace_st_waiting') end
    -- Our own keys: the blind slots have no single vanilla loc key each (every
    -- boss is named separately), and localize() answers "ERROR" for a miss.
    local function blind_name(slot)
        local key = ({ Small = 'war_peace_slot_small',
                       Big   = 'war_peace_slot_big',
                       Boss  = 'war_peace_slot_boss' })[slot]
        return key and localize(key) or localize('war_peace_slot_big')
    end
    if p.state == "skip"      then return localize('war_peace_st_skip') end
    if p.state == "choosing"  then
        return p.ready and (localize('war_peace_st_ready_blind') .. " " .. blind_name(p.slot))
                        or  localize('war_peace_st_choosing')
    end
    if p.state == "blind"     then return localize('war_peace_st_blind') end
    if p.state == "shop"      then
        return p.ready and localize('war_peace_st_ready_shop') or localize('war_peace_st_shop')
    end
    return localize('war_peace_st_menu')
end

-- Everything the HUD reads. Called each frame while a peace blind is up, so it
-- keeps up with the chip count-up and with partner updates without a rebuild.
function WAR.PEACE.refresh_text()
    -- The blind panel shows the requirement on its own ("Team must have at least
    -- 2,000"); the score itself is the round-score counter, like vanilla's.
    WAR.PEACE.blind_text = WAR.SCORE.format(WAR.PEACE.target())
    WAR.PEACE.team_total = WAR.PEACE.team_chips()
    WAR.PEACE.team_text  = WAR.SCORE.format(WAR.PEACE.team_total)
    return WAR.PEACE.blind_text
end

-- Called by on_start_blind (sync.lua) after Blind:set_blind has set the chips.
-- Saves the original target, scales it, and clamps G.GAME.blind.chips to 999M
-- so vanilla never auto-wins or triggers a game-over at the wrong threshold.
function WAR.PEACE.lock_blind_chips()
    if not (G.GAME and G.GAME.blind) then return end
    local raw = G.GAME.blind.chips
    local n   = tonumber(raw)
    if not n and raw ~= nil then
        local ok, v = pcall(function() return raw.number end)
        if ok and type(v) == "number" and v == v then n = v end
    end
    n = n or 0
    WAR.PEACE._blind_base_target = n
    WAR.PEACE._blind_state       = nil   -- nil = still playing
    WAR.PEACE._target_sent       = false
    WAR.PEACE._relay_target      = nil   -- the relay echoes this back per blind
    WAR.GAME._state_sig          = nil   -- re-send our state to the partner
    G.GAME.blind.chips = 999999999
end

WAR.log("[WAR] gamemode: peace loaded")
