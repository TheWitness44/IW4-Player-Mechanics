if SERVER then
    AddCSLuaFile()
    if not GetConVar("iw4_dynabase_mantle") then
        CreateConVar("iw4_dynabase_mantle", "1", { FCVAR_REPLICATED, FCVAR_NOTIFY },
            "Enable IW4 mantle/vault/climb animations through wOS DynaBase.")
    end
end

IW4DynaBaseMantle = IW4DynaBaseMantle or {}

local REALM_NAME = SERVER and "server" or "client"
local math_abs = math.abs
local math_huge = math.huge
local math_Clamp = math.Clamp
local string_match = string.match

local UP_BUCKETS = { 21, 27, 33, 39, 45, 51, 57 }
local PLAYBACK_RATE_MIN = 0.1
local PLAYBACK_RATE_MAX = 4
local MANTLE_POSE_PARAMETERS = { "move_x", "move_y", "move_yaw" }

local function IsEnabled()
    local main = GetConVar("iw4_enabled")
    local en = GetConVar("iw4_dynabase_mantle")
    return (not main or main:GetBool()) and (not en or en:GetBool())
end

local function NearestUpBucket(h)
    local best, bestDelta = UP_BUCKETS[1], math_huge
    for _, b in ipairs(UP_BUCKETS) do
        local d = math_abs(h - b)
        if d < bestDelta then
            bestDelta, best = d, b
        end
    end
    return best
end

local function MantleSequenceCandidates(state)
    if not state or not state.active then return nil end

    local fast = state.fast and "_fr" or ""
    local traversal = state.traversal or ""

    if traversal == "climb" or traversal == "climbup" then
        return { "pb_climbup" }
    end
    if traversal == "climbdown" then
        return { "pb_climbdown" }
    end

    if state.over then
        local tier = string_match(traversal, "over_(%a+)") or "mid"
        local base = "mp_mantle_over_" .. tier
        return fast ~= "" and { base .. fast, base } or { base }
    end

    local h = state.bucketHeight or 0
    if h <= 0 then return nil end
    local base = "mp_mantle_up_" .. NearestUpBucket(h)
    return fast ~= "" and { base .. fast, base } or { base }
end

local function GetMantleSequence(ply)
    if not IsEnabled() or not IsValid(ply) or not ply:Alive() then return nil end
    if not (IW4Mantle and IW4Mantle.GetState) then return nil end

    local state = IW4Mantle.GetState(ply)
    if not state or not state.active then return nil end

    local candidates = MantleSequenceCandidates(state)
    if not candidates then return nil end

    for _, name in ipairs(candidates) do
        local seq = ply:LookupSequence(name)
        if seq and seq >= 0 then
            return seq, name, state
        end
    end

    return nil
end

hook.Add("CalcMainActivity", "IW4DynaBaseMantle_CalcMainActivity", function(ply, velocity)
    local seq, name = GetMantleSequence(ply)
    if not seq then return end

    ply._iw4MantleSequence = seq
    ply._iw4MantleSequenceName = name
    IW4DynaBaseMantle._lastSelectedSequenceName = name
    return -1, seq
end)
hook.Add("UpdateAnimation", "IW4DynaBaseMantle_UpdateAnimation", function(ply, velocity, maxSeqGroundSpeed)
    local seq, name, state = GetMantleSequence(ply)
    if not seq then
        ply._iw4MantleAnimName = nil
        return
    end

    if ply._iw4MantleAnimName ~= name then
        if ply.AnimRestartMainSequence then
            ply:AnimRestartMainSequence()
        end
        ply._iw4MantleAnimName = name
    end

    for _, parameterName in ipairs(MANTLE_POSE_PARAMETERS) do
        if ply:LookupPoseParameter(parameterName) >= 0 then
            ply:SetPoseParameter(parameterName, 0)
        end
    end

    local rate = 1
    local seqDur = ply.SequenceDuration and ply:SequenceDuration(seq) or 0
    local dur = state and state.duration or 0
    if seqDur > 0 and dur > 0 then
        rate = math_Clamp(seqDur / dur, PLAYBACK_RATE_MIN, PLAYBACK_RATE_MAX)
    end
    ply:SetPlaybackRate(rate)
    IW4DynaBaseMantle._lastPlaybackRate = rate

    if ply.InvalidateBoneCache then
        ply:InvalidateBoneCache()
    end

    return true
end)
concommand.Add("iw4_mantle_anim_status", function(ply)
    if SERVER and IsValid(ply) and not ply:IsAdmin() then return end
    local target = IsValid(ply) and ply or (CLIENT and LocalPlayer() or player.GetAll()[1])
    if not IsValid(target) then return end
    local seq, name, state = GetMantleSequence(target)
    print("[IW4-MantleAnim] realm=" .. REALM_NAME
        .. " enabled=" .. tostring(IsEnabled())
        .. " mantling=" .. tostring(state and state.active)
        .. " seq=" .. tostring(name) .. "/" .. tostring(seq)
        .. " bucket=" .. tostring(state and state.bucketHeight)
        .. " over=" .. tostring(state and state.over)
        .. " fast=" .. tostring(state and state.fast)
        .. " traversal=" .. tostring(state and state.traversal)
        .. " playback=" .. tostring(IW4DynaBaseMantle._lastPlaybackRate))
end)
