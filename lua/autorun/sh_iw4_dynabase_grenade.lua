if SERVER then
    AddCSLuaFile()
    if not GetConVar("iw4_dynabase_grenade_actions") then
        CreateConVar("iw4_dynabase_grenade_actions", "1", { FCVAR_REPLICATED, FCVAR_NOTIFY }, "Enable IW4 grenade pull-pin and throw animation overrides through wOS DynaBase.")
    end
end

IW4DynaBaseGrenade = IW4DynaBaseGrenade or {}

local REALM_NAME = SERVER and "server" or "client"
local NW_ACTION = "IW4GrenadeAction"
local NW_STARTED_AT = "IW4GrenadeActionStartedAt"
local NW_UNTIL = "IW4GrenadeActionUntil"

local ACTION_DURATION_CAPS = {
    pullpin = 0.95,
    throw = 1.15,
}

local DEFAULT_GRENADE_ACTION_SEQUENCE_NAMES = {
    pullpin = {
        stand = {
            default = { "pb_stand_grenade_pullpin" },
            shield = { "pb_shield_grenade_pullpin", "pb_stand_grenade_pullpin" },
        },
        crouch = {
            default = { "pb_crouch_grenade_pullpin", "pb_stand_grenade_pullpin" },
        },
        prone = {
            default = {},
        },
    },
    throw = {
        stand = {
            default = { "pb_stand_grenade_throw" },
            shield = { "pb_stand_grenade_throw" },
        },
        crouch = {
            default = { "pb_crouch_grenade_throw", "pb_stand_grenade_throw" },
        },
        prone = {
            default = {},
        },
    },
}

IW4DynaBaseGrenade.GRENADE_ACTION_SEQUENCE_NAMES = DEFAULT_GRENADE_ACTION_SEQUENCE_NAMES

local function IsEnabled()
    local coreEnabled = IW4Animation and IW4Animation.IsEnabled and IW4Animation.IsEnabled() or true
    if not coreEnabled then return false end

    local conVar = GetConVar("iw4_dynabase_grenade_actions")
    return not conVar or conVar:GetBool()
end

local function ClearGrenadeAction(ply)
    ply._iw4DynabaseGrenadeAction = nil
    ply._iw4DynabaseGrenadeUntil = 0
    ply._iw4DynabaseGrenadeSequenceKey = nil

    if SERVER and ply.SetNW2String then
        ply:SetNW2String(NW_ACTION, "")
        ply:SetNW2Float(NW_STARTED_AT, 0)
        ply:SetNW2Float(NW_UNTIL, 0)
    end
end

local function GetGrenadeSequenceNames()
    if IW4DynaBase and IW4DynaBase.GetGrenadeActionSequenceNames then
        return IW4DynaBase.GetGrenadeActionSequenceNames()
    end

    if IW4DynaBase and IW4DynaBase.GRENADE_ACTION_SEQUENCE_NAMES then
        return IW4DynaBase.GRENADE_ACTION_SEQUENCE_NAMES
    end

    return DEFAULT_GRENADE_ACTION_SEQUENCE_NAMES
end

local function IsGrenadeSequenceExactMatch(ply, sequence, sequenceName)
    if not sequenceName or not sequence or sequence < 0 then
        return false
    end

    if not ply.GetSequenceName then
        return true
    end

    local actualSequenceName = ply:GetSequenceName(sequence)
    return actualSequenceName == sequenceName or actualSequenceName == "@" .. sequenceName
end

local function LookupGrenadeCandidates(ply, candidates)
    if not istable(candidates) then
        return -1, nil
    end

    for _, sequenceName in ipairs(candidates) do
        local sequence = ply:LookupSequence(sequenceName)
        if IsGrenadeSequenceExactMatch(ply, sequence, sequenceName) then
            return sequence, sequenceName
        end
    end

    return -1, nil
end

local function ResolveGrenadeStance(animationState, ply)
    if animationState and animationState.stance == IW4Animation.STANCE_PRONE then
        return "prone"
    end

    if IW4Prone then
        if IW4Prone.IsProne and IW4Prone.IsProne(ply) then
            return "prone"
        end

        if IW4Prone.GetState and IW4Prone.GetState(ply) == IW4Prone.STATE_PRONE then
            return "prone"
        end
    end

    if ply:GetNW2Bool("IW4Prone", false) then
        return "prone"
    end

    if animationState and animationState.stance == IW4Animation.STANCE_CROUCH then
        return "crouch"
    end

    if ply:Crouching() then
        return "crouch"
    end

    return "stand"
end

local function ResolveGrenadeWeaponKey(animationState)
    local bucket = animationState and animationState.weaponBucket
    local holdType = animationState and animationState.holdType

    if bucket == (IW4Animation and IW4Animation.WEAPON_SHIELD) or holdType == "shield" then
        return "shield"
    end

    return "default"
end

local function GetGrenadeCandidates(action, stance, weaponKey)
    local sequenceNames = GetGrenadeSequenceNames()
    local actionNames = sequenceNames and sequenceNames[action]
    local stanceNames = actionNames and (actionNames[stance] or actionNames.stand)
    if not stanceNames then
        return nil
    end

    if stanceNames[1] then
        return stanceNames
    end

    return stanceNames[weaponKey] or stanceNames.default
end

local function SelectGrenadeSequence(ply, action, animationState)
    local stance = ResolveGrenadeStance(animationState, ply)
    local weaponKey = ResolveGrenadeWeaponKey(animationState)
    local sequence, sequenceName = LookupGrenadeCandidates(ply, GetGrenadeCandidates(action, stance, weaponKey))
    if sequence < 0 and weaponKey ~= "default" then
        sequence, sequenceName = LookupGrenadeCandidates(ply, GetGrenadeCandidates(action, stance, "default"))
        weaponKey = "default"
    end

    if sequence < 0 and stance ~= "stand" then
        sequence, sequenceName = LookupGrenadeCandidates(ply, GetGrenadeCandidates(action, "stand", weaponKey))
        stance = "stand"
    end

    return sequence, sequenceName, stance, weaponKey
end

local function IsActionStateBlocked(ply, animationState)
    if not animationState then
        return true
    end

    if animationState.mantling or animationState.airborne or animationState.landing then
        return true
    end

    local moveType = ply:GetMoveType()
    return moveType == MOVETYPE_LADDER or moveType == MOVETYPE_NOCLIP
end

local function GetActionDuration(ply, action, sequence)
    local cap = ACTION_DURATION_CAPS[action] or 1
    local duration = ply.SequenceDuration and ply:SequenceDuration(sequence) or 0

    if duration > 0 then
        return math.min(duration, cap)
    end

    return cap
end

local function GetLocalActionInfo(ply, currentTime)
    local info = ply._iw4DynabaseGrenadeAction
    if not istable(info) or (info["until"] or 0) <= currentTime then
        return nil
    end

    return info
end

local function GetNetworkActionInfo(ply, currentTime)
    if not ply.GetNW2Float or not ply.GetNW2String then
        return nil
    end

    local untilTime = ply:GetNW2Float(NW_UNTIL, 0)
    if untilTime <= currentTime then
        return nil
    end

    local action = ply:GetNW2String(NW_ACTION, "")
    if action ~= "pullpin" and action ~= "throw" then
        return nil
    end

    local startedAt = ply:GetNW2Float(NW_STARTED_AT, currentTime)
    return {
        action = action,
        startedAt = startedAt,
        ["until"] = untilTime,
        id = startedAt,
        networked = true,
    }
end

local function GetActiveActionInfo(ply, currentTime)
    local localInfo = GetLocalActionInfo(ply, currentTime)
    local networkInfo = GetNetworkActionInfo(ply, currentTime)
    if localInfo and networkInfo and (networkInfo.startedAt or 0) > (localInfo.startedAt or 0) then
        return networkInfo
    end

    return localInfo or networkInfo
end

function IW4DynaBaseGrenade.IsActionActive(ply)
    if not IsValid(ply) then
        return false
    end

    return GetActiveActionInfo(ply, CurTime()) ~= nil
end

local function BuildActionInfo(ply, action, currentTime, animationState)
    local sequence, sequenceName, stance, weaponKey = SelectGrenadeSequence(ply, action, animationState)
    if sequence < 0 then
        return nil
    end

    local duration = GetActionDuration(ply, action, sequence)
    return {
        action = action,
        startedAt = currentTime,
        ["until"] = currentTime + duration,
        id = (ply._iw4DynabaseGrenadeActionId or 0) + 1,
        sequence = sequence,
        sequenceName = sequenceName,
        stance = stance,
        weaponKey = weaponKey,
        duration = duration,
    }
end

function IW4DynaBaseGrenade.PlayAction(ply, action)
    if action ~= "pullpin" and action ~= "throw" then
        return false
    end

    if not IsEnabled() or not IsValid(ply) or not ply:Alive() then
        return false
    end

    local currentTime = CurTime()
    local moveVelocity = ply:GetVelocity()
    local animationState = IW4Animation and IW4Animation.FillState and IW4Animation.FillState(ply, {}, moveVelocity) or nil
    if IsActionStateBlocked(ply, animationState) then
        return false
    end

    local info = BuildActionInfo(ply, action, currentTime, animationState)
    if not info then
        return false
    end

    ply._iw4DynabaseGrenadeActionId = info.id
    ply._iw4DynabaseGrenadeAction = info
    ply._iw4DynabaseGrenadeUntil = info["until"]
    ply._iw4DynabaseGrenadeSequenceKey = nil

    if SERVER and ply.SetNW2String then
        ply:SetNW2String(NW_ACTION, action)
        ply:SetNW2Float(NW_STARTED_AT, info.startedAt)
        ply:SetNW2Float(NW_UNTIL, info["until"])
    end

    return true
end

function IW4DynaBaseGrenade.PlayPullPin(ply)
    return IW4DynaBaseGrenade.PlayAction(ply, "pullpin")
end

function IW4DynaBaseGrenade.PlayThrow(ply)
    return IW4DynaBaseGrenade.PlayAction(ply, "throw")
end

local function GetGrenadeSequenceState(ply, velocity)
    if not IsEnabled() or not IsValid(ply) or not ply:Alive() then
        if IsValid(ply) then
            ply._iw4DynabaseGrenadeUntil = 0
        end
        return nil
    end

    local currentTime = CurTime()
    local info = GetActiveActionInfo(ply, currentTime)
    if not info then
        ply._iw4DynabaseGrenadeUntil = 0
        return nil
    end

    local moveVelocity = velocity or ply:GetVelocity()
    local animationState = IW4Animation and IW4Animation.FillState and IW4Animation.FillState(ply, {}, moveVelocity) or nil
    if IsActionStateBlocked(ply, animationState) then
        ClearGrenadeAction(ply)
        return nil
    end

    local sequence = info.sequence or -1
    local sequenceName = info.sequenceName
    local stance = info.stance
    local weaponKey = info.weaponKey

    if not IsGrenadeSequenceExactMatch(ply, sequence, sequenceName) then
        sequence, sequenceName, stance, weaponKey = SelectGrenadeSequence(ply, info.action, animationState)
    end

    if sequence < 0 then
        return nil
    end

    local duration = info.duration or GetActionDuration(ply, info.action, sequence)
    local untilTime = math.min(info["until"] or currentTime, (info.startedAt or currentTime) + duration)
    if untilTime <= currentTime then
        ply._iw4DynabaseGrenadeUntil = 0
        return nil
    end

    ply._iw4DynabaseGrenadeUntil = untilTime

    return {
        action = info.action,
        actionId = info.id or info.startedAt or 0,
        startedAt = info.startedAt or currentTime,
        untilTime = untilTime,
        duration = duration,
        sequence = sequence,
        sequenceName = sequenceName,
        stance = stance,
        weaponKey = weaponKey,
        velocity = moveVelocity,
        speed2D = moveVelocity:Length2D(),
        animationState = animationState,
    }
end

hook.Add("CalcMainActivity", "IW4DynaBaseGrenade_CalcMainActivity", function(ply, velocity)
    IW4DynaBaseGrenade._calcMainActivitySeen = true
    IW4DynaBaseGrenade._lastCalcRealm = REALM_NAME

    local grenadeSequenceState = GetGrenadeSequenceState(ply, velocity)
    if not grenadeSequenceState then
        return
    end

    ply._iw4DynabaseGrenadeLastActivitySequence = grenadeSequenceState.sequence
    ply._iw4DynabaseGrenadeLastActivityName = grenadeSequenceState.sequenceName
    IW4DynaBaseGrenade._lastSelectedSequenceName = grenadeSequenceState.sequenceName
    IW4DynaBaseGrenade._lastSelectedSequence = grenadeSequenceState.sequence
    return -1, grenadeSequenceState.sequence
end)
hook.Add("UpdateAnimation", "IW4DynaBaseGrenade_UpdateAnimation", function(ply, velocity, maxSeqGroundSpeed)
    IW4DynaBaseGrenade._updateAnimationSeen = true
    IW4DynaBaseGrenade._lastUpdateRealm = REALM_NAME

    local grenadeSequenceState = GetGrenadeSequenceState(ply, velocity)
    if not grenadeSequenceState then
        ply._iw4DynabaseGrenadeSequenceName = nil
        return
    end

    local sequenceKey = grenadeSequenceState.action
        .. ":"
        .. tostring(grenadeSequenceState.actionId)
        .. ":"
        .. tostring(grenadeSequenceState.sequenceName)
    if ply._iw4DynabaseGrenadeSequenceKey ~= sequenceKey then
        if ply.AnimRestartMainSequence then
            ply:AnimRestartMainSequence()
        end
        ply._iw4DynabaseGrenadeSequenceKey = sequenceKey
        ply._iw4DynabaseGrenadeSequenceName = grenadeSequenceState.sequenceName
    end

    ply:SetPlaybackRate(1)
    IW4DynaBaseGrenade._lastPlaybackRate = 1
    IW4DynaBaseGrenade._lastMaxSeqGroundSpeed = maxSeqGroundSpeed
    IW4DynaBaseGrenade._lastSequenceDuration = ply.SequenceDuration and ply:SequenceDuration(grenadeSequenceState.sequence) or 0

    if ply.InvalidateBoneCache then
        ply:InvalidateBoneCache()
    end

    return true
end)
local function IsActiveHL2FragGrenade(ply)
    if not IsValid(ply) or not ply:Alive() then
        return false
    end

    local wep = ply:GetActiveWeapon()
    if not IsValid(wep) or not wep.GetClass then
        return false
    end

    return string.lower(wep:GetClass() or "") == "weapon_frag"
end

local function UpdateHL2FragGrenadeInput(ply)
    if not IsEnabled() or not IsValid(ply) then
        return
    end

    if not IsActiveHL2FragGrenade(ply) then
        ply._iw4DynabaseHL2FragAttackDown = nil
        return
    end

    local attackDown = ply:KeyDown(IN_ATTACK) or ply:KeyDown(IN_ATTACK2)
    local previousAttackDown = ply._iw4DynabaseHL2FragAttackDown
    if attackDown == previousAttackDown then
        return
    end

    ply._iw4DynabaseHL2FragAttackDown = attackDown

    if attackDown then
        IW4DynaBaseGrenade.PlayPullPin(ply)
    elseif previousAttackDown then
        IW4DynaBaseGrenade.PlayThrow(ply)
    end
end

hook.Add("Think", "IW4DynaBaseGrenade_HL2FragInput", function()
    if SERVER then
        for _, ply in ipairs(player.GetAll()) do
            UpdateHL2FragGrenadeInput(ply)
        end

        return
    end

    local ply = LocalPlayer()
    if IsValid(ply) then
        UpdateHL2FragGrenadeInput(ply)
    end
end)
concommand.Add("iw4_grenade_anim_status", function(ply)
    if SERVER and IsValid(ply) and not ply:IsAdmin() then
        return
    end

    local target = IsValid(ply) and ply or (CLIENT and LocalPlayer and LocalPlayer() or player.GetAll()[1])
    if not IsValid(target) then
        print("[IW4-GrenadeAnim] realm=" .. REALM_NAME .. " no player to inspect")
        return
    end

    local sequenceState = GetGrenadeSequenceState(target)
    local dynabase = IW4DynaBase and IW4DynaBase.GetCore and select(1, IW4DynaBase.GetCore()) or nil
    local source = IW4DynaBase and IW4DynaBase.GetSource and IW4DynaBase.GetSource() or nil
    local lookupNames = {
        "pb_stand_grenade_pullpin",
        "pb_stand_grenade_throw",
        "pb_crouch_grenade_pullpin",
        "pb_crouch_grenade_throw",
        "pb_prone_aim_grenade",
        "pb_prone_grenade_crawl",
    }
    local lookups = {}

    for _, sequenceName in ipairs(lookupNames) do
        lookups[#lookups + 1] = sequenceName .. "=" .. tostring(target:LookupSequence(sequenceName))
    end

    print("[IW4-GrenadeAnim] realm=" .. REALM_NAME
        .. " enabled=" .. tostring(IsEnabled())
        .. " dynabase=" .. tostring(dynabase ~= nil)
        .. " dynabaseInit=" .. tostring(dynabase and dynabase.InitCompleted)
        .. " source=" .. tostring(source ~= nil)
        .. " calcSeen=" .. tostring(IW4DynaBaseGrenade._calcMainActivitySeen)
        .. " updateSeen=" .. tostring(IW4DynaBaseGrenade._updateAnimationSeen)
        .. " player=" .. tostring(target)
        .. " activeUntil=" .. tostring(target._iw4DynabaseGrenadeUntil)
        .. " selected=" .. tostring(sequenceState and sequenceState.sequenceName)
        .. " selectedID=" .. tostring(sequenceState and sequenceState.sequence)
        .. " action=" .. tostring(sequenceState and sequenceState.action)
        .. " stance=" .. tostring(sequenceState and sequenceState.stance)
        .. " bucket=" .. tostring(sequenceState and sequenceState.animationState and sequenceState.animationState.weaponBucket)
        .. " playback=" .. tostring(IW4DynaBaseGrenade._lastPlaybackRate)
        .. " seqDuration=" .. tostring(IW4DynaBaseGrenade._lastSequenceDuration)
        .. " lookups={" .. table.concat(lookups, ", ") .. "}")
end)
