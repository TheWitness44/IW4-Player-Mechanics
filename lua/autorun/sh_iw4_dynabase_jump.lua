if SERVER then
    AddCSLuaFile()
    if not GetConVar("iw4_dynabase_jump") then
        CreateConVar("iw4_dynabase_jump", "1", { FCVAR_REPLICATED, FCVAR_NOTIFY }, "Enable IW4 jump and landing animation overrides through wOS DynaBase.")
    end
end

IW4DynaBaseJump = IW4DynaBaseJump or {}

local REALM_NAME = SERVER and "server" or "client"
local MOVE_EPSILON = 35

local DEFAULT_JUMP_SEQUENCE_NAMES = {
    takeoff = {
        stand = {
            default = { "pb_standjump_takeoff" },
            akimbo = { "pb_standjump_takeoff_pistol", "pb_standjump_takeoff" },
            pistol = { "pb_standjump_takeoff_pistol", "pb_standjump_takeoff" },
        },
        run = {
            default = { "pb_runjump_takeoff", "pb_standjump_takeoff" },
            akimbo = { "pb_runjump_takeoff_pistol", "pb_runjump_takeoff", "pb_standjump_takeoff_pistol" },
            pistol = { "pb_runjump_takeoff_pistol", "pb_runjump_takeoff", "pb_standjump_takeoff_pistol" },
        },
    },
    land = {
        stand = {
            default = { "pb_standjump_land" },
            akimbo = { "pb_standjump_land_pistol", "pb_standjump_land" },
            pistol = { "pb_standjump_land_pistol", "pb_standjump_land" },
        },
        run = {
            default = { "pb_runjump_land", "pb_standjump_land" },
            akimbo = { "pb_runjump_land_pistol", "pb_runjump_land", "pb_standjump_land_pistol" },
            pistol = { "pb_runjump_land_pistol", "pb_runjump_land", "pb_standjump_land_pistol" },
        },
    },
}

IW4DynaBaseJump.JUMP_SEQUENCE_NAMES = DEFAULT_JUMP_SEQUENCE_NAMES

local function IsEnabled()
    local coreEnabled = IW4Animation and IW4Animation.IsEnabled and IW4Animation.IsEnabled() or true
    if not coreEnabled then return false end

    local conVar = GetConVar("iw4_dynabase_jump")
    return not conVar or conVar:GetBool()
end

local function GetJumpSequenceNames()
    if IW4DynaBase and IW4DynaBase.GetJumpSequenceNames then
        return IW4DynaBase.GetJumpSequenceNames()
    end

    if IW4DynaBase and IW4DynaBase.JUMP_SEQUENCE_NAMES then
        return IW4DynaBase.JUMP_SEQUENCE_NAMES
    end

    return DEFAULT_JUMP_SEQUENCE_NAMES
end

local function IsJumpSequenceExactMatch(ply, sequence, sequenceName)
    return sequence and sequence >= 0 and ply.GetSequenceName and ply:GetSequenceName(sequence) == sequenceName
end

local function LookupJumpCandidates(ply, candidates)
    if not istable(candidates) then
        return -1, nil
    end

    for _, sequenceName in ipairs(candidates) do
        local sequence = ply:LookupSequence(sequenceName)
        if IsJumpSequenceExactMatch(ply, sequence, sequenceName) then
            return sequence, sequenceName
        end
    end

    return -1, nil
end

local function ResolveJumpWeaponKey(animationState)
    local bucket = animationState and animationState.weaponBucket
    if bucket == IW4Animation.WEAPON_AKIMBO then return "akimbo" end
    if bucket == IW4Animation.WEAPON_PISTOL then return "pistol" end
    return "default"
end

local function ResolveJumpMode(animationState)
    if animationState and (animationState.speed2D or 0) > MOVE_EPSILON then
        return "run"
    end

    return "stand"
end

local function GetJumpCandidates(phase, mode, animationState)
    local sequenceNames = GetJumpSequenceNames()
    local phaseTable = sequenceNames and sequenceNames[phase]
    local modeTable = phaseTable and (phaseTable[mode] or phaseTable.stand or phaseTable.run)
    if not modeTable then
        return nil
    end

    local weaponKey = ResolveJumpWeaponKey(animationState)
    return modeTable[weaponKey] or modeTable.default
end

local function GetJumpPhase(ply, animationState, currentTime)
    if animationState and animationState.airborne then
        return "takeoff"
    end

    if animationState and animationState.landing then
        return "land"
    end

    if (ply._iw4DynabaseJumpLandUntil or 0) > currentTime then
        return "land"
    end

    return nil
end

local function IsJumpStateBlocked(ply, animationState)
    if not animationState then return true end
    if animationState.mantling then return true end
    if animationState.stance == IW4Animation.STANCE_PRONE then return true end

    local moveType = ply:GetMoveType()
    if moveType == MOVETYPE_LADDER or moveType == MOVETYPE_NOCLIP then
        return true
    end

    return false
end

local function GetJumpSequenceState(ply, velocity)
    if not IsEnabled() or not IsValid(ply) or not ply:Alive() then
        return nil
    end

    local currentTime = CurTime()
    local moveVelocity = velocity or ply:GetVelocity()
    local animationState = IW4Animation and IW4Animation.FillState and IW4Animation.FillState(ply, {}, moveVelocity) or nil
    if IsJumpStateBlocked(ply, animationState) then
        ply._iw4DynabaseJumpLandUntil = 0
        ply._iw4DynabaseJumpLandTime = nil
        ply._iw4DynabaseJumpLandSequenceName = nil
        return nil
    end

    local phase = GetJumpPhase(ply, animationState, currentTime)
    if not phase then
        ply._iw4DynabaseJumpLandUntil = 0
        ply._iw4DynabaseJumpLandTime = nil
        ply._iw4DynabaseJumpLandSequenceName = nil
        return nil
    end

    local mode = ResolveJumpMode(animationState)
    local sequence, sequenceName = LookupJumpCandidates(ply, GetJumpCandidates(phase, mode, animationState))
    if sequence < 0 and mode ~= "stand" then
        sequence, sequenceName = LookupJumpCandidates(ply, GetJumpCandidates(phase, "stand", animationState))
        mode = "stand"
    end

    if sequence < 0 then
        return nil
    end

    if phase == "land" and animationState and animationState.landing then
        local duration = ply.SequenceDuration and ply:SequenceDuration(sequence) or 0
        local landTime = IW4Jump and IW4Jump.GetLandTime and IW4Jump.GetLandTime(ply) or currentTime
        if ply._iw4DynabaseJumpLandTime ~= landTime or ply._iw4DynabaseJumpLandSequenceName ~= sequenceName then
            ply._iw4DynabaseJumpLandTime = landTime
            ply._iw4DynabaseJumpLandSequenceName = sequenceName
            ply._iw4DynabaseJumpLandUntil = currentTime + math.min(duration, 0.75)
        end
    end

    return {
        phase = phase,
        mode = mode,
        sequence = sequence,
        sequenceName = sequenceName,
        velocity = moveVelocity,
        speed2D = moveVelocity:Length2D(),
        animationState = animationState,
    }
end

hook.Add("CalcMainActivity", "IW4DynaBaseJump_CalcMainActivity", function(ply, velocity)
    IW4DynaBaseJump._calcMainActivitySeen = true
    IW4DynaBaseJump._lastCalcRealm = REALM_NAME

    local jumpSequenceState = GetJumpSequenceState(ply, velocity)
    if not jumpSequenceState then
        return
    end

    ply._iw4DynabaseJumpLastActivitySequence = jumpSequenceState.sequence
    ply._iw4DynabaseJumpLastActivityName = jumpSequenceState.sequenceName
    IW4DynaBaseJump._lastSelectedSequenceName = jumpSequenceState.sequenceName
    IW4DynaBaseJump._lastSelectedSequence = jumpSequenceState.sequence
    return -1, jumpSequenceState.sequence
end)
hook.Add("UpdateAnimation", "IW4DynaBaseJump_UpdateAnimation", function(ply, velocity, maxSeqGroundSpeed)
    IW4DynaBaseJump._updateAnimationSeen = true
    IW4DynaBaseJump._lastUpdateRealm = REALM_NAME

    local jumpSequenceState = GetJumpSequenceState(ply, velocity)
    if not jumpSequenceState then
        ply._iw4DynabaseJumpSequenceName = nil
        return
    end

    if ply._iw4DynabaseJumpSequenceName ~= jumpSequenceState.sequenceName then
        if ply.AnimRestartMainSequence then
            ply:AnimRestartMainSequence()
        end
        ply._iw4DynabaseJumpSequenceName = jumpSequenceState.sequenceName
    end

    ply:SetPlaybackRate(1)
    IW4DynaBaseJump._lastPlaybackRate = 1
    IW4DynaBaseJump._lastMaxSeqGroundSpeed = maxSeqGroundSpeed
    IW4DynaBaseJump._lastSequenceDuration = ply.SequenceDuration and ply:SequenceDuration(jumpSequenceState.sequence) or 0

    if ply.InvalidateBoneCache then
        ply:InvalidateBoneCache()
    end

    return true
end)
concommand.Add("iw4_jump_anim_status", function(ply)
    if SERVER and IsValid(ply) and not ply:IsAdmin() then
        return
    end

    local target = IsValid(ply) and ply or (CLIENT and LocalPlayer and LocalPlayer() or player.GetAll()[1])
    if not IsValid(target) then
        print("[IW4-JumpAnim] realm=" .. REALM_NAME .. " no player to inspect")
        return
    end

    local sequenceState = GetJumpSequenceState(target)
    print("[IW4-JumpAnim] realm=" .. REALM_NAME
        .. " enabled=" .. tostring(IsEnabled())
        .. " calcSeen=" .. tostring(IW4DynaBaseJump._calcMainActivitySeen)
        .. " updateSeen=" .. tostring(IW4DynaBaseJump._updateAnimationSeen)
        .. " player=" .. tostring(target)
        .. " selected=" .. tostring(sequenceState and sequenceState.sequenceName)
        .. " selectedID=" .. tostring(sequenceState and sequenceState.sequence)
        .. " phase=" .. tostring(sequenceState and sequenceState.phase)
        .. " mode=" .. tostring(sequenceState and sequenceState.mode)
        .. " playback=" .. tostring(IW4DynaBaseJump._lastPlaybackRate)
        .. " seqDuration=" .. tostring(IW4DynaBaseJump._lastSequenceDuration))
end)
