-- Packaged ruleset: replace each main-shop joker/consumable slot with a booster
-- pack of the matching type.  Both players share the same relay seed so
-- G.GAME._packaged_ctr advances identically on both clients, keeping pack
-- selection in sync.
--
-- Vanilla kind → consumable-set mapping (Booster.kind != ConsumableType.key for
-- the two oldest types).  Modded types fall back to kind == ConsumableType.key,
-- which is the convention most mods follow.
WAR.RULESETS["packaged"] = {
    key    = "packaged",
    layers = {},
}

-- Known Booster.kind values for vanilla consumable/joker types.
-- Standard packs contain playing cards; they map to 'Base' (and by fallback
-- to 'Enhanced') so Magic Trick / modded playing-card shop slots get replaced.
local KIND_TO_SET = {
    Buffoon   = 'Joker',
    Arcana    = 'Tarot',
    Celestial = 'Planet',
    Spectral  = 'Spectral',
    Standard  = 'Base',
}

-- Build a cache mapping consumable-set key → sorted list of booster pack keys.
-- Called once per game (cached in G.GAME._packaged_cache).  Standard packs
-- (playing-card packs) are included under 'Base' so that Magic Trick and
-- modded methods that add playing cards to shop slots are also replaced.
local function build_pack_cache()
    -- Case-folded index of ConsumableType keys so fuzzy matching doesn't need
    -- a full scan on every pack.  lower(key) → canonical key.
    local lc_types = {}
    if SMODS and SMODS.ConsumableTypes then
        for k in pairs(SMODS.ConsumableTypes) do
            lc_types[k:lower()] = k
        end
    end

    -- Map a booster's kind string to the ConsumableType key for its shop
    -- slots. Vanilla kinds are hardcoded; modded ones try an exact match,
    -- then case-insensitive, then strip a _pack/_card suffix and retry
    -- (e.g. "umbral_pack" → "umbral" → "Umbral").
    local function kind_to_set(kind)
        local s = KIND_TO_SET[kind]
        if s then return s end
        if SMODS and SMODS.ConsumableTypes and SMODS.ConsumableTypes[kind] then
            return kind
        end
        s = lc_types[kind:lower()]
        if s then return s end
        local stripped = kind:match('^(.-)_packs?$') or kind:match('^(.-)_cards?$')
        if stripped then
            if SMODS and SMODS.ConsumableTypes and SMODS.ConsumableTypes[stripped] then
                return stripped
            end
            s = lc_types[stripped:lower()]
            if s then return s end
        end
        return nil
    end

    local cache = {}
    for _, pack in ipairs(G.P_CENTER_POOLS.Booster or {}) do
        if pack.kind then
            local set = kind_to_set(pack.kind)
            if set then
                cache[set] = cache[set] or {}
                table.insert(cache[set], pack.key)
            end
        end
    end
    -- Sort each list so selection is deterministic regardless of pool insertion
    -- order on the two clients.
    for _, list in pairs(cache) do table.sort(list) end
    return cache
end

WAR.RULESETS["packaged"]["calculate"] = function(self, context)
    -- Only act on main-shop slots (not the booster-pack row or voucher row).
    if not (context.create_shop_card and context.cardarea == G.shop_jokers) then
        return
    end

    -- Lazily build the type → packs table once per game.
    if not G.GAME._packaged_cache then
        G.GAME._packaged_cache = build_pack_cache()
    end

    local packs = G.GAME._packaged_cache[context.set]
                  or (context.set == 'Enhanced' and G.GAME._packaged_cache['Base'])
    if not packs or #packs == 0 then return end

    -- Advance a per-slot counter so each shop slot seeds differently.
    G.GAME._packaged_ctr = (G.GAME._packaged_ctr or 0) + 1
    local seed = pseudoseed('packaged_shop'
        .. G.GAME.round_resets.ante .. G.GAME._packaged_ctr)
    local idx = pseudorandom(seed, 1, #packs)
    return { shop_create_flags = { set = 'Booster', key = packs[idx] } }
end
