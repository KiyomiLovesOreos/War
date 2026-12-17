WAR.RULESETS["weeworld"] = {
    key         = "weeworld",
    layers      = {},

    -- wowie ME, BITTERDOES did something here!!
    -- removes majority of all Jokers, Consumables and Vouchers, other than that

    -- Vanilla sets this ruleset touches, on top of every modded consumable
    -- type (culled the same way when a run starts). Anything outside both —
    -- sleeves, card backs, editions, enhancements, etc. — is left alone
    targetSets = {
        Joker    = true,
        Tarot    = true,
        Planet   = true,
        Spectral = true,
        Booster  = true,
        Voucher  = true,
        Tag      = true,
    },

    -- Shown in the settings tab that appears for this ruleset only.
    options = {
        { key = "weeworld_showman", label = "war_opt_showman", default = true },
    },
}

local maxSets = {
    -- set name = int
    Joker    = 30,
    Tarot    = 8,
    Planet   = 6,
    Spectral = 8,
    Booster  = 16,
    Voucher  = 4,
    Tag      = 12,
}

-- Everything Wee World culls: the vanilla sets in targetSets plus every modded
-- consumable type SMODS knows about. Mods register their types while they load,
-- so this is resolved when a run starts rather than at load time. Sets in
-- neither list (sleeves, card backs, editions, enhancements, ...) stay alone.
local function weeworld_target_sets()
    local sets = {}
    for k in pairs(WAR.RULESETS["weeworld"].targetSets) do sets[k] = true end
    if SMODS and SMODS.ConsumableTypes then
        for k in pairs(SMODS.ConsumableTypes) do sets[k] = true end
    end
    return sets
end

-- How many entries of a set survive. Vanilla sets have a tuned cap; anything
-- modded keeps a quarter of the set, and never drops to zero — a type with
-- three cards keeps one instead of disappearing entirely.
local function weeworld_keep(set, count)
    return maxSets[set] or math.max(1, math.floor(count / 4))
end

WAR.RULESETS["weeworld"]["calculate"] = function(self, context)
    if not context.war_gameStart then return end -- my precious indents*

    WAR.log("Hello World!")

    G.GAME.banned_keys = G.GAME.banned_keys or {}

    local targetSets = weeworld_target_sets()
    local sets = {}
    local t2Vouchers = {}

    for _, object in pairs(G.P_CENTERS) do -- differentiate sets
        if
            not object.set or not object.key or
            not targetSets[object.set]
        then goto continue end

        if object.requires then table.insert(t2Vouchers, object) goto continue end

        sets[object.set] = sets[object.set] or {}
        table.insert(sets[object.set], object)

        ::continue::
    end

    -- Tags live in G.P_TAGS / G.P_CENTER_POOLS["Tag"], not G.P_CENTERS.
    -- Their requires field is a discovery gate (string key), not a dependency
    -- chain, so they go straight into the pool with no t2 processing.
    if targetSets["Tag"] and G.P_CENTER_POOLS["Tag"] then
        sets["Tag"] = sets["Tag"] or {}
        for _, object in ipairs(G.P_CENTER_POOLS["Tag"]) do
            if object.key then
                table.insert(sets["Tag"], object)
            end
        end
    end
    -- where the magic happens, shuffles set tables, then top to bottom until hitting maxSet
    for set, objects in pairs(sets) do
        table.sort(objects, function(a, b) return a.key < b.key end)

        for ix = #objects, 2, -1 do
            local j = pseudorandom(objects[ix].key, 1, ix)
            objects[ix], objects[j] = objects[j], objects[ix]
        end

        local keep = weeworld_keep(set, #objects)
        for i = #objects, keep + 1, -1 do -- keep exactly `keep` items
            WAR.log(objects[i].key)
            G.GAME.banned_keys[objects[i].key] = true
        end
    end


    -- remove corresponding tier two vouchers
    for _, voucher in pairs(t2Vouchers) do
        for _, required in pairs(voucher.requires) do
            if G.GAME.banned_keys[required] then
                G.GAME.banned_keys[voucher.key] = true
                break
            end
        end
    end
end


-- hooks
local showman_ref = SMODS.showman
function SMODS.showman(card_key)
    local _, ruleset = WAR.active_pair()
    if WAR.has_ruleset(ruleset, "weeworld") and WAR.option_value("weeworld_showman") then return true end
	return showman_ref(card_key)
end
