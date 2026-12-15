-- ui/utils.lua
-- Shared helpers. All War UI built on top of these.

WAR.UI.UTILS = {}

-- WAR.UI.open: show a War screen with a vanilla-style slide-up (bond='Weak', y=10).
-- Matches G.FUNCS.overlay_menu exactly: start offset y=10, target y=0, align_to_major.
function WAR.UI.open(definition, offset_y)
    if G.OVERLAY_MENU then G.OVERLAY_MENU:remove() end
    G.SETTINGS.paused = true
    G.CONTROLLER.locks.frame_set = true
    G.CONTROLLER.locks.frame     = true
    G.CONTROLLER:mod_cursor_context_layer(1)
    G.OVERLAY_MENU = UIBox{
        definition = definition,
        config = {
            align  = "cm",
            offset = { x = 0, y = offset_y or 10 },
            major  = G.ROOM_ATTACH,
            bond   = "Weak",
        }
    }
    G.OVERLAY_MENU.alignment.offset.y = 0
    G.ROOM.jiggle = G.ROOM.jiggle + 1
    G.OVERLAY_MENU:align_to_major()
end

-- WAR.UI.open_popup: bottom-up slide for smaller overlay popups.
function WAR.UI.open_popup(definition)
    if G.OVERLAY_MENU then G.OVERLAY_MENU:remove() end
    G.SETTINGS.paused = true
    G.CONTROLLER.locks.frame_set = true
    G.CONTROLLER.locks.frame     = true
    G.CONTROLLER:mod_cursor_context_layer(1)
    G.OVERLAY_MENU = UIBox{
        definition = definition,
        config = {
            align  = "cm",
            offset = { x = 0, y = 0 },
            major  = G.ROOM_ATTACH,
            bond   = "Weak",
        }
    }
    local box   = G.OVERLAY_MENU
    local SLIDE = 10
    local function place()
        box:align_to_major()
        box.VT.x = box.T.x
        box.VT.y = box.T.y + SLIDE
    end
    place()
    -- second pass in case a child object resized the box
    G.E_MANAGER:add_event(Event({
        trigger = "immediate", blockable = false,
        func = function()
            if G.OVERLAY_MENU == box then place() end
            return true
        end,
    }))
    G.ROOM.jiggle = G.ROOM.jiggle + 1
end

-- WAR.UI.open_instant: overlay popup, appears immediately with no animation.
-- bond='Glued' means animated child objects can't cause it to drift or slide.
function WAR.UI.open_instant(definition)
    if G.OVERLAY_MENU then G.OVERLAY_MENU:remove() end
    G.SETTINGS.paused = true
    G.CONTROLLER.locks.frame_set = true
    G.CONTROLLER.locks.frame     = true
    G.CONTROLLER:mod_cursor_context_layer(1)
    G.OVERLAY_MENU = UIBox{
        definition = definition,
        config = {
            align  = "cm",
            offset = { x = 0, y = 0 },
            major  = G.ROOM_ATTACH,
            bond   = "Glued",
        }
    }
    G.ROOM.jiggle = G.ROOM.jiggle + 1
end

-- WAR.UI.show_lobby: replaces the main menu button row with the lobby bar.
-- Mirrors G.FUNCS.display_lobby_main_menu_UI from BalatroMultiplayer exactly:
-- removes G.MAIN_MENU_UI and stores the lobby bar there instead.
function WAR.UI.show_lobby(definition)
    if not (G.STAGE and G.STAGE == G.STAGES.MAIN_MENU) then return end
    if G.MAIN_MENU_UI then G.MAIN_MENU_UI:remove() end
    -- Hide the profile/run button while in a lobby
    if G.PROFILE_BUTTON then G.PROFILE_BUTTON:remove(); G.PROFILE_BUTTON = nil end
    G.MAIN_MENU_UI = UIBox{
        definition = definition,
        config = {
            align  = "bmi",
            offset = { x = 0, y = 0 },
            major  = G.ROOM_ATTACH,
            bond   = "Glued",
        }
    }
    G.MAIN_MENU_UI.alignment.offset.y = 0
    G.ROOM.jiggle = G.ROOM.jiggle + 1
    G.MAIN_MENU_UI:align_to_major()
end

-- WAR.UI.hide_lobby: removes the lobby bar and restores the standard main menu.
function WAR.UI.hide_lobby()
    if G.MAIN_MENU_UI then G.MAIN_MENU_UI:remove() end
    G.MAIN_MENU_UI = UIBox{
        definition = create_UIBox_main_menu_buttons(),
        config = {
            align  = "bmi",
            offset = { x = 0, y = 0 },
            major  = G.ROOM_ATTACH,
            bond   = "Glued",
        }
    }
    G.MAIN_MENU_UI.alignment.offset.y = 0
    G.ROOM.jiggle = G.ROOM.jiggle + 1
    G.MAIN_MENU_UI:align_to_major()
    -- Restore profile button
    if not G.PROFILE_BUTTON and not G.F_DISP_USERNAME then
        G.PROFILE_BUTTON = UIBox{
            definition = create_UIBox_profile_button(),
            config = { align="bli", offset={x=0,y=0}, major=G.ROOM_ATTACH, bond="Glued" }
        }
        G.PROFILE_BUTTON.alignment.offset.x = 0
        G.PROFILE_BUTTON:align_to_major()
    end
end

-- WAR.UI.create_spacer: mirrors MP.UI.create_spacer exactly.
--   create_spacer()           -> horizontal gap (C, minw)
--   create_spacer(size, true) -> vertical gap   (R, minh)
function WAR.UI.create_spacer(size, row)
    size = size or 0.2
    if row then
        return { n=G.UIT.R, config={ align="cm", minh=size }, nodes={} }
    else
        return { n=G.UIT.C, config={ align="cm", minw=size }, nodes={} }
    end
end

-- Creates a blind-chip sprite sized and positioned relative to a parent sprite.
function WAR.UI.create_blind_sprite(center, x, y, w, h)
    return SMODS.create_sprite(x, y, w, h, center.atlas or "blind_chips",
        center.pos or G.P_BLINDS.bl_small.pos)
end

-- Creates a small UIBox showing the boss blind sprite and attaches it to the
-- bottom-left corner of `node`. Used as a badge over the rival pfp chip.
function WAR.UI.mini_blind(center, size, node)
    return UIBox({
        definition = {
            n = G.UIT.ROOT,
            config = { colour = G.C.CLEAR },
            nodes = {
                {
                    n = G.UIT.O,
                    config = {
                        object = WAR.UI.create_blind_sprite(
                            center, node.T.x, node.T.y, size, size)
                    }
                }
            }
        },
        config = {
            parent = node,
            align  = "bli",
            offset = { x = -size / 6, y = size / 6 },
        }
    })
end

function WAR.UI.cardarea_with_scrollbar(area, maxw)
    local box = SMODS.UIScrollBox({
        content = {
            definition = {
                n = G.UIT.ROOT,
                config = { align = "cm", colour = G.C.CLEAR, padding = 0.1 },
                nodes = {
                    {
                        n = G.UIT.O,
                        config = { object = area },
                    },
                },
            },
            config = { align = "cm" },
        },
        overflow = {
            node_config = {
                maxw = maxw,
                r = 0.1,
            },
        },
    })
    return {
        n = G.UIT.C,
        config = {
            padding = 0.1,
            align = "cm"
        },
        nodes = {
            {
                n = G.UIT.R,
                nodes = {
                    {
                        n = G.UIT.O,
                        config = {
                            object = box
                        }
                    }
                },
            },
            box.T.w > maxw and SMODS.GUI.scrollbar({
                w = maxw,
                bg_colour = { 0, 0, 0, 0.15 },
                knob_colour = G.C.FILTER,
                scroll_collision_obj = box,
                horizontal = true,
                h = 0.2,
            }) or nil
        },
    }
end

function WAR.UI.ui_with_scrollbar(ui, maxw)
    local box = SMODS.UIScrollBox({
        content = {
            definition = {
                n = G.UIT.ROOT,
                config = { align = "cm", colour = G.C.CLEAR, padding = 0.1 },
                nodes = ui,
            },
            config = { align = "cm" },
        },
        overflow = {
            node_config = {
                maxw = maxw,
                r = 0.1,
            },
        },
    })
    return {
        n = G.UIT.C,
        config = {
            padding = 0.1,
            align = "cm"
        },
        nodes = {
            {
                n = G.UIT.R,
                nodes = {
                    {
                        n = G.UIT.O,
                        config = {
                            object = box
                        }
                    }
                },
            },
            box.T.w > maxw and SMODS.GUI.scrollbar({
                w = maxw,
                bg_colour = { 0, 0, 0, 0.15 },
                knob_colour = G.C.FILTER,
                scroll_collision_obj = box,
                horizontal = true,
                h = 0.2,
            }) or nil
        },
    }
end

local text_input_hook = create_text_input
function create_text_input(args)
    if args.disabled then
        args.colour = G.C.GREY
    end
    local ret = text_input_hook(args)
    if args.disabled then
        ret.nodes[1].config.button = nil
        ret.nodes[1].config.hover = nil
        ret.nodes[1].nodes[1].nodes[1].config.func = nil
        local ui_letters = ret.nodes[1].nodes[1].nodes[1].nodes
        table.remove(ui_letters, #ui_letters)
        table.remove(ui_letters, #ui_letters)
    end
    return ret
end

function G.FUNCS.war_increment_num_input(e)
    local args = e.config.ref_table
    local curr_val = tonumber(args.ref_table[args.ref_value])
    curr_val = (curr_val or 0) + 1
    args.ref_table[args.ref_value] = tostring(curr_val)
    if args.callback then
        args.callback()
    end
    print(args.ref_table[args.ref_value])
    local target_id = args.id or "text_input"
    G.CONTROLLER.text_input_hook = e.UIBox:get_UIE_by_ID(target_id).children[1].children[1]
    G.CONTROLLER.text_input_id = target_id
    G.FUNCS.text_input_key({ key = "return", new_val = curr_val })
    print(args.ref_table[args.ref_value])
end

function G.FUNCS.war_decrement_num_input(e)
    local args = e.config.ref_table
    local curr_val = tonumber(args.ref_table[args.ref_value])
    curr_val = (curr_val or 0) - 1
    args.ref_table[args.ref_value] = tostring(curr_val)
    if args.callback then
        args.callback()
    end
    local target_id = args.id or "text_input"
    G.CONTROLLER.text_input_hook = e.UIBox:get_UIE_by_ID(target_id).children[1].children[1]
    G.CONTROLLER.text_input_id = target_id
    G.FUNCS.text_input_key({ key = "return", new_val = curr_val })
end

function G.FUNCS.war_can_increment(e)
    local args = e.config.ref_table
    local curr_val = tonumber(args.ref_table[args.ref_value])
    if args.disabled then
        e.config.colour = G.C.GREY
        e.config.button = nil
    end
    if e.config.increment then
        if not args.max or (args.max and curr_val + 1 <= args.max) then
            e.config.colour = args.colour
            e.config.button = "war_increment_num_input"
        else
            e.config.colour = G.C.GREY
            e.config.button = nil
        end
    else
        if not args.min or (args.min and curr_val - 1 >= args.min) then
            e.config.colour = args.colour
            e.config.button = "war_decrement_num_input"
        else
            e.config.colour = G.C.GREY
            e.config.button = nil
        end
    end
    
end

-- NOTE TO SELF - input_args must have distinct ids if you display multiple number inputs simultaneously
function WAR.UI.number_input(input_args, label_args)
    input_args.w = input_args.w or 2.5
    input_args.h = input_args.h or 0.7
    if input_args.disabled then
        input_args.colour = G.C.GREY
    end
    input_args.war_number_input = true
    local arrow_up = SMODS.create_sprite(0, 0, input_args.h * 0.3, input_args.h * 0.3, "dropdown_arrow", { x = 0, y = 0 })
    arrow_up.T.r = math.pi
    local arrow_down = SMODS.create_sprite(0, 0, input_args.h * 0.3, input_args.h * 0.3, "dropdown_arrow", { x = 0, y = 0 })
    local input = {
        n = G.UIT.R,
        config = { align = "cm", padding = 0.1 },
        nodes = {
            {
                n = G.UIT.C,
                config = {
                    minh = input_args.h,
                    minw = input_args.h,
                    align = "cm",
                    padding = 0.1,
                    colour = input_args.colour or G.C.BLUE,
                    hover = true,
                    shadow = true,
                    ref_table = input_args,
                    func = "war_can_increment",
                    button = "war_decrement_num_input",
                    r = 0.1,
                },
                nodes = {
                    {
                        n = G.UIT.O,
                        config = { object = arrow_down }
                    },
                }
            },
            create_text_input(input_args),
            {
                n = G.UIT.C,
                config = {
                    minh = input_args.h,
                    minw = input_args.h,
                    align = "cm",
                    padding = 0.1,
                    colour = input_args.colour or G.C.BLUE,
                    hover = true,
                    shadow = true,
                    increment = true,
                    ref_table = input_args,
                    func = "war_can_increment",
                    button = "war_increment_num_input",
                    r = 0.1,
                },
                nodes = {
                    {
                        n = G.UIT.O,
                        config = { object = arrow_up }
                    },
                }
            },
        }
    }
    if label_args then
        local range_desc = nil
        if input_args.max and input_args.min then
            range_desc = "(" .. input_args.min .. "-" .. input_args.max .. ")"
        elseif input_args.max then
            range_desc = "(<" .. input_args.max .. ")"
        elseif input_args.min then
            range_desc = "(>" .. input_args.min .. ")"
        end
        input = {
            n = G.UIT.R,
            config = { align = "cm" },
            nodes = {
                {
                    n = G.UIT.C,
                    config = { align = "cm" },
                    nodes = {
                        {
                            n = G.UIT.R,
                            config = { padding = 0.2, align = "cm" },
                            nodes = {
                                {
                                    n = G.UIT.T,
                                    config = {
                                        text = label_args.label,
                                        scale = label_args.scale,
                                        colour = label_args.colour,
                                    }
                                },
                                range_desc and {
                                    n = G.UIT.T,
                                    config = {
                                        text = range_desc,
                                        scale = label_args.scale * 0.9,
                                        colour = G.C.UI.TEXT_INACTIVE,
                                    }
                                } or nil,
                            }
                        },
                        input
                    }
                }
            }
        }
    end
    return input
end

function WAR.UI.set_letters(str, letters)
    for i = 1, #letters do
        if i <= string.len(str) then
            letters[i] = string.sub(str, i, i)
        else
            letters[i] = ""
        end
    end
end

WAR.log("[WAR] ui/utils loaded")
