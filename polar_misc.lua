--[[
    ==============================================================================
    POLAR HUB | MISC QoL, MOVEMENT V2 & VISUALS ENGINE (polar_misc.lua)
    Standalone, hot-reloadable module exposed globally via:
      - Polar.Misc / getgenv().PolarMisc

    Uses real Blox Fruits Update 31 mechanics:
      1. Movement V2      : dt-normalized Speed Boost (ServerSeated-safe), clean
                            Infinite Jump, reversible NoClip (restores CanCollide),
                            native WaterWalking attr + WaterBase-Plane collider,
                            DashLength / DashSpeed / SkyjumpBoost attr tuners
      2. FPS & Visuals    : 100% reversible Potato FPS Boost & Remove Fog/Bloom
                            (preserves Lighting MoonPhase / TrueClockTime attrs!),
                            Black AFK Screen with live telemetry, 3D Render toggle,
                            FPS Cap
      3. Account & Codes  : SetTeam2 ("Pirates"/"Marines"), Anti-AFK toggle,
                            Auto Rejoin on Kick, Rejoin Server, and Redeem remote
                            with safe Stat-Reset exclusion gate
    ==============================================================================
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local UserInputService = game:GetService("UserInputService")
local VirtualUser = game:GetService("VirtualUser")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait(0.1)
    LocalPlayer = Players.LocalPlayer
end

local Polar = getgenv().Polar or {}
getgenv().Polar = Polar

-- Hot-reload session guard & signal core.lua inline loops to yield
getgenv()._PolarMiscReplaced = true
if getgenv().PolarAntiAfkEnabled == nil then getgenv().PolarAntiAfkEnabled = true end
if getgenv().PolarAutoRejoinEnabled == nil then getgenv().PolarAutoRejoinEnabled = false end

local mySession = (tonumber(getgenv()._PolarMiscSessionId) or 0) + 1
getgenv()._PolarMiscSessionId = mySession

if type(getgenv()._PolarMiscCleanup) == "function" then
    pcall(getgenv()._PolarMiscCleanup)
end

local function isAlive()
    return getgenv()._PolarMiscSessionId == mySession
end

local Misc = {
    -- Movement
    WalkSpeed = 16,
    SpeedBoost = false,
    InfiniteJump = false,
    NoClip = false,
    WalkOnWater = false,
    DashBoostEnabled = false,
    DashLength = 1.5,
    DashSpeed = 1.5,
    SkyJumpEnabled = false,
    SkyJumpBoost = 1,
    -- Visuals
    FPSBoost = false,
    NoFog = false,
    BlackAFK = false,
    Disable3DRender = false,
    FPSCap = 120,
    -- Account / Codes
    AntiAFK = (getgenv().PolarAntiAfkEnabled ~= false),
    AutoRejoin = (getgenv().PolarAutoRejoinEnabled == true),
    TeamSwitchInFlight = false,
    IncludeResetCodes = false,
    CustomCode = "",
}

local _conns = {}
local _ui = {}
local _waterPart = nil
local _blackGui = nil
local _savedNoClip = {}
local _savedPostFx = {}
local _savedLighting = nil
local _savedTerrain = nil
local _savedBaseParts = {}
local _savedDecals = {}
local _savedParticles = {}
local _noclipWasOn = false

local function notify(title, msg, dur)
    if Polar and type(Polar.Notify) == "function" then
        Polar.Notify(title, msg, dur or 3)
    elseif getgenv().PolarUI and type(getgenv().PolarUI.Notify) == "function" then
        pcall(function()
            getgenv().PolarUI:Notify({ Title = title, Content = msg, Duration = dur or 3 })
        end)
    end
end

local function setPara(para, text)
    if not para then return end
    if para.SetDesc then pcall(function() para:SetDesc(text) end)
    elseif para.Set then pcall(function() para:Set(text) end) end
end

local function formatShort(n)
    n = tonumber(n) or 0
    if n >= 1e9 then return string.format("%.2fB", n / 1e9) end
    if n >= 1e6 then return string.format("%.2fM", n / 1e6) end
    if n >= 1e3 then return string.format("%.1fK", n / 1e3) end
    return tostring(math.floor(n))
end

local function clearTabSections(tab)
    if not tab then return end
    for _, col in ipairs({ tab.Col1, tab.Col2 }) do
        if col and typeof(col) == "Instance" then
            for _, ch in ipairs(col:GetChildren()) do
                if ch:IsA("GuiObject") then
                    pcall(function() ch:Destroy() end)
                end
            end
        end
    end
    tab.SectionCount = 0
    tab.CurrentSection = nil
end

local function getGuiParent()
    if type(gethui) == "function" then
        local ok, h = pcall(gethui)
        if ok and h then return h end
    end
    local okC, cg = pcall(function() return game:GetService("CoreGui") end)
    if okC and cg then return cg end
    return LocalPlayer:FindFirstChildOfClass("PlayerGui")
end

-- ==============================================================================
-- 1. MOVEMENT V2 (dt-normalized, ServerSeated-safe, reversible NoClip & U31 attrs)
-- ==============================================================================
local function isSeated(char, hum)
    if hum and hum.Sit then return true end
    if char and char:GetAttribute("ServerSeated") == true then return true end
    return false
end

local function restoreNoClipParts()
    for part, orig in pairs(_savedNoClip) do
        if part and part.Parent and part:IsA("BasePart") then
            pcall(function() part.CanCollide = orig end)
        end
    end
    table.clear(_savedNoClip)
end

local function applyDashAttributes(enabled)
    local char = LocalPlayer.Character
    if not char then return end
    if enabled then
        pcall(function()
            local len = math.clamp(tonumber(Misc.DashLength) or 1, 1, 4)
            local spd = math.clamp(tonumber(Misc.DashSpeed) or 1, 1, 3)
            char:SetAttribute("DashLength", len)
            char:SetAttribute("DashLengthAir", len)
            char:SetAttribute("DashLengthGround", len)
            char:SetAttribute("DashSpeed", spd)
        end)
    else
        pcall(function()
            char:SetAttribute("DashLength", 1)
            char:SetAttribute("DashLengthAir", 1)
            char:SetAttribute("DashLengthGround", 1)
            char:SetAttribute("DashSpeed", 1)
        end)
    end
end

local function applySkyJumpAttributes(enabled)
    local char = LocalPlayer.Character
    if not char then return end
    pcall(function()
        char:SetAttribute("SkyjumpBoost", enabled and math.clamp(tonumber(Misc.SkyJumpBoost) or 0, 0, 3) or 0)
    end)
end

local function setWaterWalkAttr(on)
    local char = LocalPlayer.Character
    if char then
        pcall(function() char:SetAttribute("WaterWalking", on == true) end)
    end
end

local function getSeaSurfaceY()
    local map = workspace:FindFirstChild("Map")
    local wb = map and map:FindFirstChild("WaterBase-Plane")
    if wb and wb:IsA("BasePart") then
        return wb.Position.Y + (wb.Size.Y * 0.5)
    end
    return -3.2
end

function Misc.ResetMovementAttrs()
    Misc.DashBoostEnabled = false
    Misc.SkyJumpEnabled = false
    Misc.WalkOnWater = false
    Misc.NoClip = false
    Misc.SpeedBoost = false
    applyDashAttributes(false)
    applySkyJumpAttributes(false)
    setWaterWalkAttr(false)
    restoreNoClipParts()
    if _waterPart then _waterPart:Destroy(); _waterPart = nil end
    notify("Movement", "Movement attributes reset.", 2.5)
end

table.insert(_conns, RunService.Heartbeat:Connect(function(dt)
    if not isAlive() then return end
    if not Misc.SpeedBoost then return end
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not char or not hum or hum.Health <= 0 or isSeated(char, hum) then return end
    local moveDir = hum.MoveDirection
    if moveDir.Magnitude > 0.01 then
        local extraSpeed = math.max(0, (tonumber(Misc.WalkSpeed) or 16) - 16)
        if extraSpeed > 0 then
            local stepDist = extraSpeed * math.min(dt, 0.08)
            char:TranslateBy(moveDir.Unit * stepDist)
        end
    end
end))

table.insert(_conns, UserInputService.JumpRequest:Connect(function()
    if not isAlive() or not Misc.InfiniteJump then return end
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if hum and hum.Health > 0 and not isSeated(char, hum) then
        hum:ChangeState(Enum.HumanoidStateType.Jumping)
    end
end))

table.insert(_conns, RunService.Stepped:Connect(function()
    if not isAlive() then return end
    if Misc.NoClip then
        _noclipWasOn = true
        local char = LocalPlayer.Character
        if char then
            for _, v in ipairs(char:GetChildren()) do
                if v:IsA("BasePart") then
                    if _savedNoClip[v] == nil then
                        _savedNoClip[v] = v.CanCollide
                    end
                    if v.CanCollide then
                        v.CanCollide = false
                    end
                end
            end
        end
    elseif _noclipWasOn then
        _noclipWasOn = false
        restoreNoClipParts()
    end
end))

table.insert(_conns, RunService.RenderStepped:Connect(function()
    if not isAlive() then return end
    if Misc.WalkOnWater then
        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if char and hrp and hum and not isSeated(char, hum) then
            setWaterWalkAttr(true)
            local surfY = getSeaSurfaceY()
            if hrp.Position.Y >= (surfY - 1.5) and hrp.AssemblyLinearVelocity.Y <= 0.5 then
                if not _waterPart or not _waterPart.Parent then
                    _waterPart = Instance.new("Part")
                    _waterPart.Name = "Polar_WaterFloor"
                    _waterPart.Size = Vector3.new(28, 1, 28)
                    _waterPart.Transparency = 1
                    _waterPart.Anchored = true
                    _waterPart.CanCollide = true
                    _waterPart.CanQuery = false
                    _waterPart.CanTouch = false
                    _waterPart.Parent = workspace
                end
                _waterPart.CFrame = CFrame.new(hrp.Position.X, surfY - 0.5, hrp.Position.Z)
            elseif _waterPart then
                _waterPart.CFrame = CFrame.new(0, -5000, 0)
            end
        end
    elseif _waterPart then
        setWaterWalkAttr(false)
        _waterPart:Destroy()
        _waterPart = nil
    end
end))

-- Re-apply chosen movement attrs cleanly on respawn
table.insert(_conns, LocalPlayer.CharacterAdded:Connect(function()
    task.wait(0.8)
    if not isAlive() then return end
    if Misc.DashBoostEnabled then applyDashAttributes(true) end
    if Misc.SkyJumpEnabled then applySkyJumpAttributes(true) end
    if Misc.WalkOnWater then setWaterWalkAttr(true) end
end))

-- ==============================================================================
-- 2. FPS BOOST, REMOVE FOG, BLACK AFK SCREEN, 3D RENDER (100% REVERSIBLE)
-- Never modifies Lighting attributes (MoonPhase / TrueClockTime / IsBlueMoon)!
-- ==============================================================================
local function snapshotLightingOnce()
    if _savedLighting then return end
    _savedLighting = {
        GlobalShadows = Lighting.GlobalShadows,
        FogEnd = Lighting.FogEnd,
        FogStart = Lighting.FogStart,
    }
    local terrain = workspace:FindFirstChildOfClass("Terrain")
    if terrain then
        _savedTerrain = {
            WaterWaveSize = terrain.WaterWaveSize,
            WaterWaveSpeed = terrain.WaterWaveSpeed,
            WaterReflectance = terrain.WaterReflectance,
            WaterTransparency = terrain.WaterTransparency,
        }
        pcall(function() _savedTerrain.Decoration = terrain.Decoration end)
    end
end

function Misc.SetNoFog(enabled)
    Misc.NoFog = (enabled == true)
    snapshotLightingOnce()
    if Misc.NoFog then
        pcall(function()
            Lighting.FogEnd = 1e6
            Lighting.FogStart = 1e5
        end)
        for _, ch in ipairs(Lighting:GetChildren()) do
            if ch:IsA("PostEffect") then
                if _savedPostFx[ch] == nil then _savedPostFx[ch] = ch.Enabled end
                pcall(function() ch.Enabled = false end)
            elseif ch:IsA("Atmosphere") then
                if _savedPostFx[ch] == nil then _savedPostFx[ch] = ch.Density end
                pcall(function() ch.Density = 0; ch.Haze = 0; ch.Glare = 0 end)
            end
        end
    else
        if _savedLighting then
            pcall(function()
                Lighting.FogEnd = _savedLighting.FogEnd
                Lighting.FogStart = _savedLighting.FogStart
            end)
        end
        for inst, orig in pairs(_savedPostFx) do
            if inst and inst.Parent then
                if inst:IsA("PostEffect") and type(orig) == "boolean" then
                    pcall(function() inst.Enabled = orig end)
                elseif inst:IsA("Atmosphere") and type(orig) == "number" then
                    pcall(function() inst.Density = orig end)
                end
            end
        end
        table.clear(_savedPostFx)
    end
end

function Misc.SetFPSBoost(enabled)
    Misc.FPSBoost = (enabled == true)
    snapshotLightingOnce()
    local terrain = workspace:FindFirstChildOfClass("Terrain")
    if Misc.FPSBoost then
        pcall(function() Lighting.GlobalShadows = false end)
        if terrain then
            pcall(function()
                terrain.WaterWaveSize = 0
                terrain.WaterWaveSpeed = 0
                terrain.WaterReflectance = 0
                terrain.WaterTransparency = 0
            end)
            pcall(function() terrain.Decoration = false end)
        end
        Misc.SetNoFog(true)
        local map = workspace:FindFirstChild("Map")
        if map then
            for _, d in ipairs(map:GetDescendants()) do
                if d:IsA("BasePart") then
                    if _savedBaseParts[d] == nil then
                        _savedBaseParts[d] = { Material = d.Material, CastShadow = d.CastShadow, Reflectance = d.Reflectance }
                    end
                    d.Material = Enum.Material.Plastic
                    d.CastShadow = false
                    d.Reflectance = 0
                elseif d:IsA("Decal") or d:IsA("Texture") then
                    if _savedDecals[d] == nil then _savedDecals[d] = d.Transparency end
                    d.Transparency = 1
                elseif d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Beam") or d:IsA("Fire") or d:IsA("Smoke") then
                    if _savedParticles[d] == nil then _savedParticles[d] = d.Enabled end
                    d.Enabled = false
                end
            end
        end
        notify("FPS Boost", "Potato mode enabled (reversible).", 2.5)
    else
        Misc.RestoreVisuals()
        notify("FPS Boost", "Visuals restored.", 2.5)
    end
end

function Misc.RestoreVisuals()
    Misc.FPSBoost = false
    Misc.SetNoFog(false)
    if _savedLighting then
        pcall(function() Lighting.GlobalShadows = _savedLighting.GlobalShadows end)
    end
    local terrain = workspace:FindFirstChildOfClass("Terrain")
    if terrain and _savedTerrain then
        pcall(function()
            terrain.WaterWaveSize = _savedTerrain.WaterWaveSize
            terrain.WaterWaveSpeed = _savedTerrain.WaterWaveSpeed
            terrain.WaterReflectance = _savedTerrain.WaterReflectance
            terrain.WaterTransparency = _savedTerrain.WaterTransparency
        end)
        if _savedTerrain.Decoration ~= nil then
            pcall(function() terrain.Decoration = _savedTerrain.Decoration end)
        end
    end
    for part, st in pairs(_savedBaseParts) do
        if part and part.Parent then
            pcall(function()
                part.Material = st.Material
                part.CastShadow = st.CastShadow
                part.Reflectance = st.Reflectance
            end)
        end
    end
    table.clear(_savedBaseParts)
    for dec, tr in pairs(_savedDecals) do
        if dec and dec.Parent then pcall(function() dec.Transparency = tr end) end
    end
    table.clear(_savedDecals)
    for p, en in pairs(_savedParticles) do
        if p and p.Parent then pcall(function() p.Enabled = en end) end
    end
    table.clear(_savedParticles)
    Misc.Set3DRenderDisabled(false)
    Misc.SetBlackAFK(false)
end

function Misc.Set3DRenderDisabled(disabled)
    Misc.Disable3DRender = (disabled == true)
    pcall(function()
        RunService:Set3dRenderingEnabled(not Misc.Disable3DRender)
    end)
end

function Misc.SetBlackAFK(enabled)
    Misc.BlackAFK = (enabled == true)
    if Misc.BlackAFK then
        if not _blackGui or not _blackGui.Parent then
            local sg = Instance.new("ScreenGui")
            sg.Name = "Polar_BlackAFK"
            sg.DisplayOrder = 9999
            sg.IgnoreGuiInset = true
            sg.ResetOnSpawn = false
            sg.Parent = getGuiParent()

            local bg = Instance.new("Frame")
            bg.Size = UDim2.new(1, 0, 1, 0)
            bg.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
            bg.BorderSizePixel = 0
            bg.Parent = sg

            local lbl = Instance.new("TextLabel")
            lbl.Name = "Info"
            lbl.AnchorPoint = Vector2.new(0.5, 0.5)
            lbl.Position = UDim2.new(0.5, 0, 0.46, 0)
            lbl.Size = UDim2.new(0.8, 0, 0, 80)
            lbl.BackgroundTransparency = 1
            lbl.Font = Enum.Font.SourceSansBold
            lbl.TextColor3 = Color3.fromRGB(248, 4, 46)
            lbl.TextSize = 24
            lbl.TextWrapped = true
            lbl.Text = "POLAR HUB AFK MODE"
            lbl.Parent = bg

            local sub = Instance.new("TextLabel")
            sub.Name = "Stats"
            sub.AnchorPoint = Vector2.new(0.5, 0.5)
            sub.Position = UDim2.new(0.5, 0, 0.54, 0)
            sub.Size = UDim2.new(0.8, 0, 0, 44)
            sub.BackgroundTransparency = 1
            sub.Font = Enum.Font.SourceSansSemibold
            sub.TextColor3 = Color3.fromRGB(220, 220, 220)
            sub.TextSize = 18
            sub.Text = ""
            sub.Parent = bg

            local exitBtn = Instance.new("TextButton")
            exitBtn.AnchorPoint = Vector2.new(0.5, 0.5)
            exitBtn.Position = UDim2.new(0.5, 0, 0.64, 0)
            exitBtn.Size = UDim2.new(0, 180, 0, 38)
            exitBtn.BackgroundColor3 = Color3.fromRGB(36, 10, 16)
            exitBtn.BorderSizePixel = 0
            exitBtn.Font = Enum.Font.SourceSansBold
            exitBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
            exitBtn.TextSize = 17
            exitBtn.Text = "Exit AFK Screen"
            exitBtn.Parent = bg
            local corner = Instance.new("UICorner")
            corner.CornerRadius = UDim.new(0, 8)
            corner.Parent = exitBtn
            local stroke = Instance.new("UIStroke")
            stroke.Color = Color3.fromRGB(248, 4, 46)
            stroke.Thickness = 1.5
            stroke.Parent = exitBtn
            exitBtn.MouseButton1Click:Connect(function()
                Misc.SetBlackAFK(false)
                if _ui.BlackToggle and _ui.BlackToggle.Set then
                    pcall(function() _ui.BlackToggle:Set(false, true) end)
                end
            end)

            _blackGui = sg
        end
        _blackGui.Enabled = true
    elseif _blackGui then
        _blackGui.Enabled = false
    end
end

function Misc.ApplyFPSCap(cap)
    cap = math.clamp(math.floor(tonumber(cap) or 120), 15, 240)
    Misc.FPSCap = cap
    if type(setfpscap) == "function" then
        pcall(setfpscap, cap)
        notify("FPS Cap", "Set to " .. tostring(cap) .. " FPS.", 2)
    else
        notify("FPS Cap", "setfpscap unavailable on executor.", 2.5)
    end
end

-- ==============================================================================
-- 3. ACCOUNT, TEAM SWITCH, ANTI-AFK, REJOIN & REAL CODE REDEEMER
-- ==============================================================================
local EXP_BELI_CODES = {
    "SUB2GAMERROBOT_EXP1",
    "EASTEREXP",
    "SUB2OFFICIALNOOBIE",
    "AXIORE",
    "BLUXXY",
    "ENYU_IS_PRO",
    "JCWK",
    "KITTGAMING",
    "SUB2CAPTAINMAUI",
    "THEGREATACE",
    "SUB2NOOBMASTER123",
    "SUB2DAIGROCK",
    "TantaiGaming",
    "StrawHatMaine",
    "Sub2Fer999",
    "FUDD10",
    "fudd10_V2",
    "BIGNEWS",
    "CHANDLER",
}

local RESET_CODES = {
    "KITT_RESET",
    "SUB2GAMERROBOT_RESET1",
    "Sub2UncleKizaru",
}

function Misc.SetTeam(teamName)
    if teamName ~= "Marines" and teamName ~= "Pirates" then
        notify("Team", "Equipo no valido.", 3)
        return false, "InvalidTeam"
    end
    if Misc.TeamSwitchInFlight then
        notify("Team", "Ya hay un cambio de equipo en curso.", 2.5)
        return false, "InFlight"
    end
    local currentTeam = LocalPlayer.Team and LocalPlayer.Team.Name or nil
    if currentTeam == teamName then
        notify("Team", "Ya estas en " .. teamName .. ".", 2.5)
        return true, "AlreadyOnTeam"
    end

    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    local CommF = remotes and remotes:FindFirstChild("CommF_")
    if not CommF or not CommF:IsA("RemoteFunction") then
        notify("Team", "CommF_ unavailable.", 3)
        return false, "RemoteUnavailable"
    end

    Misc.TeamSwitchInFlight = true
    local ok, res = pcall(function()
        return CommF:InvokeServer("SetTeam2", teamName)
    end)
    Misc.TeamSwitchInFlight = false
    if not ok then
        notify("Team", "El servidor rechazo el cambio: " .. tostring(res):sub(1, 80), 4)
        return false, res
    end
    if res ~= 0 then
        notify("Team", "El servidor no acepto el cambio de equipo.", 3.5)
        return false, res
    end

    local deadline = os.clock() + 3
    while isAlive() and os.clock() < deadline do
        local updatedTeam = LocalPlayer.Team and LocalPlayer.Team.Name or nil
        if updatedTeam == teamName then
            notify("Team", "Ahora estas en " .. teamName .. ".", 2.5)
            return true, res
        end
        task.wait(0.1)
    end

    local updatedTeam = LocalPlayer.Team and LocalPlayer.Team.Name or "None"
    notify("Team", updatedTeam == currentTeam
        and "Solicitud aceptada, pero el juego aun no cambio tu equipo. Prueba desde la seleccion de equipo."
        or ("Equipo actual: " .. updatedTeam .. "."), 5)
    return updatedTeam == teamName, res
end

function Misc.RedeemCode(code)
    local clean = tostring(code or ""):gsub("%s+", "")
    if clean == "" then
        notify("Codes", "Enter a code first.", 2.5)
        return false, "Empty"
    end
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    local redeem = remotes and remotes:FindFirstChild("Redeem")
    if not redeem or not redeem:IsA("RemoteFunction") then
        notify("Codes", "Redeem remote unavailable.", 3)
        return false, "NoRemote"
    end
    local ok, res = pcall(function()
        return redeem:InvokeServer(clean)
    end)
    local msg = ok and tostring(res or "OK") or ("Error: " .. tostring(res):sub(1, 40))
    return ok, msg
end

function Misc.RedeemAllCodes()
    local list = {}
    for _, c in ipairs(EXP_BELI_CODES) do table.insert(list, c) end
    if Misc.IncludeResetCodes then
        for _, c in ipairs(RESET_CODES) do table.insert(list, c) end
    end
    local okCount, alreadyCount, invalidCount = 0, 0, 0
    notify("Codes", "Redeeming " .. tostring(#list) .. " codes...", 3)
    for _, code in ipairs(list) do
        if not isAlive() then break end
        local ok, res = Misc.RedeemCode(code)
        local rl = string.lower(tostring(res or ""))
        if ok and (string.find(rl, "success", 1, true) or string.find(rl, "refund", 1, true) or string.find(rl, "reward", 1, true)) then
            okCount += 1
        elseif string.find(rl, "already", 1, true) then
            alreadyCount += 1
        else
            invalidCount += 1
        end
        task.wait(0.22)
    end
    local summary = string.format("Success: %d | Already: %d | Expired: %d", okCount, alreadyCount, invalidCount)
    setPara(_ui.ParaCodes, summary)
    notify("Codes", summary, 4)
    return summary
end

function Misc.GetAccountText()
    local team = LocalPlayer.Team and LocalPlayer.Team.Name or "None"
    local d = LocalPlayer:FindFirstChild("Data")
    local lvl = d and d:FindFirstChild("Level") and d.Level.Value or 0
    local beli = d and d:FindFirstChild("Beli") and d.Beli.Value or 0
    local frags = d and d:FindFirstChild("Fragments") and d.Fragments.Value or 0
    local race = d and d:FindFirstChild("Race") and d.Race.Value or "?"
    local fruit = d and d:FindFirstChild("DevilFruit") and d.DevilFruit.Value or "None"
    if fruit == "" then fruit = "None" end
    return string.format("Team: %s | Lv.%d | Race: %s\nBeli: $%s | Frags: %s\nFruit: %s", team, lvl, tostring(race), formatShort(beli), formatShort(frags), tostring(fruit))
end

-- Anti-AFK connection
table.insert(_conns, LocalPlayer.Idled:Connect(function()
    if not isAlive() or not Misc.AntiAFK then return end
    pcall(function()
        VirtualUser:CaptureController()
        VirtualUser:ClickButton2(Vector2.new())
    end)
end))

-- ==============================================================================
-- UI CONSTRUCTION (TabMisc -> MOVEMENT, FPS & VISUALS, ACCOUNT & CODES)
-- ==============================================================================
local function BuildUI()
    local TabMisc = Polar.TabMisc or getgenv().PolarTabMisc
    if not TabMisc then return end

    clearTabSections(TabMisc)

    -- Mini Card 1: MOVEMENT
    local SecMove = TabMisc:AddSection("Movement")
    SecMove:AddSlider({
        Name = "Walk Speed",
        Default = { Min = 16, Max = 350, Default = Misc.WalkSpeed },
        Callback = function(v) Misc.WalkSpeed = tonumber(v) or 16 end,
    })
    SecMove:AddToggle({
        Name = "Speed Boost",
        Default = Misc.SpeedBoost,
        Callback = function(v) Misc.SpeedBoost = (v == true) end,
    })
    SecMove:AddToggle({
        Name = "Infinite Jump",
        Default = Misc.InfiniteJump,
        Callback = function(v) Misc.InfiniteJump = (v == true) end,
    })
    SecMove:AddToggle({
        Name = "NoClip",
        Default = Misc.NoClip,
        Callback = function(v)
            Misc.NoClip = (v == true)
            if not Misc.NoClip then restoreNoClipParts() end
        end,
    })
    SecMove:AddToggle({
        Name = "Walk on Water",
        Default = Misc.WalkOnWater,
        Callback = function(v)
            Misc.WalkOnWater = (v == true)
            if not Misc.WalkOnWater then setWaterWalkAttr(false) end
        end,
    })
    SecMove:AddSlider({
        Name = "Dash Length",
        Default = { Min = 1, Max = 4, Default = Misc.DashLength },
        Step = 0.5,
        Callback = function(v)
            Misc.DashLength = tonumber(v) or 1
            if Misc.DashBoostEnabled then applyDashAttributes(true) end
        end,
    })
    SecMove:AddSlider({
        Name = "Dash Speed",
        Default = { Min = 1, Max = 3, Default = Misc.DashSpeed },
        Step = 0.25,
        Callback = function(v)
            Misc.DashSpeed = tonumber(v) or 1
            if Misc.DashBoostEnabled then applyDashAttributes(true) end
        end,
    })
    SecMove:AddToggle({
        Name = "Boost Dash Attr",
        Default = Misc.DashBoostEnabled,
        Callback = function(v)
            Misc.DashBoostEnabled = (v == true)
            applyDashAttributes(Misc.DashBoostEnabled)
        end,
    })
    SecMove:AddSlider({
        Name = "Sky Jump Boost",
        Default = { Min = 0, Max = 3, Default = Misc.SkyJumpBoost },
        Step = 1,
        Callback = function(v)
            Misc.SkyJumpBoost = tonumber(v) or 0
            if Misc.SkyJumpEnabled then applySkyJumpAttributes(true) end
        end,
    })
    SecMove:AddToggle({
        Name = "Sky Jump Attr",
        Default = Misc.SkyJumpEnabled,
        Callback = function(v)
            Misc.SkyJumpEnabled = (v == true)
            applySkyJumpAttributes(Misc.SkyJumpEnabled)
        end,
    })
    SecMove:AddButton({
        Name = "Reset Movement Attrs",
        Callback = function() Misc.ResetMovementAttrs() end,
    })

    -- Mini Card 2: FPS & VISUALS
    local SecVis = TabMisc:AddSection("FPS & Visuals")
    SecVis:AddToggle({
        Name = "FPS Boost (Potato)",
        Default = Misc.FPSBoost,
        Callback = function(v) Misc.SetFPSBoost(v) end,
    })
    SecVis:AddToggle({
        Name = "Remove Fog & Bloom",
        Default = Misc.NoFog,
        Callback = function(v) Misc.SetNoFog(v) end,
    })
    _ui.BlackToggle = SecVis:AddToggle({
        Name = "Black AFK Screen",
        Default = Misc.BlackAFK,
        Callback = function(v) Misc.SetBlackAFK(v) end,
    })
    SecVis:AddToggle({
        Name = "Disable 3D Render",
        Default = Misc.Disable3DRender,
        Callback = function(v) Misc.Set3DRenderDisabled(v) end,
    })
    SecVis:AddSlider({
        Name = "FPS Cap",
        Default = { Min = 15, Max = 240, Default = Misc.FPSCap },
        Callback = function(v) Misc.FPSCap = math.floor(tonumber(v) or 120) end,
    })
    SecVis:AddButton({
        Name = "Apply FPS Cap",
        Callback = function() Misc.ApplyFPSCap(Misc.FPSCap) end,
    })
    SecVis:AddButton({
        Name = "Restore Visuals",
        Callback = function()
            Misc.RestoreVisuals()
            notify("Visuals", "All visual changes restored.", 2.5)
        end,
    })

    -- Mini Card 3: ACCOUNT & CODES
    local SecAcc = TabMisc:AddSection("Account & Codes")
    _ui.ParaAccount = SecAcc:AddParagraph({ Title = "Account", Text = Misc.GetAccountText() })
    SecAcc:AddButton({
        Name = "Join Pirates",
        Callback = function() task.spawn(Misc.SetTeam, "Pirates") end,
    })
    SecAcc:AddButton({
        Name = "Join Marines",
        Callback = function() task.spawn(Misc.SetTeam, "Marines") end,
    })
    SecAcc:AddToggle({
        Name = "Anti-AFK",
        Default = Misc.AntiAFK,
        Callback = function(v)
            Misc.AntiAFK = (v == true)
            getgenv().PolarAntiAfkEnabled = Misc.AntiAFK
        end,
    })
    SecAcc:AddToggle({
        Name = "Auto Rejoin on Kick",
        Default = Misc.AutoRejoin,
        Callback = function(v)
            Misc.AutoRejoin = (v == true)
            getgenv().PolarAutoRejoinEnabled = Misc.AutoRejoin
        end,
    })
    SecAcc:AddButton({
        Name = "Rejoin Server",
        Callback = function()
            if Polar.ServerHop and type(Polar.ServerHop.Rejoin) == "function" then
                task.spawn(Polar.ServerHop.Rejoin)
            else
                pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer) end)
            end
        end,
    })
end

pcall(BuildUI)

-- Lightweight 1s updater for Account paragraph & Black AFK telemetry
task.spawn(function()
    while isAlive() do
        if _ui.ParaAccount then
            setPara(_ui.ParaAccount, Misc.GetAccountText())
        end
        if _blackGui and _blackGui.Enabled then
            local bg = _blackGui:FindFirstChildOfClass("Frame")
            local st = bg and bg:FindFirstChild("Stats")
            if st and Polar.Timers and type(Polar.Timers.GetSnapshot) == "function" then
                local snap = Polar.Timers.GetSnapshot()
                st.Text = string.format(
                    "%s  |  %s  |  Played: %s  |  %s",
                    snap.perf.text, snap.serverUptime.text, snap.timePlayed.formatted, snap.fullMoon.shortText
                )
            end
        end
        task.wait(1)
    end
end)

getgenv()._PolarMiscCleanup = function()
    for _, c in ipairs(_conns) do
        pcall(function() c:Disconnect() end)
    end
    table.clear(_conns)
    restoreNoClipParts()
    if _waterPart then pcall(function() _waterPart:Destroy() end); _waterPart = nil end
    if _blackGui then pcall(function() _blackGui:Destroy() end); _blackGui = nil end
    pcall(function() RunService:Set3dRenderingEnabled(true) end)
end

Misc._Loaded = true
Misc._SessionId = mySession
Polar.Misc = Misc
getgenv().PolarMisc = Misc

return Misc
