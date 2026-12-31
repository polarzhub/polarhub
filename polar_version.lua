--[[
    ==============================================================================
    POLAR HUB | GLOBAL SEMANTIC VERSIONING & RELEASE REGISTRY (polar_version.lua)
    Single source of truth for Polar Hub version, build metadata, changelog,
    and safe read-only GitHub update checking.
    Exposed globally via:
      - Polar.Version / getgenv().PolarVersion
    Semantic Versioning: MAJOR.MINOR.PATCH (starts at 1.5.1)
    ==============================================================================
]]

local HttpService = game:GetService("HttpService")

local Polar = getgenv().Polar or {}
getgenv().Polar = Polar

local Version = {
    Major = 1,
    Minor = 9,
    Patch = 2,
    Current = "1.9.2",
    Tag = "v1.9.2",
    Codename = "Powerhouse",
    Channel = "Official",
    BuildNumber = 192,
    ReleaseDate = "2026-12-31",
    GameTarget = "Blox Fruits Update 31",
    RepoOwner = "polarzhub",
    RepoName = "polarhub",
    Branch = "main",
    Changelog = {
        {
            version = "1.9.2",
            date = "2026-12-31",
            highlights = {
                "Black Belt delega Auto Sail a Prehistoric para buscar la isla y detenerse al llegar",
                "Sea Events inicia el tween al barco aun con el asiento bloqueado temporalmente y vuelve a validar antes de sentarse",
                "Los acercamientos largos a barco/dealer usan el tween directo de Polar sin Home ni portales",
            },
        },
        {
            version = "1.9.1",
            date = "2026-12-31",
            highlights = {
                "Dojo aplica perfiles temporales por cinturon y mantiene separados los objetivos de Rojo, Amarillo y Negro",
                "Sea Events usa tween sin Home/portales al acercarse a timon, deck o dealer; solo alinea directamente en el tramo final",
                "Las rutas canceladas dejan de conducir, cazar o reparar y restauran la configuracion previa de Sea Events",
            },
        },
        {
            version = "1.9.0",
            date = "2026-12-31",
            highlights = {
                "Auto Pirate Raid para Castle on the Sea con agrupacion de NPC y prioridad al enemigo final",
                "Dojo sincroniza el progreso vivo de todos los cinturones y reclama Red tras Terrorshark/Rumbling",
                "Marine/Pirate valida SetTeam2 y confirma el equipo que aplico el servidor",
                "Forge/Contracts publican metadatos opcionales y snapshot de registro de solo lectura para Workbench",
                "Polar Function Workbench incorpora mapa de impacto Luau, MCP y guia de integracion actualizada",
            },
        },
        {
            version = "1.8.2",
            date = "2026-12-31",
            highlights = {
                "Prehistoric confirma reparaciones de roca con el estado del evento antes de contar contribucion",
                "Eggs y Dinosaur Bones requieren confirmacion del inventario y reintentan tras intentos fallidos",
                "Contracts usa GetMaxStack para apagar la subfuncion de huevos/huesos sin detener Fully",
                "Auto Start Event y Auto Hop pasan a ser subopciones de Fully Prehistoric; Hop queda opt-in",
            },
        },
        {
            version = "1.8.1",
            date = "2026-12-30",
            highlights = {
                "Polar Combat centraliza ClusterMobs con restauracion por propietario",
                "Auto Blaze agrupa Venomous Assailants y Hydra Enforcers antes del ataque",
                "Mastery conserva ClusterMobs como fachada compatible",
            },
        },
        {
            version = "1.8.0",
            date = "2026-12-30",
            highlights = {
                "Forge: solicitudes temporales de cambio con aprobación de 45 segundos y cesión cooperativa de recursos",
                "Contracts: features subordinadas dentro del contrato padre, sin tareas Forge duplicadas",
                "Dojo: Auto Unlock Draco y Auto Dragon Scale solicitan cambio antes de reemplazarse y respetan cooldown",
                "Polar Combat: publica las nueve capacidades y propaga contexto/cancelación a Buso y selección de objetivo",
            },
        },
        {
            version = "1.7.2",
            date = "2026-12-30",
            highlights = {
                "Forge: reconstruye leases desde el catalogo de recursos y valida los contextos",
                "Dojo: el cooldown apaga Auto Unlock sin bloquear el callback del toggle",
                "Dragon Scale: el farm vuelve a recibir movimiento y combate bajo Forge",
            },
        },
        {
            version = "1.7.1",
            date = "2026-12-30",
            highlights = {
                "Dojo: Auto Unlock Draco se apaga al detectar cooldown de cinturones",
                "Forge/Contracts: bloqueo cooldown aislado y control UI sincronizado",
            },
        },
        {
            version = "1.7.0",
            date = "2026-12-30",
            highlights = {
                "Polar Function Contracts: tipos, proveedores globales, dependencias y enlaces SyncUI",
                "Forge: tiempos límite de recursos y dependencias, timeout de pasos y cancelación por ciclo de vida",
                "Dojo y Prehistoric: contratos explícitos, política de Blaze Ember y callbacks bajo contexto Forge",
                "Guía de arquitectura y migración de funciones añadida",
            },
        },
        {
            version = "1.6.1",
            date = "2026-12-30",
            highlights = {
                "Dojo: detiene funciones dependientes del cooldown antes de pedir otra misión",
                "Blaze Embers: lee Polar Inventory, avisa al llegar a 99/99 y desactiva el control",
                "UI: controles programáticos sincronizados y bloqueables",
            },
        },
        {
            version = "1.6.0",
            date = "2026-12-30",
            highlights = {
                "Polar Live Graph: permisos atomicos y cancelacion revocable para Dojo/Prehistoric/Sea Events",
                "Polar SyncUI: visibilidad reactiva de controles Manual y Solo",
                "Combat y Teleport: capacidades con propietario, Home coordinado y tween maximo 230",
            },
        },
        {
            version = "1.5.35",
            date = "2026-12-30",
            highlights = {
                "Dojo: detiene rutas, caza y timon que el Belt habia iniciado",
                "Stop All: invalida el enrutador y deja el barco sin throttle ni steer",
                "Sea Events: apaga caza activa cuando Dojo restaura sus opciones",
            },
        },
        {
            version = "1.5.34",
            date = "2026-12-30",
            highlights = {
                "Dojo: cancela el movimiento al detectar el cooldown de 12h",
                "Dojo: conserva atajos con cancelacion inmediata entre pasos",
                "Tween Polar: limite maximo de velocidad reducido a 230",
            },
        },
        {
            version = "1.5.33",
            date = "2026-12-30",
            highlights = {
                "Elite Hunter: respeta la espera del servidor y evita viajar a isla incorrecta",
                "Purple Belt: reclama al confirmar 3 Elites aunque falte la mision cacheada",
                "Elite: limita reintentos de viaje y vuelve a escanear al llegar",
            },
        },
        {
            version = "1.5.32",
            date = "2026-12-30",
            highlights = {
                "Draco V2/V3: estados reales, requisitos de Beli y confirmacion de ascension",
                "Forge: cesion de Elite/Horned Man sin apagar Auto Draco",
                "Dojo: restauracion de modos secundarios y resultados de compra validados",
                "Carga local: polarhub_repo tiene prioridad sobre copias antiguas",
            },
        },
        {
            version = "1.5.31",
            date = "2026-12-30",
            highlights = {
                "Combat real: MaintainHover/ReleaseHover y loop 0.04s en Dojo/Prehistoric",
                "Dedup de NotificationStack (evita doble conteo de Blaze Embers)",
                "Retorno inmediato a Dragon Hunter y progreso X/3 visible",
            },
        },
        {
            version = "1.5.30",
            date = "2026-12-30",
            highlights = {
                "Fix Blaze Embers: Check antes de RequestQuest (evita error bruh?)",
                "Fix Polar.Combat:ExecuteAttack en Dojo y Prehistoric",
                "Throttle 2s en llamadas RF/DragonHunter (cero spam)",
            },
        },
        {
            version = "1.5.29",
            date = "2026-12-30",
            highlights = {
                "Fix critico Polar.Teleport:To y :Cancel (antes MoveTo nil)",
                "Coords reales Hydra: Wizard, Tamer y Uzoth + Draco V3 Horned Man",
                "UpdateProbe:Sea3 sin falsos DRIFT en Citizen/Elite/Horned Man",
            },
        },
        {
            version = "1.5.28",
            date = "2026-12-30",
            highlights = {
                "Fix Blaze Embers: fin de spam de Tree Farm (Silent + IsRunning)",
                "Deteccion exacta de fin de mision (+3 embers / aviso Dojo)",
                "Persecucion viva de BlazeEmber (EffectContainer.Ember)",
            },
        },
        {
            version = "1.5.27",
            date = "2026-12-30",
            highlights = {
                "Prehistoric grietas sin lava (standoff 34st + lift CalderaLava)",
                "Armas destructibles verificadas: Skull Guitar, Bazooka, Cannon",
                "Timer real Remotes.Raids/RaidTimer y rutas Polar.Travel",
            },
        },
        {
            version = "1.5.26",
            date = "2026-12-30",
            highlights = {
                "Prehistoric conectado: Volcanic Magnet + Scrap Metal + Ember",
                "Grietas con Skull Guitar (Destructible Physics) y timer 5m",
                "Bloqueos reales: Orange/Blue (2 jugadores), 12h CD y Draco V4",
            },
        },
        {
            version = "1.5.25",
            date = "2026-12-30",
            highlights = {
                "PREHISTORIC ISLAND dividido en Prehistoric Event y Dojo & Draco",
                "Nuevo polar_dragon_dojo.lua: 8 cinturones, Blaze Embers y NPCs",
                "Autopilot Unlock Draco (V1/V2/V3) y Unlock Dragonstorm",
            },
        },
        {
            version = "1.5.24",
            date = "2026-12-30",
            highlights = {
                "NPCs Prehistoric/Dojo: Fossil Expert, Hunter, Trainer, Wizard",
                "Craft real (RF/Craft): Dino Hood, T-Rex Skull, Magnet, DH/DS",
                "Cinturones Dojo reales (RF/GetCraftPlayerData) y Blaze Embers",
            },
        },
        {
            version = "1.5.23",
            date = "2026-12-30",
            highlights = {
                "Nuevo polar_prehistoric.lua en SEA ISLANDS -> Prehistoric",
                "Fully Prehistoric: Hunt, Event, Egg/Bones (99/99)",
                "Roles de aliados Auto/Manual (Volcano vs Defend NPCs)",
            },
        },
        {
            version = "1.5.22",
            date = "2026-12-30",
            highlights = {
                "Auto Sail: opcion Parar en Isla por isla elegida",
                "Soporte para Kitsune, Prehistoric, Mirage y Lairs",
                "Detiene barco, resetea toggle y notifica distancia",
            },
        },
        {
            version = "1.5.21",
            date = "2026-12-30",
            highlights = {
                "Fix Azure Ember real via Polar.Inventory.GetCount",
                "Target Embers tope 25 y Min Pray minimo 20",
                "Fully Kitsune tradea al instante al llegar al target",
            },
        },
        {
            version = "1.5.20",
            date = "2026-12-30",
            highlights = {
                "Fully Kitsune todo en uno: Hunt -> Wake -> Embers -> Trade",
                "Usa ShrineDialogPart + ProximityPrompt real de la isla",
                "Fix Zone Debug: muestra Kitsune Island y filtra Trials",
            },
        },
        {
            version = "1.5.19",
            date = "2026-12-30",
            highlights = {
                "Nuevo polar_kitsune.lua en SEA ISLANDS -> KITSUNE ISLAND",
                "Radar BlueMoonTimerTick, ESP Shrine/Embers y Auto Hunt",
                "Auto Wake, Azure Embers, Pray seguro y Forge P76",
            },
        },
        {
            version = "1.5.18",
            date = "2026-12-30",
            highlights = {
                "Sea Events reorganizado en 2x2 sin scroll",
                "Nuevo sub-menu SEA VOYAGE (5 tarjetas juntas)",
                "SEA ISLANDS, LEVIATHAN y FISHING como unicas",
            },
        },
        {
            version = "1.5.17",
            date = "2026-12-30",
            highlights = {
                "UI Update renovada con RichText y tarjetas limpias",
                "Fix Zone Debug: oculta overlays Festive Snow UUID",
            },
        },
        {
            version = "1.5.16",
            date = "2026-12-30",
            highlights = {
                "Polar Forge: 14 tareas en semaforo de prioridades",
                "PolarDB: RecordBossKill global sin duplicados",
                "Polar Events conectado a la Caja Negra",
            },
        },
        {
            version = "1.5.15",
            date = "2026-12-30",
            highlights = {
                "ESP bosses lejanos: timer Est. y coords FortBuilder",
                "Fix BossSystem listeners en hot-reload",
                "Debug Active (2) muestra ambos nombres",
            },
        },
        {
            version = "1.5.14",
            date = "2026-12-30",
            highlights = {
                "PolarDB por UserId: perfiles, export y backups",
                "Polar Forge: arbitro, Caja Negra y Update Probe",
                "Live Updater con toast interactivo de 12s",
            },
        },
        {
            version = "1.5.12",
            date = "2026-12-30",
            highlights = {
                "Sea 2 actualizado en vivo (Update 31, PlaceId 4442272183): Fajita -> Orbitus, 10 bosses con cooldowns reales (Jeremy 12m, Diamond/Orbitus 15m, Smoke/Ice Admiral 20m, Don Swan/Tide Keeper 30m, Core/Factory 90m), hot-reload guard y nuevo Boss Status + Event Radar",
                "Coordenadas oficiales Sea 2 corregidas en sea2.lua, polar_world.lua y polar_teleport.lua (Graveyard/Snow Quest Giver, Hot and Cold, Cursed Ship, Forgotten Island, Alchemist) y fix de falso positivo rip_indra en polar_timers.lua",
            },
        },
        {
            version = "1.5.11",
            date = "2026-12-30",
            highlights = {
                "Nuevo modulo global polar_codes.lua (25 codigos activos Update 31: 18 EXP, 3 Beli, 3 Reset, 1 Title, listo para Fragmentos)",
                "Botones especificos por categoria (2x EXP / Beli / Fragments / Title / Reset / All Safe) + selector individual + auto-escaner multi-fuente (Beebom + PocketTactics) de 1 sola ejecucion tras 5 min por servidor",
            },
        },
        {
            version = "1.5.10",
            date = "2026-12-30",
            highlights = {
                "Fix critico UI V4: corregido error de referencia adelantada WindowObj en botones Return (Config -> Mini / CHRISTMAS 2026 -> EVENTS -> Pages)",
                "Nuevo UI Guard & Error Boundary (safeUICall + recoverIfBlank): captura errores de UI en Polar.Diagnostics, muestra alerta visual y evita pantallas en blanco o atascadas",
            },
        },
        {
            version = "1.5.9",
            date = "2026-12-30",
            highlights = {
                "Events ahora usa sub-categoria anidada: Pages -> EVENTS -> CHRISTMAS 2026 -> 7 menus de Navidad (listo para futuros eventos)",
                "Nuevo polar_misc.lua: Movement V2 con atributos reales U31 (WaterWalking, DashLength, DashSpeed, SkyjumpBoost, NoClip reversible), FPS Boost/NoFog reversibles, Black AFK Screen, 3D Render toggle, FPS Cap, Team Switch, Anti-AFK, Auto Rejoin y Code Redeemer seguro",
                "Nuevo polar_alerts.lua conectado a Polar.Timers y stock real (Normal/Mirage GetFruits): alertas deduplicadas y Discord Webhook configurable",
            },
        },
        {
            version = "1.5.8",
            date = "2026-12-30",
            highlights = {
                "Auto-Save global en PolarHubConfig.json (controles, sliders, dropdowns, colores, favoritos y posiciones con guardado debounced y puerta segura Restore Farm Toggles en Info -> HUB CONFIG)",
                "Nuevo modulo global polar_server_hop.lua (Low Pop, Random, Best Bounty, Region, JobId, Rejoin, historial anti-bucle y Sea Travel con control InCombat)",
                "Boss Respawn Markers: soporte HH:MM:SS, fallback PlayerGui Adornee y cache oficial anclado a DistributedGameTime al salir de streaming",
                "Mantenimiento: 15 scripts legacy sin uso archivados fuera del repo activo",
            },
        },
        {
            version = "1.5.7",
            date = "2026-12-30",
            highlights = {
                "Nuevo motor global polar_timers.lua: calculadora exacta de Next Full Moon (MoonPhase U31 + reloj real), Next Chest Key Spawn (4h Caliz/Fist + detector en vivo), Next Fruit Spawn (60m/45m UTC), Normal/Mirage Stock Refresh (4h/2h UTC), Server Uptime real (DistributedGameTime) y Ping CV%",
                "Nueva seccion Info -> DEBUG OVERLAY para activar o desactivar cada fila del panel Debug a gusto del usuario con persistencia automatica",
            },
        },
        {
            version = "1.5.6",
            date = "2026-12-29",
            highlights = {
                "Nuevo icono rojo oficial de Polar Hub (polar_logo_red.png) y fix del clic para abrir/cerrar el orbe flotante (sin bloqueo por GUI inset)",
            },
        },
        {
            version = "1.5.5",
            date = "2026-12-29",
            highlights = {
                "UI V4.1: tipografia 100% SourceSansPro TextScaled exacta, navegacion real en 3 niveles (Pages -> Mini Cards con switch rapido + favoritos -> Config 2 columnas) y etiquetas cortas en todos los modulos",
            },
        },
        {
            version = "1.5.4",
            date = "2026-12-29",
            highlights = {
                "Migracion completa a Polar UI V4: Home hero, Pages con categorias/favoritos, Deep Search global, Debug Frame en vivo, Farm Details, Dock superior y orbe STOP TWEEN conectado al motor real",
            },
        },
        {
            version = "1.5.3",
            date = "2026-12-29",
            highlights = {
                "Sea Events: modos de aliado (cercania/seleccionados/alianza/marines), escaner automatico de asientos en barcos, confirmacion estricta y modo de pie en barcos grandes",
            },
        },
        {
            version = "1.5.2",
            date = "2026-12-29",
            highlights = {
                "Sea Events: espera continua de companeros al bajar del barco (sin combate) y frenado rapido",
            },
        },
        {
            version = "1.5.1",
            date = "2026-12-29",
            highlights = {
                "Nueva pestana Info con monitor de funciones activas y sistema de versiones (v1.5.1)",
                "Sea Events: selector global de barcos del mapa y sistema de tripulacion/co-conductor",
                "Modulos globales independientes: polar_teleport, polar_world y polar_inventory (Update 31)",
                "Sea 3 Quest Farm: Horned Man (Rainbow Haki), Citizen (Musketeer Hat) y radar NPCStreaming",
                "ESP Global 2D sin culling con soporte NewIslandLOD (Bayas, Cofres, Bosses, Mobs, Barcos)",
            },
        },
        {
            version = "1.5.0",
            date = "2026-12-28",
            highlights = {
                "Motor Sea Events Update 31 + Mapa 3D con Hybrid A* y evasion por capas",
                "Eventos Navidad 2026 + Motor Tree Farm con Skull Guitar",
                "Auto Buso Haki y rutas inteligentes con Home Point y portales cruzados",
            },
        },
    },
}

local _remoteCache = {
    checkedAt = 0,
    result = nil,
}
local REMOTE_CACHE_TTL = 60

function Version.Parse(verStr)
    if type(verStr) ~= "string" then return nil end
    local maj, min, pat = verStr:match("(%d+)%.(%d+)%.(%d+)")
    if not maj then return nil end
    return {
        major = tonumber(maj) or 0,
        minor = tonumber(min) or 0,
        patch = tonumber(pat) or 0,
    }
end

function Version.Compare(verA, verB)
    local a = type(verA) == "table" and verA or Version.Parse(verA)
    local b = type(verB) == "table" and verB or Version.Parse(verB)
    if not a or not b then return 0 end
    if a.major ~= b.major then return (a.major < b.major) and -1 or 1 end
    if a.minor ~= b.minor then return (a.minor < b.minor) and -1 or 1 end
    if a.patch ~= b.patch then return (a.patch < b.patch) and -1 or 1 end
    return 0
end

function Version.FormatNext(kind)
    kind = string.lower(tostring(kind or "patch"))
    if kind == "major" then
        return string.format("%d.0.0", Version.Major + 1)
    elseif kind == "minor" then
        return string.format("%d.%d.0", Version.Major, Version.Minor + 1)
    end
    return string.format("%d.%d.%d", Version.Major, Version.Minor, Version.Patch + 1)
end

function Version.GetCommitShort()
    local base = tostring(getgenv().PolarBaseURL or "")
    local sha = base:match("/([0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]+)")
    if sha and #sha >= 7 then
        return string.sub(sha, 1, 7)
    end
    if getgenv().PolarUseLocal == true then
        return "Local"
    end
    return "main"
end

function Version.GetSubTitle()
    return string.format(
        '<font color="#00E5FF">Blox Fruits</font> • <font color="#C084FC">%s</font> • <font color="#FFD700">%s</font>',
        Version.Tag,
        Version.Channel
    )
end

function Version.GetLastRemoteCheck()
    return _remoteCache.result
end

-- Safe read-only remote version check (parses raw polar_version.lua text; never executes remote code)
function Version.CheckRemoteUpdate(force)
    local now = os.clock()
    if not force and _remoteCache.result and (now - _remoteCache.checkedAt) < REMOTE_CACHE_TTL then
        return _remoteCache.result
    end

    local result = {
        status = "offline",
        localVer = Version.Current,
        remoteVer = nil,
        remoteDate = nil,
        remoteCodename = nil,
        remoteCommit = nil,
        checkedAt = os.time(),
        message = "Sin conexion a GitHub",
    }

    -- 1. Resolve latest commit SHA first so raw fetch bypasses Fastly refs/heads CDN cache
    local fullSha = nil
    local apiUrl = string.format(
        "https://api.github.com/repos/%s/%s/commits/%s?t=%d",
        Version.RepoOwner, Version.RepoName, Version.Branch, os.time()
    )
    local okApi, apiBody = pcall(function() return game:HttpGet(apiUrl) end)
    if okApi and type(apiBody) == "string" and #apiBody > 20 then
        local okJ, decoded = pcall(HttpService.JSONDecode, HttpService, apiBody)
        if okJ and type(decoded) == "table" and type(decoded.sha) == "string" and #decoded.sha >= 7 then
            fullSha = decoded.sha
            result.remoteCommit = string.sub(fullSha, 1, 7)
        end
    end

    -- 2. Fetch raw polar_version.lua by exact SHA first, then fallback to refs/heads/branch
    local candidateUrls = {}
    if fullSha then
        table.insert(candidateUrls, string.format(
            "https://raw.githubusercontent.com/%s/%s/%s/polar_version.lua",
            Version.RepoOwner, Version.RepoName, fullSha
        ))
    end
    table.insert(candidateUrls, string.format(
        "https://raw.githubusercontent.com/%s/%s/refs/heads/%s/polar_version.lua?t=%d",
        Version.RepoOwner, Version.RepoName, Version.Branch, os.time()
    ))

    for _, rawUrl in ipairs(candidateUrls) do
        local okVer, body = pcall(function() return game:HttpGet(rawUrl) end)
        if okVer and type(body) == "string" and #body > 40 then
            local rVer = body:match('Current%s*=%s*"([^"]+)"')
            local rDate = body:match('ReleaseDate%s*=%s*"([^"]+)"')
            local rCode = body:match('Codename%s*=%s*"([^"]+)"')
            local rBuild = tonumber(body:match('BuildNumber%s*=%s*(%d+)'))
            local rHl = body:match('highlights%s*=%s*{%s*"([^"]+)"')
            if rVer then
                result.remoteVer = rVer
                result.remoteDate = rDate
                result.remoteCodename = rCode
                result.remoteBuild = rBuild
                result.remoteHighlight = rHl
                result.fullSha = fullSha
                local cmp = Version.Compare(Version.Current, rVer)
                if cmp < 0 then
                    result.status = "update_available"
                    result.message = string.format("Nueva version v%s disponible (actual: v%s)", rVer, Version.Current)
                elseif cmp == 0 then
                    result.status = "up_to_date"
                    result.message = string.format("Al dia (v%s)", Version.Current)
                else
                    result.status = "ahead"
                    result.message = string.format("Build local adelantada (v%s > remoto v%s)", Version.Current, rVer)
                end
                break
            end
        end
    end

    _remoteCache.checkedAt = now
    _remoteCache.result = result
    return result
end

local function escapeRich(s)
    s = tostring(s or "")
    s = s:gsub("&", "&amp;")
    s = s:gsub("<", "&lt;")
    s = s:gsub(">", "&gt;")
    return s
end

function Version.FormatChangelogEntry(idx)
    local entry = Version.Changelog[idx]
    if not entry then return "" end
    local isLatest = (idx == 1)
    local hdrColor = isLatest and "#FF4D5A" or "#E5E7EB"
    local badge = isLatest and '  <font color="#4ADE80">LATEST</font>' or ""
    local lines = {
        string.format(
            '<b><font color="%s">v%s</font></b>  <font color="#9CA3AF">%s</font>%s',
            hdrColor, escapeRich(entry.version), escapeRich(entry.date), badge
        ),
    }
    for _, hl in ipairs(entry.highlights or {}) do
        table.insert(lines, string.format('  <font color="#FF4D5A">•</font> <font color="#E5E7EB">%s</font>', escapeRich(hl)))
    end
    return table.concat(lines, "\n")
end

function Version.FormatChangelogRange(startIdx, endIdx)
    startIdx = math.max(1, tonumber(startIdx) or 1)
    endIdx = math.min(#Version.Changelog, tonumber(endIdx) or 2)
    local blocks = {}
    for i = startIdx, endIdx do
        table.insert(blocks, Version.FormatChangelogEntry(i))
    end
    return table.concat(blocks, "\n\n")
end

function Version.FormatChangelog(maxEntries)
    maxEntries = tonumber(maxEntries) or 2
    return Version.FormatChangelogRange(1, maxEntries)
end

Version._Loaded = true
Polar.Version = Version
getgenv().PolarVersion = Version

return Version
