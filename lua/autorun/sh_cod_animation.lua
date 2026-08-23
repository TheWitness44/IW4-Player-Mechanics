if SERVER then
    AddCSLuaFile()
end

IW4Animation = IW4Animation or {}

local CurTime = CurTime
local IsValid = IsValid
local math_Clamp = math.Clamp
local math_max = math.max
local math_AngleDifference = math.AngleDifference
local string_find = string.find
local string_format = string.format
local string_lower = string.lower

local cv_enabled

local function GetConVarBool(name, defaultValue)
    if IW4Config and IW4Config.IsServerEditableConVar and IW4Config.IsServerEditableConVar(name) and IW4Config.GetServerBool then
        return IW4Config.GetServerBool(name, defaultValue)
    end

    local conVar = GetConVar(name)
    if not conVar then return defaultValue and true or false end
    return conVar:GetBool()
end

IW4Animation.STANCE_STAND = 0
IW4Animation.STANCE_CROUCH = 1
IW4Animation.STANCE_PRONE = 2

IW4Animation.LOCOMOTION_IDLE = "idle"
IW4Animation.LOCOMOTION_WALK = "walk"
IW4Animation.LOCOMOTION_RUN = "run"
IW4Animation.LOCOMOTION_SPRINT = "sprint"
IW4Animation.LOCOMOTION_CROUCH_WALK = "crouch_walk"
IW4Animation.LOCOMOTION_PRONE_CRAWL = "prone_crawl"
IW4Animation.LOCOMOTION_MANTLE = "mantle"
IW4Animation.LOCOMOTION_AIR = "air"
IW4Animation.LOCOMOTION_LAND = "land"

IW4Animation.WEAPON_NONE = "none"
IW4Animation.WEAPON_RIFLE = "rifle"
IW4Animation.WEAPON_SMG = "smg"
IW4Animation.WEAPON_PISTOL = "pistol"
IW4Animation.WEAPON_SHOTGUN = "shotgun"
IW4Animation.WEAPON_SNIPER = "sniper"
IW4Animation.WEAPON_LAUNCHER = "launcher"
IW4Animation.WEAPON_AKIMBO = "akimbo"
IW4Animation.WEAPON_GRENADE = "grenade"
IW4Animation.WEAPON_MELEE = "melee"
IW4Animation.WEAPON_MG = "mg"
IW4Animation.WEAPON_SHIELD = "shield"
IW4Animation.WEAPON_SPECIAL = "special"

local MOVE_EPSILON = 5

function IW4Animation.IsEnabled()
    return GetConVarBool("iw4_enabled", true)
end

local function IsLocalPredictedPlayer(ply)
    if SERVER then return true end
    local localPly = LocalPlayer()
    return IsValid(localPly) and ply == localPly
end

local function GetDuckToggled(ply)
    if IW4Prone and IW4Prone.IsDuckToggled and IsLocalPredictedPlayer(ply) then
        return IW4Prone.IsDuckToggled(ply)
    end

    return ply:GetNW2Bool("IW4DuckToggled", false)
end

local function ResolveStance(ply, isProne)
    if isProne then
        return IW4Animation.STANCE_PRONE
    end

    if ply:Crouching() or GetDuckToggled(ply) then
        return IW4Animation.STANCE_CROUCH
    end

    return IW4Animation.STANCE_STAND
end

local function ResolveWeaponBucket(wep)
    if not IsValid(wep) then
        return IW4Animation.WEAPON_NONE, ""
    end

    local holdType = wep.GetHoldType and string_lower(wep:GetHoldType() or "") or ""
    local className = wep.GetClass and string_lower(wep:GetClass() or "") or ""
    local categoryText = string_lower(tostring(wep.SubCategory or "") .. " " .. tostring(wep.Category or ""))
    if holdType == "duel"
        or string_find(categoryText, "akimbo", 1, true)
        or string_find(className, "akimbo", 1, true) then
        return IW4Animation.WEAPON_AKIMBO, holdType
    end

    if holdType == "shield"
        or string_find(categoryText, "shield", 1, true)
        or string_find(categoryText, "riot", 1, true)
        or string_find(className, "shield", 1, true)
        or string_find(className, "riot", 1, true) then
        return IW4Animation.WEAPON_SHIELD, holdType
    end

    if holdType == "grenade"
        or holdType == "slam"
        or className == "weapon_frag"
        or string_find(categoryText, "grenade", 1, true)
        or string_find(className, "grenade", 1, true) then
        return IW4Animation.WEAPON_GRENADE, holdType
    end

    if string_find(categoryText, "machine pistol", 1, true)
        or string_find(categoryText, "handgun", 1, true)
        or string_find(categoryText, "pistol", 1, true) then
        return IW4Animation.WEAPON_PISTOL, holdType
    end

    if string_find(categoryText, "sniper", 1, true) then
        return IW4Animation.WEAPON_SNIPER, holdType
    end

    if string_find(categoryText, "launcher", 1, true)
        or string_find(categoryText, "rocket", 1, true) then
        return IW4Animation.WEAPON_LAUNCHER, holdType
    end

    if string_find(categoryText, "shotgun", 1, true) then
        return IW4Animation.WEAPON_SHOTGUN, holdType
    end

    if string_find(categoryText, "submachine", 1, true)
        or string_find(categoryText, "smg", 1, true) then
        return IW4Animation.WEAPON_SMG, holdType
    end

    if string_find(categoryText, "light machine", 1, true)
        or string_find(categoryText, "machine gun", 1, true)
        or string_find(categoryText, "lmg", 1, true)
        or string_find(className, "lmg", 1, true)
        or string_find(className, "machinegun", 1, true) then
        return IW4Animation.WEAPON_MG, holdType
    end

    if string_find(categoryText, "assault rifle", 1, true)
        or string_find(categoryText, "rifle", 1, true)
        or string_find(categoryText, "battle rifle", 1, true) then
        return IW4Animation.WEAPON_RIFLE, holdType
    end

    if holdType == "pistol" or holdType == "revolver" then
        return IW4Animation.WEAPON_PISTOL, holdType
    end

    if holdType == "smg" or holdType == "smg1" then
        return IW4Animation.WEAPON_SMG, holdType
    end

    if holdType == "shotgun" then
        return IW4Animation.WEAPON_SHOTGUN, holdType
    end

    if holdType == "rpg" then
        return IW4Animation.WEAPON_LAUNCHER, holdType
    end

    if holdType == "knife" or holdType == "melee" or holdType == "melee2" or holdType == "fist" then
        return IW4Animation.WEAPON_MELEE, holdType
    end

    if holdType == "passive" then
        return IW4Animation.WEAPON_SPECIAL, holdType
    end

    if holdType == "crossbow"
        or string_find(className, "snip", 1, true)
        or string_find(className, "dragunov", 1, true)
        or string_find(className, "intervention", 1, true)
        or string_find(className, "barrett", 1, true)
        or string_find(className, "cheytac", 1, true)
        or string_find(className, "m40", 1, true)
        or string_find(className, "m21", 1, true)
        or string_find(className, "r700", 1, true)
        or string_find(className, "msr", 1, true)
        or string_find(className, "rsass", 1, true)
        or string_find(className, "as50", 1, true)
        or string_find(className, "l96", 1, true)
        or string_find(className, "mk12", 1, true)
        or string_find(className, "wa2000", 1, true) then
        return IW4Animation.WEAPON_SNIPER, holdType
    end

    if string_find(className, "launcher", 1, true)
        or string_find(className, "rpg", 1, true)
        or string_find(className, "javelin", 1, true)
        or string_find(className, "stinger", 1, true)
        or string_find(className, "smaw", 1, true)
        or string_find(className, "at4", 1, true)
        or string_find(className, "xm25", 1, true)
        or string_find(className, "m79", 1, true)
        or string_find(className, "m320", 1, true)
        or string_find(className, "thumper", 1, true) then
        return IW4Animation.WEAPON_LAUNCHER, holdType
    end

    if string_find(className, "shot", 1, true)
        or string_find(className, "usas", 1, true)
        or string_find(className, "striker", 1, true)
        or string_find(className, "m1014", 1, true)
        or string_find(className, "w1200", 1, true) then
        return IW4Animation.WEAPON_SHOTGUN, holdType
    end

    if holdType == "ar2" then
        return IW4Animation.WEAPON_RIFLE, holdType
    end

    return IW4Animation.WEAPON_RIFLE, holdType
end

local function ResolveADSState(wep)
    if not IsValid(wep) then
        return false, false, 0
    end

    local canADS = wep.IsTFAWeapon and (wep.GetIronSights or wep.GetIronSightsRaw or wep.GetIronSightsProgress) and true or false
    if not canADS then
        return false, false, 0
    end

    local rawADS = wep.GetIronSightsRaw and wep:GetIronSightsRaw() or false
    local finalADS = wep.GetIronSights and wep:GetIronSights() or rawADS
    local progress = wep.GetIronSightsProgress and wep:GetIronSightsProgress() or (finalADS and 1 or 0)
    progress = tonumber(progress) or 0

    return true, finalADS or rawADS or progress > 0.4, progress
end

local function ResolveMovementYaw(ply, velocity, speed2D)
    if speed2D <= MOVE_EPSILON then return 0 end

    local eyeAngles = ply:EyeAngles()
    return math_AngleDifference(velocity:Angle().y, eyeAngles.y)
end

local function ResolveExpectedSpeed(ply, state)
    local walkSpeed = ply:GetWalkSpeed() or 200
    local runSpeed = ply:GetRunSpeed() or walkSpeed

    if state.stance == IW4Animation.STANCE_PRONE then
        return IW4Prone and IW4Prone.GetSpeed and IW4Prone.GetSpeed(ply) or 28.5
    end

    if state.stance == IW4Animation.STANCE_CROUCH then
        return walkSpeed * 0.34
    end

    if state.sprintActive then
        return runSpeed
    end

    if state.speed2D > walkSpeed * 1.1 then
        return runSpeed
    end

    return walkSpeed
end

local function ResolveLocomotion(state, walkSpeed)
    if state.mantling then
        return IW4Animation.LOCOMOTION_MANTLE
    end

    if state.airborne then
        return IW4Animation.LOCOMOTION_AIR
    end

    if state.landing then
        return IW4Animation.LOCOMOTION_LAND
    end

    if state.speed2D <= MOVE_EPSILON then
        return IW4Animation.LOCOMOTION_IDLE
    end

    if state.stance == IW4Animation.STANCE_PRONE then
        return IW4Animation.LOCOMOTION_PRONE_CRAWL
    end

    if state.stance == IW4Animation.STANCE_CROUCH then
        return IW4Animation.LOCOMOTION_CROUCH_WALK
    end

    if state.sprintActive then
        return IW4Animation.LOCOMOTION_SPRINT
    end

    if state.speed2D > walkSpeed * 1.1 then
        return IW4Animation.LOCOMOTION_RUN
    end

    return IW4Animation.LOCOMOTION_WALK
end

function IW4Animation.FillState(ply, outState, velocityOverride)
    if not IsValid(ply) then return nil end

    local state = outState or {}
    local velocity = velocityOverride or ply:GetVelocity()
    local speed2D = velocity:Length2D()
    local proneActive = IW4Prone and IW4Prone.IsProne and IW4Prone.IsProne(ply) or false
    local duckActive = ply:Crouching() or GetDuckToggled(ply)
    local mantleState = IW4Mantle and IW4Mantle.GetState and IW4Mantle.GetState(ply) or nil
    local mantleActive = mantleState and mantleState.active or false
    local sprintActive = IW4Sprint and IW4Sprint.IsActive and IW4Sprint.IsActive(ply) or false
    local sprintQueued = IW4Sprint and IW4Sprint.IsQueuedStandSprint and IW4Sprint.IsQueuedStandSprint(ply) or false
    local sprintStamina = IW4Sprint and IW4Sprint.GetStamina and IW4Sprint.GetStamina(ply) or 1
    local jumpPower = IW4Jump and IW4Jump.GetPower and IW4Jump.GetPower(ply) or 1
    local landingFraction = IW4Jump and IW4Jump.GetLandingFraction and IW4Jump.GetLandingFraction(ply) or 0
    local airborne = IW4Jump and IW4Jump.IsAirborne and IW4Jump.IsAirborne(ply) or not ply:OnGround()
    local walkSpeed = ply:GetWalkSpeed() or 200

    state.stance = ResolveStance(ply, proneActive)
    state.proneActive = proneActive
    state.duckActive = duckActive
    state.mantling = mantleActive
    state.mantleHeight = mantleState and mantleState.bucketHeight or 0
    state.mantleOver = mantleState and mantleState.over or false
    state.mantleFast = mantleState and mantleState.fast or false
    state.sprintActive = sprintActive
    state.sprintQueued = sprintQueued
    state.sprintStamina = sprintStamina
    state.airborne = airborne
    state.landing = landingFraction > 0
    state.landingFraction = landingFraction
    state.jumpPower = jumpPower
    state.speed2D = speed2D
    state.velocity = velocity
    state.moveYaw = ResolveMovementYaw(ply, velocity, speed2D)
    state.transition = "none"
    state.transitionFraction = 0
    local activeWeapon = ply:GetActiveWeapon()
    state.weaponBucket, state.holdType = ResolveWeaponBucket(activeWeapon)
    state.weaponCanADS, state.weaponADS, state.weaponADSProgress = ResolveADSState(activeWeapon)
    state.locomotion = ResolveLocomotion(state, walkSpeed)
    local expectedSpeed = ResolveExpectedSpeed(ply, state)
    state.playbackRateHint = expectedSpeed > 0 and math_Clamp(speed2D / math_max(expectedSpeed, 1), 0, 2) or 1

    return state
end

function IW4Animation.GetState(ply)
    return IW4Animation.FillState(ply, {})
end

function IW4Animation.GetStanceName(stance)
    if stance == IW4Animation.STANCE_PRONE then return "prone" end
    if stance == IW4Animation.STANCE_CROUCH then return "crouch" end
    return "stand"
end

function IW4Animation.FormatState(state)
    if not state then return "invalid" end

    return string_format(
        "stance=%s locomotion=%s weapon=%s ads=%s speed=%.1f sprint=%s stamina=%.2f queued=%s airborne=%s mantle=%s/%d land=%.2f jump=%.2f yaw=%.1f playback=%.2f",
        IW4Animation.GetStanceName(state.stance),
        state.locomotion,
        state.weaponBucket,
        state.weaponADS and "1" or "0",
        state.speed2D or 0,
        state.sprintActive and "1" or "0",
        state.sprintStamina or 0,
        state.sprintQueued and "1" or "0",
        state.airborne and "1" or "0",
        state.mantling and "1" or "0",
        state.mantleHeight or 0,
        state.landingFraction or 0,
        state.jumpPower or 0,
        state.moveYaw or 0,
        state.playbackRateHint or 1
    )
end

if CLIENT then
    concommand.Add("iw4_anim_dump", function(_, _, args)
        local localPly = LocalPlayer()
        if not IsValid(localPly) then return end

        local target = localPly
        if args and args[1] == "look" then
            local trace = localPly:GetEyeTrace()
            if IsValid(trace.Entity) and trace.Entity:IsPlayer() then
                target = trace.Entity
            end
        end

        local state = IW4Animation.GetState(target)
        if not state then return end

        print(string_format("[IW4Anim] %s -> %s", target:Nick(), IW4Animation.FormatState(state)))
    end, nil, "Print the local or looked-at player's IW4 animation state.")
end
