-- My Consumable Rings
-- OPie rings that fill themselves from your bags, using the same detection as
-- Fallen's Flyouts: the game's own item class and subclass, so new items from
-- new patches show up without any list of item IDs to keep up to date.
-- Mages also get Portals and Teleports rings, built from the spells they know.
--
-- /mcr          rebuild now and list what each ring holds
--
-- Edit the RINGS table below to choose your rings.

local R = OPie and OPie.CustomRings
if not (R and R.SetExternalRing) then return end

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

-- If your rings appear but stay empty, set this to true: slices then become
-- "/use item:ID" macros, which every OPie version understands.
local USE_MACRO_SLICES = false

-- The building blocks. Item parts: `sub` is the game's Consumable subclass
-- (0 Explosives & Devices, 1 Potion, 2 Elixir, 3 Flasks & Phials, 4 Scroll,
-- 5 Food & Drink, 7 Bandage, 8 Other). `drink` splits Food & Drink in two.
-- `usable` keeps only items with a "Use:" effect (handy for 0 and 8, where
-- the game also files things you can't use).
-- Spell parts (mages): the game's own spell flyouts, one ID per faction.
local PARTS = {
    potions   = { sub = 1 },
    elixirs   = { sub = 2 },
    flasks    = { sub = 3 },
    scrolls   = { sub = 4 },
    food      = { sub = 5, drink = false },
    drink     = { sub = 5, drink = true },
    bandages  = { sub = 7 },
    devices   = { sub = 0, usable = true },
    other     = { sub = 8, usable = true },
    portals   = { flyouts = { Alliance = 248, Horde = 249 } },
    teleports = { flyouts = { Alliance = 250, Horde = 251 } },
}

-- Your rings. Each holds one or more parts, in that order, best items first.
--   hotkey = "ALT-Q"   bind it here (or in OPie's Ring Bindings)
--   max = 8            cap the number of slices (shared out fairly between parts)
--   class = "MAGE"     only for that class
-- Remove a line to drop a ring; the commented ones are optional extras.
local RINGS = {
    { key = "Potions",   name = "Potions",   parts = { "potions" } },
    { key = "Elixirs",   name = "Elixirs",   parts = { "elixirs" } },
    { key = "Flasks",    name = "Flasks",    parts = { "flasks" } },
    { key = "Scrolls",   name = "Scrolls",   parts = { "scrolls" } },
    { key = "Food",      name = "Food",      parts = { "food" } },
    { key = "Drink",     name = "Drink",     parts = { "drink" } },
    { key = "Bandages",  name = "Bandages",  parts = { "bandages" } },
    { key = "Portals",   name = "Portals",   parts = { "portals" },   class = "MAGE" },
    { key = "Teleports", name = "Teleports", parts = { "teleports" }, class = "MAGE" },
    -- { key = "FoodDrink", name = "Food & Drink", parts = { "food", "drink" } },
    -- { key = "Combat",    name = "Combat",       parts = { "potions", "flasks", "elixirs" }, max = 12 },
    -- { key = "Devices",   name = "Devices",      parts = { "devices" } },
    -- { key = "Other",     name = "Other",        parts = { "other" } },
}

---------------------------------------------------------------------------
-- Finding things
---------------------------------------------------------------------------

local CONSUMABLE = 0
local DRINK_SPELL = 430   -- the generic "Drink" spell; drinks share its icon
local PREFIX = "MyConsumables"

local pending = false     -- some item's data wasn't loaded yet
local level = 0           -- the level a level-up reported (UnitLevel can lag behind)
local last = {}           -- what each ring held last time, to skip needless updates
local contents = {}       -- slice labels per ring, for /mcr

-- every different item ID in your bags (reagent bag included)
local function BagItems()
    local seen, out = {}, {}
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local id = C_Container.GetContainerItemID(bag, slot)
            if id and not seen[id] then
                seen[id] = true
                out[#out + 1] = id
            end
        end
    end
    return out
end

-- true = drink, false = food, nil = the game hasn't loaded the spell yet
local function IsDrink(item)
    local _, spell = C_Item.GetItemSpell(item)
    if not spell then return nil end
    local icon, drinkIcon = C_Spell.GetSpellTexture(spell), C_Spell.GetSpellTexture(DRINK_SPELL)
    if not (icon and drinkIcon) then return nil end
    return icon == drinkIcon
end

-- the items of an item part, best first, as slices
local function FindItems(part, bags, myLevel)
    local found = {}
    for _, item in ipairs(bags) do
        local _, _, _, _, _, class, sub = C_Item.GetItemInfoInstant(item)
        local fits = class == CONSUMABLE and sub == part.sub
        if fits and part.drink ~= nil then
            local drink = IsDrink(item)
            if drink == nil then pending = true end
            fits = drink == part.drink
        end
        if fits and part.usable then
            local _, spell = C_Item.GetItemSpell(item)
            fits = spell ~= nil
        end
        if fits then
            local name, _, _, ilvl, needs = C_Item.GetItemInfo(item)
            if not name then pending = true end
            if (needs or 0) <= myLevel then
                found[#found + 1] = { id = item, ilvl = ilvl or 0, label = name or ("item " .. item) }
            end
        end
    end
    table.sort(found, function(a, b)
        if a.ilvl ~= b.ilvl then return a.ilvl > b.ilvl end
        return a.id > b.id
    end)
    for _, f in ipairs(found) do f.kind = "item" end
    return found
end

-- the spells of a spell part this character knows, own faction's first
local function FindSpells(part)
    local out, seen = {}, {}
    if not (GetFlyoutInfo and GetFlyoutSlotInfo) then return out end
    local side = UnitFactionGroup("player")
    local ids = {}
    if part.flyouts[side] then ids[1] = part.flyouts[side] end
    for faction, id in pairs(part.flyouts) do
        if faction ~= side then ids[#ids + 1] = id end
    end
    for _, flyout in ipairs(ids) do
        local ok, _, _, slots = pcall(GetFlyoutInfo, flyout)
        for slot = 1, (ok and type(slots) == "number") and slots or 0 do
            local got, spell, _, known, spellName = pcall(GetFlyoutSlotInfo, flyout, slot)
            if got and type(spell) == "number" and not seen[spell] then
                if not known and IsPlayerSpell then known = IsPlayerSpell(spell) end
                if known then
                    seen[spell] = true
                    out[#out + 1] = { kind = "spell", id = spell, label = spellName or ("spell " .. spell) }
                end
            end
        end
    end
    return out
end

local function Find(part, bags, myLevel)
    if part.flyouts then return FindSpells(part) end
    return FindItems(part, bags, myLevel)
end

-- an OPie slice for a found item or spell; its token stays the same as long as the slice does
local function Slice(ringKey, f)
    local token = "MCR" .. ringKey .. (f.kind == "spell" and "S" or "I") .. f.id
    if USE_MACRO_SLICES then
        local text = f.kind == "spell" and ("/cast " .. f.label) or ("/use item:" .. f.id)
        return { id = text, sliceToken = token }
    end
    return { f.kind, f.id, sliceToken = token }
end

---------------------------------------------------------------------------
-- Building the rings
---------------------------------------------------------------------------

local function MyClass()
    local _, class = UnitClass("player")
    return class
end

local function Rebuild()
    pending = false
    local myClass = MyClass()
    local bags = BagItems()
    local myLevel = math.max(UnitLevel("player") or 0, level)
    for _, ring in ipairs(RINGS) do
        if not ring.class or ring.class == myClass then
            -- what each part has
            local lists, take = {}, {}
            for i, name in ipairs(ring.parts) do
                local part = PARTS[name]
                lists[i], take[i] = part and Find(part, bags, myLevel) or {}, 0
            end
            -- share the room out one at a time, so no part crowds out the next
            local room, gave = ring.max or math.huge, true
            while room > 0 and gave do
                gave = false
                for i, list in ipairs(lists) do
                    if room > 0 and take[i] < #list then
                        take[i], room, gave = take[i] + 1, room - 1, true
                    end
                end
            end
            local desc, sig, labels = { name = ring.name, hotkey = ring.hotkey }, {}, {}
            for i, list in ipairs(lists) do
                for n = 1, take[i] do
                    local f = list[n]
                    desc[#desc + 1] = Slice(ring.key, f)
                    sig[#sig + 1] = f.kind .. f.id
                    labels[#labels + 1] = f.label
                end
            end
            contents[ring.name] = labels
            local key = table.concat(sig, ",")
            if last[ring.key] ~= key then
                last[ring.key] = key
                R:SetExternalRing(PREFIX .. ring.key, desc)
            end
        end
    end
end

---------------------------------------------------------------------------
-- Keeping them current
---------------------------------------------------------------------------

local frame = CreateFrame("Frame")
local queued = false

local function Queue()
    if queued then return end
    queued = true
    C_Timer.After(0.3, function()
        queued = false
        if InCombatLockdown() then
            frame:RegisterEvent("PLAYER_REGEN_ENABLED") -- wait for combat to end
            return
        end
        Rebuild()
        -- only listen for item data while something is still loading
        if pending then
            frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
        else
            frame:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
        end
    end)
end

local function HasSpellRings()
    local myClass = MyClass()
    for _, ring in ipairs(RINGS) do
        if ring.class == nil or ring.class == myClass then
            for _, name in ipairs(ring.parts) do
                if PARTS[name] and PARTS[name].flyouts then return true end
            end
        end
    end
    return false
end

frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("BAG_UPDATE_DELAYED")
frame:RegisterEvent("PLAYER_LEVEL_UP")
frame:RegisterEvent("SPELLS_CHANGED")
frame:SetScript("OnEvent", function(self, event, arg)
    -- a spell learned only matters to a mage's portal/teleport rings
    if event == "SPELLS_CHANGED" and not HasSpellRings() then return end
    if event == "PLAYER_REGEN_ENABLED" then self:UnregisterEvent(event) end
    if event == "PLAYER_LEVEL_UP" and type(arg) == "number" then level = arg end
    Queue()
end)

SLASH_MYCONSUMABLERINGS1 = "/mcr"
SlashCmdList.MYCONSUMABLERINGS = function()
    if InCombatLockdown() then
        print("|cff33ff99My Consumable Rings:|r rings update after combat.")
        return
    end
    wipe(last)  -- push every ring to OPie again
    Rebuild()
    for _, ring in ipairs(RINGS) do
        local labels = contents[ring.name]
        if labels then
            print(("|cff33ff99%s|r (%d): %s"):format(ring.name, #labels,
                #labels > 0 and table.concat(labels, ", ") or "nothing in your bags"))
        end
    end
end
