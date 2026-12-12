-- ui/hud.lua
-- In-run HUD showing opponent state.
--
-- Lives:     replaces the ante counter (hud_ante) in the main HUD.
--            Re-uses the existing DynaText object (only changes its ref_table/ref_value)
--            so mods that patch ease_ante and call :update_text() on the ante DynaText
--            do not crash. The "/ 8" slot becomes "vs {enemy_lives}".
--
-- PvP round: takes over G.HUD_blind while a rival boss is being played.
--            The blind chip's own AnimatedSprite atlas is swapped to war_icons
--            so the rival's icon fills the chip at full scale. The vanilla boss
--            sprite is drawn on top as a quarter-size badge in the bottom-right
--            corner, updated live so Luchador rerolls show through.
--            The blind name slot shows the opponent's username.
--            Everything is restored by reset_blind_hud() on Blind:defeat.

-- State refs — kept as a table so T-node and DynaText ref_value reads stay live.
WAR.UI._lives_dyna       = nil
WAR.UI._lives_base_scale = nil   -- captured once from the DynaText on HUD setup
WAR.UI._enemy_lives_node = nil   -- the T node for the enemy counter
WAR.UI._hud = {
    my_lives    = "?",
    enemy_lives = "?",
    enemy_score = "?",
    enemy_hands = "?",
    enemy_name  = "",
    enemy_loc   = "",
}

-- Scale down the lives/HP font for 3+ digit numbers so they fit the HUD slot.
local function war_lives_text_scale(str, base)
    local n = #tostring(str or "")
    if n <= 2 then return base
    elseif n == 3 then return base * 0.75
    elseif n == 4 then return base * 0.60
    else               return base * 0.50 end
end

function WAR.UI.refresh_hud()
    if not WAR.GAME.active then return end
    WAR.UI._hud.my_lives    = tostring(WAR.GAME.my_lives    or "?")
    WAR.UI._hud.enemy_lives = tostring(WAR.GAME.enemy_lives or "?")
    WAR.UI._hud.enemy_score = (WAR.GAME.score_masked and WAR.GAME.score_masked())
                              and "???" or WAR.SCORE.format(WAR.GAME.enemy_score or 0)
    WAR.UI._hud.enemy_hands = WAR.GAME.enemy_hands_masked and "???"
                              or tostring(WAR.GAME.enemy_hands or "?")
    WAR.UI._hud.enemy_loc   = WAR.GAME.enemy_location or ""
    local name = WAR.LOBBY.is_host and WAR.LOBBY.guest_name or WAR.LOBBY.host_name
    WAR.UI._hud.enemy_name  = name or ""
    -- Rescale both counters so 3-4 digit HP values don't overflow the HUD slot.
    local base = WAR.UI._lives_base_scale
    if base then
        if WAR.UI._lives_dyna then
            WAR.UI._lives_dyna.config.scale = war_lives_text_scale(WAR.UI._hud.my_lives, base)
        end
        if WAR.UI._enemy_lives_node then
            WAR.UI._enemy_lives_node.config.scale = war_lives_text_scale(WAR.UI._hud.enemy_lives, base)
        end
    end
    if WAR.UI._lives_dyna then pcall(WAR.UI._lives_dyna.update_text, WAR.UI._lives_dyna) end
end

-- \u2500\u2500 Rival chip visual \u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500\u2500
-- The blind chip's AnimatedSprite atlas is swapped to war_icons so the rival's
-- icon renders at full chip scale. The original boss sprite becomes a small badge
-- in the bottom-right corner so the boss effect remains visible (including live
-- updates when Luchador rerolls).

WAR.UI._rival_icons = {}

function WAR.UI.rival_icon_row()
    local role = WAR.LOBBY.is_host and "guest" or "host"
    local key  = WAR.AVATAR and WAR.AVATAR["_enemy_" .. role] or "jimbo"
    local icon = WAR.AVATAR and WAR.AVATAR.icon(key)
    if not icon then return nil, nil end
    return icon.atlas or "war_icons_free", icon.row or 0
end

-- Resolve the boss blind sprite position. Works on select screen and in-run.
local function _boss_pos_for(chip)
    if G.GAME then
        if G.GAME.blind and G.GAME.blind.config and G.GAME.blind.config.blind then
            return G.GAME.blind.config.blind.pos
        end
        if G.GAME.round_resets and G.GAME.round_resets.blind_choices then
            local bk = G.GAME.round_resets.blind_choices.Boss
            if bk and G.P_BLINDS and G.P_BLINDS[bk] then
                return G.P_BLINDS[bk].pos
            end
        end
    end
    return chip and chip._war_orig_pos or {x=0, y=0}
end

-- The chip sprite is drawn through two different paths:
--   select screen: UIElement:draw_self calls config.object:draw(), which on a
--     sprite with draw_steps set skips draw_self entirely.
--   in-run HUD:    Blind:draw() calls animatedSprite:draw_shader() -> draw_self.
-- In both cases the mini_blind UIBox badge (created by the Lovely patches in
-- ui.toml) is a child of the chip/Blind and drawn automatically. The only job
-- here is pfp atlas enforcement via sync_rival_icons so vanilla set_sprite_pos
-- calls mid-animation don't stomp the icon.

function WAR.UI.drop_rival_icon(entry)
    local p = entry and entry.parent
    if not p then return end
    WAR.log(("[WAR ICON] drop tag=%s tracked=%d"):format(
        tostring(entry.tag), #WAR.UI._rival_icons))
    p._war_badge_entry = nil
    if p._war_orig_atlas then
        p.atlas = p._war_orig_atlas
        if p._war_orig_scale then
            p.scale.x = p._war_orig_scale.x
            p.scale.y = p._war_orig_scale.y
            p._war_orig_scale = nil
        end
        p:set_sprite_pos(_boss_pos_for(p))
        p._war_orig_atlas = nil
        p._war_orig_pos   = nil
    end
end

function WAR.UI.clear_rival_icon(parent)
    for i = #WAR.UI._rival_icons, 1, -1 do
        local e = WAR.UI._rival_icons[i]
        if parent == nil or e.parent == parent then
            WAR.UI.drop_rival_icon(e)
            table.remove(WAR.UI._rival_icons, i)
        end
    end
end

function WAR.UI.attach_rival_icon(parent, tag)
    if not (parent and parent.children) then return end
    WAR.UI.clear_rival_icon(parent)

    local atlas_key, row = WAR.UI.rival_icon_row()
    local icons_atlas = atlas_key and G.ANIMATION_ATLAS and G.ANIMATION_ATLAS[atlas_key]
    if not (icons_atlas and row ~= nil) then return end

    -- The Lovely blind.lua patch may have already swapped the chip to the pfp
    -- atlas. Save blind_chips as the original so drop_rival_icon restores it
    -- correctly on defeat. For the select screen the chip still has blind_chips
    -- at this point (the Lovely patch only handles UI_definitions.lua).
    local blind_chips_atlas = G.ANIMATION_ATLAS and G.ANIMATION_ATLAS["blind_chips"]
    parent._war_orig_atlas = (parent.atlas == icons_atlas and blind_chips_atlas) or parent.atlas
    parent._war_orig_pos   = _boss_pos_for(parent)
    parent._war_orig_scale = { x = parent.scale.x, y = parent.scale.y }

    -- Swap chip to show rival pfp at full scale.
    -- scale.x/y store the atlas frame pixel size; must match the new atlas or
    -- set_sprite_pos builds a quad with wrong dimensions and shows garbage.
    local apx = icons_atlas.px or icons_atlas.w or parent.scale.x
    local apy = icons_atlas.py or icons_atlas.h or parent.scale.y
    parent.atlas   = icons_atlas
    parent.scale.x = apx
    parent.scale.y = apy
    parent:set_sprite_pos({x=0, y=row})

    local entry = {
        parent    = parent,
        tag       = tag,
        pfp_atlas = icons_atlas,
        pfp_row   = row,
        pfp_scale = { x = apx, y = apy },
    }
    WAR.UI._rival_icons[#WAR.UI._rival_icons + 1] = entry
    WAR.log(("[WAR ICON] attach tag=%s tracked=%d"):format(
        tostring(tag), #WAR.UI._rival_icons))

    parent._war_badge_entry = entry

    WAR.UI.sync_rival_icons()
end

function WAR.UI.sync_rival_icons()
    for i = #WAR.UI._rival_icons, 1, -1 do
        local e = WAR.UI._rival_icons[i]
        local p = e.parent
        -- "blind" entries must survive while the chip is transitioning in:
        -- Blind:init starts with states.visible = false (animated in later), so
        -- the visible check would immediately drop the entry and restore the
        -- vanilla boss sprite. Keep them alive via pvp_round(); Blind:defeat
        -- calls clear_rival_icon explicitly when the round actually ends.
        local alive
        if e.tag == "blind" then
            alive = p and WAR.GAME.pvp_round()
        else
            alive = p and p.states and p.states.visible ~= false
                    and not (e.tag == "select" and not G.blind_select)
        end
        if not alive then
            WAR.UI.drop_rival_icon(e)
            table.remove(WAR.UI._rival_icons, i)
        else
            -- Re-enforce the pfp every frame: Blind:set_blind and Blind:load call
            -- set_sprite_pos with the boss pos once the chip animates in, which
            -- would otherwise leave a stamp frame on the chip.
            if e.pfp_atlas and p.atlas ~= e.pfp_atlas then
                p.atlas = e.pfp_atlas
                if e.pfp_scale then
                    p.scale.x = e.pfp_scale.x
                    p.scale.y = e.pfp_scale.y
                end
                p:set_sprite_pos({x = 0, y = e.pfp_row or 0})
            elseif not p.animation or p.animation.x ~= 0 or p.animation.y ~= (e.pfp_row or 0) then
                p:set_sprite_pos({x = 0, y = e.pfp_row or 0})
            end
        end
    end
end

-- The Lovely patches in ui.toml handle the select-screen pfp swap and mini_blind
-- badge directly. No Lua hook needed here: G.blind_select is nil when
-- create_UIBox_blind_choice runs (the UIBox is assigned afterwards), so calling
-- attach_rival_icon here would be immediately undone by sync_rival_icons.

-- Per-frame func on HUD_blind_count: advances the count-up ease and updates text/scale.
G.FUNCS.war_blind_chip_scale = function(e)
    -- Advance ease if one is running. Whole chips only, like BMP: fractional
    -- steps just make the number jitter between text widths.
    local ease = WAR.GAME._score_ease
    if ease and G.TIMERS then
        local frac = ease.dur > 0
            and math.min((G.TIMERS.REAL - ease.start) / ease.dur, 1.0)
            or  1.0
        WAR.GAME.enemy_score_display = math.floor(ease.from + (ease.to - ease.from) * frac)
        if frac >= 1.0 then
            WAR.GAME.enemy_score_display = ease.to
            WAR.GAME._score_ease = nil
        end
    end

    -- Peace: the blind panel shows the team's requirement; the score itself is
    -- on the round-score counter (see install_peace_chip_display).
    if WAR.PEACE and WAR.PEACE.active and WAR.PEACE.active() then
        WAR.PEACE.refresh_text()
        e.config.scale = scale_number(WAR.PEACE.target(), 0.7, 100000)
        return
    end

    WAR.UI._hud.enemy_hands = WAR.GAME.enemy_hands_masked and "???"
                              or tostring(WAR.GAME.enemy_hands or "?")

    if WAR.GAME.score_masked and WAR.GAME.score_masked() then
        WAR.UI._hud.enemy_score = "???"
        WAR.UI.sync_rival_icons()
        return
    end

    -- With no ease running the display value can be stale (it only moves while
    -- an ease exists), so fall back to the score the relay last reported.
    local display = (WAR.GAME._score_ease and WAR.GAME.enemy_score_display)
                    or WAR.GAME.enemy_score or 0
    WAR.UI._hud.enemy_score = WAR.SCORE.format(display)
    local s = tonumber(display) or 0
    if s > 0 then e.config.scale = scale_number(s, 0.7, 100000) end
    WAR.UI.sync_rival_icons()
end

-- Juice the chip count and hands display when a new enemyInfo arrives.
function WAR.UI.juice_pvp_hud()
    if not (WAR.GAME.is_pvp_blind and G.HUD_blind) then return end
    local ce = G.HUD_blind:get_UIE_by_ID("HUD_blind_count")
    local re = G.HUD_blind:get_UIE_by_ID("dollars_to_be_earned")
    if ce then ce:juice_up() end
    if re then re:juice_up() end
end

-- Replace the ante counter with a lives display.
-- Called from game_hooks.lua once per run start (0.5 s after start_run).
--
-- Structure of hud_ante:
--   children[1]          R row  -> "ANTE" label text
--     children[1]        T node -> text = "ANTE"  (we change to "Lives")
--   children[2]          R row  -> number area
--     children[1]        O node -> config.object = DynaText(ante ref)  <- keep alive!
--     children[2]        T node -> text = " "   (spacer)
--     children[3]        T node -> text = "/ "  (we change to "vs")
--     children[4]        T node -> ref_table=G.GAME, ref_value='win_ante'  <- redirect
function WAR.UI.setup_lives_hud()
    if not WAR.GAME.active then return end
    if not (G.HUD and G.HUD.get_UIE_by_ID) then return end
    local hud_ante = G.HUD:get_UIE_by_ID("hud_ante")
    if not hud_ante then return end

    -- Peace has one shared life and no rival, so that slot stays the ante
    -- counter vanilla puts there — same label, minus the "/ 8" tail.
    if WAR.PEACE and WAR.PEACE.active and WAR.PEACE.active() then
        if hud_ante.children[1] and hud_ante.children[1].children[1] then
            hud_ante.children[1].children[1].config.text = localize('k_ante')
        end
        local prow = hud_ante.children[2]
        if prow then
            if prow.children[3] then prow.children[3].config.text = "" end
            if prow.children[4] then
                prow.children[4].config.text     = ""
                prow.children[4].config.ref_table = nil
                prow.children[4].config.ref_value = nil
            end
        end
        G.HUD:recalculate()
        return
    end

    WAR.UI.refresh_hud()

    if hud_ante.children[1] and hud_ante.children[1].children[1] then
        local _gm = WAR.GAMEMODES and WAR.GAMEMODES[(WAR.active_pair())]
        local _lbl = (_gm and _gm.hud_lives_label) or 'war_hud_lives'
        hud_ante.children[1].children[1].config.text = localize(_lbl)
    end

    local row = hud_ante.children[2]
    if not row then return end

    local o_node = row.children[1]
    if o_node and o_node.config and o_node.config.object
       and o_node.config.object.config then
        -- Capture the DynaText's original scale once; don't re-capture on
        -- subsequent calls or we'd read a previously-reduced value as the base.
        if not WAR.UI._lives_base_scale then
            WAR.UI._lives_base_scale = o_node.config.object.config.scale or 0.8
        end
        local base = WAR.UI._lives_base_scale
        o_node.config.object.config.string = {
            { ref_table = WAR.UI._hud, ref_value = "my_lives" },
        }
        o_node.config.object.config.colours = { G.C.BLUE }
        -- maxw keeps the layout box bounded regardless of scale; the scale
        -- below sets the initial render size to match the starting HP length.
        o_node.config.object.config.maxw  = base * 2.2
        o_node.config.object.config.scale = war_lives_text_scale(WAR.UI._hud.my_lives, base)
        o_node.config.object:update_text()
        WAR.UI._lives_dyna = o_node.config.object
    end

    if row.children[3] then
        row.children[3].config.text   = "vs"
        row.children[3].config.colour = G.C.UI.TEXT_DARK
    end

    if row.children[4] then
        local base = WAR.UI._lives_base_scale or 0.8
        row.children[4].config.ref_table = WAR.UI._hud
        row.children[4].config.ref_value = "enemy_lives"
        row.children[4].config.colour    = G.C.RED
        -- Set initial scale from the live enemy HP so recalculate() lays out correctly.
        row.children[4].config.scale     = war_lives_text_scale(WAR.UI._hud.enemy_lives, base)
        WAR.UI._enemy_lives_node         = row.children[4]
    end

    G.HUD:recalculate()
end

-- Peace -------------------------------------------------------------------
-- The team clears the blind together, so the blind HUD's number becomes the
-- combined score against the scaled target and the line under it says so. The
-- partner's own state (hands, discards, money, what they're doing next) lives
-- behind a hover on the round score, the way vanilla shows its high scores.

WAR.PEACE = WAR.PEACE or {}
WAR.PEACE.partner = WAR.PEACE.partner or {}

-- The hover box: their hands, discards, money and what they're doing next,
-- built in the same shape as the score hover (dark panel, white value pills).
-- Every value is a DynaText over WAR.PEACE.hover, so the box is built once and
-- then just read — building it per frame queued events and replayed its sound.
-- Colours follow the HUD they describe: hands blue, discards red, money gold.
WAR.PEACE.hover = WAR.PEACE.hover or { hands = "?", discards = "?", money = "?", status = "" }

local function _tip_value(colour, ref_key)
    return { n=G.UIT.O, config={ object = DynaText({
        string  = { { ref_table = WAR.PEACE.hover, ref_value = ref_key } },
        colours = { colour }, scale = 0.4, silent = true, pop_in = 0,
    }) } }
end

local function _tip_stat(label, colour, ref_key, minw)
    return { n=G.UIT.C, config={ align="cm", padding=0.03 }, nodes={
        { n=G.UIT.R, config={ align="cm", padding=0.01 }, nodes={
            { n=G.UIT.T, config={ align="cm", scale=0.34, colour=G.C.WHITE, text=label } },
        }},
        { n=G.UIT.R, config={ align="cm", colour=G.C.UI.BACKGROUND_WHITE, r=0.1, padding=0.04,
                              minw=minw or 1.5, minh=0.5, emboss=0.05 }, nodes={
            _tip_value(colour, ref_key),
        }},
    }}
end

function WAR.UI.refresh_partner_values()
    local p = WAR.PEACE.partner or {}
    local h = WAR.PEACE.hover
    h.hands    = tostring(p.hands    or "?")
    h.discards = tostring(p.discards or "?")
    h.money    = "$" .. tostring(p.money or "?")
    h.status   = WAR.PEACE.status_text and WAR.PEACE.status_text(p) or ""
end

function WAR.UI.partner_hover_def()
    return { n=G.UIT.ROOT, config={ align="cm", colour=G.C.CLEAR }, nodes={
        { n=G.UIT.R, config={ padding=0.05, r=0.12, colour=G.C.DYN_UI.MAIN, emboss=0.07 }, nodes={
            { n=G.UIT.R, config={ align="cm", padding=0.07, r=0.1, colour=lighten(G.C.BLACK, 0.1) }, nodes={
                { n=G.UIT.R, config={ align="cm" }, nodes={
                    _tip_stat(localize('war_peace_tip_hands'),    G.C.BLUE,  "hands",    1.3),
                    _tip_stat(localize('war_peace_tip_discards'), G.C.RED,   "discards", 1.5),
                    _tip_stat(localize('war_peace_tip_money'),    G.C.MONEY, "money",    1.5),
                }},
                -- Status gets the same white area as the numbers, its text dark
                -- so it stays readable at this size.
                { n=G.UIT.R, config={ align="cm", padding=0.03 }, nodes={
                    { n=G.UIT.C, config={ align="cm", colour=G.C.UI.BACKGROUND_WHITE, r=0.1,
                                          padding=0.05, minw=4.6, minh=0.5, emboss=0.05 }, nodes={
                        { n=G.UIT.O, config={ object = DynaText({
                            string  = { { ref_table = WAR.PEACE.hover, ref_value = "status" } },
                            colours = { G.C.UI.TEXT_DARK }, scale = 0.36, silent = true, pop_in = 0,
                        }) } },
                    }},
                }},
            }},
        }},
    }}
end

-- Is the pointer on the round-score area? Every element under the row is armed,
-- so an identity check against that set covers the whole area.
function WAR.UI.partner_hover_open()
    local t = G.CONTROLLER and G.CONTROLLER.hovering and G.CONTROLLER.hovering.target
    return (t ~= nil and WAR.UI._tooltip_set and WAR.UI._tooltip_set[t] == true) or false
end

-- The score popup is built by whoever is hovered, and only the row carries its
-- builder. With the whole row collidable the pointer often lands on a child, so
-- raise the row's popup on its behalf and take it down again on the way out.
function WAR.UI.sync_score_hover()
    local row = WAR.UI._tooltip_row
    if not (row and row.config) then return end
    local hit = G.CONTROLLER and G.CONTROLLER.hovering and G.CONTROLLER.hovering.target
    if hit == row then return end          -- vanilla is already driving it

    local build = row.config.cart_hover_func
    if WAR.UI.partner_hover_open() then
        if type(build) == "function" and not (row.children and row.children.h_popup) then
            local ok, def = pcall(build)
            if ok and def then
                row.config.h_popup = def
                row.config.h_popup_config = { align = "cr", offset = { x = 0.2, y = 0 }, parent = row }
                if Node and Node.hover then Node.hover(row) end
            end
        end
    elseif row.children and row.children.h_popup then
        row:stop_hover()
    end
end

-- Ours gets a box of its own, directly under the round score. Whatever the
-- score hover draws keeps vanilla's spot untouched, and both are on screen at
-- the same time instead of fighting over one popup slot. Built on the way in,
-- taken down on the way out — never rebuilt while it is open.
function WAR.UI.show_partner_hover()
    if G.WAR_PARTNER_HOVER then
        WAR.UI.refresh_partner_values()
        return
    end
    local row = WAR.UI._tooltip_row
    if not (row and row.T) then return end
    WAR.UI.refresh_partner_values()
    -- Below the row: 'bli' puts the box's own bottom at the row's bottom, which
    -- draws it over the round score, so anchor at the row's top and step down by
    -- the row's height instead.
    G.WAR_PARTNER_HOVER = UIBox({
        definition = WAR.UI.partner_hover_def(),
        config = { type = "HUD", align = "tli",
                   offset = { x = 0, y = (row.T.h or 0.9) + 0.06 },
                   major = row, bond = "Glued" },
    })
end

function WAR.UI.hide_partner_hover()
    if G.WAR_PARTNER_HOVER then
        G.WAR_PARTNER_HOVER:remove()
        G.WAR_PARTNER_HOVER = nil
    end
end

-- Arm the hover: collision across the whole row subtree (the pointer lands on
-- the inner chips element, not the row) and nothing on the elements themselves
-- — the hover popup in that spot belongs to vanilla.
function WAR.UI.attach_partner_tooltip()
    if not (G.HUD and G.HUD.get_UIE_by_ID) then return end
    local row = G.HUD:get_UIE_by_ID("row_dollars_chips")
    if not row or not row.config then return end
    -- Re-arming every frame walked the whole HUD subtree 60 times a second.
    if WAR.UI._tooltip_row == row and WAR.UI._tooltip_set then return end

    local els, set = {}, {}
    local function arm(el)
        if not (el and el.config) or set[el] then return end
        set[el] = true
        els[#els + 1] = el
        if el.states and el.states.collide then el.states.collide.can = true end
        if el.states and el.states.hover   then el.states.hover.can   = true end
        local kids = el.children
        if type(kids) == "table" then
            for _, child in pairs(kids) do arm(child) end
        end
    end
    arm(row)
    WAR.UI._tooltip_els = els
    WAR.UI._tooltip_set = set
    WAR.UI._tooltip_row = row
end

-- The round-score counter reads G.GAME.chips_text. In Peace it shows the team
-- total instead, so the number moves the way a played hand would move it —
-- vanilla's own value stays untouched for scoring and for what we report.
function WAR.UI.install_peace_chip_display()
    if WAR.UI._chip_display_wrapped or not G.FUNCS.chip_UI_set then return end
    local orig = G.FUNCS.chip_UI_set
    G.FUNCS.chip_UI_set = function(e)
        if WAR.PEACE and WAR.PEACE.active and WAR.PEACE.active() then
            local total = WAR.PEACE.team_chips()
            local text  = WAR.SCORE.format(total)
            if G.GAME.chips_text ~= text then
                e.config.scale = math.min(0.8, scale_number(total, 1.1))
                G.GAME.chips_text = text
            end
            return
        end
        return orig(e)
    end
    WAR.UI._chip_display_wrapped = true
end

-- Applied once per blind: the requirement number and the hover arming.
function WAR.UI.setup_peace_hud()
    if not (WAR.PEACE and WAR.PEACE.active and WAR.PEACE.active()) then return end
    WAR.UI.install_peace_chip_display()
    -- The shared deck gets its IDs as soon as the run exists; doing it from a
    -- queued event lost the event to the run transition.
    if WAR.DECK_SYNC and not WAR.DECK_SYNC.is_ready() and G.playing_cards and #G.playing_cards > 0 then
        WAR.DECK_SYNC.assign_ids()
    end
    WAR.UI.attach_partner_tooltip()
    if not (G.HUD_blind and G.HUD_blind.get_UIE_by_ID) then return end
    WAR.PEACE.refresh_text()

    local count_el = G.HUD_blind:get_UIE_by_ID("HUD_blind_count")
    if count_el then
        count_el.config.ref_table = WAR.PEACE
        count_el.config.ref_value = "blind_text"
        count_el.config.func      = "war_blind_chip_scale"
    end
end

function WAR.UI.disarm_partner_tooltip()
    local row = WAR.UI._tooltip_row
    if row and row.children and row.children.h_popup then row:stop_hover() end
    WAR.UI.hide_partner_hover()
    WAR.UI._tooltip_els = nil
    WAR.UI._tooltip_set = nil
    WAR.UI._tooltip_row = nil
end

-- Called every frame from Game:update. Keeps the blind HUD armed after vanilla
-- rebuilds it, and shows our box while the round score is hovered.
function WAR.UI.tick_peace_hud()
    if not (WAR.PEACE and WAR.PEACE.active and WAR.PEACE.active()) then
        WAR.UI.disarm_partner_tooltip()
        return
    end
    WAR.UI.install_peace_chip_display()
    -- The shared deck gets its IDs as soon as the run exists; doing it from a
    -- queued event lost the event to the run transition.
    if WAR.DECK_SYNC and not WAR.DECK_SYNC.is_ready() and G.playing_cards and #G.playing_cards > 0 then
        WAR.DECK_SYNC.assign_ids()
    end
    WAR.UI.attach_partner_tooltip()
    if not (G.HUD_blind and G.HUD_blind.get_UIE_by_ID) then return end
    WAR.PEACE.refresh_text()

    local count_el = G.HUD_blind:get_UIE_by_ID("HUD_blind_count")
    if count_el and count_el.config.ref_value ~= "blind_text" then
        WAR.UI.setup_peace_hud()
        return
    end

    WAR.UI.sync_score_hover()
    if WAR.UI.partner_hover_open() then
        WAR.UI.show_partner_hover()
    else
        WAR.UI.hide_partner_hover()
    end
end

-- Take over G.HUD_blind for the duration of a rival round.
function WAR.UI.update_blind_hud()
    if not WAR.GAME.active then return end
    if not (G.HUD_blind and G.HUD_blind.get_UIE_by_ID) then return end
    WAR.UI.refresh_hud()

    local count_el = G.HUD_blind:get_UIE_by_ID("HUD_blind_count")
    if count_el then
        count_el.config.ref_table = WAR.UI._hud
        count_el.config.ref_value = "enemy_score"
        count_el.config.func      = "war_blind_chip_scale"
    end

    -- Blind name -> opponent username
    local name_el = G.HUD_blind:get_UIE_by_ID("HUD_blind_name")
    if name_el and name_el.config and name_el.config.object then
        local obj = name_el.config.object
        obj._war_orig_string = obj.config.string
        obj._war_orig_maxw   = obj.config.maxw
        obj.config.string = {{ ref_table = WAR.UI._hud, ref_value = "enemy_name" }}
        obj.config.maxw   = 4.5
        obj.scale = obj.config.scale
        obj:update_text(true)
        if obj.config.maxw then
            obj.scale = obj.scale * math.min(1, obj.config.maxw / (obj.config.W or 1))
        end
        obj:update_text(true)
    end

    local hud_blind = G.HUD_blind:get_UIE_by_ID("HUD_blind")
    if hud_blind then
        local labels = hud_blind.children[2]
            and hud_blind.children[2].children[2]
            and hud_blind.children[2].children[2].children[2]
        if labels then
            if labels.children[1] and labels.children[1].children[1] then
                labels.children[1].children[1].config.text = localize('war_hud_enemy_score')
            end
            if labels.children[3] and labels.children[3].children[1] then
                labels.children[3].children[1].config.text = localize('war_hud_enemy_hands')
            end
        end
    end

    local reward_el = G.HUD_blind:get_UIE_by_ID("dollars_to_be_earned")
    if reward_el then
        reward_el.parent.parent.states.visible = false
        reward_el.config.object.config.string = {
            { ref_table = WAR.UI._hud, ref_value = "enemy_hands" },
        }
        reward_el.config.object:update_text()
    end

    G.HUD_blind.alignment.offset.y = 0

    G.E_MANAGER:add_event(Event({
        trigger = 'after', delay = 0.15, blockable = false,
        func = function()
            if not G.HUD_blind then return true end
            local re = G.HUD_blind:get_UIE_by_ID("dollars_to_be_earned")
            local ce = G.HUD_blind:get_UIE_by_ID("HUD_blind_count")
            if re then re.parent.parent.states.visible = true; re.config.object:pop_in(0) end
            if ce then ce:juice_up() end
            return true
        end,
    }))
end

-- Restore G.HUD_blind to vanilla state after the rival round ends.
function WAR.UI.reset_blind_hud()
    if not (G.HUD_blind and G.HUD_blind.get_UIE_by_ID) then return end

    local count_el = G.HUD_blind:get_UIE_by_ID("HUD_blind_count")
    if count_el then
        count_el.config.ref_table = G.GAME.blind
        count_el.config.ref_value = "chip_text"
        count_el.config.func      = nil
    end

    local name_el = G.HUD_blind:get_UIE_by_ID("HUD_blind_name")
    if name_el and name_el.config and name_el.config.object then
        local obj = name_el.config.object
        if obj._war_orig_string then
            obj.config.string = obj._war_orig_string
            obj.config.maxw   = obj._war_orig_maxw
            obj._war_orig_string = nil
            obj._war_orig_maxw   = nil
            obj.scale = obj.config.scale
            obj:update_text(true)
            if obj.config.maxw then
                obj.scale = obj.scale * math.min(1, obj.config.maxw / (obj.config.W or 1))
            end
            obj:update_text(true)
        end
    end

    local hud_blind = G.HUD_blind:get_UIE_by_ID("HUD_blind")
    if hud_blind then
        local labels = hud_blind.children[2]
            and hud_blind.children[2].children[2]
            and hud_blind.children[2].children[2].children[2]
        if labels then
            if labels.children[1] and labels.children[1].children[1] then
                labels.children[1].children[1].config.text = localize('ph_blind_score_at_least')
            end
            if labels.children[3] and labels.children[3].children[1] then
                labels.children[3].children[1].config.text = localize('ph_blind_reward')
            end
        end
    end

    local reward_el = G.HUD_blind:get_UIE_by_ID("dollars_to_be_earned")
    if reward_el then
        reward_el.config.object.config.string = {
            { ref_table = G.GAME.current_round, ref_value = "dollars_to_be_earned" },
        }
        reward_el.config.object:update_text()
    end
end

-- ── Timer HUD ─────────────────────────────────────────────────────────────
-- When a blind timer is running, we hijack the "Round" label to say "Timer"
-- (or "Paused") and turn the number box itself into an orange button.
-- The waiting player (is_mine = true) can click it to pause/resume.
-- The late player just sees the orange countdown with no click action.

local function _round_label_node()
    if not (G.HUD and G.HUD.get_UIE_by_ID) then
        WAR.log("[WAR HUD] _round_label_node: G.HUD not ready")
        return nil, nil, nil
    end
    local row = G.HUD:get_UIE_by_ID('row_round_text')
    if not row then
        WAR.log("[WAR HUD] _round_label_node: row_round_text not found")
        return nil, nil, nil
    end
    local c     = row.parent
    local label = c and c.children[1] and c.children[1].children[1]
    return c, label, row
end

local function _round_dynatext()
    if not (G.HUD and G.HUD.get_UIE_by_ID) then return nil end
    local o = G.HUD:get_UIE_by_ID('round_UI_count')
    return o and o.config and o.config.object
end

-- The round number is a DynaText anchored on G.GAME.round. A ruleset clock
-- points it at its own countdown table instead, so ease_round keeps adding to
-- the real round underneath while the box shows the clock.
local function _round_ref_entry()
    local dyna = _round_dynatext()
    local entry = dyna and dyna.config and dyna.config.string and dyna.config.string[1]
    if type(entry) ~= "table" then return nil, nil end
    return dyna, entry
end

function WAR.UI.set_round_ref_to_clock(t)
    local dyna, entry = _round_ref_entry()
    if not (dyna and entry) then return end
    if not entry._war_ref_orig then
        entry._war_ref_orig = { ref_value = entry.ref_value }
    end
    entry.ref_table = t
    entry.ref_value = "secs"
    dyna:update_text()
end

function WAR.UI.restore_round_ref()
    local dyna, entry = _round_ref_entry()
    if not (dyna and entry) then return end
    local orig = entry._war_ref_orig
    if not orig then return end
    -- Always the run on screen now: a match that ended between the two calls
    -- left the captured table behind with the old G.GAME.
    entry.ref_table = G.GAME or entry.ref_table
    entry.ref_value = orig.ref_value or "round"
    entry._war_ref_orig = nil
    dyna:update_text()
end

function WAR.UI.update_timer_hud_label()
    local _, label = _round_label_node()
    if not label then return end
    local t = WAR.GAME._pvp_timer
    if t then
        label.config.text = t.paused and localize('war_round_paused')
                                      or localize('war_round_timer')
    else
        label.config.text = localize('k_round')
    end
end

function WAR.UI.setup_timer_hud()
    local c, _, row = _round_label_node()
    if not c or not row then return end
    local t = WAR.GAME._pvp_timer
    if t and t._otc then
        WAR.UI.set_round_ref_to_clock(t)
    else
        WAR.UI.restore_round_ref()
    end
    local timer_colour = (t and t.paused) and G.C.RED or G.C.IMPORTANT
    if row._war_timer_orig then
        -- Already set up: re-sync colour and hover/shadow if is_mine changed.
        row.config.colour = timer_colour
        if t and t.is_mine then
            row.config.hover      = true
            row.config.shadow     = true
            row.states.hover.can  = true
        elseif not t or not t.is_mine then
            row.config.hover      = row._war_timer_orig.hover
            row.config.shadow     = row._war_timer_orig.shadow
            row.states.hover.can  = row._war_timer_orig.hover_can
        end
        WAR.UI.update_timer_hud_label()
        if t then t._hud_row = row end
        return
    end
    -- First time: save originals on the number box and style it.
    local dyna = _round_dynatext()
    -- The DynaText can outlive the row it sits in (a rebuilt HUD reuses it), so
    -- the true original scale is kept on the object: multiplying the live scale
    -- by 0.7 again on every rebuild would shrink the countdown to nothing.
    local dyna_orig_scale = dyna and (dyna._war_scale_orig or dyna.scale)
    row._war_timer_orig = {
        colour      = row.config.colour,
        hover       = row.config.hover,
        hover_can   = row.states.hover.can,
        shadow      = row.config.shadow,
        dyna_col    = dyna and dyna.colours and dyna.colours[1],
        dyna_scale  = dyna_orig_scale,
    }
    -- Orange (or red if paused) background, white number text.
    row.config.colour    = timer_colour
    row.states.hover.can = false  -- enabled below only for the waiting player
    if dyna then
        if dyna.colours then dyna.colours[1] = G.C.WHITE end
        dyna._war_scale_orig = dyna_orig_scale
        dyna.scale = (dyna_orig_scale or 1) * 0.7
        dyna:update_text(true)
    end
    if t and t.is_mine then
        row.config.hover      = true
        row.config.shadow     = true
        row.states.hover.can  = true
    end
    if t then t._hud_row = row end
    WAR.UI.update_timer_hud_label()
end

-- Per-frame safety net: the clock arrives by message, so it can land while the
-- HUD is mid-rebuild (select screen → blind) and style a row that is replaced
-- on the next frame — the countdown then runs with the box still reading
-- "Round". Cheap enough to tick at ~5 Hz: only the node lookup, and restyle
-- only when the live row is not the one we styled.
function WAR.UI.sync_timer_hud()
    local t = WAR.GAME._pvp_timer
    if not t then return end
    local now = WAR.GAME.now()
    if t._hud_at and (now - t._hud_at) < 0.2 then return end
    t._hud_at = now
    local _, _, row = _round_label_node()
    if not row then return end          -- HUD not built yet: try again next tick
    if row ~= t._hud_row or not row._war_timer_orig then
        WAR.UI.setup_timer_hud()
    else
        WAR.UI.update_timer_hud_label()
    end
end

function WAR.UI.reset_timer_hud()
    local c, label, row = _round_label_node()
    if not c then return end
    if row and row._war_timer_orig then
        row.config.colour    = row._war_timer_orig.colour
        row.config.hover     = row._war_timer_orig.hover
        row.config.shadow    = row._war_timer_orig.shadow
        row.states.hover.can = row._war_timer_orig.hover_can
        local dyna = _round_dynatext()
        if dyna and dyna.colours and row._war_timer_orig.dyna_col then
            dyna.colours[1] = row._war_timer_orig.dyna_col
        end
        if dyna and row._war_timer_orig.dyna_scale then
            dyna.scale = row._war_timer_orig.dyna_scale
            dyna:update_text(true)
        end
        row._war_timer_orig = nil
    end
    if label then label.config.text = localize('k_round') end
    WAR.UI.restore_round_ref()
end

-- Toggle sends to the relay, which pauses/resumes the authoritative countdown
-- and broadcasts the new state to both players via blindTimer.
G.FUNCS.war_timer_toggle = function(e)
    local t = WAR.GAME._pvp_timer
    if not (t and t.is_mine) then
        WAR.log("[WAR] war_timer_toggle: blocked t=" .. tostring(t) .. " is_mine=" .. tostring(t and t.is_mine))
        return
    end
    WAR.log("[WAR] war_timer_toggle: paused=" .. tostring(t.paused))
    local action = t.paused and "resumeTimer" or "pauseTimer"
    WAR.log("[WAR] war_timer_toggle: sending " .. action)
    WAR.NET.send({ action = action })
end

WAR.log("[WAR] ui/hud loaded")

-- If the blind is a PVP blind, set the name of the blind to the opponent's name
if Blind then
    local set_text_hook = Blind.set_text
    function Blind:set_text()
        set_text_hook(self)
        if self.config.blind and WAR.is_rival_blind(self.config.blind) then
            self.loc_name = WAR.LOBBY.is_host and WAR.LOBBY.guest_name or WAR.LOBBY.host_name
        end
    end
end