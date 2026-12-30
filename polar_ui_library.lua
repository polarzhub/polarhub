--[[
    ==============================================================================
    POLAR HUB | UI LIBRARY V4 (PRODUCTION ENGINE - polar_ui_library.lua)
    ==============================================================================
    Full Polar UI V4 design language + 100% backward-compatible Polar Hub API:
      - PolarUI:MakeWindow / MakeTab / SelectTab / AddSection
      - AddToggle / AddSlider / AddDropdown (Single & Multi) / AddButton /
        AddParagraph / AddTextBox / AddColorPicker
      - PolarUI:Notify / SetScale / SetTheme / SetLanguage
      - Full compatibility with Polar.Registry:HookUILibrary (polar_integrity.lua)
      - Direct Tab.Col1 / Tab.Col2 + Section_ naming compatibility for hot-reload
        modules (polar_esp.lua, polar_info.lua, sea3.lua, polar_events.lua,
        polar_sea_events.lua)
      - Live integrations: STOP TWEEN orb -> Polar.Teleport:Cancel + ReleaseHover,
        DEBUG_FRAME -> live Polar telemetry + Moon + Fruits, FARM_DETAILS modal ->
        Polar.Info.CollectActiveFeatures + StopAllActive + PurgeLeaks,
        Deep Search across every control in Polar Hub, Favorites, Topbar Dock.
    ==============================================================================
]]

local CoreGui = game:GetService("CoreGui")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StatsService = game:GetService("Stats")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait(0.1)
    LocalPlayer = Players.LocalPlayer
end

local PolarUI = {}
PolarUI.__index = PolarUI
PolarUI._IsV4 = true

-- ==============================================================================
-- 1. PRIVILEGE & LOGO RESOLVER
-- ==============================================================================
local function ensurePrivileges()
    if setidentity then pcall(setidentity, 8) end
    if setthreadidentity then pcall(setthreadidentity, 8) end
end

local function getGuiParent()
    ensurePrivileges()
    if type(gethui) == "function" then
        local ok, h = pcall(gethui)
        if ok and h then return h end
    end
    if type(get_hidden_gui) == "function" then
        local ok, h = pcall(get_hidden_gui)
        if ok and h then return h end
    end
    local okC, cg = pcall(function() return game:GetService("CoreGui") end)
    if okC and cg then return cg end
    return LocalPlayer:FindFirstChildOfClass("PlayerGui")
end

local _cachedLogoAsset = nil
local function resolvePolarLogo(preferredFile)
    if _cachedLogoAsset and _cachedLogoAsset ~= "" then
        return _cachedLogoAsset
    end
    local candidates = {}
    if type(preferredFile) == "string" and preferredFile ~= "" then
        table.insert(candidates, preferredFile)
    end
    table.insert(candidates, "polar_logo_purple.png")
    table.insert(candidates, "polar_logo_blue.png")
    table.insert(candidates, "polar_logo.png")

    if type(getcustomasset) == "function" and type(isfile) == "function" then
        for _, f in ipairs(candidates) do
            local okE, exists = pcall(isfile, f)
            if okE and exists then
                local okA, asset = pcall(getcustomasset, f)
                if okA and type(asset) == "string" and asset ~= "" then
                    _cachedLogoAsset = asset
                    return asset
                end
            end
        end
    end

    if type(writefile) == "function" and type(getcustomasset) == "function" and game and game.HttpGet then
        for _, f in ipairs(candidates) do
            local okG, bytes = pcall(function()
                return game:HttpGet("https://raw.githubusercontent.com/polarzhub/polarhub/refs/heads/main/" .. f)
            end)
            if okG and type(bytes) == "string" and #bytes > 100 then
                pcall(writefile, f, bytes)
                local okA, asset = pcall(getcustomasset, f)
                if okA and type(asset) == "string" and asset ~= "" then
                    _cachedLogoAsset = asset
                    return asset
                end
            end
        end
    end

    return ""
end

local function purgePreviousUIs()
    local prevDestroy = getgenv and getgenv()._PolarUIv4Destroy
    if type(prevDestroy) == "function" then
        pcall(prevDestroy)
    end
    if getgenv and getgenv()._PolarUIv4Preview and type(getgenv()._PolarUIv4Preview.Destroy) == "function" then
        pcall(getgenv()._PolarUIv4Preview.Destroy)
        getgenv()._PolarUIv4Preview = nil
    end

    local targets = {}
    local function addTarget(t)
        if t and typeof(t) == "Instance" then
            table.insert(targets, t)
        end
    end
    if type(gethui) == "function" then local ok, h = pcall(gethui); if ok then addTarget(h) end end
    if type(get_hidden_gui) == "function" then local ok, h = pcall(get_hidden_gui); if ok then addTarget(h) end end
    pcall(function() addTarget(game:GetService("CoreGui")) end)
    pcall(function() addTarget(LocalPlayer:FindFirstChild("PlayerGui")) end)

    local oldNames = {
        PolarUI_V4 = true,
        PolarUI_V4_Topbar = true,
        PolarUI_V4_Preview = true,
        PolarHub_Onyx_UI = true,
        Quantum_Onyx_UI = true,
        ["redz Library V5"] = true,
    }
    for _, container in ipairs(targets) do
        for _, child in ipairs(container:GetChildren()) do
            if oldNames[child.Name] then
                pcall(function() child:Destroy() end)
            end
        end
    end
end

-- ==============================================================================
-- 2. DESIGN TOKENS (EXACT V4 PALETTE, GRADIENTS, FONTS, CATEGORY METADATA)
-- ==============================================================================
local Tokens = {
    Brand = {
        Name         = "Polar Hub",
        WordLeft     = "POLAR",
        WordRight    = "HUB",
        HeroRich     = 'WELCOME TO\n<font color="#f8042e">POLAR HUB</font>\nBLOX FRUIT HUB',
        HeroDesc     = "Thanks for using Polar Hub.\nWe are committed to bringing the greatest\nUpdate 31 experience to users !",
        CreditInvite = 'JOIN OUR <font color="#f8042e">COMMUNITY</font> !',
        CreditSub    = '<font color="#f8042e">GITHUB</font> polarzhub/polarhub',
        InviteText   = "https://github.com/polarzhub/polarhub",
        LogoFile     = "polar_logo_purple.png",
    },
    Palette = {
        BgMain       = Color3.fromRGB(24, 24, 24),
        BgCard       = Color3.fromRGB(20, 20, 20),
        BgDark       = Color3.fromRGB(16, 16, 16),
        BgDock       = Color3.fromRGB(35, 35, 35),
        BgTooltip    = Color3.fromRGB(25, 25, 25),
        AccentDark   = Color3.fromRGB(157, 2, 31),
        AccentMid    = Color3.fromRGB(125, 2, 27),
        AccentBright = Color3.fromRGB(248, 4, 46),
        AccentStroke = Color3.fromRGB(253, 1, 12),
        AccentNeon   = Color3.fromRGB(255, 51, 51),
        SliderFill   = Color3.fromRGB(175, 40, 42),
        BorderSoft   = Color3.fromRGB(60, 60, 60),
        Placeholder  = Color3.fromRGB(117, 117, 117),
        TextWhite    = Color3.fromRGB(255, 255, 255),
        TextLight    = Color3.fromRGB(220, 220, 220),
        TextMuted    = Color3.fromRGB(165, 165, 165),
        StatusGreen  = Color3.fromRGB(57, 211, 83),
        StatusYellow = Color3.fromRGB(227, 179, 65),
    },
    Gradients = {
        MainBackdrop = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(157, 2, 31)),
            ColorSequenceKeypoint.new(0.468, Color3.fromRGB(47, 29, 32)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(24, 24, 24)),
        }),
        HomeCardFill = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(157, 2, 31)),
            ColorSequenceKeypoint.new(0.639, Color3.fromRGB(76, 22, 32)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(36, 29, 30)),
        }),
        HomeCardStroke = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(157, 2, 31)),
            ColorSequenceKeypoint.new(0.287, Color3.fromRGB(76, 22, 32)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(24, 24, 24)),
        }),
        TileFill = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(157, 2, 31)),
            ColorSequenceKeypoint.new(0.525, Color3.fromRGB(76, 22, 32)),
            ColorSequenceKeypoint.new(0.815, Color3.fromRGB(40, 19, 23)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(24, 18, 19)),
        }),
        TileStroke = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(157, 2, 31)),
            ColorSequenceKeypoint.new(0.753, Color3.fromRGB(76, 22, 32)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(20, 19, 19)),
        }),
        RowFill = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(109, 1, 23)),
            ColorSequenceKeypoint.new(0.532, Color3.fromRGB(40, 19, 23)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(24, 18, 19)),
        }),
        PanelFill = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(76, 21, 31)),
            ColorSequenceKeypoint.new(0.223, Color3.fromRGB(40, 19, 23)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(24, 18, 19)),
        }),
        SearchFill = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(157, 2, 31)),
            ColorSequenceKeypoint.new(0.0691, Color3.fromRGB(76, 22, 32)),
            ColorSequenceKeypoint.new(0.807, Color3.fromRGB(28, 24, 25)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(24, 24, 24)),
        }),
        SearchStroke = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(157, 2, 31)),
            ColorSequenceKeypoint.new(0.287, Color3.fromRGB(76, 22, 32)),
            ColorSequenceKeypoint.new(0.656, Color3.fromRGB(28, 24, 25)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(24, 24, 24)),
        }),
        SectionFrameStroke = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(26, 25, 25)),
            ColorSequenceKeypoint.new(0.147, Color3.fromRGB(34, 23, 25)),
            ColorSequenceKeypoint.new(0.563, Color3.fromRGB(156, 3, 31)),
            ColorSequenceKeypoint.new(0.919, Color3.fromRGB(33, 23, 25)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(37, 22, 25)),
        }),
        SplitDivider = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(16, 16, 16)),
            ColorSequenceKeypoint.new(0.147, Color3.fromRGB(34, 23, 25)),
            ColorSequenceKeypoint.new(0.563, Color3.fromRGB(156, 3, 31)),
            ColorSequenceKeypoint.new(0.919, Color3.fromRGB(33, 23, 25)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(22, 15, 17)),
        }),
        IconRed = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(157, 2, 31)),
            ColorSequenceKeypoint.new(0.425, Color3.fromRGB(163, 5, 33)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 51, 51)),
        }),
        OrbRing = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 51, 51)),
            ColorSequenceKeypoint.new(0.25, Color3.fromRGB(74, 30, 30)),
            ColorSequenceKeypoint.new(0.5, Color3.fromRGB(24, 24, 24)),
            ColorSequenceKeypoint.new(0.75, Color3.fromRGB(78, 31, 31)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 51, 51)),
        }),
    },
    Assets = {
        TopoPattern   = "rbxassetid://2151741365",
        HoverGlow9S   = "rbxassetid://16261022724",
        CircleMask    = "rbxassetid://16284242787",
        SliderKnob    = "rbxassetid://16284326668",
        TickIcon      = "rbxassetid://16282494512",
        CheckOuter    = "rbxassetid://16798759567",
        CheckInner    = "rbxassetid://16798797371",
        SyncBadge     = "rbxassetid://126250542451453",
        WarnBadge     = "rbxassetid://10738342095",
        SearchIcon    = "http://www.roblox.com/asset/?id=72965444708833",
        SearchIconW   = "http://www.roblox.com/asset/?id=6031154871",
        ReturnSprite  = "rbxassetid://3926305904",
        ReturnOffset  = Vector2.new(884, 364),
        ReturnSize    = Vector2.new(36, 36),
        SocialGlow    = "rbxassetid://16171994145",
        SocialDiscord = "rbxassetid://16171891828",
        SocialYouTube = "rbxassetid://16171897995",
        SocialTikTok  = "rbxassetid://16171900314",
        ColorWheel    = "rbxassetid://1433361550",
        ColorValue    = "rbxassetid://359311684",
        IconConfig    = "http://www.roblox.com/asset/?id=6034418511",
        IconFarm      = "http://www.roblox.com/asset/?id=6022668911",
        IconEvent     = "http://www.roblox.com/asset/?id=6034848752",
        IconSea1      = "http://www.roblox.com/asset/?id=6023426941",
        IconSea2      = "http://www.roblox.com/asset/?id=6035145359",
        IconSea3      = "http://www.roblox.com/asset/?id=6031084743",
        IconRace      = "http://www.roblox.com/asset/?id=6031260782",
        IconSeaEvent  = "http://www.roblox.com/asset/?id=6023426906",
        IconPlayers   = "http://www.roblox.com/asset/?id=6034287513",
        IconMisc      = "http://www.roblox.com/asset/?id=6022668909",
        IconSetting   = "http://www.roblox.com/asset/?id=6031280882",
    },
    Fonts = {
        Regular        = Font.new("rbxasset://fonts/families/SourceSansPro.json", Enum.FontWeight.Regular, Enum.FontStyle.Normal),
        SemiBold       = Font.new("rbxasset://fonts/families/SourceSansPro.json", Enum.FontWeight.SemiBold, Enum.FontStyle.Normal),
        SemiBoldItalic = Font.new("rbxasset://fonts/families/SourceSansPro.json", Enum.FontWeight.SemiBold, Enum.FontStyle.Italic),
        Bold           = Font.new("rbxasset://fonts/families/SourceSansPro.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal),
        BoldItalic     = Font.new("rbxasset://fonts/families/SourceSansPro.json", Enum.FontWeight.Bold, Enum.FontStyle.Italic),
        Heavy          = Font.new("rbxasset://fonts/families/SourceSansPro.json", Enum.FontWeight.Heavy, Enum.FontStyle.Normal),
        Bangers        = Font.new("rbxasset://fonts/families/Bangers.json", Enum.FontWeight.Regular, Enum.FontStyle.Normal),
        GothamRegular  = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Regular, Enum.FontStyle.Normal),
        GothamMedium   = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Medium, Enum.FontStyle.Normal),
        GothamBold     = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal),
        GothamHeavy    = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy, Enum.FontStyle.Normal),
    },
}

local CategoryMeta = {
    ["Home"]        = { Display = "MAIN FARM",  Desc = "Auto farm levels, skills, bosses & mastery",   Icon = Tokens.Assets.IconFarm,     Order = 10 },
    ["Info"]        = { Display = "INFO",       Desc = "Version, active monitor & global modules",     Icon = Tokens.Assets.IconConfig,   Order = 15 },
    ["Stats"]       = { Display = "STATS & ESP",Desc = "ESP Global 2D & auto stat distribution",       Icon = Tokens.Assets.IconMisc,     Order = 20 },
    ["Status"]      = { Display = "STATUS",     Desc = "Live world bosses & event radar",              Icon = Tokens.Assets.IconSea3,     Order = 30 },
    ["Sea Event"]   = { Display = "SEA EVENT",  Desc = "Boats, crew, Sea Beasts, Leviathan & Map 3D",  Icon = Tokens.Assets.IconSeaEvent, Order = 35 },
    ["Events"]      = { Display = "EVENTS",     Desc = "Navidad 2026, regalos, chimeneas & Krampus",   Icon = Tokens.Assets.IconEvent,    Order = 37 },
    ["Tree Farm"]   = { Display = "TREE FARM",  Desc = "Auto Planks & Skull Guitar tree farming",      Icon = Tokens.Assets.IconSea2,     Order = 39 },
    ["Shop"]        = { Display = "SHOP",       Desc = "Abilities, fighting styles, swords & guns",    Icon = Tokens.Assets.IconConfig,   Order = 40 },
    ["Quest Farm"]  = { Display = "QUEST FARM", Desc = "Horned Man, Citizen & special sea quests",     Icon = Tokens.Assets.IconRace,     Order = 50 },
    ["Teleport"]    = { Display = "TELEPORT",   Desc = "Smart portals, submarine & island travel",     Icon = Tokens.Assets.IconSea1,     Order = 60 },
    ["Combat PvP"]  = { Display = "COMBAT PVP", Desc = "PvP tools and combat utilities",               Icon = Tokens.Assets.IconPlayers,  Order = 70 },
    ["Server Hop"]  = { Display = "SERVER HOP", Desc = "Server finder & hop utilities",                Icon = Tokens.Assets.IconSea2,     Order = 80 },
    ["Misc"]        = { Display = "MISC",       Desc = "Speed, infinite jump, NoClip & utilities",     Icon = Tokens.Assets.IconSetting,  Order = 90 },
}

PolarUI.Tokens = Tokens

-- ==============================================================================
-- 3. INTERNAL UI HELPERS
-- ==============================================================================
local function make(className, props, parent)
    local inst = Instance.new(className)
    if props then
        for k, v in pairs(props) do
            inst[k] = v
        end
    end
    if parent then
        inst.Parent = parent
    end
    return inst
end

local function addTextLimit(parent, minSz, maxSz)
    return make("UITextSizeConstraint", {
        MinTextSize = minSz or 1,
        MaxTextSize = maxSz or 32,
    }, parent)
end

local function addGradientFrame(parent, cornerRadius, fillSeq, strokeSeq, strokeThick, fillRot, strokeRot, restFillAlpha)
    local g = make("Frame", {
        Name = "Gradient",
        Position = UDim2.new(0, 0, 0, 0),
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundColor3 = Color3.fromRGB(255, 255, 255),
        BackgroundTransparency = (restFillAlpha ~= nil) and restFillAlpha or 1,
        BorderSizePixel = 0,
        ZIndex = 0,
    }, parent)
    make("UICorner", { CornerRadius = cornerRadius or UDim.new(0, 10) }, g)
    if fillSeq then
        make("UIGradient", {
            Color = fillSeq,
            Rotation = fillRot or -90,
        }, g)
    end
    if strokeSeq then
        local st = make("UIStroke", {
            Color = Color3.fromRGB(255, 255, 255),
            Thickness = strokeThick or 2,
            Transparency = 0,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
            LineJoinMode = Enum.LineJoinMode.Round,
        }, g)
        make("UIGradient", {
            Color = strokeSeq,
            Rotation = strokeRot or -85,
        }, st)
    end
    return g
end

local function attachCardHover(interactive, gradFrame, hoverAlpha)
    if not interactive or not gradFrame then return end
    local targetAlpha = hoverAlpha or 0.55
    interactive.MouseEnter:Connect(function()
        TweenService:Create(gradFrame, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
            BackgroundTransparency = targetAlpha,
        }):Play()
    end)
    interactive.MouseLeave:Connect(function()
        TweenService:Create(gradFrame, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
            BackgroundTransparency = 1,
        }):Play()
    end)
end

local function attachHoverGlow(btn, glowImg, activeAlpha)
    if not btn or not glowImg then return end
    btn.MouseEnter:Connect(function()
        TweenService:Create(glowImg, TweenInfo.new(0.14), { ImageTransparency = activeAlpha or 0.3 }):Play()
    end)
    btn.MouseLeave:Connect(function()
        TweenService:Create(glowImg, TweenInfo.new(0.14), { ImageTransparency = 1 }):Play()
    end)
end

local function makeDraggable(guiObj, connections, handleObj)
    local trigger = handleObj or guiObj
    local dragging = false
    local dragStart, startPos, dragInput

    table.insert(connections, trigger.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = guiObj.Position
            local connEnd
            connEnd = input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    dragging = false
                    if connEnd then connEnd:Disconnect() end
                end
            end)
        end
    end))

    table.insert(connections, trigger.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
            dragInput = input
        end
    end))

    table.insert(connections, UserInputService.InputChanged:Connect(function(input)
        if dragging and input == dragInput then
            local delta = input.Position - dragStart
            guiObj.Position = UDim2.new(
                startPos.X.Scale, startPos.X.Offset + delta.X,
                startPos.Y.Scale, startPos.Y.Offset + delta.Y
            )
        end
    end))
end

local function buildPolarWordmark(parent, pos, size, zIndex, showBar, anchorPoint)
    local holder = make("Frame", {
        Name = "POLAR_WORDMARK",
        AnchorPoint = anchorPoint or Vector2.new(0.5, 0.5),
        Position = pos,
        Size = size,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = zIndex or 2,
    }, parent)

    local leftShadow = make("TextLabel", {
        Name = "LeftShadow",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 1, 0.48, 2),
        Size = UDim2.new(0.60, 0, 0.88, 0),
        BackgroundTransparency = 1,
        Text = Tokens.Brand.WordLeft,
        FontFace = Tokens.Fonts.BoldItalic,
        TextColor3 = Color3.fromRGB(0, 0, 0),
        TextTransparency = 0.45,
        TextScaled = true,
        TextXAlignment = Enum.TextXAlignment.Right,
        ZIndex = 1,
    }, holder)
    addTextLimit(leftShadow, 10, 56)

    local leftMain = make("TextLabel", {
        Name = "LeftMain",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 0, 0.48, 0),
        Size = UDim2.new(0.60, 0, 0.88, 0),
        BackgroundTransparency = 1,
        Text = Tokens.Brand.WordLeft,
        FontFace = Tokens.Fonts.BoldItalic,
        TextColor3 = Tokens.Palette.TextWhite,
        TextScaled = true,
        TextXAlignment = Enum.TextXAlignment.Right,
        ZIndex = 2,
    }, holder)
    addTextLimit(leftMain, 10, 56)
    make("UIStroke", {
        Color = Color3.fromRGB(255, 255, 255),
        Thickness = 0.8,
        Transparency = 0.55,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
    }, leftMain)

    local rightMain = make("TextLabel", {
        Name = "RightMain",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0.61, 0, 0.48, 0),
        Size = UDim2.new(0.39, 0, 0.88, 0),
        BackgroundTransparency = 1,
        Text = Tokens.Brand.WordRight,
        FontFace = Tokens.Fonts.BoldItalic,
        TextColor3 = Color3.fromRGB(36, 8, 14),
        TextScaled = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 2,
    }, holder)
    addTextLimit(rightMain, 10, 56)
    make("UIStroke", {
        Color = Tokens.Palette.AccentBright,
        Thickness = 2.2,
        Transparency = 0.05,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
    }, rightMain)

    if showBar then
        local bar = make("Frame", {
            Name = "AccentBar",
            AnchorPoint = Vector2.new(0.5, 1),
            Position = UDim2.new(0.5, 0, 1, 0),
            Size = UDim2.new(0.86, 0, 0, 2.5),
            BackgroundColor3 = Tokens.Palette.AccentBright,
            BorderSizePixel = 0,
            ZIndex = 2,
        }, holder)
        make("UICorner", { CornerRadius = UDim.new(1, 0) }, bar)
    end
    return holder
end

local function buildSearchBox(parent, pos, size, onTextChanged, onDeepSearch, cornerRad)
    local cr = cornerRad or UDim.new(0.3, 0)
    local boxFrame = make("Frame", {
        Name = "SearchBox",
        Position = pos,
        Size = size,
        BackgroundColor3 = Tokens.Palette.BgCard,
        BackgroundTransparency = 0.5,
        BorderSizePixel = 0,
        ZIndex = 3,
    }, parent)
    make("UICorner", { CornerRadius = cr }, boxFrame)
    addGradientFrame(boxFrame, cr, Tokens.Gradients.SearchFill, Tokens.Gradients.SearchStroke, 2.5, -90, -90, 1)

    local tb = make("TextBox", {
        Name = "Textbox",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0),
        Size = onDeepSearch and UDim2.new(0.72, 0, 0.58, 0) or UDim2.new(1, 0, 0.78, 0),
        BackgroundTransparency = 1,
        Text = "",
        PlaceholderText = "SEARCH ...",
        PlaceholderColor3 = Tokens.Palette.Placeholder,
        FontFace = Tokens.Fonts.SemiBoldItalic,
        TextColor3 = Tokens.Palette.TextWhite,
        TextScaled = true,
        TextXAlignment = Enum.TextXAlignment.Center,
        ClearTextOnFocus = false,
        ZIndex = 2,
    }, boxFrame)
    addTextLimit(tb, 9, onDeepSearch and 24 or 14)

    if onTextChanged then
        tb:GetPropertyChangedSignal("Text"):Connect(function()
            onTextChanged(tb.Text)
        end)
    end

    if onDeepSearch then
        local dsBtn = make("TextButton", {
            Name = "DeepSearchBtn",
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -4, 0.5, 0),
            Size = UDim2.new(0.26, 0, 0.72, 0),
            BackgroundColor3 = Tokens.Palette.AccentDark,
            BackgroundTransparency = 0.25,
            BorderSizePixel = 0,
            AutoButtonColor = false,
            Text = "",
            ZIndex = 4,
        }, boxFrame)
        make("UICorner", { CornerRadius = UDim.new(0.25, 0) }, dsBtn)

        local dsIcon = make("ImageLabel", {
            Name = "Icon",
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 6, 0.5, 0),
            Size = UDim2.new(0.24, 0, 0.84, 0),
            BackgroundTransparency = 1,
            Image = Tokens.Assets.SearchIcon,
            ScaleType = Enum.ScaleType.Fit,
            ZIndex = 5,
        }, dsBtn)
        make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, dsIcon)

        local dsLbl = make("TextLabel", {
            Name = "Label",
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -4, 0.5, 0),
            Size = UDim2.new(0.72, 0, 0.66, 0),
            BackgroundTransparency = 1,
            Text = "DEEP SEARCH",
            FontFace = Tokens.Fonts.Bangers,
            TextColor3 = Tokens.Palette.TextWhite,
            TextScaled = true,
            ZIndex = 5,
        }, dsBtn)
        addTextLimit(dsLbl, 10, 26)

        dsBtn.MouseEnter:Connect(function()
            TweenService:Create(dsBtn, TweenInfo.new(0.14), { BackgroundTransparency = 0.08 }):Play()
        end)
        dsBtn.MouseLeave:Connect(function()
            TweenService:Create(dsBtn, TweenInfo.new(0.14), { BackgroundTransparency = 0.25 }):Play()
        end)
        dsBtn.MouseButton1Click:Connect(onDeepSearch)
    end

    return boxFrame, tb
end

local function buildReturnButton(parent, onClick)
    local btn = make("TextButton", {
        Name = "RETURN_BUTTON",
        Position = UDim2.new(0.86705, 0, 0.179, 0),
        Size = UDim2.new(0.07805, 0, 0.1161, 0),
        BackgroundColor3 = Tokens.Palette.BgCard,
        BackgroundTransparency = 0.5,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "",
        ZIndex = 3,
    }, parent)
    make("UICorner", { CornerRadius = UDim.new(0.3, 0) }, btn)
    local rGrad = addGradientFrame(btn, UDim.new(0.3, 0), ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(89, 1, 20)),
        ColorSequenceKeypoint.new(0.484, Color3.fromRGB(40, 19, 24)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(27, 5, 5)),
    }), Tokens.Gradients.SearchStroke, 2.5, -90, -90, 1)
    attachCardHover(btn, rGrad, 0.45)

    make("ImageLabel", {
        Name = "Icon",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(0.74, 0, 0.74, 0),
        BackgroundTransparency = 1,
        Image = Tokens.Assets.ReturnSprite,
        ImageRectOffset = Tokens.Assets.ReturnOffset,
        ImageRectSize = Tokens.Assets.ReturnSize,
        ScaleType = Enum.ScaleType.Fit,
        ZIndex = 2,
    }, btn)

    if onClick then btn.MouseButton1Click:Connect(onClick) end
    return btn
end

-- ==============================================================================
-- 4. LIVE POLAR HUB ENGINE BRIDGES (STOP TWEEN, TELEMETRY, MOON, FRUITS)
-- ==============================================================================
local function getPolarGlobal()
    return (getgenv and getgenv().Polar) or _G.Polar or {}
end

local function executeRealStopTween()
    local Polar = getPolarGlobal()
    pcall(function()
        if Polar.Teleport and type(Polar.Teleport.Cancel) == "function" then
            Polar.Teleport:Cancel()
        end
    end)
    pcall(function()
        if Polar.Combat and type(Polar.Combat.ReleaseHover) == "function" then
            Polar.Combat:ReleaseHover()
        end
    end)
    pcall(function()
        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if hrp then
            for _, ch in ipairs(hrp:GetChildren()) do
                if ch:IsA("BodyVelocity") or ch:IsA("BodyPosition") or ch:IsA("BodyGyro") then
                    if ch.Name == "Polar_MoveVelocity" or ch.Name:find("Polar") then
                        ch:Destroy()
                    end
                end
            end
            hrp.AssemblyLinearVelocity = Vector3.zero
        end
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if hum and hum.PlatformStand then
            hum.PlatformStand = false
        end
    end)
end

local function detectSeaLabel()
    local pid = game.PlaceId
    if pid == 2753915549 or pid == 85211729168715 then return "Sea 1" end
    if pid == 4442272000 or pid == 79091703265657 or pid == 4442272183 then return "Sea 2" end
    if pid == 7449423635 or pid == 107567784013444 or pid == 100117331123089 or pid == 100117331123088 then return "Sea 3" end
    return "Place " .. tostring(pid)
end

local function detectMoonPhase()
    local phase = "Unknown"
    pcall(function()
        local sky = Lighting:FindFirstChildOfClass("Sky")
        local id = sky and tostring(sky.MoonTextureId or "") or ""
        if id:find("9709149431") then phase = "Full Moon (100%)"
        elseif id:find("9709149052") then phase = "Waxing Gibbous (75%)"
        elseif id:find("9709143733") then phase = "First Quarter (50%)"
        elseif id:find("9709135895") then phase = "Crescent (25%)"
        elseif id:find("9709139597") then phase = "New Moon (0%)"
        elseif id:find("9709150401") then phase = "Waning Gibbous"
        else phase = tostring(Lighting.TimeOfDay):sub(1, 5) end
    end)
    return phase
end

local function detectSpawnedFruit()
    local found = nil
    pcall(function()
        for _, ch in ipairs(workspace:GetChildren()) do
            if ch:IsA("Tool") and string.find(string.lower(ch.Name), "fruit", 1, true) then
                found = ch.Name
                break
            elseif ch:IsA("Model") and (ch.Name == "Fruit " or string.find(string.lower(ch.Name), "fruit", 1, true)) then
                if ch:FindFirstChild("Handle") then
                    found = ch.Name
                    break
                end
            end
        end
    end)
    return found
end

local function formatShortNum(n)
    n = tonumber(n) or 0
    if n >= 1e9 then return string.format("%.2fB", n / 1e9) end
    if n >= 1e6 then return string.format("%.2fM", n / 1e6) end
    if n >= 1e3 then return string.format("%.1fK", n / 1e3) end
    return tostring(math.floor(n))
end

-- ==============================================================================
-- 5. COMPATIBILITY STUBS & NOTIFICATION DISPATCHER
-- ==============================================================================
local _activeWindow = nil

function PolarUI:RegisterThemedObject() end
function PolarUI:RegisterTranslatable() end
function PolarUI:RegisterSearchItem() end
function PolarUI:SetLanguage() end
function PolarUI:SetTheme() end

function PolarUI:SetScale(scaleVal)
    local win = _activeWindow
    if not win or not win.UIScale then return end
    local num = tonumber(scaleVal)
    if not num then return end
    -- Legacy calls pass ~650 (reference width); map cleanly near 1.0
    if num > 10 then
        win.UIScale.Scale = math.clamp(num / 650, 0.75, 1.35)
    else
        win.UIScale.Scale = math.clamp(num, 0.65, 1.5)
    end
end

function PolarUI:Notify(cfg)
    ensurePrivileges()
    local title, desc, dur, yesText, noText, onAccept, onDecline
    if type(cfg) == "table" then
        title = tostring(cfg.Title or cfg.Name or "Polar Hub")
        desc = tostring(cfg.Content or cfg.Description or cfg.Text or "")
        dur = tonumber(cfg.Duration) or 4
        yesText = cfg.AcceptText
        noText = cfg.DeclineText
        onAccept = cfg.OnAccept
        onDecline = cfg.OnDecline
    else
        title = "Polar Hub"
        desc = tostring(cfg or "")
        dur = 4
    end
    if dur < 1 then dur = 3 end

    if _activeWindow and type(_activeWindow._PushNotification) == "function" then
        return _activeWindow._PushNotification(title, desc, yesText, noText, dur, onAccept, onDecline)
    end

    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {
            Title = title,
            Text = desc,
            Duration = dur,
        })
    end)
end

-- ==============================================================================
-- 6. WINDOW BUILDER (PolarUI:MakeWindow)
-- ==============================================================================
function PolarUI:MakeWindow(config)
    ensurePrivileges()
    config = type(config) == "table" and config or {}
    purgePreviousUIs()

    local mySession = (getgenv and tonumber(getgenv()._PolarUIv4SessionId) or 0) + 1
    if getgenv then getgenv()._PolarUIv4SessionId = mySession end

    local targetParent = getGuiParent()
    local logoAsset = resolvePolarLogo(Tokens.Brand.LogoFile)
    local connections = {}
    local searchRegistry = {}
    local favoriteTabs = {}
    local alive = true

    local function isAlive()
        return alive and (not getgenv or getgenv()._PolarUIv4SessionId == mySession)
    end

    local mainScreen = make("ScreenGui", {
        Name = "PolarUI_V4",
        Enabled = true,
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = tonumber(config.DisplayOrder) or 60,
        IgnoreGuiInset = true,
    }, targetParent)

    local topbarScreen = make("ScreenGui", {
        Name = "PolarUI_V4_Topbar",
        Enabled = true,
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = (tonumber(config.DisplayOrder) or 60) + 1,
        IgnoreGuiInset = true,
    }, targetParent)

    -- --------------------------------------------------------------------------
    -- A. MAIN_UI SHELL
    -- --------------------------------------------------------------------------
    local mainUI = make("CanvasGroup", {
        Name = "MAIN_UI",
        Visible = true,
        ZIndex = 999,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(0.46783, 15, 0.64849, 15),
        BackgroundColor3 = Tokens.Palette.BgMain,
        BorderSizePixel = 0,
        ClipsDescendants = true,
    }, mainScreen)
    make("UICorner", { CornerRadius = UDim.new(0.075, 0) }, mainUI)
    make("UIAspectRatioConstraint", {
        AspectRatio = 1.50464,
        AspectType = Enum.AspectType.FitWithinMaxSize,
        DominantAxis = Enum.DominantAxis.Width,
    }, mainUI)
    local mainScale = make("UIScale", { Scale = 1 }, mainUI)

    local bgGrad = make("Frame", {
        Name = "GRADIENT",
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundColor3 = Color3.fromRGB(255, 255, 255),
        BorderSizePixel = 0,
        ZIndex = 0,
    }, mainUI)
    make("UIGradient", {
        Color = Tokens.Gradients.MainBackdrop,
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.9),
            NumberSequenceKeypoint.new(1, 0.9),
        }),
        Rotation = -90,
    }, bgGrad)
    make("ImageLabel", {
        Name = "BACKGROUND_PATTERN",
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        Image = Tokens.Assets.TopoPattern,
        ImageTransparency = 0.6,
        ScaleType = Enum.ScaleType.Tile,
        TileSize = UDim2.new(0, 250, 0, 250),
        ZIndex = 0,
    }, bgGrad)

    local transition = make("Frame", {
        Name = "Transition",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0),
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundColor3 = Tokens.Palette.BgMain,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        ZIndex = 99,
    }, mainUI)

    -- TOP_BAR
    local topBar = make("Frame", {
        Name = "TOP_BAR",
        Position = UDim2.new(0, 0, -0.003, 0),
        Size = UDim2.new(1, 0, 0.17, 0),
        BackgroundTransparency = 1,
        ZIndex = 4,
    }, mainUI)
    make("ImageLabel", {
        Name = "BACKGROUND_PATTERN",
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        Image = Tokens.Assets.TopoPattern,
        ImageTransparency = 0.6,
        ScaleType = Enum.ScaleType.Tile,
        TileSize = UDim2.new(0, 250, 0, 250),
        ZIndex = 0,
    }, topBar)
    buildPolarWordmark(topBar, UDim2.new(0.055, 0, 0.52, 0), UDim2.new(0.185, 0, 0.58, 0), 2, false, Vector2.new(0, 0.5))

    local deco = make("TextLabel", {
        Name = "DECORATION",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.34903, 0, 0.52289, 0),
        Size = UDim2.new(0.26, 0, 0.2955, 0),
        BackgroundTransparency = 1,
        RichText = true,
        Text = '>>  <font color="#f8042e">>></font>  >>  <font color="#f8042e">>></font>  >>',
        FontFace = Tokens.Fonts.SemiBold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextScaled = true,
        ZIndex = 1,
    }, topBar)
    addTextLimit(deco, 8, 22)

    local function makeTopTab(name, text, xPos)
        local f = make("TextButton", {
            Name = name,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(xPos, 0, 0.5, 0),
            Size = UDim2.new(0.14747, 0, 0.59807, 0),
            BackgroundTransparency = 1,
            AutoButtonColor = false,
            Text = "",
            ZIndex = 3,
        }, topBar)
        local t = make("TextLabel", {
            Name = "Title",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0.5, 0, 0.5, 0),
            Size = UDim2.new(1, 0, 0.6, 0),
            BackgroundTransparency = 1,
            Text = text,
            FontFace = Tokens.Fonts.SemiBold,
            TextColor3 = Tokens.Palette.TextWhite,
            TextTransparency = 0.5,
            TextScaled = true,
            ZIndex = 2,
        }, f)
        addTextLimit(t, 10, 28)
        return f, t
    end

    local tabHomeBtn, tabHomeLbl       = makeTopTab("TOP_HOME", "Home", 0.55657)
    local tabPagesBtn, tabPagesLbl     = makeTopTab("TOP_PAGES", "Pages", 0.7125)
    local tabCreditsBtn, tabCreditsLbl = makeTopTab("TOP_CREDITS", "Credits", 0.86827)

    makeDraggable(mainUI, connections, topBar)

    -- MAIN_ZONES
    local mainZones = make("Frame", {
        Name = "MAIN_ZONES",
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        ZIndex = 2,
    }, mainUI)

    local homeTab = make("Frame", { Name = "HOME_TAB", Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Visible = true }, mainZones)
    local pagesTab = make("Frame", { Name = "PAGES_TAB", Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Visible = false }, mainZones)
    local creditsTab = make("Frame", { Name = "CREDITS_TAB", Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Visible = false }, mainZones)

    local function switchMainSection(showTab, instant)
        local function apply()
            homeTab.Visible = (showTab == "Home")
            pagesTab.Visible = (showTab == "Pages")
            creditsTab.Visible = (showTab == "Credits")
            TweenService:Create(tabHomeLbl, TweenInfo.new(0.14), {
                TextColor3 = (showTab == "Home") and Tokens.Palette.AccentNeon or Tokens.Palette.TextWhite,
                TextTransparency = (showTab == "Home") and 0 or 0.5,
            }):Play()
            TweenService:Create(tabPagesLbl, TweenInfo.new(0.14), {
                TextColor3 = (showTab == "Pages") and Tokens.Palette.AccentNeon or Tokens.Palette.TextWhite,
                TextTransparency = (showTab == "Pages") and 0 or 0.5,
            }):Play()
            TweenService:Create(tabCreditsLbl, TweenInfo.new(0.14), {
                TextColor3 = (showTab == "Credits") and Tokens.Palette.AccentNeon or Tokens.Palette.TextWhite,
                TextTransparency = (showTab == "Credits") and 0 or 0.5,
            }):Play()
        end
        if instant then
            apply()
            return
        end
        TweenService:Create(transition, TweenInfo.new(0.08), { BackgroundTransparency = 0.25 }):Play()
        task.delay(0.07, function()
            apply()
            TweenService:Create(transition, TweenInfo.new(0.14), { BackgroundTransparency = 1 }):Play()
        end)
    end
    tabHomeLbl.TextColor3 = Tokens.Palette.AccentNeon
    tabHomeLbl.TextTransparency = 0

    -- --------------------------------------------------------------------------
    -- B. HOME_TAB
    -- --------------------------------------------------------------------------
    local heroHeader = make("TextLabel", {
        Name = "HEADER",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.22548, 0, 0.28634, 0),
        Size = UDim2.new(0.34082, 0, 0.23327, 0),
        BackgroundTransparency = 1,
        RichText = true,
        Text = Tokens.Brand.HeroRich,
        FontFace = Tokens.Fonts.Heavy,
        TextColor3 = Tokens.Palette.TextWhite,
        TextScaled = true,
        TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, homeTab)
    addTextLimit(heroHeader, 12, 46)

    local heroDesc = make("TextLabel", {
        Name = "TITLE1",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.24783, 0, 0.48535, 0),
        Size = UDim2.new(0.38553, 0, 0.16474, 0),
        BackgroundTransparency = 1,
        RichText = true,
        Text = Tokens.Brand.HeroDesc,
        FontFace = Tokens.Fonts.SemiBold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextTransparency = 0,
        TextScaled = true,
        TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, homeTab)
    addTextLimit(heroDesc, 9, 22)

    local socials = make("Frame", {
        Name = "SOCIALS_BUTTONS",
        Position = UDim2.new(0.05507, 0, 0.57678, 0),
        Size = UDim2.new(0.38553, 0, 0.07861, 0),
        BackgroundTransparency = 1,
    }, homeTab)
    make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0.05, 0) }, socials)

    for idx, asset in ipairs({ Tokens.Assets.SocialDiscord, Tokens.Assets.SocialYouTube, Tokens.Assets.SocialTikTok }) do
        local sb = make("ImageButton", {
            Name = "Social_" .. idx,
            Size = UDim2.new(0.139, 0, 0.909, 0),
            BackgroundTransparency = 1,
            Image = asset,
            ImageColor3 = Tokens.Palette.AccentNeon,
            ScaleType = Enum.ScaleType.Fit,
            LayoutOrder = idx,
        }, socials)
        local g = make("ImageLabel", {
            Name = "Hover",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0.5, 0, 0.5, 0),
            Size = UDim2.new(2.5, 0, 2.5, 0),
            BackgroundTransparency = 1,
            Image = Tokens.Assets.SocialGlow,
            ImageColor3 = Tokens.Palette.AccentNeon,
            ImageTransparency = 1,
            ScaleType = Enum.ScaleType.Fit,
        }, sb)
        attachHoverGlow(sb, g, 0.35)
        sb.MouseButton1Click:Connect(function()
            if type(setclipboard) == "function" then
                pcall(setclipboard, Tokens.Brand.InviteText)
                PolarUI:Notify({ Title = "Polar Hub", Content = "Repo link copiado al portapapeles.", Duration = 2.5 })
            end
        end)
    end

    -- Borderless Floating Hero Artwork
    local banner = make("Frame", {
        Name = "POLAR_BANNER",
        Position = UDim2.new(0.4676, 0, 0.155, 0),
        Size = UDim2.new(0.48314, 0, 0.515, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ClipsDescendants = false,
        ZIndex = 2,
    }, homeTab)

    make("ImageLabel", {
        Name = "AmbientAura",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.52, 0, 0.52, 0),
        Size = UDim2.new(1.05, 0, 1.15, 0),
        BackgroundTransparency = 1,
        Image = Tokens.Assets.SocialGlow,
        ImageColor3 = Tokens.Palette.AccentBright,
        ImageTransparency = 0.78,
        ScaleType = Enum.ScaleType.Fit,
        ZIndex = 1,
    }, banner)

    local bTopTag = make("TextLabel", {
        Name = "TopBadge",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.70, 0, 0.11, 0),
        Size = UDim2.new(0.54, 0, 0.13, 0),
        BackgroundTransparency = 1,
        Text = "#1 BLOX FRUITS HUB",
        FontFace = Tokens.Fonts.BoldItalic,
        TextColor3 = Tokens.Palette.AccentBright,
        TextScaled = true,
        ZIndex = 3,
    }, banner)
    addTextLimit(bTopTag, 9, 18)
    make("UIStroke", { Color = Color3.fromRGB(255, 255, 255), Thickness = 0.8, Transparency = 0.72 }, bTopTag)

    local bYear = make("TextLabel", {
        Name = "YearStamp",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.06, 0, 0.34, 0),
        Size = UDim2.new(0.32, 0, 0.12, 0),
        BackgroundTransparency = 1,
        Rotation = -90,
        Text = "2026",
        FontFace = Tokens.Fonts.GothamHeavy,
        TextColor3 = Color3.fromRGB(26, 16, 18),
        TextScaled = true,
        ZIndex = 3,
    }, banner)
    addTextLimit(bYear, 9, 18)
    make("UIStroke", { Color = Tokens.Palette.TextWhite, Thickness = 1.6, Transparency = 0.08 }, bYear)

    local heroPolarShadow = make("TextLabel", {
        Name = "HeroPolarShadow",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0.11, 2, 0.33, 3),
        Size = UDim2.new(0.53, 0, 0.34, 0),
        BackgroundTransparency = 1,
        Text = "POLAR",
        FontFace = Tokens.Fonts.BoldItalic,
        TextColor3 = Color3.fromRGB(0, 0, 0),
        TextTransparency = 0.4,
        TextScaled = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 2,
    }, banner)
    addTextLimit(heroPolarShadow, 16, 68)

    local heroPolar = make("TextLabel", {
        Name = "HeroPolar",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0.11, 0, 0.33, 0),
        Size = UDim2.new(0.53, 0, 0.34, 0),
        BackgroundTransparency = 1,
        Text = "POLAR",
        FontFace = Tokens.Fonts.BoldItalic,
        TextColor3 = Tokens.Palette.TextWhite,
        TextScaled = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 3,
    }, banner)
    addTextLimit(heroPolar, 16, 68)

    local heroHub = make("TextLabel", {
        Name = "HeroHub",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0.64, 0, 0.33, 0),
        Size = UDim2.new(0.36, 0, 0.34, 0),
        BackgroundTransparency = 1,
        Text = "HUB",
        FontFace = Tokens.Fonts.BoldItalic,
        TextColor3 = Color3.fromRGB(36, 6, 12),
        TextScaled = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 3,
    }, banner)
    addTextLimit(heroHub, 16, 68)
    make("UIStroke", { Color = Tokens.Palette.AccentBright, Thickness = 3, Transparency = 0.02 }, heroHub)

    if logoAsset ~= "" then
        local emblemHolder = make("Frame", {
            Name = "EmblemFloat",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0.28, 0, 0.70, 0),
            Size = UDim2.new(0.46, 0, 0.56, 0),
            BackgroundTransparency = 1,
            Rotation = -8,
            ZIndex = 4,
        }, banner)
        make("UIAspectRatioConstraint", { AspectRatio = 1, AspectType = Enum.AspectType.FitWithinMaxSize }, emblemHolder)
        make("ImageLabel", {
            Name = "EmblemGlow",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0.5, 0, 0.5, 0),
            Size = UDim2.new(1.55, 0, 1.55, 0),
            BackgroundTransparency = 1,
            Image = Tokens.Assets.SocialGlow,
            ImageColor3 = Tokens.Palette.AccentBright,
            ImageTransparency = 0.55,
            ScaleType = Enum.ScaleType.Fit,
            ZIndex = 1,
        }, emblemHolder)
        local bLogo = make("ImageLabel", {
            Name = "EmblemImage",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0.5, 0, 0.5, 0),
            Size = UDim2.new(0.92, 0, 0.92, 0),
            BackgroundTransparency = 1,
            Image = logoAsset,
            ScaleType = Enum.ScaleType.Fit,
            ZIndex = 2,
        }, emblemHolder)
        make("UICorner", { CornerRadius = UDim.new(1, 0) }, bLogo)
        make("UIStroke", { Color = Tokens.Palette.AccentBright, Thickness = 2, Transparency = 0.25 }, bLogo)
    end

    local bUpdate = make("TextLabel", {
        Name = "UpdateWord",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.74, 0, 0.56, 0),
        Size = UDim2.new(0.48, 0, 0.14, 0),
        BackgroundTransparency = 1,
        Text = "UI ENGINE",
        FontFace = Tokens.Fonts.GothamBold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextScaled = true,
        ZIndex = 3,
    }, banner)
    addTextLimit(bUpdate, 10, 24)

    local bVer = make("TextLabel", {
        Name = "VersionWord",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.74, 0, 0.74, 0),
        Size = UDim2.new(0.50, 0, 0.26, 0),
        BackgroundTransparency = 1,
        Text = "V4.0",
        FontFace = Tokens.Fonts.BoldItalic,
        TextColor3 = Color3.fromRGB(40, 8, 14),
        TextScaled = true,
        ZIndex = 3,
    }, banner)
    addTextLimit(bVer, 14, 52)
    make("UIStroke", { Color = Tokens.Palette.AccentBright, Thickness = 2.6, Transparency = 0.04 }, bVer)

    local verTagInit = (getgenv and getgenv().PolarVersion and getgenv().PolarVersion.Tag) or "v1.5.4"
    local bFast = make("TextLabel", {
        Name = "SpeedTag",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.74, 0, 0.92, 0),
        Size = UDim2.new(0.48, 0, 0.13, 0),
        BackgroundTransparency = 1,
        Text = string.upper(tostring(verTagInit)) .. " • U31",
        FontFace = Tokens.Fonts.BoldItalic,
        TextColor3 = Tokens.Palette.TextWhite,
        TextScaled = true,
        ZIndex = 3,
    }, banner)
    addTextLimit(bFast, 9, 20)

    -- HOME_PAGER (Shortcuts + Dynamic Favorites)
    local functionsArea = make("Frame", {
        Name = "Functions",
        Position = UDim2.new(0.001, 0, 0.672, 0),
        Size = UDim2.new(1, 0, 0.285, 0),
        BackgroundTransparency = 1,
    }, homeTab)
    local homePager = make("Frame", {
        Name = "HOME_PAGER",
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        ClipsDescendants = true,
    }, functionsArea)
    local pagesHolder = make("Frame", {
        Name = "PAGES_HOLDER",
        Size = UDim2.new(2, 0, 1, 0),
        BackgroundTransparency = 1,
    }, homePager)
    local pageShortcuts = make("Frame", { Name = "PAGE_SHORTCUTS", Size = UDim2.new(0.5, 0, 1, 0), BackgroundTransparency = 1 }, pagesHolder)
    make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0.02, 0), SortOrder = Enum.SortOrder.LayoutOrder }, pageShortcuts)

    local pageFavorites = make("Frame", { Name = "PAGE_FAVORITES", Position = UDim2.new(0.5, 0, 0, 0), Size = UDim2.new(0.5, 0, 1, 0), BackgroundTransparency = 1 }, pagesHolder)
    make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0.02, 0), SortOrder = Enum.SortOrder.LayoutOrder }, pageFavorites)
    local favEmpty = make("TextLabel", {
        Name = "FavEmpty",
        Size = UDim2.new(0.8, 0, 0.22, 0),
        BackgroundTransparency = 1,
        Text = "Sin favoritos aun — toca ★ en cualquier pagina de Pages.",
        FontFace = Tokens.Fonts.Regular,
        TextColor3 = Tokens.Palette.TextWhite,
        TextTransparency = 0.4,
        TextScaled = true,
    }, pageFavorites)
    addTextLimit(favEmpty, 10, 18)

    local dots = make("Frame", {
        Name = "DOTS",
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, 0),
        Size = UDim2.new(0.14, 0, 0.08, 0),
        BackgroundTransparency = 1,
        ZIndex = 50,
    }, functionsArea)
    make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0.14, 0), SortOrder = Enum.SortOrder.LayoutOrder }, dots)
    local dot1 = make("TextButton", { Name = "DOT_1", Size = UDim2.new(0, 8, 0, 8), BackgroundColor3 = Tokens.Palette.TextWhite, BackgroundTransparency = 0.1, Text = "", LayoutOrder = 1, AutoButtonColor = false }, dots)
    make("UICorner", { CornerRadius = UDim.new(1, 0) }, dot1)
    local dot2 = make("TextButton", { Name = "DOT_2", Size = UDim2.new(0, 8, 0, 8), BackgroundColor3 = Tokens.Palette.TextWhite, BackgroundTransparency = 0.7, Text = "", LayoutOrder = 2, AutoButtonColor = false }, dots)
    make("UICorner", { CornerRadius = UDim.new(1, 0) }, dot2)

    local function setHomePage(idx)
        TweenService:Create(pagesHolder, TweenInfo.new(0.24, Enum.EasingStyle.Quart), {
            Position = UDim2.new(idx == 2 and -1 or 0, 0, 0, 0),
        }):Play()
        TweenService:Create(dot1, TweenInfo.new(0.15), { BackgroundTransparency = idx == 1 and 0.1 or 0.7 }):Play()
        TweenService:Create(dot2, TweenInfo.new(0.15), { BackgroundTransparency = idx == 2 and 0.1 or 0.7 }):Play()
    end
    dot1.MouseButton1Click:Connect(function() setHomePage(1) end)
    dot2.MouseButton1Click:Connect(function() setHomePage(2) end)

    -- --------------------------------------------------------------------------
    -- C. PAGES_TAB (MAIN_PAGES -> CONFIG_PAGES + GLOBAL DEEP_SEARCH)
    -- --------------------------------------------------------------------------
    local mainPagesView = make("Frame", { Name = "MAIN_PAGES", Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Visible = true }, pagesTab)
    local configHost = make("Frame", { Name = "CONFIG_PAGES", Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Visible = false }, pagesTab)

    -- Global Deep Search Overlay
    local deepSearch = make("Frame", {
        Name = "DEEP_SEARCH",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0.34, 0),
        Size = UDim2.new(0.89, 0, 0.60, 0),
        BackgroundColor3 = Tokens.Palette.BgCard,
        BackgroundTransparency = 0.10,
        ClipsDescendants = true,
        Visible = false,
        ZIndex = 20,
    }, pagesTab)
    make("UICorner", { CornerRadius = UDim.new(0.075, 0) }, deepSearch)
    make("UIStroke", { Color = Tokens.Palette.AccentDark, Thickness = 2, Transparency = 0.2 }, deepSearch)

    local dsFilter = make("TextBox", {
        Name = "FilterBox",
        Position = UDim2.new(0.04, 0, 0, 6),
        Size = UDim2.new(0.895, -8, 0, 24),
        BackgroundColor3 = Tokens.Palette.BgDark,
        BackgroundTransparency = 0.2,
        Text = "",
        PlaceholderText = "Filtrar todos los controles de Polar Hub ...",
        PlaceholderColor3 = Tokens.Palette.Placeholder,
        FontFace = Tokens.Fonts.SemiBoldItalic,
        TextColor3 = Tokens.Palette.TextWhite,
        TextSize = 13,
        ClearTextOnFocus = false,
        ZIndex = 23,
    }, deepSearch)
    make("UICorner", { CornerRadius = UDim.new(0, 5) }, dsFilter)

    local dsClose = make("TextButton", {
        Name = "CloseBtn",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(0.96, 0, 0, 6),
        Size = UDim2.new(0, 24, 0, 24),
        BackgroundColor3 = Tokens.Palette.AccentDark,
        BackgroundTransparency = 0.2,
        Text = "X",
        FontFace = Tokens.Fonts.Bold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextSize = 13,
        ZIndex = 23,
    }, deepSearch)
    make("UICorner", { CornerRadius = UDim.new(0, 5) }, dsClose)
    dsClose.MouseButton1Click:Connect(function() deepSearch.Visible = false end)

    local dsScroll = make("ScrollingFrame", {
        Name = "ScrollFrame",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 36),
        Size = UDim2.new(0.92, 0, 1, -42),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 4,
        ScrollBarImageColor3 = Tokens.Palette.AccentNeon,
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        ZIndex = 22,
    }, deepSearch)
    make("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, dsScroll)

    local function runDeepSearch(query)
        deepSearch.Visible = true
        local q = string.lower(tostring(query or ""))
        for _, ch in ipairs(dsScroll:GetChildren()) do
            if ch:IsA("TextButton") then ch:Destroy() end
        end
        local matches = 0
        for _, entry in ipairs(searchRegistry) do
            if entry.Instance and entry.Instance.Parent then
                local hay = string.lower((entry.Name or "") .. " " .. (entry.TabTitle or "") .. " " .. (entry.SectionTitle or ""))
                if q == "" or string.find(hay, q, 1, true) then
                    matches += 1
                    if matches <= 80 then
                        local rb = make("TextButton", {
                            Size = UDim2.new(1, -6, 0, 28),
                            BackgroundColor3 = Color3.fromRGB(28, 16, 20),
                            BackgroundTransparency = 0.2,
                            AutoButtonColor = false,
                            Text = string.format("  [%s / %s]  %s", tostring(entry.TabTitle or "Page"), tostring(entry.Type or "Ctrl"), tostring(entry.Name or "")),
                            FontFace = Tokens.Fonts.SemiBold,
                            TextColor3 = Tokens.Palette.TextWhite,
                            TextSize = 12,
                            TextXAlignment = Enum.TextXAlignment.Left,
                            TextTruncate = Enum.TextTruncate.AtEnd,
                            LayoutOrder = matches,
                            ZIndex = 23,
                        }, dsScroll)
                        make("UICorner", { CornerRadius = UDim.new(0, 6) }, rb)
                        make("UIStroke", { Color = Tokens.Palette.AccentDark, Thickness = 1, Transparency = 0.55 }, rb)
                        rb.MouseEnter:Connect(function()
                            TweenService:Create(rb, TweenInfo.new(0.12), { BackgroundColor3 = Color3.fromRGB(58, 16, 26) }):Play()
                        end)
                        rb.MouseLeave:Connect(function()
                            TweenService:Create(rb, TweenInfo.new(0.12), { BackgroundColor3 = Color3.fromRGB(28, 16, 20) }):Play()
                        end)
                        rb.MouseButton1Click:Connect(function()
                            deepSearch.Visible = false
                            if entry.OnJump then pcall(entry.OnJump) end
                        end)
                    end
                end
            end
        end
        if matches == 0 then
            local empty = make("TextButton", {
                Size = UDim2.new(1, -6, 0, 30),
                BackgroundTransparency = 1,
                Text = "Sin resultados para: " .. tostring(query or ""),
                FontFace = Tokens.Fonts.SemiBoldItalic,
                TextColor3 = Tokens.Palette.TextMuted,
                TextSize = 12,
                ZIndex = 23,
            }, dsScroll)
            empty.AutoButtonColor = false
        end
    end
    dsFilter:GetPropertyChangedSignal("Text"):Connect(function()
        if deepSearch.Visible then runDeepSearch(dsFilter.Text) end
    end)

    -- Shared section container builder
    local function makeSectionBox(parent, isSplit)
        local sec = make("Frame", {
            Name = "Sections",
            Position = UDim2.new(0.05486, 0, 0.337, 0),
            Size = UDim2.new(0.8901, 0, 0.602, 0),
            BackgroundColor3 = Color3.fromRGB(0, 0, 0),
            BackgroundTransparency = 0.75,
            BorderSizePixel = 0,
            ClipsDescendants = true,
            ZIndex = 3,
        }, parent)
        make("UICorner", { CornerRadius = UDim.new(0.075, 0) }, sec)
        local st = make("UIStroke", { Color = Color3.fromRGB(255, 255, 255), Thickness = 2.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual }, sec)
        make("UIGradient", { Color = Tokens.Gradients.SectionFrameStroke, Rotation = 90 }, st)

        if isSplit then
            local divider = make("Frame", {
                Name = "SplitScreen",
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.new(0.5, 0, 0.5, 0),
                Size = UDim2.new(0.004, 0, 0.9, 0),
                BackgroundColor3 = Color3.fromRGB(255, 255, 255),
                BorderSizePixel = 0,
                ZIndex = 2,
            }, sec)
            make("UIGradient", { Color = Tokens.Gradients.SplitDivider, Rotation = 90 }, divider)
        end

        local sc = make("ScrollingFrame", {
            Name = "ScrollingFrame",
            Position = UDim2.new(0.022, 0, 0.045, 0),
            Size = UDim2.new(0.958, 0, 0.94, 0),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ScrollBarThickness = 2,
            ScrollBarImageColor3 = Tokens.Palette.AccentDark,
            ScrollBarImageTransparency = 0.35,
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            CanvasSize = UDim2.new(0, 0, 0, 0),
            ZIndex = 4,
        }, sec)
        return sec, sc
    end

    -- MAIN_PAGES search + grid
    local mainSearchTb, mainGridScroll
    _, mainSearchTb = buildSearchBox(mainPagesView, UDim2.new(0.055, 0, 0.179, 0), UDim2.new(0.8901, 0, 0.1161, 0), function(txt)
        local q = string.lower(txt or "")
        for _, ch in ipairs(mainGridScroll:GetChildren()) do
            if ch:IsA("TextButton") then
                local ttl = ch:FindFirstChild("Title")
                local dsc = ch:FindFirstChild("Desc")
                local match = (q == "")
                    or (ttl and string.find(string.lower(ttl.Text), q, 1, true) ~= nil)
                    or (dsc and string.find(string.lower(dsc.Text), q, 1, true) ~= nil)
                ch.Visible = match
            end
        end
    end, function()
        dsFilter.Text = mainSearchTb.Text
        runDeepSearch(mainSearchTb.Text)
    end)
    _, mainGridScroll = makeSectionBox(mainPagesView, false)
    make("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 14), PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4) }, mainGridScroll)
    make("UIGridLayout", {
        CellPadding = UDim2.new(0.0325, 0, 0, 12),
        CellSize = UDim2.new(0.475, 0, 0, 88),
        FillDirection = Enum.FillDirection.Horizontal,
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, mainGridScroll)

    -- Active Config Page header (SearchBox + Return button + Title Pill)
    local activeConfigTab = nil
    local cfgSearchTb
    _, cfgSearchTb = buildSearchBox(configHost, UDim2.new(0.055, 0, 0.179, 0), UDim2.new(0.78668, 0, 0.1161, 0), function(txt)
        if not activeConfigTab then return end
        local q = string.lower(txt or "")
        for _, col in ipairs({ activeConfigTab.Col1, activeConfigTab.Col2 }) do
            if col then
                for _, secFrame in ipairs(col:GetChildren()) do
                    if secFrame:IsA("Frame") then
                        local inner = secFrame:FindFirstChild("InnerSection")
                        if inner then
                            local anyVisible = false
                            for _, ctrl in ipairs(inner:GetChildren()) do
                                if ctrl:IsA("GuiObject") and ctrl.Name ~= "Subheader" then
                                    local tl = ctrl:FindFirstChild("Title", true)
                                    local hit = (q == "") or string.find(string.lower(ctrl.Name), q, 1, true) ~= nil
                                        or (tl and tl:IsA("TextLabel") and string.find(string.lower(tl.Text), q, 1, true) ~= nil)
                                    ctrl.Visible = hit
                                    if hit then anyVisible = true end
                                end
                            end
                            secFrame.Visible = (q == "") or anyVisible
                        end
                    end
                end
            end
        end
    end, function()
        dsFilter.Text = cfgSearchTb.Text
        runDeepSearch(cfgSearchTb.Text)
    end)

    buildReturnButton(configHost, function()
        deepSearch.Visible = false
        configHost.Visible = false
        mainPagesView.Visible = true
        cfgSearchTb.Text = ""
    end)

    -- --------------------------------------------------------------------------
    -- D. CREDITS_TAB
    -- --------------------------------------------------------------------------
    local credPfpWrap = make("Frame", {
        Name = "Pfp",
        Position = UDim2.new(0.204, 0, 0.215, 0),
        Size = UDim2.new(0.23, 0, 0.26, 0),
        BackgroundColor3 = Tokens.Palette.BgDark,
        ClipsDescendants = true,
    }, creditsTab)
    make("UICorner", { CornerRadius = UDim.new(0.075, 0) }, credPfpWrap)
    make("UIStroke", { Color = Tokens.Palette.AccentStroke, Thickness = 1.5, Transparency = 0.45 }, credPfpWrap)
    if logoAsset ~= "" then
        make("ImageLabel", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0.5, 0, 0.5, 0),
            Size = UDim2.new(0.92, 0, 0.92, 0),
            BackgroundTransparency = 1,
            Image = logoAsset,
            ScaleType = Enum.ScaleType.Fit,
        }, credPfpWrap)
    end

    make("TextLabel", {
        Name = "Invitation",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.622, 0, 0.263, 0),
        Size = UDim2.new(0.376, 0, 0.097, 0),
        BackgroundTransparency = 1,
        RichText = true,
        Text = Tokens.Brand.CreditInvite,
        FontFace = Tokens.Fonts.Bold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextScaled = true,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, creditsTab)

    make("TextLabel", {
        Name = "Mems",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.622, 0, 0.326, 0),
        Size = UDim2.new(0.376, 0, 0.064, 0),
        BackgroundTransparency = 1,
        RichText = true,
        Text = Tokens.Brand.CreditSub,
        FontFace = Tokens.Fonts.BoldItalic,
        TextColor3 = Tokens.Palette.TextWhite,
        TextScaled = true,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, creditsTab)

    local copyBtn = make("TextButton", {
        Name = "Copy Invite",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.612, 0, 0.411, 0),
        Size = UDim2.new(0.356, 0, 0.078, 0),
        BackgroundColor3 = Tokens.Palette.AccentBright,
        AutoButtonColor = false,
        Text = "",
    }, creditsTab)
    make("UICorner", { CornerRadius = UDim.new(0.2, 0) }, copyBtn)
    local copyGlow = make("ImageLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(1.08, 0, 1.45, 0),
        BackgroundTransparency = 1,
        Image = Tokens.Assets.HoverGlow9S,
        ImageColor3 = Tokens.Palette.AccentNeon,
        ImageTransparency = 1,
        ScaleType = Enum.ScaleType.Slice,
        SliceCenter = Rect.new(205, 197, 828, 828),
    }, copyBtn)
    make("TextLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(1, 0, 0.7, 0),
        BackgroundTransparency = 1,
        Text = "COPY REPO LINK",
        FontFace = Tokens.Fonts.Bold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextScaled = true,
    }, copyBtn)
    attachHoverGlow(copyBtn, copyGlow, 0.35)
    copyBtn.MouseButton1Click:Connect(function()
        if type(setclipboard) == "function" then
            pcall(setclipboard, Tokens.Brand.InviteText)
            PolarUI:Notify({ Title = "Polar Hub", Content = "Link de GitHub copiado.", Duration = 2.5 })
        end
    end)

    make("TextLabel", {
        Name = "Credits",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.554, 0, 0.568, 0),
        Size = UDim2.new(0.646, 0, 0.11, 0),
        BackgroundTransparency = 1,
        RichText = true,
        Text = 'BIG <font color="#f8042e">THANKS</font> TO OUR CONTRIBUTORS !',
        FontFace = Tokens.Fonts.Bold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextScaled = true,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, creditsTab)

    local contribScroll = make("ScrollingFrame", {
        Position = UDim2.new(0.203, 0, 0.65, 0),
        Size = UDim2.new(0.646, 0, 0.25, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 0,
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
    }, creditsTab)
    make("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 4) }, contribScroll)
    for _, line in ipairs({
        "Polar - Lead Developer & Architecture",
        "Polar Hub Engine • UI V4 • Blox Fruits Update 31",
    }) do
        make("TextLabel", {
            Size = UDim2.new(1, 0, 0, 22),
            BackgroundTransparency = 1,
            Text = line,
            FontFace = Tokens.Fonts.SemiBoldItalic,
            TextColor3 = Tokens.Palette.TextWhite,
            TextScaled = true,
        }, contribScroll)
    end

    -- --------------------------------------------------------------------------
    -- E. NOTIFICATION_ZONE (V4 TOAST SYSTEM)
    -- --------------------------------------------------------------------------
    local notifZone = make("Frame", {
        Name = "NOTIFICATION_ZONE",
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, -6, 1, -8),
        Size = UDim2.new(0.22, 0, 0.92, 0),
        BackgroundTransparency = 1,
        ClipsDescendants = true,
        ZIndex = 1010,
    }, mainScreen)
    make("UIListLayout", {
        FillDirection = Enum.FillDirection.Vertical,
        HorizontalAlignment = Enum.HorizontalAlignment.Right,
        VerticalAlignment = Enum.VerticalAlignment.Bottom,
        Padding = UDim.new(0, 6),
    }, notifZone)

    local function pushNotification(titleText, subtitleText, yesText, noText, duration, onAccept, onDecline)
        if not mainScreen or not mainScreen.Parent then return nil end
        local hasBtns = (yesText ~= nil or noText ~= nil)
        local wrap = make("Frame", {
            Size = UDim2.new(0, 250, 0, hasBtns and 96 or 72),
            BackgroundTransparency = 1,
        }, notifZone)
        local card = make("CanvasGroup", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0.5, 0, 0.5, 0),
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundColor3 = Tokens.Palette.BgMain,
            BackgroundTransparency = 0.12,
            BorderSizePixel = 0,
            ClipsDescendants = true,
            GroupTransparency = 1,
        }, wrap)
        make("UICorner", { CornerRadius = UDim.new(0, 10) }, card)
        make("UIStroke", { Color = Tokens.Palette.AccentDark, Thickness = 1.2, Transparency = 0.35 }, card)
        make("ImageLabel", {
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundTransparency = 1,
            Image = Tokens.Assets.TopoPattern,
            ImageTransparency = 0.65,
            ScaleType = Enum.ScaleType.Tile,
            TileSize = UDim2.new(0, 220, 0, 220),
            ZIndex = 0,
        }, card)
        local fade = make("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = Color3.fromRGB(255, 255, 255), BorderSizePixel = 0, ZIndex = 0 }, card)
        make("UIGradient", {
            Color = ColorSequence.new(Tokens.Palette.AccentBright),
            Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.85) }),
            Rotation = -3,
        }, fade)

        if logoAsset ~= "" then
            local ni = make("ImageLabel", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.new(0, 26, 0, hasBtns and 28 or 33),
                Size = UDim2.new(0, 36, 0, 36),
                BackgroundTransparency = 1,
                Image = logoAsset,
                ScaleType = Enum.ScaleType.Fit,
                ZIndex = 2,
            }, card)
            make("UICorner", { CornerRadius = UDim.new(0.25, 0) }, ni)
        end

        local textX = (logoAsset ~= "") and 52 or 12
        make("TextLabel", {
            Position = UDim2.new(0, textX, 0, 8),
            Size = UDim2.new(1, -(textX + 10), 0, 18),
            BackgroundTransparency = 1,
            RichText = true,
            Text = tostring(titleText or "Polar Hub"),
            FontFace = Tokens.Fonts.Bold,
            TextColor3 = Tokens.Palette.TextWhite,
            TextSize = 13,
            TextTruncate = Enum.TextTruncate.AtEnd,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 2,
        }, card)

        make("TextLabel", {
            Position = UDim2.new(0, textX, 0, 26),
            Size = UDim2.new(1, -(textX + 10), 0, hasBtns and 28 or 34),
            BackgroundTransparency = 1,
            RichText = true,
            Text = tostring(subtitleText or ""),
            FontFace = Tokens.Fonts.SemiBold,
            TextColor3 = Tokens.Palette.TextLight,
            TextTransparency = 0.15,
            TextSize = 11,
            TextWrapped = true,
            TextTruncate = Enum.TextTruncate.AtEnd,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextYAlignment = Enum.TextYAlignment.Top,
            ZIndex = 2,
        }, card)

        local cdBg = make("Frame", {
            AnchorPoint = Vector2.new(0, 1),
            Position = UDim2.new(0, 0, 1, 0),
            Size = UDim2.new(1, 0, 0, 4),
            BackgroundColor3 = Color3.fromRGB(0, 0, 0),
            BackgroundTransparency = 0.75,
            BorderSizePixel = 0,
            ZIndex = 2,
        }, card)
        local cdFill = make("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = Tokens.Palette.AccentBright, BorderSizePixel = 0 }, cdBg)

        local closed = false
        local function dismiss()
            if closed then return end
            closed = true
            local tw = TweenService:Create(card, TweenInfo.new(0.18), { GroupTransparency = 1 })
            tw:Play()
            tw.Completed:Connect(function()
                if wrap and wrap.Parent then wrap:Destroy() end
            end)
        end

        if yesText then
            local yb = make("TextButton", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.new(0.27, 0, 0.74, 0),
                Size = UDim2.new(0.42, 0, 0, 22),
                BackgroundColor3 = Tokens.Palette.AccentBright,
                AutoButtonColor = false,
                Text = tostring(yesText),
                FontFace = Tokens.Fonts.Bold,
                TextColor3 = Tokens.Palette.TextWhite,
                TextSize = 12,
                ZIndex = 3,
            }, card)
            make("UICorner", { CornerRadius = UDim.new(0, 6) }, yb)
            yb.MouseButton1Click:Connect(function()
                dismiss()
                if onAccept then pcall(onAccept) end
            end)
        end
        if noText then
            local nb = make("TextButton", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.new(0.73, 0, 0.74, 0),
                Size = UDim2.new(0.42, 0, 0, 22),
                BackgroundTransparency = 1,
                AutoButtonColor = false,
                Text = tostring(noText),
                FontFace = Tokens.Fonts.SemiBold,
                TextColor3 = Tokens.Palette.AccentBright,
                TextSize = 12,
                ZIndex = 3,
            }, card)
            make("UICorner", { CornerRadius = UDim.new(0, 6) }, nb)
            make("UIStroke", { Color = Tokens.Palette.AccentStroke, Thickness = 1.5, Transparency = 0.25, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, nb)
            nb.MouseButton1Click:Connect(function()
                dismiss()
                if onDecline then pcall(onDecline) end
            end)
        end

        TweenService:Create(card, TweenInfo.new(0.18), { GroupTransparency = 0 }):Play()
        local dur = math.max(1.5, tonumber(duration) or 4)
        TweenService:Create(cdFill, TweenInfo.new(dur, Enum.EasingStyle.Linear), { Size = UDim2.new(0, 0, 1, 0) }):Play()
        task.delay(dur, dismiss)
        return { Dismiss = dismiss, Instance = wrap }
    end

    -- --------------------------------------------------------------------------
    -- F. FLOATING ORBS (TOGGLE_APPEARANCE + REAL STOP TWEEN)
    -- --------------------------------------------------------------------------
    local function buildFloatingOrb(name, pos, textLabel, useLogo, onClick)
        local orb = make("CanvasGroup", {
            Name = name,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = pos,
            Size = UDim2.new(0.037, 40, 0.075, 40),
            BackgroundTransparency = 1,
            ZIndex = 1001,
        }, mainScreen)
        make("UIAspectRatioConstraint", { AspectRatio = 1, AspectType = Enum.AspectType.FitWithinMaxSize, DominantAxis = Enum.DominantAxis.Width }, orb)

        local ring = make("ImageLabel", {
            Name = "Background_Gradient",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0.5, 0, 0.5, 0),
            Size = UDim2.new(0.97557, 0, 0.92911, 0),
            BackgroundTransparency = 1,
            Image = Tokens.Assets.CircleMask,
            ScaleType = Enum.ScaleType.Stretch,
            ZIndex = 1,
        }, orb)
        local ringGrad = make("UIGradient", { Color = Tokens.Gradients.OrbRing, Rotation = 0 }, ring)

        make("ImageLabel", {
            Name = "Background",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0.5, 0, 0.5, 0),
            Size = UDim2.new(0.91053, 0, 0.85479, 0),
            BackgroundTransparency = 1,
            Image = Tokens.Assets.CircleMask,
            ImageColor3 = Tokens.Palette.BgMain,
            ScaleType = Enum.ScaleType.Stretch,
            ZIndex = 2,
        }, orb)

        if useLogo and logoAsset ~= "" then
            local img = make("ImageLabel", {
                Name = "Logo",
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.new(0.5, 0, 0.48, 0),
                Size = UDim2.new(0.69684, 0, 0.69684, 0),
                BackgroundTransparency = 1,
                Image = logoAsset,
                ScaleType = Enum.ScaleType.Fit,
                ZIndex = 3,
            }, orb)
            make("UICorner", { CornerRadius = UDim.new(1, 0) }, img)
        else
            local lbl = make("TextLabel", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.new(0.5, 0, 0.5, 0),
                Size = UDim2.new(0.76, 0, 0.55, 0),
                BackgroundTransparency = 1,
                Text = textLabel or "POLAR",
                FontFace = Tokens.Fonts.GothamHeavy,
                TextColor3 = Tokens.Palette.TextWhite,
                TextScaled = true,
                TextWrapped = true,
                ZIndex = 3,
            }, orb)
            addTextLimit(lbl, 8, 14)
        end

        local clickBtn = make("TextButton", {
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundTransparency = 1,
            Text = "",
            ZIndex = 4,
        }, orb)

        -- Drag-safe click detection (only fires click if mouse moved < 6px)
        local downPos = nil
        table.insert(connections, clickBtn.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                downPos = input.Position
            end
        end))
        makeDraggable(orb, connections, clickBtn)
        clickBtn.MouseButton1Click:Connect(function()
            if downPos then
                local cur = UserInputService:GetMouseLocation()
                if (Vector2.new(cur.X, cur.Y) - Vector2.new(downPos.X, downPos.Y)).Magnitude > 14 then
                    return
                end
            end
            if onClick then pcall(onClick) end
        end)

        return orb, ringGrad
    end

    local toggleOrb, ringGrad1 = buildFloatingOrb("TOGGLE_APPEARANCE", UDim2.new(0.188, 0, 0.30, 0), "POLAR", true, function()
        mainUI.Visible = not mainUI.Visible
    end)
    local stopOrb, ringGrad2 = buildFloatingOrb("StopTweenButton", UDim2.new(0.13, 0, 0.25, 0), "STOP\nTWEEN", false, function()
        executeRealStopTween()
        pushNotification("Stop Tween", "Tween / movimiento activo detenido.", nil, nil, 2.5)
    end)

    table.insert(connections, RunService.RenderStepped:Connect(function(dt)
        local r = (ringGrad1.Rotation + dt * 65) % 360
        ringGrad1.Rotation = r
        ringGrad2.Rotation = -r
    end))

    -- Hotkey RightControl toggles UI visibility cleanly
    table.insert(connections, UserInputService.InputBegan:Connect(function(input, gp)
        if gp then return end
        if input.KeyCode == Enum.KeyCode.RightControl then
            mainUI.Visible = not mainUI.Visible
        end
    end))

    -- --------------------------------------------------------------------------
    -- G. POLAR_FARM_DETAILS MODAL (LIVE ACTIVE FEATURES + QUICK CONTROLS)
    -- --------------------------------------------------------------------------
    local farmModal = make("CanvasGroup", {
        Name = "POLAR_FARM_DETAILS",
        Visible = false,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(0, 520, 0, 410),
        BackgroundColor3 = Color3.fromRGB(0, 0, 0),
        BackgroundTransparency = 0.14,
        ClipsDescendants = true,
        ZIndex = 1005,
    }, mainScreen)
    make("UICorner", { CornerRadius = UDim.new(0, 10) }, farmModal)
    make("UIStroke", { Color = Tokens.Palette.AccentBright, Thickness = 1.2, Transparency = 0.30 }, farmModal)

    local fmTop = make("Frame", { Size = UDim2.new(1, 0, 0, 32), BackgroundColor3 = Tokens.Palette.AccentBright, BorderSizePixel = 0, ZIndex = 1006 }, farmModal)
    make("ImageLabel", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Image = Tokens.Assets.TopoPattern, ImageTransparency = 0.6, ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.new(0, 250, 0, 250), ZIndex = 1006 }, fmTop)
    make("TextLabel", {
        Position = UDim2.new(0, 12, 0, 0),
        Size = UDim2.new(1, -60, 1, 0),
        BackgroundTransparency = 1,
        RichText = true,
        Text = 'POLAR <font color="#181818">FARM DETAILS</font>',
        FontFace = Tokens.Fonts.Bold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextSize = 16,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 1007,
    }, fmTop)
    local fmClose = make("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -8, 0.5, 0),
        Size = UDim2.new(0, 24, 0, 24),
        BackgroundColor3 = Tokens.Palette.BgCard,
        BackgroundTransparency = 0.25,
        Text = "X",
        FontFace = Tokens.Fonts.Bold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextSize = 14,
        ZIndex = 1007,
    }, fmTop)
    make("UICorner", { CornerRadius = UDim.new(0, 4) }, fmClose)
    fmClose.MouseButton1Click:Connect(function() farmModal.Visible = false end)
    makeDraggable(farmModal, connections, fmTop)

    make("TextLabel", {
        Position = UDim2.new(0, 12, 0, 36),
        Size = UDim2.new(1, -24, 0, 18),
        BackgroundTransparency = 1,
        RichText = true,
        Text = '<font color="#39d353">RUNNING</font>  |  <font color="#e3b341">MODULES</font>  |  <font color="#f8042e">CONTROLS</font>   (estado en vivo)',
        FontFace = Tokens.Fonts.SemiBold,
        TextColor3 = Color3.fromRGB(200, 200, 200),
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 1006,
    }, farmModal)

    local fmBody = make("ScrollingFrame", {
        Position = UDim2.new(0, 10, 0, 58),
        Size = UDim2.new(1, -20, 1, -108),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        ScrollBarThickness = 4,
        ScrollBarImageColor3 = Tokens.Palette.AccentBright,
        ZIndex = 1006,
    }, farmModal)
    make("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, fmBody)

    -- Action Footer inside Farm Details
    local fmFooter = make("Frame", {
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, 10, 1, -8),
        Size = UDim2.new(1, -20, 0, 32),
        BackgroundTransparency = 1,
        ZIndex = 1006,
    }, farmModal)
    local function makeModalBtn(text, xPos, wScale, bgColor, onClick)
        local b = make("TextButton", {
            Position = UDim2.new(xPos, 0, 0, 0),
            Size = UDim2.new(wScale, -4, 1, 0),
            BackgroundColor3 = bgColor,
            BackgroundTransparency = 0.15,
            AutoButtonColor = false,
            Text = text,
            FontFace = Tokens.Fonts.Bold,
            TextColor3 = Tokens.Palette.TextWhite,
            TextSize = 12,
            ZIndex = 1007,
        }, fmFooter)
        make("UICorner", { CornerRadius = UDim.new(0, 6) }, b)
        b.MouseButton1Click:Connect(function() pcall(onClick) end)
        return b
    end
    makeModalBtn("Detener Todo (Emergency Stop)", 0, 0.52, Tokens.Palette.AccentBright, function()
        local P = getPolarGlobal()
        if P.Info and type(P.Info.StopAllActive) == "function" then
            P.Info.StopAllActive()
        else
            executeRealStopTween()
        end
        pushNotification("Polar Hub", "Todas las funciones detenidas.", nil, nil, 3)
    end)
    makeModalBtn("Purgar Fisica", 0.52, 0.24, Color3.fromRGB(48, 22, 28), function()
        local P = getPolarGlobal()
        if P.Diagnostics and type(P.Diagnostics.PurgeLeaks) == "function" then
            P.Diagnostics:PurgeLeaks()
        else
            executeRealStopTween()
        end
    end)
    makeModalBtn("Stop Tween", 0.76, 0.24, Color3.fromRGB(48, 22, 28), function()
        executeRealStopTween()
        pushNotification("Stop Tween", "Tween detenido.", nil, nil, 2)
    end)

    local function refreshFarmDetails()
        if not farmModal.Visible then return end
        for _, ch in ipairs(fmBody:GetChildren()) do
            if ch:IsA("GuiObject") then ch:Destroy() end
        end
        local P = getPolarGlobal()
        local active = (P.Info and type(P.Info.CollectActiveFeatures) == "function") and P.Info.CollectActiveFeatures() or nil
        local order = 0
        if active and active.flat and #active.flat > 0 then
            for _, label in ipairs(active.flat) do
                order += 1
                local row = make("Frame", {
                    Size = UDim2.new(1, -4, 0, 26),
                    BackgroundColor3 = Color3.fromRGB(22, 22, 22),
                    BackgroundTransparency = 0.25,
                    LayoutOrder = order,
                    ZIndex = 1007,
                }, fmBody)
                make("UICorner", { CornerRadius = UDim.new(0, 6) }, row)
                make("UIStroke", { Color = Tokens.Palette.StatusGreen, Thickness = 1, Transparency = 0.6 }, row)
                make("TextLabel", {
                    Position = UDim2.new(0, 8, 0, 0),
                    Size = UDim2.new(0, 72, 1, 0),
                    BackgroundTransparency = 1,
                    Text = "RUNNING",
                    FontFace = Tokens.Fonts.Bold,
                    TextColor3 = Tokens.Palette.StatusGreen,
                    TextSize = 11,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    ZIndex = 1008,
                }, row)
                make("TextLabel", {
                    Position = UDim2.new(0, 80, 0, 0),
                    Size = UDim2.new(1, -88, 1, 0),
                    BackgroundTransparency = 1,
                    Text = tostring(label),
                    FontFace = Tokens.Fonts.SemiBold,
                    TextColor3 = Tokens.Palette.TextWhite,
                    TextSize = 12,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                    ZIndex = 1008,
                }, row)
            end
        else
            make("TextLabel", {
                Size = UDim2.new(1, 0, 0, 34),
                BackgroundTransparency = 1,
                Text = "Ninguna funcion automatizada activa en este momento.",
                FontFace = Tokens.Fonts.SemiBold,
                TextColor3 = Tokens.Palette.TextMuted,
                TextSize = 13,
                LayoutOrder = 1,
                ZIndex = 1007,
            }, fmBody)
        end

        if P.Info and type(P.Info.CollectModulesStatus) == "function" then
            local mods = P.Info.CollectModulesStatus()
            order += 1
            make("TextLabel", {
                Size = UDim2.new(1, -4, 0, 22),
                BackgroundTransparency = 1,
                RichText = true,
                Text = string.format('<font color="#e3b341">MODULOS GLOBALES (%d/%d)</font>', mods.loaded or 0, mods.total or 0),
                FontFace = Tokens.Fonts.Bold,
                TextColor3 = Tokens.Palette.TextWhite,
                TextSize = 12,
                TextXAlignment = Enum.TextXAlignment.Left,
                LayoutOrder = order,
                ZIndex = 1007,
            }, fmBody)
            order += 1
            local modBox = make("TextLabel", {
                Size = UDim2.new(1, -4, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                BackgroundColor3 = Color3.fromRGB(18, 18, 18),
                BackgroundTransparency = 0.3,
                Text = tostring(mods.text or ""),
                FontFace = Tokens.Fonts.Regular,
                TextColor3 = Tokens.Palette.TextLight,
                TextSize = 11,
                TextWrapped = true,
                TextXAlignment = Enum.TextXAlignment.Left,
                LayoutOrder = order,
                ZIndex = 1007,
            }, fmBody)
            make("UICorner", { CornerRadius = UDim.new(0, 6) }, modBox)
            make("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, modBox)
        end
    end

    -- --------------------------------------------------------------------------
    -- H. DEBUG_FRAME (REAL POLAR LIVE TELEMETRY OVERLAY)
    -- --------------------------------------------------------------------------
    local debugFrame = make("CanvasGroup", {
        Name = "DEBUG_FRAME",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.13763, 0, 0.60714, 0),
        Size = UDim2.new(0.21278, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundColor3 = Color3.fromRGB(0, 0, 0),
        BackgroundTransparency = 0.25,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        ZIndex = 1000,
    }, mainScreen)
    make("UICorner", { CornerRadius = UDim.new(0, 10) }, debugFrame)
    make("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, HorizontalAlignment = Enum.HorizontalAlignment.Right, Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }, debugFrame)

    local dbgTop = make("Frame", { Name = "TopBar", Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = Tokens.Palette.AccentBright, BorderSizePixel = 0, LayoutOrder = 0, ZIndex = 2 }, debugFrame)
    make("ImageLabel", { Name = "Pattern", Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Image = Tokens.Assets.TopoPattern, ImageTransparency = 0.6, ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.new(0, 250, 0, 250), ZIndex = 1 }, dbgTop)

    local dbgFade = make("Frame", {
        Name = "Fade",
        Position = UDim2.new(0, 0, 1, 0),
        Size = UDim2.new(1, 0, 0, 72),
        BackgroundColor3 = Color3.fromRGB(255, 255, 255),
        BackgroundTransparency = 0,
        BorderSizePixel = 0,
        ZIndex = 1,
    }, dbgTop)
    make("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Tokens.Palette.AccentBright),
            ColorSequenceKeypoint.new(1, Tokens.Palette.AccentBright),
        }),
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.732),
            NumberSequenceKeypoint.new(0.536, 0.907),
            NumberSequenceKeypoint.new(1, 1),
        }),
        Rotation = 90,
    }, dbgFade)

    local dbgTitle = make("TextLabel", {
        Name = "Title",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0.0655, 0, 0.5, 0),
        Size = UDim2.new(0.74, 0, 0.735, 0),
        BackgroundTransparency = 1,
        RichText = true,
        Text = string.format('POLAR <font color="#181818">DEBUG %s</font>', tostring(verTagInit)),
        FontFace = Tokens.Fonts.Bold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextScaled = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 2,
    }, dbgTop)
    addTextLimit(dbgTitle, 10, 17)

    local detBtn = make("TextButton", {
        Name = "DetailsBtn",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -6, 0.5, 0),
        Size = UDim2.new(0, 58, 0, 20),
        BackgroundColor3 = Tokens.Palette.BgCard,
        BackgroundTransparency = 0.25,
        Text = "Details",
        FontFace = Tokens.Fonts.Bold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextSize = 12,
        ZIndex = 3,
    }, dbgTop)
    make("UICorner", { CornerRadius = UDim.new(0, 4) }, detBtn)
    detBtn.MouseButton1Click:Connect(function()
        farmModal.Visible = not farmModal.Visible
        if farmModal.Visible then refreshFarmDetails() end
    end)
    makeDraggable(debugFrame, connections, dbgTop)

    make("Frame", { Name = "AnchorStart", Size = UDim2.new(0.83, 0, 0, 1), BackgroundTransparency = 1, LayoutOrder = 1 }, debugFrame)

    local dbgRows = {}
    local function addDebugRow(key, initText, order)
        local row = make("TextLabel", {
            Name = "Item_" .. key,
            Size = UDim2.new(0.83563, 0, 0, 18),
            BackgroundTransparency = 1,
            Text = initText,
            FontFace = Tokens.Fonts.SemiBold,
            TextColor3 = Tokens.Palette.TextWhite,
            TextScaled = true,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
            LayoutOrder = order,
            ZIndex = 3,
        }, debugFrame)
        addTextLimit(row, 9, 14)
        make("ImageLabel", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(-0.075, 0, 0.5, 0),
            Size = UDim2.new(0.09083, 0, 1, 0),
            BackgroundTransparency = 1,
            Image = Tokens.Assets.TickIcon,
            ImageColor3 = Tokens.Palette.AccentNeon,
            ScaleType = Enum.ScaleType.Fit,
            ZIndex = 3,
        }, row)
        dbgRows[key] = row
        return row
    end

    addDebugRow("Active",  "Active: Idle (0)", 2)
    addDebugRow("Perf",    "Fps: --  Ping: --", 3)
    addDebugRow("Player",  "Lv.-- | $--", 4)
    addDebugRow("Zone",    "Zone: --", 5)
    addDebugRow("Sea",     detectSeaLabel() .. " | Players: --", 6)
    addDebugRow("Time",    "Time Played: 00:00:00", 7)
    addDebugRow("Uptime",  "Server Uptime: 00:00:00", 8)
    addDebugRow("Moon",    "Moon: --", 9)
    addDebugRow("Fruit",   "Fruit Spawned: None", 10)
    make("Frame", { Name = "AnchorEnd", Size = UDim2.new(0.83, 0, 0, 6), BackgroundTransparency = 1, LayoutOrder = 999 }, debugFrame)

    -- Live telemetry updater
    local startClock = os.clock()
    local smoothedFps = 60
    table.insert(connections, RunService.RenderStepped:Connect(function(dt)
        if dt and dt > 0.0005 and dt < 1 then
            smoothedFps = smoothedFps * 0.92 + (1 / dt) * 0.08
        end
    end))

    task.spawn(function()
        local function fmtHMS(sec)
            sec = math.max(0, math.floor(sec))
            local h = math.floor(sec / 3600)
            local m = math.floor((sec % 3600) / 60)
            local s = sec % 60
            return string.format("%02d:%02d:%02d", h, m, s)
        end
        while isAlive() and mainScreen.Parent do
            pcall(function()
                local P = getPolarGlobal()
                local ver = P.Version or (getgenv and getgenv().PolarVersion)
                if ver and ver.Tag then
                    dbgTitle.Text = string.format('POLAR <font color="#181818">DEBUG %s</font>', tostring(ver.Tag))
                    bFast.Text = string.upper(tostring(ver.Tag)) .. " • U31"
                end

                local activeStr = "Active: Idle (0)"
                if P.Info and type(P.Info.CollectActiveFeatures) == "function" then
                    local act = P.Info.CollectActiveFeatures()
                    if act and act.total and act.total > 0 then
                        local first = act.flat[1] or ""
                        activeStr = (act.total == 1)
                            and ("Active: " .. tostring(first))
                            or string.format("Active (%d): %s...", act.total, tostring(first))
                    end
                end
                dbgRows.Active.Text = activeStr

                local pingMs = 0
                pcall(function()
                    pingMs = math.floor(StatsService.Network.ServerStatsItem["Data Ping"]:GetValue() + 0.5)
                end)
                dbgRows.Perf.Text = string.format("Fps: %d  Ping: %dms", math.floor(smoothedFps + 0.5), pingMs)

                local d = LocalPlayer:FindFirstChild("Data")
                local lvl = d and d:FindFirstChild("Level") and d.Level.Value or 0
                local beli = d and d:FindFirstChild("Beli") and d.Beli.Value or 0
                local frags = d and d:FindFirstChild("Fragments") and d.Fragments.Value or 0
                dbgRows.Player.Text = string.format("Lv.%s | $%s | F:%s", tostring(lvl), formatShortNum(beli), formatShortNum(frags))

                local zone = "?"
                local char = LocalPlayer.Character
                local hrp = char and char:FindFirstChild("HumanoidRootPart")
                if hrp and P.World and type(P.World.GetNearestIslandName) == "function" then
                    local okZ, zn = pcall(P.World.GetNearestIslandName, P.World, hrp.Position)
                    if okZ and type(zn) == "string" and zn ~= "" then zone = zn end
                end
                dbgRows.Zone.Text = "Zone: " .. zone
                dbgRows.Sea.Text = string.format("%s | Players: %d", detectSeaLabel(), #Players:GetPlayers())
                dbgRows.Time.Text = "Time Played: " .. fmtHMS(os.clock() - startClock)
                dbgRows.Uptime.Text = "Server Uptime: " .. fmtHMS(workspace.DistributedGameTime)
                dbgRows.Moon.Text = "Moon: " .. detectMoonPhase()

                local fr = detectSpawnedFruit()
                dbgRows.Fruit.Text = fr and ("Fruit Spawned: " .. tostring(fr)) or "Fruit Spawned: None"

                if farmModal.Visible then
                    refreshFarmDetails()
                end
            end)
            task.wait(1)
        end
    end)

    -- --------------------------------------------------------------------------
    -- I. TopbarUIContainer (COLLAPSIBLE QUICK DOCK)
    -- --------------------------------------------------------------------------
    local dockContainer = make("Frame", {
        Name = "Container",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 5),
        Size = UDim2.new(0, 0, 0, 60),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundTransparency = 1,
    }, topbarScreen)
    make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Top, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, dockContainer)
    make("UIPadding", { PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 5) }, dockContainer)

    local dockItems = {}
    local dockCollapsed = false
    local function addDockButton(order, labelText, captionText, iconAsset, onClick)
        local wrap = make("Frame", {
            Name = "TopbarButton",
            Size = UDim2.new(0, 48, 0, 48),
            BackgroundColor3 = Tokens.Palette.BgDock,
            BackgroundTransparency = 0.08,
            BorderSizePixel = 0,
            LayoutOrder = order,
        }, dockContainer)
        make("UICorner", { CornerRadius = UDim.new(0, 12) }, wrap)
        make("UIStroke", { Color = Tokens.Palette.BorderSoft, Thickness = 1, Transparency = 0.45 }, wrap)

        local b = make("TextButton", {
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundTransparency = 1,
            Text = "",
            ZIndex = 2,
        }, wrap)
        make("ImageLabel", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0.5, 0, 0.5, 0),
            Size = UDim2.new(0, 26, 0, 26),
            BackgroundTransparency = 1,
            Image = iconAsset,
            ImageColor3 = Tokens.Palette.TextWhite,
            ScaleType = Enum.ScaleType.Fit,
            ZIndex = 2,
        }, b)

        local cap = make("Frame", {
            Name = "Caption",
            Visible = false,
            AnchorPoint = Vector2.new(0.5, 0),
            Position = UDim2.new(0.5, 0, 1, 8),
            Size = UDim2.new(0, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.XY,
            BackgroundColor3 = Tokens.Palette.BgTooltip,
            ZIndex = 100,
        }, wrap)
        make("UICorner", { CornerRadius = UDim.new(0, 8) }, cap)
        make("UIStroke", { Color = Tokens.Palette.BorderSoft, Thickness = 1, Transparency = 0.45 }, cap)
        make("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6), PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 9) }, cap)
        make("TextLabel", {
            Size = UDim2.new(0, 155, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundTransparency = 1,
            Text = labelText .. " - " .. captionText,
            FontFace = Tokens.Fonts.GothamRegular,
            TextColor3 = Tokens.Palette.TextLight,
            TextSize = 11,
            TextWrapped = true,
        }, cap)

        b.MouseEnter:Connect(function()
            cap.Visible = true
            TweenService:Create(wrap, TweenInfo.new(0.12), { BackgroundColor3 = Color3.fromRGB(52, 52, 52) }):Play()
        end)
        b.MouseLeave:Connect(function()
            cap.Visible = false
            TweenService:Create(wrap, TweenInfo.new(0.12), { BackgroundColor3 = Tokens.Palette.BgDock }):Play()
        end)
        b.MouseButton1Click:Connect(function()
            if onClick then pcall(onClick) end
        end)
        table.insert(dockItems, wrap)
        return wrap
    end

    addDockButton(1, "Home", "Abrir pantalla Home", Tokens.Assets.IconConfig, function() mainUI.Visible = true; switchMainSection("Home") end)
    addDockButton(2, "Pages", "Ver categorias Polar Hub", Tokens.Assets.IconFarm, function()
        mainUI.Visible = true
        switchMainSection("Pages")
        configHost.Visible = false
        mainPagesView.Visible = true
        deepSearch.Visible = false
    end)
    addDockButton(3, "Search", "Deep Search global", Tokens.Assets.SearchIconW, function()
        mainUI.Visible = true
        switchMainSection("Pages", true)
        runDeepSearch("")
    end)
    addDockButton(4, "Details", "Monitor de funciones activas", Tokens.Assets.IconMisc, function()
        farmModal.Visible = not farmModal.Visible
        if farmModal.Visible then refreshFarmDetails() end
    end)
    addDockButton(5, "Debug", "Mostrar/ocultar panel Debug", Tokens.Assets.IconSetting, function()
        debugFrame.Visible = not debugFrame.Visible
    end)

    local collapseBtn = make("TextButton", {
        Name = "CollapseButton",
        Size = UDim2.new(0, 28, 0, 48),
        BackgroundTransparency = 1,
        Text = "<",
        FontFace = Tokens.Fonts.GothamBold,
        TextColor3 = Color3.fromRGB(200, 200, 200),
        TextSize = 20,
        LayoutOrder = 99,
    }, dockContainer)
    collapseBtn.MouseButton1Click:Connect(function()
        dockCollapsed = not dockCollapsed
        collapseBtn.Text = dockCollapsed and ">" or "<"
        for _, item in ipairs(dockItems) do
            item.Visible = not dockCollapsed
        end
    end)

    -- --------------------------------------------------------------------------
    -- J. WINDOW OBJECT + NAVIGATION + FAVORITES
    -- --------------------------------------------------------------------------
    local function destroyWindow()
        alive = false
        for _, conn in ipairs(connections) do
            pcall(function() conn:Disconnect() end)
        end
        table.clear(connections)
        if mainScreen and mainScreen.Parent then mainScreen:Destroy() end
        if topbarScreen and topbarScreen.Parent then topbarScreen:Destroy() end
        if _activeWindow and _activeWindow.ScreenGui == mainScreen then
            _activeWindow = nil
        end
    end

    if getgenv then getgenv()._PolarUIv4Destroy = destroyWindow end

    local WindowObj = setmetatable({
        Name = tostring(config.Name or "POLAR HUB"),
        ScreenGui = mainScreen,
        TopbarGui = topbarScreen,
        MainFrame = mainUI,
        UIScale = mainScale,
        TabFrames = {},
        TabScroll = nil,
        ContentFrame = configHost,
        RegisteredControls = {},
        SearchRegistry = searchRegistry,
        Connections = connections,
        DebugFrame = debugFrame,
        FarmDetails = farmModal,
        ToggleOrb = toggleOrb,
        StopOrb = stopOrb,
        _MainGridScroll = mainGridScroll,
        _ConfigHost = configHost,
        _MainPagesView = mainPagesView,
        _DeepSearch = deepSearch,
        _CfgSearchTb = cfgSearchTb,
        _MakeSectionBox = makeSectionBox,
        _PushNotification = pushNotification,
        _SwitchMainSection = switchMainSection,
        _LogoAsset = logoAsset,
        _PageFavorites = pageFavorites,
        _FavEmpty = favEmpty,
        _FavoriteTabs = favoriteTabs,
        _TabOrderCounter = 0,
        Destroy = destroyWindow,
    }, PolarUI)

    function WindowObj:ToggleVisible(bool)
        if bool == nil then
            mainUI.Visible = not mainUI.Visible
        else
            mainUI.Visible = (bool == true)
        end
    end

    function WindowObj:_OpenTabConfig(tabData)
        if not tabData then return end
        activeConfigTab = tabData
        deepSearch.Visible = false
        cfgSearchTb.Text = ""
        for _, td in pairs(self.TabFrames) do
            if td and td.View then
                td.View.Visible = (td == tabData)
            end
        end
        mainUI.Visible = true
        switchMainSection("Pages", true)
        mainPagesView.Visible = false
        configHost.Visible = true
        if tabData.Scroll then
            tabData.Scroll.CanvasPosition = Vector2.new(0, 0)
        end
    end

    function WindowObj:_RefreshFavorites()
        for _, ch in ipairs(pageFavorites:GetChildren()) do
            if ch:IsA("TextButton") then ch:Destroy() end
        end
        local count = 0
        for _, td in ipairs(favoriteTabs) do
            if count >= 3 then break end
            count += 1
            local fb = make("TextButton", {
                Name = "HOMEPAGE_FAV_" .. tostring(count),
                Size = UDim2.new(0.29057, 0, 0.74331, 0),
                BackgroundColor3 = Tokens.Palette.BgCard,
                BackgroundTransparency = 0.5,
                AutoButtonColor = false,
                Text = "",
                LayoutOrder = count,
            }, pageFavorites)
            make("UICorner", { CornerRadius = UDim.new(0, 10) }, fb)
            local fbGrad = addGradientFrame(fb, UDim.new(0, 10), Tokens.Gradients.HomeCardFill, Tokens.Gradients.HomeCardStroke, 2.5, 45, 45, 1)
            attachCardHover(fb, fbGrad, 0.52)

            local ico = make("ImageLabel", {
                Position = UDim2.new(0.635, 0, 0.14806, 0),
                Size = UDim2.new(0.31579, 0, 0.69611, 0),
                BackgroundTransparency = 1,
                Image = td.IconAsset or Tokens.Assets.IconFarm,
                ScaleType = Enum.ScaleType.Fit,
                ZIndex = 2,
            }, fb)
            make("UIGradient", { Color = Tokens.Gradients.IconRed, Rotation = -144 }, ico)

            local ft = make("TextLabel", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.new(0.33, 0, 0.28707, 0),
                Size = UDim2.new(0.54018, 0, 0.38364, 0),
                BackgroundTransparency = 1,
                Text = td.DisplayTitle or td.Title,
                FontFace = Tokens.Fonts.Bold,
                TextColor3 = Tokens.Palette.TextWhite,
                TextScaled = true,
                TextXAlignment = Enum.TextXAlignment.Left,
                ZIndex = 2,
            }, fb)
            addTextLimit(ft, 10, 28)

            local fd = make("TextLabel", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.new(0.33, 0, 0.64331, 0),
                Size = UDim2.new(0.53074, 0, 0.40174, 0),
                BackgroundTransparency = 1,
                Text = td.DescText or "Acceso rapido favorito",
                FontFace = Tokens.Fonts.Regular,
                TextColor3 = Tokens.Palette.TextWhite,
                TextScaled = true,
                TextWrapped = true,
                TextXAlignment = Enum.TextXAlignment.Left,
                ZIndex = 2,
            }, fb)
            addTextLimit(fd, 8, 14)

            fb.MouseButton1Click:Connect(function()
                WindowObj:_OpenTabConfig(td)
            end)
        end
        favEmpty.Visible = (count == 0)
    end

    -- Top navigation handlers
    tabHomeBtn.MouseButton1Click:Connect(function()
        deepSearch.Visible = false
        switchMainSection("Home")
    end)
    tabPagesBtn.MouseButton1Click:Connect(function()
        deepSearch.Visible = false
        switchMainSection("Pages")
        configHost.Visible = false
        mainPagesView.Visible = true
    end)
    tabCreditsBtn.MouseButton1Click:Connect(function()
        deepSearch.Visible = false
        switchMainSection("Credits")
    end)

    -- 3 Home Shortcut Cards wired dynamically to real Polar Hub tabs
    local function addHomeShortcut(order, titleText, descText, iconAsset, targetCandidates)
        local btn = make("TextButton", {
            Name = "HOMEPAGE_BUTTON",
            Size = UDim2.new(0.29057, 0, 0.74331, 0),
            BackgroundColor3 = Tokens.Palette.BgCard,
            BackgroundTransparency = 0.5,
            AutoButtonColor = false,
            Text = "",
            LayoutOrder = order,
        }, pageShortcuts)
        make("UICorner", { CornerRadius = UDim.new(0, 10) }, btn)
        local hGrad = addGradientFrame(btn, UDim.new(0, 10), Tokens.Gradients.HomeCardFill, Tokens.Gradients.HomeCardStroke, 2.5, 45, 45, 1)
        attachCardHover(btn, hGrad, 0.52)
        local ico = make("ImageLabel", {
            Name = "Logo",
            Position = UDim2.new(0.635, 0, 0.14806, 0),
            Size = UDim2.new(0.31579, 0, 0.69611, 0),
            BackgroundTransparency = 1,
            Image = iconAsset,
            ScaleType = Enum.ScaleType.Fit,
            ZIndex = 2,
        }, btn)
        make("UIGradient", { Color = Tokens.Gradients.IconRed, Rotation = -144 }, ico)
        local tl = make("TextLabel", {
            Name = "Title",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0.33, 0, 0.28707, 0),
            Size = UDim2.new(0.54018, 0, 0.38364, 0),
            BackgroundTransparency = 1,
            Text = titleText,
            FontFace = Tokens.Fonts.Bold,
            TextColor3 = Tokens.Palette.TextWhite,
            TextScaled = true,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 2,
        }, btn)
        addTextLimit(tl, 10, 34)
        local dl = make("TextLabel", {
            Name = "Desc",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0.33, 0, 0.64331, 0),
            Size = UDim2.new(0.53074, 0, 0.40174, 0),
            BackgroundTransparency = 1,
            Text = descText,
            FontFace = Tokens.Fonts.Regular,
            TextColor3 = Tokens.Palette.TextWhite,
            TextScaled = true,
            TextWrapped = true,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 2,
        }, btn)
        addTextLimit(dl, 8, 15)

        btn.MouseButton1Click:Connect(function()
            for _, cand in ipairs(targetCandidates) do
                if WindowObj.TabFrames[cand] then
                    WindowObj:_OpenTabConfig(WindowObj.TabFrames[cand])
                    return
                end
            end
            switchMainSection("Pages")
            configHost.Visible = false
            mainPagesView.Visible = true
        end)
        return btn
    end

    addHomeShortcut(1, "FARM", "Auto farm, skills, bosses & mastery", Tokens.Assets.IconFarm, { "Home" })
    addHomeShortcut(2, "SEA EVENT", "Barcos, tripulacion, Sea Beasts & Mapa 3D", Tokens.Assets.IconSeaEvent, { "Sea Event", "Events", "Stats" })
    addHomeShortcut(3, "ESP & INFO", "ESP Global, estado vivo y version", Tokens.Assets.IconSetting, { "Stats", "Info", "Misc" })

    _activeWindow = WindowObj
    return WindowObj
end

-- ==============================================================================
-- 7. TAB / CATEGORY CREATION (Window:MakeTab & Window:SelectTab)
-- ==============================================================================
function PolarUI:MakeTab(tabConfig)
    ensurePrivileges()
    local win = self.TabFrames and self or _activeWindow
    if not win then
        error("[PolarUI V4] MakeTab llamado sin ventana activa")
    end

    local tabTitle = type(tabConfig) == "table" and (tabConfig.Title or tabConfig.Name or tabConfig[1]) or tostring(tabConfig)
    if win.TabFrames[tabTitle] then
        return win.TabFrames[tabTitle]
    end

    local meta = CategoryMeta[tabTitle] or {}
    local displayTitle = meta.Display or string.upper(tabTitle)
    local descText = (type(tabConfig) == "table" and (tabConfig.Desc or tabConfig.Description)) or meta.Desc or ("Opciones de " .. tabTitle)
    local iconAsset = meta.Icon or Tokens.Assets.IconConfig
    if type(tabConfig) == "table" and type(tabConfig.Icon) == "string" and (tabConfig.Icon:find("rbxassetid://") or tabConfig.Icon:find("asset/%?id=")) then
        iconAsset = meta.Icon or tabConfig.Icon
    end

    win._TabOrderCounter = (win._TabOrderCounter or 0) + 1
    local explicitOrder = type(tabConfig) == "table" and tonumber(tabConfig.LayoutOrder) or nil
    local layoutOrd = explicitOrder or meta.Order or (win._TabOrderCounter * 10)

    -- 1. V4 Category Card in MAIN_PAGES
    local cardBtn = make("TextButton", {
        Name = "MAIN_" .. tabTitle,
        BackgroundColor3 = Tokens.Palette.BgCard,
        BackgroundTransparency = 0.5,
        AutoButtonColor = false,
        Text = "",
        LayoutOrder = layoutOrd,
        ZIndex = 2,
    }, win._MainGridScroll)
    make("UICorner", { CornerRadius = UDim.new(0.1, 0) }, cardBtn)
    local cGrad = addGradientFrame(cardBtn, UDim.new(0.1, 0), Tokens.Gradients.TileFill, Tokens.Gradients.TileStroke, 2, -57, -57, 1)
    attachCardHover(cardBtn, cGrad, 0.52)

    local ico = make("ImageLabel", {
        Name = "Logo",
        Position = UDim2.new(0.61009, 0, 0.148, 0),
        Size = UDim2.new(0.31579, 0, 0.69611, 0),
        BackgroundTransparency = 1,
        Image = iconAsset,
        ScaleType = Enum.ScaleType.Fit,
        ZIndex = 2,
    }, cardBtn)
    make("UIGradient", { Color = Tokens.Gradients.IconRed, Rotation = -144 }, ico)

    local tl = make("TextLabel", {
        Name = "Title",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.34, 0, 0.28707, 0),
        Size = UDim2.new(0.54, 0, 0.38364, 0),
        BackgroundTransparency = 1,
        Text = displayTitle,
        FontFace = Tokens.Fonts.Bold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextScaled = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 2,
    }, cardBtn)
    addTextLimit(tl, 10, 26)

    local dl = make("TextLabel", {
        Name = "Desc",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.34, 0, 0.64331, 0),
        Size = UDim2.new(0.53, 0, 0.40174, 0),
        BackgroundTransparency = 1,
        Text = descText,
        FontFace = Tokens.Fonts.Regular,
        TextColor3 = Tokens.Palette.TextWhite,
        TextScaled = true,
        TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 2,
    }, cardBtn)
    addTextLimit(dl, 8, 14)

    -- Favorite Star (pins card to Home Page 2)
    local isFav = false
    local star = make("TextButton", {
        Name = "FavStar",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.94, 0, 0.16, 0),
        Size = UDim2.new(0, 20, 0, 20),
        BackgroundTransparency = 1,
        AutoButtonColor = false,
        Text = "★",
        FontFace = Tokens.Fonts.Bold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextTransparency = 0.65,
        TextSize = 14,
        ZIndex = 6,
    }, cardBtn)

    -- 2. Dedicated 2-Column V4 CONFIG_PAGE for this Tab
    local secBox, cfgScroll = win._MakeSectionBox(win._ConfigHost, true)
    secBox.Name = "TabView_" .. tabTitle
    secBox.Visible = false

    local col1 = make("Frame", {
        Name = "Tab1",
        Position = UDim2.new(0, 0, 0, 0),
        Size = UDim2.new(0.478, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        ZIndex = 4,
    }, cfgScroll)
    make("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 16), PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4) }, col1)
    make("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, col1)

    local col2 = make("Frame", {
        Name = "Tab2",
        Position = UDim2.new(0.518, 0, 0, 0),
        Size = UDim2.new(0.478, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        ZIndex = 4,
    }, cfgScroll)
    make("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 16), PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4) }, col2)
    make("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, col2)

    local tabData = setmetatable({
        Title = tabTitle,
        Name = tabTitle,
        DisplayTitle = displayTitle,
        DescText = descText,
        IconAsset = iconAsset,
        View = secBox,
        Scroll = cfgScroll,
        Col1 = col1,
        Col2 = col2,
        Btn = cardBtn,
        Card = cardBtn,
        Window = win,
        SectionCount = 0,
        CurrentSection = nil,
    }, PolarUI)

    win.TabFrames[tabTitle] = tabData

    cardBtn.MouseButton1Click:Connect(function()
        win:_OpenTabConfig(tabData)
    end)

    star.MouseButton1Click:Connect(function()
        isFav = not isFav
        star.TextColor3 = isFav and Color3.fromRGB(255, 215, 80) or Tokens.Palette.TextWhite
        star.TextTransparency = isFav and 0 or 0.65
        if isFav then
            table.insert(win._FavoriteTabs, tabData)
        else
            for i = #win._FavoriteTabs, 1, -1 do
                if win._FavoriteTabs[i] == tabData then
                    table.remove(win._FavoriteTabs, i)
                end
            end
        end
        win:_RefreshFavorites()
    end)

    return tabData
end

function PolarUI:SelectTab(tabTitle)
    local win = self.TabFrames and self or _activeWindow
    if not win then return end
    local td = win.TabFrames[tabTitle]
    if td then
        win:_OpenTabConfig(td)
    end
end

-- ==============================================================================
-- 8. SECTION BUILDER (Tab:AddSection)
-- ==============================================================================
function PolarUI:AddSection(sectionConfig)
    ensurePrivileges()
    local titleText = type(sectionConfig) == "table" and (sectionConfig.Title or sectionConfig.Name or sectionConfig[1]) or tostring(sectionConfig)

    self.SectionCount = (self.SectionCount or 0) + 1
    local targetCol = (self.SectionCount % 2 == 1) and self.Col1 or self.Col2

    local section = make("Frame", {
        Name = "Section_" .. titleText,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        LayoutOrder = self.SectionCount,
        ZIndex = 4,
    }, targetCol)

    local innerSection = make("Frame", {
        Name = "InnerSection",
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = 4,
    }, section)
    make("UIListLayout", {
        FillDirection = Enum.FillDirection.Vertical,
        HorizontalAlignment = Enum.HorizontalAlignment.Center,
        Padding = UDim.new(0, 6),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, innerSection)
    innerSection:SetAttribute("Order", 1)
    innerSection:SetAttribute("SectionTitle", titleText)

    -- Sleek V4 Section Subheader
    local subheader = make("Frame", {
        Name = "Subheader",
        LayoutOrder = 1,
        Size = UDim2.new(1, 0, 0, 22),
        BackgroundTransparency = 1,
        ZIndex = 5,
    }, innerSection)

    local function makeFlankLine(xPos)
        local ln = make("Frame", {
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(xPos, 0, 0.5, 0),
            Size = UDim2.new(0.11, 0, 0, 2),
            BackgroundColor3 = Tokens.Palette.AccentBright,
            BorderSizePixel = 0,
            ZIndex = 5,
        }, subheader)
        make("UICorner", { CornerRadius = UDim.new(1, 0) }, ln)
    end
    makeFlankLine(0)
    makeFlankLine(0.89)

    local titleLbl = make("TextLabel", {
        Name = "Title",
        Position = UDim2.new(0.12, 0, 0, 0),
        Size = UDim2.new(0.76, 0, 1, 0),
        BackgroundTransparency = 1,
        Text = string.upper(titleText),
        FontFace = Tokens.Fonts.Bold,
        TextColor3 = Tokens.Palette.AccentNeon,
        TextSize = 11,
        TextTruncate = Enum.TextTruncate.AtEnd,
        TextXAlignment = Enum.TextXAlignment.Center,
        ZIndex = 5,
    }, subheader)
    addTextLimit(titleLbl, 9, 12)

    self.CurrentSection = innerSection

    local secObj = {
        InnerParent = innerSection,
        Tab = self,
        Title = titleText,
        Name = titleText,
        Instance = section,
    }

    function secObj:AddToggle(cfg, def, cb) return self.Tab:AddToggle(cfg, def, cb, self.InnerParent) end
    function secObj:AddSlider(cfg, min, max, def, cb) return self.Tab:AddSlider(cfg, min, max, def, cb, self.InnerParent) end
    function secObj:AddDropdown(cfg, opt, def, cb) return self.Tab:AddDropdown(cfg, opt, def, cb, self.InnerParent) end
    function secObj:AddButton(cfg, cb) return self.Tab:AddButton(cfg, cb, self.InnerParent) end
    function secObj:AddParagraph(cfg, text) return self.Tab:AddParagraph(cfg, text, self.InnerParent) end
    function secObj:AddTextBox(cfg, ph, def, cb) return self.Tab:AddTextBox(cfg, ph, def, cb, self.InnerParent) end
    function secObj:AddColorPicker(cfg, def, cb) return self.Tab:AddColorPicker(cfg, def, cb, self.InnerParent) end
    function secObj:Visible(bool)
        if bool == nil then
            section.Visible = not section.Visible
        else
            section.Visible = (bool == true)
        end
    end

    return secObj
end

local function resolveParent(tabSelf, targetParent)
    if targetParent then return targetParent end
    if tabSelf.InnerParent then return tabSelf.InnerParent end
    if tabSelf.CurrentSection then return tabSelf.CurrentSection end
    local sec = tabSelf:AddSection("General")
    return sec.InnerParent
end

local function registerControlInSearch(tabSelf, innerParent, ctrlType, name, inst)
    local win = tabSelf.Window or _activeWindow
    if not win then return end
    if win.RegisteredControls then
        table.insert(win.RegisteredControls, { Name = name, Instance = inst })
    end
    local secTitle = (innerParent and innerParent:GetAttribute("SectionTitle")) or "General"
    table.insert(win.SearchRegistry, {
        Type = ctrlType,
        Name = name,
        TabTitle = tabSelf.DisplayTitle or tabSelf.Title or "Tab",
        SectionTitle = secTitle,
        Instance = inst,
        OnJump = function()
            win:_OpenTabConfig(tabSelf)
            task.defer(function()
                if tabSelf.Scroll and inst and inst.Parent then
                    local relY = math.max(0, inst.AbsolutePosition.Y - tabSelf.Scroll.AbsolutePosition.Y + tabSelf.Scroll.CanvasPosition.Y - 24)
                    tabSelf.Scroll.CanvasPosition = Vector2.new(0, relY)
                    local gr = inst:FindFirstChild("Gradient")
                    if gr then
                        TweenService:Create(gr, TweenInfo.new(0.18), { BackgroundTransparency = 0.25 }):Play()
                        task.delay(0.55, function()
                            if gr and gr.Parent then
                                TweenService:Create(gr, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play()
                            end
                        end)
                    end
                end
            end)
        end,
    })
end

-- ==============================================================================
-- 9. WIDGETS (V4 DARK GLASS + CRIMSON STROKE + 100% COMPATIBLE CONTRACTS)
-- ==============================================================================

-- TOGGLE (V4 Checkbox)
function PolarUI:AddToggle(cfg, def, cb, overrideParent)
    ensurePrivileges()
    local name, desc, defaultVal, callback, isWarn
    if type(cfg) == "table" then
        name = cfg.Name or cfg.Title or cfg[1] or "Toggle"
        desc = cfg.Desc or cfg.Description or cfg.SubTitle
        defaultVal = (cfg.Default ~= nil) and cfg.Default or (cfg.Value == true)
        callback = cfg.Callback or function() end
        isWarn = (cfg.Warn == true)
    else
        name = tostring(cfg)
        defaultVal = (def == true)
        callback = cb or function() end
    end

    local innerParent = resolveParent(self, overrideParent)
    local ord = (innerParent:GetAttribute("Order") or 1) + 1
    innerParent:SetAttribute("Order", ord)

    local state = (defaultVal == true)
    local row = make("TextButton", {
        Name = "Toggle_" .. name,
        Size = UDim2.new(1, 0, 0, desc and 0 or 40),
        AutomaticSize = desc and Enum.AutomaticSize.Y or Enum.AutomaticSize.None,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "",
        LayoutOrder = ord,
        ZIndex = 4,
    }, innerParent)
    local rowGrad = addGradientFrame(row, UDim.new(0, 10), Tokens.Gradients.RowFill, Tokens.Gradients.TileStroke, 2, -90, -85, 1)
    attachCardHover(row, rowGrad, 0.55)

    local textBoxWrap = make("Frame", {
        Position = UDim2.new(0, 10, 0, 0),
        Size = UDim2.new(1, -50, desc and 0 or 1, 0),
        AutomaticSize = desc and Enum.AutomaticSize.Y or Enum.AutomaticSize.None,
        BackgroundTransparency = 1,
        ZIndex = 2,
    }, row)
    if desc then
        make("UIPadding", { PaddingTop = UDim.new(0, 7), PaddingBottom = UDim.new(0, 7) }, textBoxWrap)
        make("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, textBoxWrap)
    end

    make("TextLabel", {
        Name = "Title",
        Size = desc and UDim2.new(1, 0, 0, 0) or UDim2.new(1, 0, 1, 0),
        AutomaticSize = desc and Enum.AutomaticSize.Y or Enum.AutomaticSize.None,
        BackgroundTransparency = 1,
        RichText = true,
        Text = name,
        FontFace = Tokens.Fonts.SemiBold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextSize = 13,
        TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Center,
        LayoutOrder = 1,
        ZIndex = 2,
    }, textBoxWrap)

    if desc and tostring(desc) ~= "" then
        make("TextLabel", {
            Name = "DescLabel",
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundTransparency = 1,
            Text = tostring(desc),
            FontFace = Tokens.Fonts.Regular,
            TextColor3 = Tokens.Palette.TextMuted,
            TextSize = 10,
            TextWrapped = true,
            TextXAlignment = Enum.TextXAlignment.Left,
            LayoutOrder = 2,
            ZIndex = 2,
        }, textBoxWrap)
    end

    local tog = make("TextButton", {
        Name = "Toggle",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -8, 0.5, 0),
        Size = UDim2.new(0, 28, 0, 28),
        BackgroundTransparency = 1,
        AutoButtonColor = false,
        Text = "",
        ZIndex = 5,
    }, row)

    local outer = make("ImageLabel", {
        Name = "Outer",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(0.84, 0, 0.84, 0),
        BackgroundTransparency = 1,
        Image = Tokens.Assets.CheckOuter,
        ImageColor3 = state and Tokens.Palette.AccentNeon or Color3.fromRGB(115, 115, 115),
        ScaleType = Enum.ScaleType.Fit,
    }, tog)

    local inner = make("ImageLabel", {
        Name = "Inner",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = state and UDim2.new(0.68, 0, 0.68, 0) or UDim2.new(0, 0, 0, 0),
        BackgroundTransparency = 1,
        Image = Tokens.Assets.CheckInner,
        ImageColor3 = Tokens.Palette.AccentNeon,
        ImageTransparency = state and 0 or 1,
        ScaleType = Enum.ScaleType.Fit,
    }, tog)

    if isWarn then
        make("ImageLabel", {
            Name = "WARN",
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -4, 0, -4),
            Size = UDim2.new(0, 15, 0, 15),
            BackgroundTransparency = 1,
            Image = Tokens.Assets.WarnBadge,
            ImageTransparency = 0.25,
            ScaleType = Enum.ScaleType.Fit,
            ZIndex = 6,
        }, row)
    end

    local function applyVisual()
        TweenService:Create(outer, TweenInfo.new(0.15), {
            ImageColor3 = state and Tokens.Palette.AccentNeon or Color3.fromRGB(115, 115, 115),
        }):Play()
        TweenService:Create(inner, TweenInfo.new(0.15, Enum.EasingStyle.Back), {
            Size = state and UDim2.new(0.68, 0, 0.68, 0) or UDim2.new(0, 0, 0, 0),
            ImageTransparency = state and 0 or 1,
        }):Play()
    end

    local settingGuard = false
    local function setVal(v, silent)
        local nextState = (v == true)
        state = nextState
        applyVisual()
        if not silent and not settingGuard then
            settingGuard = true
            local ok, err = pcall(callback, state)
            settingGuard = false
            if not ok then warn("[PolarUI V4 Toggle] " .. tostring(name) .. ": " .. tostring(err)) end
        end
    end

    local function onClick() setVal(not state, false) end
    row.MouseButton1Click:Connect(onClick)
    tog.MouseButton1Click:Connect(onClick)

    registerControlInSearch(self, innerParent, "Toggle", name, row)

    return {
        Instance = row,
        Name = name,
        Set = function(_, val, silent) setVal(val, silent) end,
        GetValue = function(_) return state end,
        Visible = function(_, b) row.Visible = (b == nil) and (not row.Visible) or (b == true) end,
    }
end

-- SLIDER (V4 Slider with draggable knob + editable value box)
function PolarUI:AddSlider(cfg, min, max, def, cb, overrideParent)
    ensurePrivileges()
    local name, minVal, maxVal, defaultVal, callback
    if type(cfg) == "table" then
        name = cfg.Name or cfg.Title or cfg[1] or "Slider"
        if type(cfg.Default) == "table" then
            minVal = cfg.Default.Min or cfg.Default.MinValue or cfg.Default[1] or 0
            maxVal = cfg.Default.Max or cfg.Default.MaxValue or cfg.Default[2] or 100
            defaultVal = cfg.Default.Default or cfg.Default.Value or cfg.Default[3] or minVal
        elseif type(cfg.Value) == "table" then
            minVal = cfg.Value.Min or cfg.Value.MinValue or 0
            maxVal = cfg.Value.Max or cfg.Value.MaxValue or 100
            defaultVal = cfg.Value.Default or cfg.Value.Value or minVal
        else
            minVal = cfg.MinValue or cfg.Min or cfg[2] or 0
            maxVal = cfg.MaxValue or cfg.Max or cfg[3] or 100
            defaultVal = cfg.Default or cfg.Value or cfg[5] or minVal
        end
        callback = cfg.Callback or function() end
    else
        name = tostring(cfg)
        minVal = min or 0
        maxVal = max or 100
        defaultVal = def or minVal
        callback = cb or function() end
    end

    minVal = tonumber(minVal) or 0
    maxVal = tonumber(maxVal) or 100
    defaultVal = math.clamp(tonumber(defaultVal) or minVal, minVal, maxVal)

    local step = 1
    local decimals = 0
    local suffix = ""
    if type(cfg) == "table" then
        if cfg.Step ~= nil or cfg.Increment ~= nil then
            step = tonumber(cfg.Step or cfg.Increment) or 1
        elseif maxVal <= 10 and maxVal > 0 and (minVal < 10 or minVal == 0) then
            step = 0.1
        end
        if cfg.Decimals ~= nil or cfg.Precision ~= nil then
            decimals = tonumber(cfg.Decimals or cfg.Precision) or 0
        elseif step < 1 then
            decimals = 1
        end
        suffix = tostring(cfg.Suffix or "")
    end

    local function formatVal(v)
        if decimals > 0 then
            return string.format("%." .. decimals .. "f", v) .. suffix
        end
        return tostring(math.floor(v + 0.5)) .. suffix
    end

    local innerParent = resolveParent(self, overrideParent)
    local ord = (innerParent:GetAttribute("Order") or 1) + 1
    innerParent:SetAttribute("Order", ord)

    local currentVal = defaultVal
    local card = make("Frame", {
        Name = "Slider_" .. name,
        Size = UDim2.new(1, 0, 0, 60),
        BackgroundTransparency = 1,
        LayoutOrder = ord,
        ZIndex = 4,
    }, innerParent)
    local sGrad = addGradientFrame(card, UDim.new(0, 10), Tokens.Gradients.RowFill, Tokens.Gradients.TileStroke, 2, -90, -85, 1)
    attachCardHover(card, sGrad, 0.6)

    make("TextLabel", {
        Name = "Title",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 10, 0.29, 0),
        Size = UDim2.new(0.70, -10, 0, 18),
        BackgroundTransparency = 1,
        RichText = true,
        Text = name,
        FontFace = Tokens.Fonts.SemiBold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextSize = 12,
        TextTruncate = Enum.TextTruncate.AtEnd,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 2,
    }, card)

    local amtBox = make("TextBox", {
        Name = "Amount",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -10, 0.29, 0),
        Size = UDim2.new(0.28, 0, 0, 18),
        BackgroundTransparency = 1,
        Text = formatVal(currentVal),
        FontFace = Tokens.Fonts.SemiBoldItalic,
        TextColor3 = Tokens.Palette.AccentNeon,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Right,
        ClearTextOnFocus = false,
        ZIndex = 3,
    }, card)

    local track = make("Frame", {
        Name = "SliderFrame",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.72, 0),
        Size = UDim2.new(0.88, 0, 0, 6),
        BackgroundColor3 = Tokens.Palette.TextWhite,
        BorderSizePixel = 0,
        ZIndex = 2,
    }, card)
    make("UICorner", { CornerRadius = UDim.new(1, 0) }, track)

    local initA = (maxVal > minVal) and ((currentVal - minVal) / (maxVal - minVal)) or 0
    local fill = make("Frame", {
        Name = "Progress",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0),
        Size = UDim2.new(initA, 0, 1, 0),
        BackgroundColor3 = Tokens.Palette.SliderFill,
        BorderSizePixel = 0,
        ZIndex = 2,
    }, track)
    make("UICorner", { CornerRadius = UDim.new(1, 0) }, fill)

    local knob = make("ImageLabel", {
        Name = "Marker",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(initA, 0, 0.5, 0),
        Size = UDim2.new(0, 18, 0, 18),
        BackgroundTransparency = 1,
        Image = Tokens.Assets.SliderKnob,
        ImageColor3 = Tokens.Palette.AccentNeon,
        ScaleType = Enum.ScaleType.Fit,
        ZIndex = 3,
    }, track)

    local hitbox = make("TextButton", {
        Name = "Hitbox",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(1, 14, 0, 26),
        BackgroundTransparency = 1,
        Text = "",
        ZIndex = 4,
    }, track)

    local function setNum(newV, silent)
        local n = tonumber(newV) or minVal
        if step and step > 0 then
            n = math.floor((n - minVal) / step + 0.5) * step + minVal
        end
        n = math.clamp(n, minVal, maxVal)
        if decimals > 0 then
            n = tonumber(string.format("%." .. decimals .. "f", n)) or n
        end
        currentVal = n
        local a = (maxVal > minVal) and ((n - minVal) / (maxVal - minVal)) or 0
        fill.Size = UDim2.new(a, 0, 1, 0)
        knob.Position = UDim2.new(a, 0, 0.5, 0)
        amtBox.Text = formatVal(n)
        if not silent then
            local ok, err = pcall(callback, n)
            if not ok then warn("[PolarUI V4 Slider] " .. tostring(name) .. ": " .. tostring(err)) end
        end
    end

    local sliding = false
    local function updateFromX(xPos)
        local rel = math.clamp((xPos - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
        setNum(minVal + rel * (maxVal - minVal), false)
    end

    hitbox.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            sliding = true
            updateFromX(input.Position.X)
        end
    end)

    local conns = (self.Window and self.Window.Connections) or {}
    table.insert(conns, UserInputService.InputChanged:Connect(function(input)
        if sliding and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            updateFromX(input.Position.X)
        end
    end))
    table.insert(conns, UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            sliding = false
        end
    end))

    amtBox.FocusLost:Connect(function()
        local clean = string.gsub(amtBox.Text, "[^%d%.%-]", "")
        local parsed = tonumber(clean)
        if parsed then setNum(parsed, false) else amtBox.Text = formatVal(currentVal) end
    end)

    registerControlInSearch(self, innerParent, "Slider", name, card)

    return {
        Instance = card,
        Name = name,
        Set = function(_, n, silent) setNum(n, silent) end,
        GetValue = function(_) return currentVal end,
        Visible = function(_, b) card.Visible = (b == nil) and (not card.Visible) or (b == true) end,
    }
end

-- DROPDOWN (V4 Collapsible Single / Multi Selector with Built-In Search)
function PolarUI:AddDropdown(cfg, opt, def, cb, overrideParent)
    ensurePrivileges()
    local name, options, defaultOption, callback, isMulti
    if type(cfg) == "table" then
        name = cfg.Name or cfg.Title or cfg[1] or "Dropdown"
        options = cfg.Options or cfg.Values or {}
        defaultOption = cfg.Default or cfg.Value
        callback = cfg.Callback or function() end
        isMulti = (cfg.Multi == true)
        if not isMulti and defaultOption == nil then
            defaultOption = options[1]
        end
    else
        name = tostring(cfg)
        options = opt or {}
        defaultOption = def or options[1]
        callback = cb or function() end
        isMulti = false
    end

    local innerParent = resolveParent(self, overrideParent)
    local ord = (innerParent:GetAttribute("Order") or 1) + 1
    innerParent:SetAttribute("Order", ord)

    local selectedVal = defaultOption or (options[1] or "None")
    local selectedMap = {}
    if isMulti and type(defaultOption) == "table" then
        if #defaultOption > 0 then
            for _, v in ipairs(defaultOption) do
                selectedMap[tostring(v)] = true
            end
        else
            for k, v in pairs(defaultOption) do
                if v == true then selectedMap[tostring(k)] = true end
            end
        end
    end

    local function getSummaryText()
        if not isMulti then
            return tostring(selectedVal or "None")
        end
        local total = #options
        local count = 0
        for _, optName in ipairs(options) do
            if selectedMap[tostring(optName)] then count += 1 end
        end
        if total == 0 then return "0/0" end
        if count == total then return "Todos (" .. tostring(total) .. ")" end
        return tostring(count) .. "/" .. tostring(total)
    end

    local function fireMultiCallback()
        local outMap, outList = {}, {}
        for _, optName in ipairs(options) do
            local k = tostring(optName)
            local on = (selectedMap[k] == true)
            outMap[k] = on
            if on then table.insert(outList, optName) end
        end
        local ok, err = pcall(callback, outMap, outList)
        if not ok then warn("[PolarUI V4 MultiDropdown] " .. tostring(name) .. ": " .. tostring(err)) end
    end

    local collapsedH = 44
    local expandedH = isMulti and 206 or 184
    local expanded = false

    local card = make("Frame", {
        Name = "Dropdown_" .. name,
        Size = UDim2.new(1, 0, 0, collapsedH),
        BackgroundTransparency = 1,
        ClipsDescendants = true,
        LayoutOrder = ord,
        ZIndex = 4,
    }, innerParent)
    local dGrad = addGradientFrame(card, UDim.new(0, 10), Tokens.Gradients.PanelFill, Tokens.Gradients.TileStroke, 2, -90, -85, 1)

    local headerBtn = make("TextButton", {
        Name = "HeaderBtn",
        Size = UDim2.new(1, 0, 0, collapsedH),
        BackgroundTransparency = 1,
        AutoButtonColor = false,
        Text = "",
        ZIndex = 5,
    }, card)
    attachCardHover(headerBtn, dGrad, 0.58)

    make("TextLabel", {
        Name = "Title",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 10, 0.5, 0),
        Size = UDim2.new(0.54, -10, 0, 28),
        BackgroundTransparency = 1,
        RichText = true,
        Text = name,
        FontFace = Tokens.Fonts.SemiBold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextSize = 12,
        TextWrapped = true,
        TextTruncate = Enum.TextTruncate.AtEnd,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 5,
    }, headerBtn)

    local badge = make("Frame", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -10, 0.5, 0),
        Size = UDim2.new(0.42, 0, 0, 24),
        BackgroundColor3 = Color3.fromRGB(28, 12, 16),
        BackgroundTransparency = 0.2,
        ZIndex = 5,
    }, headerBtn)
    make("UICorner", { CornerRadius = UDim.new(0, 6) }, badge)
    make("UIStroke", { Color = Tokens.Palette.AccentDark, Thickness = 1.2, Transparency = 0.25 }, badge)

    local valLabel = make("TextLabel", {
        Name = "ValLabel",
        Position = UDim2.new(0, 6, 0, 0),
        Size = UDim2.new(1, -20, 1, 0),
        BackgroundTransparency = 1,
        Text = getSummaryText(),
        FontFace = Tokens.Fonts.SemiBold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextSize = 11,
        TextTruncate = Enum.TextTruncate.AtEnd,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 6,
    }, badge)

    local chev = make("TextLabel", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -5, 0.5, 0),
        Size = UDim2.new(0, 12, 0, 12),
        BackgroundTransparency = 1,
        Text = "v",
        FontFace = Tokens.Fonts.Bold,
        TextColor3 = Tokens.Palette.AccentNeon,
        TextSize = 11,
        ZIndex = 6,
    }, badge)

    -- Expanded Selector Area (SearchBox + optional Multi action bar + List)
    local _, searchTb = buildSearchBox(card, UDim2.new(0.05, 0, 0, 46), UDim2.new(0.90, 0, 0, 24), nil, nil, UDim.new(0.25, 0))

    local listTopY = 74
    local refreshList

    if isMulti then
        listTopY = 98
        local bar = make("Frame", {
            Position = UDim2.new(0.05, 0, 0, 73),
            Size = UDim2.new(0.90, 0, 0, 20),
            BackgroundTransparency = 1,
            ZIndex = 5,
        }, card)
        local function makeQuick(lbl, xPos, wScale, fn)
            local qb = make("TextButton", {
                Position = UDim2.new(xPos, 0, 0, 0),
                Size = UDim2.new(wScale, -3, 1, 0),
                BackgroundColor3 = Color3.fromRGB(48, 12, 20),
                BackgroundTransparency = 0.25,
                AutoButtonColor = false,
                Text = lbl,
                FontFace = Tokens.Fonts.Bold,
                TextColor3 = Tokens.Palette.TextWhite,
                TextSize = 10,
                ZIndex = 6,
            }, bar)
            make("UICorner", { CornerRadius = UDim.new(0, 5) }, qb)
            make("UIStroke", { Color = Tokens.Palette.AccentDark, Thickness = 1, Transparency = 0.35 }, qb)
            qb.MouseButton1Click:Connect(fn)
        end
        makeQuick("Todos", 0, 0.34, function()
            for _, o in ipairs(options) do selectedMap[tostring(o)] = true end
            valLabel.Text = getSummaryText()
            if refreshList then refreshList(searchTb.Text) end
            fireMultiCallback()
        end)
        makeQuick("Ninguno", 0.34, 0.34, function()
            table.clear(selectedMap)
            valLabel.Text = getSummaryText()
            if refreshList then refreshList(searchTb.Text) end
            fireMultiCallback()
        end)
        makeQuick("Cerrar", 0.68, 0.32, function()
            expanded = false
            chev.Text = "v"
            TweenService:Create(card, TweenInfo.new(0.16, Enum.EasingStyle.Quart), { Size = UDim2.new(1, 0, 0, collapsedH) }):Play()
        end)
    end

    local list = make("ScrollingFrame", {
        Name = "List",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, listTopY),
        Size = UDim2.new(0.92, 0, 1, -(listTopY + 8)),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = Tokens.Palette.AccentNeon,
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        ZIndex = 5,
    }, card)
    make("UIListLayout", {
        FillDirection = Enum.FillDirection.Vertical,
        HorizontalAlignment = Enum.HorizontalAlignment.Center,
        Padding = UDim.new(0, 2),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, list)

    refreshList = function(filter)
        local q = string.lower(tostring(filter or ""))
        for _, ch in ipairs(list:GetChildren()) do
            if ch:IsA("TextButton") then ch:Destroy() end
        end
        for i, optItem in ipairs(options) do
            local keyStr = tostring(optItem)
            if q == "" or string.find(string.lower(keyStr), q, 1, true) then
                local isOn = isMulti and (selectedMap[keyStr] == true) or (tostring(selectedVal) == keyStr)
                local b = make("TextButton", {
                    Name = keyStr,
                    Size = UDim2.new(0.96, 0, 0, 22),
                    BackgroundColor3 = isOn and Color3.fromRGB(58, 12, 22) or Color3.fromRGB(22, 22, 22),
                    BackgroundTransparency = isOn and 0.35 or 0.85,
                    AutoButtonColor = false,
                    Text = "",
                    LayoutOrder = i,
                    ZIndex = 5,
                }, list)
                make("UICorner", { CornerRadius = UDim.new(0, 5) }, b)

                if isMulti then
                    make("ImageLabel", {
                        Name = "Tick",
                        AnchorPoint = Vector2.new(0, 0.5),
                        Position = UDim2.new(0, 6, 0.5, 0),
                        Size = UDim2.new(0, 14, 0, 14),
                        BackgroundTransparency = 1,
                        Image = Tokens.Assets.TickIcon,
                        ImageColor3 = isOn and Tokens.Palette.AccentNeon or Tokens.Palette.TextWhite,
                        ImageTransparency = isOn and 0 or 0.65,
                        ScaleType = Enum.ScaleType.Fit,
                        ZIndex = 6,
                    }, b)
                end

                make("TextLabel", {
                    Name = "Title",
                    Position = UDim2.new(0, isMulti and 26 or 8, 0, 0),
                    Size = UDim2.new(1, isMulti and -30 or -16, 1, 0),
                    BackgroundTransparency = 1,
                    Text = keyStr,
                    FontFace = Tokens.Fonts.SemiBold,
                    TextColor3 = isOn and Tokens.Palette.AccentNeon or Tokens.Palette.TextWhite,
                    TextTransparency = isOn and 0 or 0.25,
                    TextSize = 12,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                    TextXAlignment = isMulti and Enum.TextXAlignment.Left or Enum.TextXAlignment.Center,
                    ZIndex = 6,
                }, b)

                b.MouseButton1Click:Connect(function()
                    if isMulti then
                        selectedMap[keyStr] = (not selectedMap[keyStr]) or nil
                        valLabel.Text = getSummaryText()
                        refreshList(searchTb.Text)
                        fireMultiCallback()
                    else
                        selectedVal = optItem
                        valLabel.Text = keyStr
                        expanded = false
                        chev.Text = "v"
                        TweenService:Create(card, TweenInfo.new(0.16, Enum.EasingStyle.Quart), { Size = UDim2.new(1, 0, 0, collapsedH) }):Play()
                        refreshList(searchTb.Text)
                        local ok, err = pcall(callback, optItem)
                        if not ok then warn("[PolarUI V4 Dropdown] " .. tostring(name) .. ": " .. tostring(err)) end
                    end
                end)
            end
        end
    end

    searchTb:GetPropertyChangedSignal("Text"):Connect(function()
        refreshList(searchTb.Text)
    end)

    headerBtn.MouseButton1Click:Connect(function()
        expanded = not expanded
        chev.Text = expanded and "^" or "v"
        if expanded then refreshList(searchTb.Text) end
        TweenService:Create(card, TweenInfo.new(0.18, Enum.EasingStyle.Quart), {
            Size = UDim2.new(1, 0, 0, expanded and expandedH or collapsedH),
        }):Play()
    end)

    refreshList("")
    registerControlInSearch(self, innerParent, isMulti and "MultiDrop" or "Dropdown", name, card)

    return {
        Instance = card,
        Name = name,
        Set = function(_, optVal)
            if type(optVal) == "table" then
                if isMulti then
                    table.clear(selectedMap)
                    if #optVal > 0 then
                        for _, v in ipairs(optVal) do selectedMap[tostring(v)] = true end
                    else
                        for k, v in pairs(optVal) do if v == true then selectedMap[tostring(k)] = true end end
                    end
                    valLabel.Text = getSummaryText()
                    refreshList(searchTb.Text)
                else
                    options = optVal
                    refreshList(searchTb.Text)
                end
            else
                selectedVal = optVal
                valLabel.Text = tostring(optVal)
                refreshList(searchTb.Text)
                pcall(callback, optVal)
            end
        end,
        SetValues = function(_, newOpts)
            options = type(newOpts) == "table" and newOpts or {}
            valLabel.Text = getSummaryText()
            refreshList(searchTb.Text)
        end,
        UpdateValues = function(_, newOpts)
            options = type(newOpts) == "table" and newOpts or {}
            valLabel.Text = getSummaryText()
            refreshList(searchTb.Text)
        end,
        Refresh = function(_, newOpts, optDefault)
            if type(newOpts) == "table" then
                options = newOpts
                if type(optDefault) == "string" or type(optDefault) == "number" then
                    selectedVal = optDefault
                elseif not isMulti and newOpts[1] ~= nil and (optDefault == true or selectedVal == nil or not table.find(newOpts, selectedVal)) then
                    selectedVal = newOpts[1]
                end
                valLabel.Text = getSummaryText()
                refreshList(searchTb.Text)
            end
        end,
        GetValue = function(_) return isMulti and selectedMap or selectedVal end,
        Visible = function(_, b) card.Visible = (b == nil) and (not card.Visible) or (b == true) end,
    }
end

-- BUTTON (V4 Outlined Crimson Button)
function PolarUI:AddButton(cfg, cb, overrideParent)
    ensurePrivileges()
    local name, callback
    if type(cfg) == "table" then
        name = cfg.Name or cfg.Title or cfg[1] or "Button"
        callback = cfg.Callback or function() end
    else
        name = tostring(cfg)
        callback = cb or function() end
    end

    local innerParent = resolveParent(self, overrideParent)
    local ord = (innerParent:GetAttribute("Order") or 1) + 1
    innerParent:SetAttribute("Order", ord)

    local btn = make("TextButton", {
        Name = "Btn_" .. name,
        Size = UDim2.new(1, 0, 0, 34),
        BackgroundColor3 = Tokens.Palette.AccentBright,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        AutoButtonColor = false,
        Text = "",
        LayoutOrder = ord,
        ZIndex = 4,
    }, innerParent)
    make("UICorner", { CornerRadius = UDim.new(0, 10) }, btn)
    make("UIStroke", {
        Color = Tokens.Palette.AccentStroke,
        Thickness = 1.5,
        Transparency = 0.25,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    }, btn)

    local lbl = make("TextLabel", {
        Name = "Title",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(0.92, 0, 0.78, 0),
        BackgroundTransparency = 1,
        Text = name,
        FontFace = Tokens.Fonts.SemiBold,
        TextColor3 = Tokens.Palette.AccentBright,
        TextSize = 13,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ZIndex = 2,
    }, btn)

    btn.MouseEnter:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.14), { BackgroundTransparency = 0.84 }):Play()
        TweenService:Create(lbl, TweenInfo.new(0.14), { TextColor3 = Tokens.Palette.TextWhite }):Play()
    end)
    btn.MouseLeave:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.14), { BackgroundTransparency = 1 }):Play()
        TweenService:Create(lbl, TweenInfo.new(0.14), { TextColor3 = Tokens.Palette.AccentBright }):Play()
    end)
    btn.MouseButton1Click:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.08), { BackgroundTransparency = 0.65 }):Play()
        task.delay(0.1, function()
            if btn and btn.Parent then
                TweenService:Create(btn, TweenInfo.new(0.14), { BackgroundTransparency = 1 }):Play()
            end
        end)
        local ok, err = pcall(callback)
        if not ok then warn("[PolarUI V4 Button] " .. tostring(name) .. ": " .. tostring(err)) end
    end)

    registerControlInSearch(self, innerParent, "Button", name, btn)

    return {
        Instance = btn,
        Name = name,
        Set = function(_, newName) lbl.Text = tostring(newName) end,
        Fire = function(_) pcall(callback) end,
        Visible = function(_, b) btn.Visible = (b == nil) and (not btn.Visible) or (b == true) end,
    }
end

-- PARAGRAPH (V4 Auto-Sizing Telemetry / Status Card)
function PolarUI:AddParagraph(cfg, textArg, overrideParent)
    ensurePrivileges()
    local titleText, descText
    if type(cfg) == "table" then
        titleText = cfg.Title or cfg.Name or cfg[1] or "Info"
        descText = cfg.Text or cfg.Content or cfg.Desc or cfg[2] or ""
    else
        titleText = tostring(cfg)
        descText = tostring(textArg or "")
    end

    local innerParent = resolveParent(self, overrideParent)
    local ord = (innerParent:GetAttribute("Order") or 1) + 1
    innerParent:SetAttribute("Order", ord)

    local card = make("Frame", {
        Name = "Card_" .. titleText,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        LayoutOrder = ord,
        ZIndex = 4,
    }, innerParent)
    addGradientFrame(card, UDim.new(0, 10), Tokens.Gradients.RowFill, Tokens.Gradients.TileStroke, 2, -90, -85, 1)

    local content = make("Frame", {
        Name = "Content",
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        ZIndex = 2,
    }, card)
    make("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, content)
    make("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, content)

    local titleLbl = make("TextLabel", {
        Name = "Title",
        Size = UDim2.new(1, 0, 0, 16),
        BackgroundTransparency = 1,
        RichText = true,
        Text = tostring(titleText),
        FontFace = Tokens.Fonts.Bold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextSize = 12,
        TextTruncate = Enum.TextTruncate.AtEnd,
        TextXAlignment = Enum.TextXAlignment.Left,
        LayoutOrder = 1,
        ZIndex = 2,
    }, content)

    make("Frame", {
        Name = "Divider",
        Size = UDim2.new(1, 0, 0, 1),
        BackgroundColor3 = Tokens.Palette.AccentDark,
        BackgroundTransparency = 0.55,
        BorderSizePixel = 0,
        LayoutOrder = 2,
        ZIndex = 2,
    }, content)

    local descLbl = make("TextLabel", {
        Name = "DescLabel",
        Size = UDim2.new(1, 0, 0, 14),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        RichText = true,
        Text = tostring(descText),
        FontFace = Tokens.Fonts.Regular,
        TextColor3 = Tokens.Palette.TextLight,
        TextSize = 11,
        TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        LayoutOrder = 3,
        ZIndex = 2,
    }, content)

    registerControlInSearch(self, innerParent, "Info", titleText, card)

    return {
        Instance = card,
        Name = titleText,
        Desc = descLbl,
        Set = function(_, newCfg)
            if type(newCfg) == "table" then
                if newCfg.Title then titleLbl.Text = tostring(newCfg.Title) end
                if newCfg.Text or newCfg.Desc or newCfg.Content then
                    descLbl.Text = tostring(newCfg.Text or newCfg.Desc or newCfg.Content)
                end
            else
                descLbl.Text = tostring(newCfg)
            end
        end,
        SetTitle = function(_, t) titleLbl.Text = tostring(t) end,
        SetDesc = function(_, d) descLbl.Text = tostring(d) end,
        SetText = function(_, d) descLbl.Text = tostring(d) end,
        Visible = function(_, b) card.Visible = (b == nil) and (not card.Visible) or (b == true) end,
    }
end

-- TEXTBOX (V4 Textbox2)
function PolarUI:AddTextBox(cfg, ph, def, cb, overrideParent)
    ensurePrivileges()
    local name, placeholder, defaultVal, callback
    if type(cfg) == "table" then
        name = cfg.Name or cfg.Title or cfg[1] or "Input"
        placeholder = cfg.PlaceholderText or cfg.Placeholder or "Escribe aqui..."
        defaultVal = cfg.Default or cfg.Value or ""
        callback = cfg.Callback or function() end
    else
        name = tostring(cfg)
        placeholder = ph or "Escribe aqui..."
        defaultVal = def or ""
        callback = cb or function() end
    end

    local innerParent = resolveParent(self, overrideParent)
    local ord = (innerParent:GetAttribute("Order") or 1) + 1
    innerParent:SetAttribute("Order", ord)

    local card = make("Frame", {
        Name = "TextBox_" .. name,
        Size = UDim2.new(1, 0, 0, 66),
        BackgroundTransparency = 1,
        LayoutOrder = ord,
        ZIndex = 4,
    }, innerParent)
    addGradientFrame(card, UDim.new(0, 10), Tokens.Gradients.RowFill, Tokens.Gradients.TileStroke, 2, -90, -85, 1)

    make("TextLabel", {
        Name = "Title",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 10, 0.24, 0),
        Size = UDim2.new(1, -20, 0, 18),
        BackgroundTransparency = 1,
        RichText = true,
        Text = name,
        FontFace = Tokens.Fonts.SemiBold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextSize = 12,
        TextTruncate = Enum.TextTruncate.AtEnd,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 2,
    }, card)

    local boxWrap = make("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.67, 0),
        Size = UDim2.new(0.92, 0, 0, 26),
        BackgroundColor3 = Color3.fromRGB(0, 0, 0),
        BackgroundTransparency = 0.72,
        BorderSizePixel = 0,
        ZIndex = 2,
    }, card)
    make("UICorner", { CornerRadius = UDim.new(0, 8) }, boxWrap)
    local bst = make("UIStroke", { Color = Color3.fromRGB(255, 255, 255), Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual }, boxWrap)
    make("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Tokens.Palette.AccentDark),
            ColorSequenceKeypoint.new(1, Tokens.Palette.AccentDark),
        }),
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0),
            NumberSequenceKeypoint.new(0.18, 1),
            NumberSequenceKeypoint.new(1, 1),
        }),
        Rotation = -90,
    }, bst)

    local tb = make("TextBox", {
        Name = "Box",
        Position = UDim2.new(0, 6, 0, 0),
        Size = UDim2.new(1, -12, 1, 0),
        BackgroundTransparency = 1,
        Text = tostring(defaultVal),
        PlaceholderText = tostring(placeholder),
        PlaceholderColor3 = Color3.fromRGB(128, 128, 128),
        FontFace = Tokens.Fonts.SemiBoldItalic,
        TextColor3 = Tokens.Palette.TextWhite,
        TextSize = 12,
        ClearTextOnFocus = false,
        ZIndex = 3,
    }, boxWrap)

    tb.FocusLost:Connect(function()
        local ok, err = pcall(callback, tb.Text)
        if not ok then warn("[PolarUI V4 TextBox] " .. tostring(name) .. ": " .. tostring(err)) end
    end)

    registerControlInSearch(self, innerParent, "Input", name, card)

    return {
        Instance = card,
        Name = name,
        Set = function(_, val)
            tb.Text = tostring(val)
            pcall(callback, tb.Text)
        end,
        GetValue = function(_) return tb.Text end,
        Visible = function(_, b) card.Visible = (b == nil) and (not card.Visible) or (b == true) end,
    }
end

-- COLOR PICKER (V4 Expandable HSV ColorPicker)
function PolarUI:AddColorPicker(cfg, def, cb, overrideParent)
    ensurePrivileges()
    local name = (type(cfg) == "table" and (cfg.Name or cfg.Title)) or tostring(cfg or "Color")
    local curColor = (type(cfg) == "table" and cfg.Default) or def or Tokens.Palette.AccentBright
    local callback = (type(cfg) == "table" and cfg.Callback) or cb or function() end

    local innerParent = resolveParent(self, overrideParent)
    local ord = (innerParent:GetAttribute("Order") or 1) + 1
    innerParent:SetAttribute("Order", ord)

    local h, s, v = curColor:ToHSV()
    local expanded = false

    local card = make("Frame", {
        Name = "ColorPicker_" .. name,
        Size = UDim2.new(1, 0, 0, 44),
        BackgroundTransparency = 1,
        ClipsDescendants = true,
        LayoutOrder = ord,
        ZIndex = 4,
    }, innerParent)
    addGradientFrame(card, UDim.new(0, 10), Tokens.Gradients.RowFill, Tokens.Gradients.TileStroke, 2, -90, -85, 1)

    make("TextLabel", {
        Name = "Title",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 10, 0, 22),
        Size = UDim2.new(0.62, -10, 0, 20),
        BackgroundTransparency = 1,
        Text = name,
        FontFace = Tokens.Fonts.SemiBold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 2,
    }, card)

    local swatch = make("TextButton", {
        Name = "Colorbox",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -10, 0, 22),
        Size = UDim2.new(0, 52, 0, 20),
        BackgroundColor3 = curColor,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "",
        ZIndex = 5,
    }, card)
    make("UICorner", { CornerRadius = UDim.new(0, 5) }, swatch)
    make("UIStroke", { Color = Tokens.Palette.AccentDark, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, swatch)

    local ctrl = make("Frame", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 48),
        Size = UDim2.new(0.92, 0, 0, 84),
        BackgroundTransparency = 1,
        ZIndex = 5,
    }, card)
    local rgb = make("ImageLabel", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0),
        Size = UDim2.new(0.82, 0, 0.88, 0),
        Image = Tokens.Assets.ColorWheel,
        ScaleType = Enum.ScaleType.Stretch,
        ZIndex = 5,
    }, ctrl)
    make("UICorner", { CornerRadius = UDim.new(0, 5) }, rgb)
    local rgbDot = make("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(h, 0, 1 - s, 0),
        Size = UDim2.new(0, 6, 0, 6),
        BackgroundColor3 = Color3.fromRGB(255, 255, 255),
        BorderSizePixel = 1,
        ZIndex = 6,
    }, rgb)

    local valBar = make("ImageLabel", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, 0, 0.5, 0),
        Size = UDim2.new(0.12, 0, 0.88, 0),
        Image = Tokens.Assets.ColorValue,
        ImageColor3 = Color3.fromHSV(h, s, 1),
        BackgroundColor3 = Color3.fromRGB(0, 0, 0),
        ZIndex = 5,
    }, ctrl)
    make("UICorner", { CornerRadius = UDim.new(0, 5) }, valBar)
    local valMark = make("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 1 - v, 0),
        Size = UDim2.new(1.2, 2, 0, 4),
        BackgroundColor3 = Color3.fromRGB(255, 255, 255),
        BorderSizePixel = 0,
        ZIndex = 6,
    }, valBar)

    local function applyColor()
        curColor = Color3.fromHSV(h, s, v)
        swatch.BackgroundColor3 = curColor
        valBar.ImageColor3 = Color3.fromHSV(h, s, 1)
        rgbDot.Position = UDim2.new(h, 0, 1 - s, 0)
        valMark.Position = UDim2.new(0.5, 0, 1 - v, 0)
        pcall(callback, curColor)
    end

    local dragRGB, dragVal = false, false
    rgb.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragRGB = true
            h = math.clamp((i.Position.X - rgb.AbsolutePosition.X) / math.max(rgb.AbsoluteSize.X, 1), 0, 1)
            s = 1 - math.clamp((i.Position.Y - rgb.AbsolutePosition.Y) / math.max(rgb.AbsoluteSize.Y, 1), 0, 1)
            applyColor()
        end
    end)
    valBar.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragVal = true
            v = 1 - math.clamp((i.Position.Y - valBar.AbsolutePosition.Y) / math.max(valBar.AbsoluteSize.Y, 1), 0, 1)
            applyColor()
        end
    end)
    local conns = (self.Window and self.Window.Connections) or {}
    table.insert(conns, UserInputService.InputChanged:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch then
            if dragRGB then
                h = math.clamp((i.Position.X - rgb.AbsolutePosition.X) / math.max(rgb.AbsoluteSize.X, 1), 0, 1)
                s = 1 - math.clamp((i.Position.Y - rgb.AbsolutePosition.Y) / math.max(rgb.AbsoluteSize.Y, 1), 0, 1)
                applyColor()
            elseif dragVal then
                v = 1 - math.clamp((i.Position.Y - valBar.AbsolutePosition.Y) / math.max(valBar.AbsoluteSize.Y, 1), 0, 1)
                applyColor()
            end
        end
    end))
    table.insert(conns, UserInputService.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragRGB, dragVal = false, false
        end
    end))

    swatch.MouseButton1Click:Connect(function()
        expanded = not expanded
        TweenService:Create(card, TweenInfo.new(0.18, Enum.EasingStyle.Quart), {
            Size = UDim2.new(1, 0, 0, expanded and 140 or 44),
        }):Play()
    end)

    registerControlInSearch(self, innerParent, "Color", name, card)

    return {
        Instance = card,
        Name = name,
        Set = function(_, col)
            if typeof(col) == "Color3" then
                h, s, v = col:ToHSV()
                applyColor()
            end
        end,
        GetValue = function(_) return curColor end,
        Visible = function(_, b) card.Visible = (b == nil) and (not card.Visible) or (b == true) end,
    }
end

return PolarUI
