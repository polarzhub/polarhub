--[[
    ==============================================================================
    POLAR HUB | UI LIBRARY V4.1 (TRUE 3-LEVEL GEN4 ENGINE - polar_ui_library.lua)
    ==============================================================================
    100% Authentic SourceSansPro + TextScaled typography + true 3-level navigation:
      Level 1: MAIN_PAGES   (Category grid cards + SearchBox + Global Deep Search)
      Level 2: MINI_PAGES   (Section sub-cards with live-synced quick Toggle pill,
                             FavStar -> Home Page 2, crisp short titles + icons)
      Level 3: CONFIG_PAGES (Clean 2-column split panel per sub-page, alternating
                             controls across Tab1 / Tab2 with generous 14px spacing,
                             50px Checkbox, 74px Slider, 38px Button, 86px TextBox,
                             collapsible V4 Selectors, and clean Paragraphs)

    100% Backward-Compatible with ALL Polar Hub modules & hot-reload cleaners:
      - PolarUI:MakeWindow / MakeTab / SelectTab / AddSection
      - AddToggle / AddSlider / AddDropdown (Single & Multi) / AddButton /
        AddParagraph / AddTextBox / AddColorPicker / Notify / SetScale / SetTheme
      - Polar.Registry:HookUILibrary (polar_integrity.lua)
      - Tab.Col1 / Tab.Col2 sentinel cleanup for polar_esp, polar_info, sea3
      - Live STOP TWEEN orb, DEBUG_FRAME telemetry, FARM_DETAILS modal, Topbar Dock
    ==============================================================================
]]

local CoreGui = game:GetService("CoreGui")
local HttpService = game:GetService("HttpService")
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
PolarUI._Version = "4.1"

-- ==============================================================================
-- 1. PRIVILEGE, LOGO & CLEANUP HELPERS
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
    table.insert(candidates, "polar_logo_red.png")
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
        local remoteBase = (getgenv and type(getgenv().PolarBaseURL) == "string" and getgenv().PolarBaseURL ~= "" and getgenv().PolarBaseURL)
            or "https://raw.githubusercontent.com/polarzhub/polarhub/refs/heads/main/"
        for _, f in ipairs(candidates) do
            local okG, bytes = pcall(function()
                return game:HttpGet(remoteBase .. f)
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
        if t and typeof(t) == "Instance" then table.insert(targets, t) end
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

-- Smart label compactor: keeps labels crisp & short without losing meaning
local function compactText(str, maxLen)
    local s = tostring(str or ""):gsub("^%s+", ""):gsub("%s+$", "")
    maxLen = maxLen or 26
    if #s <= maxLen then return s end
    -- First strip trailing verbose parentheticals like " (Pina / Manzana / Banana)"
    local stripped = s:gsub("%s*%([^%)]+%)$", ""):gsub("%s+$", "")
    if #stripped >= 4 and #stripped <= maxLen then
        return stripped
    end
    if #stripped < #s and #stripped >= 6 then
        s = stripped
    end
    if #s > maxLen then
        return string.sub(s, 1, maxLen - 2) .. ".."
    end
    return s
end

-- ==============================================================================
-- 2. DESIGN TOKENS (100% SourceSansPro + Bangers, EXACT GEN4 PALETTE)
-- ==============================================================================
local Tokens = {
    Brand = {
        Name         = "Polar Hub",
        WordLeft     = "POLAR",
        WordRight    = "HUB",
        HeroRich     = 'WELCOME TO\n<font color="#f8042e">POLAR HUB</font>\nBLOX FRUIT HUB',
        HeroDesc     = "Thanks for using our services.\nWe are committed to bring greatest\nexperience to users !",
        CreditInvite = 'JOIN OUR <font color="#f8042e">COMMUNITY</font> !',
        CreditSub    = '<font color="#f8042e">GITHUB</font> polarzhub/polarhub',
        InviteText   = "https://github.com/polarzhub/polarhub",
        LogoFile     = "polar_logo_red.png",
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
    -- 100% SourceSansPro across MAIN_UI (exact Gen4 distribution: 99.9% SourceSansPro + Bangers on Deep Search)
    Fonts = {
        Regular        = Font.new("rbxasset://fonts/families/SourceSansPro.json", Enum.FontWeight.Regular, Enum.FontStyle.Normal),
        SemiBold       = Font.new("rbxasset://fonts/families/SourceSansPro.json", Enum.FontWeight.SemiBold, Enum.FontStyle.Normal),
        SemiBoldItalic = Font.new("rbxasset://fonts/families/SourceSansPro.json", Enum.FontWeight.SemiBold, Enum.FontStyle.Italic),
        Bold           = Font.new("rbxasset://fonts/families/SourceSansPro.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal),
        BoldItalic     = Font.new("rbxasset://fonts/families/SourceSansPro.json", Enum.FontWeight.Bold, Enum.FontStyle.Italic),
        Heavy          = Font.new("rbxasset://fonts/families/SourceSansPro.json", Enum.FontWeight.Heavy, Enum.FontStyle.Normal),
        HeavyItalic    = Font.new("rbxasset://fonts/families/SourceSansPro.json", Enum.FontWeight.Heavy, Enum.FontStyle.Italic),
        Bangers        = Font.new("rbxasset://fonts/families/Bangers.json", Enum.FontWeight.Regular, Enum.FontStyle.Normal),
        DockRegular    = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Regular, Enum.FontStyle.Normal),
        DockBold       = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal),
    },
}

local CategoryMeta = {
    ["Home"]        = { Display = "NORMAL FARM", Desc = "Auto farm levels, bosses, items ...", Icon = Tokens.Assets.IconFarm,     Order = 10 },
    ["Info"]        = { Display = "INFO",        Desc = "Version, monitor & modules",          Icon = Tokens.Assets.IconConfig,   Order = 15 },
    ["Stats"]       = { Display = "STATS & ESP", Desc = "ESP Global & stat points",            Icon = Tokens.Assets.IconMisc,     Order = 20 },
    ["Status"]      = { Display = "STATUS",      Desc = "Boss status & world radar",           Icon = Tokens.Assets.IconSea3,     Order = 30 },
    ["Sea Event"]   = { Display = "SEA EVENT",   Desc = "Boats, crew, Sea Beasts & Map 3D",    Icon = Tokens.Assets.IconSeaEvent, Order = 35 },
    ["Events"]      = { Display = "EVENTS",      Desc = "Christmas 2026, gifts & Krampus",     Icon = Tokens.Assets.IconEvent,    Order = 37 },
    ["Tree Farm"]   = { Display = "TREE FARM",   Desc = "Auto planks & Skull Guitar",          Icon = Tokens.Assets.IconSea2,     Order = 39 },
    ["Shop"]        = { Display = "SHOP",        Desc = "Haki, styles, swords & guns",         Icon = Tokens.Assets.IconConfig,   Order = 40 },
    ["Quest Farm"]  = { Display = "QUEST FARM",  Desc = "Horned Man, Citizen & quests",        Icon = Tokens.Assets.IconRace,     Order = 50 },
    ["Teleport"]    = { Display = "TELEPORT",    Desc = "Portals, submarine & islands",        Icon = Tokens.Assets.IconSea1,     Order = 60 },
    ["Combat PvP"]  = { Display = "PLAYERS",     Desc = "PvP tools & utilities",               Icon = Tokens.Assets.IconPlayers,  Order = 70 },
    ["Server Hop"]  = { Display = "SERVER HOP",  Desc = "Server finder & hop tools",           Icon = Tokens.Assets.IconSea2,     Order = 80 },
    ["Misc"]        = { Display = "MISC",        Desc = "Speed, NoClip & movement",            Icon = Tokens.Assets.IconSetting,  Order = 90 },
}

-- Short punchy titles + concise descriptions + icons for MINI_PAGES section cards
local SectionMeta = {
    ["Main Farm"]                        = { Title = "MAIN FARM",      Desc = "Level, nearest & bones farm",     Icon = Tokens.Assets.IconFarm,     Sync = true },
    ["Skills Settings"]                  = { Title = "SKILLS",         Desc = "Auto skill delays & keys",        Icon = Tokens.Assets.IconConfig },
    ["Boss Hunter"]                      = { Title = "BOSS HUNTER",    Desc = "Target bosses & live timers",     Icon = Tokens.Assets.IconSea3,     Sync = true },
    ["Tyrant & Special Farm"]            = { Title = "SPECIAL FARM",   Desc = "Tyrant, Dough King & Katakuri",   Icon = Tokens.Assets.IconEvent,    Sync = true },
    ["Distribute Stats"]                 = { Title = "AUTO STATS",     Desc = "Auto assign stat points",         Icon = Tokens.Assets.IconConfig },
    ["ESP Global - Radar y Principales"] = { Title = "ESP RADAR",      Desc = "Players, bosses & boats",         Icon = Tokens.Assets.IconMisc,     Sync = true },
    ["ESP Global - Mundo, Mobs y Frutas"]= { Title = "ESP WORLD",      Desc = "Mobs, NPCs, fruits & chests",     Icon = Tokens.Assets.IconSea1,     Sync = true },
    ["ESP Global - Visual y Filtros"]    = { Title = "ESP VISUALS",    Desc = "2D boxes, HUD & distances",       Icon = Tokens.Assets.IconSetting },
    ["Radar e Intel"]                    = { Title = "SEA RADAR",      Desc = "Danger zone, fog & alerts",       Icon = Tokens.Assets.IconSea3,     Sync = true },
    ["Barco y Piloto"]                   = { Title = "AUTO SAIL",      Desc = "Boat driving, boost & Map 3D",    Icon = Tokens.Assets.IconSeaEvent, Sync = true },
    ["Tripulacion y Barcos"]             = { Title = "CREW & BOATS",   Desc = "Allies, boat picker & deck",      Icon = Tokens.Assets.IconPlayers },
    ["Combate Marino"]                   = { Title = "SEA COMBAT",     Desc = "Terrorshark, SB & ships",         Icon = Tokens.Assets.IconFarm,     Sync = true },
    ["Islas"]                            = { Title = "SEA ISLANDS",    Desc = "Mirage, Kitsune & Prehistoric",   Icon = Tokens.Assets.IconSea2 },
    ["Leviathan"]                        = { Title = "LEVIATHAN",      Desc = "Spy, Frozen Dimension & hunt",    Icon = Tokens.Assets.IconRace },
    ["Shipwright y Chef"]                = { Title = "SHIPWRIGHT",     Desc = "Auto repair & chef platters",     Icon = Tokens.Assets.IconConfig },
    ["Pesca y Ajustes"]                  = { Title = "FISHING",        Desc = "Auto fish & sell catches",        Icon = Tokens.Assets.IconMisc },
    ["Navidad 2026 - Radar"]             = { Title = "EVENT RADAR",    Desc = "Timers, candies & status",        Icon = Tokens.Assets.IconEvent },
    ["Teleports Oficiales (Navidad)"]    = { Title = "SANTA TELEPORT", Desc = "Sleigh TP & event spots",         Icon = Tokens.Assets.IconSea1 },
    ["Auto Farm Navidad 2026"]           = { Title = "CHRISTMAS FARM", Desc = "Gift boxes, chimneys & mobs",     Icon = Tokens.Assets.IconFarm,     Sync = true },
    ["Regalo Gigante & Krampus Boss"]    = { Title = "KRAMPUS BOSS",   Desc = "Giant present & Krampus raid",    Icon = Tokens.Assets.IconSea3,     Sync = true },
    ["Tienda Candy (Navidad)"]           = { Title = "CANDY SHOP",     Desc = "Buy Christmas event items",       Icon = Tokens.Assets.IconConfig },
    ["Festive Gacha (Winter 2026)"]      = { Title = "FESTIVE GACHA",  Desc = "Auto roll winter gacha",          Icon = Tokens.Assets.IconEvent },
    ["ESP Mapa Completo (Navidad)"]      = { Title = "CHRISTMAS ESP",  Desc = "Boxes, chimneys & drops",         Icon = Tokens.Assets.IconMisc,     Sync = true },
    ["Version y Sistema"]                = { Title = "VERSION",        Desc = "Build, modules & updates",        Icon = Tokens.Assets.IconConfig },
    ["Monitor en Vivo"]                  = { Title = "LIVE MONITOR",   Desc = "Active features & telemetry",     Icon = Tokens.Assets.IconMisc },
    ["Debug Overlay"]                    = { Title = "DEBUG OVERLAY",  Desc = "Add or remove debug rows",        Icon = Tokens.Assets.IconSetting, Sync = true },
    ["Hub Config"]                       = { Title = "HUB CONFIG",     Desc = "Auto-save & restore settings",    Icon = Tokens.Assets.IconConfig, Sync = true },
    ["Server Hop"]                       = { Title = "SERVER HOP",     Desc = "Low pop, region, JobId & rejoin", Icon = Tokens.Assets.IconSea2 },
    ["Sea Travel"]                       = { Title = "SEA TRAVEL",     Desc = "Switch between Sea 1, 2 and 3",   Icon = Tokens.Assets.IconSea1 },
    ["Movement"]                         = { Title = "MOVEMENT",       Desc = "Speed, jump, NoClip & water",     Icon = Tokens.Assets.IconRace,     Sync = true },
    ["FPS & Visuals"]                    = { Title = "FPS & VISUALS",  Desc = "Potato boost, fog & AFK screen",  Icon = Tokens.Assets.IconSetting,  Sync = true },
    ["Account & Codes"]                  = { Title = "ACCOUNT & TOOLS",Desc = "Team switch, Anti-AFK & rejoin",  Icon = Tokens.Assets.IconPlayers },
    ["Codes Redeemer"]                   = { Title = "CODES",          Desc = "EXP, Beli, Frag, Reset & scan",   Icon = Tokens.Assets.IconEvent,    Sync = true },
    ["Alerts & Webhook"]                 = { Title = "ALERTS & HOOK",  Desc = "Timers, stock & Discord alerts",  Icon = Tokens.Assets.IconEvent,    Sync = true },
    ["CHRISTMAS 2026"]                   = { Title = "CHRISTMAS 2026", Desc = "Gifts, chimneys, Santa & Krampus",Icon = Tokens.Assets.IconEvent },
    ["Boss Status"]                      = { Title = "BOSS STATUS",    Desc = "Live world boss respawn radar",   Icon = Tokens.Assets.IconSea3 },
    ["Event Radar"]                      = { Title = "EVENT RADAR",    Desc = "Mirage, Moon & special spawns",   Icon = Tokens.Assets.IconEvent },
    ["Misiones Sea 3"]                   = { Title = "SEA 3 QUESTS",   Desc = "Horned Man & Citizen quests",     Icon = Tokens.Assets.IconRace,     Sync = true },
    ["Special Events"]                   = { Title = "SPECIAL EVENTS", Desc = "Elite, Indra & Cake Prince",      Icon = Tokens.Assets.IconEvent,    Sync = true },
    ["Cazador de Jefes (Sea 2)"]         = { Title = "BOSS HUNTER S2", Desc = "Target Sea 2 bosses & timers",    Icon = Tokens.Assets.IconSea2,     Sync = true },
    ["Eventos Especiales (Sea 2)"]       = { Title = "SEA 2 EVENTS",   Desc = "Factory, Bartilo & Race V2",      Icon = Tokens.Assets.IconEvent,    Sync = true },
    ["Tree Farm"]                        = { Title = "TREE FARM",      Desc = "Auto farm wood & planks",         Icon = Tokens.Assets.IconSea2,     Sync = true },
    ["Armas y Ajustes"]                  = { Title = "TREE CONFIG",    Desc = "Skull Guitar & fallback gear",    Icon = Tokens.Assets.IconConfig },
    ["Abilities"]                        = { Title = "ABILITIES",      Desc = "Geppo, Buso, Soru & Ken",         Icon = Tokens.Assets.IconRace },
    ["Fighting Styles"]                  = { Title = "STYLES",         Desc = "Melee fighting styles",           Icon = Tokens.Assets.IconFarm },
    ["Swords"]                           = { Title = "SWORDS",         Desc = "Buy swords from dealers",         Icon = Tokens.Assets.IconPlayers },
    ["Guns"]                             = { Title = "GUNS",           Desc = "Buy guns from dealers",           Icon = Tokens.Assets.IconSetting },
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
        make("UIGradient", { Color = fillSeq, Rotation = fillRot or -90 }, g)
    end
    if strokeSeq then
        local st = make("UIStroke", {
            Color = Color3.fromRGB(255, 255, 255),
            Thickness = strokeThick or 2,
            Transparency = 0,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
            LineJoinMode = Enum.LineJoinMode.Round,
        }, g)
        make("UIGradient", { Color = strokeSeq, Rotation = strokeRot or -85 }, st)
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

local function makeDraggable(guiObj, connections, handleObj, onDragEnd)
    local trigger = handleObj or guiObj
    local dragging = false
    local moved = false
    local dragStart, startPos, dragInput

    table.insert(connections, trigger.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            moved = false
            dragStart = input.Position
            startPos = guiObj.Position
            local connEnd
            connEnd = input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    dragging = false
                    if connEnd then connEnd:Disconnect() end
                    if moved and onDragEnd then
                        pcall(onDragEnd, guiObj.Position)
                    end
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
            if delta.Magnitude > 2 then moved = true end
            guiObj.Position = UDim2.new(
                startPos.X.Scale, startPos.X.Offset + delta.X,
                startPos.Y.Scale, startPos.Y.Offset + delta.Y
            )
        end
    end))
end

local function buildPolarWordmark(parent, pos, size, zIndex, anchorPoint)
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
        FontFace = Tokens.Fonts.HeavyItalic,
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
        FontFace = Tokens.Fonts.HeavyItalic,
        TextColor3 = Tokens.Palette.TextWhite,
        TextScaled = true,
        TextXAlignment = Enum.TextXAlignment.Right,
        ZIndex = 2,
    }, holder)
    addTextLimit(leftMain, 10, 56)
    make("UIStroke", { Color = Color3.fromRGB(255, 255, 255), Thickness = 0.8, Transparency = 0.55 }, leftMain)

    local rightMain = make("TextLabel", {
        Name = "RightMain",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0.61, 0, 0.48, 0),
        Size = UDim2.new(0.39, 0, 0.88, 0),
        BackgroundTransparency = 1,
        Text = Tokens.Brand.WordRight,
        FontFace = Tokens.Fonts.HeavyItalic,
        TextColor3 = Color3.fromRGB(36, 8, 14),
        TextScaled = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 2,
    }, holder)
    addTextLimit(rightMain, 10, 56)
    make("UIStroke", { Color = Tokens.Palette.AccentBright, Thickness = 2.2, Transparency = 0.05 }, rightMain)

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
        Size = onDeepSearch and UDim2.new(0.72, 0, 0.58, 0) or UDim2.new(1, 0, 0.80, 0),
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
    addTextLimit(tb, 9, onDeepSearch and 24 or 16)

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

    if onClick then
        btn.MouseButton1Click:Connect(function()
            if type(PolarUI.SafeCall) == "function" then
                PolarUI.SafeCall("ReturnButton", onClick)
            else
                onClick()
            end
        end)
    end
    return btn
end

-- ==============================================================================
-- 4. LIVE POLAR HUB ENGINE BRIDGES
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
        if hum and hum.PlatformStand then hum.PlatformStand = false end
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
-- 5. COMPATIBILITY METHODS & NOTIFICATION DISPATCHER
-- ==============================================================================
local _activeWindow = nil
local _uiErrLastToast = {}
PolarUI.UIErrorCount = 0
PolarUI.LastUIError = nil

local function safeUICall(source, fn, ...)
    if type(fn) ~= "function" then return false end
    local args = table.pack(...)
    local ok, res = xpcall(function()
        return fn(table.unpack(args, 1, args.n))
    end, function(err)
        local msg = tostring(err)
        if debug and type(debug.traceback) == "function" then
            return msg .. "\n" .. debug.traceback("", 2)
        end
        return msg
    end)
    if not ok then
        PolarUI.UIErrorCount = (PolarUI.UIErrorCount or 0) + 1
        local firstLine = tostring(res):match("^([^\n]+)") or tostring(res)
        PolarUI.LastUIError = { source = tostring(source), message = firstLine, time = os.date("%H:%M:%S") }
        warn("[PolarUI V4 Error] [" .. tostring(source) .. "] " .. tostring(res))
        pcall(function()
            local P = getPolarGlobal()
            if P and P.Diagnostics and type(P.Diagnostics.LogError) == "function" then
                P.Diagnostics:LogError("UI:" .. tostring(source), firstLine)
            end
        end)
        local now = os.clock()
        if (now - (_uiErrLastToast[source] or 0)) > 2.5 then
            _uiErrLastToast[source] = now
            pcall(function()
                PolarUI:Notify({
                    Title = "UI Error (" .. tostring(source) .. ")",
                    Content = firstLine:sub(1, 90),
                    Duration = 4,
                })
            end)
        end
        return false, firstLine
    end
    return true, res
end
PolarUI.SafeCall = safeUICall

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
    local favoriteEntries = {}
    local alive = true
    local WindowObj = nil -- Forward-declared so all navigation closures capture the local table (never nil global!)

    -- Global Auto-Save Config (PolarHubConfig.json via config.SaveFolder)
    local saveFile = (type(config.SaveFolder) == "string" and config.SaveFolder ~= "" and config.SaveFolder) or "PolarHubConfig.json"
    local cfgState = {
        _version = 1,
        meta = {
            autoSave = true,
            autoLoad = true,
            restoreFarm = false,
            positions = {},
            favorites = {},
        },
        controls = {},
    }
    local function udim2ToArr(u)
        if typeof(u) ~= "UDim2" then return nil end
        return { u.X.Scale, u.X.Offset, u.Y.Scale, u.Y.Offset }
    end
    local function arrToUdim2(a)
        if type(a) ~= "table" or #a ~= 4 then return nil end
        for i = 1, 4 do
            if type(a[i]) ~= "number" or a[i] ~= a[i] then return nil end
        end
        return UDim2.new(a[1], a[2], a[3], a[4])
    end
    local function loadConfigFile()
        if type(isfile) ~= "function" or type(readfile) ~= "function" then return end
        local okE, exists = pcall(isfile, saveFile)
        if not okE or not exists then return end
        local okR, raw = pcall(readfile, saveFile)
        if not okR or type(raw) ~= "string" or #raw < 2 then return end
        local okJ, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
        if not okJ or type(decoded) ~= "table" then return end
        if type(decoded.meta) == "table" then
            if type(decoded.meta.autoSave) == "boolean" then cfgState.meta.autoSave = decoded.meta.autoSave end
            if type(decoded.meta.autoLoad) == "boolean" then cfgState.meta.autoLoad = decoded.meta.autoLoad end
            if type(decoded.meta.restoreFarm) == "boolean" then cfgState.meta.restoreFarm = decoded.meta.restoreFarm end
            if type(decoded.meta.positions) == "table" then cfgState.meta.positions = decoded.meta.positions end
            if type(decoded.meta.favorites) == "table" then cfgState.meta.favorites = decoded.meta.favorites end
        end
        if type(decoded.controls) == "table" then
            cfgState.controls = decoded.controls
        end
    end
    loadConfigFile()

    local _savePending = false
    local _saveToken = 0
    local function writeConfigNow()
        if type(writefile) ~= "function" then return false end
        local okW = pcall(function()
            writefile(saveFile, HttpService:JSONEncode(cfgState))
        end)
        return okW
    end
    local function scheduleConfigSave(immediate)
        if not immediate and cfgState.meta.autoSave == false then return end
        if immediate then
            _saveToken += 1
            _savePending = false
            return writeConfigNow()
        end
        if _savePending then return end
        _savePending = true
        _saveToken += 1
        local myTok = _saveToken
        task.delay(0.6, function()
            if _saveToken ~= myTok then return end
            _savePending = false
            if cfgState.meta.autoSave ~= false then
                writeConfigNow()
            end
        end)
    end
    local function applySavedPosition(slot, guiObj)
        if cfgState.meta.autoLoad == false or not guiObj then return end
        local u = arrToUdim2(cfgState.meta.positions and cfgState.meta.positions[slot])
        if u then
            guiObj.Position = u
        end
    end
    local function savePosition(slot, posUdim)
        if not slot or typeof(posUdim) ~= "UDim2" then return end
        cfgState.meta.positions = cfgState.meta.positions or {}
        cfgState.meta.positions[slot] = udim2ToArr(posUdim)
        scheduleConfigSave(false)
    end
    local _FARM_ACTION_PATTERNS = {
        "auto farm", "auto quest", "auto boss", "auto all boss", "auto bone",
        "auto spin", "auto try luck", "auto chest", "auto mastery", "auto horned",
        "auto citizen", "auto elite", "auto rip", "auto dough", "auto katakuri",
        "auto cake", "auto tyrant", "auto saber", "auto mob", "auto bartilo",
        "auto alchemist", "auto factory", "auto sail", "auto hunt", "auto fish",
        "auto gift", "auto chimney", "auto candy", "auto giant", "auto krampus",
        "auto tree", "auto buy", "auto collect", "auto prehistoric", "auto azure",
        "auto dig", "fast attack", "auto sell", "auto raid", "auto mirage",
        "auto kitsune", "auto leviathan", "auto ship", "auto repair",
    }
    local function isExcludedConfigSection(secName)
        return secName == "Debug Overlay" or secName == "Hub Config"
    end
    local function isFarmActionToggle(rawName)
        local nl = string.lower(tostring(rawName or ""))
        for _, pat in ipairs(_FARM_ACTION_PATTERNS) do
            if string.find(nl, pat, 1, true) then
                return true
            end
        end
        return false
    end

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
        Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0.9) }),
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
    buildPolarWordmark(topBar, UDim2.new(0.055, 0, 0.52, 0), UDim2.new(0.185, 0, 0.58, 0), 2, Vector2.new(0, 0.5))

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

    makeDraggable(mainUI, connections, topBar, function(pos) savePosition("MainUI", pos) end)
    applySavedPosition("MainUI", mainUI)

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
        if instant then apply(); return end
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
                PolarUI:Notify({ Title = "Polar Hub", Content = "Repo link copied.", Duration = 2.5 })
            end
        end)
    end

    -- Borderless Floating Hero Artwork (100% SourceSansPro)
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
        Text = "#1 FREE HUB",
        FontFace = Tokens.Fonts.HeavyItalic,
        TextColor3 = Tokens.Palette.AccentBright,
        TextScaled = true,
        ZIndex = 3,
    }, banner)
    addTextLimit(bTopTag, 9, 20)
    make("UIStroke", { Color = Color3.fromRGB(255, 255, 255), Thickness = 0.8, Transparency = 0.72 }, bTopTag)

    local bYear = make("TextLabel", {
        Name = "YearStamp",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.06, 0, 0.34, 0),
        Size = UDim2.new(0.32, 0, 0.12, 0),
        BackgroundTransparency = 1,
        Rotation = -90,
        Text = "2026",
        FontFace = Tokens.Fonts.Heavy,
        TextColor3 = Color3.fromRGB(26, 16, 18),
        TextScaled = true,
        ZIndex = 3,
    }, banner)
    addTextLimit(bYear, 9, 20)
    make("UIStroke", { Color = Tokens.Palette.TextWhite, Thickness = 1.6, Transparency = 0.08 }, bYear)

    local heroPolarShadow = make("TextLabel", {
        Name = "HeroPolarShadow",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0.11, 2, 0.33, 3),
        Size = UDim2.new(0.53, 0, 0.34, 0),
        BackgroundTransparency = 1,
        Text = "POLAR",
        FontFace = Tokens.Fonts.HeavyItalic,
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
        FontFace = Tokens.Fonts.HeavyItalic,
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
        FontFace = Tokens.Fonts.HeavyItalic,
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
        Text = "UPDATE",
        FontFace = Tokens.Fonts.Heavy,
        TextColor3 = Tokens.Palette.TextWhite,
        TextScaled = true,
        ZIndex = 3,
    }, banner)
    addTextLimit(bUpdate, 10, 26)

    local bVer = make("TextLabel", {
        Name = "VersionWord",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.74, 0, 0.74, 0),
        Size = UDim2.new(0.50, 0, 0.26, 0),
        BackgroundTransparency = 1,
        Text = "V4.0",
        FontFace = Tokens.Fonts.HeavyItalic,
        TextColor3 = Color3.fromRGB(40, 8, 14),
        TextScaled = true,
        ZIndex = 3,
    }, banner)
    addTextLimit(bVer, 14, 54)
    make("UIStroke", { Color = Tokens.Palette.AccentBright, Thickness = 2.6, Transparency = 0.04 }, bVer)

    local verTagInit = (getgenv and getgenv().PolarVersion and getgenv().PolarVersion.Tag) or "v1.5.5"
    local bFast = make("TextLabel", {
        Name = "SpeedTag",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.74, 0, 0.92, 0),
        Size = UDim2.new(0.48, 0, 0.13, 0),
        BackgroundTransparency = 1,
        Text = "X10 FASTER",
        FontFace = Tokens.Fonts.HeavyItalic,
        TextColor3 = Tokens.Palette.TextWhite,
        TextScaled = true,
        ZIndex = 3,
    }, banner)
    addTextLimit(bFast, 9, 22)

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
        Text = "No favorites yet - tap ★ on any sub-page.",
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
    -- C. TRUE 3-LEVEL PAGES_TAB (MAIN_PAGES -> MINI_PAGES -> CONFIG_PAGES)
    -- --------------------------------------------------------------------------
    local mainPagesView = make("Frame", { Name = "MAIN_PAGES", Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Visible = true }, pagesTab)
    local miniHost = make("Frame", { Name = "MINI_PAGES", Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Visible = false }, pagesTab)
    local configHost = make("Frame", { Name = "CONFIG_PAGES", Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Visible = false }, pagesTab)

    -- Global Deep Search Overlay
    local deepSearch = make("Frame", {
        Name = "DEEP_SEARCH",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0.34, 0),
        Size = UDim2.new(0.89, 0, 0.60, 0),
        BackgroundColor3 = Tokens.Palette.BgCard,
        BackgroundTransparency = 0.08,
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
        PlaceholderText = "Filter results...",
        PlaceholderColor3 = Tokens.Palette.Placeholder,
        FontFace = Tokens.Fonts.SemiBoldItalic,
        TextColor3 = Tokens.Palette.TextWhite,
        TextSize = 15,
        ClearTextOnFocus = false,
        ZIndex = 23,
    }, deepSearch)
    make("UICorner", { CornerRadius = UDim.new(0, 4) }, dsFilter)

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
        TextSize = 14,
        ZIndex = 23,
    }, deepSearch)
    make("UICorner", { CornerRadius = UDim.new(0, 4) }, dsClose)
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
                local hay = string.lower((entry.RawName or entry.Name or "") .. " " .. (entry.Name or "") .. " " .. (entry.TabTitle or "") .. " " .. (entry.SectionTitle or ""))
                if q == "" or string.find(hay, q, 1, true) then
                    matches += 1
                    if matches <= 80 then
                        local rb = make("TextButton", {
                            Size = UDim2.new(1, -6, 0, 30),
                            BackgroundColor3 = Color3.fromRGB(28, 16, 20),
                            BackgroundTransparency = 0.2,
                            AutoButtonColor = false,
                            Text = string.format("  [%s]  %s", tostring(entry.SectionTitle or entry.TabTitle or "Page"), tostring(entry.Name or "")),
                            FontFace = Tokens.Fonts.SemiBold,
                            TextColor3 = Tokens.Palette.TextWhite,
                            TextSize = 15,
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
                Size = UDim2.new(0.005, 0, 0.9, 0),
                BackgroundColor3 = Color3.fromRGB(255, 255, 255),
                BorderSizePixel = 0,
                ZIndex = 2,
            }, sec)
            make("UIGradient", { Color = Tokens.Gradients.SplitDivider, Rotation = 90 }, divider)
        end

        local sc = make("ScrollingFrame", {
            Name = "ScrollingFrame",
            Position = UDim2.new(0.02167, 0, 0.05373, 0),
            Size = UDim2.new(0.96532, 0, 0.94627, 0),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ScrollBarThickness = 0,
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            CanvasSize = UDim2.new(0, 0, 0, 0),
            ZIndex = 4,
        }, sec)
        return sec, sc
    end

    -- LEVEL 1: MAIN_PAGES search + 2-column category grid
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

    -- LEVEL 2: MINI_PAGES header (SearchBox + Return -> MAIN_PAGES)
    local activeMiniTab = nil
    local miniSearchTb
    _, miniSearchTb = buildSearchBox(miniHost, UDim2.new(0.055, 0, 0.179, 0), UDim2.new(0.78668, 0, 0.1161, 0), function(txt)
        if not activeMiniTab or not activeMiniTab.MiniScroll then return end
        local q = string.lower(txt or "")
        for _, ch in ipairs(activeMiniTab.MiniScroll:GetChildren()) do
            if ch:IsA("TextButton") then
                local ttl = ch:FindFirstChild("Title")
                local dsc = ch:FindFirstChild("Desc")
                ch.Visible = (q == "")
                    or (ttl and string.find(string.lower(ttl.Text), q, 1, true) ~= nil)
                    or (dsc and string.find(string.lower(dsc.Text), q, 1, true) ~= nil)
            end
        end
    end, function()
        dsFilter.Text = miniSearchTb.Text
        runDeepSearch(miniSearchTb.Text)
    end)
    local function hasVisiblePrefix(container, prefix)
        if not container then return false end
        for _, ch in ipairs(container:GetChildren()) do
            if ch:IsA("Frame") and ch.Name:sub(1, #prefix) == prefix and ch.Visible then
                return true
            end
        end
        return false
    end

    local function recoverIfBlank(source)
        if not pagesTab.Visible then return end
        local validConfig = configHost.Visible and hasVisiblePrefix(configHost, "CfgBox_")
        local validMini = miniHost.Visible and hasVisiblePrefix(miniHost, "MINI_")
        local validMain = mainPagesView.Visible
        if not (validConfig or validMini or validMain) then
            configHost.Visible = false
            miniHost.Visible = false
            mainPagesView.Visible = true
            warn("[PolarUI V4 Guard] Recovered blank page after: " .. tostring(source))
        end
    end

    local function navigateBackFromMini()
        deepSearch.Visible = false
        miniSearchTb.Text = ""
        local w = WindowObj or _activeWindow
        local parent = activeMiniTab and activeMiniTab.ParentTab or nil
        if w and parent and parent.Alive ~= false and parent.MiniBox and parent.MiniBox.Parent then
            w:_OpenTab(parent)
        else
            miniHost.Visible = false
            configHost.Visible = false
            mainPagesView.Visible = true
        end
        recoverIfBlank("MiniReturn")
    end

    buildReturnButton(miniHost, navigateBackFromMini)

    -- LEVEL 3: CONFIG_PAGES header (SearchBox + Return -> MINI_PAGES or MAIN_PAGES)
    local activeConfigSec = nil
    local cfgSearchTb
    _, cfgSearchTb = buildSearchBox(configHost, UDim2.new(0.055, 0, 0.179, 0), UDim2.new(0.78668, 0, 0.1161, 0), function(txt)
        if not activeConfigSec then return end
        local q = string.lower(txt or "")
        for _, col in ipairs({ activeConfigSec.Tab1, activeConfigSec.Tab2 }) do
            if col then
                for _, ctrl in ipairs(col:GetChildren()) do
                    if ctrl:IsA("GuiObject") then
                        local tl = ctrl:FindFirstChild("Title", true)
                        local hit = (q == "") or string.find(string.lower(ctrl.Name), q, 1, true) ~= nil
                            or (tl and tl:IsA("TextLabel") and string.find(string.lower(tl.Text), q, 1, true) ~= nil)
                        ctrl.Visible = hit
                    end
                end
            end
        end
    end, function()
        dsFilter.Text = cfgSearchTb.Text
        runDeepSearch(cfgSearchTb.Text)
    end)
    local function navigateBackFromConfig()
        deepSearch.Visible = false
        configHost.Visible = false
        cfgSearchTb.Text = ""
        local w = WindowObj or _activeWindow
        local parent = activeConfigSec and activeConfigSec.ParentTab or nil
        if w and parent and parent.Alive ~= false and parent.MiniBox and parent.MiniBox.Parent
            and (parent:_ActiveSectionCount() > 1 or parent.ParentTab ~= nil)
        then
            w:_OpenTab(parent)
        else
            miniHost.Visible = false
            mainPagesView.Visible = true
        end
        recoverIfBlank("ConfigReturn")
    end

    buildReturnButton(configHost, navigateBackFromConfig)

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
            PolarUI:Notify({ Title = "Polar Hub", Content = "GitHub link copied.", Duration = 2.5 })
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
    for _, line in ipairs({ "Polar - Lead Developer", "Polar Hub Engine • UI V4 • Update 31" }) do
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
    -- E. NOTIFICATION_ZONE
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
            Size = UDim2.new(0, 248, 0, hasBtns and 96 or 72),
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
            Position = UDim2.new(0, textX, 0, 7),
            Size = UDim2.new(1, -(textX + 10), 0, 20),
            BackgroundTransparency = 1,
            RichText = true,
            Text = tostring(titleText or "Polar Hub"),
            FontFace = Tokens.Fonts.Bold,
            TextColor3 = Tokens.Palette.TextWhite,
            TextSize = 15,
            TextTruncate = Enum.TextTruncate.AtEnd,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 2,
        }, card)

        make("TextLabel", {
            Position = UDim2.new(0, textX, 0, 27),
            Size = UDim2.new(1, -(textX + 10), 0, hasBtns and 28 or 34),
            BackgroundTransparency = 1,
            RichText = true,
            Text = tostring(subtitleText or ""),
            FontFace = Tokens.Fonts.SemiBold,
            TextColor3 = Tokens.Palette.TextLight,
            TextTransparency = 0.15,
            TextSize = 13,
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
            tw.Completed:Connect(function() if wrap and wrap.Parent then wrap:Destroy() end end)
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
                TextSize = 13,
                ZIndex = 3,
            }, card)
            make("UICorner", { CornerRadius = UDim.new(0, 6) }, yb)
            yb.MouseButton1Click:Connect(function() dismiss(); if onAccept then pcall(onAccept) end end)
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
                TextSize = 13,
                ZIndex = 3,
            }, card)
            make("UICorner", { CornerRadius = UDim.new(0, 6) }, nb)
            make("UIStroke", { Color = Tokens.Palette.AccentStroke, Thickness = 1.5, Transparency = 0.25, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, nb)
            nb.MouseButton1Click:Connect(function() dismiss(); if onDecline then pcall(onDecline) end end)
        end

        TweenService:Create(card, TweenInfo.new(0.18), { GroupTransparency = 0 }):Play()
        local dur = math.max(1.5, tonumber(duration) or 4)
        TweenService:Create(cdFill, TweenInfo.new(dur, Enum.EasingStyle.Linear), { Size = UDim2.new(0, 0, 1, 0) }):Play()
        task.delay(dur, dismiss)
        return { Dismiss = dismiss, Instance = wrap }
    end

    -- --------------------------------------------------------------------------
    -- F. FLOATING ORBS (TOGGLE_APPEARANCE + STOP TWEEN)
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
                Position = UDim2.new(0.5, 0, 0.5, 0),
                Size = UDim2.new(0.84, 0, 0.84, 0),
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
                FontFace = Tokens.Fonts.Heavy,
                TextColor3 = Tokens.Palette.TextWhite,
                TextScaled = true,
                TextWrapped = true,
                ZIndex = 3,
            }, orb)
            addTextLimit(lbl, 9, 16)
        end

        local clickBtn = make("TextButton", { Name = "Hitbox", Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Text = "", ZIndex = 4 }, orb)
        local draggingOrb = false
        local orbMoved = false
        local dragStartPos, orbStartPos, dragTrackInput

        table.insert(connections, clickBtn.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                draggingOrb = true
                orbMoved = false
                dragStartPos = input.Position
                orbStartPos = orb.Position
                local endConn
                endConn = input.Changed:Connect(function()
                    if input.UserInputState == Enum.UserInputState.End then
                        draggingOrb = false
                        if endConn then endConn:Disconnect() end
                        if orbMoved then
                            savePosition(orb.Name, orb.Position)
                        end
                    end
                end)
            end
        end))

        table.insert(connections, clickBtn.InputChanged:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
                dragTrackInput = input
            end
        end))

        table.insert(connections, UserInputService.InputChanged:Connect(function(input)
            if draggingOrb and (input == dragTrackInput or input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                local delta = input.Position - dragStartPos
                if delta.Magnitude > 8 then
                    orbMoved = true
                end
                if orbMoved then
                    orb.Position = UDim2.new(
                        orbStartPos.X.Scale, orbStartPos.X.Offset + delta.X,
                        orbStartPos.Y.Scale, orbStartPos.Y.Offset + delta.Y
                    )
                end
            end
        end))

        clickBtn.MouseButton1Click:Connect(function()
            if orbMoved then
                orbMoved = false
                return
            end
            if onClick then pcall(onClick) end
        end)

        return orb, ringGrad
    end

    local toggleOrb, ringGrad1 = buildFloatingOrb("TOGGLE_APPEARANCE", UDim2.new(0.188, 0, 0.30, 0), "POLAR", true, function()
        mainUI.Visible = not mainUI.Visible
    end)
    applySavedPosition("TOGGLE_APPEARANCE", toggleOrb)
    local stopOrb, ringGrad2 = buildFloatingOrb("StopTweenButton", UDim2.new(0.13, 0, 0.25, 0), "STOP\nTWEEN", false, function()
        executeRealStopTween()
        pushNotification("Stop Tween", "Tween stopped.", nil, nil, 2.5)
    end)
    applySavedPosition("StopTweenButton", stopOrb)

    table.insert(connections, RunService.RenderStepped:Connect(function(dt)
        local r = (ringGrad1.Rotation + dt * 65) % 360
        ringGrad1.Rotation = r
        ringGrad2.Rotation = -r
    end))

    table.insert(connections, UserInputService.InputBegan:Connect(function(input, gp)
        if gp then return end
        if input.KeyCode == Enum.KeyCode.RightControl then
            mainUI.Visible = not mainUI.Visible
        end
    end))

    -- --------------------------------------------------------------------------
    -- G. POLAR_FARM_DETAILS MODAL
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
        TextSize = 18,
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
        TextSize = 15,
        ZIndex = 1007,
    }, fmTop)
    make("UICorner", { CornerRadius = UDim.new(0, 4) }, fmClose)
    fmClose.MouseButton1Click:Connect(function() farmModal.Visible = false end)
    makeDraggable(farmModal, connections, fmTop, function(pos) savePosition("FarmDetails", pos) end)
    applySavedPosition("FarmDetails", farmModal)

    make("TextLabel", {
        Position = UDim2.new(0, 12, 0, 36),
        Size = UDim2.new(1, -24, 0, 18),
        BackgroundTransparency = 1,
        RichText = true,
        Text = '<font color="#39d353">RUNNING</font>  |  <font color="#e3b341">MODULES</font>  |  <font color="#f8042e">CONTROLS</font>',
        FontFace = Tokens.Fonts.SemiBold,
        TextColor3 = Color3.fromRGB(200, 200, 200),
        TextSize = 14,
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
            TextSize = 14,
            ZIndex = 1007,
        }, fmFooter)
        make("UICorner", { CornerRadius = UDim.new(0, 6) }, b)
        b.MouseButton1Click:Connect(function() pcall(onClick) end)
        return b
    end
    makeModalBtn("Stop All", 0, 0.44, Tokens.Palette.AccentBright, function()
        local P = getPolarGlobal()
        if P.Info and type(P.Info.StopAllActive) == "function" then P.Info.StopAllActive() else executeRealStopTween() end
        pushNotification("Polar Hub", "All features stopped.", nil, nil, 2.5)
    end)
    makeModalBtn("Purge Physics", 0.44, 0.28, Color3.fromRGB(48, 22, 28), function()
        local P = getPolarGlobal()
        if P.Diagnostics and type(P.Diagnostics.PurgeLeaks) == "function" then P.Diagnostics:PurgeLeaks() else executeRealStopTween() end
    end)
    makeModalBtn("Stop Tween", 0.72, 0.28, Color3.fromRGB(48, 22, 28), function()
        executeRealStopTween()
        pushNotification("Stop Tween", "Tween stopped.", nil, nil, 2)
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
                    Size = UDim2.new(1, -4, 0, 28),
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
                    TextSize = 13,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    ZIndex = 1008,
                }, row)
                make("TextLabel", {
                    Position = UDim2.new(0, 82, 0, 0),
                    Size = UDim2.new(1, -90, 1, 0),
                    BackgroundTransparency = 1,
                    Text = tostring(label),
                    FontFace = Tokens.Fonts.SemiBold,
                    TextColor3 = Tokens.Palette.TextWhite,
                    TextSize = 14,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                    ZIndex = 1008,
                }, row)
            end
        else
            make("TextLabel", {
                Size = UDim2.new(1, 0, 0, 34),
                BackgroundTransparency = 1,
                Text = "No farm feature enabled.",
                FontFace = Tokens.Fonts.SemiBold,
                TextColor3 = Tokens.Palette.TextMuted,
                TextSize = 15,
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
                Text = string.format('<font color="#e3b341">MODULES (%d/%d)</font>', mods.loaded or 0, mods.total or 0),
                FontFace = Tokens.Fonts.Bold,
                TextColor3 = Tokens.Palette.TextWhite,
                TextSize = 14,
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
                FontFace = Tokens.Fonts.SemiBold,
                TextColor3 = Tokens.Palette.TextLight,
                TextSize = 13,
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
    -- H. DEBUG_FRAME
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
        Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Tokens.Palette.AccentBright), ColorSequenceKeypoint.new(1, Tokens.Palette.AccentBright) }),
        Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.732), NumberSequenceKeypoint.new(0.536, 0.907), NumberSequenceKeypoint.new(1, 1) }),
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
        TextSize = 13,
        ZIndex = 3,
    }, dbgTop)
    make("UICorner", { CornerRadius = UDim.new(0, 4) }, detBtn)
    detBtn.MouseButton1Click:Connect(function()
        farmModal.Visible = not farmModal.Visible
        if farmModal.Visible then refreshFarmDetails() end
    end)
    makeDraggable(debugFrame, connections, dbgTop, function(pos) savePosition("DebugFrame", pos) end)
    applySavedPosition("DebugFrame", debugFrame)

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
        addTextLimit(row, 9, 15)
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

    addDebugRow("Active",         "Active: Idle", 2)
    addDebugRow("Perf",           "Fps: -- Ping: -- (0%CV)", 3)
    addDebugRow("SecretBoss",     "Secret Boss: None", 4)
    addDebugRow("CakeElite",      "Elite: None", 5)
    addDebugRow("SpecialIslands", "Islands: None", 6)
    addDebugRow("TimePlayed",     "Time Played: 00:00:00", 7)
    addDebugRow("ServerUptime",   "Server Uptime: 00:00:00", 8)
    addDebugRow("NextFruitSpawn", "Next Fruit Spawn: --:--:--", 9)
    addDebugRow("NextChestKey",   "Next Chest Key: --:--:--", 10)
    addDebugRow("NormalStock",    "Normal Stock: --:--:--", 11)
    addDebugRow("MirageStock",    "Mirage Stock: --:--:--", 12)
    addDebugRow("NextFullMoon",   "Next Full Moon: --", 13)
    addDebugRow("FruitSpawned",   "Fruit Spawned: None", 14)
    addDebugRow("Player",         "Lv.-- | $--", 15)
    addDebugRow("Zone",           "Zone: --", 16)
    addDebugRow("Sea",            detectSeaLabel() .. " | Players: --", 17)
    make("Frame", { Name = "AnchorEnd", Size = UDim2.new(0.83, 0, 0, 6), BackgroundTransparency = 1, LayoutOrder = 999 }, debugFrame)

    local fallbackDebugCfg = {
        ShowPanel = true,
        Active = true,
        Perf = true,
        Player = true,
        Zone = true,
        Sea = true,
        TimePlayed = true,
        FruitSpawned = true,
        ServerUptime = false,
        NextFullMoon = false,
        NextFruitSpawn = false,
        NextChestKey = false,
        NormalStock = false,
        MirageStock = false,
        SecretBoss = false,
        CakeElite = false,
        SpecialIslands = false,
    }

    local function getDebugCfg()
        local P = getPolarGlobal()
        local timers = P.Timers or (getgenv and getgenv().PolarTimers)
        if timers and type(timers.DebugConfig) == "table" then
            return timers.DebugConfig
        end
        return fallbackDebugCfg
    end

    local function isRowAllowedForSea(key)
        local sea = (detectSeaLabel() == "Sea 3" and 3) or (detectSeaLabel() == "Sea 2" and 2) or (detectSeaLabel() == "Sea 1" and 1) or 0
        if key == "MirageStock" or key == "CakeElite" or key == "SpecialIslands" then
            return sea == 3
        end
        if key == "NextChestKey" or key == "NextFullMoon" then
            return sea == 2 or sea == 3
        end
        return true
    end

    local function applyDebugVisibility()
        local cfg = getDebugCfg()
        local P = getPolarGlobal()
        local timers = P.Timers or (getgenv and getgenv().PolarTimers)
        debugFrame.Visible = (cfg.ShowPanel ~= false)
        for key, row in pairs(dbgRows) do
            local allowed
            if timers and type(timers.IsRowAllowedForSea) == "function" then
                allowed = timers.IsRowAllowedForSea(key)
            else
                allowed = isRowAllowedForSea(key)
            end
            row.Visible = (cfg[key] == true) and (allowed == true)
        end
    end
    applyDebugVisibility()

    local _timersHooked = false
    local function tryHookTimersConfig()
        if _timersHooked then return end
        local P = getPolarGlobal()
        local timers = P.Timers or (getgenv and getgenv().PolarTimers)
        if timers and type(timers.OnDebugConfigChanged) == "function" then
            _timersHooked = true
            timers.OnDebugConfigChanged(function()
                if isAlive() and mainScreen.Parent then
                    pcall(applyDebugVisibility)
                end
            end)
            pcall(applyDebugVisibility)
        end
    end
    tryHookTimersConfig()

    local startClock = (getgenv and tonumber(getgenv()._PolarClientJoinClock)) or os.clock()
    if getgenv and type(getgenv()._PolarClientJoinClock) ~= "number" then
        getgenv()._PolarClientJoinClock = startClock
    end
    local smoothedFps = 60
    table.insert(connections, RunService.RenderStepped:Connect(function(dt)
        if dt and dt > 0.0005 and dt < 1 then
            smoothedFps = smoothedFps * 0.92 + (1 / dt) * 0.08
        end
    end))

    task.spawn(function()
        local function fmtHMS(sec)
            sec = math.max(0, math.floor(sec))
            return string.format("%02d:%02d:%02d", math.floor(sec / 3600), math.floor((sec % 3600) / 60), sec % 60)
        end
        while isAlive() and mainScreen.Parent do
            pcall(function()
                tryHookTimersConfig()
                applyDebugVisibility()

                local P = getPolarGlobal()
                local ver = P.Version or (getgenv and getgenv().PolarVersion)
                if ver and ver.Tag then
                    dbgTitle.Text = string.format('POLAR <font color="#181818">DEBUG %s</font>', tostring(ver.Tag))
                end

                local cfg = getDebugCfg()
                local timers = P.Timers or (getgenv and getgenv().PolarTimers)

                if debugFrame.Visible then
                    if cfg.Active then
                        local activeStr = "Active: Idle"
                        if P.Info and type(P.Info.CollectActiveFeatures) == "function" then
                            local act = P.Info.CollectActiveFeatures()
                            if act and act.total and act.total > 0 then
                                local first = act.flat[1] or ""
                                if act.total == 1 then
                                    activeStr = "Active: " .. tostring(first)
                                elseif act.total == 2 then
                                    activeStr = string.format("Active (2): %s, %s", tostring(first), tostring(act.flat[2] or ""))
                                else
                                    activeStr = string.format("Active (%d): %s +%d", act.total, tostring(first), act.total - 1)
                                end
                            end
                        end
                        dbgRows.Active.Text = activeStr
                    end

                    if cfg.Perf then
                        if timers and type(timers.GetPerfStats) == "function" then
                            dbgRows.Perf.Text = timers.GetPerfStats().text
                        else
                            local pingMs = 0
                            pcall(function() pingMs = math.floor(StatsService.Network.ServerStatsItem["Data Ping"]:GetValue() + 0.5) end)
                            dbgRows.Perf.Text = string.format("Fps: %d Ping: %dms", math.floor(smoothedFps + 0.5), pingMs)
                        end
                    end

                    if cfg.Player then
                        local d = LocalPlayer:FindFirstChild("Data")
                        local lvl = d and d:FindFirstChild("Level") and d.Level.Value or 0
                        local beli = d and d:FindFirstChild("Beli") and d.Beli.Value or 0
                        local frags = d and d:FindFirstChild("Fragments") and d.Fragments.Value or 0
                        dbgRows.Player.Text = string.format("Lv.%s | $%s | F:%s", tostring(lvl), formatShortNum(beli), formatShortNum(frags))
                    end

                    if cfg.Zone then
                        local zone = "?"
                        local char = LocalPlayer.Character
                        local hrp = char and char:FindFirstChild("HumanoidRootPart")
                        if hrp and P.World and type(P.World.GetNearestIslandName) == "function" then
                            local okZ, zn = pcall(P.World.GetNearestIslandName, P.World, hrp.Position)
                            if okZ and type(zn) == "string" and zn ~= "" then zone = zn end
                        end
                        dbgRows.Zone.Text = "Zone: " .. zone
                    end

                    if cfg.Sea then
                        dbgRows.Sea.Text = string.format("%s | Players: %d", detectSeaLabel(), #Players:GetPlayers())
                    end

                    if cfg.TimePlayed then
                        if timers and type(timers.GetTimePlayed) == "function" then
                            dbgRows.TimePlayed.Text = timers.GetTimePlayed().text
                        else
                            dbgRows.TimePlayed.Text = "Time Played: " .. fmtHMS(os.clock() - startClock)
                        end
                    end

                    if cfg.ServerUptime then
                        if timers and type(timers.GetServerUptime) == "function" then
                            dbgRows.ServerUptime.Text = timers.GetServerUptime().text
                        else
                            dbgRows.ServerUptime.Text = "Server Uptime: " .. fmtHMS(workspace.DistributedGameTime)
                        end
                    end

                    if cfg.NextFullMoon then
                        if timers and type(timers.GetFullMoonInfo) == "function" then
                            local fm = timers.GetFullMoonInfo()
                            dbgRows.NextFullMoon.Text = fm.text
                            if fm.isFullMoonNow or fm.nightsAway == 0 then
                                dbgRows.NextFullMoon.TextColor3 = Tokens.Palette.StatusYellow
                            else
                                dbgRows.NextFullMoon.TextColor3 = Tokens.Palette.TextWhite
                            end
                        else
                            dbgRows.NextFullMoon.Text = "Next Full Moon: " .. detectMoonPhase()
                        end
                    end

                    if cfg.NextFruitSpawn and timers and type(timers.GetNextFruitSpawn) == "function" then
                        dbgRows.NextFruitSpawn.Text = timers.GetNextFruitSpawn().text
                    end

                    if cfg.NextChestKey and timers and type(timers.GetNextChestKey) == "function" then
                        local ck = timers.GetNextChestKey()
                        dbgRows.NextChestKey.Text = ck.text
                        if ck.ready then
                            dbgRows.NextChestKey.TextColor3 = Tokens.Palette.StatusGreen
                        elseif ck.holder then
                            dbgRows.NextChestKey.TextColor3 = Tokens.Palette.StatusYellow
                        else
                            dbgRows.NextChestKey.TextColor3 = Tokens.Palette.TextWhite
                        end
                    end

                    if (cfg.NormalStock or cfg.MirageStock) and timers and type(timers.GetStockRefresh) == "function" then
                        local st = timers.GetStockRefresh()
                        if cfg.NormalStock then dbgRows.NormalStock.Text = st.normalText end
                        if cfg.MirageStock then dbgRows.MirageStock.Text = st.mirageText end
                    end

                    if cfg.SecretBoss and timers and type(timers.GetSecretBossInfo) == "function" then
                        local sb = timers.GetSecretBossInfo()
                        dbgRows.SecretBoss.Text = sb.text
                        dbgRows.SecretBoss.TextColor3 = sb.found and Tokens.Palette.StatusGreen or Tokens.Palette.TextWhite
                    end

                    if cfg.CakeElite and timers and type(timers.GetCakeEliteInfo) == "function" then
                        local ce = timers.GetCakeEliteInfo()
                        dbgRows.CakeElite.Text = ce.text
                        dbgRows.CakeElite.TextColor3 = ce.elite and Tokens.Palette.StatusGreen or Tokens.Palette.TextWhite
                    end

                    if cfg.SpecialIslands and timers and type(timers.GetSpecialIslandsInfo) == "function" then
                        local si = timers.GetSpecialIslandsInfo()
                        dbgRows.SpecialIslands.Text = si.text
                        dbgRows.SpecialIslands.TextColor3 = (#si.list > 0) and Tokens.Palette.StatusYellow or Tokens.Palette.TextWhite
                    end

                    if cfg.FruitSpawned then
                        local fr = (timers and type(timers.GetSpawnedFruit) == "function") and timers.GetSpawnedFruit() or detectSpawnedFruit()
                        dbgRows.FruitSpawned.Text = fr and ("Fruit Spawned: " .. tostring(fr)) or "Fruit Spawned: None"
                        dbgRows.FruitSpawned.TextColor3 = fr and Tokens.Palette.StatusGreen or Tokens.Palette.TextWhite
                    end
                end

                if farmModal.Visible then refreshFarmDetails() end
            end)
            task.wait(1)
        end
    end)

    -- --------------------------------------------------------------------------
    -- I. TopbarUIContainer (DOCK)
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

        local b = make("TextButton", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Text = "", ZIndex = 2 }, wrap)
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
            Size = UDim2.new(0, 150, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundTransparency = 1,
            Text = labelText .. " - " .. captionText,
            FontFace = Tokens.Fonts.DockRegular,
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
        b.MouseButton1Click:Connect(function() if onClick then pcall(onClick) end end)
        table.insert(dockItems, wrap)
        return wrap
    end

    addDockButton(1, "Home", "Open Home", Tokens.Assets.IconConfig, function() mainUI.Visible = true; switchMainSection("Home") end)
    addDockButton(2, "Pages", "Browse Categories", Tokens.Assets.IconFarm, function()
        mainUI.Visible = true
        switchMainSection("Pages")
        miniHost.Visible = false
        configHost.Visible = false
        mainPagesView.Visible = true
        deepSearch.Visible = false
    end)
    addDockButton(3, "Search", "Global Deep Search", Tokens.Assets.SearchIconW, function()
        mainUI.Visible = true
        switchMainSection("Pages", true)
        runDeepSearch("")
    end)
    addDockButton(4, "Details", "Active Farm Details", Tokens.Assets.IconMisc, function()
        farmModal.Visible = not farmModal.Visible
        if farmModal.Visible then refreshFarmDetails() end
    end)
    addDockButton(5, "Debug", "Toggle Debug Panel", Tokens.Assets.IconSetting, function()
        local P = getPolarGlobal()
        local timers = P.Timers or (getgenv and getgenv().PolarTimers)
        if timers and type(timers.SetDebugOption) == "function" then
            timers.SetDebugOption("ShowPanel", not debugFrame.Visible)
        else
            fallbackDebugCfg.ShowPanel = not debugFrame.Visible
            debugFrame.Visible = fallbackDebugCfg.ShowPanel
        end
    end)

    local collapseBtn = make("TextButton", {
        Name = "CollapseButton",
        Size = UDim2.new(0, 28, 0, 48),
        BackgroundTransparency = 1,
        Text = "<",
        FontFace = Tokens.Fonts.DockBold,
        TextColor3 = Color3.fromRGB(200, 200, 200),
        TextSize = 20,
        LayoutOrder = 99,
    }, dockContainer)
    collapseBtn.MouseButton1Click:Connect(function()
        dockCollapsed = not dockCollapsed
        collapseBtn.Text = dockCollapsed and ">" or "<"
        for _, item in ipairs(dockItems) do item.Visible = not dockCollapsed end
    end)

    -- --------------------------------------------------------------------------
    -- J. WINDOW OBJECT + 3-LEVEL NAVIGATION + FAVORITES
    -- --------------------------------------------------------------------------
    local function destroyWindow()
        alive = false
        for _, conn in ipairs(connections) do pcall(function() conn:Disconnect() end) end
        table.clear(connections)
        if mainScreen and mainScreen.Parent then mainScreen:Destroy() end
        if topbarScreen and topbarScreen.Parent then topbarScreen:Destroy() end
        if _activeWindow and _activeWindow.ScreenGui == mainScreen then _activeWindow = nil end
    end
    if getgenv then getgenv()._PolarUIv4Destroy = destroyWindow end

    WindowObj = setmetatable({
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
        _MiniHost = miniHost,
        _ConfigHost = configHost,
        _MainPagesView = mainPagesView,
        _DeepSearch = deepSearch,
        _MiniSearchTb = miniSearchTb,
        _CfgSearchTb = cfgSearchTb,
        _MakeSectionBox = makeSectionBox,
        _PushNotification = pushNotification,
        _SwitchMainSection = switchMainSection,
        _FavoriteEntries = favoriteEntries,
        _TabOrderCounter = 0,
        _SaveFile = saveFile,
        _ConfigState = cfgState,
        _IsAlive = isAlive,
        _ScheduleConfigSave = scheduleConfigSave,
        _IsExcludedConfigSection = isExcludedConfigSection,
        _IsFarmActionToggle = isFarmActionToggle,
        Destroy = destroyWindow,
    }, PolarUI)

    function WindowObj:_GetSavedControl(key)
        if cfgState.meta.autoLoad == false or not key then return nil end
        return cfgState.controls[key]
    end
    function WindowObj:_RecordControl(key, val)
        if not key then return end
        cfgState.controls[key] = val
        scheduleConfigSave(false)
    end
    function WindowObj:_IsFavoriteSaved(tabTitle, rawSec)
        if cfgState.meta.autoLoad == false then return false end
        local fkey = tostring(tabTitle or "") .. "::" .. tostring(rawSec or "")
        for _, v in ipairs(cfgState.meta.favorites or {}) do
            if v == fkey then return true end
        end
        return false
    end
    function WindowObj:_SetFavoriteSaved(tabTitle, rawSec, isOn)
        local fkey = tostring(tabTitle or "") .. "::" .. tostring(rawSec or "")
        cfgState.meta.favorites = cfgState.meta.favorites or {}
        for i = #cfgState.meta.favorites, 1, -1 do
            if cfgState.meta.favorites[i] == fkey then
                table.remove(cfgState.meta.favorites, i)
            end
        end
        if isOn then
            table.insert(cfgState.meta.favorites, fkey)
        end
        scheduleConfigSave(false)
    end
    function WindowObj:SaveConfigNow()
        return scheduleConfigSave(true)
    end
    function WindowObj:SetAutoSave(b)
        cfgState.meta.autoSave = (b == true)
        scheduleConfigSave(true)
    end
    function WindowObj:SetAutoLoad(b)
        cfgState.meta.autoLoad = (b == true)
        scheduleConfigSave(true)
    end
    function WindowObj:SetRestoreFarmToggles(b)
        cfgState.meta.restoreFarm = (b == true)
        scheduleConfigSave(true)
    end
    function WindowObj:ResetConfig()
        cfgState.meta.positions = {}
        cfgState.meta.favorites = {}
        cfgState.controls = {}
        if type(delfile) == "function" then
            pcall(delfile, saveFile)
        end
        scheduleConfigSave(true)
    end
    function WindowObj:GetConfigStats()
        local count = 0
        for _ in pairs(cfgState.controls or {}) do count += 1 end
        return {
            file = saveFile,
            controls = count,
            favorites = #(cfgState.meta.favorites or {}),
            autoSave = (cfgState.meta.autoSave ~= false),
            autoLoad = (cfgState.meta.autoLoad ~= false),
            restoreFarm = (cfgState.meta.restoreFarm == true),
        }
    end

    function WindowObj:ToggleVisible(bool)
        if bool == nil then mainUI.Visible = not mainUI.Visible else mainUI.Visible = (bool == true) end
    end

    function WindowObj:_OpenSectionConfig(secObj)
        if not secObj or not secObj.ConfigBox or not secObj.ConfigBox.Parent then
            recoverIfBlank("OpenSectionConfig_Missing")
            return
        end
        activeConfigSec = secObj
        activeMiniTab = secObj.ParentTab
        deepSearch.Visible = false
        cfgSearchTb.Text = ""
        for _, ch in ipairs(configHost:GetChildren()) do
            if ch:IsA("Frame") and ch.Name:sub(1, 7) == "CfgBox_" then
                ch.Visible = (ch == secObj.ConfigBox)
            end
        end
        mainUI.Visible = true
        switchMainSection("Pages", true)
        mainPagesView.Visible = false
        miniHost.Visible = false
        configHost.Visible = true
        if secObj.ConfigScroll then
            secObj.ConfigScroll.CanvasPosition = Vector2.new(0, 0)
        end
        recoverIfBlank("OpenSectionConfig")
    end

    function WindowObj:_OpenTab(tabData)
        if not tabData or not tabData.MiniBox or not tabData.MiniBox.Parent then
            miniHost.Visible = false
            configHost.Visible = false
            mainPagesView.Visible = true
            recoverIfBlank("OpenTab_Missing")
            return
        end
        local secs = tabData:_GetActiveSections()
        if #secs == 1 and not secs[1].IsSubCategory and not tabData.ParentTab then
            self:_OpenSectionConfig(secs[1])
            return
        end
        activeMiniTab = tabData
        deepSearch.Visible = false
        miniSearchTb.Text = ""
        for _, ch in ipairs(miniHost:GetChildren()) do
            if ch:IsA("Frame") and ch.Name:sub(1, 5) == "MINI_" then
                ch.Visible = (ch == tabData.MiniBox)
            end
        end
        mainUI.Visible = true
        switchMainSection("Pages", true)
        mainPagesView.Visible = false
        configHost.Visible = false
        miniHost.Visible = true
        if tabData.MiniScroll then
            tabData.MiniScroll.CanvasPosition = Vector2.new(0, 0)
        end
        recoverIfBlank("OpenTab")
    end

    WindowObj.BackFromMini = navigateBackFromMini
    WindowObj.BackFromConfig = navigateBackFromConfig
    WindowObj.RecoverIfBlank = recoverIfBlank

    function WindowObj:_RefreshFavorites()
        for _, ch in ipairs(pageFavorites:GetChildren()) do
            if ch:IsA("TextButton") then ch:Destroy() end
        end
        local count = 0
        for _, fav in ipairs(favoriteEntries) do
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
                Image = fav.Icon or Tokens.Assets.IconFarm,
                ScaleType = Enum.ScaleType.Fit,
                ZIndex = 2,
            }, fb)
            make("UIGradient", { Color = Tokens.Gradients.IconRed, Rotation = -144 }, ico)

            local ft = make("TextLabel", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.new(0.33, 0, 0.28707, 0),
                Size = UDim2.new(0.54018, 0, 0.38364, 0),
                BackgroundTransparency = 1,
                Text = fav.Title,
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
                Text = fav.Desc or "Favorite shortcut",
                FontFace = Tokens.Fonts.Regular,
                TextColor3 = Tokens.Palette.TextWhite,
                TextScaled = true,
                TextWrapped = true,
                TextXAlignment = Enum.TextXAlignment.Left,
                ZIndex = 2,
            }, fb)
            addTextLimit(fd, 8, 14)

            fb.MouseButton1Click:Connect(function()
                if fav.OnClick then pcall(fav.OnClick) end
            end)
        end
        favEmpty.Visible = (count == 0)
    end

    tabHomeBtn.MouseButton1Click:Connect(function() deepSearch.Visible = false; switchMainSection("Home") end)
    tabPagesBtn.MouseButton1Click:Connect(function()
        deepSearch.Visible = false
        switchMainSection("Pages")
        miniHost.Visible = false
        configHost.Visible = false
        mainPagesView.Visible = true
    end)
    tabCreditsBtn.MouseButton1Click:Connect(function() deepSearch.Visible = false; switchMainSection("Credits") end)

    -- 3 Home Shortcut Cards (EXACT Gen4 silhouette: CONFIG / MISC / SETTING style)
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
        addTextLimit(tl, 10, 36)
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
                    WindowObj:_OpenTab(WindowObj.TabFrames[cand])
                    return
                end
            end
            switchMainSection("Pages")
            miniHost.Visible = false
            configHost.Visible = false
            mainPagesView.Visible = true
        end)
        return btn
    end

    addHomeShortcut(1, "FARM", "Auto farm levels, skills & bosses", Tokens.Assets.IconFarm, { "Home" })
    addHomeShortcut(2, "SEA EVENT", "Boats, crew, Sea Beasts & Map 3D", Tokens.Assets.IconSeaEvent, { "Sea Event", "Events", "Stats" })
    addHomeShortcut(3, "ESP & INFO", "ESP Global, status & updates", Tokens.Assets.IconSetting, { "Stats", "Info", "Misc" })

    _activeWindow = WindowObj
    return WindowObj
end

-- ==============================================================================
-- 7. TAB / CATEGORY CREATION (Level 1 Card + Level 2 Mini Container)
-- ==============================================================================
function PolarUI:MakeTab(tabConfig)
    ensurePrivileges()
    local win = self.TabFrames and self or _activeWindow
    if not win then error("[PolarUI V4] MakeTab without active window") end

    local tabTitle = type(tabConfig) == "table" and (tabConfig.Title or tabConfig.Name or tabConfig[1]) or tostring(tabConfig)
    if win.TabFrames[tabTitle] then
        return win.TabFrames[tabTitle]
    end

    local meta = CategoryMeta[tabTitle] or {}
    local displayTitle = meta.Display or string.upper(compactText(tabTitle, 18))
    local descText = (type(tabConfig) == "table" and (tabConfig.Desc or tabConfig.Description)) or meta.Desc or ("Features for " .. tabTitle)
    local iconAsset = meta.Icon or Tokens.Assets.IconConfig

    win._TabOrderCounter = (win._TabOrderCounter or 0) + 1
    local explicitOrder = type(tabConfig) == "table" and tonumber(tabConfig.LayoutOrder) or nil
    local layoutOrd = explicitOrder or meta.Order or (win._TabOrderCounter * 10)

    -- Level 1 Card in MAIN_PAGES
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
        Position = UDim2.new(0.33, 0, 0.28707, 0),
        Size = UDim2.new(0.54018, 0, 0.38364, 0),
        BackgroundTransparency = 1,
        Text = displayTitle,
        FontFace = Tokens.Fonts.Bold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextScaled = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 2,
    }, cardBtn)
    addTextLimit(tl, 10, 28)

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
    }, cardBtn)
    addTextLimit(dl, 8, 15)

    -- Level 2 Container (MINI_PAGES for this category's sections)
    local miniBox, miniScroll = win._MakeSectionBox(win._MiniHost, false)
    miniBox.Name = "MINI_" .. tabTitle
    miniBox.Visible = false
    make("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 14), PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4) }, miniScroll)
    make("UIGridLayout", {
        CellPadding = UDim2.new(0.0325, 0, 0, 12),
        CellSize = UDim2.new(0.475, 0, 0, 88),
        FillDirection = Enum.FillDirection.Horizontal,
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, miniScroll)

    -- Invisible hot-reload sentinel containers (100% compatible with polar_esp, polar_info, sea3 Col1/Col2 clearers)
    local sentinelRoot = make("Folder", { Name = "Sentinels_" .. tabTitle }, miniBox)
    local col1Sentinel = make("Folder", { Name = "Col1" }, sentinelRoot)
    local col2Sentinel = make("Folder", { Name = "Col2" }, sentinelRoot)

    local tabData = setmetatable({
        Title = tabTitle,
        Name = tabTitle,
        DisplayTitle = displayTitle,
        DescText = descText,
        IconAsset = iconAsset,
        View = miniBox,
        MiniBox = miniBox,
        MiniScroll = miniScroll,
        Col1 = col1Sentinel,
        Col2 = col2Sentinel,
        Btn = cardBtn,
        Card = cardBtn,
        Window = win,
        SectionCount = 0,
        CurrentSection = nil,
        _Sections = {},
    }, PolarUI)

    function tabData:_GetActiveSections()
        local list = {}
        for _, s in ipairs(self._Sections) do
            if s and s.Alive and s.ConfigBox and s.ConfigBox.Parent then
                table.insert(list, s)
            end
        end
        return list
    end

    function tabData:_ActiveSectionCount()
        return #self:_GetActiveSections()
    end

    win.TabFrames[tabTitle] = tabData

    cardBtn.MouseButton1Click:Connect(function()
        safeUICall("OpenTab:" .. tostring(tabTitle), function()
            win:_OpenTab(tabData)
        end)
    end)

    return tabData
end

function PolarUI:SelectTab(tabTitle)
    local win = self.TabFrames and self or _activeWindow
    if not win then return end
    local td = win.TabFrames[tabTitle]
    if td then win:_OpenTab(td) end
end

-- ==============================================================================
-- 8. NESTED SUB-CATEGORY & SECTION BUILDERS (Supports EVENTS -> CHRISTMAS 2026 -> 7 Cards -> Config)
-- ==============================================================================
function PolarUI:AddSubCategory(subConfig)
    ensurePrivileges()
    local rawTitle = type(subConfig) == "table" and (subConfig.Title or subConfig.Name or subConfig[1]) or tostring(subConfig)
    local meta = SectionMeta[rawTitle] or {}
    local shortTitle = (type(subConfig) == "table" and subConfig.DisplayTitle) or meta.Title or string.upper(compactText(rawTitle, 20))
    local shortDesc = (type(subConfig) == "table" and subConfig.Desc) or meta.Desc or ("Open " .. compactText(rawTitle, 22))
    local iconAsset = (type(subConfig) == "table" and subConfig.Icon) or meta.Icon or self.IconAsset or Tokens.Assets.IconEvent
    local win = self.Window or _activeWindow

    self.SectionCount = (self.SectionCount or 0) + 1
    local subOrder = self.SectionCount

    -- Remove any previous sub-category card with the same name on hot-reload
    for i = #self._Sections, 1, -1 do
        local old = self._Sections[i]
        if old and old.IsSubCategory and old.Name == rawTitle then
            old.Alive = false
            if old.MiniCard and old.MiniCard.Parent then old.MiniCard:Destroy() end
            if old.MiniBox and old.MiniBox.Parent then old.MiniBox:Destroy() end
            if old.Sentinel and old.Sentinel.Parent then old.Sentinel:Destroy() end
            table.remove(self._Sections, i)
        end
    end

    -- Sub-grid container inside win._MiniHost
    local subMiniBox, subMiniScroll = win._MakeSectionBox(win._MiniHost, false)
    subMiniBox.Name = "MINI_SUB_" .. tostring(self.Title) .. "_" .. tostring(shortTitle)
    subMiniBox.Visible = false
    make("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 14), PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4) }, subMiniScroll)
    make("UIGridLayout", {
        CellPadding = UDim2.new(0.0325, 0, 0, 12),
        CellSize = UDim2.new(0.475, 0, 0, 88),
        FillDirection = Enum.FillDirection.Horizontal,
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, subMiniScroll)

    -- Card shown inside parent's MiniScroll (e.g., EVENTS -> CHRISTMAS 2026)
    local card = make("TextButton", {
        Name = "Sub_" .. shortTitle,
        BackgroundColor3 = Tokens.Palette.BgCard,
        BackgroundTransparency = 0.5,
        AutoButtonColor = false,
        Text = "",
        LayoutOrder = subOrder,
        ZIndex = 2,
    }, self.MiniScroll)
    make("UICorner", { CornerRadius = UDim.new(0.1, 0) }, card)
    local cGrad = addGradientFrame(card, UDim.new(0.1, 0), Tokens.Gradients.TileFill, Tokens.Gradients.TileStroke, 2, -57, -57, 1)
    attachCardHover(card, cGrad, 0.52)

    local mTitle = make("TextLabel", {
        Name = "Title",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.36, 0, 0.34, 0),
        Size = UDim2.new(0.56, 0, 0.44, 0),
        BackgroundTransparency = 1,
        Text = shortTitle,
        FontFace = Tokens.Fonts.Bold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextScaled = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 2,
    }, card)
    addTextLimit(mTitle, 10, 24)

    local bgPill = make("Frame", {
        Name = "Background",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.335, 0, 0.78, 0),
        Size = UDim2.new(0.60, 0, 0.30, 0),
        BackgroundColor3 = Color3.fromRGB(0, 0, 0),
        BackgroundTransparency = 0.6,
        ZIndex = 1,
    }, card)
    make("UICorner", { CornerRadius = UDim.new(0, 20) }, bgPill)

    local mDesc = make("TextLabel", {
        Name = "Desc",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.34, 0, 0.78, 0),
        Size = UDim2.new(0.54, 0, 0.26, 0),
        BackgroundTransparency = 1,
        Text = shortDesc,
        FontFace = Tokens.Fonts.SemiBold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextScaled = true,
        TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 2,
    }, card)
    addTextLimit(mDesc, 8, 13)

    local mIcon = make("ImageLabel", {
        Name = "Logo",
        Position = UDim2.new(0.65, 0, 0.15, 0),
        Size = UDim2.new(0.30, 0, 0.70, 0),
        BackgroundTransparency = 1,
        Image = iconAsset,
        ScaleType = Enum.ScaleType.Fit,
        ZIndex = 3,
    }, card)
    make("UIGradient", { Color = Tokens.Gradients.IconRed, Rotation = -144 }, mIcon)

    local sentinelRoot = make("Folder", { Name = "Sentinels_Sub_" .. shortTitle }, subMiniBox)
    local col1Sentinel = make("Folder", { Name = "Col1" }, sentinelRoot)
    local col2Sentinel = make("Folder", { Name = "Col2" }, sentinelRoot)

    local parentSentinel = make("Frame", {
        Name = "SubCategory_" .. rawTitle,
        Visible = false,
        Size = UDim2.new(0, 0, 0, 0),
        BackgroundTransparency = 1,
    }, (subOrder % 2 == 1) and self.Col1 or self.Col2)

    local subTab = setmetatable({
        Alive = true,
        IsSubCategory = true,
        Title = tostring(self.Title) .. " > " .. rawTitle,
        Name = rawTitle,
        DisplayTitle = shortTitle,
        DescText = shortDesc,
        IconAsset = iconAsset,
        ParentTab = self,
        View = subMiniBox,
        MiniCard = card,
        MiniBox = subMiniBox,
        MiniScroll = subMiniScroll,
        ConfigBox = subMiniBox, -- compatibility guard
        Col1 = col1Sentinel,
        Col2 = col2Sentinel,
        Window = win,
        Sentinel = parentSentinel,
        SectionCount = 0,
        CurrentSection = nil,
        _Sections = {},
    }, PolarUI)

    function subTab:_GetActiveSections()
        local list = {}
        for _, s in ipairs(self._Sections) do
            if s and s.Alive and ((s.ConfigBox and s.ConfigBox.Parent) or (s.MiniBox and s.MiniBox.Parent)) then
                table.insert(list, s)
            end
        end
        return list
    end

    function subTab:_ActiveSectionCount()
        return #self:_GetActiveSections()
    end

    parentSentinel.Destroying:Connect(function()
        subTab.Alive = false
        for _, chSec in ipairs(subTab._Sections) do
            if chSec and chSec.Sentinel and chSec.Sentinel.Parent then
                pcall(function() chSec.Sentinel:Destroy() end)
            end
            if chSec and chSec.MiniCard and chSec.MiniCard.Parent then
                pcall(function() chSec.MiniCard:Destroy() end)
            end
            if chSec and chSec.ConfigBox and chSec.ConfigBox.Parent then
                pcall(function() chSec.ConfigBox:Destroy() end)
            end
        end
        if card and card.Parent then card:Destroy() end
        if subMiniBox and subMiniBox.Parent then subMiniBox:Destroy() end
    end)

    card.MouseButton1Click:Connect(function()
        safeUICall("OpenSubCategory:" .. tostring(shortTitle), function()
            win:_OpenTab(subTab)
        end)
    end)

    table.insert(self._Sections, subTab)
    return subTab
end

function PolarUI:AddSection(sectionConfig)
    ensurePrivileges()
    local rawTitle = type(sectionConfig) == "table" and (sectionConfig.Title or sectionConfig.Name or sectionConfig[1]) or tostring(sectionConfig)
    local meta = SectionMeta[rawTitle] or {}
    local shortTitle = meta.Title or string.upper(compactText(rawTitle, 20))
    local shortDesc = meta.Desc or ("Configure " .. compactText(rawTitle, 24))
    local iconAsset = meta.Icon or self.IconAsset or Tokens.Assets.IconConfig
    local win = self.Window or _activeWindow

    self.SectionCount = (self.SectionCount or 0) + 1
    local secOrder = self.SectionCount

    -- 1. Level 3 Dedicated 2-Column CONFIG_PAGE (clean split, zero header walls, 14px breathing room!)
    local cfgBox, cfgScroll = win._MakeSectionBox(win._ConfigHost, true)
    cfgBox.Name = "CfgBox_" .. tostring(self.Title) .. "_" .. tostring(secOrder)
    cfgBox.Visible = false

    local tab1 = make("Frame", {
        Name = "Tab1",
        Position = UDim2.new(0, 0, 0, 0),
        Size = UDim2.new(0.475, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        ZIndex = 4,
    }, cfgScroll)
    make("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 18), PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4) }, tab1)
    make("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, Padding = UDim.new(0, 14), SortOrder = Enum.SortOrder.LayoutOrder }, tab1)

    local tab2 = make("Frame", {
        Name = "Tab2",
        Position = UDim2.new(0.518, 0, 0, 0),
        Size = UDim2.new(0.475, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        ZIndex = 4,
    }, cfgScroll)
    make("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 18), PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4) }, tab2)
    make("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, Padding = UDim.new(0, 14), SortOrder = Enum.SortOrder.LayoutOrder }, tab2)

    -- 2. Level 2 MINI CARD in this Tab's MINI_PAGES grid (exact Gen4 Gen4 MINI card layout!)
    local miniCard = make("TextButton", {
        Name = "Mini_" .. shortTitle,
        BackgroundColor3 = Tokens.Palette.BgCard,
        BackgroundTransparency = 0.5,
        AutoButtonColor = false,
        Text = "",
        LayoutOrder = secOrder,
        ZIndex = 2,
    }, self.MiniScroll)
    make("UICorner", { CornerRadius = UDim.new(0.1, 0) }, miniCard)
    local mGrad = addGradientFrame(miniCard, UDim.new(0.1, 0), Tokens.Gradients.TileFill, Tokens.Gradients.TileStroke, 2, -57, -57, 1)
    attachCardHover(miniCard, mGrad, 0.52)

    local mTitle = make("TextLabel", {
        Name = "Title",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.36, 0, 0.34, 0),
        Size = UDim2.new(0.56, 0, 0.44, 0),
        BackgroundTransparency = 1,
        Text = shortTitle,
        FontFace = Tokens.Fonts.Bold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextScaled = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 2,
    }, miniCard)
    addTextLimit(mTitle, 10, 24)

    -- Bottom dark pill bar (holds quick-toggle if linked + concise description)
    local bgPill = make("Frame", {
        Name = "Background",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.335, 0, 0.78, 0),
        Size = UDim2.new(0.60, 0, 0.30, 0),
        BackgroundColor3 = Color3.fromRGB(0, 0, 0),
        BackgroundTransparency = 0.6,
        ZIndex = 1,
    }, miniCard)
    make("UICorner", { CornerRadius = UDim.new(0, 20) }, bgPill)

    local mDesc = make("TextLabel", {
        Name = "Desc",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.34, 0, 0.78, 0),
        Size = UDim2.new(0.54, 0, 0.26, 0),
        BackgroundTransparency = 1,
        Text = shortDesc,
        FontFace = Tokens.Fonts.SemiBold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextScaled = true,
        TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 2,
    }, miniCard)
    addTextLimit(mDesc, 8, 13)

    -- Mini card quick-toggle (hidden until the first Toggle is added to this section, then synced live!)
    local quickTogBtn = make("TextButton", {
        Name = "Toggle",
        Visible = false,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.115, 0, 0.78, 0),
        Size = UDim2.new(0.135, 0, 0.24, 0),
        BackgroundTransparency = 1,
        AutoButtonColor = false,
        Text = "",
        ZIndex = 5,
    }, miniCard)
    local qHolder = make("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(0.88, 0, 0.72, 0),
        BackgroundTransparency = 1,
    }, quickTogBtn)
    make("UICorner", { CornerRadius = UDim.new(0, 20) }, qHolder)
    local qStroke = make("UIStroke", { Color = Tokens.Palette.TextWhite, Thickness = 1.6, Transparency = 0.75 }, qHolder)
    local qMarker = make("ImageLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.24, 0, 0.5, 0),
        Size = UDim2.new(0.46, 0, 0.80, 0),
        BackgroundTransparency = 1,
        Image = Tokens.Assets.CircleMask,
        ImageColor3 = Tokens.Palette.TextWhite,
        ImageTransparency = 0.45,
        ScaleType = Enum.ScaleType.Fit,
    }, qHolder)

    -- Favorite Star top-left (pins this sub-page to Home Page 2!)
    local isFav = false
    local star = make("TextButton", {
        Name = "FavStar",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.055, 0, 0.14, 0),
        Size = UDim2.new(0.07, 0, 0.24, 0),
        BackgroundTransparency = 1,
        AutoButtonColor = false,
        Text = "★",
        FontFace = Tokens.Fonts.Bold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextTransparency = 0.6,
        TextScaled = true,
        ZIndex = 8,
    }, miniCard)

    if meta.Sync then
        make("ImageLabel", {
            Name = "SYNC",
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(0.98, 0, -0.04, 0),
            Size = UDim2.new(0, 18, 0, 18),
            BackgroundTransparency = 1,
            Image = Tokens.Assets.SyncBadge,
            ImageTransparency = 0.35,
            ScaleType = Enum.ScaleType.Fit,
            ZIndex = 8,
        }, miniCard)
    end

    local mIcon = make("ImageLabel", {
        Name = "Logo",
        Position = UDim2.new(0.65, 0, 0.15, 0),
        Size = UDim2.new(0.30, 0, 0.70, 0),
        BackgroundTransparency = 1,
        Image = iconAsset,
        ScaleType = Enum.ScaleType.Fit,
        ZIndex = 3,
    }, miniCard)
    make("UIGradient", { Color = Tokens.Gradients.IconRed, Rotation = -144 }, mIcon)

    -- Hot-reload sentinel in Col1/Col2 (exact "Section_" .. rawTitle name!)
    local sentinelCol = (secOrder % 2 == 1) and self.Col1 or self.Col2
    local sentinel = make("Frame", {
        Name = "Section_" .. rawTitle,
        Visible = false,
        Size = UDim2.new(0, 0, 0, 0),
        BackgroundTransparency = 1,
    }, sentinelCol)

    local secObj = {
        Alive = true,
        Tab = self,
        ParentTab = self,
        Title = rawTitle,
        Name = rawTitle,
        ShortTitle = shortTitle,
        ShortDesc = shortDesc,
        IconAsset = iconAsset,
        MiniCard = miniCard,
        ConfigBox = cfgBox,
        ConfigScroll = cfgScroll,
        Tab1 = tab1,
        Tab2 = tab2,
        InnerParent = nil, -- resolved dynamically per widget into alternating Tab1 / Tab2
        ControlCount = 0,
        _PrimaryToggle = nil,
        _QuickBtn = quickTogBtn,
        _QuickStroke = qStroke,
        _QuickMarker = qMarker,
        _MiniDesc = mDesc,
        Sentinel = sentinel,
    }
    secObj.InnerParent = secObj

    function secObj:NextColumn()
        self.ControlCount += 1
        local col = (self.ControlCount % 2 == 1) and self.Tab1 or self.Tab2
        return col, self.ControlCount
    end

    function secObj:BindPrimaryToggle(toggleApi, initialState)
        if self._PrimaryToggle then return end
        self._PrimaryToggle = toggleApi
        quickTogBtn.Visible = true
        -- Shift desc right to sit beside the mini pill toggle just like Gen4 Gen4!
        mDesc.Position = UDim2.new(0.415, 0, 0.78, 0)
        mDesc.Size = UDim2.new(0.39, 0, 0.26, 0)

        local function syncPill(on)
            TweenService:Create(qMarker, TweenInfo.new(0.15), {
                Position = UDim2.new(on and 0.76 or 0.24, 0, 0.5, 0),
                ImageColor3 = on and Tokens.Palette.AccentNeon or Tokens.Palette.TextWhite,
                ImageTransparency = on and 0 or 0.45,
            }):Play()
            TweenService:Create(qStroke, TweenInfo.new(0.15), {
                Color = on and Tokens.Palette.AccentNeon or Tokens.Palette.TextWhite,
                Transparency = on and 0.1 or 0.75,
            }):Play()
        end
        self._SyncPrimaryPill = syncPill
        syncPill(initialState == true)

        quickTogBtn.MouseButton1Click:Connect(function()
            if self._PrimaryToggle and self._PrimaryToggle.Set and self._PrimaryToggle.GetValue then
                self._PrimaryToggle:Set(not self._PrimaryToggle:GetValue())
            end
        end)
    end

    -- Sentinel destruction cleanly removes Mini Card + Config Page on module hot-reload
    sentinel.Destroying:Connect(function()
        secObj.Alive = false
        if miniCard and miniCard.Parent then miniCard:Destroy() end
        if cfgBox and cfgBox.Parent then cfgBox:Destroy() end
    end)

    miniCard.MouseButton1Click:Connect(function()
        safeUICall("OpenConfig:" .. tostring(shortTitle), function()
            win:_OpenSectionConfig(secObj)
        end)
    end)

    star.MouseButton1Click:Connect(function()
        isFav = not isFav
        star.TextColor3 = isFav and Color3.fromRGB(255, 215, 80) or Tokens.Palette.TextWhite
        star.TextTransparency = isFav and 0 or 0.6
        if isFav then
            table.insert(win._FavoriteEntries, {
                Title = shortTitle,
                Desc = shortDesc,
                Icon = iconAsset,
                SecObj = secObj,
                OnClick = function() win:_OpenSectionConfig(secObj) end,
            })
        else
            for i = #win._FavoriteEntries, 1, -1 do
                if win._FavoriteEntries[i].SecObj == secObj then
                    table.remove(win._FavoriteEntries, i)
                end
            end
        end
        if win._SetFavoriteSaved then
            win:_SetFavoriteSaved(self.Title, rawTitle, isFav)
        end
        win:_RefreshFavorites()
    end)

    -- Restore saved favorite star automatically (when AutoLoad is enabled)
    if win._IsFavoriteSaved and win:_IsFavoriteSaved(self.Title, rawTitle) then
        isFav = true
        star.TextColor3 = Color3.fromRGB(255, 215, 80)
        star.TextTransparency = 0
        table.insert(win._FavoriteEntries, {
            Title = shortTitle,
            Desc = shortDesc,
            Icon = iconAsset,
            SecObj = secObj,
            OnClick = function() win:_OpenSectionConfig(secObj) end,
        })
        task.defer(function()
            if win._RefreshFavorites then win:_RefreshFavorites() end
        end)
    end

    table.insert(self._Sections, secObj)
    self.CurrentSection = secObj

    function secObj:AddToggle(cfg, def, cb) return self.Tab:AddToggle(cfg, def, cb, self) end
    function secObj:AddSlider(cfg, min, max, def, cb) return self.Tab:AddSlider(cfg, min, max, def, cb, self) end
    function secObj:AddDropdown(cfg, opt, def, cb) return self.Tab:AddDropdown(cfg, opt, def, cb, self) end
    function secObj:AddButton(cfg, cb) return self.Tab:AddButton(cfg, cb, self) end
    function secObj:AddParagraph(cfg, text) return self.Tab:AddParagraph(cfg, text, self) end
    function secObj:AddTextBox(cfg, ph, def, cb) return self.Tab:AddTextBox(cfg, ph, def, cb, self) end
    function secObj:AddColorPicker(cfg, def, cb) return self.Tab:AddColorPicker(cfg, def, cb, self) end
    function secObj:Visible(bool)
        local v = (bool == nil) and (not miniCard.Visible) or (bool == true)
        miniCard.Visible = v
    end

    return secObj
end

local function resolveSection(tabSelf, overrideSec)
    if type(overrideSec) == "table" and overrideSec.NextColumn then
        return overrideSec
    end
    if type(tabSelf.CurrentSection) == "table" and tabSelf.CurrentSection.Alive and tabSelf.CurrentSection.NextColumn then
        return tabSelf.CurrentSection
    end
    return tabSelf:AddSection(tabSelf.Title or "General")
end

local function registerControlInSearch(tabSelf, secObj, ctrlType, displayName, rawName, inst)
    local win = tabSelf.Window or _activeWindow
    if not win then return end
    if win.RegisteredControls then
        table.insert(win.RegisteredControls, { Name = rawName or displayName, Instance = inst })
    end
    table.insert(win.SearchRegistry, {
        Type = ctrlType,
        Name = displayName,
        RawName = rawName or displayName,
        TabTitle = tabSelf.DisplayTitle or tabSelf.Title or "Page",
        SectionTitle = (secObj and secObj.ShortTitle) or "Config",
        Instance = inst,
        OnJump = function()
            if secObj and secObj.Alive then
                win:_OpenSectionConfig(secObj)
                task.defer(function()
                    if secObj.ConfigScroll and inst and inst.Parent then
                        local relY = math.max(0, inst.AbsolutePosition.Y - secObj.ConfigScroll.AbsolutePosition.Y + secObj.ConfigScroll.CanvasPosition.Y - 24)
                        secObj.ConfigScroll.CanvasPosition = Vector2.new(0, relY)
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
            end
        end,
    })
end

-- ==============================================================================
-- 9. WIDGETS (EXACT Gen4 GEN4 DIMENSIONS + SourceSansPro TextScaled)
-- ==============================================================================

-- TOGGLE (Exact Gen4 50px Checkbox — clean single-line/auto-scaled title, NO bloated text!)
function PolarUI:AddToggle(cfg, def, cb, overrideParent)
    ensurePrivileges()
    local rawName, defaultVal, callback, isWarn
    if type(cfg) == "table" then
        rawName = cfg.Name or cfg.Title or cfg[1] or "Toggle"
        defaultVal = (cfg.Default ~= nil) and cfg.Default or (cfg.Value == true)
        callback = cfg.Callback or function() end
        isWarn = (cfg.Warn == true)
    else
        rawName = tostring(cfg)
        defaultVal = (def == true)
        callback = cb or function() end
    end

    local displayName = compactText(rawName, 26)
    local secObj = resolveSection(self, overrideParent)
    local col, ord = secObj:NextColumn()

    local state = (defaultVal == true)
    local row = make("TextButton", {
        Name = "Checkbox",
        Size = UDim2.new(1, 0, 0, 50),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "",
        LayoutOrder = ord,
        ZIndex = 4,
    }, col)
    local rowGrad = addGradientFrame(row, UDim.new(0, 10), Tokens.Gradients.RowFill, Tokens.Gradients.TileStroke, 2, -90, -85, 1)
    attachCardHover(row, rowGrad, 0.55)

    local titleLbl = make("TextLabel", {
        Name = "Title",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0.06, 0, 0.5, 0),
        Size = UDim2.new(0.74, 0, 0.57, 0),
        BackgroundTransparency = 1,
        RichText = true,
        Text = displayName,
        FontFace = Tokens.Fonts.SemiBold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextScaled = true,
        TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 2,
    }, row)
    addTextLimit(titleLbl, 10, 21)

    local tog = make("TextButton", {
        Name = "Toggle",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.90, 0, 0.5, 0),
        Size = UDim2.new(0.144, 0, 0.747, 0),
        BackgroundTransparency = 1,
        AutoButtonColor = false,
        Text = "",
        ZIndex = 5,
    }, row)

    local outer = make("ImageLabel", {
        Name = "Outer",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(0.68, 0, 0.86, 0),
        BackgroundTransparency = 1,
        Image = Tokens.Assets.CheckOuter,
        ImageColor3 = state and Tokens.Palette.AccentNeon or Color3.fromRGB(115, 115, 115),
        ScaleType = Enum.ScaleType.Fit,
    }, tog)

    local inner = make("ImageLabel", {
        Name = "Inner",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = state and UDim2.new(0.60, 0, 0.80, 0) or UDim2.new(0, 0, 0, 0),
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
            Size = UDim2.new(0, 16, 0, 16),
            BackgroundTransparency = 1,
            Image = Tokens.Assets.WarnBadge,
            ImageTransparency = 0.25,
            ScaleType = Enum.ScaleType.Fit,
            ZIndex = 6,
        }, row)
    end

    local toggleApi
    local enabled = true
    local function applyVisual()
        TweenService:Create(outer, TweenInfo.new(0.15), {
            ImageColor3 = (not enabled) and Color3.fromRGB(82, 82, 82)
                or (state and Tokens.Palette.AccentNeon or Color3.fromRGB(115, 115, 115)),
            ImageTransparency = enabled and 0 or 0.35,
        }):Play()
        TweenService:Create(inner, TweenInfo.new(0.15, Enum.EasingStyle.Back), {
            Size = state and UDim2.new(0.60, 0, 0.80, 0) or UDim2.new(0, 0, 0, 0),
            ImageTransparency = state and (enabled and 0 or 0.55) or 1,
        }):Play()
        titleLbl.TextTransparency = enabled and 0 or 0.35
        if secObj._PrimaryToggle == toggleApi and secObj._SyncPrimaryPill then
            secObj._SyncPrimaryPill(state)
        end
    end

    local function setEnabled(v)
        enabled = (v == true)
        row.Active = enabled
        tog.Active = enabled
        row.Selectable = enabled
        tog.Selectable = enabled
        applyVisual()
    end

    local winCfg = self.Window or _activeWindow
    local cfgKey = nil
    if winCfg and winCfg._IsExcludedConfigSection and not winCfg._IsExcludedConfigSection(secObj.Name) then
        cfgKey = tostring(self.Title or "") .. "::" .. tostring(secObj.Name or "") .. "::Toggle::" .. tostring(rawName)
    end
    local _isRestoring = false

    local settingGuard = false
    local function setVal(v, silent)
        state = (v == true)
        applyVisual()
        if cfgKey and not silent and not _isRestoring and winCfg._RecordControl then
            winCfg:_RecordControl(cfgKey, state)
        end
        if not silent and not settingGuard then
            settingGuard = true
            local ok, err = pcall(callback, state)
            settingGuard = false
            if not ok then warn("[PolarUI V4 Toggle] " .. tostring(rawName) .. ": " .. tostring(err)) end
        end
    end

    local function onClick()
        if not enabled then return end
        setVal(not state, false)
    end
    row.MouseButton1Click:Connect(onClick)
    tog.MouseButton1Click:Connect(onClick)

    toggleApi = {
        Instance = row,
        Name = rawName,
        Set = function(_, val, silent) setVal(val, silent) end,
        GetValue = function(_) return state end,
        SetEnabled = function(_, val) setEnabled(val) end,
        GetEnabled = function(_) return enabled end,
        Visible = function(_, b) row.Visible = (b == nil) and (not row.Visible) or (b == true) end,
    }

    -- Restore saved Toggle safely (farm/hunt/action loops gated behind restoreFarm!)
    if cfgKey and winCfg._GetSavedControl then
        local saved = winCfg:_GetSavedControl(cfgKey)
        if type(saved) == "boolean" and saved ~= state then
            local canRestore = (not winCfg._IsFarmActionToggle(rawName)) or (winCfg._ConfigState.meta.restoreFarm == true)
            if canRestore then
                task.defer(function()
                    if winCfg._IsAlive and not winCfg._IsAlive() then return end
                    _isRestoring = true
                    setVal(saved, false)
                    _isRestoring = false
                end)
            end
        end
    end

    -- Wire the section's first toggle directly onto its MINI card pill switch!
    secObj:BindPrimaryToggle(toggleApi, state)
    registerControlInSearch(self, secObj, "Toggle", displayName, rawName, row)
    return toggleApi
end

-- SLIDER (Exact Gen4 74px Slider + SourceSansPro TextScaled)
function PolarUI:AddSlider(cfg, min, max, def, cb, overrideParent)
    ensurePrivileges()
    local rawName, minVal, maxVal, defaultVal, callback
    if type(cfg) == "table" then
        rawName = cfg.Name or cfg.Title or cfg[1] or "Slider"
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
        rawName = tostring(cfg)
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
        if decimals > 0 then return string.format("%." .. decimals .. "f", v) .. suffix end
        return tostring(math.floor(v + 0.5)) .. suffix
    end

    local displayName = compactText(rawName, 24)
    local secObj = resolveSection(self, overrideParent)
    local col, ord = secObj:NextColumn()

    local currentVal = defaultVal
    local card = make("Frame", {
        Name = "Slider",
        Size = UDim2.new(1, 0, 0, 74),
        BackgroundTransparency = 1,
        LayoutOrder = ord,
        ZIndex = 4,
    }, col)
    local sGrad = addGradientFrame(card, UDim.new(0, 10), Tokens.Gradients.RowFill, Tokens.Gradients.TileStroke, 2, -90, -85, 1)
    attachCardHover(card, sGrad, 0.58)

    local lbl = make("TextLabel", {
        Name = "Title",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0.06, 0, 0.285, 0),
        Size = UDim2.new(0.64, 0, 0.365, 0),
        BackgroundTransparency = 1,
        RichText = true,
        Text = displayName,
        FontFace = Tokens.Fonts.SemiBold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextScaled = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 2,
    }, card)
    addTextLimit(lbl, 10, 20)

    local amtBox = make("TextBox", {
        Name = "Amount",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(0.94, 0, 0.285, 0),
        Size = UDim2.new(0.28, 0, 0.365, 0),
        BackgroundTransparency = 1,
        Text = formatVal(currentVal),
        FontFace = Tokens.Fonts.SemiBoldItalic,
        TextColor3 = Tokens.Palette.TextWhite,
        TextScaled = true,
        TextXAlignment = Enum.TextXAlignment.Right,
        ClearTextOnFocus = false,
        ZIndex = 3,
    }, card)
    addTextLimit(amtBox, 10, 20)

    local track = make("Frame", {
        Name = "SliderFrame",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.72, 0),
        Size = UDim2.new(0.88, 0, 0, 7),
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
        Size = UDim2.new(0, 20, 0, 20),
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
        Size = UDim2.new(1, 14, 0, 28),
        BackgroundTransparency = 1,
        Text = "",
        ZIndex = 4,
    }, track)

    local winCfg = self.Window or _activeWindow
    local cfgKey = nil
    if winCfg and winCfg._IsExcludedConfigSection and not winCfg._IsExcludedConfigSection(secObj.Name) then
        cfgKey = tostring(self.Title or "") .. "::" .. tostring(secObj.Name or "") .. "::Slider::" .. tostring(rawName)
    end
    local _isRestoring = false

    local function setNum(newV, silent)
        local n = tonumber(newV) or minVal
        if step and step > 0 then n = math.floor((n - minVal) / step + 0.5) * step + minVal end
        n = math.clamp(n, minVal, maxVal)
        if decimals > 0 then n = tonumber(string.format("%." .. decimals .. "f", n)) or n end
        currentVal = n
        local a = (maxVal > minVal) and ((n - minVal) / (maxVal - minVal)) or 0
        fill.Size = UDim2.new(a, 0, 1, 0)
        knob.Position = UDim2.new(a, 0, 0.5, 0)
        amtBox.Text = formatVal(n)
        if cfgKey and not silent and not _isRestoring and winCfg._RecordControl then
            winCfg:_RecordControl(cfgKey, n)
        end
        if not silent then
            local ok, err = pcall(callback, n)
            if not ok then warn("[PolarUI V4 Slider] " .. tostring(rawName) .. ": " .. tostring(err)) end
        end
    end

    if cfgKey and winCfg._GetSavedControl then
        local saved = winCfg:_GetSavedControl(cfgKey)
        if type(saved) == "number" and saved == saved and saved ~= currentVal then
            task.defer(function()
                if winCfg._IsAlive and not winCfg._IsAlive() then return end
                _isRestoring = true
                setNum(saved, false)
                _isRestoring = false
            end)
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

    registerControlInSearch(self, secObj, "Slider", displayName, rawName, card)

    return {
        Instance = card,
        Name = rawName,
        Set = function(_, n, silent) setNum(n, silent) end,
        GetValue = function(_) return currentVal end,
        Visible = function(_, b) card.Visible = (b == nil) and (not card.Visible) or (b == true) end,
    }
end

-- DROPDOWN (Gen4 Selector_Single / Selector_Multiple — clean collapsible 50px -> 204px)
function PolarUI:AddDropdown(cfg, opt, def, cb, overrideParent)
    ensurePrivileges()
    local rawName, options, defaultOption, callback, isMulti
    if type(cfg) == "table" then
        rawName = cfg.Name or cfg.Title or cfg[1] or "Dropdown"
        options = cfg.Options or cfg.Values or {}
        defaultOption = cfg.Default or cfg.Value
        callback = cfg.Callback or function() end
        isMulti = (cfg.Multi == true)
        if not isMulti and defaultOption == nil then defaultOption = options[1] end
    else
        rawName = tostring(cfg)
        options = opt or {}
        defaultOption = def or options[1]
        callback = cb or function() end
        isMulti = false
    end

    local displayName = compactText(rawName, 22)
    local secObj = resolveSection(self, overrideParent)
    local col, ord = secObj:NextColumn()

    local selectedVal = defaultOption or (options[1] or "None")
    local selectedMap = {}
    if isMulti and type(defaultOption) == "table" then
        if #defaultOption > 0 then
            for _, v in ipairs(defaultOption) do selectedMap[tostring(v)] = true end
        else
            for k, v in pairs(defaultOption) do if v == true then selectedMap[tostring(k)] = true end end
        end
    end

    local function getSummaryText()
        if not isMulti then return compactText(tostring(selectedVal or "None"), 16) end
        local total, count = #options, 0
        for _, optName in ipairs(options) do if selectedMap[tostring(optName)] then count += 1 end end
        if total == 0 then return "0/0" end
        if count == total then return "All (" .. tostring(total) .. ")" end
        return tostring(count) .. "/" .. tostring(total)
    end

    local winCfg = self.Window or _activeWindow
    local cfgKey = nil
    if winCfg and winCfg._IsExcludedConfigSection and not winCfg._IsExcludedConfigSection(secObj.Name) then
        cfgKey = tostring(self.Title or "") .. "::" .. tostring(secObj.Name or "") .. (isMulti and "::MultiDrop::" or "::Dropdown::") .. tostring(rawName)
    end
    local _isRestoring = false

    local function fireMultiCallback()
        local outMap, outList = {}, {}
        for _, optName in ipairs(options) do
            local k = tostring(optName)
            local on = (selectedMap[k] == true)
            outMap[k] = on
            if on then table.insert(outList, optName) end
        end
        if cfgKey and not _isRestoring and winCfg._RecordControl then
            winCfg:_RecordControl(cfgKey, outList)
        end
        local ok, err = pcall(callback, outMap, outList)
        if not ok then warn("[PolarUI V4 MultiDropdown] " .. tostring(rawName) .. ": " .. tostring(err)) end
    end

    local collapsedH = 50
    local expandedH = isMulti and 214 or 196
    local expanded = false

    local card = make("Frame", {
        Name = isMulti and "Selector_Multiple" or "Selector_Single",
        Size = UDim2.new(1, 0, 0, collapsedH),
        BackgroundTransparency = 1,
        ClipsDescendants = true,
        LayoutOrder = ord,
        ZIndex = 4,
    }, col)
    local dGrad = addGradientFrame(card, UDim.new(0, 10), Tokens.Gradients.PanelFill, Tokens.Gradients.TileStroke, 2, -90, -85, 1)

    local headerBtn = make("TextButton", {
        Name = "HeaderBtn",
        Size = UDim2.new(1, 0, 0, collapsedH),
        BackgroundTransparency = 1,
        AutoButtonColor = false,
        Text = "",
        ZIndex = 5,
    }, card)
    attachCardHover(headerBtn, dGrad, 0.56)

    local hTitle = make("TextLabel", {
        Name = "Title",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0.06, 0, 0.5, 0),
        Size = UDim2.new(0.54, 0, 0.56, 0),
        BackgroundTransparency = 1,
        RichText = true,
        Text = displayName,
        FontFace = Tokens.Fonts.SemiBold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextScaled = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 5,
    }, headerBtn)
    addTextLimit(hTitle, 10, 19)

    local badge = make("Frame", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(0.95, 0, 0.5, 0),
        Size = UDim2.new(0.36, 0, 0, 26),
        BackgroundColor3 = Color3.fromRGB(28, 12, 16),
        BackgroundTransparency = 0.25,
        ZIndex = 5,
    }, headerBtn)
    make("UICorner", { CornerRadius = UDim.new(0, 6) }, badge)
    make("UIStroke", { Color = Tokens.Palette.AccentDark, Thickness = 1.4, Transparency = 0.25 }, badge)

    local valLabel = make("TextLabel", {
        Name = "ValLabel",
        Position = UDim2.new(0, 6, 0, 0),
        Size = UDim2.new(1, -20, 1, 0),
        BackgroundTransparency = 1,
        Text = getSummaryText(),
        FontFace = Tokens.Fonts.SemiBold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextSize = 13,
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
        TextSize = 13,
        ZIndex = 6,
    }, badge)

    local _, searchTb = buildSearchBox(card, UDim2.new(0.055, 0, 0, 52), UDim2.new(0.89, 0, 0, 24), nil, nil, UDim.new(0.25, 0))

    local listTopY = 80
    local refreshList

    if isMulti then
        listTopY = 104
        local bar = make("Frame", {
            Position = UDim2.new(0.055, 0, 0, 79),
            Size = UDim2.new(0.89, 0, 0, 20),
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
                TextSize = 12,
                ZIndex = 6,
            }, bar)
            make("UICorner", { CornerRadius = UDim.new(0, 5) }, qb)
            make("UIStroke", { Color = Tokens.Palette.AccentDark, Thickness = 1, Transparency = 0.35 }, qb)
            qb.MouseButton1Click:Connect(fn)
        end
        makeQuick("All", 0, 0.34, function()
            for _, o in ipairs(options) do selectedMap[tostring(o)] = true end
            valLabel.Text = getSummaryText()
            if refreshList then refreshList(searchTb.Text) end
            fireMultiCallback()
        end)
        makeQuick("None", 0.34, 0.34, function()
            table.clear(selectedMap)
            valLabel.Text = getSummaryText()
            if refreshList then refreshList(searchTb.Text) end
            fireMultiCallback()
        end)
        makeQuick("Done", 0.68, 0.32, function()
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
    make("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, list)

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
                    Size = UDim2.new(0.94, 0, 0, 24),
                    BackgroundColor3 = isOn and Color3.fromRGB(58, 12, 22) or Color3.fromRGB(22, 22, 22),
                    BackgroundTransparency = isOn and 0.45 or 0.92,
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
                        Size = UDim2.new(0, 15, 0, 15),
                        BackgroundTransparency = 1,
                        Image = Tokens.Assets.TickIcon,
                        ImageColor3 = isOn and Tokens.Palette.AccentNeon or Tokens.Palette.TextWhite,
                        ImageTransparency = isOn and 0 or 0.55,
                        ScaleType = Enum.ScaleType.Fit,
                        ZIndex = 6,
                    }, b)
                end

                local ot = make("TextLabel", {
                    Name = "Title",
                    Position = UDim2.new(0, isMulti and 26 or 8, 0, 0),
                    Size = UDim2.new(1, isMulti and -30 or -16, 1, 0),
                    BackgroundTransparency = 1,
                    Text = keyStr,
                    FontFace = Tokens.Fonts.SemiBold,
                    TextColor3 = isOn and Tokens.Palette.AccentNeon or Tokens.Palette.TextWhite,
                    TextTransparency = isOn and 0 or 0.40,
                    TextScaled = true,
                    TextXAlignment = isMulti and Enum.TextXAlignment.Left or Enum.TextXAlignment.Center,
                    ZIndex = 6,
                }, b)
                addTextLimit(ot, 10, 15)

                b.MouseButton1Click:Connect(function()
                    if isMulti then
                        selectedMap[keyStr] = (not selectedMap[keyStr]) or nil
                        valLabel.Text = getSummaryText()
                        refreshList(searchTb.Text)
                        fireMultiCallback()
                    else
                        selectedVal = optItem
                        valLabel.Text = getSummaryText()
                        expanded = false
                        chev.Text = "v"
                        TweenService:Create(card, TweenInfo.new(0.16, Enum.EasingStyle.Quart), { Size = UDim2.new(1, 0, 0, collapsedH) }):Play()
                        refreshList(searchTb.Text)
                        if cfgKey and not _isRestoring and winCfg._RecordControl then
                            winCfg:_RecordControl(cfgKey, optItem)
                        end
                        local ok, err = pcall(callback, optItem)
                        if not ok then warn("[PolarUI V4 Dropdown] " .. tostring(rawName) .. ": " .. tostring(err)) end
                    end
                end)
            end
        end
    end

    searchTb:GetPropertyChangedSignal("Text"):Connect(function() refreshList(searchTb.Text) end)
    headerBtn.MouseButton1Click:Connect(function()
        expanded = not expanded
        chev.Text = expanded and "^" or "v"
        if expanded then refreshList(searchTb.Text) end
        TweenService:Create(card, TweenInfo.new(0.18, Enum.EasingStyle.Quart), { Size = UDim2.new(1, 0, 0, expanded and expandedH or collapsedH) }):Play()
    end)

    refreshList("")
    if cfgKey and winCfg._GetSavedControl then
        local saved = winCfg:_GetSavedControl(cfgKey)
        if saved ~= nil then
            task.defer(function()
                if winCfg._IsAlive and not winCfg._IsAlive() then return end
                _isRestoring = true
                if isMulti and type(saved) == "table" then
                    table.clear(selectedMap)
                    for _, v in ipairs(saved) do selectedMap[tostring(v)] = true end
                    valLabel.Text = getSummaryText()
                    refreshList(searchTb.Text)
                    fireMultiCallback()
                elseif (not isMulti) and (type(saved) == "string" or type(saved) == "number") then
                    if #options == 0 or table.find(options, saved) then
                        selectedVal = saved
                        valLabel.Text = getSummaryText()
                        refreshList(searchTb.Text)
                        pcall(callback, saved)
                    end
                end
                _isRestoring = false
            end)
        end
    end
    registerControlInSearch(self, secObj, isMulti and "MultiDrop" or "Dropdown", displayName, rawName, card)

    return {
        Instance = card,
        Name = rawName,
        Set = function(_, optVal)
            if type(optVal) == "table" then
                if isMulti then
                    table.clear(selectedMap)
                    if #optVal > 0 then for _, v in ipairs(optVal) do selectedMap[tostring(v)] = true end
                    else for k, v in pairs(optVal) do if v == true then selectedMap[tostring(k)] = true end end end
                    valLabel.Text = getSummaryText()
                    refreshList(searchTb.Text)
                else
                    options = optVal
                    refreshList(searchTb.Text)
                end
            else
                selectedVal = optVal
                valLabel.Text = getSummaryText()
                refreshList(searchTb.Text)
                pcall(callback, optVal)
            end
        end,
        SetValues = function(_, newOpts) options = type(newOpts) == "table" and newOpts or {}; valLabel.Text = getSummaryText(); refreshList(searchTb.Text) end,
        UpdateValues = function(_, newOpts) options = type(newOpts) == "table" and newOpts or {}; valLabel.Text = getSummaryText(); refreshList(searchTb.Text) end,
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

-- BUTTON (Exact Gen4 38px Outlined Crimson Button + SourceSansPro TextScaled)
function PolarUI:AddButton(cfg, cb, overrideParent)
    ensurePrivileges()
    local rawName, callback
    if type(cfg) == "table" then
        rawName = cfg.Name or cfg.Title or cfg[1] or "Button"
        callback = cfg.Callback or function() end
    else
        rawName = tostring(cfg)
        callback = cb or function() end
    end

    local displayName = compactText(rawName, 26)
    local secObj = resolveSection(self, overrideParent)
    local col, ord = secObj:NextColumn()

    local btn = make("TextButton", {
        Name = "Button",
        Size = UDim2.new(1, 0, 0, 38),
        BackgroundColor3 = Tokens.Palette.AccentBright,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        AutoButtonColor = false,
        Text = "",
        LayoutOrder = ord,
        ZIndex = 4,
    }, col)
    make("UICorner", { CornerRadius = UDim.new(0, 10) }, btn)
    make("UIStroke", { Color = Tokens.Palette.AccentStroke, Thickness = 1.5, Transparency = 0.25, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, btn)

    local lbl = make("TextLabel", {
        Name = "Title",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.new(0.92, 0, 0.60, 0),
        BackgroundTransparency = 1,
        Text = displayName,
        FontFace = Tokens.Fonts.SemiBold,
        TextColor3 = Tokens.Palette.AccentBright,
        TextScaled = true,
        ZIndex = 2,
    }, btn)
    addTextLimit(lbl, 11, 20)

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
            if btn and btn.Parent then TweenService:Create(btn, TweenInfo.new(0.14), { BackgroundTransparency = 1 }):Play() end
        end)
        local ok, err = pcall(callback)
        if not ok then warn("[PolarUI V4 Button] " .. tostring(rawName) .. ": " .. tostring(err)) end
    end)

    registerControlInSearch(self, secObj, "Button", displayName, rawName, btn)

    return {
        Instance = btn,
        Name = rawName,
        Set = function(_, newName) lbl.Text = compactText(newName, 26) end,
        Fire = function(_) pcall(callback) end,
        Visible = function(_, b) btn.Visible = (b == nil) and (not btn.Visible) or (b == true) end,
    }
end

-- PARAGRAPH (Exact Gen4 SourceSansPro SemiBold Info Card)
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

    local secObj = resolveSection(self, overrideParent)
    local col, ord = secObj:NextColumn()

    local card = make("Frame", {
        Name = "Paragraph",
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        LayoutOrder = ord,
        ZIndex = 4,
    }, col)
    addGradientFrame(card, UDim.new(0, 10), Tokens.Gradients.RowFill, Tokens.Gradients.TileStroke, 2, -90, -85, 1)

    local content = make("Frame", {
        Name = "Content",
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        ZIndex = 2,
    }, card)
    make("UIPadding", { PaddingTop = UDim.new(0, 9), PaddingBottom = UDim.new(0, 9), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, content)
    make("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }, content)

    local titleLbl = make("TextLabel", {
        Name = "Title",
        Size = UDim2.new(1, 0, 0, 18),
        BackgroundTransparency = 1,
        RichText = true,
        Text = compactText(titleText, 28),
        FontFace = Tokens.Fonts.Bold,
        TextColor3 = Tokens.Palette.AccentNeon,
        TextSize = 15,
        TextTruncate = Enum.TextTruncate.AtEnd,
        TextXAlignment = Enum.TextXAlignment.Left,
        LayoutOrder = 1,
        ZIndex = 2,
    }, content)

    local descLbl = make("TextLabel", {
        Name = "DescLabel",
        Size = UDim2.new(1, 0, 0, 16),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        RichText = true,
        Text = tostring(descText),
        FontFace = Tokens.Fonts.SemiBold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextSize = 13,
        TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        LayoutOrder = 2,
        ZIndex = 2,
    }, content)

    registerControlInSearch(self, secObj, "Info", compactText(titleText, 24), titleText, card)

    return {
        Instance = card,
        Name = titleText,
        Desc = descLbl,
        Set = function(_, newCfg)
            if type(newCfg) == "table" then
                if newCfg.Title then titleLbl.Text = compactText(newCfg.Title, 28) end
                if newCfg.Text or newCfg.Desc or newCfg.Content then
                    descLbl.Text = tostring(newCfg.Text or newCfg.Desc or newCfg.Content)
                end
            else
                descLbl.Text = tostring(newCfg)
            end
        end,
        SetTitle = function(_, t) titleLbl.Text = compactText(t, 28) end,
        SetDesc = function(_, d) descLbl.Text = tostring(d) end,
        SetText = function(_, d) descLbl.Text = tostring(d) end,
        Visible = function(_, b) card.Visible = (b == nil) and (not card.Visible) or (b == true) end,
    }
end

-- TEXTBOX (Exact Gen4 86px Textbox2 + SourceSansPro TextScaled)
function PolarUI:AddTextBox(cfg, ph, def, cb, overrideParent)
    ensurePrivileges()
    local rawName, placeholder, defaultVal, callback
    if type(cfg) == "table" then
        rawName = cfg.Name or cfg.Title or cfg[1] or "Input"
        placeholder = cfg.PlaceholderText or cfg.Placeholder or "Type something ..."
        defaultVal = cfg.Default or cfg.Value or ""
        callback = cfg.Callback or function() end
    else
        rawName = tostring(cfg)
        placeholder = ph or "Type something ..."
        defaultVal = def or ""
        callback = cb or function() end
    end

    local displayName = compactText(rawName, 26)
    local secObj = resolveSection(self, overrideParent)
    local col, ord = secObj:NextColumn()

    local card = make("Frame", {
        Name = "Textbox2",
        Size = UDim2.new(1, 0, 0, 86),
        BackgroundTransparency = 1,
        LayoutOrder = ord,
        ZIndex = 4,
    }, col)
    addGradientFrame(card, UDim.new(0, 10), Tokens.Gradients.RowFill, Tokens.Gradients.TileStroke, 2, -90, -85, 1)

    local lbl = make("TextLabel", {
        Name = "Title",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0.06, 0, 0.22, 0),
        Size = UDim2.new(0.88, 0, 0.29, 0),
        BackgroundTransparency = 1,
        RichText = true,
        Text = displayName,
        FontFace = Tokens.Fonts.SemiBold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextScaled = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 2,
    }, card)
    addTextLimit(lbl, 10, 19)

    local boxWrap = make("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.65, 0),
        Size = UDim2.new(0.91, 0, 0, 34),
        BackgroundColor3 = Color3.fromRGB(0, 0, 0),
        BackgroundTransparency = 0.75,
        BorderSizePixel = 0,
        ZIndex = 2,
    }, card)
    make("UICorner", { CornerRadius = UDim.new(0, 8) }, boxWrap)
    local bst = make("UIStroke", { Color = Color3.fromRGB(255, 255, 255), Thickness = 2.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual }, boxWrap)
    make("UIGradient", {
        Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Tokens.Palette.AccentDark), ColorSequenceKeypoint.new(1, Tokens.Palette.AccentDark) }),
        Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.14, 1), NumberSequenceKeypoint.new(1, 1) }),
        Rotation = -90,
    }, bst)

    local tb = make("TextBox", {
        Name = "Box",
        Position = UDim2.new(0, 8, 0, 0),
        Size = UDim2.new(1, -16, 1, 0),
        BackgroundTransparency = 1,
        Text = tostring(defaultVal),
        PlaceholderText = tostring(placeholder),
        PlaceholderColor3 = Color3.fromRGB(128, 128, 128),
        FontFace = Tokens.Fonts.SemiBoldItalic,
        TextColor3 = Tokens.Palette.TextWhite,
        TextScaled = true,
        ClearTextOnFocus = false,
        ZIndex = 3,
    }, boxWrap)
    addTextLimit(tb, 10, 18)

    local winCfg = self.Window or _activeWindow
    local cfgKey = nil
    if winCfg and winCfg._IsExcludedConfigSection and not winCfg._IsExcludedConfigSection(secObj.Name) then
        cfgKey = tostring(self.Title or "") .. "::" .. tostring(secObj.Name or "") .. "::TextBox::" .. tostring(rawName)
    end
    local _isRestoring = false

    tb.FocusLost:Connect(function()
        if cfgKey and not _isRestoring and winCfg._RecordControl then
            winCfg:_RecordControl(cfgKey, tb.Text)
        end
        local ok, err = pcall(callback, tb.Text)
        if not ok then warn("[PolarUI V4 TextBox] " .. tostring(rawName) .. ": " .. tostring(err)) end
    end)

    if cfgKey and winCfg._GetSavedControl then
        local saved = winCfg:_GetSavedControl(cfgKey)
        if type(saved) == "string" and saved ~= "" then
            task.defer(function()
                if winCfg._IsAlive and not winCfg._IsAlive() then return end
                _isRestoring = true
                tb.Text = saved
                pcall(callback, tb.Text)
                _isRestoring = false
            end)
        end
    end

    registerControlInSearch(self, secObj, "Input", displayName, rawName, card)

    return {
        Instance = card,
        Name = rawName,
        Set = function(_, val) tb.Text = tostring(val); pcall(callback, tb.Text) end,
        GetValue = function(_) return tb.Text end,
        Visible = function(_, b) card.Visible = (b == nil) and (not card.Visible) or (b == true) end,
    }
end

-- COLOR PICKER (Exact Gen4 54px -> 146px HSV ColorPicker)
function PolarUI:AddColorPicker(cfg, def, cb, overrideParent)
    ensurePrivileges()
    local rawName = (type(cfg) == "table" and (cfg.Name or cfg.Title)) or tostring(cfg or "Color")
    local displayName = compactText(rawName, 22)
    local curColor = (type(cfg) == "table" and cfg.Default) or def or Tokens.Palette.AccentBright
    local callback = (type(cfg) == "table" and cfg.Callback) or cb or function() end

    local secObj = resolveSection(self, overrideParent)
    local col, ord = secObj:NextColumn()

    local h, s, v = curColor:ToHSV()
    local expanded = false

    local card = make("Frame", {
        Name = "ColorPicker",
        Size = UDim2.new(1, 0, 0, 52),
        BackgroundTransparency = 1,
        ClipsDescendants = true,
        LayoutOrder = ord,
        ZIndex = 4,
    }, col)
    addGradientFrame(card, UDim.new(0, 10), Tokens.Gradients.RowFill, Tokens.Gradients.TileStroke, 2, -90, -85, 1)

    local lbl = make("TextLabel", {
        Name = "Title",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0.06, 0, 0, 26),
        Size = UDim2.new(0.60, 0, 0, 26),
        BackgroundTransparency = 1,
        Text = displayName,
        FontFace = Tokens.Fonts.SemiBold,
        TextColor3 = Tokens.Palette.TextWhite,
        TextScaled = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 2,
    }, card)
    addTextLimit(lbl, 10, 19)

    local swatch = make("TextButton", {
        Name = "Colorbox",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(0.94, 0, 0, 26),
        Size = UDim2.new(0, 56, 0, 22),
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
        Position = UDim2.new(0.5, 0, 0, 54),
        Size = UDim2.new(0.92, 0, 0, 86),
        BackgroundTransparency = 1,
        ZIndex = 5,
    }, card)
    local rgb = make("ImageLabel", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.new(0.82, 0, 0.86, 0), Image = Tokens.Assets.ColorWheel, ScaleType = Enum.ScaleType.Stretch, ZIndex = 5 }, ctrl)
    make("UICorner", { CornerRadius = UDim.new(0, 5) }, rgb)
    local rgbDot = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(h, 0, 1 - s, 0), Size = UDim2.new(0, 6, 0, 6), BackgroundColor3 = Color3.fromRGB(255, 255, 255), BorderSizePixel = 1, ZIndex = 6 }, rgb)

    local valBar = make("ImageLabel", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.new(0.12, 0, 0.86, 0), Image = Tokens.Assets.ColorValue, ImageColor3 = Color3.fromHSV(h, s, 1), BackgroundColor3 = Color3.fromRGB(0, 0, 0), ZIndex = 5 }, ctrl)
    make("UICorner", { CornerRadius = UDim.new(0, 5) }, valBar)
    local valMark = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 1 - v, 0), Size = UDim2.new(1.2, 2, 0, 4), BackgroundColor3 = Color3.fromRGB(255, 255, 255), BorderSizePixel = 0, ZIndex = 6 }, valBar)

    local winCfg = self.Window or _activeWindow
    local cfgKey = nil
    if winCfg and winCfg._IsExcludedConfigSection and not winCfg._IsExcludedConfigSection(secObj.Name) then
        cfgKey = tostring(self.Title or "") .. "::" .. tostring(secObj.Name or "") .. "::Color::" .. tostring(rawName)
    end
    local _isRestoring = false

    local function applyColor()
        curColor = Color3.fromHSV(h, s, v)
        swatch.BackgroundColor3 = curColor
        valBar.ImageColor3 = Color3.fromHSV(h, s, 1)
        rgbDot.Position = UDim2.new(h, 0, 1 - s, 0)
        valMark.Position = UDim2.new(0.5, 0, 1 - v, 0)
        if cfgKey and not _isRestoring and winCfg._RecordControl then
            winCfg:_RecordControl(cfgKey, {
                math.floor(curColor.R * 255 + 0.5),
                math.floor(curColor.G * 255 + 0.5),
                math.floor(curColor.B * 255 + 0.5),
            })
        end
        pcall(callback, curColor)
    end

    if cfgKey and winCfg._GetSavedControl then
        local saved = winCfg:_GetSavedControl(cfgKey)
        if type(saved) == "table" and #saved == 3 then
            local r, g, b = tonumber(saved[1]), tonumber(saved[2]), tonumber(saved[3])
            if r and g and b then
                task.defer(function()
                    if winCfg._IsAlive and not winCfg._IsAlive() then return end
                    _isRestoring = true
                    h, s, v = Color3.fromRGB(math.clamp(r, 0, 255), math.clamp(g, 0, 255), math.clamp(b, 0, 255)):ToHSV()
                    applyColor()
                    _isRestoring = false
                end)
            end
        end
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
        TweenService:Create(card, TweenInfo.new(0.18, Enum.EasingStyle.Quart), { Size = UDim2.new(1, 0, 0, expanded and 146 or 52) }):Play()
    end)

    registerControlInSearch(self, secObj, "Color", displayName, rawName, card)

    return {
        Instance = card,
        Name = rawName,
        Set = function(_, col3) if typeof(col3) == "Color3" then h, s, v = col3:ToHSV(); applyColor() end end,
        GetValue = function(_) return curColor end,
        Visible = function(_, b) card.Visible = (b == nil) and (not card.Visible) or (b == true) end,
    }
end

return PolarUI
