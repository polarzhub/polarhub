--[[
    ==============================================================================
    POLAR HUB | GLOBAL TREE & DESTRUCTIBLE AUTO-FARM ENGINE (polar_tree_farm.lua)
    Reusable preset-driven module exposed globally via:
      - getgenv().PolarTreeFarm
      - getgenv().Polar.TreeFarm
    Verified read-only against Blox Fruits Update 31 (PlaceVersion 478) script index:
      - ReplicatedStorage.Definitions.Destructible
      - ReplicatedStorage.Controllers.DestructibleController
      - ReplicatedStorage.ItemReplicationService (KEYS.QUANTITY)
      - IdMap.GeneratedSource: Wooden Plank = 556 (MaxStack = 99), Skull Guitar = 1238 / 174
      - Skull Guitar TAP: ReplicatedStorage.Events.ShootSoulGuitar (ExplosionRadius = 45, Range = 400)
      - Inventory.RemoteUtil: CommF_("LoadItem", "Skull Guitar")
      - Shipwright Progress: Subclasses.Progress.resolve (WoodPlankBreakChance/Count)
    Built without live runtime testing; all calls are pcall-guarded and nil-safe.
    ==============================================================================
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local VirtualUser = game:GetService("VirtualUser")
local VirtualInputManager = game:GetService("VirtualInputManager")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait(0.1)
    LocalPlayer = Players.LocalPlayer
end

-- Session guard so re-executing stops previous loops cleanly
local mySession = (tonumber(getgenv()._PolarTreeFarmSession) or 0) + 1
getgenv()._PolarTreeFarmSession = mySession

if type(getgenv()._PolarTreeFarmCleanup) == "function" then
    pcall(getgenv()._PolarTreeFarmCleanup)
end

local Polar = getgenv().Polar or {}
getgenv().Polar = Polar

local TreeFarm = {}
Polar.TreeFarm = TreeFarm
getgenv().PolarTreeFarm = TreeFarm

-- ==============================================================================
-- VERIFIED UPDATE 31 CONSTANTS & ITEM IDS
-- ==============================================================================
local WOODEN_PLANK_ID = 556      -- IdMap.GeneratedSource & ItemConfig.Generated.Configs (MaxStack 99)
local SKULL_GUITAR_MOVESET_ID = 1238 -- IdMap.GeneratedSource ("Skull Guitar", Type = Moveset)
local SKULL_GUITAR_ITEM_ID = 174     -- Economy.ItemId.RawSource ("Skull Guitar", Type = NonFruitItem)
local SKULL_GUITAR_RADIUS = 45       -- TAP.Shared Hitbox.ExplosionRadius
local SKULL_GUITAR_RANGE = 320       -- Safe margin inside WeaponData.SkullGuitar.Range (400)
local SKULL_GUITAR_CD = 1.05         -- TAP.Shared Cooldown = 1.0 (WeaponData = 1.5)

-- Exact user weapon skill rules when Skull Guitar is NOT available:
--   Melee (Fighting Style): exclude Z (allow X, C + M1)
--   Blox Fruit: exclude Z, V, F (allow X, C + M1)
--   Sword / Gun: allow Z, X + M1
local ALLOWED_SKILLS_BY_TYPE = {
    ["Melee"] = { "X", "C" },
    ["Blox Fruit"] = { "X", "C" },
    ["Sword"] = { "Z", "X" },
    ["Gun"] = { "Z", "X" },
}

local FALLBACK_WEAPON_ORDER = { "Melee", "Sword", "Blox Fruit", "Gun" }

-- ==============================================================================
-- GLOBAL REUSABLE PRESETS (Extend via TreeFarm.RegisterPreset)
-- ==============================================================================
local Presets = {
    WoodenPlank = {
        Label = "Wooden Plank (Arboles, max 99)",
        TargetMaterialId = WOODEN_PLANK_ID,
        TargetMaterialName = "Wooden Plank",
        DefaultCap = 99,
        Names = { Tree = true },
        Kinds = { Wood = true, Foliage = true, Timber = true },
        Tags = { "Destructible", "Tree" },
        ExcludeAttributes = { { Name = "TreeType", Value = "Cactus" } },
        NamePatterns = { "tree" },
        RequireNameOrPattern = true,
        MaxRange = 2200,
        ClusterRadius = SKULL_GUITAR_RADIUS - 3,
        RequiresShipwrightNote = true,
        StopAtCap = true,
    },
    TreesAndCacti = {
        Label = "Todos los Arboles y Cactus",
        TargetMaterialId = nil,
        TargetMaterialName = nil,
        DefaultCap = 0,
        Names = { Tree = true, Cactus = true },
        Kinds = { Wood = true, Foliage = true, Timber = true, Cactus = true },
        Tags = { "Destructible", "Tree", "Cactus" },
        ExcludeAttributes = {},
        NamePatterns = { "tree", "cactus" },
        MaxRange = 2200,
        ClusterRadius = SKULL_GUITAR_RADIUS - 3,
        StopAtCap = false,
    },
    Cactus = {
        Label = "Cactus",
        TargetMaterialId = nil,
        TargetMaterialName = nil,
        DefaultCap = 0,
        Names = { Cactus = true },
        Kinds = { Cactus = true },
        Tags = { "Destructible", "Cactus" },
        IncludeAttributes = { { Name = "TreeType", Value = "Cactus" } },
        ExcludeAttributes = {},
        NamePatterns = { "cactus" },
        MaxRange = 2200,
        ClusterRadius = 35,
        StopAtCap = false,
    },
    CratesAndPottery = {
        Label = "Cajas, Barriles y Vasijas",
        TargetMaterialId = nil,
        TargetMaterialName = nil,
        DefaultCap = 0,
        Names = {},
        Kinds = { Crate = true, Pottery = true, Glass = true },
        Tags = { "Destructible" },
        ExcludeAttributes = {},
        NamePatterns = { "crate", "barrel", "pottery", "vase", "box" },
        MaxRange = 1800,
        ClusterRadius = 35,
        StopAtCap = false,
    },
    AllDestructibles = {
        Label = "Todos los Destructibles",
        TargetMaterialId = nil,
        TargetMaterialName = nil,
        DefaultCap = 0,
        Names = {},
        Kinds = nil, -- accept any kind
        Tags = { "Destructible", "Tree", "Cactus", "BridgePiece" },
        ExcludeAttributes = {},
        NamePatterns = {},
        MaxRange = 2200,
        ClusterRadius = 40,
        StopAtCap = false,
    },
}

local PRESET_LABELS = {}
local LABEL_TO_PRESET = {}
local function rebuildPresetLists()
    table.clear(PRESET_LABELS)
    table.clear(LABEL_TO_PRESET)
    local order = { "WoodenPlank", "TreesAndCacti", "Cactus", "CratesAndPottery", "AllDestructibles" }
    local seen = {}
    for _, key in ipairs(order) do
        local p = Presets[key]
        if p then
            local lbl = p.Label or key
            table.insert(PRESET_LABELS, lbl)
            LABEL_TO_PRESET[lbl] = key
            seen[key] = true
        end
    end
    local extras = {}
    for key in pairs(Presets) do
        if not seen[key] then table.insert(extras, key) end
    end
    table.sort(extras)
    for _, key in ipairs(extras) do
        local lbl = Presets[key].Label or key
        table.insert(PRESET_LABELS, lbl)
        LABEL_TO_PRESET[lbl] = key
    end
end
rebuildPresetLists()

-- ==============================================================================
-- CONFIGURATION & STATE
-- ==============================================================================
local Config = {
    Enabled = false,
    Preset = "WoodenPlank",
    TargetCount = 99,               -- Max stack cap for Wooden Plank (1..99)
    StopAtTarget = true,
    PreferSkullGuitar = true,       -- Always equip Skull Guitar if found in equipped/backpack/inventory
    AutoLoadSkullGuitar = true,     -- Pull Skull Guitar from inventory via CommF_("LoadItem") if owned
    SearchRadius = 2200,
    UseHover = true,
    GuitarRange = 42,               -- Safe distance to hover/stand when firing Skull Guitar M1
    MeleeRange = 12,                -- Close distance when using fallback weapons/skills
    HoverHeight = 14,
    ClusterTargets = true,
    MaxShotsPerTree = 6,
    MaxFallbackSeconds = 8,
    BlacklistSeconds = 25,
    FallbackWeapons = {
        ["Melee"] = true,
        ["Sword"] = true,
        ["Blox Fruit"] = true,
        ["Gun"] = true,
    },
    UseFallbackSkills = true,
    YieldToSeaEvents = false,       -- Set true if you want Sea Events combat/repair to pause tree farm
    WarnIfNotShipwright = true,
}

local State = {
    Status = "Inactivo",
    WeaponMode = "N/A",
    ActiveWeapon = "Ninguna",
    CurrentCount = nil,
    StartCount = nil,
    TreesBroken = 0,
    PlanksGained = 0,
    CurrentTargetName = "Ninguno",
    CurrentTargetDist = 0,
    CurrentTargetPos = nil,
    CurrentClusterSize = 0,
    Blacklist = setmetatable({}, { __mode = "k" }),
    TargetAttempts = setmetatable({}, { __mode = "k" }),
    TargetFirstSeen = setmetatable({}, { __mode = "k" }),
    LastShotAt = 0,
    LastLoadItemTry = 0,
    LastSkillAt = 0,
    LastWarnAt = 0,
    LastScanAt = 0,
    LastMapFallbackScanAt = 0,
    LastWeaponIdx = 0,
    LastSkillIdx = 0,
    CachedTargets = {},
    HoverBV = nil,
    HoverPart = nil,
    ExternalPaused = false,
    SkullGuitarDetected = false,
    SkullGuitarSource = "No",
    ShipwrightDropInfo = "?",
    ShipwrightEquipped = nil,
    Connections = {},
}

local Cache = {
    Modules = {},
    RetryAt = {},
    CommF = nil,
}

local UI = {}

-- ==============================================================================
-- UTILITIES
-- ==============================================================================
local function isAlive()
    return getgenv()._PolarTreeFarmSession == mySession
end

local function notify(title, desc, duration)
    pcall(function()
        local ui = getgenv().PolarUI or (Polar and Polar.UI)
        if ui and type(ui.Notify) == "function" then
            ui:Notify({ Title = title, Description = desc, Duration = duration or 3 })
        end
    end)
end

local function warnOnce(msg)
    if os.clock() - (State.LastWarnAt or 0) >= 12 then
        State.LastWarnAt = os.clock()
        notify("Tree Farm", msg, 4)
    end
end

local function setPara(para, title, text)
    if not para then return end
    pcall(function()
        if type(para.Set) == "function" then
            para:Set({ Title = title, Text = text })
        elseif type(para.SetText) == "function" then
            if type(para.SetTitle) == "function" then para:SetTitle(title) end
            para:SetText(text)
        elseif type(para.SetDesc) == "function" then
            if type(para.SetTitle) == "function" then para:SetTitle(title) end
            para:SetDesc(text)
        end
    end)
end

local function safeRequire(key, getter)
    local cached = Cache.Modules[key]
    if cached ~= nil then return cached end
    local retryAt = Cache.RetryAt[key] or 0
    if os.clock() < retryAt then return nil end
    local ok, mod = pcall(getter)
    if ok and mod ~= nil then
        Cache.Modules[key] = mod
        return mod
    end
    Cache.RetryAt[key] = os.clock() + 10
    return nil
end

local function getCharacter()
    local char = LocalPlayer.Character
    if not char then return nil, nil, nil end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hrp or not hum or hum.Health <= 0 then
        return nil, nil, nil
    end
    return char, hrp, hum
end

local function getCommF()
    if Cache.CommF and Cache.CommF.Parent then
        return Cache.CommF
    end
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    local comm = remotes and remotes:FindFirstChild("CommF_")
    if comm and comm:IsA("RemoteFunction") then
        Cache.CommF = comm
        return comm
    end
    return nil
end

local function getDestructibleDef()
    return safeRequire("DestructibleDef", function()
        return require(ReplicatedStorage.Definitions.Destructible)
    end)
end

local function getDestructibleController()
    return safeRequire("DestructibleCtrl", function()
        return require(ReplicatedStorage.Controllers.DestructibleController)
    end)
end

local function getItemRepService()
    return safeRequire("ItemReplicationService", function()
        return require(ReplicatedStorage.ItemReplicationService)
    end)
end

local function getItemKeys()
    return safeRequire("ItemReplicationKEYS", function()
        return require(ReplicatedStorage.ItemReplicationService.KEYS)
    end)
end

local function getGlobalModule()
    return safeRequire("Global", function()
        return require(ReplicatedStorage.Global)
    end)
end

local function getMouseModule()
    return safeRequire("Mouse", function()
        return require(ReplicatedStorage.Mouse)
    end)
end

local function getSubclassController()
    return safeRequire("SubclassController", function()
        return require(ReplicatedStorage.Controllers.SubclassController)
    end)
end

local function getSubclassDefs()
    return safeRequire("SubclassDefs", function()
        return require(ReplicatedStorage.Definitions.Subclass)
    end)
end

local function getSubclassProgress()
    return safeRequire("SubclassProgress", function()
        return require(ReplicatedStorage.Modules.Data.Subclasses.Progress)
    end)
end

local function getModelPos(inst)
    if not inst or not inst.Parent then return nil end
    if inst:IsA("BasePart") then return inst.Position end
    if inst:IsA("Model") then
        if inst.PrimaryPart then return inst.PrimaryPart.Position end
        local ok, cf = pcall(function() return inst:GetPivot() end)
        if ok and cf then return cf.Position end
        local bp = inst:FindFirstChildWhichIsA("BasePart", true)
        return bp and bp.Position or nil
    end
    return nil
end

local function getModelRadius(inst)
    if not inst or not inst:IsA("Model") then return 4 end
    local ok, sz = pcall(function() return inst:GetExtentsSize() end)
    if ok and sz then
        return math.clamp(math.max(sz.X, sz.Z) * 0.5, 2, 20)
    end
    return 5
end

local function getAimPoint(inst)
    local pos = getModelPos(inst)
    if not pos then return nil end
    if inst:IsA("Model") then
        local ok, cf, sz = pcall(function()
            local c, s = inst:GetBoundingBox()
            return c, s
        end)
        if ok and cf and sz then
            -- Aim toward lower-middle trunk so splash & projectile collide reliably
            local yOffset = math.clamp(sz.Y * 0.15, 0, 8)
            return cf.Position - Vector3.new(0, yOffset, 0)
        end
    end
    return pos
end

-- ==============================================================================
-- ITEM & SUBCLASS READERS (Non-blocking)
-- ==============================================================================
function TreeFarm.GetMaterialCount(itemId)
    if type(itemId) ~= "number" then return nil end
    local irs = getItemRepService()
    if not irs or irs.IsInitialized ~= true or irs.IS_CLIENT ~= true then
        return nil
    end
    local keys = irs.KEYS or getItemKeys()
    local qtyKey = keys and keys.QUANTITY
    if qtyKey == nil then return nil end
    local ok, val = pcall(function()
        return irs:ReadItem(qtyKey, itemId, nil)
    end)
    if ok then
        return math.max(0, math.floor(tonumber(val) or 0))
    end
    return nil
end

function TreeFarm.GetPlankCount()
    return TreeFarm.GetMaterialCount(WOODEN_PLANK_ID)
end

function TreeFarm.GetShipwrightDropInfo()
    local sc = getSubclassController()
    local equipped = nil
    local text = "Sin datos"
    if sc and type(sc.GetSubclassData) == "function" then
        local ok, data = pcall(function() return sc:GetSubclassData() end)
        if ok and type(data) == "table" then
            equipped = data.Equipped
            local rec = type(data.Subclasses) == "table" and data.Subclasses.Shipwright or nil
            if type(rec) == "table" then
                local defs = getSubclassDefs()
                local prog = getSubclassProgress()
                if defs and prog and type(defs.findSubclass) == "function" and type(prog.resolve) == "function" then
                    local okR, res = pcall(function()
                        local swDef = defs.findSubclass("Shipwright")
                        if not swDef then return nil end
                        return prog.resolve(swDef, rec)
                    end)
                    if okR and type(res) == "table" then
                        local ch = res.WoodPlankBreakChance and tonumber(res.WoodPlankBreakChance.Value)
                        local cnt = res.WoodPlankBreakCount and res.WoodPlankBreakCount.Value
                        if ch then
                            local rng = (typeof(cnt) == "NumberRange")
                                and string.format("%d-%d", math.floor(cnt.Min), math.floor(cnt.Max))
                                or "2-4"
                            text = string.format("%d%% (%s planks)", math.floor(ch * 100 + 0.5), rng)
                        end
                    end
                end
                if text == "Sin datos" then
                    text = "Shipwright Lv " .. tostring(rec.Level or "?")
                end
            else
                text = "No desbloqueado"
            end
        end
    end
    State.ShipwrightEquipped = equipped
    State.ShipwrightDropInfo = text
    return equipped, text
end

-- ==============================================================================
-- HOVER & MOVEMENT SAFETY
-- ==============================================================================
local function releaseHover()
    if State.HoverBV then
        pcall(function() State.HoverBV:Destroy() end)
        State.HoverBV = nil
    end
    State.HoverPart = nil
    local _, hrp = getCharacter()
    if hrp then
        for _, ch in ipairs(hrp:GetChildren()) do
            if ch.Name == "Polar_TreeFarmHover" then
                pcall(function() ch:Destroy() end)
            end
        end
    end
end

local function applyHover(hrp)
    if not Config.UseHover or not hrp or not hrp.Parent then return end
    if State.HoverBV and State.HoverBV.Parent == hrp then
        State.HoverBV.Velocity = Vector3.zero
        return
    end
    releaseHover()
    pcall(function()
        local bv = Instance.new("BodyVelocity")
        bv.Name = "Polar_TreeFarmHover"
        bv.MaxForce = Vector3.new(1e9, 1e9, 1e9)
        bv.Velocity = Vector3.zero
        bv.Parent = hrp
        State.HoverBV = bv
        State.HoverPart = hrp
    end)
end

local function moveToCFrame(targetCF)
    local _, hrp = getCharacter()
    if not hrp or not targetCF then return end
    local dist = (hrp.Position - targetCF.Position).Magnitude
    if dist <= 3.5 then return end

    if dist > 45 and Polar.Teleport and type(Polar.Teleport.To) == "function" then
        releaseHover()
        pcall(function() Polar.Teleport:To(targetCF) end)
    else
        pcall(function()
            hrp.CFrame = targetCF
            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.AssemblyAngularVelocity = Vector3.zero
        end)
    end
end

local function cancelMovement()
    releaseHover()
    pcall(function()
        if Polar.Teleport and type(Polar.Teleport.Cancel) == "function" then
            Polar.Teleport:Cancel()
        end
    end)
end

-- ==============================================================================
-- SILENT AIM (Never moves user camera)
-- ==============================================================================
local function setSilentAim(targetPos, targetPart, tool)
    local mm = getMouseModule()
    if mm and type(mm) == "table" and targetPos then
        pcall(function()
            mm.Hit = CFrame.new(targetPos)
            if targetPart then mm.Target = targetPart end
        end)
    end

    local char, hrp = getCharacter()
    if tool and targetPos then
        local mp = tool:FindFirstChild("MousePos") or tool:FindFirstChild("Mouse")
        if mp and mp:IsA("Vector3Value") then
            pcall(function() mp.Value = targetPos end)
        end
    end
    if char and targetPos then
        local cmp = char:FindFirstChild("MousePos") or char:FindFirstChild("Mouse")
        if cmp and cmp:IsA("Vector3Value") then
            pcall(function() cmp.Value = targetPos end)
        end
    end

    -- Share aim with PolarMastery hook only if TreeFarm is actively firing
    local pm = getgenv().PolarMastery
    if pm and type(pm) == "table" and targetPos then
        pm.CurrentAimPos = targetPos
        if targetPart then pm.CurrentTargetRoot = targetPart end
    end

    if hrp and targetPos then
        local dx = targetPos.X - hrp.Position.X
        local dz = targetPos.Z - hrp.Position.Z
        if (dx * dx + dz * dz) > 2.25 then
            pcall(function()
                hrp.CFrame = CFrame.lookAt(hrp.Position, Vector3.new(targetPos.X, hrp.Position.Y, targetPos.Z))
            end)
        end
    end
end

-- ==============================================================================
-- DESTRUCTIBLE / TREE SCANNER & CLUSTERING
-- ==============================================================================
local function isTargetBroken(model, def, ctrl)
    if not model or not model.Parent then return true end
    if not model:IsDescendantOf(workspace) then return true end
    if def and type(def.isBroken) == "function" then
        local ok, br = pcall(def.isBroken, model)
        if ok and br == true then return true end
    elseif model:GetAttribute("IsBroken") == true then
        return true
    end
    if ctrl and type(ctrl.IsHidden) == "function" then
        local ok, hid = pcall(ctrl.IsHidden, ctrl, model)
        if ok and hid == true then return true end
    end
    return false
end

local function isToolNameOwned(reqName)
    if not reqName or reqName == "" then return true end
    local char = LocalPlayer.Character
    if char and char:FindFirstChild(reqName) then return true end
    local bp = LocalPlayer:FindFirstChild("Backpack")
    if bp and bp:FindFirstChild(reqName) then return true end
    return false
end

local function matchesPreset(model, preset, def)
    if not model or not model:IsA("Model") then return false end
    if model:GetAttribute("Indestructible") == true then return false end

    -- Check BreakableBy requirement (e.g. YoruDoor requires Yoru)
    local reqBy = nil
    if def and type(def.getBreakableBy) == "function" then
        local ok, r = pcall(def.getBreakableBy, model)
        if ok then reqBy = r end
    else
        reqBy = model:GetAttribute("BreakableBy")
    end
    if type(reqBy) == "string" and reqBy ~= "" then
        local allowed = preset.AllowBreakableBy and preset.AllowBreakableBy[reqBy]
        if not allowed and not isToolNameOwned(reqBy) then
            return false
        end
    end

    -- Include/Exclude attribute filters
    if type(preset.IncludeAttributes) == "table" and #preset.IncludeAttributes > 0 then
        local matchedAttr = false
        for _, rule in ipairs(preset.IncludeAttributes) do
            if model:GetAttribute(rule.Name) == rule.Value then
                matchedAttr = true
                break
            end
        end
        if not matchedAttr and not (preset.Names and preset.Names[model.Name]) then
            return false
        end
    end

    if type(preset.ExcludeAttributes) == "table" then
        for _, rule in ipairs(preset.ExcludeAttributes) do
            if model:GetAttribute(rule.Name) == rule.Value then
                return false
            end
        end
    end

    local kind = nil
    if def and type(def.getKind) == "function" then
        local ok, k = pcall(def.getKind, model)
        if ok then kind = k end
    else
        kind = model:GetAttribute("DestructionKind")
    end

    -- Check exact name match, kind match, or name pattern match
    local nameMatch = (preset.Names and preset.Names[model.Name] == true)
    local kindMatch = (preset.Kinds == nil) or (kind ~= nil and preset.Kinds[kind] == true)
    local patMatch = false
    if not nameMatch and type(preset.NamePatterns) == "table" and #preset.NamePatterns > 0 then
        local lower = string.lower(model.Name)
        for _, pat in ipairs(preset.NamePatterns) do
            if string.find(lower, pat, 1, true) then
                patMatch = true
                break
            end
        end
    end

    if preset.Kinds == nil then
        return true
    end
    if preset.RequireNameOrPattern then
        return nameMatch or patMatch
    end
    return nameMatch or (kindMatch and (model:HasTag("Destructible") or patMatch)) or patMatch
end

function TreeFarm.FindTargets(presetOrName, originPos, maxRange)
    local preset = (type(presetOrName) == "string") and Presets[presetOrName] or presetOrName
    preset = preset or Presets[Config.Preset] or Presets.WoodenPlank
    local _, hrp = getCharacter()
    originPos = originPos or (hrp and hrp.Position) or Vector3.zero
    maxRange = maxRange or Config.SearchRadius or preset.MaxRange or 2200

    local def = getDestructibleDef()
    local ctrl = getDestructibleController()
    local now = os.clock()
    local seen = {}
    local results = {}

    local function consider(inst)
        if not inst or not inst:IsA("Model") or seen[inst] then return end
        seen[inst] = true
        local blUntil = State.Blacklist[inst]
        if blUntil and now < blUntil then return end
        if isTargetBroken(inst, def, ctrl) then return end
        if not matchesPreset(inst, preset, def) then return end

        local pos = getModelPos(inst)
        if not pos then return end
        local d = (pos - originPos).Magnitude
        if d > maxRange then return end

        -- Ignore tiny deco fragments or sky-box props lacking BaseParts
        local part = inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true)
        if not part then return end

        table.insert(results, {
            model = inst,
            part = part,
            pos = pos,
            aimPos = getAimPoint(inst) or pos,
            dist = d,
            radius = getModelRadius(inst),
            name = inst.Name,
        })
    end

    -- 1. Primary Update 31 path: CollectionService tags from Definitions.Destructible
    local tags = (type(preset.Tags) == "table" and #preset.Tags > 0) and preset.Tags or { "Destructible", "Tree" }
    for _, tag in ipairs(tags) do
        local ok, tagged = pcall(CollectionService.GetTagged, CollectionService, tag)
        if ok and type(tagged) == "table" then
            for _, inst in ipairs(tagged) do
                consider(inst)
            end
        end
    end

    -- 2. Fallback: direct name search inside workspace.Map (throttled to 8s to avoid frame spikes)
    if #results < 3 and (os.clock() - (State.LastMapFallbackScanAt or 0)) >= 8 then
        State.LastMapFallbackScanAt = os.clock()
        local map = workspace:FindFirstChild("Map")
        if map then
            for _, d in ipairs(map:GetDescendants()) do
                if d:IsA("Model") then
                    local okName = preset.Names and preset.Names[d.Name]
                    if okName then
                        consider(d)
                    elseif type(preset.NamePatterns) == "table" and #preset.NamePatterns > 0 then
                        local low = string.lower(d.Name)
                        for _, pat in ipairs(preset.NamePatterns) do
                            if string.find(low, pat, 1, true) then
                                consider(d)
                                break
                            end
                        end
                    end
                end
            end
        end
    end

    table.sort(results, function(a, b) return a.dist < b.dist end)
    return results
end

function TreeFarm.FindBestCluster(targets, radius)
    if not targets or #targets == 0 then return nil, 0, {} end
    radius = radius or SKULL_GUITAR_RADIUS - 3
    if not Config.ClusterTargets or #targets == 1 then
        return targets[1], 1, { targets[1] }
    end

    -- Score nearby clusters balancing density vs travel distance
    local bestEntry = targets[1]
    local bestScore = -math.huge
    local bestGroup = { targets[1] }
    local limit = math.min(#targets, 35)

    for i = 1, limit do
        local a = targets[i]
        local group = { a }
        for j = 1, limit do
            if i ~= j then
                local b = targets[j]
                if (a.aimPos - b.aimPos).Magnitude <= radius then
                    table.insert(group, b)
                end
            end
        end
        local score = (#group * 180) - a.dist
        if score > bestScore then
            bestScore = score
            bestEntry = a
            bestGroup = group
        end
    end

    -- Compute centroid of cluster for optimal AoE placement
    local sum = Vector3.zero
    for _, item in ipairs(bestGroup) do
        sum = sum + item.aimPos
    end
    local center = (#bestGroup > 0) and (sum / #bestGroup) or bestEntry.aimPos
    return {
        model = bestEntry.model,
        part = bestEntry.part,
        pos = bestEntry.pos,
        aimPos = center,
        dist = bestEntry.dist,
        radius = bestEntry.radius,
        name = bestEntry.name,
    }, #bestGroup, bestGroup
end

-- ==============================================================================
-- SKULL GUITAR DETECTION, AUTO-EQUIP & DIRECT M1 SHOOTER
-- ==============================================================================
function TreeFarm.FindSkullGuitarTool()
    local char = LocalPlayer.Character
    if char then
        local eq = char:FindFirstChild("Skull Guitar")
        if eq and eq:IsA("Tool") then
            return eq, "Equipada"
        end
    end
    local bp = LocalPlayer:FindFirstChild("Backpack")
    if bp then
        local bTool = bp:FindFirstChild("Skull Guitar")
        if bTool and bTool:IsA("Tool") then
            return bTool, "Backpack"
        end
    end
    return nil, nil
end

function TreeFarm.OwnsSkullGuitarInInventory()
    local qMoveset = TreeFarm.GetMaterialCount(SKULL_GUITAR_MOVESET_ID)
    if qMoveset ~= nil and qMoveset > 0 then return true end
    local qItem = TreeFarm.GetMaterialCount(SKULL_GUITAR_ITEM_ID)
    if qItem ~= nil and qItem > 0 then return true end
    return false
end

function TreeFarm.DetectSkullGuitar()
    local tool, src = TreeFarm.FindSkullGuitarTool()
    if tool then
        State.SkullGuitarDetected = true
        State.SkullGuitarSource = src
        return tool, src
    end
    if TreeFarm.OwnsSkullGuitarInInventory() then
        State.SkullGuitarDetected = true
        State.SkullGuitarSource = "Inventario"
        return nil, "Inventario"
    end
    State.SkullGuitarDetected = false
    State.SkullGuitarSource = "No"
    return nil, nil
end

function TreeFarm.EnsureSkullGuitarEquipped()
    if not Config.PreferSkullGuitar then return nil end
    local char, _, hum = getCharacter()
    if not char or not hum then return nil end

    local tool, src = TreeFarm.DetectSkullGuitar()
    if not tool and src == "Inventario" and Config.AutoLoadSkullGuitar then
        if (os.clock() - (State.LastLoadItemTry or 0)) >= 10 then
            State.LastLoadItemTry = os.clock()
            local comm = getCommF()
            if comm then
                -- Official loadout remote from Controllers.UI.Inventory.RemoteUtil
                local g = getGlobalModule()
                pcall(function()
                    if g then g.equipTimer = math.huge end
                    comm:InvokeServer("LoadItem", "Skull Guitar")
                    if g then g.equipTimer = tick() end
                end)
                local waitStart = os.clock()
                while isAlive() and (os.clock() - waitStart) < 1.5 do
                    tool = TreeFarm.FindSkullGuitarTool()
                    if tool then break end
                    task.wait(0.08)
                end
            end
        end
    end

    if tool then
        if tool.Parent ~= char then
            pcall(function() hum:EquipTool(tool) end)
            local waitStart = os.clock()
            while isAlive() and tool.Parent ~= char and (os.clock() - waitStart) < 0.8 do
                task.wait(0.05)
            end
        end
        if tool.Parent == char then
            State.SkullGuitarDetected = true
            State.SkullGuitarSource = "Equipada"
            State.ActiveWeapon = "Skull Guitar"
            return tool
        end
    end
    return nil
end

function TreeFarm.FireSkullGuitarAt(tool, aimPos, targetPart)
    if not tool or not tool.Parent or not aimPos then return false end
    if (os.clock() - (State.LastShotAt or 0)) < SKULL_GUITAR_CD then
        return false
    end

    setSilentAim(aimPos, targetPart, tool)

    local events = ReplicatedStorage:FindFirstChild("Events")
    local shootBF = events and events:FindFirstChild("ShootSoulGuitar")
    if shootBF and shootBF:IsA("BindableFunction") then
        State.LastShotAt = os.clock()
        task.spawn(function()
            pcall(function()
                shootBF:Invoke(aimPos)
            end)
        end)
        return true
    end

    -- Fallback: invoke tool TAP remotes directly if BindableFunction isn't bound yet
    local remEv = tool:FindFirstChild("RemoteEvent") or tool:FindFirstChildWhichIsA("RemoteEvent")
    local remFn = tool:FindFirstChild("RemoteFunction") or tool:FindFirstChildWhichIsA("RemoteFunction")
    if remEv or remFn then
        State.LastShotAt = os.clock()
        pcall(function()
            if remEv then remEv:FireServer(aimPos) end
        end)
        if remFn then
            task.spawn(function()
                pcall(function() remFn:InvokeServer("TAP", aimPos) end)
            end)
        end
        return true
    end

    pcall(function() tool:Activate() end)
    State.LastShotAt = os.clock()
    return true
end

-- ==============================================================================
-- FALLBACK WEAPON & SKILL ENGINE (STRICT EXCLUSIONS: NO Melee Z, NO Fruit Z/V/F)
-- ==============================================================================
local function classifyTool(tool)
    if not tool or not tool:IsA("Tool") then return nil end
    local tip = tool.ToolTip
    if tip == "Melee" or tip == "Sword" or tip == "Blox Fruit" or tip == "Gun" then
        return tip
    end
    local wtype = tool:GetAttribute("WeaponType")
    if wtype == "Demon Fruit" then return "Blox Fruit" end
    if wtype == "Melee" or wtype == "Sword" or wtype == "Gun" then return wtype end
    return nil
end

local function getAvailableFallbackTools()
    local found = {}
    local char = LocalPlayer.Character
    local bp = LocalPlayer:FindFirstChild("Backpack")

    local function scan(container)
        if not container then return end
        for _, child in ipairs(container:GetChildren()) do
            if child:IsA("Tool") then
                local cat = classifyTool(child)
                if cat and Config.FallbackWeapons[cat] ~= false then
                    if not found[cat] then
                        found[cat] = child
                    end
                end
            end
        end
    end

    scan(char)
    scan(bp)

    local list = {}
    for _, cat in ipairs(FALLBACK_WEAPON_ORDER) do
        if found[cat] then
            table.insert(list, { tool = found[cat], category = cat })
        end
    end
    return list
end

local function isSkillReady(tool, key)
    if not tool then return false end
    local pgui = LocalPlayer:FindFirstChild("PlayerGui")
    local main = pgui and pgui:FindFirstChild("Main")
    local skills = main and main:FindFirstChild("Skills")
    if not skills then return true end

    local folder = skills:FindFirstChild(tool.Name)
    if not folder then return true end
    local kFrame = folder:FindFirstChild(key)
    if not kFrame then return false end
    local cd = kFrame:FindFirstChild("Cooldown")
    if cd and cd.Visible and cd.Size.X.Scale > 0.05 then
        return false
    end
    return true
end

local function castAllowedSkill(tool, category, key, aimPos, targetPart)
    -- Double safety gate against forbidden keys!
    if category == "Melee" and key == "Z" then return false end
    if category == "Blox Fruit" and (key == "Z" or key == "V" or key == "F") then return false end

    local keyCode = Enum.KeyCode[key]
    if not keyCode then return false end

    setSilentAim(aimPos, targetPart, tool)

    local g = getGlobalModule()
    if g and type(g.casFunc) == "function" then
        local ev = Instance.new("BindableEvent")
        local fakeInput = {
            UserInputState = Enum.UserInputState.Begin,
            KeyCode = keyCode,
            UserInputType = Enum.UserInputType.Keyboard,
            Changed = ev.Event,
        }
        task.spawn(function()
            pcall(function()
                g.casFunc("DevilFruit", Enum.UserInputState.Begin, fakeInput)
            end)
        end)
        task.wait(0.10)
        fakeInput.UserInputState = Enum.UserInputState.End
        pcall(function() ev:Fire("UserInputState") end)
        task.spawn(function()
            pcall(function()
                g.casFunc("DevilFruit", Enum.UserInputState.End, fakeInput)
            end)
        end)
        task.delay(0.15, function() pcall(function() ev:Destroy() end) end)
        return true
    end

    pcall(function()
        VirtualInputManager:SendKeyEvent(true, keyCode, false, game)
        task.wait(0.08)
        VirtualInputManager:SendKeyEvent(false, keyCode, false, game)
    end)
    return true
end

local function performFallbackAttack(entry, aimPos, targetPart)
    local char, _, hum = getCharacter()
    if not char or not hum or not entry or not entry.tool then return false end
    local tool = entry.tool
    local category = entry.category

    if tool.Parent ~= char then
        pcall(function() hum:EquipTool(tool) end)
        task.wait(0.12)
    end
    if tool.Parent ~= char then return false end

    State.ActiveWeapon = tool.Name .. " (" .. category .. ")"
    setSilentAim(aimPos, targetPart, tool)

    -- 1. Try one allowed skill (strictly excluding Melee Z and Fruit Z/V/F)
    if Config.UseFallbackSkills and (os.clock() - (State.LastSkillAt or 0)) >= 0.45 then
        local allowed = ALLOWED_SKILLS_BY_TYPE[category]
        if type(allowed) == "table" and #allowed > 0 then
            for offset = 1, #allowed do
                local idx = ((State.LastSkillIdx or 0) + offset - 1) % #allowed + 1
                local key = allowed[idx]
                if isSkillReady(tool, key) then
                    State.LastSkillIdx = idx
                    State.LastSkillAt = os.clock()
                    castAllowedSkill(tool, category, key, aimPos, targetPart)
                    return true
                end
            end
        end
    end

    -- 2. M1 attack fallback (works for Fruit TAP, Gun, Sword, Melee)
    if category == "Blox Fruit" or category == "Gun" then
        local remEv = tool:FindFirstChild("RemoteEvent") or tool:FindFirstChildWhichIsA("RemoteEvent")
        local remFn = tool:FindFirstChild("RemoteFunction") or tool:FindFirstChildWhichIsA("RemoteFunction")
        pcall(function()
            if remEv then remEv:FireServer(aimPos) end
        end)
        if remFn then
            task.spawn(function()
                pcall(function() remFn:InvokeServer("TAP", aimPos) end)
            end)
        end
        pcall(function() tool:Activate() end)
    else
        pcall(function()
            if VirtualUser then
                VirtualUser:CaptureController()
                VirtualUser:ClickButton1(Vector2.new(0, 0))
            end
            tool:Activate()
        end)
    end

    State.LastShotAt = os.clock()
    return true
end

-- ==============================================================================
-- PUBLIC API (GLOBAL & REUSABLE)
-- ==============================================================================
function TreeFarm.RegisterPreset(key, def)
    if type(key) ~= "string" or type(def) ~= "table" then return false end
    Presets[key] = def
    rebuildPresetLists()
    return true
end

function TreeFarm.SetPreset(key)
    if not Presets[key] then return false end
    Config.Preset = key
    local p = Presets[key]
    if p.DefaultCap and p.DefaultCap > 0 then
        Config.TargetCount = p.DefaultCap
        Config.StopAtTarget = (p.StopAtCap ~= false)
    else
        Config.StopAtTarget = (p.StopAtCap == true)
    end
    State.CachedTargets = {}
    State.LastScanAt = 0
    return true
end

function TreeFarm.IsRunning()
    return Config.Enabled == true
end

function TreeFarm.Stop(reason)
    Config.Enabled = false
    State.Status = reason or "Detenido"
    State.CurrentTargetName = "Ninguno"
    State.CurrentTargetPos = nil
    State.CurrentClusterSize = 0
    local pm = getgenv().PolarMastery
    if pm and type(pm) == "table" and pm.CurrentAimPos then
        pm.CurrentAimPos = nil
    end
    cancelMovement()
end

function TreeFarm.Start(presetOrOpts)
    if type(presetOrOpts) == "string" then
        TreeFarm.SetPreset(presetOrOpts)
    elseif type(presetOrOpts) == "table" then
        if presetOrOpts.Preset then TreeFarm.SetPreset(presetOrOpts.Preset) end
        if type(presetOrOpts.TargetCount) == "number" then
            Config.TargetCount = math.clamp(math.floor(presetOrOpts.TargetCount), 1, 9999)
        end
        if presetOrOpts.StopAtTarget ~= nil then
            Config.StopAtTarget = (presetOrOpts.StopAtTarget == true)
        end
        if type(presetOrOpts.SearchRadius) == "number" then
            Config.SearchRadius = math.max(100, presetOrOpts.SearchRadius)
        end
    end

    local preset = Presets[Config.Preset] or Presets.WoodenPlank
    local cur = preset.TargetMaterialId and TreeFarm.GetMaterialCount(preset.TargetMaterialId) or nil
    State.StartCount = cur
    State.CurrentCount = cur
    State.TreesBroken = 0
    State.PlanksGained = 0
    State.LastScanAt = 0
    State.CachedTargets = {}
    table.clear(State.Blacklist)
    table.clear(State.TargetAttempts)
    table.clear(State.TargetFirstSeen)

    if preset.RequiresShipwrightNote and Config.WarnIfNotShipwright then
        local eq = TreeFarm.GetShipwrightDropInfo()
        if eq and eq ~= "" and eq ~= "Shipwright" then
            warnOnce("Subclase actual: '" .. tostring(eq) .. "'. Solo Shipwright recibe Wooden Planks al romper arboles.")
        end
    end

    Config.Enabled = true
    State.Status = "Iniciando..."
    notify("Tree Farm", "Iniciado: " .. tostring(preset.Label or Config.Preset), 3)
    return true
end

function TreeFarm.GetStatus()
    return {
        running = Config.Enabled,
        preset = Config.Preset,
        status = State.Status,
        weaponMode = State.WeaponMode,
        activeWeapon = State.ActiveWeapon,
        skullGuitar = State.SkullGuitarDetected,
        skullGuitarSource = State.SkullGuitarSource,
        count = State.CurrentCount,
        targetCount = Config.TargetCount,
        treesBroken = State.TreesBroken,
        planksGained = State.PlanksGained,
        targetName = State.CurrentTargetName,
        targetDist = State.CurrentTargetDist,
        clusterSize = State.CurrentClusterSize,
        dropInfo = State.ShipwrightDropInfo,
    }
end

function TreeFarm.StepOnce()
    if not Config.Enabled then return false end

    -- Optional cooperative pause for Sea Events combat/repair
    if Config.YieldToSeaEvents then
        local se = Polar.SeaEvents
        if se and se.State and (se.State.ActiveCombat or se.State.ActiveRepair or se.State.ActiveIslandTask) then
            State.ExternalPaused = true
            State.Status = "Pausado (Sea Events activo)"
            releaseHover()
            return false
        end
    end
    State.ExternalPaused = false

    local preset = Presets[Config.Preset] or Presets.WoodenPlank

    -- 1. Enforce material cap (Wooden Plank max 99)
    if preset.TargetMaterialId then
        local count = TreeFarm.GetMaterialCount(preset.TargetMaterialId)
        State.CurrentCount = count
        if count ~= nil then
            if State.StartCount == nil then State.StartCount = count end
            if count > State.StartCount then
                State.PlanksGained = count - State.StartCount
            end
            local cap = math.max(1, math.floor(Config.TargetCount or preset.DefaultCap or 99))
            if Config.StopAtTarget and count >= cap then
                local msg = string.format("Meta alcanzada: %d/%d %s", count, cap, tostring(preset.TargetMaterialName or "items"))
                TreeFarm.Stop(msg)
                notify("Tree Farm", msg, 4)
                return false
            end
        end
    else
        State.CurrentCount = nil
    end

    local char, hrp, hum = getCharacter()
    if not char or not hrp or not hum then
        State.Status = "Esperando personaje"
        return false
    end

    -- 2. Refresh target list periodically (cheap scan cadence)
    local def = getDestructibleDef()
    local ctrl = getDestructibleController()
    if (os.clock() - (State.LastScanAt or 0)) >= 0.65 or #State.CachedTargets == 0 then
        State.LastScanAt = os.clock()
        State.CachedTargets = TreeFarm.FindTargets(preset, hrp.Position, Config.SearchRadius)
    end

    -- Prune broken/removed targets immediately
    local live = {}
    for _, t in ipairs(State.CachedTargets) do
        local bl = State.Blacklist[t.model]
        if (not bl or os.clock() >= bl) and not isTargetBroken(t.model, def, ctrl) then
            t.dist = (t.pos - hrp.Position).Magnitude
            table.insert(live, t)
        end
    end
    State.CachedTargets = live

    if #live == 0 then
        State.CurrentTargetName = "Ninguno"
        State.CurrentTargetPos = nil
        State.CurrentClusterSize = 0
        State.Status = "Buscando arboles/objetivos..."
        releaseHover()
        task.wait(0.35)
        return false
    end

    local target, clusterSize = TreeFarm.FindBestCluster(live, preset.ClusterRadius)
    if not target then return false end

    local model = target.model
    State.CurrentTargetName = target.name
    State.CurrentTargetPos = target.aimPos
    State.CurrentTargetDist = math.floor(target.dist)
    State.CurrentClusterSize = clusterSize

    local firstSeen = State.TargetFirstSeen[model]
    if not firstSeen then
        firstSeen = os.clock()
        State.TargetFirstSeen[model] = firstSeen
    end

    -- 3. Dismount boat cleanly if seated before attacking trees
    if hum.Sit then
        pcall(function() hum.Jump = false end)
        local se = Polar.SeaEvents
        if se and se.Boat and type(se.Boat.Dismount) == "function" then
            pcall(se.Boat.Dismount)
        else
            pcall(function() hum.Sit = false end)
        end
        task.wait(0.15)
    end

    -- 4. Weapon mode selection: Skull Guitar M1 priority vs Fallback rotated tools
    local sgTool = TreeFarm.EnsureSkullGuitarEquipped()
    if sgTool then
        State.WeaponMode = "Skull Guitar (M1)"
        State.Status = string.format("Atacando %s (grupo x%d)", target.name, clusterSize)

        -- Position at safe firing distance (within Skull Guitar range & clear sight)
        local aimPos = target.aimPos
        local horiz = Vector3.new(hrp.Position.X - aimPos.X, 0, hrp.Position.Z - aimPos.Z)
        local standDist = math.clamp(Config.GuitarRange or 42, 18, math.min(SKULL_GUITAR_RANGE - 40, 120))
        if horiz.Magnitude > standDist + 18 or (hrp.Position - aimPos).Magnitude > SKULL_GUITAR_RANGE then
            local dir = (horiz.Magnitude > 0.5) and horiz.Unit or Vector3.new(0, 0, 1)
            local spot = aimPos + dir * standDist + Vector3.new(0, math.max(Config.HoverHeight or 14, 10), 0)
            moveToCFrame(CFrame.lookAt(spot, aimPos))
            task.wait(0.08)
        end
        applyHover(hrp)

        local fired = TreeFarm.FireSkullGuitarAt(sgTool, aimPos, target.part)
        if fired then
            local tries = (State.TargetAttempts[model] or 0) + 1
            State.TargetAttempts[model] = tries
            if tries >= (Config.MaxShotsPerTree or 6) then
                -- Move closer once if long range shots missed; blacklist on repeat
                if horiz.Magnitude > 26 then
                    local closeSpot = aimPos + Vector3.new(0, 16, 18)
                    moveToCFrame(CFrame.lookAt(closeSpot, aimPos))
                end
                if tries >= (Config.MaxShotsPerTree or 6) + 2 then
                    State.Blacklist[model] = os.clock() + (Config.BlacklistSeconds or 25)
                    State.TargetAttempts[model] = nil
                    State.TargetFirstSeen[model] = nil
                end
            end
        end

        task.wait(0.18)
    else
        State.WeaponMode = "Fallback (Sin Melee Z / Fruit Z,V,F)"
        local tools = getAvailableFallbackTools()
        if #tools == 0 then
            State.Status = "Sin armas disponibles"
            releaseHover()
            task.wait(0.5)
            return false
        end

        local idx = ((State.LastWeaponIdx or 0) % #tools) + 1
        State.LastWeaponIdx = idx
        local entry = tools[idx]
        State.Status = string.format("Rompiendo %s con %s", target.name, entry.category)

        local aimPos = target.aimPos
        local hoverY = math.clamp(Config.HoverHeight or 14, 6, 26)
        local meleeOffset = math.clamp(Config.MeleeRange or 12, 6, 24)
        local standCF = CFrame.lookAt(aimPos + Vector3.new(meleeOffset * 0.65, hoverY * 0.55, meleeOffset * 0.65), aimPos)
        if (hrp.Position - aimPos).Magnitude > meleeOffset + 10 then
            moveToCFrame(standCF)
            task.wait(0.06)
        end
        applyHover(hrp)

        performFallbackAttack(entry, aimPos, target.part)

        if (os.clock() - firstSeen) >= (Config.MaxFallbackSeconds or 8) then
            State.Blacklist[model] = os.clock() + (Config.BlacklistSeconds or 25)
            State.TargetAttempts[model] = nil
            State.TargetFirstSeen[model] = nil
        end

        task.wait(0.12)
    end

    -- 5. Confirm if target broke
    if isTargetBroken(model, def, ctrl) then
        State.TreesBroken = State.TreesBroken + 1
        State.TargetAttempts[model] = nil
        State.TargetFirstSeen[model] = nil
    end

    return true
end

-- ==============================================================================
-- CLEANUP
-- ==============================================================================
getgenv()._PolarTreeFarmCleanup = function()
    TreeFarm.Stop("Descargado")
    for _, c in ipairs(State.Connections) do
        pcall(function() c:Disconnect() end)
    end
    table.clear(State.Connections)
end

-- ==============================================================================
-- BACKGROUND LOOPS
-- ==============================================================================
task.spawn(function()
    while isAlive() do
        if Config.Enabled then
            local ok, err = pcall(TreeFarm.StepOnce)
            if not ok then
                warn("[Polar TreeFarm] Loop warning: " .. tostring(err))
                task.wait(0.25)
            end
        else
            task.wait(0.35)
        end
    end
end)

-- Live UI & Telemetry updater (1s cadence)
task.spawn(function()
    while isAlive() do
        pcall(function()
            local preset = Presets[Config.Preset] or Presets.WoodenPlank
            if preset.TargetMaterialId then
                local c = TreeFarm.GetMaterialCount(preset.TargetMaterialId)
                if c ~= nil then State.CurrentCount = c end
            end
            TreeFarm.DetectSkullGuitar()
            TreeFarm.GetShipwrightDropInfo()

            if UI.ParaStatus then
                local countLine = "N/A"
                if preset.TargetMaterialId then
                    local cStr = (State.CurrentCount ~= nil) and tostring(State.CurrentCount) or "?"
                    countLine = string.format("%s: %s / %d (+%d)", tostring(preset.TargetMaterialName or "Item"), cStr, Config.TargetCount, State.PlanksGained)
                end
                local sgLine = State.SkullGuitarDetected and ("Si (" .. tostring(State.SkullGuitarSource) .. ")") or "No"
                setPara(
                    UI.ParaStatus,
                    "Estado Tree Farm Global",
                    string.format(
                        "Estado: %s | Preset: %s\n%s | Arboles rotos: %d\nSkull Guitar: %s | Modo: %s\nArma: %s | Objetivo: %s (%dm | grupo x%d)\nDrop Shipwright: %s",
                        tostring(State.Status), tostring(Config.Preset),
                        countLine, State.TreesBroken,
                        sgLine, tostring(State.WeaponMode),
                        tostring(State.ActiveWeapon), tostring(State.CurrentTargetName), State.CurrentTargetDist, State.CurrentClusterSize,
                        tostring(State.ShipwrightDropInfo)
                    )
                )
            end
        end)
        task.wait(1.0)
    end
end)

-- ==============================================================================
-- GLOBAL UI TAB ('Tree Farm' - Independent from Sea Events)
-- ==============================================================================
local function buildUI()
    local Window = Polar.Window or getgenv().PolarWindow
    if not Window or type(Window.MakeTab) ~= "function" then
        return
    end

    local Tab = Window:MakeTab({ Title = "Tree Farm" })
    Polar.TabTreeFarm = Tab
    getgenv().PolarTabTreeFarm = Tab

    local SecMain = Tab:AddSection("Auto Farm Global (Arboles y Destructibles)")
    UI.ParaStatus = SecMain:AddParagraph({
        Title = "Estado Tree Farm Global",
        Text = "Estado: Inactivo | Escaneando...",
    })
    SecMain:AddToggle({
        Name = "Auto Farm Activo",
        Desc = "Prioriza Skull Guitar (M1 directo); si no, rota armas sin Melee Z ni Fruit Z/V/F",
        Default = Config.Enabled,
        Callback = function(v)
            if v then
                TreeFarm.Start()
            else
                TreeFarm.Stop("Detenido por usuario")
            end
        end,
    })
    SecMain:AddDropdown({
        Name = "Preset de Objetivo",
        Options = PRESET_LABELS,
        Default = (Presets[Config.Preset] and Presets[Config.Preset].Label) or PRESET_LABELS[1],
        Callback = function(lbl)
            local key = LABEL_TO_PRESET[lbl]
            if key then TreeFarm.SetPreset(key) end
        end,
    })
    SecMain:AddSlider({
        Name = "Meta de Material (Wooden Plank max 99)",
        Min = 1,
        Max = 99,
        Default = Config.TargetCount,
        Step = 1,
        Decimals = 0,
        Callback = function(v) Config.TargetCount = v end,
    })
    SecMain:AddToggle({
        Name = "Detener al Llegar a la Meta",
        Desc = "Se detiene automaticamente al llegar a 99 (o la meta elegida)",
        Default = Config.StopAtTarget,
        Callback = function(v) Config.StopAtTarget = v end,
    })
    SecMain:AddSlider({
        Name = "Radio de Busqueda",
        Min = 200,
        Max = 4000,
        Default = Config.SearchRadius,
        Step = 100,
        Decimals = 0,
        Suffix = " m",
        Callback = function(v) Config.SearchRadius = v end,
    })

    local SecWep = Tab:AddSection("Armas y Estrategia")
    SecWep:AddToggle({
        Name = "Priorizar Skull Guitar (M1 Directo)",
        Desc = "Usa ShootSoulGuitar hacia los arboles (45st AoE)",
        Default = Config.PreferSkullGuitar,
        Callback = function(v) Config.PreferSkullGuitar = v end,
    })
    SecWep:AddToggle({
        Name = "Sacar Skull Guitar del Inventario",
        Desc = "Usa CommF_ LoadItem si esta guardada y no en Backpack",
        Default = Config.AutoLoadSkullGuitar,
        Callback = function(v) Config.AutoLoadSkullGuitar = v end,
    })
    SecWep:AddToggle({
        Name = "Usar Skills en Fallback",
        Desc = "Respeta exclusion: NO Melee Z, NO Blox Fruit Z/V/F",
        Default = Config.UseFallbackSkills,
        Callback = function(v) Config.UseFallbackSkills = v end,
    })
    SecWep:AddToggle({ Name = "Fallback: Melee (sin Z)", Default = Config.FallbackWeapons["Melee"], Callback = function(v) Config.FallbackWeapons["Melee"] = v end })
    SecWep:AddToggle({ Name = "Fallback: Sword", Default = Config.FallbackWeapons["Sword"], Callback = function(v) Config.FallbackWeapons["Sword"] = v end })
    SecWep:AddToggle({ Name = "Fallback: Blox Fruit (sin Z/V/F)", Default = Config.FallbackWeapons["Blox Fruit"], Callback = function(v) Config.FallbackWeapons["Blox Fruit"] = v end })
    SecWep:AddToggle({ Name = "Fallback: Gun", Default = Config.FallbackWeapons["Gun"], Callback = function(v) Config.FallbackWeapons["Gun"] = v end })

    local SecMove = Tab:AddSection("Movimiento y Cooperacion")
    SecMove:AddToggle({
        Name = "Agrupar Arboles Cercanos",
        Desc = "Apunta al centro del grupo para romper varios a la vez",
        Default = Config.ClusterTargets,
        Callback = function(v) Config.ClusterTargets = v end,
    })
    SecMove:AddToggle({
        Name = "Pausar si Hay Sea Events Activo",
        Desc = "Cede control al combate/reparacion de Sea Events",
        Default = Config.YieldToSeaEvents,
        Callback = function(v) Config.YieldToSeaEvents = v end,
    })
    SecMove:AddButton({
        Name = "Detener y Limpiar Blacklist",
        Callback = function()
            TreeFarm.Stop("Detenido manualmente")
            table.clear(State.Blacklist)
            table.clear(State.TargetAttempts)
            table.clear(State.TargetFirstSeen)
            notify("Tree Farm", "Detenido y cache de arboles limpiado.", 3)
        end,
    })
end

-- Expose internals for external reuse
TreeFarm.Presets = Presets
TreeFarm.Config = Config
TreeFarm.State = State
TreeFarm.ALLOWED_SKILLS_BY_TYPE = ALLOWED_SKILLS_BY_TYPE
TreeFarm.WOODEN_PLANK_ID = WOODEN_PLANK_ID

pcall(buildUI)
print("[Polar Hub] Global TreeFarm module initialized.")

return TreeFarm
