WAR.RULESETS["rushdown"] = {
    key    = "rushdown",
    layers = {},
}

-- Block the Select button for Small and Big blinds; Skip is still allowed.
local _rushdown_orig_select = G.FUNCS.select_blind
G.FUNCS.select_blind = function(e)
    local _, rs = WAR.active_pair()
    if WAR.has_ruleset(rs, "rushdown") then
        local id = e and e.config and e.config.id
        if id == "Small" or id == "Big" then return end
    end
    _rushdown_orig_select(e)
end

-- Visually grey out the Select button for Small/Big each frame so the player
-- can see it's locked. Runs after the existing handler has reset colours, so
-- the grey always wins for non-Boss blinds in Rushdown.
local _rushdown_orig_bch = G.FUNCS.blind_choice_handler
G.FUNCS.blind_choice_handler = function(e)
    _rushdown_orig_bch(e)
    local _, rs = WAR.active_pair()
    if not WAR.has_ruleset(rs, "rushdown") then return end
    local id = e and e.config and e.config.id
    if not id or id == "Boss" then return end
    local rr = G.GAME and G.GAME.round_resets
    if not (rr and rr.blind_states and rr.blind_states[id] == "Select") then return end
    local btn = e.UIBox and e.UIBox:get_UIE_by_ID("select_blind_button")
    if btn and btn.config then
        btn.config.button = nil
        btn.config.hover  = false
        btn.config.colour = { 0.3, 0.3, 0.3, 1 }
    end
end

WAR.log("[WAR] ruleset: rushdown loaded")
