if SERVER then
    AddCSLuaFile()
    AddCSLuaFile("entities/iw4_death_animation/shared.lua")
end

IW4DynaBaseDeath = IW4DynaBaseDeath or {}

local DEATH_CAMERA_NET = "IW4DynaBaseDeathRagdollCamera"
local CORPSE_REPORT_NET = "IW4DynaBaseDeathCorpseReport"
local MODEL_PATH = "models/player/iw4/iw4_animset.mdl"
local REALM_NAME = SERVER and "server" or "client"
local MAX_BODYGROUPS = 32
local FALLBACK_PLAYER_MODEL = "models/player/Group01/male_01.mdl"
local ENGINE_CORPSE_CLASS = "hl2mp_ragdoll"
local DUPLICATE_RADIUS_SQR = 40000

local vector_origin = vector_origin or Vector(0, 0, 0)
local bit_band = bit.band
local math_abs = math.abs
local math_max = math.max
local math_min = math.min
local math_random = math.random
local math_exp = math.exp
local math_Clamp = math.Clamp

local DEFAULT_DEATH_SEQUENCE_NAMES = {
    stand = {
        "pb_stand_death_chest_blowback",
        "pb_stand_death_chest_spin",
        "pb_stand_death_frontspin",
        "pb_stand_death_head_collapse",
        "pb_stand_death_head_straight_back",
        "pb_stand_death_headchest_topple",
        "pb_stand_death_headshot_slowfall",
        "pb_stand_death_kickup",
        "pb_stand_death_leg",
        "pb_stand_death_leg_kickup",
        "pb_stand_death_legs",
        "pb_stand_death_lowerback",
        "pb_stand_death_neckdeath",
        "pb_stand_death_neckdeath_thrash",
        "pb_stand_death_nervedeath",
        "pb_stand_death_shoulder_stumble",
        "pb_stand_death_shoulderback",
        "pb_stand_death_stumbleforward",
        "pb_stand_death_tumbleback",
    },
    bullet = {
        forward = {
            "pb_stand_death_stumbleforward",
            "pb_stand_death_lowerback",
            "pb_stand_death_frontspin",
        },
        back = {
            "pb_stand_death_chest_blowback",
            "pb_stand_death_head_straight_back",
            "pb_stand_death_kickup",
            "pb_stand_death_tumbleback",
        },
        left = {
            "pb_stand_death_chest_spin",
            "pb_stand_death_frontspin",
            "pb_stand_death_shoulder_stumble",
            "pb_stand_death_shoulderback",
        },
        right = {
            "pb_stand_death_chest_spin",
            "pb_stand_death_frontspin",
            "pb_stand_death_shoulder_stumble",
            "pb_stand_death_shoulderback",
        },
        fallback = {
            "pb_stand_death_chest_blowback",
            "pb_stand_death_chest_spin",
            "pb_stand_death_frontspin",
            "pb_stand_death_head_collapse",
            "pb_stand_death_head_straight_back",
            "pb_stand_death_headchest_topple",
            "pb_stand_death_headshot_slowfall",
            "pb_stand_death_kickup",
            "pb_stand_death_leg",
            "pb_stand_death_leg_kickup",
            "pb_stand_death_legs",
            "pb_stand_death_lowerback",
            "pb_stand_death_neckdeath",
            "pb_stand_death_neckdeath_thrash",
            "pb_stand_death_nervedeath",
            "pb_stand_death_shoulder_stumble",
            "pb_stand_death_shoulderback",
            "pb_stand_death_stumbleforward",
            "pb_stand_death_tumbleback",
        },
    },
    head = {
        "pb_stand_death_head_collapse",
        "pb_stand_death_head_straight_back",
        "pb_stand_death_headchest_topple",
        "pb_stand_death_headshot_slowfall",
        "pb_stand_death_neckdeath",
        "pb_stand_death_neckdeath_thrash",
        "pb_crouch_death_headshot_front",
    },
    leg = {
        "pb_stand_death_leg",
        "pb_stand_death_leg_kickup",
        "pb_stand_death_legs",
    },
    crouch = {
        "pb_crouch_death_clutchchest",
        "pb_crouch_death_falltohands",
        "pb_crouch_death_fetal",
        "pb_crouch_death_flip",
        "pb_crouch_death_headshot_front",
    },
    crouchrun = {
        "pb_crouchrun_death_crumple",
        "pb_crouchrun_death_drop",
    },
    prone = {
        "pb_prone_death_quickdeath",
    },
    run = {
        forward = { "pb_death_run_forward_crumple", "pb_death_run_onfront", "pb_death_run_stumble" },
        back = { "pb_death_run_back", "pb_death_run_stumble" },
        left = { "pb_death_run_left", "pb_death_run_stumble" },
        right = { "pb_death_run_right", "pb_death_run_stumble" },
        fallback = { "pb_death_run_forward_crumple", "pb_death_run_stumble" },
    },
    explosion = {
        stand = {
            forward = { "pb_explosion_death_f1" },
            back = { "pb_explosion_death_b1", "pb_explosion_death_b2", "pb_explosion_death_b3" },
            left = { "pb_explosion_death_l1", "pb_explosion_death_l2" },
            right = { "pb_explosion_death_r1" },
            fallback = {
                "pb_explosion_death_b1",
                "pb_explosion_death_b2",
                "pb_explosion_death_b3",
                "pb_explosion_death_f1",
                "pb_explosion_death_l1",
                "pb_explosion_death_l2",
                "pb_explosion_death_r1",
                "pb_explosive_round_death_chesta",
                "pb_explosive_round_death_chestb",
                "pb_explosive_round_death_jaw",
                "pb_explosive_round_death_leg",
            },
        },
        run = {
            forward = { "pb_explosion_rundeath_f1", "pb_explosion_rundeath_f2", "pb_explosion_rundeath_f3" },
            back = { "pb_explosion_rundeath_b1", "pb_explosion_rundeath_b2" },
            left = { "pb_explosion_rundeath_l1" },
            right = { "pb_explosion_rundeath_r1" },
            fallback = {
                "pb_explosion_rundeath_b1",
                "pb_explosion_rundeath_b2",
                "pb_explosion_rundeath_f1",
                "pb_explosion_rundeath_f2",
                "pb_explosion_rundeath_f3",
                "pb_explosion_rundeath_l1",
                "pb_explosion_rundeath_r1",
            },
        },
    },
    shotgun = {
        forward = { "pb_shotgun_death_front", "pb_shotgun_death_legs" },
        back = { "pb_shotgun_death_back1", "pb_shotgun_death_back2" },
        left = { "pb_shotgun_death_spinl" },
        right = { "pb_shotgun_death_spinr" },
        fallback = {
            "pb_shotgun_death_back1",
            "pb_shotgun_death_back2",
            "pb_shotgun_death_front",
            "pb_shotgun_death_legs",
            "pb_shotgun_death_spinl",
            "pb_shotgun_death_spinr",
        },
    },
    laststand = {
        "pb_laststand_death",
    },
}

local function CreateServerConVar(name, defaultValue, helpText)
    if not SERVER then return nil end

    local conVar = GetConVar(name)
    if conVar then return conVar end

    return CreateConVar(name, defaultValue, { FCVAR_REPLICATED, FCVAR_NOTIFY }, helpText)
end

CreateServerConVar("iw4_dynabase_death_animations", "1", "Enable IW4 death animations by driving the player ragdoll from the IW4 animation set.")
CreateServerConVar("iw4_dynabase_death_hide_ragdoll", "1", "Legacy compatibility toggle. IW4 now animates the real ragdoll instead of hiding it.")
CreateServerConVar("iw4_dynabase_death_debug", "0", "Print IW4 death animation debug state.")
if CLIENT and not GetConVar("iw4_dynabase_death_debug_client") then
    CreateClientConVar("iw4_dynabase_death_debug_client", "0", true, false, "Print clientside IW4 death animation debug state.")
end

local function GetConVarBool(name, defaultValue)
    local conVar = GetConVar(name)
    if not conVar then return defaultValue and true or false end
    return conVar:GetBool()
end

local function IsEnabled()
    if not GetConVarBool("iw4_enabled", true) then return false end
    return GetConVarBool("iw4_dynabase_death_animations", true)
end

local function IsDeathDebugEnabled()
    if GetConVarBool("iw4_dynabase_death_debug", false) then
        return true
    end

    return CLIENT and GetConVarBool("iw4_dynabase_death_debug_client", false)
end

local function DebugPrint(...)
    if not IsDeathDebugEnabled() then return end

    local parts = {}
    for i = 1, select("#", ...) do
        parts[#parts + 1] = tostring(select(i, ...))
    end

    print("[IW4-DeathAnim:" .. REALM_NAME .. "] " .. table.concat(parts, " "))
end

local function GetDeathSequenceNames()
    if IW4DynaBase and IW4DynaBase.GetDeathSequenceNames then
        return IW4DynaBase.GetDeathSequenceNames()
    end

    if IW4DynaBase and IW4DynaBase.DEATH_SEQUENCE_NAMES then
        return IW4DynaBase.DEATH_SEQUENCE_NAMES
    end

    return DEFAULT_DEATH_SEQUENCE_NAMES
end

local function PickRandom(names)
    if not istable(names) or #names <= 0 then return nil end
    return names[math_random(#names)]
end

local function IsDamageType(damageType, flag)
    if not damageType or not flag then return false end
    return bit_band(damageType, flag) ~= 0
end

local function GetLastHitGroup(ply)
    if not IsValid(ply) or not ply.LastHitGroup then return nil end

    local ok, hitGroup = pcall(function()
        return ply:LastHitGroup()
    end)
    if not ok then return nil end
    return hitGroup
end

local function GetVectorDirectionKey(ply, direction)
    direction = direction or vector_origin
    local flatDirection = Vector(direction.x, direction.y, 0)
    if flatDirection:LengthSqr() <= 1 then
        return "forward"
    end

    local facing = Angle(0, ply:EyeAngles().y, 0)
    local forward = facing:Forward()
    local right = facing:Right()
    local forwardDot = flatDirection:Dot(forward)
    local rightDot = flatDirection:Dot(right)
    if math_abs(rightDot) > math_abs(forwardDot) then
        return rightDot >= 0 and "right" or "left"
    end

    return forwardDot >= 0 and "forward" or "back"
end

local function GetMovementDirectionKey(ply, velocity)
    return GetVectorDirectionKey(ply, velocity)
end

local function PickDirectional(names, directionKey)
    if not istable(names) then return nil end
    if names[1] then return PickRandom(names) end

    return PickRandom(names[directionKey]) or PickRandom(names.fallback)
end

local function IsProneSnapshot(ply, snapshot)
    if snapshot and snapshot.prone then return true end

    if IW4Prone then
        if IW4Prone.IsProne and IW4Prone.IsProne(ply) then return true end
        if IW4Prone.GetState and IW4Prone.STATE_PRONE and IW4Prone.GetState(ply) == IW4Prone.STATE_PRONE then return true end
    end

    return ply:GetNW2Bool("IW4Prone", false)
end

local function IsCrouchSnapshot(ply, snapshot)
    if snapshot and (snapshot.crouching or snapshot.duckToggled) then return true end

    if ply:Crouching() then return true end
    if IW4Prone and IW4Prone.IsDuckToggled and IW4Prone.IsDuckToggled(ply) then return true end

    return false
end

local string_lower = string.lower
local string_find = string.find

local SHOTGUN_NAME_HINTS = {
    "shotty", "shotgun", "spas", "striker", "m1014", "model1887", "1887",
    "ranger", "w1200", "winchester", "usas", "ksg", "aa12", "trench",
    "olympia", "stakeout", "saiga", "_db", "doublebarrel", "double_barrel",
}

local function WeaponIsShotgun(wep)
    if not IsValid(wep) then return false end

    if wep.GetHoldType and string_lower(wep:GetHoldType() or "") == "shotgun" then return true end
    if string_lower(tostring(wep.HoldType or "")) == "shotgun" then return true end

    local categoryText = string_lower(tostring(wep.SubCategory or "") .. " " .. tostring(wep.Category or ""))
    if string_find(categoryText, "shotgun", 1, true) then return true end

    local className = wep.GetClass and string_lower(wep:GetClass() or "") or ""
    for i = 1, #SHOTGUN_NAME_HINTS do
        if string_find(className, SHOTGUN_NAME_HINTS[i], 1, true) then return true end
    end

    return false
end

local function ResolveAttackerWeapon(damageInfo)
    if not damageInfo then return nil end

    local inflictor = damageInfo.GetInflictor and damageInfo:GetInflictor() or nil
    if IsValid(inflictor) and inflictor.IsWeapon and inflictor:IsWeapon() then
        return inflictor
    end

    local attacker = damageInfo.GetAttacker and damageInfo:GetAttacker() or nil
    if IsValid(attacker) and attacker.GetActiveWeapon then
        local wep = attacker:GetActiveWeapon()
        if IsValid(wep) then return wep end
    end

    return IsValid(inflictor) and inflictor or nil
end

local function CaptureDeathSnapshot(ply, damageInfo)
    local velocity = ply:GetVelocity()
    return {
        time = CurTime(),
        damageType = damageInfo and damageInfo:GetDamageType() or 0,
        damage = damageInfo and damageInfo:GetDamage() or 0,
        force = damageInfo and damageInfo:GetDamageForce() or vector_origin,
        velocity = velocity,
        speed2D = velocity:Length2D(),
        hitGroup = GetLastHitGroup(ply),
        prone = IsProneSnapshot(ply),
        crouching = ply:Crouching(),
        duckToggled = IW4Prone and IW4Prone.IsDuckToggled and IW4Prone.IsDuckToggled(ply) or false,
        isShotgun = WeaponIsShotgun(ResolveAttackerWeapon(damageInfo)),
    }
end

local function ChooseSequence(ply)
    local sequences = GetDeathSequenceNames()
    local lastDamage = ply.IW4DynaBaseLastDamage or {}
    local damageType = lastDamage.damageType or 0
    local velocity = lastDamage.velocity or ply:GetVelocity()
    local speed2D = lastDamage.speed2D or velocity:Length2D()
    local hitGroup = lastDamage.hitGroup or GetLastHitGroup(ply)
    local force = lastDamage.force or vector_origin
    local hitDirectionKey = GetVectorDirectionKey(ply, force:LengthSqr() > 1 and force or velocity)
    if IsProneSnapshot(ply, lastDamage) then
        return PickRandom(sequences.prone)
    end

    if IsDamageType(damageType, DMG_BLAST) or IsDamageType(damageType, DMG_BLAST_SURFACE) then
        local explosionSet = speed2D > 160 and sequences.explosion and sequences.explosion.run
            or sequences.explosion and sequences.explosion.stand
        return PickDirectional(explosionSet, hitDirectionKey) or PickRandom(sequences.stand)
    end

    if IsDamageType(damageType, DMG_BUCKSHOT) or lastDamage.isShotgun then
        return PickDirectional(sequences.shotgun, hitDirectionKey) or PickRandom(sequences.stand)
    end

    if IsCrouchSnapshot(ply, lastDamage) then
        if speed2D > 120 then
            return PickRandom(sequences.crouchrun) or PickRandom(sequences.crouch)
        end

        return PickRandom(sequences.crouch) or PickRandom(sequences.stand)
    end

    if hitGroup and hitGroup == HITGROUP_HEAD then
        return PickRandom(sequences.head) or PickRandom(sequences.stand)
    end

    if hitGroup and (hitGroup == HITGROUP_LEFTLEG or hitGroup == HITGROUP_RIGHTLEG) then
        return PickRandom(sequences.leg) or PickRandom(sequences.stand)
    end

    if speed2D > 160 then
        local directionKey = GetMovementDirectionKey(ply, velocity)
        local runSequences = sequences.run or {}
        return PickRandom(runSequences[directionKey]) or PickRandom(runSequences.fallback) or PickRandom(sequences.stand)
    end

    return PickDirectional(sequences.bullet, hitDirectionKey) or PickRandom(sequences.stand)
end

local function CollectBodygroups(ply)
    local bodygroups = {}
    if not IsValid(ply) or not ply.GetBodyGroups then return bodygroups end

    local groups = ply:GetBodyGroups()
    if not istable(groups) then return bodygroups end

    for _, bodygroup in ipairs(groups) do
        if #bodygroups >= MAX_BODYGROUPS then break end

        local id = bodygroup.id
        if isnumber(id) then
            bodygroups[#bodygroups + 1] = {
                id = math_min(math_max(id, 0), 63),
                value = math_min(math_max(ply:GetBodygroup(id) or 0, 0), 255),
            }
        end
    end

    return bodygroups
end

local function ApplyBodygroups(ent, bodygroups)
    if not IsValid(ent) or not istable(bodygroups) then return end

    for _, bodygroup in ipairs(bodygroups) do
        if ent.GetBodygroupCount and ent:GetBodygroupCount(bodygroup.id) > 0 then
            ent:SetBodygroup(bodygroup.id, bodygroup.value)
        end
    end
end

if SERVER then
    util.AddNetworkString(DEATH_CAMERA_NET)
    local function ApplyServerRagdollSetting(ply)
        if not IsValid(ply) or not ply.SetShouldServerRagdoll then return end
        ply:SetShouldServerRagdoll(IsEnabled())
    end

    local function ApplyServerRagdollSettings()
        for _, ply in ipairs(player.GetAll()) do
            ApplyServerRagdollSetting(ply)
        end
    end

    local function SendDeathCamera(ply, ragdoll, duration, sequenceName)
        if not IsValid(ply) or not IsValid(ragdoll) then return end

        net.Start(DEATH_CAMERA_NET)
        net.WriteUInt(ragdoll:EntIndex(), 16)
        net.WriteFloat(duration or 1.5)
        net.WriteString(sequenceName or "")
        net.Send(ply)
    end

    local function CreateDeathDriver(ragdoll, sequenceName, owner)
        if not IsValid(ragdoll) then return nil, "invalid ragdoll" end

        local driver = ents.Create("iw4_death_animation")
        if not IsValid(driver) then
            return nil, "failed to create iw4_death_animation"
        end

        if IsValid(owner) then
            driver:SetPos(owner:GetPos())
            driver:SetAngles(owner._iw4DynaBaseDeathAngle or Angle(0, owner:EyeAngles().y, 0))
        else
            driver:SetPos(ragdoll:GetPos())
            driver:SetAngles(ragdoll:GetAngles())
        end

        driver:Spawn()
        local ok, err = driver:Setup(ragdoll, sequenceName, owner)
        if not ok then
            driver:Remove()
            return nil, err
        end

        return driver
    end

    local function StartDeathAnimation(ply, ragdoll, sequenceName)
        if not IsValid(ply) or not IsValid(ragdoll) then return false end

        local driver, err = CreateDeathDriver(ragdoll, sequenceName, ply)
        if not IsValid(driver) then
            IW4DynaBaseDeath._lastError = err or "failed to create death driver"
            DebugPrint(IW4DynaBaseDeath._lastError)
            return false
        end

        ragdoll:SetNWBool("IW4DynaBaseDeathActive", true)
        ragdoll:SetNWString("IW4DynaBaseDeathSequence", driver.UsedSequenceName or sequenceName or "")
        ragdoll:SetCollisionGroup(COLLISION_GROUP_DEBRIS_TRIGGER)
        ragdoll:SetNoDraw(false)
        ragdoll:DrawShadow(true)
        local duration = driver:GetDeathDuration()
        timer.Simple(duration + 0.25, function()
            if IsValid(ragdoll) then
                ragdoll:SetNWBool("IW4DynaBaseDeathActive", false)
            end
        end)
        SendDeathCamera(ply, ragdoll, duration, driver.UsedSequenceName or sequenceName)
        IW4DynaBaseDeath._lastSequenceName = sequenceName
        IW4DynaBaseDeath._lastUsedSequenceName = driver.UsedSequenceName
        IW4DynaBaseDeath._lastSequenceIndex = driver.SequenceIndex
        IW4DynaBaseDeath._lastDuration = duration
        IW4DynaBaseDeath._lastProneSnapshot = ply.IW4DynaBaseLastDamage and ply.IW4DynaBaseLastDamage.prone
        IW4DynaBaseDeath._lastCrouchSnapshot = ply.IW4DynaBaseLastDamage and (ply.IW4DynaBaseLastDamage.crouching or ply.IW4DynaBaseLastDamage.duckToggled)
        IW4DynaBaseDeath._lastDriver = driver
        IW4DynaBaseDeath._lastRagdoll = ragdoll
        IW4DynaBaseDeath._lastCreated = true
        IW4DynaBaseDeath._lastError = nil
        IW4DynaBaseDeath._lastRealm = REALM_NAME

        DebugPrint("started", "ply=" .. tostring(ply), "rag=" .. tostring(ragdoll), "seq=" .. tostring(sequenceName), "used=" .. tostring(driver.UsedSequenceName), "duration=" .. tostring(duration))
        return true
    end

    local function StopDeathAnimation(ragdoll)
        if not IsValid(ragdoll) then return end

        local driver = ragdoll.IW4DeathAnimationDriver
        if IsValid(driver) then
            driver:Remove()
        end

        ragdoll.IW4DeathAnimationDriver = nil
    end

    local function IsOwnRagdoll(ply, ragdoll)
        if not IsValid(ply) or not IsValid(ragdoll) then return false end
        if ply:GetRagdollEntity() == ragdoll then return true end

        return ragdoll:GetOwner() == ply
    end

    local function ResolveDeathRagdolls(ply, pending)
        if istable(pending) and IsValid(ply) and ply._iw4DeathRagdolls == pending then
            ply._iw4DeathRagdolls = nil
            ply._iw4DeathResolveScheduled = nil
        end

        if not istable(pending) then return end

        local primary = IsValid(ply) and ply._iw4DeathPrimaryRagdoll or nil
        local candidates = {}

        if IsValid(primary) then
            candidates[#candidates + 1] = primary
        end

        for _, ragdoll in ipairs(pending) do
            if IsValid(ragdoll) and ragdoll ~= primary then
                candidates[#candidates + 1] = ragdoll
            end
        end

        if #candidates == 0 then return end

        local keep = candidates[1]
        for _, ragdoll in ipairs(candidates) do
            if IsOwnRagdoll(ply, ragdoll) then
                keep = ragdoll
                break
            end
        end

        local removed = 0
        for _, ragdoll in ipairs(candidates) do
            if ragdoll ~= keep then
                StopDeathAnimation(ragdoll)
                ragdoll:Remove()
                removed = removed + 1
            end
        end

        IW4DynaBaseDeath._lastRagdollCandidates = #candidates
        IW4DynaBaseDeath._lastDuplicatesRemoved = removed

        if removed > 0 then
            DebugPrint("removed duplicate corpses", "ply=" .. tostring(ply), "candidates=" .. #candidates, "removed=" .. removed)
        end

        if not IsValid(ply) then return end
        if keep == primary then return end

        ply._iw4DeathPrimaryRagdoll = keep

        local sequenceName = ply._iw4DynaBaseDeathSequenceName or ChooseSequence(ply)
        if not sequenceName or sequenceName == "" then return end

        StartDeathAnimation(ply, keep, sequenceName)
    end

    local function TrackDeathRagdoll(ply, ragdoll)
        local pending = ply._iw4DeathRagdolls
        if not pending then
            pending = {}
            ply._iw4DeathRagdolls = pending
        end

        pending[#pending + 1] = ragdoll

        if ply._iw4DeathResolveScheduled then return end
        ply._iw4DeathResolveScheduled = true

        timer.Simple(0, function()
            ResolveDeathRagdolls(ply, pending)
        end)
    end

    local function IsDuplicateEngineCorpse(ent)
        local ragdollPlayer = ent.GetInternalVariable and ent:GetInternalVariable("m_hPlayer") or nil
        if IsValid(ragdollPlayer) and ragdollPlayer:IsPlayer() then
            return IsValid(ragdollPlayer._iw4DeathPrimaryRagdoll)
        end

        local pos = ent:GetPos()
        for _, ply in ipairs(player.GetAll()) do
            local primary = ply._iw4DeathPrimaryRagdoll
            if IsValid(primary) and primary ~= ent and primary:GetPos():DistToSqr(pos) <= DUPLICATE_RADIUS_SQR then
                return true
            end
        end

        return false
    end

    hook.Add("OnEntityCreated", "IW4DynaBaseDeath_DropEngineCorpse", function(ent)
        if not IsValid(ent) or ent:GetClass() ~= ENGINE_CORPSE_CLASS then return end
        if not IsEnabled() then return end

        timer.Simple(0.1, function()
            if not IsValid(ent) or not IsDuplicateEngineCorpse(ent) then return end

            DebugPrint("removed engine duplicate corpse", "ent=" .. tostring(ent))
            IW4DynaBaseDeath._lastEngineCorpsesRemoved = (IW4DynaBaseDeath._lastEngineCorpsesRemoved or 0) + 1
            ent:Remove()
        end)
    end)
    hook.Add("EntityTakeDamage", "IW4DynaBaseDeath_TrackDamage", function(ent, damageInfo)
        if not IsValid(ent) or not ent:IsPlayer() or not damageInfo then return end

        ent.IW4DynaBaseLastDamage = CaptureDeathSnapshot(ent, damageInfo)
        IW4DynaBaseDeath._lastDamageProne = ent.IW4DynaBaseLastDamage.prone
        IW4DynaBaseDeath._lastDamageCrouching = ent.IW4DynaBaseLastDamage.crouching
        IW4DynaBaseDeath._lastDamageDuckToggled = ent.IW4DynaBaseLastDamage.duckToggled
    end)
    hook.Add("PlayerSpawn", "IW4DynaBaseDeath_EnableServerRagdoll", function(ply)
        if not IsValid(ply) then return end
        ApplyServerRagdollSetting(ply)
        ply._iw4DynaBaseDeathSequenceName = nil
        ply._iw4DeathRagdolls = nil
        ply._iw4DeathPrimaryRagdoll = nil
        ply._iw4DeathResolveScheduled = nil
    end)
    timer.Simple(0, ApplyServerRagdollSettings)
    cvars.AddChangeCallback("iw4_dynabase_death_animations", function()
        timer.Simple(0, ApplyServerRagdollSettings)
    end, "IW4DynaBaseDeath_ServerRagdollSetting")
    hook.Add("PlayerDeath", "IW4DynaBaseDeath_SelectSequence", function(ply)
        if not IsValid(ply) or not IsEnabled() then return end

        ply._iw4DynaBaseDeathSequenceName = ChooseSequence(ply)
        ply._iw4DynaBaseDeathAngle = Angle(0, ply:EyeAngles().y, 0)
        DebugPrint("selected", "ply=" .. tostring(ply), "seq=" .. tostring(ply._iw4DynaBaseDeathSequenceName))
    end)
    hook.Add("CreateEntityRagdoll", "IW4DynaBaseDeath_AnimateRagdoll", function(ent, ragdoll)
        if not IsValid(ent) or not ent:IsPlayer() or not IsValid(ragdoll) then return end
        if not IsEnabled() then return end

        TrackDeathRagdoll(ent, ragdoll)
    end)
    hook.Add("PlayerDisconnected", "IW4DynaBaseDeath_CleanupDisconnected", function(ply)
        if not IsValid(ply) then return end

        local ragdoll = ply._iw4DeathPrimaryRagdoll
        if not IsValid(ragdoll) then
            ragdoll = ply:GetRagdollEntity()
        end

        if IsValid(ragdoll) and IsValid(ragdoll.IW4DeathAnimationDriver) then
            ragdoll.IW4DeathAnimationDriver:Remove()
        end
    end)
    concommand.Add("iw4_death_anim_test", function(ply, _, args)
        if IsValid(ply) and not ply:IsAdmin() then return end

        local target = IsValid(ply) and ply or player.GetAll()[1]
        if not IsValid(target) then
            print("[IW4-DeathAnim] no player available for test")
            return
        end

        local sequenceName = args[1] or "pb_stand_death_chest_blowback"
        local model = target:GetModel()
        if not isstring(model) or model == "" then
            model = FALLBACK_PLAYER_MODEL
        end

        local ragdoll = ents.Create("prop_ragdoll")
        if not IsValid(ragdoll) then
            print("[IW4-DeathAnim] failed to create test ragdoll")
            return
        end

        local yaw = target:EyeAngles().y
        ragdoll:SetModel(model)
        ragdoll:SetPos(target:GetPos() + Angle(0, yaw, 0):Forward() * 96)
        ragdoll:SetAngles(Angle(0, yaw + 180, 0))
        ragdoll:Spawn()
        ragdoll:SetSkin(target.GetSkin and target:GetSkin() or 0)
        ragdoll:SetColor(target:GetColor())
        ApplyBodygroups(ragdoll, CollectBodygroups(target))
        local driver, err = CreateDeathDriver(ragdoll, sequenceName, nil)
        if IsValid(driver) then
            IW4DynaBaseDeath._lastSequenceName = sequenceName
            IW4DynaBaseDeath._lastUsedSequenceName = driver.UsedSequenceName
            IW4DynaBaseDeath._lastSequenceIndex = driver.SequenceIndex
            IW4DynaBaseDeath._lastDuration = driver:GetDeathDuration()
            IW4DynaBaseDeath._lastDriver = driver
            IW4DynaBaseDeath._lastRagdoll = ragdoll
            IW4DynaBaseDeath._lastCreated = true
            IW4DynaBaseDeath._lastError = nil
        else
            SafeRemoveEntity(ragdoll)
            IW4DynaBaseDeath._lastCreated = false
            IW4DynaBaseDeath._lastError = err
        end

        print("[IW4-DeathAnim] test seq=" .. tostring(sequenceName)
            .. " created=" .. tostring(IsValid(driver))
            .. " error=" .. tostring(IW4DynaBaseDeath._lastError)
            .. " used=" .. tostring(IW4DynaBaseDeath._lastUsedSequenceName)
            .. " index=" .. tostring(IW4DynaBaseDeath._lastSequenceIndex)
            .. " duration=" .. tostring(IW4DynaBaseDeath._lastDuration))
    end)
end

if CLIENT then
    local deathCamera = nil

    local function ReadDeathCamera()
        local ragdollIndex = net.ReadUInt(16)
        local duration = net.ReadFloat()
        local sequenceName = net.ReadString()
        deathCamera = {
            ragdollIndex = ragdollIndex,
            sequenceName = sequenceName,
            duration = math_max(duration or 1.5, 0.1),
            startedAt = CurTime(),
            removeAt = CurTime() + math_max(duration or 1.5, 1.5) + 4,
            focus = nil,
            origin = nil,
            lastAngles = nil,
        }

        IW4DynaBaseDeath._lastClientReceived = CurTime()
        IW4DynaBaseDeath._lastReceivedRagdollIndex = ragdollIndex
        IW4DynaBaseDeath._lastReceivedSequenceName = sequenceName
        DebugPrint("camera", "rag=" .. tostring(ragdollIndex), "seq=" .. tostring(sequenceName), "duration=" .. tostring(duration))
    end

    net.Receive(DEATH_CAMERA_NET, ReadDeathCamera)
    local CAM_DISTANCE_START = 82
    local CAM_DISTANCE_END = 128
    local CAM_HEIGHT = 30
    local CAM_SHOULDER = 20
    local CAM_FOCUS_RATE = 14
    local CAM_ORIGIN_RATE = 8

    local function ApproachVector(current, target, rate)
        if not current then return target end

        return LerpVector(1 - math_exp(-rate * FrameTime()), current, target)
    end

    local function LookupRagdollFocus(ragdoll)
        if ragdoll.SetupBones then
            ragdoll:SetupBones()
        end

        local head = ragdoll.LookupBone and ragdoll:LookupBone("ValveBiped.Bip01_Head1") or nil
        if head then
            local pos = ragdoll:GetBonePosition(head)
            if pos then return pos end
        end

        local spine = ragdoll.LookupBone and ragdoll:LookupBone("ValveBiped.Bip01_Spine2") or nil
        if spine then
            local pos = ragdoll:GetBonePosition(spine)
            if pos then return pos + Vector(0, 0, 8) end
        end

        return ragdoll:GetPos() + Vector(0, 0, 36)
    end

    hook.Add("CalcView", "IW4DynaBaseDeath_CalcView", function(ply, pos, angles, fov)
        if not IsValid(ply) or ply:Alive() then return end
        if not deathCamera or CurTime() > (deathCamera.removeAt or 0) then return end

        local ragdoll = Entity(deathCamera.ragdollIndex or -1)
        if not IsValid(ragdoll) then
            if not deathCamera.origin or not deathCamera.lastAngles then return end

            return {
                origin = deathCamera.origin,
                angles = deathCamera.lastAngles,
                fov = fov,
                drawviewer = false,
            }
        end

        deathCamera.focus = ApproachVector(deathCamera.focus, LookupRagdollFocus(ragdoll), CAM_FOCUS_RATE)
        local lookTarget = deathCamera.focus

        local elapsed = CurTime() - (deathCamera.startedAt or CurTime())
        local progress = math_Clamp(elapsed / deathCamera.duration, 0, 1)
        local distance = Lerp(progress, CAM_DISTANCE_START, CAM_DISTANCE_END)
        local orbit = Angle(0, angles.y, 0)
        local originTarget = lookTarget - orbit:Forward() * distance + orbit:Right() * CAM_SHOULDER + Vector(0, 0, CAM_HEIGHT)
        local trace = util.TraceLine({
            start = lookTarget,
            endpos = originTarget,
            filter = { ply, ragdoll },
            mask = MASK_SOLID_BRUSHONLY,
        })
        if trace.Hit then
            originTarget = trace.HitPos + trace.HitNormal * 4
        end

        deathCamera.origin = ApproachVector(deathCamera.origin, originTarget, CAM_ORIGIN_RATE)
        deathCamera.lastAngles = (lookTarget - deathCamera.origin):Angle()
        return {
            origin = deathCamera.origin,
            angles = deathCamera.lastAngles,
            fov = fov,
            drawviewer = false,
        }
    end)
    local function IsClientsideRagdoll(ent)
        if not IsValid(ent) then return false end
        if not ent.IsRagdoll or not ent:IsRagdoll() then return false end

        return ent:EntIndex() <= 0
    end

    local function FindDrivenCorpse(ply, nearPos)
        for _, corpse in ipairs(ents.FindByClass("prop_ragdoll")) do
            if IsValid(corpse) and corpse:GetNWBool("IW4DynaBaseDeathActive", false) then
                if IsValid(ply) and corpse:GetOwner() == ply then return corpse end
                if nearPos and corpse:GetPos():DistToSqr(nearPos) <= DUPLICATE_RADIUS_SQR then return corpse end
            end
        end
    end

    local function DropDuplicateClientRagdoll(ply, ragdoll, attempt)
        if not IsValid(ragdoll) then return end

        if not IsClientsideRagdoll(ragdoll) then return end

        local driven = FindDrivenCorpse(ply, ragdoll:GetPos())
        if IsValid(driven) and driven ~= ragdoll then
            DebugPrint("removed duplicate clientside corpse", "ply=" .. tostring(ply), "driven=" .. tostring(driven))
            ragdoll:Remove()
            return
        end

        if attempt >= 4 then return end

        timer.Simple(0.15, function()
            DropDuplicateClientRagdoll(ply, ragdoll, attempt + 1)
        end)
    end

    hook.Add("CreateClientsideRagdoll", "IW4DynaBaseDeath_DropDuplicate", function(ent, ragdoll)
        if not IsValid(ent) or not ent:IsPlayer() or not IsValid(ragdoll) then return end
        if not IsEnabled() then return end

        DropDuplicateClientRagdoll(ent, ragdoll, 1)
    end)
    hook.Add("NetworkEntityCreated", "IW4DynaBaseDeath_SweepDuplicates", function(ent)
        if not IsValid(ent) or ent:GetClass() ~= "prop_ragdoll" then return end
        if not IsEnabled() then return end

        timer.Simple(0.15, function()
            if not IsValid(ent) then return end
            if not ent:GetNWBool("IW4DynaBaseDeathActive", false) then return end

            local corpsePos = ent:GetPos()
            for _, candidate in ipairs(ents.GetAll()) do
                if candidate ~= ent and IsClientsideRagdoll(candidate)
                    and candidate:GetModel() == ent:GetModel()
                    and candidate:GetPos():DistToSqr(corpsePos) <= DUPLICATE_RADIUS_SQR then
                    DebugPrint("swept duplicate clientside corpse", "driven=" .. tostring(ent))
                    candidate:Remove()
                end
            end
        end)
    end)
    hook.Add("PostCleanupMap", "IW4DynaBaseDeath_ClearCamera", function()
        deathCamera = nil
    end)
end

concommand.Add("iw4_death_anim_status", function(ply)
    if SERVER and IsValid(ply) and not ply:IsAdmin() then
        return
    end

    local driverValid = SERVER and IsValid(IW4DynaBaseDeath._lastDriver) or nil
    local ragdollValid = SERVER and IsValid(IW4DynaBaseDeath._lastRagdoll) or nil

    print("[IW4-DeathAnim] realm=" .. REALM_NAME
        .. " enabled=" .. tostring(IsEnabled())
        .. " legacyHideRagdoll=" .. tostring(GetConVarBool("iw4_dynabase_death_hide_ragdoll", true))
        .. " model=" .. MODEL_PATH
        .. " last=" .. tostring(IW4DynaBaseDeath._lastSequenceName)
        .. " used=" .. tostring(IW4DynaBaseDeath._lastUsedSequenceName)
        .. " seqIndex=" .. tostring(IW4DynaBaseDeath._lastSequenceIndex)
        .. " duration=" .. tostring(IW4DynaBaseDeath._lastDuration)
        .. " proneSnapshot=" .. tostring(IW4DynaBaseDeath._lastProneSnapshot)
        .. " crouchSnapshot=" .. tostring(IW4DynaBaseDeath._lastCrouchSnapshot)
        .. " driver=" .. tostring(driverValid)
        .. " ragdoll=" .. tostring(ragdollValid)
        .. " ragdollCandidates=" .. tostring(IW4DynaBaseDeath._lastRagdollCandidates)
        .. " duplicatesRemoved=" .. tostring(IW4DynaBaseDeath._lastDuplicatesRemoved)
        .. " engineCorpsesRemoved=" .. tostring(IW4DynaBaseDeath._lastEngineCorpsesRemoved)
        .. " received=" .. tostring(IW4DynaBaseDeath._lastClientReceived)
        .. " receivedRagdoll=" .. tostring(IW4DynaBaseDeath._lastReceivedRagdollIndex)
        .. " created=" .. tostring(IW4DynaBaseDeath._lastCreated)
        .. " error=" .. tostring(IW4DynaBaseDeath._lastError))
end)
local function IsCorpseCandidate(ent)
    if not IsValid(ent) then return false end
    if ent:IsPlayer() then return false end
    if ent.IsRagdoll and ent:IsRagdoll() then return true end

    local class = string_lower(ent:GetClass() or "")
    if class == ENGINE_CORPSE_CLASS or string_find(class, "hl2mpragdoll", 1, true) then return true end

    return string_find(string_lower(ent:GetModel() or ""), "models/player/", 1, true) ~= nil
end

local function PrintCorpseReport(ply)
    if SERVER and IsValid(ply) and not ply:IsAdmin() then return end

    local rows = 0
    for _, ent in ipairs(ents.GetAll()) do
        if IsCorpseCandidate(ent) then
            rows = rows + 1
            local owner = ent.GetOwner and ent:GetOwner() or nil
            local parent = ent.GetParent and ent:GetParent() or nil
            print("[IW4-DeathAnim:" .. REALM_NAME .. "] corpse"
                .. " index=" .. tostring(ent:EntIndex())
                .. " clientside=" .. tostring(ent:EntIndex() <= 0)
                .. " class=" .. tostring(ent:GetClass())
                .. " ragdoll=" .. tostring(ent.IsRagdoll and ent:IsRagdoll() or false)
                .. " model=" .. tostring(ent:GetModel())
                .. " owner=" .. tostring(IsValid(owner) and owner or "none")
                .. " parent=" .. tostring(IsValid(parent) and parent or "none")
                .. " collisionGroup=" .. tostring(ent:GetCollisionGroup())
                .. " noDraw=" .. tostring(ent:GetNoDraw())
                .. " iw4Driven=" .. tostring(ent:GetNWBool("IW4DynaBaseDeathActive", false))
                .. " pos=" .. tostring(ent:GetPos()))
        end
    end

    print("[IW4-DeathAnim:" .. REALM_NAME .. "] " .. rows .. " corpse(s), keepCorpses(ai_serverragdolls)="
        .. tostring(GetConVar("ai_serverragdolls") and GetConVar("ai_serverragdolls"):GetInt() or "?"))
end

if SERVER then
    util.AddNetworkString(CORPSE_REPORT_NET)
    net.Receive(CORPSE_REPORT_NET, function(_, ply)
        PrintCorpseReport(ply)
    end)
end

concommand.Add("iw4_death_anim_corpses", function(ply)
    PrintCorpseReport(ply)
    if CLIENT then
        net.Start(CORPSE_REPORT_NET)
        net.SendToServer()
    end
end)
