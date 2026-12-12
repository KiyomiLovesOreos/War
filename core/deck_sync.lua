-- core/deck_sync.lua
-- Shared deck for Peace mode: every playing card carries a stable ID across
-- both clients. Changes (destroy, modify, add) are broadcast and applied live.
--
-- ID namespace: host cards get "h<n>", guest cards get "g<n>".  IDs are
-- assigned at run start for the initial deck, and sequentially thereafter for
-- dynamically added cards.  A card from the opponent has a prefix that doesn't
-- match our own, so the two namespaces can't collide.

WAR.DECK_SYNC = {
    _id_map  = {},   -- id -> card object (our local cards, keyed by ID)
    _next_id = 1,
}

local function sync_on()
    return WAR.PEACE and WAR.PEACE.active()
       and WAR.option_value("peace_sync_deck") ~= false
end

local function next_id()
    local n   = WAR.DECK_SYNC._next_id
    WAR.DECK_SYNC._next_id = n + 1
    return (WAR.LOBBY.is_host and "h" or "g") .. n
end

-- Assign stable IDs to every card in the initial deck.  Called from
-- on_start_game (sync.lua) right after the run builds G.playing_cards.
-- Uses the card index as the numeric part so both clients produce identical
-- IDs for the initial deck (same seed → same card order → same indices).
-- Set once the starting deck has IDs. Before that every card in the run is
-- "new" to this client, and broadcasting them made the partner emplace a second
-- copy of all 52.
function WAR.DECK_SYNC.is_ready()
    return WAR.DECK_SYNC._ready == true
end

function WAR.DECK_SYNC.reset()
    WAR.DECK_SYNC._id_map  = {}
    WAR.DECK_SYNC._next_id = 1
    WAR.DECK_SYNC._ready   = false
end

function WAR.DECK_SYNC.assign_ids()
    WAR.DECK_SYNC._id_map  = {}
    WAR.DECK_SYNC._next_id = 1
    local cards = G.playing_cards or {}
    local prefix = WAR.LOBBY.is_host and "h" or "g"
    for i, card in ipairs(cards) do
        local id = prefix .. i
        card._war_id = id
        WAR.DECK_SYNC._id_map[id] = card
    end
    WAR.DECK_SYNC._next_id = #cards + 1
    WAR.DECK_SYNC._ready   = true
    WAR.log(string.format("[WAR DECK] assigned IDs to %d cards", #cards))
end

-- Find a local card by its war_id.
function WAR.DECK_SYNC.card_by_id(id)
    if not id then return nil end
    -- Fast path: our own namespace map.
    local c = WAR.DECK_SYNC._id_map[id]
    if c then return c end
    -- Slow path: opponent's cards (we don't own them in the map, but they live
    -- in the card areas with _war_id set by on_deck_change).
    for _, area in ipairs({G.deck, G.hand, G.play, G.discard}) do
        if area and area.cards then
            for _, card in ipairs(area.cards) do
                if card._war_id == id then return card end
            end
        end
    end
    if G.playing_cards then
        for _, card in ipairs(G.playing_cards) do
            if card._war_id == id then return card end
        end
    end
    return nil
end

-- Register a newly created card and broadcast it to the opponent.
function WAR.DECK_SYNC.on_card_added(card)
    if not sync_on() then return end
    if not WAR.DECK_SYNC.is_ready() then return end   -- still building the starting deck
    if card._war_id then return end   -- already registered
    local id = next_id()
    card._war_id = id
    WAR.DECK_SYNC._id_map[id] = card
    if not WAR.NET.connected() then return end

    local center = card.config and card.config.center
    local enh    = center and center.key
    if enh == "c_base" then enh = nil end   -- no enhancement = plain card

    WAR.NET.send({
        action      = "deckChange",
        change      = "add",
        id          = id,
        rank        = card.base and card.base.value,
        suit        = card.base and card.base.suit,
        enhancement = enh,
        seal        = card.seal,
        edition     = card.edition and card.edition.type,
    })
    WAR.log(string.format("[WAR DECK] +card id=%s rank=%s suit=%s",
        id, tostring(card.base and card.base.value), tostring(card.base and card.base.suit)))
end

-- Broadcast a card destruction and clean up our registry.
function WAR.DECK_SYNC.on_card_removed(card)
    if not sync_on() then return end
    local id = card._war_id
    if not id then return end
    card._war_id = nil
    WAR.DECK_SYNC._id_map[id] = nil
    if not WAR.NET.connected() then return end
    WAR.NET.send({ action = "deckChange", change = "destroy", id = id })
    WAR.log("[WAR DECK] -card id=" .. id)
end

-- Broadcast a single-field modification (seal, edition, enhancement, or the
-- card's rank/suit).
function WAR.DECK_SYNC.on_card_changed(card, field, value)
    if not sync_on() then return end
    local id = card._war_id
    if not id then return end
    if not WAR.NET.connected() then return end
    WAR.NET.send({ action = "deckChange", change = "modify", id = id,
        field = field, value = value })
end

-- Apply an incoming deck change message from the opponent.
function WAR.DECK_SYNC.on_deck_change(m)
    if not (G.GAME and G.GAME.blind or G.STATE) then return end  -- guard before run
    local id     = m.id
    local change = m.change
    if not id then return end

    if change == "destroy" then
        local target = WAR.DECK_SYNC.card_by_id(id)
        if target then
            WAR.log("[WAR DECK] peer destroy id=" .. id)
            target._war_peer            = true
            target._war_peer_dissolving = true
            local ok, err = pcall(function() target:start_dissolve(nil, true) end)
            target._war_peer            = nil
            target._war_peer_dissolving = nil
            if not ok then
                WAR.log("[WAR DECK] destroy error: " .. tostring(err))
            end
        else
            WAR.log("[WAR DECK] destroy: card not found id=" .. id)
        end

    elseif change == "modify" then
        local target = WAR.DECK_SYNC.card_by_id(id)
        if target then
            target._war_peer = true
            if m.field == "seal" then
                pcall(function() target:set_seal(m.value, true, true) end)
            elseif m.field == "edition" then
                local ed = m.value and { [m.value] = true } or nil
                pcall(function() target:set_edition(ed, true, true) end)
            elseif m.field == "enhancement" then
                local center = m.value and G.P_CENTERS and G.P_CENTERS[m.value] or G.P_CENTERS['c_base']
                if center then pcall(function() target:set_ability(center, nil, true) end) end
            elseif m.field == "base" then
                local base_key = tostring(m.value)
                local base = G.P_CARDS and G.P_CARDS[base_key]
                if base then pcall(function() target:set_base(base, true) end) end
            end
            target._war_peer = nil
        end

    elseif change == "add" then
        -- Reconstruct the card and register it with the peer's ID so future
        -- changes (destroy, modify) can find it.
        local suit_abbr = {
            Hearts = "H", Diamonds = "D", Clubs = "C", Spades = "S"
        }
        local suit = m.suit or "Hearts"
        local rank = m.rank or "A"
        local abbr = suit_abbr[suit] or suit:sub(1, 1):upper()
        local base_key = rank .. "_" .. abbr
        local base = G.P_CARDS and G.P_CARDS[base_key]
        if not base then
            WAR.log("[WAR DECK] add: unknown base " .. base_key)
            return
        end
        local ok, new_card = pcall(function()
            local c = Card(
                G.deck.T.x, G.deck.T.y, G.CARD_W, G.CARD_H,
                nil, G.P_CENTERS['c_base']
            )
            c:set_base(base, true)
            if m.enhancement and G.P_CENTERS[m.enhancement] then
                c.config.center     = G.P_CENTERS[m.enhancement]
                c.config.center_key = m.enhancement
            end
            if m.seal then pcall(function() c:set_seal(m.seal, true, true) end) end
            if m.edition then
                pcall(function() c:set_edition({ [m.edition] = true }, true, true) end)
            end
            c._war_id      = id
            c._war_peer    = true   -- only while it is being created
            G.deck:emplace(c)
            c._war_peer    = nil    -- later edits on it are ours to broadcast
            WAR.DECK_SYNC._id_map[id] = c
            return c
        end)
        if ok and new_card then
            WAR.log("[WAR DECK] peer +card id=" .. id .. " " .. base_key)
        else
            WAR.log("[WAR DECK] add error: " .. tostring(new_card))
        end
    end
end

-- ── Hooks ─────────────────────────────────────────────────────────────────

-- Destruction hook: fires for all card dissolves (Tarot, joker effects, etc.).
-- Cards that are simply moved (played, drawn) don't go through start_dissolve.
local _orig_start_dissolve = Card.start_dissolve
function Card:start_dissolve(config_table, silent, dissolve_T)
    -- Only broadcast if this card has a War ID (is a tracked playing card) and
    -- it isn't a peer card being destroyed on our behalf (would loop).
    if self._war_id and not self._war_peer_dissolving then
        WAR.DECK_SYNC.on_card_removed(self)
    end
    return _orig_start_dissolve(self, config_table, silent, dissolve_T)
end

-- Addition hook: fires when a playing card is added to the deck pool
-- (bought in shop, created by Tarot, joker effect, etc.).
local _orig_add_to_deck = Card.add_to_deck
function Card:add_to_deck(from_debuff)
    _orig_add_to_deck(self, from_debuff)
    -- Only broadcast newly tracked playing cards (not jokers / consumables).
    if self.base and self.base.value and not self._war_peer then
        WAR.DECK_SYNC.on_card_added(self)
    end
end

-- Seal hook: set_seal fires for Tarot/spectral seal changes.
local _orig_set_seal = Card.set_seal
function Card:set_seal(seal, silent, immediate)
    local old = self.seal
    _orig_set_seal(self, seal, silent, immediate)
    if self._war_id and not self._war_peer and self.seal ~= old then
        WAR.DECK_SYNC.on_card_changed(self, "seal", self.seal)
    end
end

-- Enhancement hook: set_ability swaps the card's enhancement (Bonus, Glass,
-- Steel, Gold, ...). Without this the two decks drift apart on every tarot.
local _orig_set_ability = Card.set_ability
function Card:set_ability(center, initial, delay_sprites)
    local old = self.config and self.config.center and self.config.center.key
    _orig_set_ability(self, center, initial, delay_sprites)
    local new = self.config and self.config.center and self.config.center.key
    if self._war_id and not self._war_peer and new ~= old and not initial then
        WAR.DECK_SYNC.on_card_changed(self, "enhancement", new)
    end
end

-- Rank/suit hook: Strength, The Sun, Death and suit cards rewrite the base of
-- a card; a mirrored deck has to carry that too.
local _orig_set_base = Card.set_base
function Card:set_base(card, initial)
    _orig_set_base(self, card, initial)
    if self._war_id and not self._war_peer and not initial and self.base then
        -- The registry key (K_H), which is what G.P_CARDS is indexed by — not
        -- the display rank/suit, which the receiver could not look up.
        local key = self.config and self.config.card_key
        if not key then
            local abbr = ({ Hearts = "H", Diamonds = "D", Clubs = "C", Spades = "S" })[self.base.suit]
            key = tostring(self.base.value) .. "_" .. tostring(abbr or self.base.suit)
        end
        WAR.DECK_SYNC.on_card_changed(self, "base", key)
    end
end

-- Edition hook: set_edition fires for foil/holo/poly/negative changes.
local _orig_set_edition = Card.set_edition
function Card:set_edition(edition, silent, immediate)
    local old = self.edition and self.edition.type
    _orig_set_edition(self, edition, silent, immediate)
    local new = self.edition and self.edition.type
    if self._war_id and not self._war_peer and new ~= old then
        WAR.DECK_SYNC.on_card_changed(self, "edition", new)
    end
end

WAR.log("[WAR] deck_sync loaded")
