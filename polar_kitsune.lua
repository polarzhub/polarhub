--[[
    ==============================================================================
    POLAR HUB | KITSUNE ISLAND & BLUE MOON ENGINE (polar_kitsune.lua)
    100% Verified against Blox Fruits Update 31 via MadiumIndex + BlueMoonClient
    decompile + WeatherStuff + live Sea 3 client (PID 4808).

    Lives inside: Pages -> SEA EVENTS -> SEA ISLANDS -> KITSUNE ISLAND
    Exposed globally via: Polar.Kitsune / getgenv().PolarKitsune

    Verified Remotes (ReplicatedStorage.Modules.Net):
      - RE/TouchKitsuneStatue         : wakes the Moon Shrine (MoonPhase == 5, night, not BlueMoon)
      - RF/KitsuneStatuePray          : offers Azure Embers at the shrine
      - RE/SpawnBlueEmbers            : OnClientEvent(count) spawns client-side EmberTemplate
      - RE/CollectBlueEmber           : FireServer() on touching real spawned ember
      - RE/BlueMoonTimerTick          : OnClientEvent(secondsLeft) live event timer
      - RE/PlayShrineActivateCutscene : OnClientEvent() fired when shrine wakes
      - RE/AddedToBlueMoonParticipants: OnClientEvent() confirms event participation

    Verified Workspace & Lighting:
      - workspace.Map.KitsuneIsland (.optimizedcylinder = official shrine anchor)
      - Lighting attrs: MoonPhase (5=Full), IsBlueMoon, BlueMoonEnded, ClockTime
      - workspace.AttachedAzureEmber (present while participating)
      - Spawned embers: Part with ParticleScale ~= nil and IsPlayerEmber ~= true
    ==============================================================================
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait(0.1)
    LocalPlayer = Players.LocalPlayer
end

local Polar = getgenv().Polar or {}
getgenv().Polar = Polar

-- Hot-reload session guard
local mySession = (tonumber(getgenv()._PolarKitsuneSessionId) or 0) + 1
getgenv()._PolarKitsuneSessionId = mySession

if type(getgenv()._PolarKitsuneCleanup) == "function" then
    pcall(getgenv()._PolarKitsuneCleanup)
end

local function isAlive()
    return getgenv()._PolarKitsuneSessionId == mySession
end

-- Sea 3 only guard
local function isSea3()
    if Polar and type(Polar.GetSea) == "function" then
        return Polar.GetSea() == 3
    end
    local pid = game.PlaceId
    return pid == 7449423635 or pid == 107567784013444 or pid == 100117331123089 or pid == 100117331123088
end

local MAX_AZURE_EMBERS = 25
local MIN_PRAY_EMBERS = 20

local Config = {
    FullyKitsune = false,
    AlertOnSpawn = true,
    ESPEnabled = false,
    AutoHuntIsland = false,
    AutoWakeShrine = false,
    AutoEmbers = false,
    TargetEmbers = 25,
    AutoPray = false,
    MinPrayEmbers = 20,
    CollectHoverY = 2.0,
    AutoHopIfNoIsland = false,
    HopTimeoutSec = 180,
}

local State = {
    IsParticipant = false,
    BlueMoonSeconds = nil,
    BlueMoonTickAt = 0,
    LastIslandPresent = false,
    LastBlueMoon = false,
    CollectedSession = 0,
    PrayCountSession = 0,
    LastRewardText = "None",
    LastAction = "Idle",
    LastWakeAttemptAt = 0,
    LastPrayAttemptAt = 0,
    NoIslandSince = nil,
    VisitedEmbers = setmetatable({}, { __mode = "k" }),
}

local _conns = {}
local _drawings = {}
local _ui = {}
local _savedYield = nil

local Kitsune = {
    _Loaded = true,
    Config = Config,
    State = State,
}

-- ==============================================================================
-- HELPERS (Remotes, Island, Shrine, Embers, Inventory, Safe Move)
-- ==============================================================================
local function notify(title, msg, dur)
    if Polar and type(Polar.Notify) == "function" then
        pcall(Polar.Notify, title, msg, dur or 3.5)
    elseif getgenv().PolarUI and type(getgenv().PolarUI.Notify) == "function" then
        pcall(function()
            getgenv().PolarUI:Notify({ Title = title, Content = msg, Duration = dur or 3.5 })
        end)
    end
end

local function logError(src, err)
    local forge = Polar.Forge or getgenv().PolarForge
    if forge and type(forge.ReportError) == "function" then
        pcall(forge.ReportError, forge, src, err, { category = "Kitsune", severity = "ERROR" })
    elseif Polar.Diagnostics and type(Polar.Diagnostics.LogError) == "function" then
        pcall(Polar.Diagnostics.LogError, Polar.Diagnostics, src, err, "Kitsune", "ERROR")
    end
end

local function getNet()
    local mods = ReplicatedStorage:FindFirstChild("Modules")
    return mods and mods:FindFirstChild("Net") or nil
end

local function getRemote(name)
    local net = getNet()
    return net and net:FindFirstChild(name) or nil
end

local function getChar()
    local c = LocalPlayer.Character
    if not c then return nil, nil, nil end
    local hrp = c:FindFirstChild("HumanoidRootPart")
    local hum = c:FindFirstChildOfClass("Humanoid")
    return c, hrp, hum
end

local function fmtMS(sec)
    sec = math.max(0, math.floor(tonumber(sec) or 0))
    return string.format("%02d:%02d", math.floor(sec / 60), sec % 60)
end

function Kitsune.FindIsland()
    local map = workspace:FindFirstChild("Map")
    local isl = map and (map:FindFirstChild("KitsuneIsland") or map:FindFirstChild("Kitsune Island"))
    if isl then return isl end
    local wo = workspace:FindFirstChild("_WorldOrigin")
    local locs = wo and wo:FindFirstChild("Locations")
    return locs and locs:FindFirstChild("Kitsune Island") or nil
end

function Kitsune.GetShrinePart(isl)
    isl = isl or Kitsune.FindIsland()
    if not isl then return nil end
    -- Verified live on KitsuneIsland: ShrineDialogPart / ShrineDialogPart2 carry the real ProximityPrompt
    -- (there are ~70 optimizedcylinder parts on the island!)
    for _, nm in ipairs({ "ShrineDialogPart", "ShrineDialogPart2", "NeonShrinePart" }) do
        local p = isl:FindFirstChild(nm)
        if p and p:IsA("BasePart") then return p end
    end
    local sa = isl:FindFirstChild("ShrineActive")
    if sa and sa:IsA("Model") then
        local sp = sa.PrimaryPart or sa:FindFirstChildWhichIsA("BasePart", true)
        if sp then return sp end
    end
    local cyl = isl:FindFirstChild("optimizedcylinder")
    if cyl and cyl:IsA("BasePart") then return cyl end
    if isl:IsA("BasePart") then return isl end
    if isl:IsA("Model") then return isl.PrimaryPart or isl:FindFirstChildWhichIsA("BasePart", true) end
    return nil
end

local function getShrinePrompts(isl)
    isl = isl or Kitsune.FindIsland()
    local list = {}
    if not isl then return list end
    for _, nm in ipairs({ "ShrineDialogPart", "ShrineDialogPart2" }) do
        local p = isl:FindFirstChild(nm)
        local pp = p and p:FindFirstChildOfClass("ProximityPrompt")
        if pp and pp.Enabled then
            table.insert(list, { part = p, prompt = pp })
        end
    end
    return list
end

function Kitsune.IsShrineLit(isl)
    isl = isl or Kitsune.FindIsland()
    if not isl then return false end
    local sa = isl:FindFirstChild("ShrineActive")
    if not sa then return false end
    for _, d in ipairs(sa:GetDescendants()) do
        if d:IsA("BasePart") and d.Transparency < 0.9 then
            return true
        end
    end
    return false
end

function Kitsune.GetIslandCFrame()
    local isl = Kitsune.FindIsland()
    if not isl then return nil end
    local sh = Kitsune.GetShrinePart(isl)
    if sh then return CFrame.new(sh.Position + Vector3.new(0, 6, 0)) end
    local ok, piv = pcall(isl.GetPivot, isl)
    if ok and typeof(piv) == "CFrame" then return piv * CFrame.new(0, 12, 0) end
    return nil
end

function Kitsune.GetMoonStatus()
    local phase = Lighting:GetAttribute("MoonPhase")
    local isBlue = Lighting:GetAttribute("IsBlueMoon") == true
    local blueEnded = Lighting:GetAttribute("BlueMoonEnded") == true
    local ct = tonumber(Lighting:GetAttribute("TrueClockTime")) or Lighting.ClockTime
    local isNight = (ct >= 18 or ct < 5)
    local isFull = (phase == 5)
    local remBlue = nil
    if isBlue and type(State.BlueMoonSeconds) == "number" then
        local elapsed = math.max(0, os.clock() - (State.BlueMoonTickAt or os.clock()))
        remBlue = math.max(0, math.floor(State.BlueMoonSeconds - elapsed))
    end
    return {
        phase = phase,
        isFull = isFull,
        isNight = isNight,
        isBlueMoon = isBlue,
        blueEnded = blueEnded,
        clockTime = ct,
        blueRemaining = remBlue,
        canWakeShrine = (isFull and isNight and not isBlue),
    }
end

function Kitsune.IsParticipantNow()
    if workspace:FindFirstChild("AttachedAzureEmber") ~= nil then return true end
    return State.IsParticipant == true and Lighting:GetAttribute("IsBlueMoon") == true
end

function Kitsune.GetLiveEmbers()
    local list = {}
    local _, hrp = getChar()
    local myPos = hrp and hrp.Position or Vector3.zero
    for _, ch in ipairs(workspace:GetChildren()) do
        if ch:IsA("Model") and ch.Name ~= "AttachedAzureEmber" then
            local part = ch.PrimaryPart or ch:FindFirstChildWhichIsA("BasePart", true)
            if part and part:GetAttribute("ParticleScale") ~= nil and part:GetAttribute("IsPlayerEmber") ~= true then
                local d = hrp and (part.Position - myPos).Magnitude or 0
                table.insert(list, { model = ch, part = part, pos = part.Position, dist = d })
            end
        end
    end
    table.sort(list, function(a, b) return a.dist < b.dist end)
    return list
end

function Kitsune.GetOwnedRewards()
    local res = {
        azureEmber = 0,
        foxLamp = false,
        kitsuneMask = false,
        kitsuneRibbon = false,
        kitsuneFruit = false,
    }
    local inv = Polar.Inventory or getgenv().PolarInventory
    if inv then
        -- Use Polar.Inventory.GetCount directly (reads live ItemReplicationService!)
        if type(inv.GetCount) == "function" then
            local okC, cnt = pcall(inv.GetCount, "Azure Ember")
            if okC and tonumber(cnt) then
                res.azureEmber = math.max(0, math.floor(tonumber(cnt)))
            end
        end
        if type(inv.HasItem) == "function" then
            local ok1, h1 = pcall(inv.HasItem, "Fox Lamp", 1)
            local ok2, h2 = pcall(inv.HasItem, "Kitsune Mask", 1)
            local ok3, h3 = pcall(inv.HasItem, "Kitsune Ribbon", 1)
            if ok1 and h1 then res.foxLamp = true end
            if ok2 and h2 then res.kitsuneMask = true end
            if ok3 and h3 then res.kitsuneRibbon = true end
        end
        if type(inv.GetAll) == "function" then
            local okA, all = pcall(inv.GetAll)
            if okA and type(all) == "table" then
                for _, it in ipairs(all) do
                    if type(it) == "table" then
                        local nl = string.lower(tostring(it.name or it.Name or ""))
                        local ty = string.lower(tostring(it.type or it.Type or ""))
                        local q = tonumber(it.qty or it.quantity or it.count or it.Count or it.totalQty) or 0
                        if nl == "azure ember" and res.azureEmber == 0 and q > 0 then
                            res.azureEmber = math.floor(q)
                        elseif nl == "fox lamp" and q > 0 then
                            res.foxLamp = true
                        elseif nl == "kitsune mask" and q > 0 then
                            res.kitsuneMask = true
                        elseif nl == "kitsune ribbon" and q > 0 then
                            res.kitsuneRibbon = true
                        elseif string.find(nl, "kitsune", 1, true) and string.find(ty, "moveset", 1, true) and q > 0 then
                            res.kitsuneFruit = true
                        end
                    end
                end
            end
        end
    end
    -- Also check Backpack / Character for Fox Lamp
    if not res.foxLamp then
        local bp = LocalPlayer:FindFirstChild("Backpack")
        local ch = LocalPlayer.Character
        if (bp and bp:FindFirstChild("Fox Lamp")) or (ch and ch:FindFirstChild("Fox Lamp")) then
            res.foxLamp = true
        end
    end
    return res
end

local function safeMoveTo(cf)
    if not cf then return false end
    local se = Polar.SeaEvents or getgenv().PolarSeaEvents
    if se and se.Util and type(se.Util.SafeMoveTo) == "function" then
        local ok = pcall(se.Util.SafeMoveTo, cf)
        if ok then return true end
    end
    if Polar.Teleport and type(Polar.Teleport.To) == "function" then
        local ok = pcall(Polar.Teleport.To, Polar.Teleport, cf)
        return ok
    end
    return false
end

local function cancelMove()
    if Polar.Teleport and type(Polar.Teleport.Cancel) == "function" then
        pcall(Polar.Teleport.Cancel, Polar.Teleport)
    end
end

-- ==============================================================================
-- CORE ACTIONS (Verified Update 31 Remotes)
-- ==============================================================================
function Kitsune.TeleportToIsland()
    local cf = Kitsune.GetIslandCFrame()
    if not cf then
        notify("Kitsune Island", "Kitsune Island is not active.", 3)
        return false
    end
    State.LastAction = "TP Island"
    safeMoveTo(cf * CFrame.new(0, 12, 0))
    return true
end

function Kitsune.TeleportToShrine()
    local sh = Kitsune.GetShrinePart()
    if not sh then
        notify("Kitsune Shrine", "Shrine not found in workspace.", 3)
        return false
    end
    State.LastAction = "TP Shrine"
    safeMoveTo(CFrame.new(sh.Position + Vector3.new(0, 4, 0)))
    return true
end

function Kitsune.WakeShrine(silent)
    local ms = Kitsune.GetMoonStatus()
    if not ms.canWakeShrine then
        if not silent then
            local reason = ms.isBlueMoon and "Blue Moon already active."
                or (not ms.isFull and ("Need Full Moon (phase 5, now " .. tostring(ms.phase) .. ")."))
                or "Wait for night (18:00 - 05:00)."
            notify("Kitsune Shrine", reason, 3)
        end
        return false
    end
    local isl = Kitsune.FindIsland()
    local sh = Kitsune.GetShrinePart(isl)
    if not sh then
        if not silent then notify("Kitsune Shrine", "Kitsune Island not found.", 3) end
        return false
    end
    local _, hrp = getChar()
    if hrp and (hrp.Position - sh.Position).Magnitude > 14 then
        safeMoveTo(CFrame.new(sh.Position + Vector3.new(0, 3.5, 0)))
        local w0 = os.clock()
        while isAlive() and (os.clock() - w0) < 2.0 do
            local _, hNow = getChar()
            if hNow and (hNow.Position - sh.Position).Magnitude <= 14 then break end
            task.wait(0.1)
        end
    end

    local firedAny = false
    local ev = getRemote("RE/TouchKitsuneStatue")
    if ev then
        local ok, err = pcall(function() ev:FireServer() end)
        if ok then firedAny = true else logError("Kitsune.WakeShrine", err) end
    end

    -- Also trigger official ShrineDialogPart ProximityPrompt (HoldDuration = 1s)
    if type(fireproximityprompt) == "function" then
        for _, entry in ipairs(getShrinePrompts(isl)) do
            pcall(fireproximityprompt, entry.prompt, 1.2)
            firedAny = true
            break
        end
    end

    State.LastWakeAttemptAt = os.clock()
    State.LastAction = firedAny and "Waking Shrine..." or "Wake Failed"
    if firedAny and not silent then
        notify("Kitsune Shrine", "Statue touched + prompt triggered!", 3.5)
    elseif not firedAny and not silent then
        notify("Kitsune Shrine", "No wake remote/prompt found.", 3)
    end
    return firedAny
end

function Kitsune.PrayShrine(silent)
    local isl = Kitsune.FindIsland()
    local sh = Kitsune.GetShrinePart(isl)
    if sh then
        local _, hrp = getChar()
        if hrp and (hrp.Position - sh.Position).Magnitude > 14 then
            safeMoveTo(CFrame.new(sh.Position + Vector3.new(0, 3.5, 0)))
            local w0 = os.clock()
            while isAlive() and (os.clock() - w0) < 2.0 do
                local _, hNow = getChar()
                if hNow and (hNow.Position - sh.Position).Magnitude <= 14 then break end
                task.wait(0.1)
            end
        end
    end
    local rf = getRemote("RF/KitsuneStatuePray")
    if not rf then
        if not silent then notify("Kitsune Shrine", "RF/KitsuneStatuePray missing.", 3) end
        return false, "missing_remote"
    end
    local ok, res = pcall(function() return rf:InvokeServer() end)
    -- If server returned nil/empty and prompt is live, trigger prompt once as fallback
    if (not ok or res == nil or res == false) and type(fireproximityprompt) == "function" then
        for _, entry in ipairs(getShrinePrompts(isl)) do
            pcall(fireproximityprompt, entry.prompt, 1.2)
            break
        end
    end
    State.LastPrayAttemptAt = os.clock()
    if ok then
        State.PrayCountSession += 1
        State.LastRewardText = tostring(res or "Submitted")
        State.LastAction = "Prayed Shrine"
        local inv = Polar.Inventory or getgenv().PolarInventory
        if inv and type(inv.Refresh) == "function" then
            pcall(inv.Refresh, true)
        end
        local db = Polar.DB or getgenv().PolarDB
        if db and type(db.AppendLog) == "function" then
            pcall(db.AppendLog, db, "drops", { source = "KitsuneShrine", reward = State.LastRewardText }, 100)
        end
        if not silent then
            notify("Kitsune Shrine", "Result: " .. State.LastRewardText, 4)
        end
    else
        State.LastAction = "Pray Failed"
        logError("Kitsune.PrayShrine", res)
        if not silent then
            notify("Kitsune Shrine", "Error invoking shrine.", 3)
        end
    end
    return ok, res
end

function Kitsune.CollectEmberOnce()
    local _, hrp, hum = getChar()
    if not hrp or not hum or hum.Health <= 0 then return false end
    local embers = Kitsune.GetLiveEmbers()
    if #embers == 0 then return false end
    local collectEv = getRemote("RE/CollectBlueEmber")

    local target = nil
    for _, em in ipairs(embers) do
        if not State.VisitedEmbers[em.model] then
            target = em
            break
        end
    end
    if not target then target = embers[1] end

    State.VisitedEmbers[target.model] = true
    State.LastAction = string.format("Ember (%.0fm)", target.dist / 3.57)
    local dest = CFrame.new(target.pos + Vector3.new(0, tonumber(Config.CollectHoverY) or 2, 0))
    safeMoveTo(dest)

    -- Wait briefly to reach moving ember
    local t0 = os.clock()
    while isAlive() and target.model.Parent and (os.clock() - t0) < 1.2 do
        local _, hNow = getChar()
        if not hNow or not target.part.Parent then break end
        if (hNow.Position - target.part.Position).Magnitude <= 14 then break end
        safeMoveTo(CFrame.new(target.part.Position + Vector3.new(0, 1.5, 0)))
        task.wait(0.08)
    end

    if target.part and target.part.Parent then
        local _, hNow = getChar()
        if hNow and type(firetouchinterest) == "function" then
            pcall(firetouchinterest, hNow, target.part, 0)
            pcall(firetouchinterest, hNow, target.part, 1)
        end
        if collectEv then
            pcall(function() collectEv:FireServer() end)
        end
        State.CollectedSession += 1
        return true
    end
    return false
end

function Kitsune.StopAll()
    getgenv()._PolarForgeWantKitsune = false
    Config.FullyKitsune = false
    Config.AutoHuntIsland = false
    Config.AutoWakeShrine = false
    Config.AutoEmbers = false
    Config.AutoPray = false
    cancelMove()
    State.LastAction = "Stopped"
end

-- ==============================================================================
-- PASSIVE BLUE MOON NETWORK LISTENERS (Read-only, zero hooks!)
-- ==============================================================================
local function setupListeners()
    local tickEv = getRemote("RE/BlueMoonTimerTick")
    if tickEv and tickEv:IsA("RemoteEvent") then
        table.insert(_conns, tickEv.OnClientEvent:Connect(function(secs)
            if not isAlive() then return end
            State.BlueMoonSeconds = tonumber(secs)
            State.BlueMoonTickAt = os.clock()
        end))
    end
    local partEv = getRemote("RE/AddedToBlueMoonParticipants")
    if partEv and partEv:IsA("RemoteEvent") then
        table.insert(_conns, partEv.OnClientEvent:Connect(function()
            if not isAlive() then return end
            State.IsParticipant = true
            if Config.AlertOnSpawn then
                notify("Kitsune Blue Moon", "Joined Blue Moon event!", 4)
            end
        end))
    end
    local cutEv = getRemote("RE/PlayShrineActivateCutscene")
    if cutEv and cutEv:IsA("RemoteEvent") then
        table.insert(_conns, cutEv.OnClientEvent:Connect(function()
            if not isAlive() then return end
            State.IsParticipant = true
            if Config.AlertOnSpawn then
                notify("Kitsune Shrine", "Shrine activated! Blue Moon starting!", 4)
            end
        end))
    end
end

-- ==============================================================================
-- LIGHTWEIGHT DRAWING ESP (Island + Shrine + Live Blue Embers)
-- ==============================================================================
local function clearDrawings()
    for _, d in ipairs(_drawings) do
        pcall(function() d:Remove() end)
    end
    table.clear(_drawings)
end

local function updateESP()
    if not Config.ESPEnabled or type(Drawing) ~= "table" or type(Drawing.new) ~= "function" then
        clearDrawings()
        return
    end
    local cam = workspace.CurrentCamera
    local _, hrp = getChar()
    if not cam or not hrp then
        clearDrawings()
        return
    end
    local needed = {}
    local sh = Kitsune.GetShrinePart()
    if sh then
        local d = math.floor((sh.Position - hrp.Position).Magnitude / 3.57)
        table.insert(needed, {
            pos = sh.Position + Vector3.new(0, 12, 0),
            text = string.format("[KITSUNE SHRINE] %dm", d),
            color = Color3.fromRGB(120, 225, 255),
        })
    end
    for _, em in ipairs(Kitsune.GetLiveEmbers()) do
        table.insert(needed, {
            pos = em.pos + Vector3.new(0, 2.5, 0),
            text = string.format("[AZURE EMBER] %dm", math.floor(em.dist / 3.57)),
            color = Color3.fromRGB(70, 180, 255),
        })
    end
    while #_drawings < #needed do
        local lbl = Drawing.new("Text")
        lbl.Center = true
        lbl.Outline = true
        lbl.Size = 15
        lbl.Visible = false
        table.insert(_drawings, lbl)
    end
    for i, lbl in ipairs(_drawings) do
        local item = needed[i]
        if item then
            local pt, onScreen = cam:WorldToViewportPoint(item.pos)
            if onScreen and pt.Z > 0 then
                lbl.Position = Vector2.new(pt.X, pt.Y)
                lbl.Text = item.text
                lbl.Color = item.color
                lbl.Visible = true
            else
                lbl.Visible = false
            end
        else
            lbl.Visible = false
        end
    end
end

-- ==============================================================================
-- STATUS CARD FORMATTER (RichText V4.1)
-- ==============================================================================
local function setPara(p, txt)
    if not p then return end
    if p.SetDesc then pcall(p.SetDesc, p, txt)
    elseif p.Set then pcall(p.Set, p, txt) end
end

function Kitsune.FormatStatusCard()
    local isl = Kitsune.FindIsland()
    local sh = Kitsune.GetShrinePart(isl)
    local _, hrp = getChar()
    local ms = Kitsune.GetMoonStatus()
    local rew = Kitsune.GetOwnedRewards()
    local liveEmbers = #Kitsune.GetLiveEmbers()

    local islStr
    if sh and hrp then
        islStr = string.format('<b><font color="#4ADE80">ACTIVE</font></b> <font color="#9CA3AF">(%dm)</font>', math.floor((sh.Position - hrp.Position).Magnitude / 3.57))
    elseif isl then
        islStr = '<b><font color="#4ADE80">ACTIVE</font></b>'
    else
        islStr = '<font color="#9CA3AF">Not spawned</font>'
    end

    local moonStr
    if ms.isBlueMoon then
        local t = ms.blueRemaining and (" " .. fmtMS(ms.blueRemaining)) or ""
        moonStr = '<b><font color="#38BDF8">BLUE MOON' .. t .. '</font></b>'
    elseif ms.isFull then
        moonStr = '<b><font color="#FACC15">FULL MOON (P5)</font></b>'
    else
        moonStr = '<font color="#E5E7EB">Phase ' .. tostring(ms.phase or "?") .. '</font>'
    end

    local ownedList = {}
    if rew.foxLamp then table.insert(ownedList, "Fox Lamp") end
    if rew.kitsuneMask then table.insert(ownedList, "Mask") end
    if rew.kitsuneRibbon then table.insert(ownedList, "Ribbon") end
    local ownStr = (#ownedList > 0) and table.concat(ownedList, ", ") or "None"

    return table.concat({
        '<font color="#9CA3AF">Island</font>  ' .. islStr,
        '<font color="#9CA3AF">Moon</font>    ' .. moonStr,
        string.format('<font color="#9CA3AF">Embers</font>  <b><font color="#38BDF8">%d/%d</font></b> <font color="#9CA3AF">inv • %d world • +%d run</font>', rew.azureEmber, math.clamp(tonumber(Config.TargetEmbers) or MAX_AZURE_EMBERS, 1, MAX_AZURE_EMBERS), liveEmbers, State.CollectedSession),
        string.format('<font color="#9CA3AF">Items</font>   <font color="#E5E7EB">%s</font>', ownStr),
        string.format('<font color="#9CA3AF">State</font>   <font color="#E5E7EB">%s</font>', tostring(State.LastAction)),
    }, "\n")
end

-- ==============================================================================
-- AUTOMATION STEP & ALERTS
-- ==============================================================================
local function sendExternalAlert(title, msg)
    notify(title, msg, 5)
    local alerts = Polar.Alerts or getgenv().PolarAlerts
    if alerts and type(alerts.Dispatch) == "function" then
        pcall(alerts.Dispatch, title, msg, 3717119)
    end
end

local function stepAutomation()
    if not isSea3() then return end
    local isl = Kitsune.FindIsland()
    local ms = Kitsune.GetMoonStatus()

    -- Spawn & Blue Moon transition alerts
    local hasIsl = (isl ~= nil)
    if hasIsl and not State.LastIslandPresent and Config.AlertOnSpawn then
        sendExternalAlert("Kitsune Island Spawned!", "Kitsune Island detected in Sea 3.")
    end
    State.LastIslandPresent = hasIsl

    if ms.isBlueMoon and not State.LastBlueMoon then
        State.IsParticipant = true
        State.CollectedSession = 0
        if Config.AlertOnSpawn then
            sendExternalAlert("Blue Moon Active!", "Azure Embers event started on Kitsune Island.")
        end
    elseif not ms.isBlueMoon and State.LastBlueMoon then
        State.IsParticipant = false
        State.BlueMoonSeconds = nil
    end
    State.LastBlueMoon = ms.isBlueMoon

    -- ==================== FULLY KITSUNE (ALL-IN-ONE AUTOPILOT) ====================
    if Config.FullyKitsune then
        local rew = Kitsune.GetOwnedRewards()
        local curEmbers = rew.azureEmber
        local target = math.clamp(tonumber(Config.TargetEmbers) or MAX_AZURE_EMBERS, 1, MAX_AZURE_EMBERS)
        local minPray = math.clamp(tonumber(Config.MinPrayEmbers) or MIN_PRAY_EMBERS, MIN_PRAY_EMBERS, MAX_AZURE_EMBERS)
        local missing = math.max(0, target - curEmbers)
        local liveEmbers = #Kitsune.GetLiveEmbers()

        -- Phase 1: Find Kitsune Island if missing
        if not isl then
            State.NoIslandSince = State.NoIslandSince or os.clock()
            local se = Polar.SeaEvents or getgenv().PolarSeaEvents
            if se and se.Config and not se.Config.AutoSail then
                se.Config.AutoSail = true
                se.Config.TargetDanger = 6
            end
            State.LastAction = "FULLY: Hunting Island"
            if Config.AutoHopIfNoIsland and (os.clock() - State.NoIslandSince) >= (tonumber(Config.HopTimeoutSec) or 180) then
                local hop = Polar.ServerHop or getgenv().PolarServerHop
                if hop and type(hop.HopLowPop) == "function" then
                    State.NoIslandSince = os.clock()
                    notify("Fully Kitsune", "No island, hopping...", 3)
                    pcall(hop.HopLowPop)
                end
            end
            return
        end

        State.NoIslandSince = nil
        local se = Polar.SeaEvents or getgenv().PolarSeaEvents
        if se and se.Config and se.Config.AutoSail then
            se.Config.AutoSail = false
        end

        -- Phase 2: ALREADY AT MAX (25) OR REACHED TRADEABLE TARGET (>= 20 & >= target) -> STOP COLLECTING & TRADE IMMEDIATELY!
        if curEmbers >= MAX_AZURE_EMBERS or (target >= MIN_PRAY_EMBERS and curEmbers >= target) then
            if (os.clock() - State.LastPrayAttemptAt) >= 4.0 then
                State.LastAction = string.format("FULLY: Trading %d/%d", curEmbers, target)
                Kitsune.PrayShrine(false)
            else
                State.LastAction = string.format("FULLY: Wait Trade (%d/%d)", curEmbers, target)
            end
            return
        end

        -- Phase 3: Blue Moon ended with >= minPray (>= 20) -> TRADE NOW instead of waiting!
        if (not ms.isBlueMoon or ms.blueEnded) and curEmbers >= minPray then
            if (os.clock() - State.LastPrayAttemptAt) >= 4.0 then
                State.LastAction = string.format("FULLY: Trading %d Embers", curEmbers)
                Kitsune.PrayShrine(false)
            end
            return
        end

        -- Phase 4: Collect ONLY what is missing to reach target (<= 25)!
        if (ms.isBlueMoon or liveEmbers > 0) and missing > 0 then
            State.LastAction = string.format("FULLY: %d/%d (-%d left)", curEmbers, target, missing)
            if Kitsune.CollectEmberOnce() then return end
            State.LastAction = string.format("FULLY: Wait Ember (%d/%d)", curEmbers, target)
            return
        end

        -- Phase 5: Wake the Shrine if Full Moon + night + not BlueMoon yet (and still need embers!)
        if missing > 0 and ms.canWakeShrine and not Kitsune.IsParticipantNow() then
            local sh = Kitsune.GetShrinePart(isl)
            local _, hrp = getChar()
            if sh and hrp and (hrp.Position - sh.Position).Magnitude > 14 then
                State.LastAction = "FULLY: Going to Shrine"
                safeMoveTo(CFrame.new(sh.Position + Vector3.new(0, 3.5, 0)))
                return
            end
            if (os.clock() - State.LastWakeAttemptAt) >= 3.5 then
                State.LastAction = "FULLY: Waking Shrine"
                Kitsune.WakeShrine(false)
            end
            return
        end

        -- Phase 6: Status idle wait
        if target < MIN_PRAY_EMBERS and curEmbers >= target then
            State.LastAction = string.format("FULLY: Target %d met (need %d+ to trade)", target, MIN_PRAY_EMBERS)
        elseif ms.isBlueMoon then
            State.LastAction = string.format("FULLY: %d/%d (Waiting)", curEmbers, target)
        elseif not ms.isFull then
            State.LastAction = string.format("FULLY: Wait Full Moon (%d/%d)", curEmbers, MAX_AZURE_EMBERS)
        elseif not ms.isNight then
            State.LastAction = string.format("FULLY: Wait Night (%d/%d)", curEmbers, MAX_AZURE_EMBERS)
        else
            State.LastAction = string.format("FULLY: Ready (%d/%d)", curEmbers, target)
        end
        return
    end

    -- 1. Optional Auto Hunt Island (reuses Polar.SeaEvents AutoSail cleanly)
    if Config.AutoHuntIsland then
        if isl then
            State.NoIslandSince = nil
            local se = Polar.SeaEvents or getgenv().PolarSeaEvents
            if se and se.Config and se.Config.AutoSail then
                se.Config.AutoSail = false
            end
            local sh = Kitsune.GetShrinePart(isl)
            local _, hrp = getChar()
            if sh and hrp and (hrp.Position - sh.Position).Magnitude > 60 then
                State.LastAction = "Moving to Island"
                safeMoveTo(CFrame.new(sh.Position + Vector3.new(0, 6, 0)))
            end
        else
            State.NoIslandSince = State.NoIslandSince or os.clock()
            local se = Polar.SeaEvents or getgenv().PolarSeaEvents
            if se and se.Config and not se.Config.AutoSail then
                se.Config.AutoSail = true
                se.Config.TargetDanger = 6
                State.LastAction = "Sailing Danger 6"
            end
            if Config.AutoHopIfNoIsland and (os.clock() - State.NoIslandSince) >= (tonumber(Config.HopTimeoutSec) or 180) then
                local hop = Polar.ServerHop or getgenv().PolarServerHop
                if hop and type(hop.HopLowPop) == "function" then
                    State.NoIslandSince = os.clock()
                    notify("Kitsune Island", "Timeout reached, server hopping...", 3)
                    pcall(hop.HopLowPop)
                end
            end
        end
    else
        State.NoIslandSince = nil
    end

    -- 2. Auto Wake Shrine (Full Moon phase 5 + night + not BlueMoon)
    if Config.AutoWakeShrine and isl and ms.canWakeShrine and (os.clock() - State.LastWakeAttemptAt) >= 4 then
        Kitsune.WakeShrine(true)
        return
    end

    -- 3. Auto Azure Embers (during Blue Moon, strictly capped at 25!)
    if Config.AutoEmbers and ms.isBlueMoon then
        local rew = Kitsune.GetOwnedRewards()
        local target = math.clamp(tonumber(Config.TargetEmbers) or MAX_AZURE_EMBERS, 1, MAX_AZURE_EMBERS)
        if rew.azureEmber >= target then
            State.LastAction = string.format("Target reached (%d/%d)", rew.azureEmber, target)
        else
            if Kitsune.CollectEmberOnce() then return end
            State.LastAction = string.format("Waiting Embers (%d/%d)", rew.azureEmber, target)
        end
    end

    -- 4. Auto Pray / Offer (minimum 20 Azure Embers required by Blox Fruits!)
    if Config.AutoPray and isl and (os.clock() - State.LastPrayAttemptAt) >= 5 then
        local rew = Kitsune.GetOwnedRewards()
        local target = math.clamp(tonumber(Config.TargetEmbers) or MAX_AZURE_EMBERS, 1, MAX_AZURE_EMBERS)
        local minReq = math.clamp(tonumber(Config.MinPrayEmbers) or MIN_PRAY_EMBERS, MIN_PRAY_EMBERS, MAX_AZURE_EMBERS)
        local readyAfterMoon = (not ms.isBlueMoon) or (ms.blueEnded == true) or (rew.azureEmber >= MAX_AZURE_EMBERS) or (target >= MIN_PRAY_EMBERS and rew.azureEmber >= target)
        if rew.azureEmber >= minReq and readyAfterMoon then
            Kitsune.PrayShrine(true)
        end
    end
end

-- ==============================================================================
-- POLAR FORGE INTEGRATION (Priority 76: above Dough/Cake 75 & Boss 60!)
-- ==============================================================================
local function syncForgeIntent()
    getgenv()._PolarForgeWantKitsune = (Config.FullyKitsune or Config.AutoHuntIsland or Config.AutoWakeShrine or Config.AutoEmbers or Config.AutoPray) == true
end

if Polar.Forge and type(Polar.Forge.Register) == "function" then
    Polar.Forge:Register({
        id = "kitsune_island",
        name = "Kitsune Island",
        category = "Sea",
        seas = { 3 },
        priority = 76,
        needs = { body = true, haki = true },
        requires = {
            remotes = { "RE/TouchKitsuneStatue", "RF/KitsuneStatuePray", "RE/CollectBlueEmber", "RE/SpawnBlueEmbers" },
            attributes = { { path = "Lighting", name = "MoonPhase" } },
        },
        isEnabled = function()
            return isAlive() and isSea3() and getgenv()._PolarForgeWantKitsune == true
        end,
        when = function()
            if Config.FullyKitsune or Config.AutoHuntIsland then return true end
            return (Kitsune.FindIsland() ~= nil) or (Lighting:GetAttribute("IsBlueMoon") == true)
        end,
        onYield = function()
            _savedYield = {
                FullyKitsune = Config.FullyKitsune,
                AutoHuntIsland = Config.AutoHuntIsland,
                AutoWakeShrine = Config.AutoWakeShrine,
                AutoEmbers = Config.AutoEmbers,
                AutoPray = Config.AutoPray,
            }
            Config.FullyKitsune = false
            Config.AutoHuntIsland = false
            Config.AutoWakeShrine = false
            Config.AutoEmbers = false
            Config.AutoPray = false
            cancelMove()
        end,
        onResume = function()
            if getgenv()._PolarForgeWantKitsune and _savedYield then
                for k, v in pairs(_savedYield) do Config[k] = v end
            end
            _savedYield = nil
        end,
        stop = function()
            _savedYield = nil
            Kitsune.StopAll()
        end,
    })
end

-- ==============================================================================
-- UI BUILDER (Inside Pages -> SEA EVENTS -> SEA ISLANDS -> KITSUNE ISLAND)
-- ==============================================================================
local function BuildUI()
    if not isSea3() then return end
    local parentTab = Polar.TabSeaIslandsSub or getgenv().PolarTabSeaIslandsSub or Polar.TabSeaEvents or getgenv().PolarTabSeaEvents
    if not parentTab then return end

    local Sec = parentTab:AddSection("Kitsune Island")
    _ui.ParaStatus = Sec:AddParagraph({
        Title = "Kitsune Radar",
        Text = Kitsune.FormatStatusCard(),
    })
    Sec:AddToggle({
        Name = "Fully Kitsune",
        Default = Config.FullyKitsune,
        Callback = function(v)
            Config.FullyKitsune = (v == true)
            syncForgeIntent()
            if v then
                notify("Fully Kitsune", "Autopilot ON: Hunt -> Wake -> Embers -> Trade!", 4)
            else
                cancelMove()
                State.LastAction = "Idle"
            end
        end,
    })
    Sec:AddToggle({
        Name = "Alert Spawn / Moon",
        Default = Config.AlertOnSpawn,
        Callback = function(v) Config.AlertOnSpawn = (v == true) end,
    })
    Sec:AddToggle({
        Name = "ESP Shrine & Embers",
        Default = Config.ESPEnabled,
        Callback = function(v)
            Config.ESPEnabled = (v == true)
            if not v then clearDrawings() end
        end,
    })
    Sec:AddToggle({
        Name = "Auto Hunt Island",
        Default = Config.AutoHuntIsland,
        Callback = function(v)
            Config.AutoHuntIsland = (v == true)
            syncForgeIntent()
        end,
    })
    Sec:AddToggle({
        Name = "Auto Wake Shrine",
        Default = Config.AutoWakeShrine,
        Callback = function(v)
            Config.AutoWakeShrine = (v == true)
            syncForgeIntent()
        end,
    })
    Sec:AddToggle({
        Name = "Auto Azure Embers",
        Default = Config.AutoEmbers,
        Callback = function(v)
            Config.AutoEmbers = (v == true)
            syncForgeIntent()
        end,
    })
    Sec:AddSlider({
        Name = "Target Embers",
        Min = 1, Max = 25, Default = Config.TargetEmbers, Step = 1, Decimals = 0,
        Callback = function(v) Config.TargetEmbers = math.clamp(tonumber(v) or 25, 1, 25) end,
    })
    Sec:AddToggle({
        Name = "Auto Pray Shrine",
        Default = Config.AutoPray,
        Callback = function(v)
            Config.AutoPray = (v == true)
            syncForgeIntent()
        end,
    })
    Sec:AddSlider({
        Name = "Min Pray Embers",
        Min = 20, Max = 25, Default = Config.MinPrayEmbers, Step = 1, Decimals = 0,
        Callback = function(v) Config.MinPrayEmbers = math.clamp(tonumber(v) or 20, 20, 25) end,
    })
    Sec:AddToggle({
        Name = "Auto Hop (No Island)",
        Default = Config.AutoHopIfNoIsland,
        Callback = function(v) Config.AutoHopIfNoIsland = (v == true) end,
    })
    Sec:AddSlider({
        Name = "Ember Hover Height",
        Min = 0, Max = 12, Default = Config.CollectHoverY, Step = 0.5, Decimals = 1, Suffix = " st",
        Callback = function(v) Config.CollectHoverY = tonumber(v) or 2 end,
    })

    local selectedAction = "TP Kitsune Island"
    Sec:AddDropdown({
        Name = "Quick Action",
        Options = {
            "TP Kitsune Island",
            "TP Moon Shrine",
            "Wake Statue",
            "Pray / Offer Now",
            "Collect 1 Ember",
            "Stop All Kitsune",
        },
        Default = selectedAction,
        Callback = function(v) selectedAction = tostring(v) end,
    })
    Sec:AddButton({
        Name = "Run Action",
        Callback = function()
            if selectedAction == "TP Kitsune Island" then
                Kitsune.TeleportToIsland()
            elseif selectedAction == "TP Moon Shrine" then
                Kitsune.TeleportToShrine()
            elseif selectedAction == "Wake Statue" then
                Kitsune.WakeShrine(false)
            elseif selectedAction == "Pray / Offer Now" then
                Kitsune.PrayShrine(false)
            elseif selectedAction == "Collect 1 Ember" then
                if not Kitsune.CollectEmberOnce() then
                    notify("Kitsune Embers", "No live embers found.", 2.5)
                end
            else
                Kitsune.StopAll()
                notify("Kitsune Island", "Stopped.", 2.5)
            end
        end,
    })
end

-- ==============================================================================
-- BOOT & CLEANUP
-- ==============================================================================
setupListeners()
pcall(BuildUI)

table.insert(_conns, RunService.RenderStepped:Connect(function()
    if not isAlive() then return end
    if Config.ESPEnabled then
        pcall(updateESP)
    end
end))

task.spawn(function()
    local lastUI = 0
    while isAlive() do
        local ok, err = pcall(stepAutomation)
        if not ok then
            logError("Kitsune.Step", err)
        end
        local now = os.clock()
        if (now - lastUI) >= 0.75 then
            lastUI = now
            if _ui.ParaStatus then
                setPara(_ui.ParaStatus, Kitsune.FormatStatusCard())
            end
        end
        task.wait(0.25)
    end
end)

getgenv()._PolarKitsuneCleanup = function()
    clearDrawings()
    for _, c in ipairs(_conns) do
        pcall(function() c:Disconnect() end)
    end
    table.clear(_conns)
end

Polar.Kitsune = Kitsune
getgenv().PolarKitsune = Kitsune

return Kitsune
