--[[
    ==============================================================================
    POLAR HUB | UNCONSTRAINED CUSTOM COMBAT ENGINE (POLAR COMBAT)
    Dedicated, Standalone, High-Throughput Combat Architecture for Blox Fruits
    ==============================================================================
    Features:
      1. Pure Protocol Emulation: Bypasses native CombatController to eliminate
         client animation locks, input throttling, camera shakes, and stutter.
      2. Whitelist Limb Targeting: Strictly targets 'Head' or 'UpperTorso' as required
         by Blox Fruits CombatUtil u124 table, guaranteeing 100% hit validation.
      3. Multi-Mob Damage Dispatch: Dual-dispatches SendHitsToServer and RegisterHit
         to all clustered enemies within range.
      4. Fruit M1 & Skill Compatibility: Handles Blox Fruits moveset invocation
         via direct tool RemoteFunction ('TAP') and RemoteEvent with silent aim.
      5. Anti-Fall Hover Anchor: Continuous BodyVelocity + Anchored Platform keeps
         character locked safely above mobs during both M1s and long skill holds.
      6. Anti-Phantom Protection: Completely dormant when idle; never attacks alone.
    ==============================================================================
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait(0.1)
    LocalPlayer = Players.LocalPlayer
end

local PolarCombat = {}
PolarCombat.__index = PolarCombat

-- State & Configuration
PolarCombat.Enabled = false
PolarCombat.AutoBuso = true
PolarCombat.FastAttackDelay = 0
PolarCombat.HoverHeight = 16.5
PolarCombat.Combo = 1
PolarCombat.LastAttackTime = 0
PolarCombat.CurrentTarget = nil
PolarCombat.CurrentTargetPart = nil
PolarCombat.TargetHoverCFrame = nil
PolarCombat.IsBusyWithSkills = false
PolarCombat.AimTargetPos = nil
PolarCombat._busoInFlight = false
PolarCombat._lastBusoTryAt = 0
PolarCombat._commFCached = nil
PolarCombat._tapInFlight = setmetatable({}, { __mode = "k" })
PolarCombat._lastTapAt = setmetatable({}, { __mode = "k" })
PolarCombat._lastActivateAt = setmetatable({}, { __mode = "k" })
PolarCombat._clusterCache = nil
PolarCombat._lastAtkMeleeScan = 0

local ALLOW_PROP_OPTS = { allowAnyBasePart = true }
local DEFAULT_VISUAL_COOLDOWN = 0.12
local CLUSTER_CACHE_TTL = 0.035
local FRUIT_TAP_INTERVAL = 0.035
local WeaponDataModule = nil
local weaponFrontHitsCache = {}

-- Remotes & Modules Resolution
local NetModule = ReplicatedStorage:WaitForChild("Modules", 5) and ReplicatedStorage.Modules:WaitForChild("Net", 5)
local Net = NetModule and require(NetModule)
local RegisterAttack = Net and Net:RemoteEvent("RegisterAttack")
local RegisterHit = Net and Net:RemoteEvent("RegisterHit", true)
local GlobalModule = nil
pcall(function()
    local requireModule = require :: any
    GlobalModule = requireModule(ReplicatedStorage:WaitForChild("Global", 5))
end)

local MouseModule = nil
pcall(function()
    local requireModule = require :: any
    MouseModule = requireModule(ReplicatedStorage:WaitForChild("Mouse", 5))
end)

local atkMeleeCached = nil
pcall(function()
    if filtergc then
        atkMeleeCached = filtergc("function", {Name = "attackMelee"}, true)
    end
end)

local function needsFrontPitch(tool)
    if not tool then return false end
    local wName = tool:GetAttribute("WeaponName") or tool.Name
    local cached = weaponFrontHitsCache[wName]
    if cached ~= nil then return cached end
    if not WeaponDataModule then
        local mods = ReplicatedStorage:FindFirstChild("Modules")
        local wdInst = mods and mods:FindFirstChild("WeaponData")
        if wdInst then
            local ok, m = pcall(require, wdInst)
            if ok and type(m) == "table" then
                WeaponDataModule = m
            end
        end
    end
    local needs = false
    if WeaponDataModule then
        local pure = string.lower((string.gsub(wName, "%s", "")))
        local wd = WeaponDataModule[wName] or WeaponDataModule[pure]
        if wd and wd.ValidateFrontHits == true then
            needs = true
        end
    end
    weaponFrontHitsCache[wName] = needs
    return needs
end

local function setMouseModuleTarget(aimPos, targetPart)
    MouseModule.Hit = CFrame.new(aimPos)
    MouseModule.Target = targetPart
end

-- Whitelist Limbs (Blox Fruits CombatUtil u124 Table + ModelHitbox for SeaBeasts/M1HitRegistry)
local VALID_LIMBS = {
    "Head", "UpperTorso", "ModelHitbox", "RightUpperArm", "LeftUpperArm",
    "RightLowerArm", "LeftLowerArm", "RightHand", "LeftHand",
    "LowerTorso", "RightUpperLeg", "LeftUpperLeg"
}

-- Resolve valid hit part strictly matching u124 (plus ModelHitbox for SeaBeasts/M1HitRegistry)
function PolarCombat:GetValidHitPart(mob, opts)
    if not mob or not mob.Parent then return nil end
    if mob:IsA("BasePart") then return mob end
    local head = mob:FindFirstChild("Head")
    if head and head:IsA("BasePart") then return head end
    local upperTorso = mob:FindFirstChild("UpperTorso")
    if upperTorso and upperTorso:IsA("BasePart") then return upperTorso end
    local modelHb = mob:FindFirstChild("ModelHitbox", true)
    if modelHb and modelHb:IsA("BasePart") then return modelHb end
    for _, limbName in ipairs(VALID_LIMBS) do
        local limb = mob:FindFirstChild(limbName)
        if limb and limb:IsA("BasePart") then return limb end
    end
    local hrp = mob:FindFirstChild("HumanoidRootPart")
    if hrp then return hrp end
    if opts and opts.allowAnyBasePart then
        if mob:IsA("Model") and mob.PrimaryPart then return mob.PrimaryPart end
        return mob:FindFirstChildWhichIsA("BasePart", true)
    end
    return nil
end

-- Silent Aim (does not hijack or move user camera)
-- opts.preservePitch (bool): aims full 3D CFrame pitch at targetPart (fixes ValidateFrontHits=true on Sanguine Art & Divine Art!)
function PolarCombat:SetAimTarget(targetPart, opts)
    if not targetPart then
        self.AimTargetPos = nil
        return
    end
    local aimPos = targetPart.Position
    self.AimTargetPos = aimPos

    if MouseModule and type(MouseModule) == "table" then
        pcall(setMouseModuleTarget, aimPos, targetPart)
    end

    local char = LocalPlayer.Character
    local tool = char and char:FindFirstChildOfClass("Tool")
    if tool then
        local mousePosVal = tool:FindFirstChild("MousePos")
        if mousePosVal and mousePosVal:IsA("Vector3Value") then
            mousePosVal.Value = aimPos
        end
    end

    local root = char and char:FindFirstChild("HumanoidRootPart")
    if root then
        if (opts and opts.preservePitch) or needsFrontPitch(tool) then
            if (aimPos - root.Position).Magnitude > 0.25 then
                root.CFrame = CFrame.lookAt(root.Position, aimPos)
            end
        else
            root.CFrame = CFrame.lookAt(root.Position, Vector3.new(aimPos.X, root.Position.Y, aimPos.Z))
        end
    end
end

-- Clear Blox Fruits client debounce and internal cooldown locks
function PolarCombat:ResetDebounces()
    if GlobalModule then
        GlobalModule.tapCooldown = 0
        GlobalModule.busy = nil
        GlobalModule.castTimer = 0
    end
    if not atkMeleeCached and filtergc then
        local now = os.clock()
        if (now - (self._lastAtkMeleeScan or 0)) >= 2.0 then
            self._lastAtkMeleeScan = now
            local filter = filtergc :: any
            local ok, fn = pcall(function() return filter("function", {Name = "attackMelee"}, true) end)
            if ok and fn then
                atkMeleeCached = fn
            end
        end
    end
    if atkMeleeCached then
        pcall(debug.setupvalue, atkMeleeCached, 2, false)
    end
end

-- ==============================================================================
-- UNIFIED PLAYER HOVER ANCHOR & ANTI-FALL ENGINE
-- ==============================================================================
local hoverPlatform = nil
local hoverVelocity = nil
local LEGACY_HOVER_NAMES = {
    Polar_PlayerHover = true,
    PolarHoverAnchor = true,
    Polar_TreeFarmHover = true,
    Polar_MovementStabilizer = true,
}

PolarCombat._hoverOwner = nil

local function cleanupLegacyHoverBVs(root)
    if not root then return end
    for _, ch in ipairs(root:GetChildren()) do
        if ch:IsA("BodyVelocity") and LEGACY_HOVER_NAMES[ch.Name] then
            pcall(function() ch:Destroy() end)
        end
    end
end

local function combatContextCurrent(opts)
    local ctx = type(opts) == "table" and opts.context or nil
    if ctx then
        return type(ctx.IsCurrent) == "function" and ctx:IsCurrent() == true
            and (type(ctx.Owns) ~= "function" or ctx:Owns("combat") == true)
    end
    local owner = type(opts) == "table" and opts.owner or nil
    local forge = getgenv().Polar and getgenv().Polar.Forge or getgenv().PolarForge
    local ownerTask = owner and forge and forge.Tasks and forge.Tasks[owner]
    if ownerTask and type(forge.Owns) == "function" then
        return forge:Owns(owner, "combat") == true
    end
    return true
end

-- Owner-scoped NPC clustering. Combat owns selection, temporary physics changes,
-- stabilization, and restoration so consumers only describe their target policy.
PolarCombat._mobClusterOwners = PolarCombat._mobClusterOwners or {}
PolarCombat._mobClusterStates = PolarCombat._mobClusterStates or setmetatable({}, { __mode = "k" })

local function isClusterMobOwned(hrp)
    if not hrp or not hrp.Parent then return false end
    if type(isnetworkowner) == "function" then
        local ok, owned = pcall(isnetworkowner, hrp)
        if ok then return owned == true end
    end
    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    return root ~= nil and (hrp.Position - root.Position).Magnitude <= 35
end

local function clusterNameMatches(mobName, targetName, matcher)
    if type(matcher) == "function" then
        local ok, matches = pcall(matcher, mobName, targetName)
        return ok and matches == true
    end
    local lowerMob = string.lower(tostring(mobName or ""))
    if type(targetName) == "table" then
        for _, needle in ipairs(targetName) do
            needle = string.lower(tostring(needle or ""))
            if needle ~= "" and string.find(lowerMob, needle, 1, true) then return true end
        end
        return false
    end
    local lowerTarget = string.lower(tostring(targetName or ""))
    return lowerTarget ~= "" and string.find(lowerMob, lowerTarget, 1, true) ~= nil
end

local function saveClusterMobState(mob, hum)
    local record = PolarCombat._mobClusterStates[mob]
    if record then return record end
    record = { hum = hum, owners = {}, parts = {} }
    if hum then
        record.walkSpeed = hum.WalkSpeed
        record.jumpPower = hum.JumpPower
        record.jumpHeight = hum.JumpHeight
        record.useJumpPower = hum.UseJumpPower
    end
    for _, part in ipairs(mob:GetDescendants()) do
        if part:IsA("BasePart") then
            record.parts[part] = {
                canCollide = part.CanCollide,
                canTouch = part.CanTouch,
                canQuery = part.CanQuery,
            }
        end
    end
    PolarCombat._mobClusterStates[mob] = record
    return record
end

local function restoreClusterMobState(mob)
    local record = PolarCombat._mobClusterStates[mob]
    PolarCombat._mobClusterStates[mob] = nil
    if not record or not mob or not mob.Parent then return end
    local hum = record.hum
    if hum and hum.Parent then
        pcall(function()
            if record.walkSpeed ~= nil then hum.WalkSpeed = record.walkSpeed end
            if record.useJumpPower ~= nil then hum.UseJumpPower = record.useJumpPower end
            if record.jumpPower ~= nil then hum.JumpPower = record.jumpPower end
            if record.jumpHeight ~= nil then hum.JumpHeight = record.jumpHeight end
        end)
    end
    for part, state in pairs(record.parts or {}) do
        if part and part.Parent then
            pcall(function()
                part.CanCollide = state.canCollide
                part.CanTouch = state.canTouch
                part.CanQuery = state.canQuery
            end)
        end
    end
end

local function releaseClusterMobOwner(owner, mob)
    local ownerState = PolarCombat._mobClusterOwners[owner]
    if not ownerState then return false end
    local record = PolarCombat._mobClusterStates[mob]
    ownerState.mobs[mob] = nil
    if record then
        record.owners[owner] = nil
        if next(record.owners) == nil then restoreClusterMobState(mob) end
    end
    if next(ownerState.mobs) == nil then PolarCombat._mobClusterOwners[owner] = nil end
    return true
end

local function lockClusterMob(owner, mob, hum)
    local record = saveClusterMobState(mob, hum)
    record.owners[owner] = true
    for _, part in ipairs(mob:GetDescendants()) do
        if part:IsA("BasePart") then
            if record.parts[part] == nil then
                record.parts[part] = {
                    canCollide = part.CanCollide,
                    canTouch = part.CanTouch,
                    canQuery = part.CanQuery,
                }
            end
            part.CanCollide = false
            part.CanTouch = true
            part.CanQuery = true
        end
    end
    if hum then
        hum.WalkSpeed = 0
        hum.JumpPower = 0
    end
end

local function clusterOwnerStillActive(owner)
    local forge = getgenv().Polar and getgenv().Polar.Forge or getgenv().PolarForge
    local taskObj = forge and forge.Tasks and forge.Tasks[owner]
    if not taskObj then return true end
    return type(forge.Owns) == "function" and forge:Owns(owner, "combat") == true
end

function PolarCombat:ReleaseMobCluster(owner, mob)
    if type(owner) ~= "string" or owner == "" then return false end
    if mob then return releaseClusterMobOwner(owner, mob) end
    local ownerState = self._mobClusterOwners[owner]
    if not ownerState then return false end
    local mobs = {}
    for trackedMob in pairs(ownerState.mobs) do mobs[#mobs + 1] = trackedMob end
    for _, trackedMob in ipairs(mobs) do releaseClusterMobOwner(owner, trackedMob) end
    self._mobClusterOwners[owner] = nil
    return true
end

function PolarCombat:ReleaseAllMobClusters()
    local owners = {}
    for owner in pairs(self._mobClusterOwners) do owners[#owners + 1] = owner end
    for _, owner in ipairs(owners) do self:ReleaseMobCluster(owner) end
    return #owners
end

function PolarCombat:ClusterMobs(pivotPos, targetMobName, opts)
    opts = type(opts) == "table" and opts or {}
    local owner = tostring(opts.owner or "combat")
    if not pivotPos or targetMobName == nil or not combatContextCurrent(opts) then
        self:ReleaseMobCluster(owner)
        return {}
    end
    if type(opts.isActive) == "function" then
        local ok, active = pcall(opts.isActive)
        if not ok or active ~= true then
            self:ReleaseMobCluster(owner)
            return {}
        end
    end

    if opts.expandSimulationRadius == true then
        pcall(function()
            local setSimulationRadius = getgenv().setsimulationradius
            if type(setSimulationRadius) == "function" then setSimulationRadius(math.huge, math.huge) end
            if type(sethiddenproperty) == "function" and LocalPlayer then
                sethiddenproperty(LocalPlayer, "SimulationRadius", 2000)
                sethiddenproperty(LocalPlayer, "MaxSimulationRadius", 3000)
            end
        end)
    end

    local cluster = {}
    local seen = {}
    local maxTotal = math.clamp(math.floor(tonumber(opts.maxTotal) or 4), 1, 8)
    local radius = math.max(0, tonumber(opts.radius) or 250)
    local yTolerance = math.max(0, tonumber(opts.yTolerance) or 45)
    local now = os.clock()
    local function tryAdd(mob, requireName)
        if #cluster >= maxTotal or not mob or seen[mob] or not mob.Parent or not mob:IsA("Model") then return end
        if requireName and not clusterNameMatches(mob.Name, targetMobName, opts.matches) then return end
        if type(opts.excludeUntil) == "table" and (tonumber(opts.excludeUntil[mob]) or 0) > now then return end
        local hum = mob:FindFirstChildOfClass("Humanoid")
        local root = mob:FindFirstChild("HumanoidRootPart")
        if not hum or hum.Health <= 0 or not root or not isClusterMobOwned(root) then return end
        local offset = root.Position - pivotPos
        if math.abs(offset.Y) > yTolerance or offset.Magnitude > radius then return end
        seen[mob] = true
        cluster[#cluster + 1] = mob
    end

    if opts.primaryTarget then tryAdd(opts.primaryTarget, false) end
    if opts.bring ~= false and #cluster < maxTotal then
        local enemies = workspace:FindFirstChild("Enemies")
        if enemies then
            for _, mob in ipairs(enemies:GetChildren()) do
                tryAdd(mob, true)
                if #cluster >= maxTotal then break end
            end
        end
    end

    if #cluster == 0 then
        self:ReleaseMobCluster(owner)
        return cluster
    end

    local ownerState = self._mobClusterOwners[owner]
    if not ownerState then ownerState = { mobs = {} }; self._mobClusterOwners[owner] = ownerState end
    ownerState.center = pivotPos
    ownerState.mobs = ownerState.mobs or {}
    ownerState.lastUpdate = now
    local nextSet = {}
    for _, mob in ipairs(cluster) do nextSet[mob] = true end
    local stale = {}
    for trackedMob in pairs(ownerState.mobs) do
        if not nextSet[trackedMob] then stale[#stale + 1] = trackedMob end
    end
    for _, trackedMob in ipairs(stale) do releaseClusterMobOwner(owner, trackedMob) end
    ownerState = self._mobClusterOwners[owner] or { mobs = {} }
    ownerState.center = pivotPos
    ownerState.options = {
        radius = radius,
        yTolerance = yTolerance,
        maxTotal = maxTotal,
        offsetRadius = math.clamp(tonumber(opts.offsetRadius) or 0.75, 0, 4),
        idleTimeout = math.clamp(tonumber(opts.idleTimeout) or 1, 0.25, 5),
        isActive = opts.isActive,
    }
    ownerState.mobs = ownerState.mobs or {}
    self._mobClusterOwners[owner] = ownerState
    for _, mob in ipairs(cluster) do
        ownerState.mobs[mob] = true
        local hum = mob:FindFirstChildOfClass("Humanoid")
        lockClusterMob(owner, mob, hum)
    end
    return cluster
end

local function stabilizeOwnedMobClusters()
    local releaseOwners = {}
    for owner, ownerState in pairs(PolarCombat._mobClusterOwners) do
        local options = ownerState.options or {}
        local active = clusterOwnerStillActive(owner)
            and (os.clock() - (ownerState.lastUpdate or 0)) <= (options.idleTimeout or 1)
        if active and type(options.isActive) == "function" then
            local ok, result = pcall(options.isActive)
            active = ok and result == true
        end
        if not active then
            releaseOwners[#releaseOwners + 1] = owner
        else
            local live = {}
            for mob in pairs(ownerState.mobs) do
                local hum = mob and mob.Parent and mob:FindFirstChildOfClass("Humanoid")
                local root = mob and mob.Parent and mob:FindFirstChild("HumanoidRootPart")
                if hum and hum.Health > 0 and root and isClusterMobOwned(root) then
                    live[#live + 1] = mob
                else
                    releaseClusterMobOwner(owner, mob)
                end
            end
            local center = ownerState.center
            local count = #live
            if center and count > 0 then
                for i, mob in ipairs(live) do
                    local hum = mob:FindFirstChildOfClass("Humanoid")
                    local root = mob:FindFirstChild("HumanoidRootPart")
                    if hum and root then
                        for _, child in ipairs(root:GetChildren()) do
                            if child:IsA("BodyVelocity") or child:IsA("BodyPosition") or child:IsA("BodyGyro")
                                or child:IsA("BodyThrust") or child:IsA("LinearVelocity") or child:IsA("VectorForce")
                                or child:IsA("AlignPosition") or child:IsA("AlignOrientation") then
                                pcall(function() child:Destroy() end)
                            end
                        end
                        root.AssemblyLinearVelocity = Vector3.zero
                        root.AssemblyAngularVelocity = Vector3.zero
                        local angle = (i - 1) * (2 * math.pi / count)
                        local spread = (count > 1) and (options.offsetRadius or 0.75) or 0
                        local offset = Vector3.new(math.cos(angle) * spread, 0, math.sin(angle) * spread)
                        root.CFrame = CFrame.new(center + offset)
                        lockClusterMob(owner, mob, hum)
                        pcall(function()
                            local state = hum:GetState()
                            if state == Enum.HumanoidStateType.FallingDown or state == Enum.HumanoidStateType.Ragdoll
                                or state == Enum.HumanoidStateType.Freefall then
                                hum:ChangeState(Enum.HumanoidStateType.RunningNoPhysics)
                            end
                        end)
                    end
                end
            end
        end
    end
    for _, owner in ipairs(releaseOwners) do PolarCombat:ReleaseMobCluster(owner) end
end

-- AcquireHover(root, opts): unica BodyVelocity del jugador compartida entre modulos
--   opts.owner (string): etiqueta del modulo dueno ("core_farm", "mastery", "tree_farm", "sea3", "combat")
--   opts.maxForce (Vector3): por defecto 1e9
--   opts.velocity (Vector3): por defecto Vector3.zero
--   opts.preventFallState (bool): cambia Freefall/FallingDown/Ragdoll a RunningNoPhysics
function PolarCombat:AcquireHover(root, opts)
    opts = type(opts) == "table" and opts or {}
    if not combatContextCurrent(opts) then
        self:ReleaseHover(opts.owner)
        return nil
    end
    if not root or not root.Parent then
        self:ReleaseHover(opts.owner)
        return nil
    end

    cleanupLegacyHoverBVs(root)

    if not hoverVelocity or hoverVelocity.Parent ~= root then
        if hoverVelocity then pcall(function() hoverVelocity:Destroy() end) end
        hoverVelocity = Instance.new("BodyVelocity")
        hoverVelocity.Name = "PolarCombatHoverAnchor"
        hoverVelocity.Parent = root
    end
    hoverVelocity.MaxForce = opts.maxForce or Vector3.new(1e9, 1e9, 1e9)
    hoverVelocity.Velocity = opts.velocity or Vector3.zero
    self._hoverOwner = opts.owner or self._hoverOwner or "combat"

    if opts.preventFallState then
        local char = root.Parent
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if hum then
            pcall(function()
                local st = hum:GetState()
                if st == Enum.HumanoidStateType.Freefall or st == Enum.HumanoidStateType.FallingDown or st == Enum.HumanoidStateType.Ragdoll then
                    hum:ChangeState(Enum.HumanoidStateType.RunningNoPhysics)
                end
            end)
        end
    end

    return hoverVelocity
end

function PolarCombat:MaintainHover(targetRoot, height, opts)
    opts = type(opts) == "table" and opts or {}
    if not combatContextCurrent(opts) then
        self:ReleaseHover(opts.owner)
        return false
    end
    height = height or self.HoverHeight or 16.5
    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not root or not hum or hum.Health <= 0 or not targetRoot or not targetRoot.Parent then
        self:ReleaseHover(opts.owner)
        return
    end

    local targetPos = targetRoot.Position
    local hoverPos = targetPos + Vector3.new(0, height, 0)
    self.TargetHoverCFrame = CFrame.lookAt(hoverPos, targetPos)

    -- 1. Anti-Fall Invisible Anchored Platform (3.5 studs below player root)
    if opts.usePlatform ~= false then
        if not hoverPlatform or not hoverPlatform.Parent then
            if hoverPlatform then pcall(function() hoverPlatform:Destroy() end) end
            hoverPlatform = Instance.new("Part")
            hoverPlatform.Name = "PolarCombatHoverPlatform"
            hoverPlatform.Size = Vector3.new(14, 1, 14)
            hoverPlatform.Transparency = 1
            hoverPlatform.Anchored = true
            hoverPlatform.CanCollide = true
            hoverPlatform.Parent = workspace
        end
        hoverPlatform.CFrame = self.TargetHoverCFrame * CFrame.new(0, -3.5, 0)
    elseif hoverPlatform then
        pcall(function() hoverPlatform:Destroy() end)
        hoverPlatform = nil
    end

    -- 2. Unified Anti-Drop BodyVelocity Anchor
    self:AcquireHover(root, {
        owner = opts.owner or "combat",
        preventFallState = opts.preventFallState,
    })

    -- Direct CFrame lock with zero velocity
    local snapDist = tonumber(opts.snapDist) or 15
    local dist = (root.Position - hoverPos).Magnitude
    if dist > snapDist then
        local Polar = getgenv().Polar
        if Polar and Polar.Teleport and type(Polar.Teleport.To) == "function" then
            Polar.Teleport:To(self.TargetHoverCFrame, {
                context = opts.context,
                owner = opts.owner,
                snapDist = snapDist,
            })
        else
            root.CFrame = self.TargetHoverCFrame
        end
    else
        root.CFrame = self.TargetHoverCFrame
        root.AssemblyLinearVelocity = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
    end
    return combatContextCurrent(opts)
end

function PolarCombat:ReleaseHover(owner)
    if owner and self._hoverOwner and self._hoverOwner ~= owner then
        return false
    end
    self._hoverOwner = nil
    self.TargetHoverCFrame = nil
    if hoverVelocity then
        pcall(function() hoverVelocity:Destroy() end)
        hoverVelocity = nil
    end
    if hoverPlatform then
        pcall(function() hoverPlatform:Destroy() end)
        hoverPlatform = nil
    end
    if not owner then
        local char = LocalPlayer.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        cleanupLegacyHoverBVs(root)
    end
    return true
end

-- ==============================================================================
-- PURE UNCONSTRAINED ATTACK DISPATCH (ZERO COMBATCONTROLLER RELIANCE)
-- ==============================================================================
local function resolveAttackCluster(self, targetMob, hitPart, hrpPos, aoeRange, opts)
    if opts.singleTarget then
        return { {targetMob, hitPart} }
    end

    local maxAoE = opts.maxAoE or 6
    local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
    if hrp and (hrp:FindFirstChild("Buddha") or hrp:FindFirstChild("Buddha2")) then
        maxAoE = math.max(maxAoE, 10)
    end

    local now = os.clock()
    local includeSeaBeasts = opts.includeSeaBeasts == true
    local cache = self._clusterCache
    if cache
        and (now - cache.at) < CLUSTER_CACHE_TTL
        and cache.targetMob == targetMob
        and cache.hitPart == hitPart
        and cache.range == aoeRange
        and cache.maxAoE == maxAoE
        and cache.includeSeaBeasts == includeSeaBeasts
        and cache.extraMobs == opts.extraMobs
    then
        local allAlive = true
        for i = 2, #cache.list do
            local pair = cache.list[i]
            local m, p = pair[1], pair[2]
            if not m or not m.Parent or not p or not p.Parent then
                allAlive = false
                break
            end
        end
        if allAlive then
            return cache.list
        end
    end

    local cluster = { {targetMob, hitPart} }
    local seen = { [targetMob] = true }

    local function tryAdd(otherMob, checkHp)
        if not otherMob or seen[otherMob] or not otherMob.Parent or not otherMob:IsA("Model") or #cluster >= maxAoE then
            return
        end
        local oHum = otherMob:FindFirstChildOfClass("Humanoid")
        local isDeadAttr = otherMob:GetAttribute("Act") == "Death"
        local alive = (not isDeadAttr) and ((not checkHp) or (oHum and oHum.Health > 0) or (not oHum and (tonumber(otherMob:GetAttribute("Health")) or 0) > 0))
        if alive then
            local oPart = self:GetValidHitPart(otherMob)
            if oPart and (oPart.Position - hrpPos).Magnitude <= aoeRange then
                seen[otherMob] = true
                cluster[#cluster + 1] = {otherMob, oPart}
            end
        end
    end

    if opts.extraMobs then
        for _, cMob in ipairs(opts.extraMobs) do
            tryAdd(cMob, true)
        end
    end

    local enemies = workspace:FindFirstChild("Enemies")
    if enemies then
        for _, otherMob in ipairs(enemies:GetChildren()) do
            tryAdd(otherMob, true)
        end
    end

    if includeSeaBeasts then
        local seaBeasts = workspace:FindFirstChild("SeaBeasts")
        if seaBeasts then
            for _, sb in ipairs(seaBeasts:GetChildren()) do
                tryAdd(sb, false)
            end
        end
    end

    self._clusterCache = {
        at = now,
        targetMob = targetMob,
        hitPart = hitPart,
        range = aoeRange,
        maxAoE = maxAoE,
        includeSeaBeasts = includeSeaBeasts,
        extraMobs = opts.extraMobs,
        list = cluster,
    }
    return cluster
end

local function dispatchServerHits(cd, combo, hitPart, cluster, skipRegisterAttack)
    if RegisterAttack and not skipRegisterAttack then
        RegisterAttack:FireServer(cd, combo)
    end
    if GlobalModule and GlobalModule.SendHitsToServer then
        GlobalModule.SendHitsToServer(hitPart, cluster)
    elseif RegisterHit then
        RegisterHit:FireServer(hitPart, cluster)
    end
end

local function fireFruitTapAsync(combat, remFunc, pos)
    pcall(remFunc.InvokeServer, remFunc, "TAP", nil, pos)
    combat._tapInFlight[remFunc] = nil
end

local function dispatchToolPulse(combat, tool, hitPart, isFruit, opts, now, hrp, hum, combo)
    local visualCd = opts.alwaysActivate and 0 or (opts.visualCooldown or DEFAULT_VISUAL_COOLDOWN)
    local allowVisual = (now - (combat._lastActivateAt[tool] or 0)) >= visualCd

    if isFruit then
        local pos = hitPart.Position
        local mousePos = tool:FindFirstChild("MousePos") or tool:FindFirstChild("Mouse")
        if mousePos and mousePos:IsA("Vector3Value") then
            mousePos.Value = pos
        end
        local leftClickRem = tool:FindFirstChild("LeftClickRemote")
        if leftClickRem and leftClickRem:IsA("RemoteEvent") then
            local dirVec = (pos - hrp.Position) * Vector3.new(1, 0, 1)
            local dirUnit
            if dirVec.Magnitude > 0.01 then
                dirUnit = dirVec.Unit
            else
                local lv = hrp.CFrame.LookVector * Vector3.new(1, 0, 1)
                dirUnit = (lv.Magnitude > 0.01) and lv.Unit or Vector3.new(0, 0, 1)
            end
            local isGrounded = hum.FloorMaterial ~= Enum.Material.Air
            leftClickRem:FireServer(dirUnit, combo or 1, isGrounded)
        end
        local remEvent = tool:FindFirstChild("RemoteEvent")
        if remEvent and remEvent:IsA("RemoteEvent") then
            remEvent:FireServer(pos)
        end
        local remFunc = tool:FindFirstChild("RemoteFunction") or tool:FindFirstChildWhichIsA("RemoteFunction")
        if remFunc then
            if opts.asyncFruitTap ~= false then
                -- Keep Fruit TAP invokes non-blocking and non-stacking under frame-rate combat loops
                if not combat._tapInFlight[remFunc] and (now - (combat._lastTapAt[remFunc] or 0)) >= FRUIT_TAP_INTERVAL then
                    combat._tapInFlight[remFunc] = true
                    combat._lastTapAt[remFunc] = now
                    task.spawn(fireFruitTapAsync, combat, remFunc, pos)
                end
            else
                remFunc:InvokeServer("TAP", nil, pos)
            end
        end
        if allowVisual then
            combat._lastActivateAt[tool] = now
            -- GlobalModule.casFunc blocks synchronously (~1.6s) during DevilFruit M1s; only run when explicitly requested
            if opts.runFruitCas == true and not opts.skipFruitCas and GlobalModule and GlobalModule.casFunc then
                local u15 = {
                    KeyCode = Enum.KeyCode.G,
                    UserInputState = Enum.UserInputState.Begin,
                    Position = UserInputService:GetMouseLocation(),
                    Changed = tool.Deactivated
                }
                GlobalModule.casFunc("DevilFruit", Enum.UserInputState.Begin, u15, Enum.KeyCode.G)
            end
            tool:Activate()
        end
    elseif allowVisual then
        combat._lastActivateAt[tool] = now
        if opts.useVirtualUser then
            local vu = game:GetService("VirtualUser")
            if vu then
                vu:CaptureController()
                vu:ClickButton1(Vector2.zero)
            end
        end
        tool:Activate()
    end
end

-- Activa automaticamente Buso Haki (Aura) sin bloquear el bucle de combate ni doble-togglearlo.
-- Verificado contra Blox Fruits Update 31 (Character.Aura + BusoEnabled/HasBuso):
--   - Propiedad: CollectionService:HasTag(char, "Buso")
--   - Activo:    char:FindFirstChild("HasBuso") ~= nil o char:GetAttribute("BusoEnabled") == true
--   - Remote:    ReplicatedStorage.Remotes.CommF_:InvokeServer("Buso")
function PolarCombat:EnsureBuso(char, opts)
    opts = type(opts) == "table" and opts or {}
    if not combatContextCurrent(opts) then return false end
    if self.AutoBuso == false then return false end
    local env = (type(getgenv) == "function" and getgenv()) or _G
    if env and env.PolarAutoBusoEnabled == false then return false end

    char = char or LocalPlayer.Character
    if not char or not char.Parent then return false end
    if char:FindFirstChild("HasBuso") ~= nil or char:GetAttribute("BusoEnabled") == true then
        return true
    end

    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then return false end

    -- No disparar durante animacion bloqueada (Busy), esperar al siguiente tick libre
    local busy = char:FindFirstChild("Busy")
    if busy and busy:IsA("ValueBase") and busy.Value == true then
        return false
    end

    local okOwn, ownsBuso = pcall(CollectionService.HasTag, CollectionService, char, "Buso")
    if not (okOwn and ownsBuso == true) then return false end

    local now = os.clock()
    if self._busoInFlight or (now - (self._lastBusoTryAt or 0)) < 1.5 then
        return false
    end

    local commF = self._commFCached
    if not commF or not commF.Parent then
        local remotes = ReplicatedStorage:FindFirstChild("Remotes")
        commF = remotes and remotes:FindFirstChild("CommF_")
        self._commFCached = commF
    end
    if not commF then return false end

    self._busoInFlight = true
    self._lastBusoTryAt = now
    task.spawn(function()
        pcall(function()
            if combatContextCurrent(opts) and char.Parent
                and char:FindFirstChild("HasBuso") == nil and char:GetAttribute("BusoEnabled") ~= true then
                commF:InvokeServer("Buso")
            end
        end)
        self._busoInFlight = false
    end)
    return true
end

function PolarCombat:ExecuteAttack(targetMob, targetHitPart, opts)
    opts = type(opts) == "table" and opts or {}
    if not combatContextCurrent(opts) then return false end
    if not targetMob or not targetMob.Parent then return false end
    local char = LocalPlayer.Character
    if not char then return false end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hrp or not hum or hum.Health <= 0 then return false end

    -- Activar Buso Haki automaticamente al atacar si el jugador lo tiene y esta apagado
    if not opts.skipAutoBuso then
        self:EnsureBuso(char, opts)
    end

    local tool = char:FindFirstChildOfClass("Tool")
    if not tool then return false end

    local now = os.clock()
    if opts.minCooldown and opts.minCooldown > 0 and (now - (self.LastAttackTime or 0)) < opts.minCooldown then
        return false
    end

    local hitPart = targetHitPart or self:GetValidHitPart(targetMob, opts.allowDeadOrProp and ALLOW_PROP_OPTS or nil)
    if not hitPart then return false end

    local aoeRange = opts.range or 55
    if opts.requireTargetInRange and (hitPart.Position - hrp.Position).Magnitude > aoeRange then
        return false
    end

    self.LastAttackTime = now

    -- 1. Silent aim at hit part (salvo que el llamador ya haya aplicado su propio aim)
    if not opts.noAim then
        self:SetAimTarget(hitPart, opts)
    end

    -- 2. Clear debounces
    self:ResetDebounces()

    -- 3. Check weapon category
    local isFruit = tool.ToolTip == "Blox Fruit" or tool:GetAttribute("WeaponType") == "Demon Fruit"

    -- 4. Advance attack combo without imposing an artificial swing cooldown floor
    self.Combo = ((self.Combo or 1) % 4) + 1
    local combo = opts.comboOverride or self.Combo
    local cd = (opts.attackCd ~= nil) and opts.attackCd or 0

    -- 5. Resolve AoE cluster (cached briefly to prevent per-frame Enemies traversal overhead)
    local cluster = resolveAttackCluster(self, targetMob, hitPart, hrp.Position, aoeRange, opts)

    -- 6. Dispatch Hits to Server through CombatUtil/Global session token v3 (every frame at max throughput)
    if not combatContextCurrent(opts) then return false end
    pcall(dispatchServerHits, cd, combo, hitPart, cluster, opts.skipRegisterAttack)

    -- 7. Trigger non-blocking Fruit TAP + smooth cosmetic Tool Activation
    pcall(dispatchToolPulse, self, tool, hitPart, isFruit, opts, now, hrp, hum, combo)

    return true
end

-- ==============================================================================
-- SKILL EXECUTION WITH DECIMAL SECOND HOLD TIMES
-- ==============================================================================
function PolarCombat:CastKey(key, holdSeconds, targetRoot, opts)
    opts = type(opts) == "table" and opts or {}
    if not combatContextCurrent(opts) then return false end
    local keyCode = Enum.KeyCode[key]
    if not keyCode then return false end

    if not opts.skipAutoBuso then
        self:EnsureBuso(LocalPlayer.Character)
    end

    local ok = pcall(function()
        local tPart = targetRoot or (self.CurrentTarget and self:GetValidHitPart(self.CurrentTarget))
        if tPart then
            self:SetAimTarget(tPart, opts)
        end

        if GlobalModule and type(GlobalModule.casFunc) == "function" then
            local ev = Instance.new("BindableEvent")
            local fakeInput = {
                UserInputState = Enum.UserInputState.Begin,
                KeyCode = keyCode,
                UserInputType = Enum.UserInputType.Keyboard,
                Changed = ev.Event
            }
            GlobalModule.casFunc("DevilFruit", Enum.UserInputState.Begin, fakeInput)
            task.wait(0.08)
            if not combatContextCurrent(opts) then
                fakeInput.UserInputState = Enum.UserInputState.End
                pcall(function() GlobalModule.casFunc("DevilFruit", Enum.UserInputState.End, fakeInput) end)
                ev:Destroy()
                return
            end

            local duration = math.min(holdSeconds or 0, 0.8)
            if GlobalModule.busy and duration > 0.08 then
                local startTime = os.clock()
                while (os.clock() - startTime) < duration and GlobalModule.busy and combatContextCurrent(opts) do
                    if targetRoot and targetRoot.Parent then
                        self:SetAimTarget(targetRoot, opts)
                        if not opts.noHover then
                            self:MaintainHover(targetRoot, self.HoverHeight, opts)
                        end
                    end
                    task.wait(0.05)
                end
            end

            fakeInput.UserInputState = Enum.UserInputState.End
            pcall(function() ev:Fire("UserInputState") end)
            pcall(function() GlobalModule.casFunc("DevilFruit", Enum.UserInputState.End, fakeInput) end)
            ev:Destroy()
        else
            VirtualInputManager:SendKeyEvent(true, keyCode, false, game)
            local duration = math.min(holdSeconds or 0, 0.8)
            if duration > 0 then
                local startTime = os.clock()
                while (os.clock() - startTime) < duration and combatContextCurrent(opts) do
                    if targetRoot and targetRoot.Parent then
                        self:SetAimTarget(targetRoot, opts)
                        if not opts.noHover then
                            self:MaintainHover(targetRoot, self.HoverHeight, opts)
                        end
                    end
                    task.wait(0.05)
                end
            else
                task.wait(0.05)
            end
            VirtualInputManager:SendKeyEvent(false, keyCode, false, game)
        end

        self:ResetDebounces()
    end)
    return ok and combatContextCurrent(opts)
end

-- Stepped collision disable during combat (disconnect previous connection on hot-reload)
if getgenv()._PolarCombatSteppedConn then
    pcall(function() getgenv()._PolarCombatSteppedConn:Disconnect() end)
    getgenv()._PolarCombatSteppedConn = nil
end
getgenv()._PolarCombatSteppedConn = RunService.Stepped:Connect(function()
    if PolarCombat.TargetHoverCFrame then
        local char = LocalPlayer.Character
        if char then
            for _, part in ipairs(char:GetDescendants()) do
                if part:IsA("BasePart") then
                    part.CanCollide = false
                end
            end
        end
    end
end)

if getgenv()._PolarCombatMobClusterConn then
    pcall(function() getgenv()._PolarCombatMobClusterConn:Disconnect() end)
    getgenv()._PolarCombatMobClusterConn = nil
end
getgenv()._PolarCombatMobClusterConn = RunService.Heartbeat:Connect(function()
    pcall(stabilizeOwnedMobClusters)
end)

-- Expose globally under Polar namespace
local Polar = getgenv().Polar or {}
getgenv().Polar = Polar
local previousCombat = Polar.Combat or getgenv().PolarCombat
if previousCombat and previousCombat ~= PolarCombat and type(previousCombat.ReleaseAllMobClusters) == "function" then
    pcall(previousCombat.ReleaseAllMobClusters, previousCombat)
end
Polar.Combat = PolarCombat
getgenv().PolarCombat = PolarCombat
if Polar.Forge and type(Polar.Forge.RegisterModule) == "function" then
    pcall(Polar.Forge.RegisterModule, Polar.Forge, "combat", PolarCombat, {
        "GetValidHitPart", "SetAimTarget", "ResetDebounces", "AcquireHover",
        "MaintainHover", "ReleaseHover", "EnsureBuso", "ExecuteAttack", "CastKey",
        "ClusterMobs", "ReleaseMobCluster", "ReleaseAllMobClusters",
    })
end

return PolarCombat
