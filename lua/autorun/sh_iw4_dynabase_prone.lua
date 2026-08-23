if SERVER then
    AddCSLuaFile()
    if not GetConVar("iw4_dynabase_prone") then
        CreateConVar("iw4_dynabase_prone", "1", { FCVAR_REPLICATED, FCVAR_NOTIFY }, "Enable IW4 prone animation overrides through wOS DynaBase.")
    end
end

IW4DynaBaseProne = IW4DynaBaseProne or {}

local IW4_PRONE_CUSTOM_ANIM_EVENT = 1942
local REALM_NAME = SERVER and "server" or "client"

local DEFAULT_PRONE_SEQUENCE_NAMES = {
    idle = {
        "pb_prone_aim",
        "pb_prone_hold",
    },
    forward = {
        default = { "pb_prone_crawl" },
        akimbo = { "pb_prone_crawl_akimbo", "pb_prone_crawl_pistol", "pb_prone_crawl" },
        grenade = { "pb_prone_grenade_crawl", "pb_prone_crawl_hold", "pb_prone_crawl" },
        launcher = { "pb_prone_crawl_hold", "pb_prone_crawl" },
        melee = { "pb_prone_crawl_hold", "pb_prone_crawl" },
        pistol = { "pb_prone_crawl_pistol", "pb_prone_crawl" },
        special = { "pb_prone_grenade_crawl", "pb_prone_crawl_hold", "pb_prone_crawl" },
    },
    back = {
        default = { "pb_prone_crawl_back" },
        akimbo = { "pb_prone_crawl_back_akimbo", "pb_prone_crawl_pistol_back", "pb_prone_crawl_back" },
        grenade = { "pb_prone_grenade_crawl_back", "pb_prone_crawl_back_hold", "pb_prone_crawl_back" },
        launcher = { "pb_prone_crawl_back_hold", "pb_prone_crawl_back" },
        melee = { "pb_prone_crawl_back_hold", "pb_prone_crawl_back" },
        pistol = { "pb_prone_crawl_pistol_back", "pb_prone_crawl_back" },
        special = { "pb_prone_grenade_crawl_back", "pb_prone_crawl_back_hold", "pb_prone_crawl_back" },
    },
    left = {
        default = { "pb_prone_crawl_left" },
        akimbo = { "pb_prone_crawl_left_akimbo", "pb_prone_pistol_crawl_left", "pb_prone_crawl_left" },
        grenade = { "pb_prone_grenade_crawl_left", "pb_prone_crawl_left_hold", "pb_prone_crawl_left" },
        launcher = { "pb_prone_crawl_left_hold", "pb_prone_crawl_left" },
        melee = { "pb_prone_crawl_left_hold", "pb_prone_crawl_left" },
        pistol = { "pb_prone_pistol_crawl_left", "pb_prone_crawl_left" },
        special = { "pb_prone_grenade_crawl_left", "pb_prone_crawl_left_hold", "pb_prone_crawl_left" },
    },
    right = {
        default = { "pb_prone_crawl_right" },
        akimbo = { "pb_prone_crawl_right_akimbo", "pb_prone_pistol_crawl_right", "pb_prone_crawl_right" },
        grenade = { "pb_prone_grenade_crawl_right", "pb_prone_crawl_right_hold", "pb_prone_crawl_right" },
        launcher = { "pb_prone_crawl_right_hold", "pb_prone_crawl_right" },
        melee = { "pb_prone_crawl_right_hold", "pb_prone_crawl_right" },
        pistol = { "pb_prone_pistol_crawl_right", "pb_prone_crawl_right" },
        special = { "pb_prone_grenade_crawl_right", "pb_prone_crawl_right_hold", "pb_prone_crawl_right" },
    },
}
local DEFAULT_PRONE_TRANSITION_SEQUENCE_NAMES = {
    enter = {
        "pb_crouch2prone",
    },
    exit = {
        "pb_prone2crouch",
        "pb_prone_2_crouch",
        "pb_prone2crouchrun",
        "pb_prone2crouch_shield",
    },
}
local DEFAULT_PRONE_IDLE_SEQUENCE_NAMES = {
    default = DEFAULT_PRONE_SEQUENCE_NAMES.idle,
    akimbo = {
        "pb_prone_aim_akimbo",
        "pb_prone_aim_pistol",
        "pb_prone_aim",
        "pb_prone_hold",
    },
    grenade = {
        "pb_prone_aim_grenade",
        "pb_prone_aim",
        "pb_prone_hold",
    },
    pistol = {
        "pb_prone_aim_pistol",
        "pb_prone_aim",
        "pb_prone_hold",
    },
    sniper = {
        "pb_prone_aim_sniper",
        "pb_prone_aim",
        "pb_prone_hold",
    },
    launcher = {
        "pb_prone_aim_rpg",
        "pb_prone_aim",
        "pb_prone_hold",
    },
    melee = {
        "pb_prone_hold",
        "pb_prone_aim",
    },
    special = {
        "pb_prone_aim_grenade",
        "pb_prone_aim",
        "pb_prone_hold",
    },
}

local PRONE_POSE_PARAMETERS = {
    "move_x",
    "move_y",
    "move_yaw",
    "body_yaw",
    "body_pitch",
}

local MOVE_EPSILON = 5
local TRANSITION_PLAYBACK_MIN = 0.9
local TRANSITION_PLAYBACK_MAX = 2.5
local cv_enabled

local math_abs = math.abs
local math_Clamp = math.Clamp
local vector_constructor = Vector

IW4DynaBaseProne.PRONE_IDLE_SEQUENCE = DEFAULT_PRONE_SEQUENCE_NAMES.idle[1]
IW4DynaBaseProne.PRONE_SEQUENCE_NAMES = DEFAULT_PRONE_SEQUENCE_NAMES

local function GetProneTransitionSequenceNames()
    if IW4DynaBase and IW4DynaBase.GetProneTransitionSequenceNames then
        return IW4DynaBase.GetProneTransitionSequenceNames()
    end

    if IW4DynaBase and IW4DynaBase.PRONE_TRANSITION_SEQUENCE_NAMES then
        return IW4DynaBase.PRONE_TRANSITION_SEQUENCE_NAMES
    end

    return DEFAULT_PRONE_TRANSITION_SEQUENCE_NAMES
end

local function SetProneIKEnabled(ply, enabled)
    if not IsValid(ply) or not ply.SetIK then
        return
    end

    if enabled then
        if ply._iw4ProneIKDisabled then
            ply:SetIK(true)
            ply._iw4ProneIKDisabled = nil
        end
        return
    end

    if not ply._iw4ProneIKDisabled then
        ply:SetIK(false)
        ply._iw4ProneIKDisabled = true
    end
end

local function GetEnableConVar()
    return GetConVar("iw4_dynabase_prone")
end

local function IsEnabled()
    local enableConVar = GetEnableConVar()
    local mainEnableConVar = GetConVar("iw4_enabled")
    local proneEnableConVar = GetConVar("iw4_prone_enabled")
    return (not mainEnableConVar or mainEnableConVar:GetBool())
        and (not proneEnableConVar or proneEnableConVar:GetBool())
    and (not enableConVar or enableConVar:GetBool())
end

local function GetProneSequenceNames()
    if IW4DynaBase and IW4DynaBase.GetProneSequenceNames then
        return IW4DynaBase.GetProneSequenceNames()
    end

    if IW4DynaBase and IW4DynaBase.PRONE_SEQUENCE_NAMES then
        return IW4DynaBase.PRONE_SEQUENCE_NAMES
    end

    return DEFAULT_PRONE_SEQUENCE_NAMES
end

local function GetProneIdleSequenceNames()
    if IW4DynaBase and IW4DynaBase.GetProneIdleSequenceNames then
        return IW4DynaBase.GetProneIdleSequenceNames()
    end

    if IW4DynaBase and IW4DynaBase.PRONE_IDLE_SEQUENCE_NAMES then
        return IW4DynaBase.PRONE_IDLE_SEQUENCE_NAMES
    end

    return DEFAULT_PRONE_IDLE_SEQUENCE_NAMES
end

local function GetProneIdleCandidates(animationState)
    local proneIdleSequenceNames = GetProneIdleSequenceNames()
    local weaponBucket = animationState and animationState.weaponBucket or nil
    local holdType = animationState and animationState.holdType or nil

    return proneIdleSequenceNames[weaponBucket]
        or proneIdleSequenceNames[holdType]
        or proneIdleSequenceNames.default
        or DEFAULT_PRONE_SEQUENCE_NAMES.idle
end

local function GetProneDirectionalCandidates(direction, animationState)
    local proneSequenceNames = GetProneSequenceNames()
    local directionalNames = proneSequenceNames[direction] or {}

    if directionalNames[1] then
        return directionalNames
    end

    local weaponBucket = animationState and animationState.weaponBucket or nil
    local holdType = animationState and animationState.holdType or nil

    return directionalNames[weaponBucket]
        or directionalNames[holdType]
        or directionalNames.default
        or {}
end

local function GetProneTransitionKind(ply, currentTime)
    if not IW4Prone then
        return nil
    end

    if IW4Prone.IsEnteringTransition and IW4Prone.IsEnteringTransition(ply, currentTime) then
        return "enter"
    end

    if IW4Prone.IsExitingTransition and IW4Prone.IsExitingTransition(ply, currentTime) then
        return "exit"
    end

    return nil
end

local function LookupProneTransitionSequence(ply, transitionKind)
    local transitionSequenceNames = GetProneTransitionSequenceNames()
    for _, sequenceName in ipairs(transitionSequenceNames[transitionKind] or {}) do
        local sequence = ply:LookupSequence(sequenceName)
        if sequence and sequence >= 0 then
            return sequence, sequenceName
        end
    end

    return -1, nil
end

local function IsProneSequenceExactMatch(ply, sequence, sequenceName)
    if not sequenceName or not sequence or sequence < 0 then
        return false
    end

    if not string.StartWith(sequenceName, "pb_") then
        return true
    end

    if not ply.GetSequenceName then
        return true
    end

    local actualSequenceName = ply:GetSequenceName(sequence)
    return actualSequenceName == sequenceName or actualSequenceName == "@" .. sequenceName
end

local function ResolveProneDirection(ply, moveVelocity)
    if moveVelocity:Length2D() <= MOVE_EPSILON then
        return "idle"
    end

    local flatVelocity = vector_constructor(moveVelocity.x, moveVelocity.y, 0)
    if flatVelocity:LengthSqr() <= 0 then
        return "idle"
    end

    local forward = ply:GetForward()
    forward.z = 0
    forward:Normalize()
    local right = ply:GetRight()
    right.z = 0
    right:Normalize()
    local forwardDot = flatVelocity:Dot(forward)
    local rightDot = flatVelocity:Dot(right)
    if math_abs(forwardDot) >= math_abs(rightDot) then
        return forwardDot >= 0 and "forward" or "back"
    end

    return rightDot >= 0 and "right" or "left"
end

local function LookupProneSequence(ply, direction, animationState)
    local directionalNames = direction == "idle"
        and GetProneIdleCandidates(animationState)
        or GetProneDirectionalCandidates(direction, animationState)
    for _, sequenceName in ipairs(directionalNames) do
        local sequence = ply:LookupSequence(sequenceName)
        if IsProneSequenceExactMatch(ply, sequence, sequenceName) then
            return sequence, sequenceName
        end
    end

    if direction ~= "idle" then
        for _, sequenceName in ipairs(GetProneIdleCandidates(animationState)) do
            local sequence = ply:LookupSequence(sequenceName)
            if IsProneSequenceExactMatch(ply, sequence, sequenceName) then
                return sequence, sequenceName
            end
        end
    end

    return -1, nil
end

local function GetProneSequenceState(ply, velocity)
    if not IsEnabled() or not IsValid(ply) or not ply:Alive() then
        return nil
    end

    local proneState = IW4Prone and IW4Prone.GetState and IW4Prone.GetState(ply) or ply:GetNW2Int("IW4ProneState", 0)
    local currentTime = CurTime()
    local transitionKind = GetProneTransitionKind(ply, currentTime)
    local isProne = proneState == (IW4Prone and IW4Prone.STATE_PRONE or 1) or ply:GetNW2Bool("IW4Prone", false)
    if not isProne and not transitionKind then
        return nil
    end

    if ply:GetMoveType() == MOVETYPE_LADDER then
        return nil
    end

    local moveVelocity = velocity or ply:GetVelocity()
    local direction = ResolveProneDirection(ply, moveVelocity)
    local animationState = IW4Animation and IW4Animation.FillState and IW4Animation.FillState(ply, {}, moveVelocity) or nil
    local sequence, sequenceName

    if (IW4DynaBaseGrenade and IW4DynaBaseGrenade.IsActionActive and IW4DynaBaseGrenade.IsActionActive(ply))
        or (ply._iw4DynabaseGrenadeUntil or 0) > currentTime then
        return nil
    end

    if transitionKind then
        sequence, sequenceName = LookupProneTransitionSequence(ply, transitionKind)
        direction = transitionKind
    else
        sequence, sequenceName = LookupProneSequence(ply, direction, animationState)
    end

    if sequence < 0 then
        return nil
    end

    return {
        direction = direction,
        transitionKind = transitionKind,
        sequence = sequence,
        sequenceName = sequenceName,
        speed2D = moveVelocity:Length2D(),
        velocity = moveVelocity,
        animationState = animationState,
    }
end

local function GetPronePlaybackRate(ply, proneSequenceState, velocity)
    if not proneSequenceState then
        return 1
    end

    if proneSequenceState.transitionKind == "enter" and IW4Prone and IW4Prone.GetEnterTransitionDuration then
        local targetDuration = IW4Prone.GetEnterTransitionDuration(ply)
        local sequenceDuration = ply.SequenceDuration and ply:SequenceDuration(proneSequenceState.sequence) or 0
        if targetDuration > 0 and sequenceDuration > 0 then
            return math_Clamp(sequenceDuration / targetDuration, TRANSITION_PLAYBACK_MIN, TRANSITION_PLAYBACK_MAX)
        end
        return 1
    end

    if proneSequenceState.transitionKind == "exit" and IW4Prone and IW4Prone.GetExitTransitionDuration then
        local targetDuration = IW4Prone.GetExitTransitionDuration(ply)
        local sequenceDuration = ply.SequenceDuration and ply:SequenceDuration(proneSequenceState.sequence) or 0
        if targetDuration > 0 and sequenceDuration > 0 then
            return math_Clamp(sequenceDuration / targetDuration, TRANSITION_PLAYBACK_MIN, TRANSITION_PLAYBACK_MAX)
        end
        return 1
    end

    if proneSequenceState.direction == "idle" then
        return 1
    end

    return 1
end

hook.Add("CalcMainActivity", "IW4DynaBaseProne_CalcMainActivity", function(ply, velocity)
    IW4DynaBaseProne._calcMainActivitySeen = true
    IW4DynaBaseProne._lastCalcRealm = REALM_NAME

    local proneSequenceState = GetProneSequenceState(ply, velocity)
    if not proneSequenceState then
        SetProneIKEnabled(ply, true)
        return
    end

    SetProneIKEnabled(ply, true)
    ply._iw4DynabaseProneLastActivitySequence = proneSequenceState.sequence
    ply._iw4DynabaseProneLastActivityName = proneSequenceState.sequenceName
    IW4DynaBaseProne._lastSelectedSequenceName = proneSequenceState.sequenceName
    IW4DynaBaseProne._lastSelectedSequence = proneSequenceState.sequence
    return -1, proneSequenceState.sequence
end)
hook.Add("DoAnimationEvent", "IW4DynaBaseProne_ResetAnimation", function(ply, event, data)
    IW4DynaBaseProne._doAnimationEventSeen = true
    IW4DynaBaseProne._lastEventRealm = REALM_NAME

    if event ~= PLAYERANIMEVENT_CUSTOM then
        return
    end

    if data ~= IW4_PRONE_CUSTOM_ANIM_EVENT and not GetProneSequenceState(ply) then
        return
    end

    if ply.AnimRestartMainSequence then
        ply:AnimRestartMainSequence()
    end
end)
hook.Add("UpdateAnimation", "IW4DynaBaseProne_UpdateAnimation", function(ply, velocity, maxSeqGroundSpeed)
    IW4DynaBaseProne._updateAnimationSeen = true
    IW4DynaBaseProne._lastUpdateRealm = REALM_NAME

    local proneSequenceState = GetProneSequenceState(ply, velocity)
    if not proneSequenceState then
        ply._iw4DynabaseProneSequenceName = nil
        return
    end

    if ply._iw4DynabaseProneSequenceName ~= proneSequenceState.sequenceName then
        if ply.AnimRestartMainSequence then
            ply:AnimRestartMainSequence()
        end
        ply._iw4DynabaseProneSequenceName = proneSequenceState.sequenceName
    end

    for _, parameterName in ipairs(PRONE_POSE_PARAMETERS) do
        if ply:LookupPoseParameter(parameterName) >= 0 then
            ply:SetPoseParameter(parameterName, 0)
        end
    end

    local playbackRate = GetPronePlaybackRate(ply, proneSequenceState, velocity)
    ply:SetPlaybackRate(playbackRate)
    IW4DynaBaseProne._lastPlaybackRate = playbackRate
    IW4DynaBaseProne._lastMaxSeqGroundSpeed = maxSeqGroundSpeed
    IW4DynaBaseProne._lastSequenceDuration = ply.SequenceDuration and ply:SequenceDuration(proneSequenceState.sequence) or 0

    if ply.InvalidateBoneCache then
        ply:InvalidateBoneCache()
    end

    return true
end)
concommand.Add("iw4_prone_anim_status", function(ply)
    if SERVER and IsValid(ply) and not ply:IsAdmin() then
        return
    end

    local target = IsValid(ply) and ply or (CLIENT and LocalPlayer and LocalPlayer() or player.GetAll()[1])
    if not IsValid(target) then
        print("[IW4-ProneAnim] realm=" .. REALM_NAME .. " no player to inspect")
        return
    end

    local sequenceState = GetProneSequenceState(target)
    local names = IW4DynaBase and IW4DynaBase.GetSequenceNames and IW4DynaBase.GetSequenceNames() or {}
    local lookups = {}

    for _, sequenceName in ipairs(names) do
        lookups[#lookups + 1] = sequenceName .. "=" .. tostring(target:LookupSequence(sequenceName))
    end

    print("[IW4-ProneAnim] realm=" .. REALM_NAME
        .. " enabled=" .. tostring(IsEnabled())
        .. " calcSeen=" .. tostring(IW4DynaBaseProne._calcMainActivitySeen)
        .. " updateSeen=" .. tostring(IW4DynaBaseProne._updateAnimationSeen)
        .. " eventSeen=" .. tostring(IW4DynaBaseProne._doAnimationEventSeen)
        .. " player=" .. tostring(target)
        .. " proneState=" .. tostring(IW4Prone and IW4Prone.GetState and IW4Prone.GetState(target) or target:GetNW2Int("IW4ProneState", 0))
        .. " nwProne=" .. tostring(target:GetNW2Bool("IW4Prone", false))
        .. " bucket=" .. tostring(sequenceState and sequenceState.animationState and sequenceState.animationState.weaponBucket)
        .. " holdType=" .. tostring(sequenceState and sequenceState.animationState and sequenceState.animationState.holdType)
        .. " selected=" .. tostring(sequenceState and sequenceState.sequenceName)
        .. " selectedID=" .. tostring(sequenceState and sequenceState.sequence)
        .. " actual=" .. tostring(sequenceState and target.GetSequenceName and target:GetSequenceName(sequenceState.sequence))
        .. " playback=" .. tostring(IW4DynaBaseProne._lastPlaybackRate)
        .. " seqDuration=" .. tostring(IW4DynaBaseProne._lastSequenceDuration)
        .. " maxGround=" .. tostring(IW4DynaBaseProne._lastMaxSeqGroundSpeed)
        .. " lastActivity=" .. tostring(target._iw4DynabaseProneLastActivityName)
        .. " cachedSelected=" .. tostring(IW4DynaBaseProne._lastSelectedSequenceName)
        .. " lookups={" .. table.concat(lookups, ", ") .. "}")
end)
