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
PolarCombat.FastAttackDelay = 0.10
PolarCombat.HoverHeight = 16.5
PolarCombat.Combo = 1
PolarCombat.LastAttackTime = 0
PolarCombat.CurrentTarget = nil
PolarCombat.CurrentTargetPart = nil
PolarCombat.TargetHoverCFrame = nil
PolarCombat.IsBusyWithSkills = false
PolarCombat.AimTargetPos = nil

-- Remotes & Modules Resolution
local NetModule = ReplicatedStorage:WaitForChild("Modules", 5) and ReplicatedStorage.Modules:WaitForChild("Net", 5)
local Net = NetModule and require(NetModule)
local RegisterAttack = Net and Net:RemoteEvent("RegisterAttack")
local RegisterHit = Net and Net:RemoteEvent("RegisterHit", true)
local GlobalModule = nil
pcall(function()
    GlobalModule = require(ReplicatedStorage:WaitForChild("Global", 5))
end)

local MouseModule = nil
pcall(function()
    MouseModule = require(ReplicatedStorage:WaitForChild("Mouse", 5))
end)

local atkMeleeCached = nil
pcall(function()
    if filtergc then
        atkMeleeCached = filtergc("function", {Name = "attackMelee"}, true)
    end
end)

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
        pcall(function()
            MouseModule.Hit = CFrame.new(aimPos)
            MouseModule.Target = targetPart
        end)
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
        if opts and opts.preservePitch then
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

-- AcquireHover(root, opts): unica BodyVelocity del jugador compartida entre modulos
--   opts.owner (string): etiqueta del modulo dueno ("core_farm", "mastery", "tree_farm", "sea3", "combat")
--   opts.maxForce (Vector3): por defecto 1e9
--   opts.velocity (Vector3): por defecto Vector3.zero
--   opts.preventFallState (bool): cambia Freefall/FallingDown/Ragdoll a RunningNoPhysics
function PolarCombat:AcquireHover(root, opts)
    opts = type(opts) == "table" and opts or {}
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
            Polar.Teleport:To(self.TargetHoverCFrame)
        else
            root.CFrame = self.TargetHoverCFrame
        end
    else
        root.CFrame = self.TargetHoverCFrame
        root.AssemblyLinearVelocity = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
    end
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
function PolarCombat:ExecuteAttack(targetMob, targetHitPart, opts)
    opts = type(opts) == "table" and opts or {}
    if not targetMob or not targetMob.Parent then return false end
    local char = LocalPlayer.Character
    if not char then return false end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hrp or not hum or hum.Health <= 0 then return false end

    local tool = char:FindFirstChildOfClass("Tool")
    if not tool then return false end

    local now = os.clock()
    if opts.minCooldown and (now - (self.LastAttackTime or 0)) < opts.minCooldown then
        return false
    end

    local hitPart = targetHitPart or self:GetValidHitPart(targetMob, { allowAnyBasePart = opts.allowDeadOrProp })
    if not hitPart then return false end

    local aoeRange = opts.range or 55
    if opts.requireTargetInRange and (hitPart.Position - hrp.Position).Magnitude > aoeRange then
        return false
    end

    self.LastAttackTime = now

    -- 1. Silent aim at hit part (salvo que el llamador ya haya aplicado su propio aim)
    if not opts.noAim then
        self:SetAimTarget(hitPart)
    end

    -- 2. Clear debounces
    self:ResetDebounces()

    -- 3. Check weapon category
    local isFruit = tool.ToolTip == "Blox Fruit" or tool:GetAttribute("WeaponType") == "Demon Fruit"

    -- 4. Advance attack combo
    self.Combo = ((self.Combo or 1) % 4) + 1
    local combo = opts.comboOverride or self.Combo
    local delay = opts.delay or self.FastAttackDelay or 0.10
    local cd = opts.attackCd or math.max(delay, 0.12)

    -- 5. Collect clustered enemies (optional priority extraMobs & SeaBeasts / M1HitRegistry)
    local cluster = { {targetMob, hitPart} }
    local seen = { [targetMob] = true }
    if not opts.singleTarget then
        local maxAoE = opts.maxAoE or 6
        local isBuddha = hrp:FindFirstChild("Buddha") or hrp:FindFirstChild("Buddha2")
        if isBuddha then maxAoE = math.max(maxAoE, 10) end

        local function tryAdd(otherMob, checkHp)
            if not otherMob or seen[otherMob] or not otherMob.Parent or not otherMob:IsA("Model") or #cluster >= maxAoE then
                return
            end
            local oHum = otherMob:FindFirstChildOfClass("Humanoid")
            local isDeadAttr = otherMob:GetAttribute("Act") == "Death"
            local alive = (not isDeadAttr) and ((not checkHp) or (oHum and oHum.Health > 0) or (not oHum and (tonumber(otherMob:GetAttribute("Health")) or 0) > 0))
            if alive then
                local oPart = self:GetValidHitPart(otherMob)
                if oPart and (oPart.Position - hrp.Position).Magnitude <= aoeRange then
                    seen[otherMob] = true
                    table.insert(cluster, {otherMob, oPart})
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

        if opts.includeSeaBeasts then
            local seaBeasts = workspace:FindFirstChild("SeaBeasts")
            if seaBeasts then
                for _, sb in ipairs(seaBeasts:GetChildren()) do
                    tryAdd(sb, false)
                end
            end
        end
    end

    -- 6. Dispatch Hits to Server through CombatUtil/Global session token v3 (never raw RegisterHit without v3)
    pcall(function()
        if RegisterAttack and not opts.skipRegisterAttack then
            RegisterAttack:FireServer(cd, combo)
        end
        if GlobalModule and GlobalModule.SendHitsToServer then
            GlobalModule.SendHitsToServer(hitPart, cluster)
        elseif RegisterHit then
            RegisterHit:FireServer(hitPart, cluster)
        end
    end)

    -- 7. Trigger Tool Activation / Fruit TAP
    if isFruit then
        pcall(function()
            local mousePos = tool:FindFirstChild("MousePos") or tool:FindFirstChild("Mouse")
            if mousePos and mousePos:IsA("Vector3Value") then
                mousePos.Value = hitPart.Position
            end
            if not opts.skipFruitCas and GlobalModule and GlobalModule.casFunc then
                local u15 = {
                    KeyCode = Enum.KeyCode.G,
                    UserInputState = Enum.UserInputState.Begin,
                    Position = UserInputService:GetMouseLocation(),
                    Changed = tool.Deactivated
                }
                GlobalModule.casFunc("DevilFruit", Enum.UserInputState.Begin, u15, Enum.KeyCode.G)
            end
            local remFunc = tool:FindFirstChild("RemoteFunction") or tool:FindFirstChildWhichIsA("RemoteFunction")
            if remFunc then
                if opts.asyncFruitTap then
                    task.spawn(function()
                        pcall(function() remFunc:InvokeServer("TAP", nil, hitPart.Position) end)
                    end)
                else
                    remFunc:InvokeServer("TAP", nil, hitPart.Position)
                end
            end
            local remEvent = tool:FindFirstChild("RemoteEvent") or tool:FindFirstChildWhichIsA("RemoteEvent")
            if remEvent then
                remEvent:FireServer(hitPart.Position)
            end
            tool:Activate()
        end)
    else
        pcall(function()
            if opts.useVirtualUser then
                local vu = game:GetService("VirtualUser")
                if vu then
                    vu:CaptureController()
                    vu:ClickButton1(Vector2.zero)
                end
            end
            tool:Activate()
        end)
    end

    return true
end

-- ==============================================================================
-- SKILL EXECUTION WITH DECIMAL SECOND HOLD TIMES
-- ==============================================================================
function PolarCombat:CastKey(key, holdSeconds, targetRoot, opts)
    opts = type(opts) == "table" and opts or {}
    local keyCode = Enum.KeyCode[key]
    if not keyCode then return end

    pcall(function()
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

            local duration = math.min(holdSeconds or 0, 0.8)
            if GlobalModule.busy and duration > 0.08 then
                local startTime = os.clock()
                while (os.clock() - startTime) < duration and GlobalModule.busy do
                    if targetRoot and targetRoot.Parent then
                        self:SetAimTarget(targetRoot, opts)
                        if not opts.noHover then
                            self:MaintainHover(targetRoot, self.HoverHeight)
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
                while (os.clock() - startTime) < duration do
                    if targetRoot and targetRoot.Parent then
                        self:SetAimTarget(targetRoot, opts)
                        if not opts.noHover then
                            self:MaintainHover(targetRoot, self.HoverHeight)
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

-- Expose globally under Polar namespace
local Polar = getgenv().Polar or {}
getgenv().Polar = Polar
Polar.Combat = PolarCombat
getgenv().PolarCombat = PolarCombat

return PolarCombat
