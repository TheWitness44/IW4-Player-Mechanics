if SERVER then
    AddCSLuaFile()
    if not GetConVar("iw4_dynabase_ladder") then
        CreateConVar("iw4_dynabase_ladder", "1", { FCVAR_REPLICATED, FCVAR_NOTIFY }, "Enable IW4 ladder climb animation loops through wOS DynaBase.")
    end

    if not GetConVar("iw4_dynabase_ladder_yaw_offset") then
        CreateConVar("iw4_dynabase_ladder_yaw_offset", "0", { FCVAR_REPLICATED, FCVAR_NOTIFY }, "Yaw offset applied to IW4 ladder climb animations.")
    end

    local ladderYawConVar = GetConVar("iw4_dynabase_ladder_yaw_offset")
    if ladderYawConVar and ladderYawConVar:GetFloat() == 180 then
        RunConsoleCommand("iw4_dynabase_ladder_yaw_offset", "0")
    end
end

IW4DynaBaseLadder = IW4DynaBaseLadder or {}

local REALM_NAME = SERVER and "server" or "client"
local LADDER_UP_SEQUENCE = "pb_climbup"
local LADDER_DOWN_SEQUENCE = "pb_climbdown"
local LADDER_MOVE_EPSILON = 4
local DEFAULT_LADDER_CLIMB_SPEED = 128
local PLAYBACK_RATE_MIN = 0.15
local PLAYBACK_RATE_MAX = 1.8
local CYCLE_HOLD_ON_STOP = 0.5
local LADDER_POSE_PARAMETERS = { "move_x", "move_y", "move_yaw", "body_yaw", "body_pitch" }

local math_abs = math.abs
local math_Clamp = math.Clamp
local math_fmod = math.fmod
local angle_constructor = Angle

local function IsEnabled()
    local coreEnabled = IW4Animation and IW4Animation.IsEnabled and IW4Animation.IsEnabled() or true
    if not coreEnabled then return false end

    local conVar = GetConVar("iw4_dynabase_ladder")
    return not conVar or conVar:GetBool()
end

local function IsLadderSequenceExactMatch(ply, sequence, sequenceName)
    if not sequenceName or not sequence or sequence < 0 then
        return false
    end

    if not ply.GetSequenceName then
        return true
    end

    local actualSequenceName = ply:GetSequenceName(sequence)
    return actualSequenceName == sequenceName or actualSequenceName == "@" .. sequenceName
end

local function GetLadderDirection(ply, velocity)
    local verticalSpeed = velocity and velocity.z or 0

    if verticalSpeed > LADDER_MOVE_EPSILON then
        ply._iw4DynabaseLadderDirection = "up"
        return "up", verticalSpeed
    end

    if verticalSpeed < -LADDER_MOVE_EPSILON then
        ply._iw4DynabaseLadderDirection = "down"
        return "down", verticalSpeed
    end

    return ply._iw4DynabaseLadderDirection or "up", 0
end

local function ClearLadderState(ply)
    if not IsValid(ply) then return end

    if ply._iw4DynabaseLadderSequenceName and ply.SetRenderAngles then
        ply:SetRenderAngles(ply:GetAngles())
    end

    ply._iw4DynabaseLadderSequenceName = nil
    ply._iw4DynabaseLadderCycle = nil
end

local function GetLadderSequenceState(ply, velocity)
    if not IsEnabled() or not IsValid(ply) or not ply:Alive() then
        ClearLadderState(ply)
        return nil
    end

    if ply:GetMoveType() ~= MOVETYPE_LADDER then
        ClearLadderState(ply)
        return nil
    end

    local moveVelocity = velocity or ply:GetVelocity()
    local direction, verticalSpeed = GetLadderDirection(ply, moveVelocity)
    local sequenceName = direction == "down" and LADDER_DOWN_SEQUENCE or LADDER_UP_SEQUENCE
    local sequence = ply:LookupSequence(sequenceName)
    if not IsLadderSequenceExactMatch(ply, sequence, sequenceName) then
        ClearLadderState(ply)
        return nil
    end

    return {
        direction = direction,
        sequence = sequence,
        sequenceName = sequenceName,
        velocity = moveVelocity,
        verticalSpeed = verticalSpeed,
        speed = math_abs(verticalSpeed),
        moving = math_abs(verticalSpeed) > LADDER_MOVE_EPSILON,
        duration = ply.SequenceDuration and ply:SequenceDuration(sequence) or 0,
    }
end

local function GetLadderPlaybackRate(ply, sequenceState)
    if not sequenceState or not sequenceState.moving then
        return 0
    end

    local ladderSpeed = ply.GetLadderClimbSpeed and ply:GetLadderClimbSpeed() or DEFAULT_LADDER_CLIMB_SPEED
    if not isnumber(ladderSpeed) or ladderSpeed <= 0 then
        ladderSpeed = DEFAULT_LADDER_CLIMB_SPEED
    end

    return math_Clamp(sequenceState.speed / ladderSpeed, PLAYBACK_RATE_MIN, PLAYBACK_RATE_MAX)
end

local function GetLadderYawOffset()
    local conVar = GetConVar("iw4_dynabase_ladder_yaw_offset")
    return conVar and conVar:GetFloat() or 0
end

local function ApplyLadderRenderYaw(ply)
    if not ply.SetRenderAngles then return end

    local baseAngles = ply:GetAngles()
    ply:SetRenderAngles(angle_constructor(0, baseAngles.y + GetLadderYawOffset(), 0))
end

local function UpdateLadderCycle(ply, sequenceState, playbackRate)
    local sequenceDuration = sequenceState.duration or 0
    local cycle = ply._iw4DynabaseLadderCycle

    if not isnumber(cycle) then
        cycle = sequenceState.moving and 0 or CYCLE_HOLD_ON_STOP
    end

    if sequenceState.moving and sequenceDuration > 0 and playbackRate > 0 then
        cycle = cycle + FrameTime() * playbackRate / sequenceDuration
        cycle = math_fmod(cycle, 1)
        if cycle < 0 then
            cycle = cycle + 1
        end
    end

    ply._iw4DynabaseLadderCycle = cycle
    ply:SetCycle(cycle)
    return cycle
end

hook.Add("CalcMainActivity", "IW4DynaBaseLadder_CalcMainActivity", function(ply, velocity)
    IW4DynaBaseLadder._calcMainActivitySeen = true
    IW4DynaBaseLadder._lastCalcRealm = REALM_NAME

    local sequenceState = GetLadderSequenceState(ply, velocity)
    if not sequenceState then
        return
    end

    ply._iw4DynabaseLadderLastActivitySequence = sequenceState.sequence
    ply._iw4DynabaseLadderLastActivityName = sequenceState.sequenceName
    IW4DynaBaseLadder._lastSelectedSequenceName = sequenceState.sequenceName
    IW4DynaBaseLadder._lastSelectedSequence = sequenceState.sequence
    return -1, sequenceState.sequence
end)
hook.Add("UpdateAnimation", "IW4DynaBaseLadder_UpdateAnimation", function(ply, velocity, maxSeqGroundSpeed)
    IW4DynaBaseLadder._updateAnimationSeen = true
    IW4DynaBaseLadder._lastUpdateRealm = REALM_NAME

    local sequenceState = GetLadderSequenceState(ply, velocity)
    if not sequenceState then
        ply._iw4DynabaseLadderSequenceName = nil
        return
    end

    if ply._iw4DynabaseLadderSequenceName ~= sequenceState.sequenceName then
        if ply.AnimRestartMainSequence then
            ply:AnimRestartMainSequence()
        end
        ply._iw4DynabaseLadderSequenceName = sequenceState.sequenceName
        ply._iw4DynabaseLadderCycle = sequenceState.moving and 0 or CYCLE_HOLD_ON_STOP
    end

    for _, parameterName in ipairs(LADDER_POSE_PARAMETERS) do
        if ply:LookupPoseParameter(parameterName) >= 0 then
            ply:SetPoseParameter(parameterName, 0)
        end
    end

    local playbackRate = GetLadderPlaybackRate(ply, sequenceState)
    local cycle = UpdateLadderCycle(ply, sequenceState, playbackRate)
    ApplyLadderRenderYaw(ply)
    ply:SetPlaybackRate(0)
    IW4DynaBaseLadder._lastPlaybackRate = playbackRate
    IW4DynaBaseLadder._lastCycle = cycle
    IW4DynaBaseLadder._lastYawOffset = GetLadderYawOffset()
    IW4DynaBaseLadder._lastMaxSeqGroundSpeed = maxSeqGroundSpeed
    IW4DynaBaseLadder._lastSequenceDuration = sequenceState.duration

    if ply.InvalidateBoneCache then
        ply:InvalidateBoneCache()
    end

    return true
end)
concommand.Add("iw4_ladder_anim_status", function(ply)
    if SERVER and IsValid(ply) and not ply:IsAdmin() then
        return
    end

    local target = IsValid(ply) and ply or (CLIENT and LocalPlayer and LocalPlayer() or player.GetAll()[1])
    if not IsValid(target) then
        print("[IW4-LadderAnim] realm=" .. REALM_NAME .. " no player to inspect")
        return
    end

    local sequenceState = GetLadderSequenceState(target)
    print("[IW4-LadderAnim] realm=" .. REALM_NAME
        .. " enabled=" .. tostring(IsEnabled())
        .. " calcSeen=" .. tostring(IW4DynaBaseLadder._calcMainActivitySeen)
        .. " updateSeen=" .. tostring(IW4DynaBaseLadder._updateAnimationSeen)
        .. " player=" .. tostring(target)
        .. " moveType=" .. tostring(target:GetMoveType())
        .. " selected=" .. tostring(sequenceState and sequenceState.sequenceName)
        .. " selectedID=" .. tostring(sequenceState and sequenceState.sequence)
        .. " direction=" .. tostring(sequenceState and sequenceState.direction)
        .. " vertical=" .. tostring(sequenceState and sequenceState.verticalSpeed)
        .. " playback=" .. tostring(IW4DynaBaseLadder._lastPlaybackRate)
        .. " cycle=" .. tostring(IW4DynaBaseLadder._lastCycle)
        .. " yawOffset=" .. tostring(IW4DynaBaseLadder._lastYawOffset)
        .. " seqDuration=" .. tostring(IW4DynaBaseLadder._lastSequenceDuration)
        .. " maxGround=" .. tostring(IW4DynaBaseLadder._lastMaxSeqGroundSpeed)
        .. " lastActivity=" .. tostring(target._iw4DynabaseLadderLastActivityName))
end)
