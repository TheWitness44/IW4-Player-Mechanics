if SERVER then
    AddCSLuaFile()
    if not GetConVar("iw4_dynabase_stand") then
        CreateConVar("iw4_dynabase_stand", "1", { FCVAR_REPLICATED, FCVAR_NOTIFY }, "Enable IW4 standing movement animation overrides through wOS DynaBase.")
    end
end

IW4DynaBaseStand = IW4DynaBaseStand or {}

local REALM_NAME = SERVER and "server" or "client"

local DEFAULT_STAND_IDLE_SEQUENCE_NAMES = {
    default = { "pb_stand_alert", "pb_hold_idle" },
    default_ads = { "pb_stand_ads", "pb_rifle_idlea_ads", "pb_rifle_idleb_ads", "pb_stand_alert" },
    akimbo = { "pb_stand_alert_akimbo", "pb_stand_alert", "pb_hold_idle" },
    akimbo_ads = { "pb_stand_alert_akimbo", "pb_stand_ads", "pb_rifle_idlea_ads", "pb_stand_alert" },
    grenade = { "pb_stand_alert", "pb_hold_idle" },
    grenade_ads = { "pb_stand_ads", "pb_rifle_idlea_ads", "pb_stand_alert" },
    launcher = { "pb_stand_alert_rpg", "pb_stand_alert", "pb_hold_idle" },
    launcher_ads = { "pb_stand_ads_rpg", "pb_stand_alert_rpg", "pb_stand_ads", "pb_stand_alert" },
    melee = { "pb_hold_idle", "pb_stand_alert" },
    melee_ads = { "pb_stand_ads", "pb_hold_idle", "pb_stand_alert" },
    mg = { "pb_stand_alert", "pb_hold_idle" },
    mg_ads = { "pb_stand_ads_mg", "pb_stand_ads", "pb_stand_alert" },
    pistol = { "pb_stand_alert_pistol", "pb_stand_alert", "pb_hold_idle" },
    pistol_ads = { "pb_stand_ads_pistol", "pb_stand_alert_pistol", "pb_stand_ads", "pb_stand_alert" },
    shield = { "pb_stand_alert_shield", "pb_stand_alert", "pb_hold_idle" },
    shield_ads = { "pb_stand_alert_shield", "pb_stand_ads", "pb_stand_alert" },
    special = { "pb_hold_idle", "pb_stand_alert" },
    special_ads = { "pb_stand_ads", "pb_hold_idle", "pb_stand_alert" },
}

local DEFAULT_STAND_SEQUENCE_NAMES = {
    idle = DEFAULT_STAND_IDLE_SEQUENCE_NAMES.default,
    walk = {
        forward = {
            default = { "pb_stand_shoot_walk_forward" },
            akimbo = { "pb_walk_forward_akimbo", "pb_stand_shoot_walk_forward" },
            grenade = { "pb_stand_shoot_walk_forward" },
            launcher = { "pb_walk_forward_rpg_ads", "pb_stand_shoot_walk_forward" },
            melee = { "pb_hold_run", "pb_stand_shoot_walk_forward" },
            mg = { "pb_walk_forward_mg", "pb_stand_shoot_walk_forward" },
            pistol = { "pb_combatwalk_forward_loop_pistol", "pb_stand_shoot_walk_forward" },
            shield = { "pb_walk_forward_shield", "pb_stand_shoot_walk_forward" },
            special = { "pb_hold_run", "pb_stand_shoot_walk_forward" },
        },
        back = {
            default = { "pb_stand_shoot_walk_back" },
            akimbo = { "pb_walk_back_akimbo", "pb_stand_shoot_walk_back" },
            grenade = { "pb_stand_shoot_walk_back" },
            launcher = { "pb_walk_back_rpg_ads", "pb_stand_shoot_walk_back" },
            melee = { "pb_hold_run_back", "pb_stand_shoot_walk_back" },
            mg = { "pb_stand_shoot_walk_back" },
            pistol = { "pb_combatwalk_back_loop_pistol", "pb_stand_shoot_walk_back" },
            shield = { "pb_walk_back_shield", "pb_stand_shoot_walk_back" },
            special = { "pb_hold_run_back", "pb_stand_shoot_walk_back" },
        },
        left = {
            default = { "pb_stand_shoot_walk_left" },
            akimbo = { "pb_walk_left_akimbo", "pb_stand_shoot_walk_left" },
            grenade = { "pb_stand_shoot_walk_left" },
            launcher = { "pb_walk_left_rpg_ads", "pb_stand_shoot_walk_left" },
            melee = { "pb_hold_run_left", "pb_stand_shoot_walk_left" },
            mg = { "pb_stand_shoot_walk_left" },
            pistol = { "pb_combatwalk_left_loop_pistol", "pb_stand_shoot_walk_left" },
            shield = { "pb_walk_left_shield", "pb_stand_shoot_walk_left" },
            special = { "pb_hold_run_left", "pb_stand_shoot_walk_left" },
        },
        right = {
            default = { "pb_stand_shoot_walk_right" },
            akimbo = { "pb_walk_right_akimbo", "pb_stand_shoot_walk_right" },
            grenade = { "pb_stand_shoot_walk_right" },
            launcher = { "pb_walk_right_rpg_ads", "pb_stand_shoot_walk_right" },
            melee = { "pb_hold_run_right", "pb_stand_shoot_walk_right" },
            mg = { "pb_stand_shoot_walk_right" },
            pistol = { "pb_combatwalk_right_loop_pistol", "pb_stand_shoot_walk_right" },
            shield = { "pb_walk_right_shield", "pb_stand_shoot_walk_right" },
            special = { "pb_hold_run_right", "pb_stand_shoot_walk_right" },
        },
    },
    run = {
        forward = {
            default = { "pb_combatrun_forward_loop", "pb_run_fast" },
            akimbo = { "pb_combatrun_forward_akimbo", "pb_combatrun_forward_loop" },
            grenade = { "pb_combatrun_forward_loop_stickgrenade", "pb_combatrun_forward_loop" },
            launcher = { "pb_combatrun_forward_rpg", "pb_combatrun_forward_loop" },
            melee = { "pb_hold_run", "pb_combatrun_forward_loop" },
            mg = { "pb_combatrun_forward_mg", "pb_combatrun_forward_loop" },
            pistol = { "pb_pistol_run_fast", "pb_combatrun_forward_loop" },
            shield = { "pb_combatrun_forward_shield", "pb_combatrun_forward_loop" },
            special = { "pb_hold_run", "pb_combatrun_forward_loop" },
        },
        back = {
            default = { "pb_combatrun_back_loop" },
            akimbo = { "pb_combatrun_back_akimbo", "pb_combatrun_back_loop" },
            grenade = { "pb_combatrun_back_loop_grenade", "pb_combatrun_back_loop" },
            launcher = { "pb_combatrun_back_rpg", "pb_combatrun_back_loop" },
            melee = { "pb_hold_run_back", "pb_combatrun_back_loop" },
            mg = { "pb_combatrun_back_mg", "pb_combatrun_back_loop" },
            pistol = { "pb_combatrun_back_loop_pistol", "pb_combatrun_back_loop" },
            shield = { "pb_combatrun_back_shield", "pb_combatrun_back_loop" },
            special = { "pb_hold_run_back", "pb_combatrun_back_loop" },
        },
        left = {
            default = { "pb_combatrun_left_loop" },
            akimbo = { "pb_combatrun_left_akimbo", "pb_combatrun_left_loop" },
            grenade = { "pb_combatrun_left_loop_grenade", "pb_combatrun_left_loop" },
            launcher = { "pb_combatrun_left_rpg", "pb_combatrun_left_loop" },
            melee = { "pb_hold_run_left", "pb_combatrun_left_loop" },
            mg = { "pb_combatrun_left_mg", "pb_combatrun_left_loop" },
            pistol = { "pb_combatrun_left_loop_pistol", "pb_combatrun_left_loop" },
            shield = { "pb_combatrun_left_shield", "pb_combatrun_left_loop" },
            special = { "pb_hold_run_left", "pb_combatrun_left_loop" },
        },
        right = {
            default = { "pb_combatrun_right_loop" },
            akimbo = { "pb_combatrun_right_akimbo", "pb_combatrun_right_loop" },
            grenade = { "pb_combatrun_right_loop_grenade", "pb_combatrun_right_loop" },
            launcher = { "pb_combatrun_right_rpg", "pb_combatrun_right_loop" },
            melee = { "pb_hold_run_right", "pb_combatrun_right_loop" },
            mg = { "pb_combatrun_right_mg", "pb_combatrun_right_loop" },
            pistol = { "pb_combatrun_right_loop_pistol", "pb_combatrun_right_loop" },
            shield = { "pb_combatrun_right_shield", "pb_combatrun_right_loop" },
            special = { "pb_hold_run_right", "pb_combatrun_right_loop" },
        },
    },
    sprint = {
        forward = {
            default = { "pb_sprint" },
            akimbo = { "pb_sprint_akimbo", "pb_sprint" },
            grenade = { "pb_sprint_gundown", "pb_sprint" },
            launcher = { "pb_sprint_rpg", "pb_sprint" },
            melee = { "pb_sprint_hold", "pb_sprint" },
            mg = { "pb_sprint_mg", "pb_sprint" },
            pistol = { "pb_sprint_pistol", "pb_sprint" },
            shield = { "pb_sprint_shield", "pb_sprint" },
            special = { "pb_sprint_gundown", "pb_sprint_hold", "pb_sprint" },
        },
    },
}

local STAND_POSE_PARAMETERS = {
    "move_x",
    "move_y",
    "move_yaw",
    "body_yaw",
    "body_pitch",
}

local MOVE_EPSILON = 5
local PLAYBACK_RATE_MIN = 0.1
local PLAYBACK_RATE_MAX = 2
local math_abs = math.abs
local math_Clamp = math.Clamp
local vector_constructor = Vector

IW4DynaBaseStand.STAND_SEQUENCE_NAMES = DEFAULT_STAND_SEQUENCE_NAMES
IW4DynaBaseStand.STAND_IDLE_SEQUENCE_NAMES = DEFAULT_STAND_IDLE_SEQUENCE_NAMES

local function GetEnableConVar()
    return GetConVar("iw4_dynabase_stand")
end

local function IsEnabled()
    local enableConVar = GetEnableConVar()
    local mainEnableConVar = GetConVar("iw4_enabled")
    return (not mainEnableConVar or mainEnableConVar:GetBool())
        and (not enableConVar or enableConVar:GetBool())
end

local function GetStandSequenceNames()
    if IW4DynaBase and IW4DynaBase.GetStandSequenceNames then
        local standSequenceNames = IW4DynaBase.GetStandSequenceNames()
        if standSequenceNames and (standSequenceNames.run or standSequenceNames.walk or standSequenceNames.sprint) then
            return standSequenceNames
        end
    end

    if IW4DynaBase and IW4DynaBase.STAND_SEQUENCE_NAMES then
        local standSequenceNames = IW4DynaBase.STAND_SEQUENCE_NAMES
        if standSequenceNames and (standSequenceNames.run or standSequenceNames.walk or standSequenceNames.sprint) then
            return standSequenceNames
        end
    end

    return DEFAULT_STAND_SEQUENCE_NAMES
end

local function GetStandIdleSequenceNames()
    if IW4DynaBase and IW4DynaBase.GetStandIdleSequenceNames then
        return IW4DynaBase.GetStandIdleSequenceNames()
    end

    if IW4DynaBase and IW4DynaBase.STAND_IDLE_SEQUENCE_NAMES then
        return IW4DynaBase.STAND_IDLE_SEQUENCE_NAMES
    end

    return DEFAULT_STAND_IDLE_SEQUENCE_NAMES
end

local function IsProneBlockingStand(ply)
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

local function ResolveStandDirection(ply, moveVelocity)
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

local function ResolveStandMode(animationState)
    if not animationState then
        return "walk"
    end

    if animationState.locomotion == IW4Animation.LOCOMOTION_SPRINT then
        return "sprint"
    end

    if animationState.locomotion == IW4Animation.LOCOMOTION_RUN then
        return "run"
    end

    return "walk"
end

local function GetStandDirectionalCandidates(mode, direction, animationState)
    local standSequenceNames = GetStandSequenceNames()
    local modeNames = standSequenceNames[mode] or standSequenceNames.walk or {}
    local directionalNames = modeNames[direction] or modeNames.forward or {}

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

local function GetStandIdleCandidates(animationState)
    local idleNames = GetStandIdleSequenceNames()
    if idleNames[1] then
        return idleNames
    end

    local weaponBucket = animationState and animationState.weaponBucket or nil
    local holdType = animationState and animationState.holdType or nil
    local suffix = animationState and animationState.weaponADS and "_ads" or ""

    if suffix ~= "" then
        return idleNames[(weaponBucket or "") .. suffix]
            or idleNames[(holdType or "") .. suffix]
            or idleNames.default_ads
            or idleNames[weaponBucket]
            or idleNames[holdType]
            or idleNames.default
            or {}
    end

    return idleNames[weaponBucket]
        or idleNames[holdType]
        or idleNames.default
        or {}
end

local function IsStandSequenceExactMatch(ply, sequence, sequenceName)
    if not sequenceName or not sequence or sequence < 0 then
        return false
    end

    if not ply.GetSequenceName then
        return true
    end

    local actualSequenceName = ply:GetSequenceName(sequence)
    return actualSequenceName == sequenceName or actualSequenceName == "@" .. sequenceName
end

local function LookupStandCandidates(ply, candidates)
    for _, sequenceName in ipairs(candidates or {}) do
        local sequence = ply:LookupSequence(sequenceName)
        if IsStandSequenceExactMatch(ply, sequence, sequenceName) then
            return sequence, sequenceName
        end
    end

    return -1, nil
end

local function LookupStandSequence(ply, mode, direction, animationState)
    if direction == "idle" then
        return LookupStandCandidates(ply, GetStandIdleCandidates(animationState))
    end

    if mode == "sprint" then
        local sequence, sequenceName = LookupStandCandidates(ply, GetStandDirectionalCandidates("sprint", "forward", animationState))
        if sequence >= 0 then return sequence, sequenceName end

        sequence, sequenceName = LookupStandCandidates(ply, GetStandDirectionalCandidates("run", direction, animationState))
        if sequence >= 0 then return sequence, sequenceName end

        return LookupStandCandidates(ply, GetStandDirectionalCandidates("walk", direction, animationState))
    end

    local sequence, sequenceName = LookupStandCandidates(ply, GetStandDirectionalCandidates(mode, direction, animationState))
    if sequence >= 0 then
        return sequence, sequenceName
    end

    if mode ~= "run" then
        sequence, sequenceName = LookupStandCandidates(ply, GetStandDirectionalCandidates("run", direction, animationState))
        if sequence >= 0 then return sequence, sequenceName end
    end

    if mode ~= "walk" then
        return LookupStandCandidates(ply, GetStandDirectionalCandidates("walk", direction, animationState))
    end

    return -1, nil
end

local function IsStandStateBlocked(ply, animationState)
    if not animationState or animationState.stance ~= IW4Animation.STANCE_STAND then
        return true
    end

    if (IW4DynaBaseGrenade and IW4DynaBaseGrenade.IsActionActive and IW4DynaBaseGrenade.IsActionActive(ply))
        or (ply._iw4DynabaseGrenadeUntil or 0) > CurTime() then
        return true
    end

    if animationState.mantling or animationState.airborne or animationState.landing then
        return true
    end

    if (ply._iw4DynabaseJumpLandUntil or 0) > CurTime() then
        return true
    end

    local moveType = ply:GetMoveType()
    if moveType == MOVETYPE_LADDER or moveType == MOVETYPE_NOCLIP then
        return true
    end

    if IsProneBlockingStand(ply) then
        return true
    end

    if (ply._iw4DynabaseCrouchExitUntil or 0) > CurTime() then
        return true
    end

    return false
end

local function GetStandSequenceState(ply, velocity)
    if not IsEnabled() or not IsValid(ply) or not ply:Alive() then
        return nil
    end

    local moveVelocity = velocity or ply:GetVelocity()
    local animationState = IW4Animation and IW4Animation.FillState and IW4Animation.FillState(ply, {}, moveVelocity) or nil
    if IsStandStateBlocked(ply, animationState) then
        return nil
    end

    local direction = ResolveStandDirection(ply, moveVelocity)
    local mode = direction == "idle" and "idle" or ResolveStandMode(animationState)
    if mode == "sprint" then
        direction = "forward"
    end

    local sequence, sequenceName = LookupStandSequence(ply, mode, direction, animationState)
    if sequence < 0 then
        return nil
    end

    return {
        direction = direction,
        mode = mode,
        sequence = sequence,
        sequenceName = sequenceName,
        velocity = moveVelocity,
        speed2D = moveVelocity:Length2D(),
        animationState = animationState,
    }
end

local function GetStandPlaybackRate(standSequenceState)
    if not standSequenceState or standSequenceState.direction == "idle" then
        return 1
    end

    local animationState = standSequenceState.animationState
    return math_Clamp(animationState and animationState.playbackRateHint or 1, PLAYBACK_RATE_MIN, PLAYBACK_RATE_MAX)
end

hook.Add("CalcMainActivity", "IW4DynaBaseStand_CalcMainActivity", function(ply, velocity)
    IW4DynaBaseStand._calcMainActivitySeen = true
    IW4DynaBaseStand._lastCalcRealm = REALM_NAME

    local standSequenceState = GetStandSequenceState(ply, velocity)
    if not standSequenceState then
        return
    end

    ply._iw4DynabaseStandLastActivitySequence = standSequenceState.sequence
    ply._iw4DynabaseStandLastActivityName = standSequenceState.sequenceName
    IW4DynaBaseStand._lastSelectedSequenceName = standSequenceState.sequenceName
    IW4DynaBaseStand._lastSelectedSequence = standSequenceState.sequence
    return -1, standSequenceState.sequence
end)
hook.Add("UpdateAnimation", "IW4DynaBaseStand_UpdateAnimation", function(ply, velocity, maxSeqGroundSpeed)
    IW4DynaBaseStand._updateAnimationSeen = true
    IW4DynaBaseStand._lastUpdateRealm = REALM_NAME

    local standSequenceState = GetStandSequenceState(ply, velocity)
    if not standSequenceState then
        ply._iw4DynabaseStandSequenceName = nil
        return
    end

    if ply._iw4DynabaseStandSequenceName ~= standSequenceState.sequenceName then
        if ply.AnimRestartMainSequence then
            ply:AnimRestartMainSequence()
        end
        ply._iw4DynabaseStandSequenceName = standSequenceState.sequenceName
    end

    for _, parameterName in ipairs(STAND_POSE_PARAMETERS) do
        if ply:LookupPoseParameter(parameterName) >= 0 then
            ply:SetPoseParameter(parameterName, 0)
        end
    end

    local playbackRate = GetStandPlaybackRate(standSequenceState)
    ply:SetPlaybackRate(playbackRate)
    IW4DynaBaseStand._lastPlaybackRate = playbackRate
    IW4DynaBaseStand._lastMaxSeqGroundSpeed = maxSeqGroundSpeed
    IW4DynaBaseStand._lastSequenceDuration = ply.SequenceDuration and ply:SequenceDuration(standSequenceState.sequence) or 0

    if ply.InvalidateBoneCache then
        ply:InvalidateBoneCache()
    end

    return true
end)
concommand.Add("iw4_stand_anim_status", function(ply)
    if SERVER and IsValid(ply) and not ply:IsAdmin() then
        return
    end

    local target = IsValid(ply) and ply or (CLIENT and LocalPlayer and LocalPlayer() or player.GetAll()[1])
    if not IsValid(target) then
        print("[IW4-StandAnim] realm=" .. REALM_NAME .. " no player to inspect")
        return
    end

    local sequenceState = GetStandSequenceState(target)
    print("[IW4-StandAnim] realm=" .. REALM_NAME
        .. " enabled=" .. tostring(IsEnabled())
        .. " calcSeen=" .. tostring(IW4DynaBaseStand._calcMainActivitySeen)
        .. " updateSeen=" .. tostring(IW4DynaBaseStand._updateAnimationSeen)
        .. " player=" .. tostring(target)
        .. " selected=" .. tostring(sequenceState and sequenceState.sequenceName)
        .. " selectedID=" .. tostring(sequenceState and sequenceState.sequence)
        .. " actual=" .. tostring(sequenceState and target.GetSequenceName and target:GetSequenceName(sequenceState.sequence))
        .. " mode=" .. tostring(sequenceState and sequenceState.mode)
        .. " direction=" .. tostring(sequenceState and sequenceState.direction)
        .. " bucket=" .. tostring(sequenceState and sequenceState.animationState and sequenceState.animationState.weaponBucket)
        .. " holdType=" .. tostring(sequenceState and sequenceState.animationState and sequenceState.animationState.holdType)
        .. " ads=" .. tostring(sequenceState and sequenceState.animationState and sequenceState.animationState.weaponADS)
        .. " playback=" .. tostring(IW4DynaBaseStand._lastPlaybackRate)
        .. " seqDuration=" .. tostring(IW4DynaBaseStand._lastSequenceDuration)
        .. " maxGround=" .. tostring(IW4DynaBaseStand._lastMaxSeqGroundSpeed)
        .. " lastActivity=" .. tostring(target._iw4DynabaseStandLastActivityName))
end)
