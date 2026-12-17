WAR.RULESETS["on_the_clock"] = {
    key    = "on_the_clock",
    layers = {},
    hidden = true,
}

WAR.OTC = {}

-- The window this match hands out, in seconds.
local function otc_amount()
    return tonumber(WAR.LOBBY and WAR.LOBBY.config and WAR.LOBBY.config.timer_seconds) or 60
end

-- Held back until a blind is entered: grant_entry opens the first window, so
-- nothing can tick (or expire) while the run is still being built.
WAR.RULESETS["on_the_clock"].calculate = function(self, context)
    if context.war_gameStart then
        if WAR.GAME._pvp_timer and WAR.GAME._pvp_timer._otc then
            WAR.GAME.stop_pvp_timer()
        end
        WAR.OTC.time_left = nil
        WAR.OTC._display  = nil
    end
end

-- Grant one window. Fired when a blind is entered (the select_blind hook, and
-- on_start_blind for the rival boss) and when one is skipped.
function WAR.OTC.grant_entry()
    if not WAR.GAME.active then return end
    local _, rs = WAR.active_pair()
    if not WAR.has_ruleset(rs, "on_the_clock") then return end
    WAR.OTC.time_left = (WAR.OTC.time_left or 0) + otc_amount()
end

-- Runs every frame while the match is live. The clock owns the round box the
-- rest of the time, but a rival blind has its own HUD and its own bar to clear,
-- so the ruleset backs off there: the clock freezes and the box goes back to
-- the round number until the blind resolves.
WAR.RULESETS["on_the_clock"].update = function(self, dt)
    if not WAR.GAME.active then
        WAR.OTC._display = nil
        return
    end
    local _, rs = WAR.active_pair()
    if not WAR.has_ruleset(rs, "on_the_clock") then return end
    if WAR.OTC.time_left == nil then return end

    if WAR.GAME.is_pvp_blind then
        if WAR.OTC._display then
            if WAR.GAME._pvp_timer == WAR.OTC._display then
                WAR.GAME.stop_pvp_timer()
            end
            WAR.OTC._display = nil
        end
        return
    end

    WAR.OTC.time_left = WAR.OTC.time_left - dt

    -- Own _pvp_timer whenever the relay's ready barrier is not up, so the round
    -- box shows the countdown. The number itself is drawn from this table (see
    -- ui/hud.lua) — G.GAME.round is left alone so ease_round keeps counting.
    if not WAR.GAME._pvp_timer or WAR.GAME._pvp_timer == WAR.OTC._display then
        local left = math.max(0, WAR.OTC.time_left)
        if not WAR.OTC._display then
            WAR.OTC._display = {
                secs    = math.ceil(left),
                start   = WAR.GAME.now(),
                is_mine = false,
                _otc    = true,
            }
            WAR.GAME._pvp_timer = WAR.OTC._display
            if WAR.UI and WAR.UI.setup_timer_hud then WAR.UI.setup_timer_hud() end
        else
            WAR.OTC._display.secs  = math.ceil(left)
            WAR.OTC._display.start = WAR.GAME.now()
            -- Re-arm if something cleared _pvp_timer while we owned it.
            if not WAR.GAME._pvp_timer then
                WAR.GAME._pvp_timer = WAR.OTC._display
                if WAR.UI and WAR.UI.setup_timer_hud then WAR.UI.setup_timer_hud() end
            end
        end
        -- Tick sounds for the final 10 seconds (same cue as the relay timer).
        local ceil_left = math.ceil(left)
        local d = WAR.OTC._display
        if ceil_left > 0 and ceil_left <= 10 and d._last_click ~= ceil_left then
            d._last_click = ceil_left
            play_sound("war_timer", 1, 1)
        end
    end

    -- Timer expired: lose a life and reset to the full amount. The relay owns
    -- the match end, so a death it reports through setLives is handled there.
    if WAR.OTC.time_left <= 0 then
        WAR.OTC.time_left = otc_amount()
        if WAR.OTC._display and WAR.GAME._pvp_timer == WAR.OTC._display then
            WAR.GAME.stop_pvp_timer()
        end
        WAR.OTC._display = nil
        local new_hp = math.max(0, (WAR.GAME.my_lives or 0) - 1)
        WAR.GAME.ease_lives({ my = new_hp })
    end
end

WAR.log("[WAR] ruleset: on_the_clock loaded")
