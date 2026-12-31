--[[
    ==============================================================================
    POLAR HUB | GLOBAL INVENTORY, LOADOUT & EQUIP ENGINE (polar_inventory.lua)
    Standalone, hot-reloadable Update 31 native module exposed globally via:
      - Polar.Inventory   / getgenv().PolarInventory
      - Polar.EquipTool   / getgenv().PolarEquipTool
    Verified live against Blox Fruits Update 31 (PlaceVersion 479):
      - CommF_("getInventory*") returns nil in Update 31; official RAM source is
        ReplicatedStorage.ItemReplicationService (GetItems / ReadItem / ConnectOnKeyChanged)
      - Item metadata resolved via ReplicatedStorage.Economy.ItemId.getDataFromId(id)
      - Loadout remotes from ReplicatedStorage.Controllers.UI.Inventory.RemoteUtil:
        LoadItem, StoreItem, LoadFruit, SwitchFruit, SetFavoriteItem, Builds,
        ConsumablesNetworkRF (UnstoreConsumable), Global.equipTimer/castTimer/busy
      - Buso Haki: CollectionService Tag "Buso", HasBuso / BusoEnabled, CommF_("Buso")
      - Bones: CommF_("Bones", "Check") -> number
    NOTE: Keeps 100% backward compatibility with Polar.EquipTool(spec, opts).
    ==============================================================================
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait(0.1)
    LocalPlayer = Players.LocalPlayer
end

local Polar = getgenv().Polar or {}
getgenv().Polar = Polar

-- Clean hot-reload lifecycle: disconnect previous reactive listeners & preserve flags
local myInvSession = (tonumber(getgenv()._PolarInventorySessionId) or 0) + 1
getgenv()._PolarInventorySessionId = myInvSession

if type(getgenv()._PolarInventoryCleanup) == "function" then
    pcall(getgenv()._PolarInventoryCleanup)
end

local prevInv = type(Polar.Inventory) == "table" and Polar.Inventory or nil
local Inventory = {}

if prevInv and prevInv.AutoBuso ~= nil then
    Inventory.AutoBuso = prevInv.AutoBuso
else
    Inventory.AutoBuso = true
end
Inventory._busoInFlight = false
Inventory._lastBusoTryAt = 0

local function isInvSessionAlive()
    return getgenv()._PolarInventorySessionId == myInvSession
end

-- ==============================================================================
-- VERIFIED UPDATE 31 SEED IDS & ALIASES (even when owned quantity == 0)
-- ==============================================================================
local KNOWN_IDS = {
    ["wooden plank"] = { id = 556, name = "Wooden Plank", type = "Material" },
    ["leviathan heart"] = { id = 570, name = "Leviathan Heart", type = "Material" },
    ["conjured cocoa"] = { id = 599, name = "Conjured Cocoa", type = "Material" },
    -- Material IDs used by Prehistoric. Keep these seeded so zero-count items
    -- still resolve and can report their ItemConfig capacity.
    ["dinosaur bones"] = { id = 585, name = "Dinosaur Bones", type = "Material" },
    ["dragon egg"] = { id = 565, name = "Dragon Egg", type = "Material" },
    ["sanguine art"] = { id = 1108, name = "Sanguine Art", type = "Moveset" },
    ["sweet chalice"] = { id = 1195, name = "Sweet Chalice", type = "Tool" },
    ["god's chalice"] = { id = 1208, name = "God's Chalice", type = "Tool" },
    ["hallow essence"] = { id = 1228, name = "Hallow Essence", type = "Tool" },
    ["skull guitar"] = { id = 1238, name = "Skull Guitar", type = "Moveset" },
}

local ALIASES = {
    ["cocoa"] = "conjured cocoa",
    ["plank"] = "wooden plank",
    ["wood"] = "wooden plank",
    ["god chalice"] = "god's chalice",
    ["soul guitar"] = "skull guitar",
}

local NON_COMBAT_TIPS = {
    ["JobTool"] = true,
    ["Wear"] = true,
}

local NON_COMBAT_NAMES = {
    ["Fishing Rod"] = true,
    ["Awakening"] = true,
    ["Agility"] = true,
}

-- ==============================================================================
-- SAFE LAZY MODULE & REMOTE RESOLVERS
-- ==============================================================================
local _cached: { [string]: any } = {}

local function getCommF()
    if _cached.commF and _cached.commF.Parent then
        return _cached.commF
    end
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    local cf = remotes and remotes:FindFirstChild("CommF_")
    if cf then _cached.commF = cf end
    return cf
end

local function getNet()
    if _cached.net ~= nil then return _cached.net or nil end
    local ok, mod = pcall(function()
        local mods = ReplicatedStorage:FindFirstChild("Modules")
        local n = mods and mods:FindFirstChild("Net")
        return n and require(n) or nil
    end)
    _cached.net = (ok and mod) or false
    return _cached.net or nil
end

local function getGlobalMod()
    if _cached.global ~= nil then return _cached.global or nil end
    local ok, mod = pcall(function()
        local g = ReplicatedStorage:FindFirstChild("Global")
        return g and require(g) or nil
    end)
    _cached.global = (ok and type(mod) == "table" and mod) or false
    return _cached.global or nil
end

local function getIRS()
    if _cached.irs ~= nil then return _cached.irs or nil end
    local ok, mod = pcall(function()
        local s = ReplicatedStorage:FindFirstChild("ItemReplicationService")
        return s and require(s) or nil
    end)
    _cached.irs = (ok and type(mod) == "table" and mod) or false
    return _cached.irs or nil
end

local function getKEYS()
    if _cached.keys ~= nil then return _cached.keys or nil end
    local irs = getIRS()
    if irs and type(irs.KEYS) == "table" then
        _cached.keys = irs.KEYS
        return _cached.keys
    end
    local ok, mod = pcall(function()
        local s = ReplicatedStorage:FindFirstChild("ItemReplicationService")
        local k = s and s:FindFirstChild("KEYS")
        return k and require(k) or nil
    end)
    _cached.keys = (ok and type(mod) == "table" and mod) or false
    return _cached.keys or nil
end

local function getItemIdMod()
    if _cached.itemId ~= nil then return _cached.itemId or nil end
    local ok, mod = pcall(function()
        local eco = ReplicatedStorage:FindFirstChild("Economy")
        local ii = eco and eco:FindFirstChild("ItemId")
        return ii and require(ii) or nil
    end)
    _cached.itemId = (ok and type(mod) == "table" and mod) or false
    return _cached.itemId or nil
end

local function getGeneratedItemConfigs()
    if _cached.itemConfigs ~= nil then return _cached.itemConfigs or nil end
    local ok, configs = pcall(function()
        local itemConfig = ReplicatedStorage:FindFirstChild("ItemConfig")
        local generated = itemConfig and itemConfig:FindFirstChild("Generated")
        local module = generated and generated:FindFirstChild("Configs")
        return module and require(module) or nil
    end)
    _cached.itemConfigs = (ok and type(configs) == "table" and configs) or false
    return _cached.itemConfigs or nil
end

-- ==============================================================================
-- IN-MEMORY INDEX (ItemReplicationService + Economy.ItemId, zero network spam)
-- ==============================================================================
local _idMeta = {}         -- [itemId] = { id, name, type }
local _byId = {}           -- [itemId] = { id, name, type, uids = { [uid]=qty }, totalQty = number }
local _byLower = {}        -- [lowerName] = itemId
local _indexedAt = 0
local _lastRefreshCount = 0
local _subscribers = {}
local _disconnectIRS = nil
local _bonesCache = { val = nil, at = 0 }
local _lastLoadTry = {}
local BONES_TTL = 5.0
local INDEX_TTL = 30.0

local function normalizeName(name)
    local s = string.lower(tostring(name or "")):gsub("^%s+", ""):gsub("%s+$", "")
    return ALIASES[s] or s
end

local function seedKnownIds()
    for lower, info in pairs(KNOWN_IDS) do
        if not _idMeta[info.id] then
            _idMeta[info.id] = { id = info.id, name = info.name, type = info.type }
        end
        if not _byLower[lower] then
            _byLower[lower] = info.id
        end
    end
end
seedKnownIds()

local function resolveMetaFromId(itemId)
    if type(itemId) ~= "number" then return nil end
    local cached = _idMeta[itemId]
    if cached then return cached end

    local itemIdMod = getItemIdMod()
    if not itemIdMod or type(itemIdMod.getDataFromId) ~= "function" then
        return nil
    end

    local ok, res = pcall(itemIdMod.getDataFromId, itemId)
    if not ok or res == nil then return nil end

    local data = res
    if type(res) == "table" and type(res.unwrap) == "function" then
        if type(res.isOk) == "function" then
            local okIs, good = pcall(res.isOk, res)
            if not (okIs and good) then return nil end
        end
        local okU, unwrapped = pcall(res.unwrap, res)
        if not okU or type(unwrapped) ~= "table" then return nil end
        data = unwrapped
    end

    if type(data) ~= "table" then return nil end
    local storageKey = data.StorageKey or data.Name or tostring(itemId)
    local idType = data.Type or data.IdType or "Unknown"
    local meta = { id = itemId, name = tostring(storageKey), type = tostring(idType) }
    _idMeta[itemId] = meta
    local lowerKey = string.lower(meta.name)
    if not _byLower[lowerKey] then
        _byLower[lowerKey] = itemId
    end
    return meta
end

local function upsertIndexEntry(itemId, uid, qty)
    if type(itemId) ~= "number" then return end
    local meta = resolveMetaFromId(itemId)
    local rec = _byId[itemId]
    if not rec then
        rec = {
            id = itemId,
            name = meta and meta.name or tostring(itemId),
            type = meta and meta.type or "Unknown",
            uids = {},
            totalQty = 0,
        }
        _byId[itemId] = rec
    elseif meta then
        rec.name = meta.name
        rec.type = meta.type
    end

    local key = uid or "__BASE__"
    local numQty = math.max(0, tonumber(qty) or 0)
    if numQty > 0 then
        rec.uids[key] = numQty
    else
        rec.uids[key] = nil
    end

    local sum = 0
    for _, q in pairs(rec.uids) do
        sum = sum + q
    end
    rec.totalQty = sum
end

function Inventory.IsReady()
    local irs = getIRS()
    return (irs ~= nil and irs.IsInitialized == true and irs.IS_CLIENT == true)
end

local function attachReactiveListener()
    if _disconnectIRS or not Inventory.IsReady() then return end
    local irs = getIRS()
    local keys = getKEYS()
    if not irs or not keys or not keys.QUANTITY or type(irs.ConnectOnKeyChanged) ~= "function" then
        return
    end
    local ok, disconn = pcall(function()
        return irs:ConnectOnKeyChanged(keys.QUANTITY, function(itemId, networkedUID, newVal, oldVal)
            if not isInvSessionAlive() then return end
            pcall(upsertIndexEntry, itemId, networkedUID, newVal)
            local meta = resolveMetaFromId(itemId)
            local payload = {
                id = itemId,
                name = meta and meta.name or tostring(itemId),
                type = meta and meta.type or "Unknown",
                uid = networkedUID,
                newQty = math.max(0, tonumber(newVal) or 0),
                oldQty = math.max(0, tonumber(oldVal) or 0),
            }
            for cb in pairs(_subscribers) do
                task.spawn(pcall, cb, payload)
            end
        end)
    end)
    if ok and type(disconn) == "function" then
        _disconnectIRS = disconn
    end
end

getgenv()._PolarInventoryCleanup = function()
    if _disconnectIRS then
        local fn = _disconnectIRS
        _disconnectIRS = nil
        pcall(task.spawn, fn)
    end
    table.clear(_subscribers)
end

function Inventory.Refresh(force)
    if not Inventory.IsReady() then return false, 0 end
    local now = os.clock()
    if not force and _indexedAt > 0 and (now - _indexedAt) < INDEX_TTL and _lastRefreshCount > 0 then
        attachReactiveListener()
        return true, _lastRefreshCount
    end

    local irs = getIRS()
    local keys = getKEYS()
    if not irs or not keys or not keys.QUANTITY or type(irs.GetItems) ~= "function" then
        return false, 0
    end

    local ok, items = pcall(function() return irs:GetItems(keys.QUANTITY) end)
    if not ok or type(items) ~= "table" then
        return false, 0
    end

    table.clear(_byId)
    seedKnownIds()
    local count = 0
    for _, entry in ipairs(items) do
        if type(entry) == "table" and type(entry.ItemId) == "number" then
            local q = tonumber(entry.Value) or 0
            if q > 0 then
                upsertIndexEntry(entry.ItemId, entry.NetworkedUID, q)
                count = count + 1
            end
        end
    end

    _indexedAt = now
    _lastRefreshCount = count
    attachReactiveListener()
    return true, count
end

function Inventory.OnItemChanged(callback)
    if type(callback) ~= "function" then
        return function() end
    end
    attachReactiveListener()
    _subscribers[callback] = true
    return function()
        _subscribers[callback] = nil
    end
end

local function ensureIndexed()
    if _indexedAt == 0 then
        Inventory.Refresh(true)
    elseif not _disconnectIRS and Inventory.IsReady() then
        attachReactiveListener()
    end
end

local function safeReadKey(itemId, keyConst, uid)
    local irs = getIRS()
    if not irs or not Inventory.IsReady() or keyConst == nil or type(itemId) ~= "number" then
        return nil
    end
    local ok, val = pcall(function()
        return irs:ReadItem(keyConst, itemId, uid)
    end)
    if ok then return val end
    return nil
end

-- Resolves name, alias, or numeric itemId into { id, name, type, uids, totalQty }
function Inventory.ResolveItem(nameOrId)
    if nameOrId == nil then return nil end
    ensureIndexed()

    if type(nameOrId) == "number" then
        local rec = _byId[nameOrId]
        if rec then return rec end
        local meta = resolveMetaFromId(nameOrId)
        if meta then
            return { id = meta.id, name = meta.name, type = meta.type, uids = {}, totalQty = 0 }
        end
        return nil
    end

    local norm = normalizeName(nameOrId)
    if norm == "" then return nil end

    local id = _byLower[norm]
    if id then
        local rec = _byId[id]
        if rec then return rec end
        local meta = _idMeta[id] or resolveMetaFromId(id)
        if meta then
            return { id = meta.id, name = meta.name, type = meta.type, uids = {}, totalQty = 0 }
        end
    end

    -- Fallback: try exact match on current records (handles newly dropped items)
    for itemId, rec in pairs(_byId) do
        if string.lower(rec.name) == norm then
            _byLower[norm] = itemId
            return rec
        end
    end

    -- Last fallback: try known seed directly
    local seed = KNOWN_IDS[norm]
    if seed then
        return { id = seed.id, name = seed.name, type = seed.type, uids = {}, totalQty = 0 }
    end
    return nil
end

-- Returns the game's configured stack capacity for an item. ItemConfig is
-- metadata only; the owned quantity still comes from ItemReplicationService.
function Inventory.GetMaxStack(nameOrId)
    local rec = Inventory.ResolveItem(nameOrId)
    if not rec or type(rec.id) ~= "number" then return nil end
    local configs = getGeneratedItemConfigs()
    local item = configs and (configs[rec.id] or configs[tostring(rec.id)])
    local inventoryConfig = item and type(item.Inventory) == "table" and item.Inventory or nil
    local maxStack = inventoryConfig and tonumber(inventoryConfig.MaxStack)
    if not maxStack or maxStack < 1 then return nil end
    return math.floor(maxStack)
end

-- ==============================================================================
-- LIVE READERS: TOOLS, COUNTS, MASTERY, COMBAT DATA, BONES, CURRENCIES
-- ==============================================================================
function Inventory.IsInHands(nameOrId)
    local wanted = type(nameOrId) == "string" and normalizeName(nameOrId) or nil
    local rec = (not wanted and type(nameOrId) == "number") and Inventory.ResolveItem(nameOrId) or nil
    local matchLower = wanted or (rec and string.lower(rec.name))
    if not matchLower or matchLower == "" then return nil, nil end

    local char = LocalPlayer.Character
    if char then
        for _, ch in ipairs(char:GetChildren()) do
            if ch:IsA("Tool") then
                local nl = string.lower(ch.Name)
                local wl = string.lower(tostring(ch:GetAttribute("WeaponName") or ""))
                if nl == matchLower or normalizeName(ch.Name) == matchLower or (wl ~= "" and wl == matchLower) then
                    return ch, "Character"
                end
            end
        end
    end
    local bp = LocalPlayer:FindFirstChild("Backpack")
    if bp then
        for _, ch in ipairs(bp:GetChildren()) do
            if ch:IsA("Tool") then
                local nl = string.lower(ch.Name)
                local wl = string.lower(tostring(ch:GetAttribute("WeaponName") or ""))
                if nl == matchLower or normalizeName(ch.Name) == matchLower or (wl ~= "" and wl == matchLower) then
                    return ch, "Backpack"
                end
            end
        end
    end
    return nil, nil
end

function Inventory.GetBones(forceRefresh)
    local now = os.clock()
    if not forceRefresh and _bonesCache.val ~= nil and (now - _bonesCache.at) < BONES_TTL then
        return _bonesCache.val
    end
    local comm = getCommF()
    if not comm then return _bonesCache.val or 0 end
    local ok, res = pcall(function() return comm:InvokeServer("Bones", "Check") end)
    if ok then
        local n = nil
        if type(res) == "number" then
            n = math.max(0, math.floor(res))
        elseif type(res) == "table" then
            n = tonumber(res.Bones or res.Count or res[1])
            if n then n = math.max(0, math.floor(n)) end
        end
        if n ~= nil then
            _bonesCache.val = n
            _bonesCache.at = now
            return n
        end
    end
    return _bonesCache.val or 0
end

function Inventory.GetCount(nameOrId)
    if type(nameOrId) == "string" and normalizeName(nameOrId) == "bones" then
        return Inventory.GetBones(false)
    end
    ensureIndexed()
    local rec = Inventory.ResolveItem(nameOrId)
    local keys = getKEYS()
    if rec and keys and keys.QUANTITY and Inventory.IsReady() then
        -- Prefer live ReadItem when base item (no unique UIDs); sum UIDs otherwise
        local hasUid = false
        for k in pairs(rec.uids or {}) do
            if k ~= "__BASE__" then
                hasUid = true
                break
            end
        end
        if not hasUid then
            local q = safeReadKey(rec.id, keys.QUANTITY, nil)
            if q ~= nil then
                return math.max(0, math.floor(tonumber(q) or 0))
            end
        else
            local sum = 0
            for k, v in pairs(rec.uids) do
                if k == "__BASE__" then
                    sum = sum + (tonumber(v) or 0)
                else
                    local q = safeReadKey(rec.id, keys.QUANTITY, k)
                    sum = sum + math.max(0, tonumber(q ~= nil and q or v) or 0)
                end
            end
            return math.floor(sum)
        end
    end
    if rec and rec.totalQty then
        return math.floor(rec.totalQty)
    end
    -- Check Character / Backpack tool fallback
    local tool = Inventory.IsInHands(nameOrId)
    return tool and 1 or 0
end

function Inventory.HasItem(nameOrId, minQty)
    minQty = tonumber(minQty) or 1
    if minQty <= 1 and Inventory.IsInHands(nameOrId) then
        return true
    end
    return Inventory.GetCount(nameOrId) >= minQty
end

function Inventory.GetItemInfo(nameOrId)
    local rec = Inventory.ResolveItem(nameOrId)
    if not rec then return nil end
    local keys = getKEYS()
    local selectedUid = nil
    local uidList = {}
    local anyEquipped = false
    local anyFav = false
    local bestMastery = nil
    if rec.uids then
        for k in pairs(rec.uids) do
            local realUid = (k ~= "__BASE__") and k or nil
            if realUid then table.insert(uidList, realUid) end
            if selectedUid == nil and realUid then selectedUid = realUid end
            if keys then
                if safeReadKey(rec.id, keys.IS_EQUIPPED, realUid) == true then
                    anyEquipped = true
                    if realUid then selectedUid = realUid end
                end
                if safeReadKey(rec.id, keys.IS_FAVORITED, realUid) == true then
                    anyFav = true
                end
                if bestMastery == nil then
                    bestMastery = safeReadKey(rec.id, keys.MASTERY, realUid)
                end
            end
        end
    end
    local qty = Inventory.GetCount(rec.id)
    local isOwned = keys and safeReadKey(rec.id, keys.IS_OWNED, selectedUid) or (qty > 0)
    local combatData = keys and safeReadKey(rec.id, keys.COMBAT_DATA, selectedUid) or nil
    local tool, where = Inventory.IsInHands(rec.name)
    return {
        id = rec.id,
        name = rec.name,
        type = rec.type,
        qty = qty,
        uid = selectedUid,
        uids = uidList,
        mastery = tonumber(bestMastery) or (tool and (tool:GetAttribute("Mastery") or (tool:FindFirstChild("Level") and tool.Level.Value))) or nil,
        isOwned = isOwned == true or qty > 0,
        isEquipped = anyEquipped or where == "Character",
        isFavorited = anyFav,
        combatData = combatData,
        inHands = tool ~= nil,
        handsWhere = where,
    }
end

function Inventory.GetMastery(nameOrId)
    local info = Inventory.GetItemInfo(nameOrId)
    if info and info.mastery ~= nil then return info.mastery end
    local tool = Inventory.IsInHands(nameOrId)
    if tool then
        local m = tool:GetAttribute("Mastery")
        if m ~= nil then return tonumber(m) end
        local lvl = tool:FindFirstChild("Level")
        if lvl and lvl:IsA("ValueBase") then return tonumber(lvl.Value) end
    end
    return nil
end

function Inventory.GetCombatData(nameOrId)
    local info = Inventory.GetItemInfo(nameOrId)
    return info and info.combatData or nil
end

function Inventory.GetAll(filterType)
    ensureIndexed()
    local keys = getKEYS()
    local wantLower = filterType and string.lower(tostring(filterType)) or nil
    local out = {}
    for _, rec in pairs(_byId) do
        if rec.totalQty > 0 then
            if not wantLower or string.lower(rec.type) == wantLower then
                local selectedUid = nil
                local anyEquipped = false
                local anyFav = false
                local bestMastery = nil
                for k in pairs(rec.uids) do
                    local realUid = (k ~= "__BASE__") and k or nil
                    if selectedUid == nil and realUid then selectedUid = realUid end
                    if keys then
                        if safeReadKey(rec.id, keys.IS_EQUIPPED, realUid) == true then
                            anyEquipped = true
                            if realUid then selectedUid = realUid end
                        end
                        if safeReadKey(rec.id, keys.IS_FAVORITED, realUid) == true then
                            anyFav = true
                        end
                        if bestMastery == nil then
                            bestMastery = safeReadKey(rec.id, keys.MASTERY, realUid)
                        end
                    end
                end
                table.insert(out, {
                    id = rec.id,
                    name = rec.name,
                    type = rec.type,
                    qty = rec.totalQty,
                    uid = selectedUid,
                    mastery = tonumber(bestMastery),
                    isEquipped = anyEquipped,
                    isFavorited = anyFav,
                })
            end
        end
    end
    table.sort(out, function(a, b)
        if a.type ~= b.type then return a.type < b.type end
        return a.name < b.name
    end)
    return out
end

function Inventory.GetMaterials() return Inventory.GetAll("Material") end
function Inventory.GetAccessories() return Inventory.GetAll("Accessory") end
function Inventory.GetConsumables()
    local all = Inventory.GetAll(nil)
    local out = {}
    for _, item in ipairs(all) do
        if item.type == "Consumable" or item.type == "Potion" then
            table.insert(out, item)
        end
    end
    return out
end
function Inventory.GetWeapons() return Inventory.GetAll("Moveset") end
function Inventory.GetFruits()
    local all = Inventory.GetAll(nil)
    local fruits = {}
    for _, item in ipairs(all) do
        if item.type == "PhysicalMoveset" or (item.type == "Tool" and string.find(item.name, "Fruit", 1, true)) then
            table.insert(fruits, item)
        end
    end
    return fruits
end

function Inventory.GetEquippedItems()
    local char = LocalPlayer.Character
    local curTool = char and char:FindFirstChildOfClass("Tool") or nil
    local list = {}
    ensureIndexed()
    local keys = getKEYS()
    if keys and keys.IS_EQUIPPED then
        for _, rec in pairs(_byId) do
            if rec.totalQty > 0 then
                for k in pairs(rec.uids) do
                    local realUid = (k ~= "__BASE__") and k or nil
                    if safeReadKey(rec.id, keys.IS_EQUIPPED, realUid) == true then
                        table.insert(list, { id = rec.id, name = rec.name, type = rec.type, uid = realUid })
                    end
                end
            end
        end
    end
    return {
        activeTool = curTool,
        activeToolName = curTool and curTool.Name or nil,
        equipped = list,
    }
end

function Inventory.GetCurrencies()
    local d = LocalPlayer:FindFirstChild("Data")
    return {
        Beli = d and d:FindFirstChild("Beli") and tonumber(d.Beli.Value) or 0,
        Fragments = d and d:FindFirstChild("Fragments") and tonumber(d.Fragments.Value) or 0,
        Level = d and d:FindFirstChild("Level") and tonumber(d.Level.Value) or 0,
        DevilFruit = d and d:FindFirstChild("DevilFruit") and tostring(d.DevilFruit.Value) or "",
        Bones = Inventory.GetBones(false),
    }
end

-- ==============================================================================
-- OFFICIAL UPDATE 31 LOADOUT ACTIONS (matching Controllers.UI.Inventory.RemoteUtil)
-- ==============================================================================
function Inventory.IsBusyForLoadout()
    local g = getGlobalMod()
    local char = LocalPlayer.Character
    local busy = char and char:FindFirstChild("Busy")
    if (busy and busy:IsA("BoolValue") and busy.Value == true) or (g and g.busy == true) then
        return true
    end
    if g then
        local now = tick()
        if (now - (tonumber(g.castTimer) or 0)) < 1.5 then return true end
        if (now - (tonumber(g.equipTimer) or 0)) < 0.1 then return true end
    end
    return false
end

function Inventory.WaitForLoadoutReady(timeout)
    timeout = tonumber(timeout) or 2.5
    local t0 = os.clock()
    while Inventory.IsBusyForLoadout() do
        if (os.clock() - t0) >= timeout then
            return false
        end
        task.wait(0.05)
    end
    return true
end

local function invokeLoadoutChange(...)
    local comm = getCommF()
    if not comm then return false, "no_commf" end
    local g = getGlobalMod()
    if g then g.equipTimer = math.huge end
    local args = { ... }
    local ok, res = pcall(function()
        return comm:InvokeServer(table.unpack(args))
    end)
    if g then g.equipTimer = tick() end
    return ok, res
end

function Inventory.LoadItem(nameOrId, opts)
    opts = type(opts) == "table" and opts or {}
    local info = Inventory.GetItemInfo(nameOrId)
    local targetKey = (info and (info.uid or info.name)) or (type(nameOrId) == "string" and nameOrId or nil)
    if not targetKey then return false, "unknown_item" end

    if opts.skipIfInHands ~= false then
        local inHand = Inventory.IsInHands(info and info.name or targetKey)
        if inHand then return true, inHand end
    end

    local cooldown = tonumber(opts.cooldown) or 1.5
    local now = os.clock()
    if not opts.force and _lastLoadTry[targetKey] and (now - _lastLoadTry[targetKey]) < cooldown then
        return false, "cooldown"
    end
    _lastLoadTry[targetKey] = now

    if not opts.ignoreBusy then
        Inventory.WaitForLoadoutReady(opts.busyTimeout or 2.0)
    end

    local extra = nil
    if info and info.type == "Fish" then
        extra = { "Fish" }
    elseif info and info.type == "Bait" then
        extra = { "Usables" }
    end

    local ok, res
    if extra ~= nil then
        ok, res = invokeLoadoutChange("LoadItem", targetKey, extra)
    else
        ok, res = invokeLoadoutChange("LoadItem", targetKey)
    end
    if not ok then return false, res end

    local waitMax = tonumber(opts.waitTimeout) or 1.5
    local t0 = os.clock()
    local wantedName = info and info.name or targetKey
    while (os.clock() - t0) < waitMax do
        if opts.isAliveFn and not opts.isAliveFn() then break end
        local tool = Inventory.IsInHands(wantedName)
        if tool then return true, tool end
        task.wait(0.05)
    end
    return ok, res
end

function Inventory.StoreItem(nameOrId, opts)
    opts = type(opts) == "table" and opts or {}
    local info = Inventory.GetItemInfo(nameOrId)
    local targetKey = (info and (info.uid or info.name)) or (type(nameOrId) == "string" and nameOrId or nil)
    if not targetKey then return false, "unknown_item" end
    if not opts.ignoreBusy then
        Inventory.WaitForLoadoutReady(opts.busyTimeout or 2.0)
    end
    return invokeLoadoutChange("StoreItem", targetKey)
end

function Inventory.LoadFruit(storageKey, opts)
    opts = type(opts) == "table" and opts or {}
    if type(storageKey) ~= "string" or storageKey == "" then return false, "invalid_fruit" end
    if not opts.ignoreBusy then
        Inventory.WaitForLoadoutReady(opts.busyTimeout or 2.0)
    end
    return invokeLoadoutChange("LoadFruit", storageKey)
end

function Inventory.SwitchFruit(fruitName)
    if type(fruitName) ~= "string" or fruitName == "" then return false, "invalid_fruit" end
    local comm = getCommF()
    if not comm then return false, "no_commf" end
    local clean = fruitName:gsub("Permanent ", "")
    local g = getGlobalMod()
    if g then g.fruitSwapTimeLockout = tick() + 5 end
    local ok, res = pcall(function() return comm:InvokeServer("SwitchFruit", clean) end)
    if g then g.fruitSwapTimeLockout = tick() + 1 end
    return ok, res
end

function Inventory.UnstoreConsumable(storageKey)
    local net = getNet()
    if not net then return false, "no_net" end
    local rf = net:RemoteFunction("ConsumablesNetworkRF")
    if not rf then return false, "no_remote" end
    local ok, res = pcall(function()
        return rf:InvokeServer({ Context = "UnstoreConsumable", StorageName = storageKey })
    end)
    return ok, res
end

function Inventory.SetFavorite(nameOrId, favState, opts)
    opts = type(opts) == "table" and opts or {}
    if type(favState) ~= "boolean" then return false, "invalid_bool" end
    local info = Inventory.GetItemInfo(nameOrId)
    if not info then return false, "unknown_item" end
    local comm = getCommF()
    if not comm then return false, "no_commf" end
    local targetUid = (opts.uid ~= nil) and opts.uid or info.uid
    local ok, res = pcall(function()
        return comm:InvokeServer("SetFavoriteItem", info.id, targetUid, favState)
    end)
    return ok, res
end

function Inventory.LoadBuild(slot)
    if type(slot) ~= "number" or slot % 1 ~= 0 or slot < 1 or slot > 4 then
        return false, "invalid_slot"
    end
    Inventory.WaitForLoadoutReady(2.0)
    return invokeLoadoutChange("Builds", "Load", slot)
end

-- ==============================================================================
-- BACKWARD-COMPATIBLE Polar.EquipTool(spec, opts) + COMBAT TOOL HELPERS
-- ==============================================================================
function Inventory.GetToolCategory(tool)
    if not tool or not tool:IsA("Tool") then return "None" end
    if NON_COMBAT_TIPS[tool.ToolTip] or NON_COMBAT_NAMES[tool.Name] then
        return "Utility"
    end
    local tip = tool.ToolTip
    local wType = tool:GetAttribute("WeaponType")
    if tip == "Blox Fruit" or wType == "Demon Fruit" then return "Blox Fruit" end
    if tip == "Melee" or wType == "Melee" or tool:FindFirstChild("Combat") then return "Melee" end
    if tip == "Sword" or wType == "Sword" then return "Sword" end
    if tip == "Gun" or wType == "Gun" then return "Gun" end
    if tip == "" then return "Utility" end
    return tip
end

function Inventory.GetCombatTools()
    local res = {}
    for _, cont in ipairs({ LocalPlayer.Character, LocalPlayer:FindFirstChild("Backpack") }) do
        if cont then
            for _, ch in ipairs(cont:GetChildren()) do
                if ch:IsA("Tool") then
                    local cat = Inventory.GetToolCategory(ch)
                    if cat == "Melee" or cat == "Sword" or cat == "Blox Fruit" or cat == "Gun" then
                        table.insert(res, ch)
                    end
                end
            end
        end
    end
    return res
end

function Inventory.EquipTool(spec, opts)
    opts = type(opts) == "table" and opts or {}
    local char = LocalPlayer.Character
    if not char then return nil end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then return nil end
    local backpack = LocalPlayer:FindFirstChild("Backpack")

    local function isExcluded(tool)
        return opts.exclude and opts.exclude[tool.Name] == true
    end

    local function matches(tool)
        if not tool or not tool:IsA("Tool") or isExcluded(tool) then return false end
        if opts.forceTool then return tool == opts.forceTool end
        if opts.allowAny then return true end
        local st = type(spec)
        if st == "function" then
            local ok, res = pcall(spec, tool)
            return ok and res == true
        elseif st == "userdata" or st == "Instance" then
            return tool == spec
        elseif st == "table" then
            if spec.allowAny then return true end
            if spec.checkCombatChild and tool:FindFirstChild("Combat") then return true end
            if spec.types then
                for _, tt in ipairs(spec.types) do
                    if tool.ToolTip == tt or tool:GetAttribute("WeaponType") == tt then
                        return true
                    end
                end
            end
            return false
        elseif st == "string" then
            if opts.exactName then
                return tool.Name == spec
            end
            if spec == "Any" then return true end
            if spec == "Blox Fruit" then
                return tool.ToolTip == "Blox Fruit"
            end
            if tool.ToolTip == spec then return true end
            if opts.matchWeaponTypeAttr and (tool.Name == spec or tool:GetAttribute("WeaponType") == spec) then
                return true
            end
            return false
        end
        return false
    end

    local function doEquip(tool)
        if not tool then return nil end
        if tool.Parent ~= char then
            pcall(function() hum:EquipTool(tool) end)
            if opts.waitTimeout and opts.waitTimeout > 0 then
                local t0 = os.clock()
                while tool.Parent ~= char and (os.clock() - t0) < opts.waitTimeout do
                    if opts.isAliveFn and not opts.isAliveFn() then break end
                    task.wait(0.05)
                end
            elseif opts.waitSec and opts.waitSec > 0 then
                task.wait(opts.waitSec)
            end
        end
        return tool
    end

    local current = char:FindFirstChildOfClass("Tool")
    if opts.skipIfAnyEquipped and current then
        return current
    end

    if opts.forceTool and opts.forceTool:IsA("Tool") then
        return doEquip(opts.forceTool)
    end

    if current then
        if matches(current) then
            return current
        elseif opts.unequipDifferent then
            pcall(function() hum:UnequipTools() end)
        end
    end

    if backpack then
        for _, tool in ipairs(backpack:GetChildren()) do
            if matches(tool) then
                return doEquip(tool)
            end
        end
        if opts.fallbacks then
            for _, fbType in ipairs(opts.fallbacks) do
                for _, tool in ipairs(backpack:GetChildren()) do
                    if tool:IsA("Tool") and not isExcluded(tool) and tool.ToolTip == fbType then
                        return doEquip(tool)
                    end
                end
            end
        end
        if opts.allowAnyFallback then
            for _, tool in ipairs(backpack:GetChildren()) do
                if tool:IsA("Tool") and not isExcluded(tool) then
                    return doEquip(tool)
                end
            end
        end
    end

    if opts.returnCurrentIfMissing then
        return current
    end
    return nil
end

function Inventory.EquipBestCombatTool(preferredOrder, opts)
    opts = type(opts) == "table" and opts or {}
    local order = type(preferredOrder) == "table" and preferredOrder or { "Melee", "Sword", "Blox Fruit", "Gun" }
    local exclude = {}
    for k, v in pairs(NON_COMBAT_NAMES) do exclude[k] = v end
    if type(opts.exclude) == "table" then
        for k, v in pairs(opts.exclude) do exclude[k] = v end
    end
    local equipOpts = {
        exclude = exclude,
        waitSec = opts.waitSec or 0,
        waitTimeout = opts.waitTimeout,
        unequipDifferent = opts.unequipDifferent,
    }
    for _, cat in ipairs(order) do
        local tool = Inventory.EquipTool(cat, equipOpts)
        if tool then return tool end
    end
    return nil
end

function Inventory.LoadAndEquip(nameOrId, opts)
    opts = type(opts) == "table" and opts or {}
    local info = Inventory.GetItemInfo(nameOrId)
    local targetName = (info and info.name) or (type(nameOrId) == "string" and nameOrId or nil)
    if not targetName then return nil end

    -- 1. Already in Character or Backpack
    local existing = Inventory.IsInHands(targetName)
    if existing then
        return Inventory.EquipTool(existing, {
            forceTool = existing,
            waitSec = opts.waitSec or 0,
            waitTimeout = opts.waitTimeout,
            isAliveFn = opts.isAliveFn,
        })
    end

    -- 2. Pull from Update 31 inventory if owned
    if info and info.isOwned then
        local ok, tool = Inventory.LoadItem(info.id, {
            cooldown = opts.cooldown or 2.0,
            waitTimeout = opts.loadWaitTimeout or 1.5,
            ignoreBusy = opts.ignoreBusy,
            force = opts.force,
            isAliveFn = opts.isAliveFn,
        })
        if ok and typeof(tool) == "Instance" and tool:IsA("Tool") then
            return Inventory.EquipTool(tool, {
                forceTool = tool,
                waitSec = opts.waitSec or 0,
                waitTimeout = opts.waitTimeout,
                isAliveFn = opts.isAliveFn,
            })
        end
    end
    return nil
end

-- ==============================================================================
-- CENTRALIZED BUSO HAKI / AURA HELPERS
-- ==============================================================================
function Inventory.OwnsBuso(char)
    char = char or LocalPlayer.Character
    if not char or not char.Parent then return false end
    local ok, owns = pcall(CollectionService.HasTag, CollectionService, char, "Buso")
    return ok and owns == true
end

function Inventory.IsBusoActive(char)
    char = char or LocalPlayer.Character
    if not char or not char.Parent then return false end
    return char:FindFirstChild("HasBuso") ~= nil or char:GetAttribute("BusoEnabled") == true
end

function Inventory.EnsureBuso(char, opts)
    opts = type(opts) == "table" and opts or {}
    if Inventory.AutoBuso == false and not opts.force then return false end
    local env = (type(getgenv) == "function" and getgenv()) or _G
    if env and env.PolarAutoBusoEnabled == false and not opts.force then return false end

    char = char or LocalPlayer.Character
    if not char or not char.Parent then return false end
    if Inventory.IsBusoActive(char) then return true end

    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then return false end

    local busy = char:FindFirstChild("Busy")
    if busy and busy:IsA("ValueBase") and busy.Value == true and not opts.ignoreBusy then
        return false
    end

    if not Inventory.OwnsBuso(char) then return false end

    local now = os.clock()
    if Inventory._busoInFlight or (now - (Inventory._lastBusoTryAt or 0)) < (tonumber(opts.debounce) or 1.5) then
        return false
    end

    local comm = getCommF()
    if not comm then return false end

    Inventory._busoInFlight = true
    Inventory._lastBusoTryAt = now
    task.spawn(function()
        pcall(function()
            if char.Parent and not Inventory.IsBusoActive(char) then
                comm:InvokeServer("Buso")
            end
        end)
        Inventory._busoInFlight = false
    end)
    return true
end

-- Initial lazy index warm-up (non-blocking if ItemReplicationService is still booting)
if Inventory.IsReady() then
    pcall(Inventory.Refresh, true)
else
    task.spawn(function()
        local t0 = os.clock()
        while isInvSessionAlive() and not Inventory.IsReady() and (os.clock() - t0) < 15 do
            task.wait(0.25)
        end
        if isInvSessionAlive() and Inventory.IsReady() then
            pcall(Inventory.Refresh, true)
        end
    end)
end

-- ==============================================================================
-- GLOBAL EXPORTS (100% backward compatible with Polar.EquipTool)
-- ==============================================================================
Inventory._Loaded = true
Inventory._SessionId = myInvSession

Polar.Inventory = Inventory
Polar.EquipTool = Inventory.EquipTool
getgenv().PolarInventory = Inventory
getgenv().PolarEquipTool = Inventory.EquipTool

return Inventory
