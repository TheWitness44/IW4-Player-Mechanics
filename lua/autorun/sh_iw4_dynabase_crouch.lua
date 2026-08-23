if SERVER then
    AddCSLuaFile()
    if not GetConVar("iw4_dynabase_crouch") then
        CreateConVar("iw4_dynabase_crouch", "1", { FCVAR_REPLICATED, FCVAR_NOTIFY }, "Enable IW4 crouch movement animation overrides through wOS DynaBase.")
    end
end

IW4DynaBaseCrouch = IW4DynaBaseCrouch or {}

local REALM_NAME = SERVER and "server" or "client"

local DEFAULT_CROUCH_IDLE_SEQUENCE_NAMES = {
    default = {
        "pb_crouch_ads",
        "pb_crouch_aim",
        "pb_crouch_aim_rifle",
        "pb_crouch_aim_camera",
        "a_aimlayer_camera_crouch_neutral",
    },
    akimbo = {
        "pb_crouch_ads_pistol",
        "pb_crouch_aim_akimbo",
        "pb_crouch_aim_dual",
        "a_aimlayer_dual_crouch_neutral",
        "pb_crouch_aim_pistol",
        "pb_crouch_aim",
    },
    grenade = {
        "pb_crouch_ads",
    },
    launcher = {
        "pb_crouch_ads_rpg",
        "pb_crouch_aim_rpg",
        "a_aimlayer_rpg_crouch_neutral",
        "pb_crouch_aim",
    },
    melee = {
        "pb_crouch_ads",
        "pb_crouch_aim_knife",
        "pb_crouch_aim_melee",
        "a_aimlayer_knife_crouch_neutral",
        "a_aimlayer_melee2_crouch_neutral",
        "pb_crouch_aim",
    },
    pistol = {
        "pb_crouch_ads_pistol",
        "pb_crouch_aim_pistol",
        "a_aimlayer_pistol_crouch_neutral",
        "pb_crouch_aim",
    },
    special = {
        "pb_crouch_ads",
        "pb_crouch_aim_special",
        "a_aimlayer_physgun_crouch_neutral",
        "a_aimlayer_magic_crouch_neutral",
        "pb_crouch_aim",
    },
}

local DEFAULT_CROUCH_SEQUENCE_NAMES = {
    idle = DEFAULT_CROUCH_IDLE_SEQUENCE_NAMES.default,
    run = {
        forward = {
            default = { "pb_crouch_run_forward" },
            akimbo = { "pb_crouch_walk_forward_akimbo", "pb_crouch_run_forward_pistol", "pb_crouch_run_forward" },
            grenade = { "pb_crouch_run_forward_grenade", "pb_crouch_run_forward" },
            launcher = { "pb_crouch_run_forward_rpg", "pb_crouch_run_forward" },
            melee = { "pb_crouch_walk_forward_unarmed", "pb_crouch_run_forward" },
            pistol = { "pb_crouch_run_forward_pistol", "pb_crouch_run_forward" },
            special = { "pb_crouch_run_forward_grenade", "pb_crouch_run_forward" },
        },
        back = {
            default = { "pb_crouch_run_back" },
            akimbo = { "pb_crouch_walk_back_akimbo", "pb_crouch_run_back_pistol", "pb_crouch_run_back" },
            grenade = { "pb_crouch_run_back_grenade", "pb_crouch_run_back" },
            launcher = { "pb_crouch_run_back_rpg", "pb_crouch_run_back" },
            pistol = { "pb_crouch_run_back_pistol", "pb_crouch_run_back" },
            special = { "pb_crouch_run_back_grenade", "pb_crouch_run_back" },
        },
        left = {
            default = { "pb_crouch_run_left" },
            akimbo = { "pb_crouch_walk_left_akimbo", "pb_crouch_run_left_pistol", "pb_crouch_run_left" },
            grenade = { "pb_crouch_run_left_grenade", "pb_crouch_run_left" },
            launcher = { "pb_crouch_run_left_rpg", "pb_crouch_run_left" },
            pistol = { "pb_crouch_run_left_pistol", "pb_crouch_run_left" },
            special = { "pb_crouch_run_left_grenade", "pb_crouch_run_left" },
        },
        right = {
            default = { "pb_crouch_run_right" },
            akimbo = { "pb_crouch_walk_right_akimbo", "pb_crouch_run_right_pistol", "pb_crouch_run_right" },
            grenade = { "pb_crouch_run_right_grenade", "pb_crouch_run_right" },
            launcher = { "pb_crouch_run_right_rpg", "pb_crouch_run_right" },
            pistol = { "pb_crouch_run_right_pistol", "pb_crouch_run_right" },
            special = { "pb_crouch_run_right_grenade", "pb_crouch_run_right" },
        },
    },
    walk = {
        forward = {
            default = { "pb_crouch_run_forward" },
            akimbo = { "pb_crouch_walk_forward_akimbo", "pb_crouch_run_forward_pistol", "pb_crouch_run_forward" },
            grenade = { "pb_crouch_run_forward_grenade", "pb_crouch_run_forward" },
            launcher = { "pb_crouch_walk_forward_rpg", "pb_crouch_run_forward_rpg", "pb_crouch_run_forward" },
            melee = { "pb_crouch_walk_forward_unarmed", "pb_crouch_run_forward" },
            pistol = { "pb_crouch_walk_forward_pistol", "pb_crouch_run_forward_pistol", "pb_crouch_run_forward" },
            special = { "pb_crouch_run_forward_grenade", "pb_crouch_run_forward" },
        },
        back = {
            default = { "pb_crouch_run_back" },
            akimbo = { "pb_crouch_walk_back_akimbo", "pb_crouch_run_back_pistol", "pb_crouch_run_back" },
            grenade = { "pb_crouch_run_back_grenade", "pb_crouch_run_back" },
            launcher = { "pb_crouch_walk_back_rpg", "pb_crouch_run_back_rpg", "pb_crouch_run_back" },
            pistol = { "pb_crouch_walk_back_pistol", "pb_crouch_run_back_pistol", "pb_crouch_run_back" },
            special = { "pb_crouch_run_back_grenade", "pb_crouch_run_back" },
        },
        left = {
            default = { "pb_crouch_run_left" },
            akimbo = { "pb_crouch_walk_left_akimbo", "pb_crouch_run_left_pistol", "pb_crouch_run_left" },
            grenade = { "pb_crouch_run_left_grenade", "pb_crouch_run_left" },
            launcher = { "pb_crouch_walk_left_rpg", "pb_crouch_run_left_rpg", "pb_crouch_run_left" },
            pistol = { "pb_crouch_walk_left_pistol", "pb_crouch_run_left_pistol", "pb_crouch_run_left" },
            special = { "pb_crouch_run_left_grenade", "pb_crouch_run_left" },
        },
        right = {
            default = { "pb_crouch_run_right" },
            akimbo = { "pb_crouch_walk_right_akimbo", "pb_crouch_run_right_pistol", "pb_crouch_run_right" },
            grenade = { "pb_crouch_run_right_grenade", "pb_crouch_run_right" },
            launcher = { "pb_crouch_walk_right_rpg", "pb_crouch_run_right_rpg", "pb_crouch_run_right" },
            pistol = { "pb_crouch_walk_right_pistol", "pb_crouch_run_right_pistol", "pb_crouch_run_right" },
            special = { "pb_crouch_run_right_grenade", "pb_crouch_run_right" },
        },
    },
}

local DEFAULT_CROUCH_TRANSITION_SEQUENCE_NAMES = {
    exit = { "pb_crouch2stand", "pb_crouch_2_stand", "mp_crouch_2_stand" },
}

local CROUCH_POSE_PARAMETERS = {
    "move_x",
    "move_y",
    "move_yaw",
    "body_yaw",
    "body_pitch",
}

local MOVE_EPSILON = 5
local CROUCH_EXIT_TRANSITION_DURATION = 0.18
local math_abs = math.abs
local math_Clamp = math.Clamp
local vector_constructor = Vector

IW4DynaBaseCrouch.CROUCH_SEQUENCE_NAMES = DEFAULT_CROUCH_SEQUENCE_NAMES
IW4DynaBaseCrouch.CROUCH_IDLE_SEQUENCE_NAMES = DEFAULT_CROUCH_IDLE_SEQUENCE_NAMES
IW4DynaBaseCrouch.CROUCH_TRANSITION_SEQUENCE_NAMES = DEFAULT_CROUCH_TRANSITION_SEQUENCE_NAMES

local function GetEnableConVar()
    return GetConVar("iw4_dynabase_crouch")
end

local function IsEnabled()
    local enableConVar = GetEnableConVar()
    local mainEnableConVar = GetConVar("iw4_enabled")
    return (not mainEnableConVar or mainEnableConVar:GetBool())
        and (not enableConVar or enableConVar:GetBool())
end

local function IsProneBlockingCrouch(ply)
    if not IW4Prone then
        return false
    end

    if IW4Prone.IsProne and IW4Prone.IsProne(ply) then
        return true
    end

    if IW4Prone.IsEnteringTransition and IW4Prone.IsEnteringTransition(ply) then
        return true
    end

    if IW4Prone.IsExitingTransition and IW4Prone.IsExitingTransition(ply) then
        return true
    end

    if IW4Prone.GetState and IW4Prone.GetState(ply) == IW4Prone.STATE_PRONE then
        return true
    end

    return ply:GetNW2Bool("IW4Prone", false)
end

local function GetCrouchSequenceNames()
    if IW4DynaBase and IW4DynaBase.GetCrouchSequenceNames then
        local crouchSequenceNames = IW4DynaBase.GetCrouchSequenceNames()
        if crouchSequenceNames and (crouchSequenceNames.run or crouchSequenceNames.walk) then
            return crouchSequenceNames
        end
    end

    if IW4DynaBase and IW4DynaBase.CROUCH_SEQUENCE_NAMES then
        local crouchSequenceNames = IW4DynaBase.CROUCH_SEQUENCE_NAMES
        if crouchSequenceNames and (crouchSequenceNames.run or crouchSequenceNames.walk) then
            return crouchSequenceNames
        end
    end

    return DEFAULT_CROUCH_SEQUENCE_NAMES
end

local function GetCrouchIdleSequenceNames()
    if IW4DynaBase and IW4DynaBase.GetCrouchIdleSequenceNames then
        return IW4DynaBase.GetCrouchIdleSequenceNames()
    end

    if IW4DynaBase and IW4DynaBase.CROUCH_IDLE_SEQUENCE_NAMES then
        return IW4DynaBase.CROUCH_IDLE_SEQUENCE_NAMES
    end

    return DEFAULT_CROUCH_IDLE_SEQUENCE_NAMES
end

local function GetCrouchTransitionSequenceNames()
    if IW4DynaBase and IW4DynaBase.GetCrouchTransitionSequenceNames then
        return IW4DynaBase.GetCrouchTransitionSequenceNames()
    end

    if IW4DynaBase and IW4DynaBase.CROUCH_TRANSITION_SEQUENCE_NAMES then
        return IW4DynaBase.CROUCH_TRANSITION_SEQUENCE_NAMES
    end

    return DEFAULT_CROUCH_TRANSITION_SEQUENCE_NAMES
end

local function ResolveCrouchDirection(ply, moveVelocity)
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

local function ResolveCrouchMode(ply, animationState)
    local speed2D = animationState and animationState.speed2D or 0
    local walkSpeed = ply:GetWalkSpeed() or 200

    return speed2D > walkSpeed * 0.5 and "run" or "walk"
end

local function GetCrouchDirectionalCandidates(mode, direction, animationState)
    local crouchSequenceNames = GetCrouchSequenceNames()
    local modeNames = crouchSequenceNames[mode] or crouchSequenceNames.walk or {}
    local directionalNames = modeNames[direction] or {}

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

local function GetCrouchIdleCandidates(animationState)
    local idleNames = GetCrouchIdleSequenceNames()
    if idleNames[1] then
        return idleNames
    end

    local weaponBucket = animationState and animationState.weaponBucket or nil
    local holdType = animationState and animationState.holdType or nil

    return idleNames[weaponBucket]
        or idleNames[holdType]
        or idleNames.default
        or {}
end

local function IsCrouchSequenceExactMatch(ply, sequence, sequenceName)
    if not sequenceName or not sequence or sequence < 0 then
        return false
    end

    if not ply.GetSequenceName then
        return true
    end

    local actualSequenceName = ply:GetSequenceName(sequence)
    return actualSequenceName == sequenceName or actualSequenceName == "@" .. sequenceName
end

local function LookupCrouchTransitionSequence(ply, transitionKind)
    local transitionSequenceNames = GetCrouchTransitionSequenceNames()
    for _, sequenceName in ipairs(transitionSequenceNames[transitionKind] or {}) do
        local sequence = ply:LookupSequence(sequenceName)
        if IsCrouchSequenceExactMatch(ply, sequence, sequenceName) then
            return sequence, sequenceName
        end
    end

    return -1, nil
end

local function LookupCrouchSequence(ply, mode, direction, animationState)
    if direction == "idle" then
        for _, sequenceName in ipairs(GetCrouchIdleCandidates(animationState)) do
            local sequence = ply:LookupSequence(sequenceName)
            if IsCrouchSequenceExactMatch(ply, sequence, sequenceName) then
                return sequence, sequenceName
            end
        end

        return -1, nil
    end

    for _, sequenceName in ipairs(GetCrouchDirectionalCandidates(mode, direction, animationState)) do
        local sequence = ply:LookupSequence(sequenceName)
        if IsCrouchSequenceExactMatch(ply, sequence, sequenceName) then
            return sequence, sequenceName
        end
    end

    if mode ~= "run" then
        for _, sequenceName in ipairs(GetCrouchDirectionalCandidates("run", direction, animationState)) do
            local sequence = ply:LookupSequence(sequenceName)
            if IsCrouchSequenceExactMatch(ply, sequence, sequenceName) then
                return sequence, sequenceName
            end
        end
    end

    return -1, nil
end

local function UpdateCrouchTransitionState(ply, animationState, currentTime, proneBlocking)
    local isCrouching = animationState and animationState.stance == IW4Animation.STANCE_CROUCH

    if proneBlocking then
        ply._iw4DynabaseCrouchExitUntil = 0
        ply._iw4DynabaseCrouchWasActive = isCrouching
        return
    end

    if ply._iw4DynabaseCrouchWasActive and not isCrouching then
        ply._iw4DynabaseCrouchExitStartedAt = currentTime
        ply._iw4DynabaseCrouchExitUntil = currentTime + CROUCH_EXIT_TRANSITION_DURATION
    end

    ply._iw4DynabaseCrouchWasActive = isCrouching
end

local function GetCrouchTransitionKind(ply, currentTime)
    if (ply._iw4DynabaseCrouchExitUntil or 0) > currentTime then
        return "exit"
    end

    return nil
end

local function GetCrouchSequenceState(ply, velocity)
    if not IsEnabled() or not IsValid(ply) or not ply:Alive() then
        return nil
    end

    local moveVelocity = velocity or ply:GetVelocity()
    local animationState = IW4Animation and IW4Animation.FillState and IW4Animation.FillState(ply, {}, moveVelocity) or nil
    local currentTime = CurTime()
    local proneBlocking = IsProneBlockingCrouch(ply)
    UpdateCrouchTransitionState(ply, animationState, currentTime, proneBlocking)
    if proneBlocking then
        return nil
    end

    if ply:GetMoveType() == MOVETYPE_LADDER then
        return nil
    end

    if animationState and (animationState.mantling or animationState.airborne or animationState.landing) then
        return nil
    end

    if (ply._iw4DynabaseJumpLandUntil or 0) > currentTime then
        return nil
    end

    if (IW4DynaBaseGrenade and IW4DynaBaseGrenade.IsActionActive and IW4DynaBaseGrenade.IsActionActive(ply))
        or (ply._iw4DynabaseGrenadeUntil or 0) > currentTime then
        return nil
    end

    local transitionKind = GetCrouchTransitionKind(ply, currentTime)
    local direction = transitionKind
    local mode = nil
    local sequence, sequenceName

    if transitionKind then
        sequence, sequenceName = LookupCrouchTransitionSequence(ply, transitionKind)
    else
        if not animationState or animationState.stance ~= IW4Animation.STANCE_CROUCH then
            return nil
        end

        direction = ResolveCrouchDirection(ply, moveVelocity)
        mode = direction == "idle" and "idle" or ResolveCrouchMode(ply, animationState)
        sequence, sequenceName = LookupCrouchSequence(ply, mode, direction, animationState)
    end

    if sequence < 0 then
        return nil
    end

    return {
        direction = direction,
        mode = mode,
        transitionKind = transitionKind,
        sequence = sequence,
        sequenceName = sequenceName,
        velocity = moveVelocity,
        speed2D = moveVelocity:Length2D(),
        animationState = animationState,
    }
end

hook.Add("CalcMainActivity", "IW4DynaBaseCrouch_CalcMainActivity", function(ply, velocity)
    IW4DynaBaseCrouch._calcMainActivitySeen = true
    IW4DynaBaseCrouch._lastCalcRealm = REALM_NAME

    local crouchSequenceState = GetCrouchSequenceState(ply, velocity)
    if not crouchSequenceState then
        return
    end

    ply._iw4DynabaseCrouchLastActivitySequence = crouchSequenceState.sequence
    ply._iw4DynabaseCrouchLastActivityName = crouchSequenceState.sequenceName
    IW4DynaBaseCrouch._lastSelectedSequenceName = crouchSequenceState.sequenceName
    IW4DynaBaseCrouch._lastSelectedSequence = crouchSequenceState.sequence
    return -1, crouchSequenceState.sequence
end)
hook.Add("UpdateAnimation", "IW4DynaBaseCrouch_UpdateAnimation", function(ply, velocity, maxSeqGroundSpeed)
    IW4DynaBaseCrouch._updateAnimationSeen = true
    IW4DynaBaseCrouch._lastUpdateRealm = REALM_NAME

    local crouchSequenceState = GetCrouchSequenceState(ply, velocity)
    if not crouchSequenceState then
        ply._iw4DynabaseCrouchSequenceName = nil
        return
    end

    if ply._iw4DynabaseCrouchSequenceName ~= crouchSequenceState.sequenceName then
        if ply.AnimRestartMainSequence then
            ply:AnimRestartMainSequence()
        end
        ply._iw4DynabaseCrouchSequenceName = crouchSequenceState.sequenceName
    end

    for _, parameterName in ipairs(CROUCH_POSE_PARAMETERS) do
        if ply:LookupPoseParameter(parameterName) >= 0 then
            ply:SetPoseParameter(parameterName, 0)
        end
    end

    local playbackRate = 1
    if crouchSequenceState.transitionKind == "exit" then
        local transitionStartedAt = ply._iw4DynabaseCrouchExitStartedAt or CurTime()
        local elapsed = CurTime() - transitionStartedAt
        local sequenceDuration = ply.SequenceDuration and ply:SequenceDuration(crouchSequenceState.sequence) or 0
        if sequenceDuration > 0 and CROUCH_EXIT_TRANSITION_DURATION > 0 then
            playbackRate = math_Clamp(sequenceDuration / CROUCH_EXIT_TRANSITION_DURATION, 1, 50)
        end
        if ply.SetCycle then
            ply:SetCycle(math_Clamp(elapsed / CROUCH_EXIT_TRANSITION_DURATION, 0, 1))
        end
    end

    ply:SetPlaybackRate(playbackRate)
    IW4DynaBaseCrouch._lastPlaybackRate = playbackRate
    IW4DynaBaseCrouch._lastMaxSeqGroundSpeed = maxSeqGroundSpeed
    IW4DynaBaseCrouch._lastSequenceDuration = ply.SequenceDuration and ply:SequenceDuration(crouchSequenceState.sequence) or 0

    if ply.InvalidateBoneCache then
        ply:InvalidateBoneCache()
    end

    return true
end)
concommand.Add("iw4_crouch_anim_status", function(ply)
    if SERVER and IsValid(ply) and not ply:IsAdmin() then
        return
    end

    local target = IsValid(ply) and ply or (CLIENT and LocalPlayer and LocalPlayer() or player.GetAll()[1])
    if not IsValid(target) then
        print("[IW4-CrouchAnim] realm=" .. REALM_NAME .. " no player to inspect")
        return
    end

    local sequenceState = GetCrouchSequenceState(target)
    print("[IW4-CrouchAnim] realm=" .. REALM_NAME
        .. " enabled=" .. tostring(IsEnabled())
        .. " calcSeen=" .. tostring(IW4DynaBaseCrouch._calcMainActivitySeen)
        .. " updateSeen=" .. tostring(IW4DynaBaseCrouch._updateAnimationSeen)
        .. " player=" .. tostring(target)
        .. " ducked=" .. tostring(target:Crouching())
        .. " selected=" .. tostring(sequenceState and sequenceState.sequenceName)
        .. " selectedID=" .. tostring(sequenceState and sequenceState.sequence)
        .. " actual=" .. tostring(sequenceState and target.GetSequenceName and target:GetSequenceName(sequenceState.sequence))
        .. " mode=" .. tostring(sequenceState and sequenceState.mode)
        .. " direction=" .. tostring(sequenceState and sequenceState.direction)
        .. " transition=" .. tostring(sequenceState and sequenceState.transitionKind)
        .. " bucket=" .. tostring(sequenceState and sequenceState.animationState and sequenceState.animationState.weaponBucket)
        .. " holdType=" .. tostring(sequenceState and sequenceState.animationState and sequenceState.animationState.holdType)
        .. " playback=" .. tostring(IW4DynaBaseCrouch._lastPlaybackRate)
        .. " seqDuration=" .. tostring(IW4DynaBaseCrouch._lastSequenceDuration)
        .. " maxGround=" .. tostring(IW4DynaBaseCrouch._lastMaxSeqGroundSpeed)
        .. " lastActivity=" .. tostring(target._iw4DynabaseCrouchLastActivityName))
end)
