--[[
    ==============================================================================
    POLAR HUB | GLOBAL TELEPORT & SMART TRAVEL ENGINE (polar_teleport.lua)
    Standalone, hot-reloadable module exposed globally via:
      - Polar.Teleport / getgenv().PolarTeleport
      - Polar.Travel   / getgenv().PolarTravel
      - getgenv().PolarBypassTeleport
    Includes:
      - Safe Tween Movement (MoveDirectly) with collision cache & dynamic speed
      - Sea 1 Underwater City, Sea 2 Cursed Ship, Sea 3 Beautiful Pirate Domain
      - Sea 3 Boat Castle crossed portals (A<->MansionB, B<->HydraA, C<->TikiC)
      - NewIslandLOD (Global.fakeIslandMap) portal coordinate cache
      - Home Point (TeleportToSpawn) chaining & shortest-time Dijkstra router
      - Submarine Worker / Worker2 (Tiki <-> Submerged Island <-> 15 destinations)
    ==============================================================================
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait(0.1)
    LocalPlayer = Players.LocalPlayer
end

local Remotes = ReplicatedStorage:WaitForChild("Remotes", 5)
local CommF = Remotes and Remotes:WaitForChild("CommF_", 5)
local NetModule = ReplicatedStorage:WaitForChild("Modules", 5) and ReplicatedStorage.Modules:WaitForChild("Net", 5)
local Net = nil
pcall(function()
    if NetModule then
        Net = require(NetModule)
    end
end)

local Polar = getgenv().Polar or {}
getgenv().Polar = Polar

local function travelTokenIsCurrent(token)
    local travel = Polar.Travel or getgenv().PolarTravel
    return token == nil or (travel and travel._cancelToken == token) == true
end

local function getTaskContext(opts)
    if type(opts) == "table" and type(opts.context) == "table" then return opts.context end
    local forge = Polar.Forge or getgenv().PolarForge
    if forge and type(forge.GetCurrentContext) == "function" then
        return forge:GetCurrentContext()
    end
    return nil
end

local function movementContextIsCurrent(ctx)
 if ctx == nil then return true end
 if type(ctx.IsCurrent) ~= "function" or ctx:IsCurrent() ~= true then return false end
 if type(ctx.Owns) == "function" and ctx:Owns("travel") ~= true then return false end
 return true
end

-- Clean cancel of any prior tween on hot-reload while preserving user preferences
local myTeleportSession = (tonumber(getgenv()._PolarTeleportSessionId) or 0) + 1
getgenv()._PolarTeleportSessionId = myTeleportSession
if Polar.Teleport and type(Polar.Teleport.Cancel) == "function" then
    pcall(function() Polar.Teleport:Cancel() end)
end
if Polar.Travel and type(Polar.Travel.Cancel) == "function" then
    pcall(Polar.Travel.Cancel, Polar.Travel)
end

local _prevTweenSpeed = math.clamp(tonumber((Polar.Teleport and Polar.Teleport.TweenSpeed) or getgenv().PolarTweenSpeed) or 175, 50, 230)
local _prevTravel = type(Polar.Travel) == "table" and {
    Enabled = Polar.Travel.Enabled,
    AllowHomeTeleport = Polar.Travel.AllowHomeTeleport,
    MinSaveSeconds = Polar.Travel.MinSaveSeconds,
    PortalLoadWaitSec = Polar.Travel.PortalLoadWaitSec,
    PortalMaxStreamWaitSec = Polar.Travel.PortalMaxStreamWaitSec,
    LastRoute = Polar.Travel.LastRoute,
} or nil

-- Módulo de Teletransporte
Polar.Teleport = Polar.Teleport or {}
Polar.Teleport.IsTeleporting = false
Polar.Teleport.ActiveTween = nil
Polar.Teleport._moveToken = 0
Polar.Teleport.TweenSpeed = _prevTweenSpeed
getgenv().PolarTweenSpeed = Polar.Teleport.TweenSpeed

local activeTween = nil

local function CancelActiveTween()
 Polar.Teleport._moveToken = (Polar.Teleport._moveToken or 0) + 1
 if activeTween then
  pcall(function()
   activeTween:Cancel()
  end)
  activeTween = nil
 end
 Polar.Teleport.ActiveTween = nil
end

function Polar.Teleport:Cancel()
 CancelActiveTween()
 self.IsTeleporting = false
 self._activeOwner = nil
 self._routeState = nil
 local travel = Polar.Travel or getgenv().PolarTravel
 if travel and type(travel.Cancel) == "function" then
  pcall(travel.Cancel, travel)
 end
end

function Polar.Teleport:CancelOwner(owner)
 if owner == nil then return false end
 local travel = Polar.Travel or getgenv().PolarTravel
 local ownsTeleport = self._activeOwner == owner
 local ownsTravel = travel and travel._activeOwner == owner
 local ownsRoute = self._routeState and self._routeState.owner == owner
 if not ownsTeleport and not ownsTravel and not ownsRoute then return false end
 CancelActiveTween()
 self.IsTeleporting = false
 if ownsTeleport then self._activeOwner = nil end
 if ownsRoute then self._routeState = nil end
 if ownsTravel and type(travel.CancelOwner) == "function" then
  pcall(travel.CancelOwner, travel, owner)
 elseif ownsTravel and type(travel.Cancel) == "function" then
  pcall(travel.Cancel, travel)
 end
 return true
end

local CORE_COLLIDABLE_PARTS = {
 HumanoidRootPart = true,
 Torso = true,
 UpperTorso = true,
 LowerTorso = true,
 Head = true
}

local function RestoreLimbCollision(char, savedMap)
 if not char or not savedMap then return end
 for part, origCollide in pairs(savedMap) do
  if part and part.Parent and part:IsA("BasePart") then
   pcall(function()
    part.CanCollide = CORE_COLLIDABLE_PARTS[part.Name] and true or origCollide
   end)
  end
 end
end

local function MoveDirectly(targetCFrame, opts)
 opts = type(opts) == "table" and opts or {}
 local ctx = getTaskContext(opts)
 if not movementContextIsCurrent(ctx) then return false end
 opts.context = ctx
 local routeOwner = ctx and ctx.id or opts.owner or Polar.Teleport._activeOwner
  or (Polar.Travel and Polar.Travel._activeOwner) or "manual_travel"
 Polar.Teleport._activeOwner = routeOwner
 if Polar.Travel and Polar.Travel._activeOwner == nil then
  Polar.Travel._activeOwner = routeOwner
 end
 if typeof(targetCFrame) == "Vector3" then
  targetCFrame = CFrame.new(targetCFrame)
 end
 local char = LocalPlayer.Character
 local hrp = char and char:FindFirstChild("HumanoidRootPart")
 local hum = char and char:FindFirstChildOfClass("Humanoid")
 if not hrp or not hum or hum.Health <= 0 then return false end

 local snapDist = tonumber(opts.snapDist) or 15
 local dist = (hrp.Position - targetCFrame.Position).Magnitude

 -- Solo hacer TP instantaneo si ya estamos muy cerca (<= snapDist studs)
 if dist <= snapDist then
  CancelActiveTween()
  hrp.CFrame = targetCFrame
  hrp.AssemblyLinearVelocity = Vector3.zero
  hrp.AssemblyAngularVelocity = Vector3.zero
  return true
 end

 CancelActiveTween()
 local myToken = Polar.Teleport._moveToken
 Polar.Teleport.IsTeleporting = true

 local oldPlatformStand = hum.PlatformStand
 hum.PlatformStand = true

 local bp = hrp:FindFirstChild("Polar_MoveVelocity")
 if not bp then
  bp = Instance.new("BodyVelocity")
  bp.Name = "Polar_MoveVelocity"
  bp.Velocity = Vector3.zero
  bp.MaxForce = Vector3.new(1e9, 1e9, 1e9)
  bp.Parent = hrp
 else
  bp.Velocity = Vector3.zero
 end

 -- Cachear partes BasePart del personaje para evitar char:GetDescendants() por frame
 -- y restaurar CanCollide limpio al terminar (seguro ante CheckTeleportGlitchFix)
 local cachedParts = {}
 local savedCanCollide = {}
 local function TrackPart(inst)
  if inst and inst:IsA("BasePart") and savedCanCollide[inst] == nil then
   savedCanCollide[inst] = inst.CanCollide
   table.insert(cachedParts, inst)
  end
 end
 for _, v in ipairs(char:GetDescendants()) do
  TrackPart(v)
 end
 local descAddedConn = char.DescendantAdded:Connect(TrackPart)

 local nclConn = RunService.Stepped:Connect(function()
  if Polar.Teleport._moveToken ~= myToken or not char.Parent or hum.Health <= 0 then
   return
  end
  for _, part in ipairs(cachedParts) do
   if part.Parent then
    part.CanCollide = false
   end
  end
 end)

 local arrived = false
 local function GetConfiguredTweenSpeed()
   local requestedSpeed = tonumber(opts.speed)
   if requestedSpeed and requestedSpeed > 10 then
    return math.clamp(requestedSpeed, 10, 230)
  end
  local raw = (Polar.Teleport and Polar.Teleport.TweenSpeed) or getgenv().PolarTweenSpeed or 175
  return math.clamp(tonumber(raw) or 175, 10, 230)
 end

 local function DoTween(cframeTarget)
  while Polar.Teleport._moveToken == myToken and movementContextIsCurrent(ctx) and hrp.Parent and hum.Parent and hum.Health > 0 do
   local tDist = (hrp.Position - cframeTarget.Position).Magnitude
   if tDist <= 5 then
    arrived = true
    return
   end

   local segSpeed = GetConfiguredTweenSpeed()
   local duration = math.max(0.05, tDist / segSpeed)
   local tInfo = TweenInfo.new(duration, Enum.EasingStyle.Linear)
   local tween = TweenService:Create(hrp, tInfo, {CFrame = cframeTarget})
   activeTween = tween
   Polar.Teleport.ActiveTween = tween

   local finished = false
   local speedChanged = false
   local completedConn = tween.Completed:Connect(function()
    finished = true
   end)
   tween:Play()

   while not finished do
    if Polar.Teleport._moveToken ~= myToken or not movementContextIsCurrent(ctx) or not hrp.Parent or not hum.Parent or hum.Health <= 0 then
     pcall(function() tween:Cancel() end)
     if completedConn then pcall(function() completedConn:Disconnect() end) end
     if activeTween == tween then activeTween = nil end
     if Polar.Teleport.ActiveTween == tween then Polar.Teleport.ActiveTween = nil end
     return
    end
    local liveSpeed = GetConfiguredTweenSpeed()
    if math.abs(liveSpeed - segSpeed) >= 2 then
     speedChanged = true
     pcall(function() tween:Cancel() end)
     break
    end
    task.wait(0.05)
   end

   if completedConn then pcall(function() completedConn:Disconnect() end) end
   if activeTween == tween then activeTween = nil end
   if Polar.Teleport.ActiveTween == tween then Polar.Teleport.ActiveTween = nil end

   if not speedChanged then
    if (hrp.Position - cframeTarget.Position).Magnitude <= 15 then
     arrived = true
    end
    return
   end
  end
 end

 DoTween(targetCFrame)

 if Polar.Teleport._moveToken == myToken and movementContextIsCurrent(ctx) and hrp and hrp.Parent and hum and hum.Parent and hum.Health > 0 then
  if (hrp.Position - targetCFrame.Position).Magnitude <= 15 then
   hrp.CFrame = targetCFrame
   hrp.AssemblyLinearVelocity = Vector3.zero
   hrp.AssemblyAngularVelocity = Vector3.zero
   arrived = true
  end
 end

 if nclConn then pcall(function() nclConn:Disconnect() end) end
 if descAddedConn then pcall(function() descAddedConn:Disconnect() end) end
 RestoreLimbCollision(char, savedCanCollide)
 if bp and bp.Parent then bp:Destroy() end
 if hum and hum.Parent then hum.PlatformStand = oldPlatformStand end
 if Polar.Teleport._moveToken == myToken then
  Polar.Teleport.IsTeleporting = false
 end
 return arrived
end

local function hasNameKeyword(value, keywords)
 local lower = string.lower(tostring(value or ""))
 for _, keyword in ipairs(keywords) do
  if string.find(lower, keyword, 1, true) then return true end
 end
 return false
end

local function isNpcOrEntityTouchPart(part)
 local excluded = { "npc", "quest", "giver", "enemy", "player", "character", "chest", "haki" }
 if hasNameKeyword(part.Name, excluded) then return true end
 local parent = part.Parent
 return parent ~= nil and hasNameKeyword(parent.Name, excluded)
end

local function findCursedShipDoor(origin, radius, keywords)
 local bestDoor = nil
 local bestDist = radius
 for _, obj in ipairs(workspace:GetDescendants()) do
  if obj:IsA("TouchTransmitter") then
   local part = obj.Parent
   if part and part:IsA("BasePart") then
    local dist = (part.Position - origin).Magnitude
    if dist < radius and not isNpcOrEntityTouchPart(part) then
     if hasNameKeyword(part.Name, keywords) then return part end
     if dist < bestDist then
      bestDoor = part
      bestDist = dist
     end
    end
   end
  end
 end
 return bestDoor
end

local function FindCursedShipEntrance()
 return findCursedShipDoor(
  Vector3.new(943, 121, 1269),
  400,
  { "ship", "cursed", "entrance", "portal", "door" }
 )
end

local function FindCursedShipExit()
 return findCursedShipDoor(
  Vector3.new(920, 125, 32800),
  500,
  { "exit", "leave", "door", "ship", "portal" }
 )
end

local _sea3PortalLockCache = {}

local function IsSea3SubmergedPos(pos)
 return pos and pos.Y < -1000 and (Vector2.new(pos.X - 10533, pos.Z - 9940).Magnitude < 4500)
end

local function IsSea3BeautifulDomainPos(pos)
 if not pos then return false end
 if pos.Y < -50 or pos.Y > 250 then return false end
 local domainCenter = Vector3.new(5366.5, 71.1, -225.9)
 pcall(function()
  local origin = workspace:FindFirstChild("_WorldOrigin")
  local locs = origin and origin:FindFirstChild("Locations")
  local dom = locs and locs:FindFirstChild("Beautiful Pirate Domain")
  if dom and dom:IsA("BasePart") then domainCenter = dom.Position end
 end)
 return (pos - domainCenter).Magnitude <= 320
end

local function EnsureSubmergedMapLoaded()
 local ok = false
 pcall(function()
  local controllers = ReplicatedStorage:FindFirstChild("Controllers")
  local mapServices = controllers and controllers:FindFirstChild("MapServices")
  local mod = mapServices and mapServices:FindFirstChild("SubmergedIslandController")
  if mod then
   local ctrl = require(mod)
   if ctrl then
    if ctrl.IsMapInWorkspace and not ctrl:IsMapInWorkspace() then
     if ctrl.LockState then ctrl:LockState() end
     if ctrl.LoadMap then ctrl:LoadMap() end
     task.wait(0.35)
     if ctrl.UnlockState then ctrl:UnlockState() end
    end
    ok = true
   end
  end
 end)
 return ok
end

local function GetBoatCastleEntryCF(model)
 if not model then return nil end
 local hb = model:FindFirstChild("Hitbox")
 if hb and hb:IsA("BasePart") then return hb.CFrame end
 local piv = model:GetAttribute("Pivot")
 if typeof(piv) == "CFrame" then return piv end
 return nil
end

local function TrySea3BoatCastlePortal(hrp, targetPos)
 if not hrp or not targetPos or not Net then return false end
 local directDist = (hrp.Position - targetPos).Magnitude
 if directDist < 2200 then return false end

 local function IsPortalUnlocked(name)
  local unlocked = _sea3PortalLockCache[name]
  if unlocked == nil then
   local infoOk, info = pcall(function()
    return Net:RemoteFunction("BoatCastleTeleporters"):InvokeServer("GetInfo", name)
   end)
   if infoOk and type(info) == "table" and type(info.isUnlocked) == "boolean" then
    unlocked = info.isUnlocked
    _sea3PortalLockCache[name] = unlocked
   end
  end
  return unlocked == true
 end

 local tagged = {}
 pcall(function()
  tagged = CollectionService:GetTagged("BoatCastleTeleporter")
 end)

 local byName = {}
 for _, model in ipairs(tagged) do
  if model:IsA("Model") and model:GetAttribute("Pivot") then
   byName[model.Name] = byName[model.Name] or {}
   table.insert(byName[model.Name], model)
  end
 end

 local bestName, bestA, bestEntryCF, bestDestCF, bestSave = nil, nil, nil, nil, 800
 for name, list in pairs(byName) do
  if IsPortalUnlocked(name) then
   if #list >= 2 then
    for _, pA in ipairs(list) do
     local entryCF = GetBoatCastleEntryCF(pA)
     if entryCF then
      for _, pB in ipairs(list) do
       if pB ~= pA then
        local pivB = pB:GetAttribute("Pivot")
        if typeof(pivB) == "CFrame" then
         local portalCost = (hrp.Position - entryCF.Position).Magnitude + (pivB.Position - targetPos).Magnitude + 350
         local save = directDist - portalCost
         if save > bestSave then
          bestSave = save
          bestName = name
          bestA = pA
          bestEntryCF = entryCF
          bestDestCF = pivB
         end
        end
       end
      end
     end
    end
   elseif name == "MapTeleportC" and #list == 1 then
    local pA = list[1]
    local entryCF = GetBoatCastleEntryCF(pA)
    local castlePiv = CFrame.new(-5085, 319, -3156)
    local tikiPiv = CFrame.new(-16813.4, 61.6, 304.9)
    if entryCF then
     local destCF = ((entryCF.Position - tikiPiv.Position).Magnitude < 500) and castlePiv or tikiPiv
     local portalCost = (hrp.Position - entryCF.Position).Magnitude + (destCF.Position - targetPos).Magnitude + 350
     local save = directDist - portalCost
     if save > bestSave then
      bestSave = save
      bestName = name
      bestA = pA
      bestEntryCF = entryCF
      bestDestCF = destCF
     end
    end
   end
  end
 end

 -- Allow Castle <-> Tiki routing even when neither island is currently streamed in
 if not byName["MapTeleportC"] and IsPortalUnlocked("MapTeleportC") then
  local cEntry = CFrame.new(-5097.1, 318.5, -3178.4)
  local cPiv = CFrame.new(-5085, 319, -3156)
  local tEntry = CFrame.new(-16799.1, 84.3, 291.1)
  local tPiv = CFrame.new(-16813.4, 61.6, 304.9)

  local cCost = (hrp.Position - cEntry.Position).Magnitude + (tPiv.Position - targetPos).Magnitude + 350
  if (directDist - cCost) > bestSave then
   bestSave = directDist - cCost
   bestName = "MapTeleportC"
   bestA = nil
   bestEntryCF = cEntry
   bestDestCF = tPiv
  end

  local tCost = (hrp.Position - tEntry.Position).Magnitude + (cPiv.Position - targetPos).Magnitude + 350
  if (directDist - tCost) > bestSave then
   bestSave = directDist - tCost
   bestName = "MapTeleportC"
   bestA = nil
   bestEntryCF = tEntry
   bestDestCF = cPiv
  end
 end

 if bestEntryCF and bestDestCF then
  if (hrp.Position - bestEntryCF.Position).Magnitude > 16 then
   MoveDirectly(bestEntryCF)
  end
  local cChar = LocalPlayer.Character
  local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
  if cHrp and (cHrp.Position - bestEntryCF.Position).Magnitude <= 35 then
   if (not bestA or not bestA.Parent) and bestName then
    for _ = 1, 8 do
     local refreshed = {}
     pcall(function() refreshed = CollectionService:GetTagged("BoatCastleTeleporter") end)
     for _, model in ipairs(refreshed) do
      if model.Name == bestName then
       local mCF = GetBoatCastleEntryCF(model)
       if mCF and (mCF.Position - cHrp.Position).Magnitude <= 90 then
        bestA = model
        bestEntryCF = mCF
        break
       end
      end
     end
     if bestA then break end
     task.wait(0.15)
    end
   end

   if bestA then
    cHrp.CFrame = bestEntryCF
    cHrp.AssemblyLinearVelocity = Vector3.zero
    task.wait(0.15)
    local tpOk, tpRes = pcall(function()
     return Net:RemoteFunction("BoatCastleTeleporters"):InvokeServer("InitiateTeleport", bestA)
    end)
    if tpOk and tpRes then
     local destIsland = ((bestDestCF.Position - Vector3.new(-16813.4, 61.6, 304.9)).Magnitude < 500) and "TikiOutpost" or "Boat Castle"
     local wMin = (Polar.Travel and tonumber(Polar.Travel.PortalLoadWaitSec)) or 1.0
     local wMax = math.max(wMin, (Polar.Travel and tonumber(Polar.Travel.PortalMaxStreamWaitSec)) or 3.0)
     local tStart = os.clock()
     while true do
      cHrp.CFrame = bestDestCF
      cHrp.AssemblyLinearVelocity = Vector3.zero
      cHrp.AssemblyAngularVelocity = Vector3.zero
      task.wait(0.1)
      local elapsed = os.clock() - tStart
      local mapF = workspace:FindFirstChild("Map")
      local islandLoaded = (mapF and mapF:FindFirstChild(destIsland) ~= nil) or false
      if elapsed >= wMin and (islandLoaded or elapsed >= wMax) then
       break
      end
     end
     return (cHrp.Position - bestDestCF.Position).Magnitude <= 220
    end
   end
  end
 end
 return false
end

local function PickBestSubmarineDestination(targetPos)
 if not Net then return nil, math.huge end
 local pickName, bestCost = nil, math.huge
 local beli = 0
 pcall(function()
  local d = LocalPlayer:FindFirstChild("Data")
  local b = d and d:FindFirstChild("Beli")
  if b then beli = tonumber(b.Value) or 0 end
 end)
 pcall(function()
  local subRF = Net:RemoteFunction("SubmarineTransportation")
  local avail = subRF:InvokeServer("GetAvailableLocations")
  if type(avail) == "table" then
   for k, entry in pairs(avail) do
    local locName = type(entry) == "table" and (entry.Name or entry.Location or entry.Id) or (type(k) == "string" and k or tostring(entry))
    local price = type(entry) == "table" and (tonumber(entry.TransportationPrice) or 0) or 0
    local endLoc = type(entry) == "table" and entry.EndLocation or nil
    if locName and string.lower(locName) ~= "submerged island" and price <= beli then
     local endPos = nil
     if typeof(endLoc) == "CFrame" then
      endPos = endLoc.Position
     elseif typeof(endLoc) == "Vector3" then
      endPos = endLoc
     else
      local o = workspace:FindFirstChild("_WorldOrigin")
      local locs = o and o:FindFirstChild("Locations")
      local lp = locs and locs:FindFirstChild(locName)
      if lp and lp:IsA("BasePart") then endPos = lp.Position end
     end
     local d = endPos and (endPos - targetPos).Magnitude or 99999
     if d < bestCost then
      bestCost = d
      pickName = locName
     end
    end
   end
  end
 end)
 return pickName, bestCost
end

local function GetExactNpcCFrame(npcName, fallbackPos, requireSubmerged)
 local function checkContainer(folder)
  if not folder then return nil end
  local npc = folder:FindFirstChild(npcName)
  if npc then
   local ok, cf = pcall(function() return npc:GetPivot() end)
   if ok and typeof(cf) == "CFrame" then
    local sub = IsSea3SubmergedPos(cf.Position)
    if requireSubmerged == nil or sub == requireSubmerged then
     return cf
    end
   end
  end
  return nil
 end
 return checkContainer(workspace:FindFirstChild("NPCs"))
  or checkContainer(ReplicatedStorage:FindFirstChild("NPCs"))
  or CFrame.new(fallbackPos)
end

local function ExitSubmergedViaSubmarine(targetPos, cancelToken)
 local ctx = getTaskContext()
 cancelToken = cancelToken or (Polar.Travel and Polar.Travel._cancelToken)
 if not travelTokenIsCurrent(cancelToken) or not movementContextIsCurrent(ctx) then return false end
 if not Net then return false end
 local cChar = LocalPlayer.Character
 local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
 if not cHrp or not IsSea3SubmergedPos(cHrp.Position) then return false end

 local sw2CF = GetExactNpcCFrame("Submarine Worker2", Vector3.new(11427.92, -2156.36, 9726.24), true)
 if (cHrp.Position - sw2CF.Position).Magnitude > 14 then
  MoveDirectly(sw2CF * CFrame.new(0, 2, 3))
  if not travelTokenIsCurrent(cancelToken) or not movementContextIsCurrent(ctx) then return false end
 end

 cChar = LocalPlayer.Character
 cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
 if not cHrp then return false end
 if not IsSea3SubmergedPos(cHrp.Position) then return true end
 if (cHrp.Position - sw2CF.Position).Magnitude > 24 then return false end

 for _ = 1, 6 do
  if not travelTokenIsCurrent(cancelToken) or not movementContextIsCurrent(ctx) then return false end
  local npcs = workspace:FindFirstChild("NPCs")
  local npc = npcs and npcs:FindFirstChild("Submarine Worker2")
  if npc then
   sw2CF = npc:GetPivot()
   break
  end
  task.wait(0.1)
 end

 cHrp.CFrame = sw2CF * CFrame.new(0, 2, 3)
 cHrp.AssemblyLinearVelocity = Vector3.zero
 task.wait(0.2)
 if not travelTokenIsCurrent(cancelToken) or not movementContextIsCurrent(ctx) then return false end

 local left = false
 local pickName = PickBestSubmarineDestination(targetPos) or "Tiki Outpost"
 for attempt = 1, 2 do
  if not travelTokenIsCurrent(cancelToken) or not movementContextIsCurrent(ctx) then return false end
  local okT, resT = pcall(function()
   return Net:RemoteFunction("SubmarineTransportation"):InvokeServer("InitiateTeleport", pickName)
  end)
  if okT and (type(resT) == "table" or resT == true) then
   left = true
   break
  end
  if attempt == 1 then
   cHrp.CFrame = sw2CF * CFrame.new(0, 2, 3)
   cHrp.AssemblyLinearVelocity = Vector3.zero
   task.wait(0.3)
  end
 end

 if not left then
  pcall(function()
   Net:RemoteFunction("SubmarineWorkerSpeak"):InvokeServer("LeaveAbnormally")
  end)
  pcall(function()
   Net:RemoteFunction("SubmarineTransportation"):InvokeServer("LeaveAbnormally")
  end)
 end
 for _ = 1, 12 do
  if not travelTokenIsCurrent(cancelToken) or not movementContextIsCurrent(ctx) then return false end
  task.wait(0.25)
  local aChar = LocalPlayer.Character
  local aHrp = aChar and aChar:FindFirstChild("HumanoidRootPart")
  if aHrp and not IsSea3SubmergedPos(aHrp.Position) then
   aHrp.AssemblyLinearVelocity = Vector3.zero
   return true
  end
 end
 return false
end

local function EnterSubmergedViaTiki(cancelToken)
 if not travelTokenIsCurrent(cancelToken) then return false end
 EnsureSubmergedMapLoaded()
 local cChar = LocalPlayer.Character
 local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
 if not cHrp then return false end
 if IsSea3SubmergedPos(cHrp.Position) then return true end
 if not Net then return false end

 local killedTikiBoss = false
 if Polar.Travel and type(Polar.Travel.GetUnlockState) == "function" then
  killedTikiBoss = (Polar.Travel.GetUnlockState(false).killedTikiBoss == true)
 else
  local okAsk, resAsk = pcall(function()
   return Net:RemoteFunction("SubmarineWorkerSpeak"):InvokeServer("AskKilledTikiBoss")
  end)
  killedTikiBoss = (okAsk and resAsk == true)
 end
 if not killedTikiBoss then return false end

 local swCF = GetExactNpcCFrame("Submarine Worker", Vector3.new(-16269.40, 24.00, 1371.70), false)
 if (cHrp.Position - swCF.Position).Magnitude > 2200 then
  if Polar.Travel and type(Polar.Travel.RunSurfaceShortcuts) == "function" then
   Polar.Travel.RunSurfaceShortcuts(cHrp, swCF.Position, { allowSubmarine = false })
  else
   TrySea3BoatCastlePortal(cHrp, swCF.Position)
  end
  cChar = LocalPlayer.Character
  cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
 end
 if not travelTokenIsCurrent(cancelToken) then return false end
 if cHrp and (cHrp.Position - swCF.Position).Magnitude > 14 then
  MoveDirectly(swCF * CFrame.new(0, 2, 3))
 end

 cChar = LocalPlayer.Character
 cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
 if not cHrp then return false end
 if IsSea3SubmergedPos(cHrp.Position) then return true end
 if (cHrp.Position - swCF.Position).Magnitude > 24 then return false end

 -- Wait briefly after arrival so server position and NPC streaming sync before remote invoke
 for _ = 1, 8 do
  if not travelTokenIsCurrent(cancelToken) then return false end
  local npcs = workspace:FindFirstChild("NPCs")
  local npc = npcs and npcs:FindFirstChild("Submarine Worker")
  if npc then
   swCF = npc:GetPivot()
   break
  end
  task.wait(0.1)
 end

 cHrp.CFrame = swCF * CFrame.new(0, 2, 3)
 cHrp.AssemblyLinearVelocity = Vector3.zero
 task.wait(0.25)

 for attempt = 1, 3 do
  if not travelTokenIsCurrent(cancelToken) then return false end
  local okTravel, resTravel = pcall(function()
   return Net:RemoteFunction("SubmarineWorkerSpeak"):InvokeServer("TravelToSubmergedIsland")
  end)
  if okTravel and resTravel then
   for _ = 1, 12 do
    if not travelTokenIsCurrent(cancelToken) then return false end
    task.wait(0.25)
    local aChar = LocalPlayer.Character
    local aHrp = aChar and aChar:FindFirstChild("HumanoidRootPart")
    if aHrp and IsSea3SubmergedPos(aHrp.Position) then
     aHrp.AssemblyLinearVelocity = Vector3.zero
     return true
    end
   end
  end
  if attempt < 3 then
   cChar = LocalPlayer.Character
   cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
   if cHrp and (cHrp.Position - swCF.Position).Magnitude <= 24 then
    cHrp.CFrame = swCF * CFrame.new(0, 2, 3)
    cHrp.AssemblyLinearVelocity = Vector3.zero
   end
   task.wait(0.35)
  end
 end
 return false
end

local function MoveViaSea3SurfaceShortcuts(hrp, targetPos, opts)
 if not hrp or not targetPos then return hrp end
 if Polar.Travel and type(Polar.Travel.RunSurfaceShortcuts) == "function" then
  return Polar.Travel.RunSurfaceShortcuts(hrp, targetPos, opts)
 end
 TrySea3BoatCastlePortal(hrp, targetPos)
 local cChar = LocalPlayer.Character
 return (cChar and cChar:FindFirstChild("HumanoidRootPart")) or hrp
end

-- ==================== GLOBAL SMART TRAVEL ROUTER (Polar.Travel) ====================
-- Unifies:
--   0. Home Point (CommF_:InvokeServer("TeleportToSpawn"), Level >= 30, fuera de combate/cooldown, Sea 1/2/3)
--   1. Boat Castle MapTeleportA <-> Turtle.MapTeleportB (Castle <-> Mansion/Turtle, requestEntrance, DefeatedIndraTrueForm)
--   2. Boat Castle MapTeleportB <-> Waterfall.MapTeleportA (Castle <-> Hydra/Waterfall, requestEntrance, DefeatedIndraTrueForm)
--   3. Boat Castle MapTeleportC <-> TikiOutpost.MapTeleportC (Castle <-> Tiki Outpost, BoatCastleTeleporters RF, isUnlocked)
--   4. Submarine Worker (Tiki <-> Submerged Island, AskKilledTikiBoss)
--   5. Submarine Worker2 (Submerged Island -> 15 Sea 3 islands, SubmarineTransportation RF)
-- Automatically chains Home + 1-hop / 2-hop portals and submarine rides via shortest-time Dijkstra.
Polar.Travel = Polar.Travel or {}
getgenv().PolarTravel = Polar.Travel

do
 local Travel = Polar.Travel
 Travel.Enabled = (Travel.Enabled ~= false)
 Travel._cancelToken = tonumber(Travel._cancelToken) or 0
 function Travel:Cancel()
  self._cancelToken = (tonumber(self._cancelToken) or 0) + 1
  self._activeOwner = nil
 end
 function Travel:CancelOwner(owner)
  if owner == nil or self._activeOwner ~= owner then return false end
  self._cancelToken = (tonumber(self._cancelToken) or 0) + 1
  self._activeOwner = nil
  return true
 end
 Travel.AllowHomeTeleport = (Travel.AllowHomeTeleport ~= false)
 Travel.MinSaveSeconds = Travel.MinSaveSeconds or 4.0
 Travel.HomeOverheadSec = 2.4
 Travel.PortalOverheadSec = 3.0
 Travel.PortalLoadWaitSec = Travel.PortalLoadWaitSec or 1.0
 Travel.PortalMaxStreamWaitSec = Travel.PortalMaxStreamWaitSec or 3.0
 Travel.SubDiveOverheadSec = 6.5
 Travel.SubExitOverheadSec = 3.5
 Travel.LastRoute = Travel.LastRoute or nil

 local CACHE_TTL = 120
 local SUB_CACHE_TTL = 60
 local _unlockCache = { checkedAt = 0, indra = false, tikiC = false, killedTikiBoss = false }
 local _subLocCache = { checkedAt = 0, list = nil }
 local _portalCooldown = {}
 local _lodPortalCache = {}
 local _lodPortalScannedAt = 0
 local _homeCooldownUntil = 0
 local _homeRetryAfter = 0

 -- Exact Update 31 Hitbox & Pivot coordinates verified live from Global.fakeIslandMap (PlaceVersion 479)
 local FALLBACK_NODES = {
  CastleHub = Vector3.new(-5084.72705078125, 318.50201416015625, -3155.85791015625),
  CastleA = Vector3.new(-5060.41162109375, 318.50201416015625, -3193.224853515625),
  CastleB = Vector3.new(-5027.0302734375, 318.50201416015625, -3206.70361328125),
  CastleCEntry = Vector3.new(-5097.1318359375, 318.50201416015625, -3178.3984375),
  CastleCPivot = Vector3.new(-5084.72705078125, 318.50201416015625, -3155.85791015625),
  HydraA = Vector3.new(5650.94775390625, 1017.2747802734376, -350.3791809082031),
  MansionB = Vector3.new(-12463.6025390625, 378.3270568847656, -7566.0830078125),
  TikiCEntry = Vector3.new(-16799.091796875, 84.32279968261719, 291.0728454589844),
  TikiCPivot = Vector3.new(-16813.439453125, 61.606449127197266, 304.87396240234375),
  SubWorkerSurface = Vector3.new(-16269.40, 24.00, 1371.70),
  SubWorkerUnderwater = Vector3.new(11427.92, -2156.36, 9726.24),
  SubmergedLanding = Vector3.new(10780.64, -2088.41, 9260.45),
 }

 -- Exact Sea 3 Home SpawnPoint names -> Map island folder & fallback coords
 local HOME_SPAWN_ISLAND_MAP = {
  SeaCastle = "Boat Castle",
  BigMansion = "Turtle",
  PineappleTown = "Turtle",
  Hydra1 = "Waterfall",
  Hydra2 = "Waterfall",
  Hydra3 = "Waterfall",
  Tiki = "TikiOutpost",
  GreatTree = "Great Tree",
  HauntedCastle = "Haunted Castle",
  Default = "Port",
  Peanut = "Peanut Island",
  IceCream = "Ice Cream Island",
  Loaf = "CakeLoaf",
  Chocolate = "ChocolateIsland",
  CandyCane = "CandyCane",
  SubmergedIsland = "Submerged Island",
 }

 local HOME_SPAWN_FALLBACKS = {
  SeaCastle = Vector3.new(-5000, 318, -3011),
  BigMansion = Vector3.new(-12551, 341, -7471),
  PineappleTown = Vector3.new(-11353, 333, -10370),
  Hydra1 = Vector3.new(5337, 1006, 264),
  Hydra2 = Vector3.new(3466, 56, 1829),
  Hydra3 = Vector3.new(4515, 55, -1545),
  Tiki = Vector3.new(-16229, 12, 446),
  GreatTree = Vector3.new(2163, 21, -6779),
  HauntedCastle = Vector3.new(-9555, 141, 5459),
  Default = Vector3.new(-331, 19, 5523),
  Peanut = Vector3.new(-2092, 36, -10298),
  IceCream = Vector3.new(-843, 64, -10942),
  Loaf = Vector3.new(-1970, 36, -11917),
  Chocolate = Vector3.new(99, 21, -12053),
  CandyCane = Vector3.new(-1026, 16, -14259),
  SubmergedIsland = Vector3.new(11310, -2136, 9709),
 }

 -- Live-verified 15 destinations returned by SubmarineTransportation:GetAvailableLocations (PlaceVersion 478)
 local DEFAULT_SUB_STOPS = {
  { name = "Tiki Outpost", price = 0, pos = Vector3.new(-16456.46, 530.25, 436.23) },
  { name = "Sea Castle", price = 10000, pos = Vector3.new(-5502.18, 323.67, -2863.46) },
  { name = "Haunted Castle", price = 10000, pos = Vector3.new(-9515.00, 149.19, 5534.05) },
  { name = "Turtle Center", price = 10000, pos = Vector3.new(-12007.98, 339.16, -9178.58) },
  { name = "Turtle Mansion", price = 10000, pos = Vector3.new(-12538.42, 339.39, -7817.07) },
  { name = "Turtle Mountain", price = 10000, pos = Vector3.new(-12856.61, 852.75, -10715.23) },
  { name = "Turtle Entrance", price = 10000, pos = Vector3.new(-10163.96, 340.29, -8320.77) },
  { name = "Port", price = 15000, pos = Vector3.new(-342.43, 23.83, 5547.35) },
  { name = "Hydra Town", price = 20000, pos = Vector3.new(5288.62, 1011.65, 392.43) },
  { name = "Hydra Arena", price = 20000, pos = Vector3.new(5020.95, 174.09, -2011.19) },
  { name = "Great Tree", price = 20000, pos = Vector3.new(4345.09, 575.05, -6159.00) },
  { name = "Cake Land", price = 20000, pos = Vector3.new(-2098.97, 76.39, -12128.36) },
  { name = "Ice Cream Land", price = 20000, pos = Vector3.new(-917.55, 63.36, -10858.70) },
  { name = "Peanut Land", price = 20000, pos = Vector3.new(-2037.80, 13.65, -9948.20) },
  { name = "Chocolate Land", price = 20000, pos = Vector3.new(379.14, 130.21, -12720.84) },
 }

 local function isSea3Active()
  if game.PlaceId == 7449423635 or game.PlaceId == 107567784013444 or game.PlaceId == 100117331123089 then
   return true
  end
  local map = workspace:FindFirstChild("Map")
  if map and (map:FindFirstChild("Boat Castle") or map:FindFirstChild("TikiOutpost") or map:FindFirstChild("Submerged Island")) then
   return true
  end
  local wsMap = workspace:GetAttribute("MAP")
  return wsMap == "Sea3"
 end

 local function getBeli()
  local d = LocalPlayer and LocalPlayer:FindFirstChild("Data")
  local b = d and d:FindFirstChild("Beli")
  return b and (tonumber(b.Value) or 0) or 0
 end

 local function getPlayerLevel()
  local d = LocalPlayer and LocalPlayer:FindFirstChild("Data")
  local lv = d and d:FindFirstChild("Level")
  return lv and (tonumber(lv.Value) or 0) or 0
 end

 local function getTweenSpeed()
  local raw = (Polar.Teleport and Polar.Teleport.TweenSpeed) or getgenv().PolarTweenSpeed or 175
  return math.clamp(tonumber(raw) or 175, 40, 350)
 end

 -- Indexa una sola vez los 6 portales desde NewIslandLOD (Global.fakeIslandMap)
 -- para tener Hitbox.CFrame.Position exacto incluso cuando la isla esta descargada en nil
 local function refreshLODPortalCache()
  local now = os.clock()
  if next(_lodPortalCache) ~= nil and (now - _lodPortalScannedAt) < 120 then
   return
  end
  _lodPortalScannedAt = now
  local globMod = ReplicatedStorage:FindFirstChild("Global")
  if not globMod or not globMod:IsA("ModuleScript") then return end
  local okG, glob = pcall(require, globMod)
  if not okG or type(glob) ~= "table" or type(glob.fakeIslandMap) ~= "table" then return end

  local function findHitboxPos(node)
   if type(node) ~= "table" then return nil end
   local r = node.Root
   if r and r.Name == "Hitbox" and r:IsA("BasePart") then
    return r.CFrame.Position
   end
   if type(node.Children) == "table" then
    for _, cn in pairs(node.Children) do
     local found = findHitboxPos(cn)
     if found then return found end
    end
   end
   return nil
  end

  local function walk(node, islName)
   if type(node) ~= "table" then return end
   local r = node.Root
   if r and (r.Name == "MapTeleportA" or r.Name == "MapTeleportB" or r.Name == "MapTeleportC") then
    local key = islName .. ":" .. r.Name
    local hbPos = findHitboxPos(node)
    local pivAttr = r:GetAttribute("Pivot")
    local pivPos = (typeof(pivAttr) == "CFrame") and pivAttr.Position or nil
    _lodPortalCache[key] = {
     model = r,
     hitbox = hbPos,
     pivot = pivPos,
    }
    return
   end
   if type(node.Children) == "table" then
    for _, cn in pairs(node.Children) do
     walk(cn, islName)
    end
   end
  end

  for fi, data in pairs(glob.fakeIslandMap) do
   if type(data) == "table" and type(data.Instances) == "table" then
    local islName = (typeof(fi) == "Instance") and fi.Name or tostring(fi)
    walk(data.Instances, islName)
   end
  end
 end

 local function getLivePortalPos(parentName, portalName, wantPivot, fallbackPos)
  local map = workspace:FindFirstChild("Map")
  local parent = map and map:FindFirstChild(parentName)
  local model = parent and parent:FindFirstChild(portalName)
  if model and model:IsA("Model") then
   if wantPivot then
    local piv = model:GetAttribute("Pivot")
    if typeof(piv) == "CFrame" then return piv.Position, model end
   end
   local hb = model:FindFirstChild("Hitbox")
   if hb and hb:IsA("BasePart") then return hb.CFrame.Position, model end
  end
  -- Fallback de alta precision: leer Hitbox/Pivot exactos del arbol de NewIslandLOD aunque la isla este descargada
  refreshLODPortalCache()
  local lod = _lodPortalCache[parentName .. ":" .. portalName]
  if lod then
   if wantPivot and lod.pivot then return lod.pivot, lod.model end
   if lod.hitbox then return lod.hitbox, lod.model end
  end
  return fallbackPos, nil
 end

 local function getLiveSubNpcPos(npcName, fallbackPos)
  local wsNpcs = workspace:FindFirstChild("NPCs")
  local n = wsNpcs and wsNpcs:FindFirstChild(npcName)
  if n then
   local ok, p = pcall(function() return n:GetPivot().Position end)
   if ok and typeof(p) == "Vector3" then return p, n end
  end
  local rsNpcs = ReplicatedStorage:FindFirstChild("NPCs")
  local rn = rsNpcs and rsNpcs:FindFirstChild(npcName)
  if rn then
   local ok, p = pcall(function() return rn:GetPivot().Position end)
   if ok and typeof(p) == "Vector3" then return p, nil end
  end
  return fallbackPos, nil
 end

 local function getLiveAnchors()
  local castleA, castleAModel = getLivePortalPos("Boat Castle", "MapTeleportA", false, FALLBACK_NODES.CastleA)
  local castleB, castleBModel = getLivePortalPos("Boat Castle", "MapTeleportB", false, FALLBACK_NODES.CastleB)
  local castleC, castleCModel = getLivePortalPos("Boat Castle", "MapTeleportC", false, FALLBACK_NODES.CastleCEntry)
  local castleCPiv = getLivePortalPos("Boat Castle", "MapTeleportC", true, FALLBACK_NODES.CastleCPivot)
  local hydraA, hydraAModel = getLivePortalPos("Waterfall", "MapTeleportA", false, FALLBACK_NODES.HydraA)
  local mansionB, mansionBModel = getLivePortalPos("Turtle", "MapTeleportB", false, FALLBACK_NODES.MansionB)
  local tikiC, tikiCModel = getLivePortalPos("TikiOutpost", "MapTeleportC", false, FALLBACK_NODES.TikiCEntry)
  local tikiCPiv = getLivePortalPos("TikiOutpost", "MapTeleportC", true, FALLBACK_NODES.TikiCPivot)
  local subSurf = getLiveSubNpcPos("Submarine Worker", FALLBACK_NODES.SubWorkerSurface)
  local subUnder = getLiveSubNpcPos("Submarine Worker2", FALLBACK_NODES.SubWorkerUnderwater)
  return {
   CastleA = castleA, CastleAModel = castleAModel,
   CastleB = castleB, CastleBModel = castleBModel,
   CastleC = castleC, CastleCModel = castleCModel, CastleCPiv = castleCPiv,
   HydraA = hydraA, HydraAModel = hydraAModel,
   MansionB = mansionB, MansionBModel = mansionBModel,
   TikiC = tikiC, TikiCModel = tikiCModel, TikiCPiv = tikiCPiv,
   SubWorkerSurface = subSurf,
   SubWorkerUnderwater = subUnder,
  }
 end

 -- Resuelve el Home Point actual del jugador (LocalPlayer.Data.SpawnPoint -> _WorldOrigin.PlayerSpawns)
 function Travel.GetHomePointInfo()
  local data = LocalPlayer and LocalPlayer:FindFirstChild("Data")
  local spVal = data and data:FindFirstChild("SpawnPoint")
  local spName = spVal and tostring(spVal.Value or "") or ""
  if spName == "" then return nil end

  local pos = nil
  local wo = workspace:FindFirstChild("_WorldOrigin")
  local pSpawns = wo and wo:FindFirstChild("PlayerSpawns")
  if pSpawns then
   local teamName = (LocalPlayer.Team and LocalPlayer.Team.Name) or "Pirates"
   local folders = { pSpawns:FindFirstChild(teamName) }
   for _, f in ipairs(pSpawns:GetChildren()) do
    if f ~= folders[1] then table.insert(folders, f) end
   end
   for _, folder in ipairs(folders) do
    if folder then
     local sp = folder:FindFirstChild(spName)
     if sp then
      if sp:IsA("BasePart") then
       pos = sp.Position
       break
      elseif sp:IsA("Model") then
       local okP, piv = pcall(sp.GetPivot, sp)
       if okP and typeof(piv) == "CFrame" then
        pos = piv.Position
        break
       end
      end
     end
    end
   end
  end

  if not pos and isSea3Active() then
   pos = HOME_SPAWN_FALLBACKS[spName]
  end

  if not pos then
   local char = LocalPlayer.Character
   local lastVal = data and data:FindFirstChild("LastSpawnPoint")
   if char and lastVal and tostring(lastVal.Value or "") == spName then
    local scf = char:GetAttribute("ServerSpawnCFrame")
    if typeof(scf) == "CFrame" then
     pos = scf.Position
    end
   end
  end

  if not pos then return nil end
  return {
   name = spName,
   pos = pos,
   islandName = HOME_SPAWN_ISLAND_MAP[spName],
   isSubmerged = IsSea3SubmergedPos(pos),
  }
 end

 -- Valida si el jugador puede usar el boton Home (TeleportToSpawn) en este preciso momento
 function Travel.CanUseHomeTeleport(opts)
  opts = type(opts) == "table" and opts or {}
  local ctx = getTaskContext(opts)
  local requestedOwner = ctx and ctx.id or opts.owner
  if Travel._activeOwner and Travel._activeOwner ~= requestedOwner then
   return false, "route_busy", nil
  end
  if Travel.AllowHomeTeleport == false or opts.allowHome == false then
   return false, "disabled", nil
  end
  if not CommF then return false, "no_remote", nil end
  if getPlayerLevel() < 30 then return false, "level_lt_30", nil end

  local okSrv, srvNow = pcall(function() return workspace:GetServerTimeNow() end)
  if okSrv and type(srvNow) == "number" and srvNow < (_homeCooldownUntil or 0) then
   return false, "server_cooldown", nil
  end
  if os.clock() < (_homeRetryAfter or 0) then
   return false, "retry_backoff", nil
  end

  -- Verificar estado del controlador oficial HomePoint (no interferir si ya esta en cooldown/teleporte)
  local homeBusy = false
  pcall(function()
   local ctrls = ReplicatedStorage:FindFirstChild("Controllers")
   local ui = ctrls and ctrls:FindFirstChild("UI")
   local hpMod = ui and ui:FindFirstChild("HomePoint")
   if hpMod and hpMod:IsA("ModuleScript") then
    local hp = require(hpMod)
    if type(hp) == "table" and hp._isTeleporting == true then
     homeBusy = true
    end
   end
  end)
  if homeBusy then return false, "home_busy", nil end

  local char = LocalPlayer.Character
  local hum = char and char:FindFirstChildOfClass("Humanoid")
  if not char or not hum or hum.Health <= 0 then return false, "dead", nil end
  if hum.Sit then return false, "seated", nil end
  if char:GetAttribute("InCombat") == true then return false, "in_combat", nil end
  local okTag, isTp = pcall(CollectionService.HasTag, CollectionService, LocalPlayer, "Teleporting")
  if okTag and isTp then return false, "teleporting", nil end

  -- Verificar indicador visual InCombat en PlayerGui
  local inCombatGui = false
  pcall(function()
   local pg = LocalPlayer:FindFirstChild("PlayerGui")
   local main = pg and pg:FindFirstChild("Main")
   local bh = main and main:FindFirstChild("BottomHUDList")
   local ic = bh and bh:FindFirstChild("InCombat")
   if ic and ic:IsA("GuiObject") and ic.Visible then
    inCombatGui = true
   end
  end)
  if inCombatGui then return false, "in_combat_gui", nil end

  local info = Travel.GetHomePointInfo()
  if not info or not info.pos then return false, "unknown_spawn", nil end
  return true, "ok", info
 end

 function Travel.IsSubmergedPos(pos)
  return IsSea3SubmergedPos(pos)
 end

 function Travel.GetUnlockState(forceRefresh)
  local now = os.clock()
  if not forceRefresh and _unlockCache.checkedAt > 0 and (now - _unlockCache.checkedAt) < CACHE_TTL then
   return _unlockCache
  end
  if not isSea3Active() then return _unlockCache end
  _unlockCache.checkedAt = now
  if not _unlockCache.indra and CommF then
   local okU, u = pcall(function() return CommF:InvokeServer("GetUnlockables") end)
   if okU and type(u) == "table" and u.DefeatedIndraTrueForm == true then
    _unlockCache.indra = true
   end
  end
  if not _unlockCache.tikiC and Net then
   local okC, info = pcall(function()
    return Net:RemoteFunction("BoatCastleTeleporters"):InvokeServer("GetInfo", "MapTeleportC")
   end)
   if okC and type(info) == "table" and info.isUnlocked == true then
    _unlockCache.tikiC = true
    _sea3PortalLockCache["MapTeleportC"] = true
   end
  end
  if not _unlockCache.killedTikiBoss and Net then
   local okK, k = pcall(function()
    return Net:RemoteFunction("SubmarineWorkerSpeak"):InvokeServer("AskKilledTikiBoss")
   end)
   if okK and k == true then
    _unlockCache.killedTikiBoss = true
   end
  end
  return _unlockCache
 end

 function Travel.GetSubmarineLocations(forceRefresh)
  local now = os.clock()
  if not forceRefresh and _subLocCache.list and (now - _subLocCache.checkedAt) < SUB_CACHE_TTL then
   return _subLocCache.list
  end
  local parsed = {}
  if Net and isSea3Active() then
   local ok, avail = pcall(function()
    return Net:RemoteFunction("SubmarineTransportation"):InvokeServer("GetAvailableLocations")
   end)
   if ok and type(avail) == "table" then
    for k, entry in pairs(avail) do
     local locName = type(entry) == "table" and (entry.Name or entry.Location or entry.Id) or (type(k) == "string" and k or tostring(entry))
     local price = type(entry) == "table" and (tonumber(entry.TransportationPrice) or 0) or 0
     local endLoc = type(entry) == "table" and entry.EndLocation or nil
     local endPos = nil
     if typeof(endLoc) == "CFrame" then
      endPos = endLoc.Position
     elseif typeof(endLoc) == "Vector3" then
      endPos = endLoc
     end
     if locName and endPos and string.lower(locName) ~= "submerged island" then
      table.insert(parsed, { name = locName, price = price, pos = endPos })
     end
    end
   end
  end
  if #parsed > 0 then
   _subLocCache.list = parsed
   _subLocCache.checkedAt = now
   return parsed
  end
  return DEFAULT_SUB_STOPS
 end

 function Travel.PlanRoute(fromPos, toPos, opts)
  opts = type(opts) == "table" and opts or {}
  if not fromPos or not toPos then
   return { mode = "direct", totalSec = 0, directSec = 0, savedSec = 0, totalBeli = 0, steps = {}, summary = "Directo" }
  end

  local speed = opts.speed or getTweenSpeed()
  local canHome, _, homeInfo = Travel.CanUseHomeTeleport(opts)

  -- En Sea 1 y Sea 2 tambien aprovechamos Home Point si ahorra suficiente tiempo
  if not isSea3Active() then
   local directSec = (fromPos - toPos).Magnitude / speed
   if canHome and homeInfo and homeInfo.pos and (fromPos - homeInfo.pos).Magnitude > 450 then
    local homeSec = Travel.HomeOverheadSec + ((homeInfo.pos - toPos).Magnitude / speed)
    local saved = directSec - homeSec
    if saved >= (opts.minSaveSec or Travel.MinSaveSeconds) then
     return {
      mode = "home",
      totalSec = homeSec,
      directSec = directSec,
      savedSec = saved,
      totalBeli = 0,
      steps = {
       {
        kind = "home_tp",
        fromPos = fromPos,
        toPos = homeInfo.pos,
        sec = Travel.HomeOverheadSec,
        beli = 0,
        meta = {
         spawnName = homeInfo.name,
         dest = homeInfo.pos,
         destName = homeInfo.islandName,
         label = "Home (" .. homeInfo.name .. ")",
        },
       },
      },
      summary = "Home (" .. homeInfo.name .. ")",
     }
    end
   end
   return { mode = "direct", totalSec = directSec, directSec = directSec, savedSec = 0, totalBeli = 0, steps = {}, summary = "Directo" }
  end

  local fromSub = IsSea3SubmergedPos(fromPos)
  local toSub = IsSea3SubmergedPos(toPos)
  local directSec = (not fromSub and not toSub) and ((fromPos - toPos).Magnitude / speed) or math.huge
  local allowSub = (opts.allowSubmarine ~= false)
  local maxBeli = opts.maxBeli or getBeli()
  local unlocks = Travel.GetUnlockState(false)
  local anchors = getLiveAnchors()
  local now = os.clock()

  local function portalReady(key)
   local exp = _portalCooldown[key]
   return not exp or now >= exp
  end

  -- Build compact graph nodes:
  -- 1 = START, 2 = END, 3 = CastleA, 4 = CastleB, 5 = CastleC, 6 = HydraA, 7 = MansionB,
  -- 8 = TikiC, 9 = SubSurf, 10 = SubUnder, [optional HOME], 11+ = Submarine surface landing stops
  local nodes = {
   { id = "START", pos = fromPos, sub = fromSub },
   { id = "END", pos = toPos, sub = toSub },
   { id = "CastleA", pos = anchors.CastleA, sub = false },
   { id = "CastleB", pos = anchors.CastleB, sub = false },
   { id = "CastleC", pos = anchors.CastleC, piv = anchors.CastleCPiv, sub = false },
   { id = "HydraA", pos = anchors.HydraA, sub = false },
   { id = "MansionB", pos = anchors.MansionB, sub = false },
   { id = "TikiC", pos = anchors.TikiC, piv = anchors.TikiCPiv, sub = false },
   { id = "SubSurf", pos = anchors.SubWorkerSurface, sub = false },
   { id = "SubUnder", pos = anchors.SubWorkerUnderwater, sub = true },
  }

  local homeNodeIdx = nil
  if canHome and homeInfo and homeInfo.pos and (fromPos - homeInfo.pos).Magnitude > 450 then
   table.insert(nodes, { id = "HOME:" .. homeInfo.name, pos = homeInfo.pos, sub = homeInfo.isSubmerged })
   homeNodeIdx = #nodes
  end

  local subStops = Travel.GetSubmarineLocations(false)
  local stopNodeIdx = {}
  for _, st in ipairs(subStops) do
   if st.price <= maxBeli then
    table.insert(nodes, { id = "SubStop:" .. st.name, pos = st.pos, sub = false, stop = st })
    stopNodeIdx[st.name] = #nodes
   end
  end

  local nCount = #nodes
  local adj = {}
  for i = 1, nCount do adj[i] = {} end
  local function addEdge(u, v, sec, beli, kind, meta)
   -- Pequeña penalizacion a Beli para priorizar portales gratuitos y Home frente a submarino de $20k cuando el tiempo es parecido
   table.insert(adj[u], { to = v, cost = sec + (beli * 0.00025), sec = sec, beli = beli, kind = kind, meta = meta })
  end

  -- Walk/tween edges only within same vertical domain (surface <-> surface, submerged <-> submerged)
  for i = 1, nCount do
   for j = i + 1, nCount do
    if nodes[i].sub == nodes[j].sub then
     local dSec = (nodes[i].pos - nodes[j].pos).Magnitude / speed
     addEdge(i, j, dSec, 0, "move")
     addEdge(j, i, dSec, 0, "move")
    end
   end
  end

  -- Free Home Point teleport edge (START -> HOME); puede encadenarse con Portales A/B/C y Submarino!
  if homeNodeIdx and homeInfo then
   addEdge(1, homeNodeIdx, Travel.HomeOverheadSec, 0, "home_tp", {
    spawnName = homeInfo.name,
    dest = homeInfo.pos,
    destName = homeInfo.islandName,
    label = "Home (" .. homeInfo.name .. ")",
   })
  end

  -- Free Castle portal edges verificados en PlayerScripts.AnimateEntrance (Update 31):
  --   * Boat Castle.MapTeleportA (CastleA) <-> Turtle.MapTeleportB (MansionB)
  --   * Boat Castle.MapTeleportB (CastleB) <-> Waterfall.MapTeleportA (HydraA)
  --   * Boat Castle.MapTeleportC (CastleC) <-> TikiOutpost.MapTeleportC (TikiC)
  local pCost = Travel.PortalOverheadSec
  if unlocks.indra and portalReady("CastleMansion") then
   addEdge(3, 7, pCost, 0, "portal_req", { name = "CastleMansion", dest = anchors.MansionB, srcName = "Boat Castle", destName = "Turtle", label = "Castle -> Mansion (Portal A->B)" })
   addEdge(7, 3, pCost, 0, "portal_req", { name = "CastleMansion", dest = anchors.CastleA, srcName = "Turtle", destName = "Boat Castle", label = "Mansion -> Castle (Portal B->A)" })
  end
  if unlocks.indra and portalReady("CastleHydra") then
   addEdge(4, 6, pCost, 0, "portal_req", { name = "CastleHydra", dest = anchors.HydraA, srcName = "Boat Castle", destName = "Waterfall", label = "Castle -> Hydra (Portal B->A)" })
   addEdge(6, 4, pCost, 0, "portal_req", { name = "CastleHydra", dest = anchors.CastleB, srcName = "Waterfall", destName = "Boat Castle", label = "Hydra -> Castle (Portal A->B)" })
  end
  if unlocks.tikiC and portalReady("MapTeleportC") then
   addEdge(5, 8, pCost, 0, "portal_c", { name = "MapTeleportC", dest = anchors.TikiCPiv, srcName = "Boat Castle", destName = "TikiOutpost", label = "Castle -> Tiki (Portal C)" })
   addEdge(8, 5, pCost, 0, "portal_c", { name = "MapTeleportC", dest = anchors.CastleCPiv, srcName = "TikiOutpost", destName = "Boat Castle", label = "Tiki -> Castle (Portal C)" })
  end

  -- Submarine edges (Tiki -> Submerged Island, Submerged Island -> 15 stops)
  if allowSub and unlocks.killedTikiBoss and portalReady("SubEnter") then
   addEdge(9, 10, Travel.SubDiveOverheadSec, 0, "sub_enter", { label = "Tiki -> Submerged (Submarino)" })
  end
  if allowSub and (fromSub or unlocks.killedTikiBoss or (homeInfo and homeInfo.isSubmerged)) then
   for _, st in ipairs(subStops) do
    local sIdx = stopNodeIdx[st.name]
    if sIdx then
     addEdge(10, sIdx, Travel.SubExitOverheadSec, st.price, "sub_exit", {
      locName = st.name,
      price = st.price,
      dest = st.pos,
      label = "Submerged -> " .. st.name .. (st.price > 0 and (" ($" .. tostring(st.price) .. ")") or " (Gratis)"),
     })
    end
   end
  end

  -- Dijkstra from 1 (START) to 2 (END)
  local dist, secArr, beliArr, prev, prevEdge, visited = {}, {}, {}, {}, {}, {}
  for i = 1, nCount do dist[i] = math.huge; secArr[i] = math.huge; beliArr[i] = 0 end
  dist[1] = 0; secArr[1] = 0

  for _ = 1, nCount do
   local u, best = nil, math.huge
   for i = 1, nCount do
    if not visited[i] and dist[i] < best then
     best = dist[i]
     u = i
    end
   end
   if not u or u == 2 then break end
   visited[u] = true
   for _, e in ipairs(adj[u]) do
    local nd = dist[u] + e.cost
    if nd < dist[e.to] then
     dist[e.to] = nd
     secArr[e.to] = secArr[u] + e.sec
     beliArr[e.to] = beliArr[u] + e.beli
     prev[e.to] = u
     prevEdge[e.to] = e
    end
   end
  end

  if dist[2] == math.huge then
   return { mode = "unreachable", totalSec = math.huge, directSec = directSec, savedSec = 0, totalBeli = 0, steps = {}, summary = "Sin ruta" }
  end

  local rawSteps, cur = {}, 2
  while cur and cur ~= 1 do
   local e = prevEdge[cur]
   local u = prev[cur]
   if e and e.kind ~= "move" then
    table.insert(rawSteps, 1, {
     kind = e.kind,
     fromPos = nodes[u].pos,
     toPos = nodes[cur].pos,
     sec = e.sec,
     beli = e.beli,
     meta = e.meta,
    })
   end
   cur = u
  end

  local totalSec = secArr[2]
  local savedSec = (directSec < math.huge) and (directSec - totalSec) or 0
  if (not fromSub and not toSub) and (#rawSteps == 0 or savedSec < (opts.minSaveSec or Travel.MinSaveSeconds)) then
   return { mode = "direct", totalSec = directSec, directSec = directSec, savedSec = 0, totalBeli = 0, steps = {}, summary = "Directo" }
  end

  local labels = {}
  local mode = "direct"
  if #rawSteps > 0 then
   local hasSub, hasPortal, hasHome = false, false, false
   for _, st in ipairs(rawSteps) do
    table.insert(labels, st.meta and st.meta.label or st.kind)
    if st.kind == "sub_enter" or st.kind == "sub_exit" then hasSub = true end
    if st.kind == "portal_req" or st.kind == "portal_c" then hasPortal = true end
    if st.kind == "home_tp" then hasHome = true end
   end
   if hasHome and (hasPortal or hasSub) then mode = "hybrid_home"
   elseif hasHome then mode = "home"
   elseif hasSub and hasPortal then mode = "hybrid_portal_sub"
   elseif hasSub then mode = "submarine"
   elseif #rawSteps > 1 then mode = "multi_portal"
   else mode = "portal" end
  end

  return {
   mode = mode,
   totalSec = totalSec,
   directSec = directSec,
   savedSec = math.max(0, savedSec),
   totalBeli = beliArr[2],
   steps = rawSteps,
   summary = (#labels > 0) and table.concat(labels, " -> ") or "Directo",
  }
 end

 function Travel.ExplainRoute(fromPos, toPos, opts)
  local plan = Travel.PlanRoute(fromPos, toPos, opts)
  return string.format("%s | %.1fs (ahorra %.1fs, $%d)", plan.summary, plan.totalSec, plan.savedSec, plan.totalBeli), plan
 end

 local function isLODIslandReady(islandName)
  if not islandName then return true end
  local mapF = workspace:FindFirstChild("Map")
  local inMap = (mapF and mapF:FindFirstChild(islandName) ~= nil) or false
  local globMod = ReplicatedStorage:FindFirstChild("Global")
  if globMod and globMod:IsA("ModuleScript") then
   local okG, glob = pcall(require, globMod)
   if okG and type(glob) == "table" and type(glob.fakeIslandMap) == "table" then
    for fi, data in pairs(glob.fakeIslandMap) do
     if typeof(fi) == "Instance" and fi.Name == islandName and type(data) == "table" then
      return (data.CurrentState == true) and (data.CurrentlyLoading ~= true) and inMap
     end
    end
   end
  end
  return inMap
 end

 -- Wait stationary for >= 1.0s (up to 3.0s if destination island is still streaming via NewIslandLOD)
 -- after stepping through a Castle portal or Home teleport.
 local function waitForPortalIslandLoad(destCF, destIslandName, clearPadOffset, cancelToken)
  local minWait = tonumber(Travel.PortalLoadWaitSec) or 1.0
  local maxWait = math.max(minWait, tonumber(Travel.PortalMaxStreamWaitSec) or 3.0)
  local holdCF = clearPadOffset and (destCF + clearPadOffset) or destCF
  local tStart = os.clock()
  while true do
   if not travelTokenIsCurrent(cancelToken) then return false end
   local cChar = LocalPlayer.Character
   local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
   if not cHrp then return false end
   pcall(function()
    cHrp.CFrame = holdCF
    cHrp.AssemblyLinearVelocity = Vector3.zero
    cHrp.AssemblyAngularVelocity = Vector3.zero
   end)
   task.wait(0.1)
   local elapsed = os.clock() - tStart
   local islandLoaded = isLODIslandReady(destIslandName)
   if elapsed >= minWait and (islandLoaded or elapsed >= maxWait) then
    break
   end
  end
  local fChar = LocalPlayer.Character
  local fHrp = fChar and fChar:FindFirstChild("HumanoidRootPart")
  if not fHrp then return false end
  return (fHrp.Position - destCF.Position).Magnitude <= 260
 end
 Travel.WaitForPortalIslandLoad = waitForPortalIslandLoad

 local function execHomeTeleport(step, cancelToken, opts)
  if not travelTokenIsCurrent(cancelToken) then return false end
  local canHome, _, homeInfo = Travel.CanUseHomeTeleport(opts)
  if not canHome or not homeInfo then return false end
  local cChar = LocalPlayer.Character
  local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
  if not cHrp or not CommF then return false end

  local meta = step.meta or {}
  local targetHomePos = meta.dest or homeInfo.pos

  -- Si justo venia de un dash o skill breve, esperar hasta 0.5s a que Busy se libere
  local busyVal = cChar:FindFirstChild("Busy")
  if busyVal and busyVal:IsA("ValueBase") and busyVal.Value == true then
   local tBusy = os.clock()
   while busyVal.Parent and busyVal.Value == true and (os.clock() - tBusy) < 0.5 do
    if not travelTokenIsCurrent(cancelToken) then return false end
    task.wait(0.05)
   end
  end

  -- Home teleport needs a stationary character; clear any tween left by the prior route.
  if not travelTokenIsCurrent(cancelToken) then return false end
  CancelActiveTween()
  if Polar.Teleport then Polar.Teleport.IsTeleporting = false end
  local stopDeadline = os.clock() + 0.75
  while Polar.Teleport and Polar.Teleport.IsTeleporting == true do
   if not travelTokenIsCurrent(cancelToken) or os.clock() >= stopDeadline then return false end
   task.wait(0.05)
  end
  if not travelTokenIsCurrent(cancelToken) then return false end
  canHome, _, homeInfo = Travel.CanUseHomeTeleport(opts)
  if not canHome or not homeInfo then return false end

  local beforePos = cHrp.Position

  pcall(function()
   cHrp.AssemblyLinearVelocity = Vector3.zero
   cHrp.AssemblyAngularVelocity = Vector3.zero
  end)

  local ok, res = pcall(function()
   return CommF:InvokeServer("TeleportToSpawn")
  end)

  if ok and typeof(res) == "number" then
   _homeCooldownUntil = res
  end

  local arrived = false
  local tStart = os.clock()
  while (os.clock() - tStart) < 2.8 do
   if not travelTokenIsCurrent(cancelToken) then return false end
   task.wait(0.1)
   local nChar = LocalPlayer.Character
   local nHrp = nChar and nChar:FindFirstChild("HumanoidRootPart")
   if nHrp then
    local nearHome = targetHomePos and (nHrp.Position - targetHomePos).Magnitude <= 360
    local movedFar = (nHrp.Position - beforePos).Magnitude >= 300
    if nearHome or (movedFar and (not targetHomePos or (nHrp.Position - targetHomePos).Magnitude < (beforePos - targetHomePos).Magnitude - 250)) then
     arrived = true
     break
    end
   end
  end

  if arrived then
   local aChar = LocalPlayer.Character
   local aHrp = aChar and aChar:FindFirstChild("HumanoidRootPart")
   if aHrp then
    return waitForPortalIslandLoad(aHrp.CFrame, meta.destName or homeInfo.islandName, nil, cancelToken)
   end
   return travelTokenIsCurrent(cancelToken)
  end

  _homeRetryAfter = os.clock() + 12
  return false
 end

 local function execRequestEntrancePortal(step, cancelToken)
  if not travelTokenIsCurrent(cancelToken) then return false end
  local cChar = LocalPlayer.Character
  local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
  if not cHrp or not CommF then return false end
  local meta = step.meta or {}
  local destVec = meta.dest or step.toPos

  if (cHrp.Position - destVec).Magnitude <= 260 then
   return true
  end

  -- Acercamiento vertical (+18 st sobre el Hitbox destino) para no rozar portales vecinos en Boat Castle (estan a ~36 st entre si)
  local distToEntry = (cHrp.Position - step.fromPos).Magnitude
  if distToEntry > 14 then
   if distToEntry > 20 then
    MoveDirectly(CFrame.new(step.fromPos + Vector3.new(0, 18, 0)))
    cChar = LocalPlayer.Character
    cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
    if not cHrp then return false end
    if (cHrp.Position - destVec).Magnitude <= 260 then
     waitForPortalIslandLoad(CFrame.new(destVec), meta.destName, Vector3.new(0, 12, 0))
     return true
    end
   end
   MoveDirectly(CFrame.new(step.fromPos))
  end
  cChar = LocalPlayer.Character
  cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
  if not cHrp then return false end

  -- Si el Touched nativo de AnimateEntrance ya nos teleporto al llegar al Hitbox, esperar y confirmar
  if (cHrp.Position - destVec).Magnitude <= 260 then
   waitForPortalIslandLoad(CFrame.new(destVec), meta.destName, Vector3.new(0, 12, 0))
   return true
  end

  local okTag, isNativeTp = pcall(CollectionService.HasTag, CollectionService, LocalPlayer, "Teleporting")
  if okTag and isNativeTp then
   local tWait = os.clock()
   while (os.clock() - tWait) < 1.5 do
    if not travelTokenIsCurrent(cancelToken) then return false end
    task.wait(0.1)
    cChar = LocalPlayer.Character
    cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
    if cHrp and (cHrp.Position - destVec).Magnitude <= 260 then
     waitForPortalIslandLoad(CFrame.new(destVec), meta.destName, Vector3.new(0, 12, 0))
     return true
    end
   end
  end

  if not cHrp or (cHrp.Position - step.fromPos).Magnitude > 45 then
   if meta.name then _portalCooldown[meta.name] = os.clock() + 12 end
   return false
  end

  for attempt = 1, 2 do
   if not travelTokenIsCurrent(cancelToken) then return false end
   cChar = LocalPlayer.Character
   cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
   if not cHrp then return false end
   if (cHrp.Position - destVec).Magnitude <= 260 then
    waitForPortalIslandLoad(CFrame.new(destVec), meta.destName, Vector3.new(0, 12, 0))
    return true
   end
   cHrp.CFrame = CFrame.new(step.fromPos)
   cHrp.AssemblyLinearVelocity = Vector3.zero
   cHrp.AssemblyAngularVelocity = Vector3.zero
   task.wait(0.15)
   if not travelTokenIsCurrent(cancelToken) then return false end

   local ok, ret = pcall(function()
    return CommF:InvokeServer("requestEntrance", destVec)
   end)
   if ok and typeof(ret) == "Vector3" then
    cHrp.CFrame = CFrame.new(ret)
    cHrp.AssemblyLinearVelocity = Vector3.zero
    task.wait(0.1)
    -- Subir +12 st sobre el pad de destino para no volver a disparar el Hitbox de regreso
    if waitForPortalIslandLoad(CFrame.new(ret), meta.destName, Vector3.new(0, 12, 0)) then
     return true
    end
   else
    cChar = LocalPlayer.Character
    cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
    if cHrp and (cHrp.Position - destVec).Magnitude <= 260 then
     waitForPortalIslandLoad(CFrame.new(destVec), meta.destName, Vector3.new(0, 12, 0))
     return true
    end
   end
   if attempt < 2 then task.wait(0.25) end
  end

  -- Briefly back off this portal on rejection/rubberband so fallback routes can run immediately
  if meta.name then _portalCooldown[meta.name] = os.clock() + 18 end
  return false
 end

 local function execBoatCastlePortalC(step, cancelToken)
  if not travelTokenIsCurrent(cancelToken) then return false end
  local cChar = LocalPlayer.Character
  local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
  if not cHrp or not Net then return false end
  local meta = step.meta or {}
  local destVec = meta.dest or step.toPos

  if (cHrp.Position - destVec).Magnitude <= 260 then
   return true
  end

  -- Acercamiento vertical (+18 st) para evitar rozar MapTeleportA o MapTeleportB en Boat Castle
  local distToC = (cHrp.Position - step.fromPos).Magnitude
  if distToC > 14 then
   if distToC > 20 then
    MoveDirectly(CFrame.new(step.fromPos + Vector3.new(0, 18, 0)))
    cChar = LocalPlayer.Character
    cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
    if not cHrp then return false end
    if (cHrp.Position - destVec).Magnitude <= 260 then
     waitForPortalIslandLoad(CFrame.new(destVec), meta.destName, nil)
     return true
    end
   end
   MoveDirectly(CFrame.new(step.fromPos))
  end
  cChar = LocalPlayer.Character
  cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
  if not cHrp then return false end
  if (cHrp.Position - destVec).Magnitude <= 260 then
   waitForPortalIslandLoad(CFrame.new(destVec), meta.destName, nil)
   return true
  end
  if (cHrp.Position - step.fromPos).Magnitude > 45 then
   _portalCooldown["MapTeleportC"] = os.clock() + 12
   return false
  end

  local srcModel = nil
  for _ = 1, 10 do
   if not travelTokenIsCurrent(cancelToken) then return false end
   local refreshed = {}
   pcall(function() refreshed = CollectionService:GetTagged("BoatCastleTeleporter") end)
   for _, m in ipairs(refreshed) do
    if m.Name == "MapTeleportC" then
     local mCF = GetBoatCastleEntryCF(m)
     if mCF and (mCF.Position - cHrp.Position).Magnitude <= 95 then
      srcModel = m
      break
     end
    end
   end
   if srcModel then break end
   if (cHrp.Position - destVec).Magnitude <= 260 then
    waitForPortalIslandLoad(CFrame.new(destVec), meta.destName, nil)
    return true
   end
   task.wait(0.15)
  end
  if not srcModel and meta.srcName then
   refreshLODPortalCache()
   local lod = _lodPortalCache[meta.srcName .. ":MapTeleportC"]
   if lod and lod.model then srcModel = lod.model end
  end
  if not srcModel then
   _portalCooldown["MapTeleportC"] = os.clock() + 15
   return false
  end

  local srcCF = GetBoatCastleEntryCF(srcModel) or CFrame.new(step.fromPos)
  cHrp.CFrame = srcCF
  cHrp.AssemblyLinearVelocity = Vector3.zero
  cHrp.AssemblyAngularVelocity = Vector3.zero
  task.wait(0.15)
  if not travelTokenIsCurrent(cancelToken) then return false end
  local tpOk, tpRes = pcall(function()
   return Net:RemoteFunction("BoatCastleTeleporters"):InvokeServer("InitiateTeleport", srcModel)
  end)
  if tpOk and tpRes then
   if waitForPortalIslandLoad(CFrame.new(destVec), meta.destName, nil) then
    return true
   end
  end
  _portalCooldown["MapTeleportC"] = os.clock() + 15
  return false
 end

 local function execSubmarineExitStop(locName, cancelToken)
  if not travelTokenIsCurrent(cancelToken) then return false end
  if not Net or not locName then return false end
  local cChar = LocalPlayer.Character
  local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
  if not cHrp or not IsSea3SubmergedPos(cHrp.Position) then return false end

  local sw2Pos = getLiveSubNpcPos("Submarine Worker2", FALLBACK_NODES.SubWorkerUnderwater)
  if (cHrp.Position - sw2Pos).Magnitude > 14 then
   MoveDirectly(CFrame.new(sw2Pos + Vector3.new(0, 2, 3)))
  end
  cChar = LocalPlayer.Character
  cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
  if not cHrp or not IsSea3SubmergedPos(cHrp.Position) then return cHrp ~= nil end
  if (cHrp.Position - sw2Pos).Magnitude > 26 then return false end

  sw2Pos = getLiveSubNpcPos("Submarine Worker2", sw2Pos)
  cHrp.CFrame = CFrame.new(sw2Pos + Vector3.new(0, 2, 3))
  cHrp.AssemblyLinearVelocity = Vector3.zero
  task.wait(0.2)

  local left = false
  for attempt = 1, 2 do
   if not travelTokenIsCurrent(cancelToken) then return false end
   local okT, resT = pcall(function()
    return Net:RemoteFunction("SubmarineTransportation"):InvokeServer("InitiateTeleport", locName)
   end)
   if okT and (type(resT) == "table" or resT == true) then
    left = true
    break
   end
   if attempt == 1 then
    cHrp.CFrame = CFrame.new(sw2Pos + Vector3.new(0, 2, 3))
    cHrp.AssemblyLinearVelocity = Vector3.zero
    task.wait(0.3)
   end
  end
  if not left then
   pcall(function() Net:RemoteFunction("SubmarineWorkerSpeak"):InvokeServer("LeaveAbnormally") end)
   pcall(function() Net:RemoteFunction("SubmarineTransportation"):InvokeServer("LeaveAbnormally") end)
  end
  for _ = 1, 12 do
   if not travelTokenIsCurrent(cancelToken) then return false end
   task.wait(0.25)
   local aChar = LocalPlayer.Character
   local aHrp = aChar and aChar:FindFirstChild("HumanoidRootPart")
   if aHrp and not IsSea3SubmergedPos(aHrp.Position) then
    aHrp.AssemblyLinearVelocity = Vector3.zero
    return true
   end
  end
  return false
 end

 function Travel.ExecutePlan(plan, opts)
  if not plan or type(plan.steps) ~= "table" or #plan.steps == 0 then
   return false, false
  end
  opts = type(opts) == "table" and opts or {}
  local ctx = getTaskContext(opts)
  if not movementContextIsCurrent(ctx) then return false, false end
  Travel._activeOwner = ctx and ctx.id or opts.owner or "manual_travel"
  local cancelToken = Travel._cancelToken
  Travel.LastRoute = {
   at = os.time(),
   mode = plan.mode,
   summary = plan.summary,
   savedSec = plan.savedSec,
   totalBeli = plan.totalBeli,
  }
  local anyOk = false
  local allOk = true
  for _, step in ipairs(plan.steps) do
   if not travelTokenIsCurrent(cancelToken) or not movementContextIsCurrent(ctx) then
    allOk = false
    break
   end
   local ok = false
   if step.kind == "home_tp" then
    ok = execHomeTeleport(step, cancelToken, opts)
   elseif step.kind == "portal_req" then
    ok = execRequestEntrancePortal(step, cancelToken)
   elseif step.kind == "portal_c" then
    ok = execBoatCastlePortalC(step, cancelToken)
   elseif step.kind == "sub_enter" then
    ok = EnterSubmergedViaTiki(cancelToken)
    if not ok then _portalCooldown["SubEnter"] = os.clock() + 20 end
   elseif step.kind == "sub_exit" then
    ok = execSubmarineExitStop(step.meta and step.meta.locName or "Tiki Outpost", cancelToken)
   end
   if not travelTokenIsCurrent(cancelToken) or not movementContextIsCurrent(ctx) then
    allOk = false
    break
   end
   if not ok then
    allOk = false
    break
   end
   anyOk = true
  end
  return anyOk, allOk
 end

 function Travel.RunSurfaceShortcuts(hrp, targetPos, opts)
  if not Travel.Enabled or not hrp or not targetPos then
   return hrp
  end
  local ctx = getTaskContext(opts)
  if not movementContextIsCurrent(ctx) then return hrp end
  Travel._activeOwner = ctx and ctx.id or opts.owner or "manual_travel"
  -- Hasta 2 intentos: si el 1er paso falla (ej. Home en combate/CD o portal ocupado), replanifica inmediatamente sin caer en tween manual largo
  local curHrp = hrp
  local cancelToken = Travel._cancelToken
  for _ = 1, 2 do
   if not travelTokenIsCurrent(cancelToken) or not movementContextIsCurrent(ctx) then break end
   if not curHrp or not curHrp.Parent then break end
   local plan = Travel.PlanRoute(curHrp.Position, targetPos, opts)
   if #plan.steps == 0 then
    break
   end
   local _, allOk = Travel.ExecutePlan(plan, opts)
   if not travelTokenIsCurrent(cancelToken) or not movementContextIsCurrent(ctx) then break end
   local cChar = LocalPlayer.Character
   curHrp = (cChar and cChar:FindFirstChild("HumanoidRootPart")) or curHrp
   if allOk then
    break
   end
  end
  return curHrp
 end

 function Travel.ExitSubmergedSmart(targetPos, opts)
  opts = type(opts) == "table" and opts or {}
  local ctx = getTaskContext(opts)
  if not movementContextIsCurrent(ctx) then return false end
  Travel._activeOwner = ctx and ctx.id or opts.owner or "manual_travel"
  if not isSea3Active() then
   return ExitSubmergedViaSubmarine(targetPos, Travel._cancelToken)
  end
  local cChar = LocalPlayer.Character
  local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
  if not cHrp or not IsSea3SubmergedPos(cHrp.Position) then return false end
  local plan = Travel.PlanRoute(cHrp.Position, targetPos, opts)
  if #plan.steps > 0 and (plan.steps[1].kind == "sub_exit" or plan.steps[1].kind == "home_tp") then
   if Travel.ExecutePlan(plan, opts) then
    local aChar = LocalPlayer.Character
    local aHrp = aChar and aChar:FindFirstChild("HumanoidRootPart")
    return aHrp ~= nil and not IsSea3SubmergedPos(aHrp.Position)
   end
  end
  return ExitSubmergedViaSubmarine(targetPos, Travel._cancelToken)
 end
end

function Polar.Teleport:To(targetCFrame, opts)
 opts = type(opts) == "table" and opts or {}
 local ctx = getTaskContext(opts)
 if not movementContextIsCurrent(ctx) then return false end
 opts.context = ctx
 if typeof(targetCFrame) == "Vector3" then
  targetCFrame = CFrame.new(targetCFrame)
 end
 if typeof(targetCFrame) ~= "CFrame" then return false end
 local routeOwner = ctx and ctx.id or opts.owner or "manual_travel"
 opts.owner = routeOwner
 local targetPos = targetCFrame.Position
 local activeRoute = self._routeState
 if activeRoute and activeRoute.owner == routeOwner
  and (activeRoute.targetPos - targetPos).Magnitude <= 12 then
  return false, "route_in_progress"
 end
 local previousOwner = (activeRoute and activeRoute.owner)
  or self._activeOwner
  or (Polar.Travel and Polar.Travel._activeOwner)
 if previousOwner ~= nil then
  self:CancelOwner(previousOwner)
 elseif self.IsTeleporting then
  self:Cancel()
 end
 if routeOwner == "manual_travel" then
  local forge = Polar.Forge or getgenv().PolarForge
  if forge and type(forge.YieldForExternalTravel) == "function" then
   pcall(forge.YieldForExternalTravel, forge, routeOwner)
  end
 end
 self._routeSerial = (tonumber(self._routeSerial) or 0) + 1
 local routeId = self._routeSerial
 self._routeState = { id = routeId, owner = routeOwner, targetPos = targetPos }
 self._activeOwner = routeOwner
 if Polar.Travel then Polar.Travel._activeOwner = routeOwner end
 local routeCancelToken = Polar.Travel and Polar.Travel._cancelToken
 local function runRoute()
 local char = LocalPlayer.Character
 local hrp = char and char:FindFirstChild("HumanoidRootPart")
 if not hrp then return end

 -- Boat/dealer approaches that opt into forceDirect still pass through this
 -- router so owner leases, cancellation tokens and route cleanup stay intact.
 if opts.forceDirect == true then
  if not movementContextIsCurrent(ctx) then return false end
  return MoveDirectly(targetCFrame, opts)
 end

 local targetPos = targetCFrame.Position

 -- Volcano Cave interior (opcional, activado por modulos que lo requieren)
 if opts.handleMagmaCave and targetPos.X < -60000 and hrp.Position.X > -60000 then
  pcall(function()
   local netFolder = ReplicatedStorage:FindFirstChild("Modules") and ReplicatedStorage.Modules:FindFirstChild("Net")
   local elevRemote = netFolder and netFolder:FindFirstChild("RE/MagmaCaveElevatorFade")
   if elevRemote then
    elevRemote:FireServer()
    task.wait(1.2)
   end
  end)
  if not movementContextIsCurrent(ctx) then return false end
  local cChar = LocalPlayer.Character
  hrp = (cChar and cChar:FindFirstChild("HumanoidRootPart")) or hrp
 end

 -- Sea 1 Underwater City (X > 50000)
 if targetPos.X > 50000 and hrp.Position.X < 50000 then
  local mapFolder = workspace:FindFirstChild("Map")
  local tpSpawn = mapFolder and mapFolder:FindFirstChild("TeleportSpawn")
  local portal = (tpSpawn and (tpSpawn:FindFirstChild("Entrance") or tpSpawn:FindFirstChild("Whirlpool")))
   or (mapFolder and mapFolder:FindFirstChild("Whirlpool", true))
   or workspace:FindFirstChild("Whirlpool", true)
  local portalCF = portal and (portal:IsA("Model") and portal:GetPivot() or portal.CFrame) or CFrame.new(4050.3, 4.0, -1814.1)
  local dist2D = Vector2.new(hrp.Position.X - portalCF.Position.X, hrp.Position.Z - portalCF.Position.Z).Magnitude
  if dist2D > 12 then
   MoveDirectly(portalCF + Vector3.new(0, 3, 0))
  end
  for i = 1, 8 do
   if not movementContextIsCurrent(ctx) then return false end
   local cChar = LocalPlayer.Character
   local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
   if cHrp and cHrp.Position.X > 50000 then break end
   if firetouchinterest and portal and portal:IsA("BasePart") and cHrp then
    pcall(function()
     firetouchinterest(cHrp, portal, 0)
     task.wait(0.05)
     firetouchinterest(cHrp, portal, 1)
    end)
   end
   task.wait(0.25)
  end
  local cChar = LocalPlayer.Character
  local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
  if not cHrp or cHrp.Position.X < 50000 then
   return
  end
  hrp = cHrp
 end

 -- Salida de Sea 1 Underwater City hacia el mapa principal
 if targetPos.X < 50000 and hrp.Position.X > 50000 then
  local mapFolder = workspace:FindFirstChild("Map")
  local tpSpawn = mapFolder and mapFolder:FindFirstChild("TeleportSpawn")
  local exitPortal = tpSpawn and (tpSpawn:FindFirstChild("Exit") or tpSpawn:FindFirstChild("ExitPoint"))
  local exitCF = exitPortal and (exitPortal:IsA("Model") and exitPortal:GetPivot() or exitPortal.CFrame) or CFrame.new(61170.0, 5.0, 1952.8)
  local dist2D = Vector2.new(hrp.Position.X - exitCF.Position.X, hrp.Position.Z - exitCF.Position.Z).Magnitude
  if dist2D > 12 then
   MoveDirectly(exitCF + Vector3.new(0, 3, 0))
  end
  for i = 1, 8 do
   if not movementContextIsCurrent(ctx) then return false end
   local cChar = LocalPlayer.Character
   local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
   if cHrp and cHrp.Position.X < 50000 then break end
   if firetouchinterest and exitPortal and exitPortal:IsA("BasePart") and cHrp then
    pcall(function()
     firetouchinterest(cHrp, exitPortal, 0)
     task.wait(0.05)
     firetouchinterest(cHrp, exitPortal, 1)
    end)
   end
   task.wait(0.25)
  end
  local cChar = LocalPlayer.Character
  local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
  if cHrp and cHrp.Position.X > 50000 then
   pcall(function()
    local modNet = ReplicatedStorage:FindFirstChild("Modules") and ReplicatedStorage.Modules:FindFirstChild("Net")
    local exitRem = modNet and modNet:FindFirstChild("RE/FishmenBubbleExit")
    if exitRem then exitRem:FireServer() end
   end)
   task.wait(0.5)
  end
  local aChar = LocalPlayer.Character
  local aHrp = aChar and aChar:FindFirstChild("HumanoidRootPart")
  if not aHrp or aHrp.Position.X > 50000 then
   return
  end
  hrp = aHrp
 end

 -- Sea 2 Cursed Ship (Z > 25000)
 if targetPos.Z > 25000 and hrp.Position.Z < 25000 then
 local door = FindCursedShipEntrance()
 if door then
 MoveDirectly(door.CFrame)
 task.wait(0.2)
 local entered = false
 for i = 1, 6 do
 if not movementContextIsCurrent(ctx) then return false end
 if firetouchinterest then
 pcall(function()
 firetouchinterest(hrp, door, 0)
 task.wait(0.05)
 firetouchinterest(hrp, door, 1)
 end)
 end
 task.wait(0.3)
 local cChar = LocalPlayer.Character
 local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
 if cHrp and cHrp.Position.Z > 25000 then
 entered = true
 break
 end
 end
 if entered then
  local cChar = LocalPlayer.Character
  hrp = cChar and cChar:FindFirstChild("HumanoidRootPart") or hrp
 end
 end

 local cChar = LocalPlayer.Character
 local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
 if not cHrp or cHrp.Position.Z < 25000 then
 warn("[Polar Hub] No se pudo entrar al Barco Maldito. Evitando tween directo.")
 task.wait(1.5)
 return
 end
 hrp = cHrp
 end

 -- Salida Cursed Ship
 if targetPos.Z < 25000 and hrp.Position.Z > 25000 then
 local door = FindCursedShipExit()
 local exited = false
 if door then
 MoveDirectly(door.CFrame)
 task.wait(0.2)
 for i = 1, 6 do
 if not movementContextIsCurrent(ctx) then return false end
 if firetouchinterest then
 pcall(function()
 firetouchinterest(hrp, door, 0)
 task.wait(0.05)
 firetouchinterest(hrp, door, 1)
 end)
 end
 task.wait(0.3)
 local cChar = LocalPlayer.Character
 local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
 if cHrp and cHrp.Position.Z < 25000 then
 exited = true
 break
 end
 end
 end

 if not exited then
 warn("[Polar Hub] Puerta de salida no detectada o inoperante. Intentando TeleportToSpawn / GoHome...")
 if CommF then
 pcall(function()
 CommF:InvokeServer("TeleportToSpawn")
 end)
 pcall(function()
 CommF:InvokeServer("GoHome")
 end)
 for i = 1, 10 do
 if not movementContextIsCurrent(ctx) then return false end
 task.wait(0.3)
 local cChar = LocalPlayer.Character
 local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
 if cHrp and cHrp.Position.Z < 25000 then
 exited = true
 break
 end
 end
 end
 end

 if not exited then
 warn("[Polar Hub] No se pudo salir del Barco Maldito. Evitando tween directo al agua.")
 task.wait(1.5)
 return
 end
 local aChar = LocalPlayer.Character
 hrp = aChar and aChar:FindFirstChild("HumanoidRootPart") or hrp
 end

 -- Sea 3 Beautiful Pirate Domain (WaterfallBossHitbox <-> TurtleEntranceBoss)
 if (not IsSea3BeautifulDomainPos(hrp.Position)) and IsSea3BeautifulDomainPos(targetPos) and CommF then
  local ok, ret = pcall(function()
   return CommF:InvokeServer("requestEntrance", "WaterfallBossHitbox")
  end)
  if not movementContextIsCurrent(ctx) then return false end
  if not (ok and typeof(ret) == "Vector3") then
   local mapF = workspace:FindFirstChild("Map")
   local tDoor = mapF and mapF:FindFirstChild("Turtle") and mapF.Turtle:FindFirstChild("Entrance")
    and mapF.Turtle.Entrance:FindFirstChild("Door") and mapF.Turtle.Entrance.Door:FindFirstChild("BossDoor")
    and mapF.Turtle.Entrance.Door.BossDoor:FindFirstChild("Hitbox")
   local doorCF = (tDoor and tDoor:IsA("BasePart") and tDoor.CFrame) or CFrame.new(-11993.6, 334.8, -8829.2)
   if IsSea3SubmergedPos(hrp.Position) then
    ExitSubmergedViaSubmarine(doorCF.Position)
    local aChar = LocalPlayer.Character
    hrp = (aChar and aChar:FindFirstChild("HumanoidRootPart")) or hrp
   end
   hrp = MoveViaSea3SurfaceShortcuts(hrp, doorCF.Position)
   if not movementContextIsCurrent(ctx) then return false end
   if (hrp.Position - doorCF.Position).Magnitude > 14 then
    if not MoveDirectly(doorCF, opts) then return false end
   end
   ok, ret = pcall(function()
    return CommF:InvokeServer("requestEntrance", "WaterfallBossHitbox")
   end)
  end
  if ok and typeof(ret) == "Vector3" then
   if not movementContextIsCurrent(ctx) then return false end
   local aChar = LocalPlayer.Character
   local aHrp = (aChar and aChar:FindFirstChild("HumanoidRootPart")) or hrp
   aHrp.CFrame = CFrame.new(ret)
   aHrp.AssemblyLinearVelocity = Vector3.zero
   task.wait(0.25)
   hrp = aHrp
  end
  if not IsSea3BeautifulDomainPos(hrp.Position) then
   warn("[Polar Hub] No se pudo entrar al dominio de Beautiful Pirate.")
   return false
  end
 elseif IsSea3BeautifulDomainPos(hrp.Position) and (not IsSea3BeautifulDomainPos(targetPos)) and CommF then
  local ok, ret = pcall(function()
   return CommF:InvokeServer("requestEntrance", "TurtleEntranceBoss")
  end)
  if not movementContextIsCurrent(ctx) then return false end
  if not (ok and typeof(ret) == "Vector3") then
   local mapF = workspace:FindFirstChild("Map")
   local wDoor = mapF and mapF:FindFirstChild("Waterfall") and mapF.Waterfall:FindFirstChild("BossRoom")
    and mapF.Waterfall.BossRoom:FindFirstChild("Door") and mapF.Waterfall.BossRoom.Door:FindFirstChild("BossDoor")
    and mapF.Waterfall.BossRoom.Door.BossDoor:FindFirstChild("Hitbox")
   local exitCF = (wDoor and wDoor:IsA("BasePart") and wDoor.CFrame) or CFrame.new(5369.0, 34.1, -497.1)
   if (hrp.Position - exitCF.Position).Magnitude > 14 then
    if not MoveDirectly(exitCF, opts) then return false end
   end
   ok, ret = pcall(function()
    return CommF:InvokeServer("requestEntrance", "TurtleEntranceBoss")
   end)
  end
  if ok and typeof(ret) == "Vector3" then
   if not movementContextIsCurrent(ctx) then return false end
   local aChar = LocalPlayer.Character
   local aHrp = (aChar and aChar:FindFirstChild("HumanoidRootPart")) or hrp
   aHrp.CFrame = CFrame.new(ret)
   aHrp.AssemblyLinearVelocity = Vector3.zero
   task.wait(0.25)
   hrp = aHrp
  end
  if IsSea3BeautifulDomainPos(hrp.Position) then
   warn("[Polar Hub] No se pudo salir del dominio de Beautiful Pirate.")
   return false
  end
 end

 -- Sea 3 Submerged Island: mantener cargado en Workspace y usar Home (si esta ahi) o Submarino con proximidad real al NPC
 local _humNow = char:FindFirstChildOfClass("Humanoid")
 local _canUseShortcuts = (not opts.noShortcuts) and (not _humNow or not _humNow.Sit)
 if IsSea3SubmergedPos(targetPos) then
  EnsureSubmergedMapLoaded()
  if not IsSea3SubmergedPos(hrp.Position) then
   local entered = false
   if _canUseShortcuts and Polar.Travel and type(Polar.Travel.CanUseHomeTeleport) == "function" then
    local canH, _, hInfo = Polar.Travel.CanUseHomeTeleport(opts)
    if canH and hInfo and hInfo.isSubmerged then
     Polar.Travel.RunSurfaceShortcuts(hrp, targetPos, opts)
     if not movementContextIsCurrent(ctx) then return false end
     local hChar = LocalPlayer.Character
     local hHrp = hChar and hChar:FindFirstChild("HumanoidRootPart")
     if hHrp and IsSea3SubmergedPos(hHrp.Position) then
      hrp = hHrp
      entered = true
     end
    end
   end
   if not entered then
    entered = EnterSubmergedViaTiki(routeCancelToken)
    if not movementContextIsCurrent(ctx) then return false end
   end
   local aChar = LocalPlayer.Character
   hrp = (aChar and aChar:FindFirstChild("HumanoidRootPart")) or hrp
   if (not entered) or (not hrp) or (not IsSea3SubmergedPos(hrp.Position)) then
    warn("[Polar Hub] No se pudo entrar a Submerged Island via submarino.")
    return false
   end
  end
 elseif IsSea3SubmergedPos(hrp.Position) and not IsSea3SubmergedPos(targetPos) then
  local exited = (Polar.Travel and type(Polar.Travel.ExitSubmergedSmart) == "function")
   and Polar.Travel.ExitSubmergedSmart(targetPos, opts)
   or ExitSubmergedViaSubmarine(targetPos, routeCancelToken)
  if not travelTokenIsCurrent(routeCancelToken) then return false end
  if not movementContextIsCurrent(ctx) then return false end
  local aChar = LocalPlayer.Character
  hrp = (aChar and aChar:FindFirstChild("HumanoidRootPart")) or hrp
  if (not exited) or (not hrp) or IsSea3SubmergedPos(hrp.Position) then
   warn("[Polar Hub] No se pudo salir de Submerged Island via submarino.")
   return false
  end
 end

 -- Global smart router: Home Point (Sea 1/2/3) + Castle Portals A/B/C (0 Beli, 1-hop/2-hop) & Tiki Submarine shortcut
 if _canUseShortcuts and (not IsSea3SubmergedPos(hrp.Position)) and (not IsSea3SubmergedPos(targetPos)) and (not IsSea3BeautifulDomainPos(hrp.Position)) and (not IsSea3BeautifulDomainPos(targetPos)) then
  hrp = MoveViaSea3SurfaceShortcuts(hrp, targetPos, opts)
  if not travelTokenIsCurrent(routeCancelToken) or not movementContextIsCurrent(ctx) then return false end
 end

 if not movementContextIsCurrent(ctx) then return false end
 return MoveDirectly(targetCFrame, opts)
 end
 local ok, moved = xpcall(runRoute, debug.traceback)
 if self._routeState and self._routeState.id == routeId then
  self._routeState = nil
  if self._activeOwner == routeOwner then self._activeOwner = nil end
  if Polar.Travel and Polar.Travel._activeOwner == routeOwner then
   Polar.Travel._activeOwner = nil
  end
 end
 if not ok then
  warn("[Polar Hub] Teleport route failed: " .. tostring(moved))
  return false
 end
 return moved == true
end

function Polar.Teleport:ToIsland(islandName)
 if not islandName or islandName == "" then return end

 local lowerIsland = string.lower(islandName)
 local inCursedShip = game.PlaceId == 4442272183 or (LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") and LocalPlayer.Character.HumanoidRootPart.Position.Z > 25000)
 if inCursedShip and lowerIsland == "cursed ship" then
  return
 end

 -- Fallbacks / Landing coords verificadas en superficie (evita marcadores subterraneos de _WorldOrigin.Locations como Hydra Y=-989 o Turtle Y=-548)
 local fallbacks = {
  ["bandit"] = Vector3.new(1051.8, 16.0, 1557.7),
  ["starter island"] = Vector3.new(1051.8, 16.0, 1557.7),
  ["town"] = Vector3.new(-655.0, 15.0, 1550.0),
  ["middle town"] = Vector3.new(-655.0, 15.0, 1550.0),
  ["jungle"] = Vector3.new(-1461.0, 30.0, -51.0),
  ["pirate"] = Vector3.new(-1151.6, 14.0, 3863.1),
  ["pirate village"] = Vector3.new(-1151.6, 14.0, 3863.1),
  ["desert"] = Vector3.new(1066.8, 16.0, 4430.1),
  ["snow"] = Vector3.new(1400.6, 80.0, -1311.3),
  ["frozen village"] = Vector3.new(1400.6, 80.0, -1311.3),
  ["bandit village"] = Vector3.new(-2880.7, 15.0, 5430.9),
  ["marine"] = Vector3.new(-4699.3, 15.0, 4227.6),
  ["marine fortress"] = Vector3.new(-4699.3, 15.0, 4227.6),
  ["sky"] = Vector3.new(-5406.3, 410.1, -694.0),
  ["skylands"] = Vector3.new(-5406.3, 410.1, -694.0),
  ["prison"] = Vector3.new(5208.3, 16.0, 736.6),
  ["colosseum"] = Vector3.new(-1342.3, 15.0, -2928.6),
  ["magma"] = Vector3.new(-5308.9, 20.0, 8482.7),
  ["magma village"] = Vector3.new(-5308.9, 20.0, 8482.7),
  ["fishman"] = Vector3.new(61163.9, 15.0, 1819.8),
  ["underwater city"] = Vector3.new(61163.9, 15.0, 1819.8),
  ["upper sky"] = Vector3.new(-7033.1, 5590.6, 1353.1),
  ["fountain"] = Vector3.new(5263.5, 75.0, 4087.6),
  ["fountain city"] = Vector3.new(5263.5, 75.0, 4087.6),
  ["sewers"] = Vector3.new(-196.8, -545.6, 106.8),
  -- Sea 2 Landing Positions Verificadas en vivo (_WorldOrigin.Locations - Update 31)
  ["kingdom of rose"] = Vector3.new(-195.1, 155.3, 279.9),
  ["cafe"] = Vector3.new(-380.4, 72.8, 303.2),
  ["factory"] = Vector3.new(431.0, 238.4, -433.2),
  ["sea 2 colosseum"] = Vector3.new(-1836.4, 72.8, 1360.2),
  ["swan's room"] = Vector3.new(2293.7, 12.5, 663.1),
  ["dark arena"] = Vector3.new(3807.1, 11.8, -3452.2),
  ["green zone"] = Vector3.new(-2340.8, 155.3, -3396.3),
  ["graveyard"] = Vector3.new(-5577.9, 87.6, -782.2),
  ["graveyard island"] = Vector3.new(-5577.9, 87.6, -782.2),
  ["snow mountain"] = Vector3.new(856.2, 50.3, -5278.3),
  ["hot and cold"] = Vector3.new(-5734.3, 49.4, -5146.4),
  ["cursed ship"] = Vector3.new(900.9, 144.0, 33072.6),
  ["ice castle"] = Vector3.new(6062.3, 155.3, -6880.9),
  ["forgotten island"] = Vector3.new(-3194.2, 155.3, -10795.3),
  -- Sea 3 Landing Positions Verificadas
  ["port town"] = Vector3.new(-450.2, 107.6, 5950.7),
  ["hydra island"] = Vector3.new(5214.3, 1000.4, 759.5),
  ["dragon dojo"] = Vector3.new(5868.4, 1204.6, 870.8),
  ["great tree"] = Vector3.new(2485.7, 73.3, -6788.7),
  ["temple of time"] = Vector3.new(28974.2, 14889.0, -119.1),
  ["ancient clock"] = Vector3.new(29523.0, 15094.0, -88.0),
  ["secret temple"] = Vector3.new(5226.0, 63.0, 858.0),
  ["friendly arena"] = Vector3.new(5012.0, 72.0, -1571.0),
  ["floating turtle"] = Vector3.new(-12680.4, 389.9, -9902.1),
  ["turtle"] = Vector3.new(-12680.4, 389.9, -9902.1),
  ["mansion"] = Vector3.new(-12547.8, 337.2, -7487.1),
  ["beautiful pirate domain"] = Vector3.new(5366.5, 71.1, -225.9),
  ["haunted castle"] = Vector3.new(-9517.0, 172.0, 6078.4),
  ["sea of treats"] = Vector3.new(-2022.3, 36.9, -12031.0),
  ["cake land"] = Vector3.new(-2022.3, 36.9, -12031.0),
  ["peanut land"] = Vector3.new(-2105.6, 37.2, -10195.6),
  ["ice cream land"] = Vector3.new(-819.4, 64.9, -10967.3),
  ["chocolate land"] = Vector3.new(231.7, 23.8, -12200.3),
  ["candy cane land"] = Vector3.new(-1164.5, 59.2, -14492.7),
  ["north pole"] = Vector3.new(-1164.5, 59.2, -14492.7),
  ["tiki outpost"] = Vector3.new(-16548.9, 55.6, -172.9),
  ["submerged island"] = Vector3.new(10780.6, -2088.5, 9260.4),
  ["sealed cavern"] = Vector3.new(10346.0, -2228.0, 9646.0),
  ["sharkman arena"] = Vector3.new(9908.0, -11044.0, 9679.0),
  ["castle on sea"] = Vector3.new(-5116.3, 315.7, -3133.6),
  ["castle on the sea"] = Vector3.new(-5116.3, 315.7, -3133.6)
 }

 local pos = fallbacks[lowerIsland]
 if lowerIsland == "colosseum" and type(Polar.GetSea) == "function" then
  local okSea, currentSea = pcall(function() return Polar.GetSea() end)
  if okSea and tonumber(currentSea) == 2 then
   pos = Vector3.new(-1836.4, 72.8, 1360.2)
  end
 end
 if not pos then
  local origin = workspace:FindFirstChild("_WorldOrigin")
  local locs = origin and origin:FindFirstChild("Locations")
  if locs then
   local exact = locs:FindFirstChild(islandName)
   if exact and exact:IsA("BasePart") then
    pos = exact.Position
   else
    for _, v in ipairs(locs:GetChildren()) do
     if v:IsA("BasePart") and string.find(string.lower(v.Name), lowerIsland, 1, true) then
      pos = v.Position
      break
     end
    end
   end
  end
 end

 if pos then
  print("[Polar Hub] [TP] Viajando hacia isla: " .. islandName)
  local safeY = (pos.Y < -50 or string.find(lowerIsland, "sewer") or string.find(lowerIsland, "fish") or string.find(lowerIsland, "underwater") or string.find(lowerIsland, "submerged")) and (pos.Y + 4) or (pos.Y + 12)
  Polar.Teleport:To(CFrame.new(pos.X, safeY, pos.Z))
  task.wait(0.8)
 end
end


-- Restore preserved user preferences across hot-reloads
Polar.Teleport.TweenSpeed = _prevTweenSpeed
getgenv().PolarTweenSpeed = Polar.Teleport.TweenSpeed
if _prevTravel and Polar.Travel then
    if _prevTravel.Enabled ~= nil then Polar.Travel.Enabled = _prevTravel.Enabled end
    if _prevTravel.AllowHomeTeleport ~= nil then Polar.Travel.AllowHomeTeleport = _prevTravel.AllowHomeTeleport end
    if _prevTravel.MinSaveSeconds ~= nil then Polar.Travel.MinSaveSeconds = _prevTravel.MinSaveSeconds end
    if _prevTravel.PortalLoadWaitSec ~= nil then Polar.Travel.PortalLoadWaitSec = _prevTravel.PortalLoadWaitSec end
    if _prevTravel.PortalMaxStreamWaitSec ~= nil then Polar.Travel.PortalMaxStreamWaitSec = _prevTravel.PortalMaxStreamWaitSec end
    if _prevTravel.LastRoute ~= nil then Polar.Travel.LastRoute = _prevTravel.LastRoute end
end

-- Expose extra helpers & global aliases
Polar.Teleport.MoveDirectly = MoveDirectly
Polar.Teleport._Loaded = true
Polar.Teleport._SessionId = myTeleportSession

Polar.Travel = Polar.Travel or {}
Polar.Travel.IsSubmergedPos = IsSea3SubmergedPos
Polar.Travel.IsBeautifulDomainPos = IsSea3BeautifulDomainPos
Polar.Travel.EnsureSubmergedMapLoaded = EnsureSubmergedMapLoaded
Polar.Travel.EnterSubmergedViaTiki = EnterSubmergedViaTiki
Polar.Travel.ExitSubmergedViaSubmarine = ExitSubmergedViaSubmarine
Polar.Travel.TrySea3BoatCastlePortal = TrySea3BoatCastlePortal
Polar.Travel.FindCursedShipEntrance = FindCursedShipEntrance
Polar.Travel.FindCursedShipExit = FindCursedShipExit
Polar.Travel._Loaded = true
Polar.Travel._SessionId = myTeleportSession

getgenv().PolarTeleport = Polar.Teleport
getgenv().PolarTravel = Polar.Travel
getgenv().PolarBypassTeleport = function(cf, opts)
    return Polar.Teleport:To(cf, opts)
end

return Polar.Teleport
