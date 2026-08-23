if SERVER then
    AddCSLuaFile()
end

local CurTime       = CurTime
local IsValid       = IsValid
local game_SinglePlayer = game.SinglePlayer
local math_abs      = math.abs
local math_floor    = math.floor
local math_max      = math.max
local math_random   = math.random
local math_Clamp    = math.Clamp
local string_find   = string.find
local string_lower  = string.lower
local string_format = string.format

local cv_cl_footsteps, cv_cl_timing, cv_cl_footstep_volume, cv_cl_foley, cv_cl_landing
local TERRAIN_CVARS = {}
local cl_cvars_loaded = false
local spClientPrefs = {}
local lastFallDamageEvent = {}

local TERRAIN_CONVAR_NAMES = {
    stone      = "iw4_cl_foot_stone",
    dirt       = "iw4_cl_foot_dirt",
    grass      = "iw4_cl_foot_grass",
    metal      = "iw4_cl_foot_metal",
    wood       = "iw4_cl_foot_wood",
    carpet     = "iw4_cl_foot_carpet",
    snow       = "iw4_cl_foot_snow",
    water      = "iw4_cl_foot_water",
    mud        = "iw4_cl_foot_mud",
    glass_dirt = "iw4_cl_foot_glass",
}

local DEFAULT_SP_PREFS = {
    footsteps = true,
    timing = true,
    landing = true,
}

local function GetServerConVarBool(name, defaultValue)
    if IW4Config and IW4Config.IsServerEditableConVar and IW4Config.IsServerEditableConVar(name) and IW4Config.GetServerBool then
        return IW4Config.GetServerBool(name, defaultValue)
    end

    local conVar = GetConVar(name)
    if not conVar then return defaultValue and true or false end
    return conVar:GetBool()
end

local function IsIW4Enabled()
    return GetServerConVarBool("iw4_enabled", true)
end

local NET_FOOTSTEP_PREFS = "IW4_FootstepPrefs"
local NET_FOOTSTEP_EVENT = "IW4_FootstepEvent"
local NET_LANDING_DAMAGE_EVENT = "IW4_LandingDamageEvent"

if SERVER then
    util.AddNetworkString(NET_FOOTSTEP_PREFS)
    util.AddNetworkString(NET_FOOTSTEP_EVENT)
    util.AddNetworkString(NET_LANDING_DAMAGE_EVENT)
end

local function EnsureClientCvars()
    if SERVER then return false end
    if cl_cvars_loaded then return true end

    cv_cl_footsteps = cv_cl_footsteps or GetConVar("iw4_cl_footsteps")
    cv_cl_timing    = cv_cl_timing    or GetConVar("iw4_cl_footstep_timing")
    cv_cl_footstep_volume = cv_cl_footstep_volume or GetConVar("iw4_cl_footstep_volume")
    cv_cl_foley     = cv_cl_foley     or GetConVar("iw4_cl_foley")
    cv_cl_landing   = cv_cl_landing   or GetConVar("iw4_cl_landing_sound")
    for surface, conVarName in pairs(TERRAIN_CONVAR_NAMES) do
        TERRAIN_CVARS[surface] = TERRAIN_CVARS[surface] or GetConVar(conVarName)
    end

    cl_cvars_loaded = cv_cl_footsteps ~= nil
        and cv_cl_timing ~= nil
        and cv_cl_footstep_volume ~= nil
        and cv_cl_foley ~= nil
        and cv_cl_landing ~= nil

    return cl_cvars_loaded
end

local function InvalidateClientCvars()
    cv_cl_footsteps = nil
    cv_cl_timing = nil
    cv_cl_footstep_volume = nil
    cv_cl_foley = nil
    cv_cl_landing = nil
    TERRAIN_CVARS = {}
    cl_cvars_loaded = false
end

if CLIENT then
    cvars.AddChangeCallback("iw4_cl_footsteps", InvalidateClientCvars, "IW4_Footsteps_InvalidateClientFootsteps")
    cvars.AddChangeCallback("iw4_cl_footstep_timing", InvalidateClientCvars, "IW4_Footsteps_InvalidateClientTiming")
    cvars.AddChangeCallback("iw4_cl_footstep_volume", InvalidateClientCvars, "IW4_Footsteps_InvalidateClientVolume")
    cvars.AddChangeCallback("iw4_cl_foley", InvalidateClientCvars, "IW4_Footsteps_InvalidateClientFoley")
    cvars.AddChangeCallback("iw4_cl_landing_sound", InvalidateClientCvars, "IW4_Footsteps_InvalidateClientLanding")
    for surface, conVarName in pairs(TERRAIN_CONVAR_NAMES) do
        cvars.AddChangeCallback(conVarName, InvalidateClientCvars, "IW4_Footsteps_InvalidateTerrain_" .. surface)
    end
end

local STEP_INTERVAL_SPRINT = 0.320
local STEP_INTERVAL_RUN    = 0.480
local STEP_INTERVAL_WALK   = 0.650
local STEP_INTERVAL_CROUCH = 0.800

local WEAPON_STEP_INTERVAL_MULTIPLIERS = {
    pistol = 0.80,
    smg = 0.80,
    rifle = 0.80,
    shotgun = 0.82,
    mg = 0.85,
    sniper = 0.80,
    rocketlauncher = 0.85,
    riotshield = 0.80,
    special = 0.80,
}

local WEAPON_STEP_CLASS_ALIASES = {
    autorifle = "rifle",
    spread = "shotgun",
    launcher = "rocketlauncher",
    rpg = "rocketlauncher",
    explosive = "special",
    grenade = "special",
    c4 = "special",
    m203 = "special",
    hold = "special",
    briefcase = "special",
    throwingknife = "special",
}

local WEAPON_STEP_NAME_CLASSES = {
    mg = { "m240", "mg4", "rpd", "sa80", "aug", "m60", "m249", "mk46", "pkp", "l86", "saw", "lmg", "hbar", "heavygun" },
    sniper = { "barrett", "cheytac", "intervention", "m21", "wa2000", "m40", "m40a3", "r700", "dragunov", "msr", "rsass", "as50", "awm", "svd", "sniper" },
    shotgun = { "aa12", "spas", "striker", "m1014", "model1887", "1887", "ranger", "w1200", "winchester", "usas", "ksg", "shotgun", "shotty" },
    rocketlauncher = { "javelin", "stinger", "rpg", "at4", "smaw", "xm25", "m79", "thumper", "launcher" },
    smg = { "mp5", "mp5k", "ump45", "p90", "uzi", "kriss", "vector", "pp2000", "tmp", "skorpion", "ak74u", "mp7", "mp9", "pm9", "fmg9", "smg" },
    pistol = { "usp", "m9", "beretta", "deserteagle", "deagle", "coltanaconda", "anaconda", "magnum", "revolver", "mk23", "fiveseven", "p99", "pistol" },
    rifle = { "m4", "m4a1", "m16", "ak47", "scar", "scarh", "scarl", "famas", "fal", "fn2000", "f2000", "masada", "acr", "tavor", "g36", "g36c", "g3", "m14", "mk14", "cm901", "fad", "qbz", "mcx", "rifle" },
}

local WEAPON_STEP_NAME_CLASS_ORDER = { "mg", "sniper", "shotgun", "rocketlauncher", "smg", "pistol", "rifle" }

local ARC9_WEAPON_CATEGORY_TO_STEP_CLASS = {
    [1] = "pistol",
    [2] = "shotgun",
    [3] = "smg",
    [4] = "rifle",
    [5] = "sniper",
    [6] = "rocketlauncher",
    [7] = "riotshield",
}

local WALK_SPEED_RATIO = 0.55

local SURFACE_MAP = {
    ["concrete"]     = "stone",
    ["concrete_block"] = "stone",
    ["boulder"]      = "stone",
    ["rock"]         = "stone",
    ["brick"]        = "stone",
    ["tile"]         = "stone",
    ["plaster"]      = "stone",
    ["asphalt"]      = "stone",

    ["dirt"]         = "dirt",
    ["gravel"]       = "dirt",
    ["sand"]         = "dirt",
    ["mud"]          = "mud",

    ["grass"]        = "grass",
    ["foliage"]      = "grass",

    ["metal"]        = "metal",
    ["solidmetal"]   = "metal",
    ["metalpanel"]   = "metal",
    ["metalvent"]    = "metal",
    ["metalgrate"]   = "metal",
    ["chainlink"]    = "metal",
    ["weapon"]       = "metal",

    ["wood"]         = "wood",
    ["wood_solid"]   = "wood",
    ["wood_plank"]   = "wood",
    ["wood_panel"]   = "wood",
    ["wood_crate"]   = "wood",

    ["carpet"]       = "carpet",
    ["rubber"]       = "carpet",
    ["plastic"]      = "carpet",
    ["cloth"]        = "carpet",
    ["paper"]        = "carpet",

    ["snow"]         = "snow",
    ["ice"]          = "snow",

    ["water"]        = "water",

    ["glass"]        = "glass_dirt",
}

local SURFACE_VARIATIONS = {
    ["stone"]       = 4,
    ["dirt"]        = 4,
    ["mud"]         = 4,
    ["grass"]       = 4,
    ["metal"]       = 4,
    ["wood"]        = 4,
    ["carpet"]      = 4,
    ["snow"]        = 4,
    ["water"]       = 5,
    ["glass_dirt"]  = 4,
}

local LANDING_SURFACES = {
    ["stone"] = true, ["dirt"] = true, ["grass"] = true, ["metal"] = true,
    ["wood"] = true, ["carpet"] = true, ["snow"] = true, ["water"] = true,
}

local FOLEY_COUNT = 6
local FOLEY_SPRINT_COUNT = 6
local DEFAULT_FOOTSTEP_VOLUME = 0.55

local SURFACE_PITCH = {
    ["metal"] = { 85, 95 },
}
local DEFAULT_PITCH = { 95, 105 }

local function GetSinglePlayerPrefs(ply)
    return spClientPrefs[ply] or DEFAULT_SP_PREFS
end

local function ShouldOverrideFootstepAudio(ply)
    if CLIENT then
        EnsureClientCvars()
        return cv_cl_footsteps and cv_cl_footsteps:GetBool() or false
    end

    if game_SinglePlayer() and IsValid(ply) then
        return GetSinglePlayerPrefs(ply).footsteps
    end

    return false
end

local function ShouldUseMW2Timing(ply)
    if CLIENT then
        EnsureClientCvars()
        return cv_cl_timing and cv_cl_timing:GetBool() or false
    end

    if game_SinglePlayer() and IsValid(ply) then
        return GetSinglePlayerPrefs(ply).timing
    end

    return false
end

local function ShouldOverrideLandingAudio(ply)
    if CLIENT then
        EnsureClientCvars()
        return cv_cl_landing and cv_cl_landing:GetBool() or false
    end

    if game_SinglePlayer() and IsValid(ply) then
        return GetSinglePlayerPrefs(ply).landing
    end

    return false
end

local function IsPlayerProne(ply)
    if not IsValid(ply) then return false end

    if ply.IW4IsProne and ply:IW4IsProne() then
        return true
    end

    if ply:GetNW2Bool("IW4Prone", false) then
        return true
    end

    return IW4Prone
        and IW4Prone.GetState
        and IW4Prone.STATE_PRONE
        and IW4Prone.GetState(ply) == IW4Prone.STATE_PRONE
end

local function ShouldPlayFootstep(ply)
    if IsPlayerProne(ply) then
        return false
    end

    if GetServerConVarBool("iw4_silent_crouch", true) then
        if ply:Crouching() then
            return false
        end
    end
    if GetServerConVarBool("iw4_silent_ads", true) then
        local wep = ply:GetActiveWeapon()
        if IsValid(wep) and wep.IsTFAWeapon and wep.GetIronSights and wep:GetIronSights() then
            return false
        end
    end
    return true
end

local function ResolveSurface(ent, pos)
    if ent:IsPlayer() and ent:WaterLevel() >= 1 then
        return "water"
    end

    local tr = util.TraceLine({
        start = pos + Vector(0, 0, 5),
        endpos = pos - Vector(0, 0, 10),
        filter = ent,
    })
    local propName = util.GetSurfacePropName(tr.SurfaceProps) or "concrete"
    if propName == "" or propName == "default" then propName = "concrete" end

    local mapped = SURFACE_MAP[propName]
    if mapped then return mapped end

    if string_find(propName, "wood", 1, true)  then return "wood" end
    if string_find(propName, "metal", 1, true) then return "metal" end
    if string_find(propName, "dirt", 1, true)  then return "dirt" end
    if string_find(propName, "grass", 1, true) then return "grass" end
    if string_find(propName, "sand", 1, true)  then return "dirt" end
    if string_find(propName, "snow", 1, true)  then return "snow" end
    if string_find(propName, "ice", 1, true)   then return "snow" end
    if string_find(propName, "glass", 1, true) then return "glass_dirt" end

    return "stone"
end

local function GetFootstepPath(surface)
    local count = SURFACE_VARIATIONS[surface] or 4
    local idx = math_random(1, count)
    if surface == "water" then
        return "cod/footsteps/foot_water_shallow" .. idx .. ".wav"
    end

    return "cod/footsteps/foot_" .. surface .. string_format("%02d", idx) .. ".wav"
end

local BREATH_VOLUME = 0.1

local function GetFoleyPath(mode)
    if mode == "sprint" then
        if math_random(2) == 1 then
            return "cod/footsteps/foly_gear_rattle_sprint" .. math_random(1, FOLEY_SPRINT_COUNT) .. ".wav"
        end
        return "cod/footsteps/foly_gear_rattle" .. math_random(1, FOLEY_COUNT) .. ".wav"
    end

    if mode == "run" then
        if math_random(2) == 1 then
            return "cod/footsteps/foly_gear_rattle" .. math_random(1, FOLEY_COUNT) .. ".wav"
        end
        return "cod/footsteps/foly_gear_rattle_walk" .. math_random(1, FOLEY_COUNT) .. ".wav"
    end

    if mode == "prone" then
        local roll = math_random(15)
        if roll > 12 then
            return nil, "cod/footsteps/mrk_breathing0" .. (roll - 12) .. ".wav"
        end
        return "cod/footsteps/foly_gear_rattle_walk" .. math_random(1, FOLEY_COUNT) .. ".wav"
    end

    return "cod/footsteps/foly_gear_rattle_walk" .. math_random(1, FOLEY_COUNT) .. ".wav"
end

local function GetLandingPath(surface)
    local landSurf = LANDING_SURFACES[surface] and surface or "stone"
    return "cod/footsteps/land_" .. landSurf .. ".wav"
end

local function GetFootstepMoveSpeed(ply, moveType)
    local velocity = ply:GetVelocity()
    if moveType == MOVETYPE_LADDER then
        return math_max(velocity:Length2D(), math_abs(velocity.z))
    end

    return velocity:Length2D()
end

local function NormalizeStepWeaponClass(className)
    if not className or className == "" then return nil end

    className = string_lower(tostring(className))
    className = WEAPON_STEP_CLASS_ALIASES[className] or className

    if WEAPON_STEP_INTERVAL_MULTIPLIERS[className] then
        return className
    end

    return nil
end

local function NormalizeString(value)
    if not value then return "" end
    return string_lower(tostring(value))
end

local function MatchWeaponNameClass(text)
    if text == "" then return nil end

    for orderIndex = 1, #WEAPON_STEP_NAME_CLASS_ORDER do
        local stepClass = WEAPON_STEP_NAME_CLASS_ORDER[orderIndex]
        local needles = WEAPON_STEP_NAME_CLASSES[stepClass]

        for i = 1, #needles do
            if string_find(text, needles[i], 1, true) then
                return stepClass
            end
        end
    end

    return nil
end

local function GetWeaponStepClass(ply)
    local wep = IsValid(ply) and ply:GetActiveWeapon() or nil
    if not IsValid(wep) then return "rifle" end

    local declaredClass = NormalizeStepWeaponClass(wep.IW4FootstepClass)
        or NormalizeStepWeaponClass(wep.IW4WeaponClass)
        or NormalizeStepWeaponClass(wep.PlayerAnimType)
        or NormalizeStepWeaponClass(wep.playerAnimType)
        or NormalizeStepWeaponClass(wep.WeaponClass)
        or NormalizeStepWeaponClass(wep.weaponClass)
    if declaredClass then return declaredClass end

    local className = wep.GetClass and NormalizeString(wep:GetClass()) or ""
    local printName = NormalizeString(wep.PrintName)
    local categoryName = NormalizeString(wep.Category)
    local modelName = NormalizeString(wep.ViewModel) .. " " .. NormalizeString(wep.WorldModel)
    local nameClass = MatchWeaponNameClass(className)
        or MatchWeaponNameClass(printName)
        or MatchWeaponNameClass(categoryName)
        or MatchWeaponNameClass(modelName)
    if nameClass then return nameClass end

    local arc9Category = tonumber(wep.ARC9WeaponCategory)
    local arc9Class = arc9Category and ARC9_WEAPON_CATEGORY_TO_STEP_CLASS[arc9Category]
    if arc9Class then return arc9Class end

    local holdType = wep.GetHoldType and NormalizeString(wep:GetHoldType()) or ""
    if holdType == "pistol" or holdType == "revolver" or holdType == "duel" then return "pistol" end
    if holdType == "smg" or holdType == "smg1" then return "smg" end
    if holdType == "shotgun" then return "shotgun" end
    if holdType == "rpg" then return "rocketlauncher" end
    if holdType == "grenade" or holdType == "slam" or holdType == "passive" then return "special" end

    return "rifle"
end

local function GetWeaponStepIntervalMultiplier(ply)
    return WEAPON_STEP_INTERVAL_MULTIPLIERS[GetWeaponStepClass(ply)] or WEAPON_STEP_INTERVAL_MULTIPLIERS.rifle or 1
end

local function GetFootstepVolume()
    EnsureClientCvars()
    if not cv_cl_footstep_volume then return DEFAULT_FOOTSTEP_VOLUME end
    return math_Clamp(cv_cl_footstep_volume:GetFloat(), 0, 1)
end

local function PlayLandingDamageSound(ply)
    if SERVER then return end
    if not IsValid(ply) or not ShouldOverrideLandingAudio(ply) then return end

    ply:EmitSound("cod/footsteps/land_damage0" .. math_random(1, 2) .. ".wav", 80, math_random(95, 105), 1, CHAN_AUTO)
end

local GetStepData

local function GetStepInterval(ply, moveType, speed2D)
    if moveType == MOVETYPE_LADDER then
        return STEP_INTERVAL_RUN, false
    end

    if ply.IW4IsProne and ply:IW4IsProne() then
        local proneSpeed = math_max(IW4Prone and IW4Prone.GetSpeed and IW4Prone.GetSpeed(ply) or 28.5, 1)
        local scaledInterval = (STEP_INTERVAL_CROUCH * 1.4) * (proneSpeed / math_max(speed2D, 1))
        return math_Clamp(scaledInterval, STEP_INTERVAL_CROUCH, STEP_INTERVAL_CROUCH * 1.75), false
    end

    local data = GetStepData(ply)
    local justStartedMoving = not data.wasMoving

    local walkSpeed = math_max(ply:GetWalkSpeed(), 1)
    local runSpeed = math_max(ply:GetRunSpeed(), walkSpeed)
    local crouchSpeed = math_max(walkSpeed * ply:GetCrouchedWalkSpeed(), 1)
    local baseInterval = STEP_INTERVAL_RUN
    local referenceSpeed = walkSpeed
    local isSprinting = IW4Sprint and IW4Sprint.IsActive and IW4Sprint.IsActive(ply) or ply:IsSprinting()
    if ply:Crouching() then
        baseInterval = STEP_INTERVAL_CROUCH
        referenceSpeed = crouchSpeed
    elseif isSprinting and speed2D > walkSpeed * 1.1 then
        baseInterval = STEP_INTERVAL_SPRINT
        referenceSpeed = runSpeed
    elseif justStartedMoving then
        baseInterval = STEP_INTERVAL_RUN
        referenceSpeed = walkSpeed
    elseif speed2D < walkSpeed * 0.7 then
        baseInterval = STEP_INTERVAL_WALK
        referenceSpeed = walkSpeed * WALK_SPEED_RATIO
    end

    local classInterval = baseInterval * GetWeaponStepIntervalMultiplier(ply)
    local effectiveSpeed = speed2D
    if justStartedMoving then
        effectiveSpeed = math_max(effectiveSpeed, referenceSpeed)
    end

    local scaledInterval = classInterval * (referenceSpeed / math_max(effectiveSpeed, 1))
    return math_Clamp(scaledInterval, classInterval * 0.75, classInterval * 1.35), isSprinting
end

local function PlayMW2Footstep(ply, isSprinting)
    if SERVER then return end
    EnsureClientCvars()
    if not cv_cl_footsteps or not cv_cl_footsteps:GetBool() then return end

    local pos = ply:GetPos()
    local surface = ResolveSurface(ply, pos)
    local tcv = TERRAIN_CVARS[surface]
    if tcv and not tcv:GetBool() then return end

    local stepPath = GetFootstepPath(surface)
    local pitchRange = SURFACE_PITCH[surface] or DEFAULT_PITCH
    local pitch = math_random(pitchRange[1], pitchRange[2])
    local footstepVolume = GetFootstepVolume()
    ply:EmitSound(stepPath, 75, pitch, footstepVolume, CHAN_AUTO)
    if cv_cl_foley and cv_cl_foley:GetBool() then
        local mode = "run"
        if isSprinting then
            mode = "sprint"
        elseif ply.IW4IsProne and ply:IW4IsProne() then
            mode = "prone"
        elseif ply:Crouching() then
            mode = "walk"
        end

        local rattle, breath = GetFoleyPath(mode)
        if rattle then
            ply:EmitSound(rattle, 75, pitch, 0.2, CHAN_AUTO)
        end
        if breath then
            ply:EmitSound(breath, 75, math_random(95, 105), BREATH_VOLUME, CHAN_AUTO)
        end
    end
end

local stepData = {}

GetStepData = function(ply)
    local idx = ply:EntIndex()
    if not stepData[idx] then
        stepData[idx] = {
            nextStep = 0,
            wasOnGround = true,
            wasMoving = false,
            lastAirborneZ = 0,
        }
    end
    return stepData[idx]
end

if SERVER then
    net.Receive(NET_FOOTSTEP_PREFS, function(_, ply)
        if not IsValid(ply) then return end

        spClientPrefs[ply] = {
            footsteps = net.ReadBool(),
            timing = net.ReadBool(),
            landing = net.ReadBool(),
        }
    end)
    hook.Add("PostEntityTakeDamage", "CoD_MW2_LandingDamage", function(ent, dmginfo, wasDamageTaken)
        if not IsIW4Enabled() then return end
        if not wasDamageTaken or not IsValid(ent) or not ent:IsPlayer() then return end
        if not dmginfo:IsFallDamage() or dmginfo:GetDamage() <= 0 then return end

        local ct = CurTime()
        local lastEvent = lastFallDamageEvent[ent] or 0
        if ct - lastEvent < 0.1 then return end

        lastFallDamageEvent[ent] = ct

        net.Start(NET_LANDING_DAMAGE_EVENT)
        net.WriteEntity(ent)
        net.Broadcast()
    end)
else
    local function ResetLocalStepState()
        local ply = LocalPlayer()
        if not IsValid(ply) then return end

        local data = GetStepData(ply)
        data.nextStep = 0
        data.wasOnGround = ply:OnGround()
        data.wasMoving = false
        data.lastAirborneZ = 0
    end

    local function SyncSinglePlayerPrefs()
        if not game_SinglePlayer() then return end

        EnsureClientCvars()
        if not cv_cl_footsteps or not cv_cl_timing or not cv_cl_landing then return end

        net.Start(NET_FOOTSTEP_PREFS)
        net.WriteBool(cv_cl_footsteps:GetBool())
        net.WriteBool(cv_cl_timing:GetBool())
        net.WriteBool(cv_cl_landing:GetBool())
        net.SendToServer()
    end

    hook.Add("InitPostEntity", "CoD_MW2_SyncFootstepPrefs", function()
        SyncSinglePlayerPrefs()
        ResetLocalStepState()
    end)
    cvars.AddChangeCallback("iw4_cl_footsteps", function()
        SyncSinglePlayerPrefs()
        ResetLocalStepState()
    end, "CoD_MW2_SyncFootsteps")
    cvars.AddChangeCallback("iw4_cl_footstep_timing", function()
        SyncSinglePlayerPrefs()
        ResetLocalStepState()
    end, "CoD_MW2_SyncTiming")
    cvars.AddChangeCallback("iw4_cl_landing_sound", function()
        SyncSinglePlayerPrefs()
    end, "CoD_MW2_SyncLanding")
    net.Receive(NET_FOOTSTEP_EVENT, function()
        local ply = net.ReadEntity()
        local isSprinting = net.ReadBool()
        local isTimedEvent = net.ReadBool()
        if not IsValid(ply) then return end
        if isTimedEvent and not ShouldUseMW2Timing(ply) then return end
        if not isTimedEvent and ShouldUseMW2Timing(ply) then return end

        if ShouldPlayFootstep(ply) then
            PlayMW2Footstep(ply, isSprinting)
        end
    end)
    net.Receive(NET_LANDING_DAMAGE_EVENT, function()
        local ply = net.ReadEntity()
        if IsValid(ply) then
            PlayLandingDamageSound(ply)
        end
    end)
end

hook.Add("PlayerDisconnected", "CoD_MW2_Step_Cleanup", function(ply)
    stepData[ply:EntIndex()] = nil
    if SERVER then
        spClientPrefs[ply] = nil
        lastFallDamageEvent[ply] = nil
    end
end)
hook.Add("PlayerStepSoundTime", "CoD_MW2_FootstepTiming", function(ply, stepType, walking)
    if SERVER or game_SinglePlayer() then return end

    if not IsIW4Enabled() then return end
    if not ShouldOverrideFootstepAudio(ply) or not ShouldUseMW2Timing(ply) then return end

    local moveType = ply:GetMoveType()
    if moveType == MOVETYPE_NOCLIP then return end

    local speed2D = GetFootstepMoveSpeed(ply, moveType)
    if speed2D < 10 and moveType ~= MOVETYPE_LADDER then return end

    local interval = GetStepInterval(ply, moveType, speed2D)
    return math_floor(interval * 1000)
end)
hook.Add("PlayerFootstep", "CoD_MW2_Footsteps", function(ply, pos, foot, sound, volume, rf)
    if not IsIW4Enabled() then return end

    if IsPlayerProne(ply) then
        return true
    end

    local overrideFootsteps = ShouldOverrideFootstepAudio(ply)
    if CLIENT then
        if not overrideFootsteps then return end

        if ply == LocalPlayer() and not IsFirstTimePredicted() then
            return true
        end

        if not game_SinglePlayer() then
            return true
        end

        if ShouldPlayFootstep(ply) then
            PlayMW2Footstep(ply, IW4Sprint and IW4Sprint.IsActive and IW4Sprint.IsActive(ply) or ply:IsSprinting())
        end

        return true
    end

    if not game_SinglePlayer() and ShouldPlayFootstep(ply) then
        net.Start(NET_FOOTSTEP_EVENT)
        net.WriteEntity(ply)
        net.WriteBool(IW4Sprint and IW4Sprint.IsActive and IW4Sprint.IsActive(ply) or ply:IsSprinting())
        net.WriteBool(false)
        net.Broadcast()
    end

    if game_SinglePlayer() and overrideFootsteps then
        if not ShouldUseMW2Timing(ply) and ShouldPlayFootstep(ply) then
            net.Start(NET_FOOTSTEP_EVENT)
            net.WriteEntity(ply)
            net.WriteBool(IW4Sprint and IW4Sprint.IsActive and IW4Sprint.IsActive(ply) or ply:IsSprinting())
            net.WriteBool(false)
            net.Send(ply)
        end

        return true
    end
end)
hook.Add("Think", "CoD_MW2_FootstepTick", function()
    if SERVER then
        if game_SinglePlayer() then return end
        if not IsIW4Enabled() then return end

        local ct = CurTime()
        local players = player.GetAll()
        for i = 1, #players do
            local ply = players[i]
            if IsValid(ply) and ply:Alive() then
                local data = GetStepData(ply)
                local mt = ply:GetMoveType()
                local onGround = ply:OnGround()
                local shouldTickFootsteps = mt ~= MOVETYPE_NOCLIP and (onGround or mt == MOVETYPE_LADDER)
                if shouldTickFootsteps then
                    local moveSpeed = GetFootstepMoveSpeed(ply, mt)
                    if moveSpeed < 10 and mt ~= MOVETYPE_LADDER then
                        data.nextStep = 0
                        data.wasMoving = false
                    elseif not ShouldPlayFootstep(ply) then
                        data.nextStep = 0
                        data.wasMoving = false
                    elseif ct >= data.nextStep then
                        local interval, isSprinting = GetStepInterval(ply, mt, moveSpeed)
                        net.Start(NET_FOOTSTEP_EVENT)
                        net.WriteEntity(ply)
                        net.WriteBool(isSprinting)
                        net.WriteBool(true)
                        net.Broadcast()
                        data.nextStep = ct + interval
                        data.wasMoving = true
                    end
                else
                    data.nextStep = 0
                    data.wasMoving = false
                end
            end
        end

        return
    end

    if not IsIW4Enabled() then return end
    if not EnsureClientCvars() then return end

    local localPlayer = LocalPlayer()
    local useSelfTimedFootsteps = game_SinglePlayer() and IsValid(localPlayer)
        and ShouldOverrideFootstepAudio(localPlayer)
        and ShouldUseMW2Timing(localPlayer)
    local ct = CurTime()
    local players = player.GetAll()
    for i = 1, #players do
        local ply = players[i]
        if IsValid(ply) and ply:Alive() then
            local data = GetStepData(ply)
            local mt = ply:GetMoveType()
            local onGround = ply:OnGround()
            if mt ~= MOVETYPE_NOCLIP and mt ~= MOVETYPE_LADDER then
                if not onGround then
                    data.lastAirborneZ = ply:GetVelocity().z

                    local z = ply:GetPos().z
                    data.airborneApexZ = math_max(data.airborneApexZ or z, z)
                elseif not data.wasOnGround then
                    if ShouldOverrideLandingAudio(ply) and ply:WaterLevel() < 1 then
                        local fallSpeed = math_abs(data.lastAirborneZ)
                        local fallHeight = math_max((data.airborneApexZ or ply:GetPos().z) - ply:GetPos().z, 0)
                        local heightFrac = math_Clamp(fallHeight / 240, 0, 1)
                        if fallHeight > 4 and ct >= (data.nextGearLandAt or 0) then
                            data.nextGearLandAt = ct + 0.2
                            ply:EmitSound("cod/footsteps/foly_gear_land" .. math_random(1, 6) .. ".wav",
                                75, math_random(96, 104), math_Clamp(0.05 + heightFrac * 0.7, 0.3, 1.0), CHAN_BODY)
                        end

                        if fallSpeed > 10 then
                            local surface = ResolveSurface(ply, ply:GetPos())
                            local landPath = GetLandingPath(surface)
                            local pitch = math_random(95, 105)
                            local vol = math_Clamp(0.4 + heightFrac * 0.6, 0.4, 1.0)
                            ply:EmitSound(landPath, 75, pitch, vol, CHAN_AUTO)
                        end
                    end

                    data.airborneApexZ = nil
                    data.lastAirborneZ = 0
                end
            else
                data.lastAirborneZ = 0
            end

            data.wasOnGround = onGround

            local shouldTickFootsteps = useSelfTimedFootsteps
                and mt ~= MOVETYPE_NOCLIP
                and (onGround or mt == MOVETYPE_LADDER)
            if shouldTickFootsteps then
                local speed2D = GetFootstepMoveSpeed(ply, mt)
                local canPlayFootstep = ShouldPlayFootstep(ply)
                if speed2D < 10 then
                    data.nextStep = 0
                    data.wasMoving = false
                elseif not canPlayFootstep then
                    data.nextStep = 0
                    data.wasMoving = false
                elseif ct >= data.nextStep then
                    local interval, isSprinting = GetStepInterval(ply, mt, speed2D)
                    if mt == MOVETYPE_LADDER then
                        local tcv = TERRAIN_CVARS["metal"]
                        if not tcv or tcv:GetBool() then
                            local pitch = math_random(95, 105)
                            ply:EmitSound(GetFootstepPath("metal"), 75, pitch, GetFootstepVolume(), CHAN_AUTO)
                            if cv_cl_foley and cv_cl_foley:GetBool() then
                                ply:EmitSound(GetFoleyPath("walk"), 75, pitch, 0.2, CHAN_AUTO)
                            end
                        end
                    else
                        PlayMW2Footstep(ply, isSprinting)
                    end

                    data.nextStep = ct + interval
                    data.wasMoving = true
                end
            else
                data.nextStep = 0
                data.wasMoving = false
            end
        end
    end
end)
hook.Add("EntityEmitSound", "CoD_MW2_SuppressFallSounds", function(data)
    if not IsIW4Enabled() then return end
    if not IsValid(data.Entity) or not data.Entity:IsPlayer() then return end

    local snd = data.SoundName
    if not snd then return end
    snd = string_lower(snd)
    local isLandingSound = string_find(snd, "pl_fallpain", 1, true)
        or string_find(snd, "damage/fall", 1, true)
        or string_find(snd, "player/land", 1, true)
    local isFootstepSound = string_find(snd, "pl_step", 1, true)
        or string_find(snd, "pl_wade", 1, true)
    if isFootstepSound and IsPlayerProne(data.Entity) then
        return false
    end

    if isLandingSound and ShouldOverrideLandingAudio(data.Entity) then
        return false
    end

    if isFootstepSound and ShouldOverrideFootstepAudio(data.Entity) then
        return false
    end

    if CLIENT and GetServerConVarBool("iw4_wall_occlusion", true) and string_find(snd, "cod/footsteps/", 1, true) then
        local lp = LocalPlayer()
        if not IsValid(lp) or data.Entity == lp then return end

        local earPos = lp:EyePos()
        local srcPos = data.Entity:GetPos() + Vector(0, 0, 16)
        local tr = util.TraceLine({
            start  = earPos,
            endpos = srcPos,
            filter = { lp, data.Entity },
            mask   = MASK_SOLID_BRUSHONLY,
        })
        if tr.Hit then
            data.Volume = (data.Volume or 1) * 0.35
            data.Pitch  = (data.Pitch or 100) * 0.85
            return true
        end
    end
end)
