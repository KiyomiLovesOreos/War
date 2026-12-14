-- objects/missing.lua
-- Placeholder joker shown on the end screen when a card key isn't found
-- on this client (mismatched mod lists).
SMODS.Joker({
    key          = "missing",
    no_collection = true,
    in_pool      = function() return false end,
})
