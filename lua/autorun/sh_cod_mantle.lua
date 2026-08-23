if SERVER then
    AddCSLuaFile()
end

IW4Mantle = IW4Mantle or {}
IW4Mantle.VERSION = "2026-08-17-diagcam"

local PLAYER = FindMetaTable("Player")
local CurTime = CurTime
local IsValid = IsValid
local bit_band = bit.band
local bit_bnot = bit.bnot
local math_abs = math.abs
local math_Clamp = math.Clamp
local math_huge = math.huge
local math_max = math.max
local math_min = math.min
local math_random = math.random
local string_gsub = string.gsub
local vector_origin = vector_origin or Vector(0, 0, 0)
local engine_TickInterval = engine and engine.TickInterval

local cv_enabled
local cv_mantle_enabled
local cv_mantle_debug
local GetOverTraversal

local function GetConVarBool(name, defaultValue)
    if IW4Config and IW4Config.IsServerEditableConVar and IW4Config.IsServerEditableConVar(name) and IW4Config.GetServerBool then
        return IW4Config.GetServerBool(name, defaultValue)
    end

    local conVar = GetConVar(name)
    if not conVar then return defaultValue and true or false end
    return conVar:GetBool()
end

local MANTLE_BUCKET_HEIGHTS = {
    21,
    27,
    33,
    39,
    45,
    51,
    57,
}

local UP_MANTLE_DURATIONS = {
    [21] = 0.43, [27] = 0.53, [33] = 0.60, [39] = 0.70, [45] = 0.70, [51] = 0.90, [57] = 0.93,
}
local UP_MANTLE_DURATIONS_FAST = {
    [21] = 0.33, [27] = 0.30, [33] = 0.37, [39] = 0.37, [45] = 0.37, [51] = 0.47, [57] = 0.47,
}

local OVER_MANTLE_DURATIONS = {
    low = 0.57, mid = 0.50, high = 0.33,
}
local OVER_MANTLE_DURATIONS_FAST = {
    low = 0.23, mid = 0.23, high = 0.30,
}

local function GetUpMantleDuration(bucketHeight, fast)
    local t = fast and UP_MANTLE_DURATIONS_FAST or UP_MANTLE_DURATIONS
    return t[bucketHeight] or (fast and 0.45 or 0.90)
end

local function GetOverMantleDuration(tier, fast)
    local t = fast and OVER_MANTLE_DURATIONS_FAST or OVER_MANTLE_DURATIONS
    return t[tier] or (fast and 0.25 or 0.50)
end

local MANTLE_COOLDOWN = 0.18
local MANTLE_JUMP_BUFFER = 0.40
local MANTLE_AIRBORNE_ENTRY_WINDOW = 0.70
local MANTLE_MAX_UPWARD_SPEED = 280
local MANTLE_HEIGHT_TOLERANCE = 8
local MANTLE_SURFACE_NORMAL_Z = 0.65

local MANTLE_FRONT_WALL_MAX_NORMAL_Z = 0.5

local MANTLE_STEP_FORWARD_SAMPLES = { 8, 12, 16, 20, 24 }
local MANTLE_STEP_RISE_MIN = 4
local MANTLE_STEP_RISE_MAX = 20
local MANTLE_FAILSAFE_EXTRA = 0.35
local MW2_MANTLE_RANGE = 35
local MW2_MANTLE_DETECTION_HEIGHT = 30
local MW2_MANTLE_MIN_HEIGHT = 27
local MW2_MANTLE_MAX_HEIGHT = 98
local MW2_VAULT_DETECTION_HEIGHT = 25
local MW2_VAULT_TOP_OFFSET = 12
local MW2_VAULT_MIN_HEIGHT = 25
local MW2_VAULT_MAX_HEIGHT = 60
local MW2_VAULT_LANDING_FORWARD = 60
local MW2_MANTLE_ARC = 18
local MW2_VAULT_ARC = 20

local MW2_VAULT_TOP_CLEARANCE = 34

local MANTLE_SOUNDS = {
    "cod/mantle/gear_rattle4.wav",
    "cod/mantle/gear_rattle5.wav",
    "cod/mantle/gear_rattle6.wav",
}

local NET_MANTLE_BEGIN = "IW4Mantle_Begin"
local NET_MANTLE_END = "IW4Mantle_End"

if SERVER then
    util.AddNetworkString(NET_MANTLE_BEGIN)
    util.AddNetworkString(NET_MANTLE_END)
    for _, soundPath in ipairs(MANTLE_SOUNDS) do
        resource.AddFile("sound/" .. soundPath)
    end
end

local mantleData = {}

local function GetMantleData(ply)
    local entIndex = ply:EntIndex()
    if not mantleData[entIndex] then
        mantleData[entIndex] = {
            active = false,
            jumpWasDown = false,
            requestExpireAt = 0,
            requestPressedAt = 0,
            lastRejectReason = "",
            lastRejectAge = 0,
            lastGroundAt = 0,
            cooldownUntil = 0,
            startAt = 0,
            duration = 0,
            bucketHeight = 0,
            traversal = "none",
            over = false,
            fast = false,
            startPos = nil,
            targetPos = nil,
            arcHeight = 0,
            endVelocity = vector_origin,
            lastMoveOrigin = nil,
            serial = 0,
            lastFinishedSerial = 0,
            lastCancelAt = 0,
        }
    end

    return mantleData[entIndex]
end

local function GetCommandTime(cmd)
    if not cmd or not cmd.TickCount or not engine_TickInterval then return CurTime() end

    local tickCount = cmd:TickCount()
    if not tickCount or tickCount <= 0 then return CurTime() end

    return tickCount * engine_TickInterval()
end

local function NextMantleSerial(data)
    data.serial = ((data.serial or 0) % 65535) + 1
    return data.serial
end

local function WriteMantleNetworkState(data)
    net.WriteUInt(data.serial or 0, 16)
    net.WriteFloat(data.startAt or 0)
    net.WriteFloat(data.duration or 0)
    net.WriteUInt(math_Clamp(data.bucketHeight or 0, 0, 255), 8)
    net.WriteString(data.traversal or "none")
    net.WriteBool(data.over and true or false)
    net.WriteBool(data.fast and true or false)
    net.WriteVector(data.startPos or vector_origin)
    net.WriteVector(data.targetPos or vector_origin)
    net.WriteFloat(data.arcHeight or 0)
    net.WriteVector(data.endVelocity or vector_origin)
end

local function SendMantleBegin(ply, data)
    if not SERVER or not IsValid(ply) or not data then return end

    net.Start(NET_MANTLE_BEGIN)
    WriteMantleNetworkState(data)
    net.Send(ply)
end

local function SendMantleEnd(ply, data)
    if not SERVER or not IsValid(ply) or not data then return end

    net.Start(NET_MANTLE_END)
    net.WriteUInt(data.serial or 0, 16)
    net.Send(ply)
end

local function SendMantleCancel(ply, data)
    if not SERVER or not IsValid(ply) or not data or data.active then return end

    local currentTime = CurTime()
    if currentTime < (data.lastCancelAt or 0) + 0.10 then return end

    data.lastCancelAt = currentTime

    net.Start(NET_MANTLE_END)
    net.WriteUInt(0, 16)
    net.Send(ply)
end

local function ShouldUsePredictedMantleState(ply)
    if SERVER then return true end

    local localPly = LocalPlayer()
    return IsValid(localPly) and ply == localPly
end

local function SyncMantleState(ply, data)
    if not SERVER or not IsValid(ply) then return end

    local active = data and data.active and true or false
    local bucketHeight = data and data.bucketHeight or 0
    local over = data and data.over and true or false
    local fast = data and data.fast and true or false
    local startAt = active and data and data.startAt or 0
    local duration = active and data and data.duration or 0
    local serial = data and data.serial or 0

    if ply:GetNW2Bool("IW4Mantling", false) ~= active then
        ply:SetNW2Bool("IW4Mantling", active)
    end

    if ply:GetNW2Int("IW4MantleHeight", 0) ~= bucketHeight then
        ply:SetNW2Int("IW4MantleHeight", bucketHeight)
    end

    if ply:GetNW2Bool("IW4MantleOver", false) ~= over then
        ply:SetNW2Bool("IW4MantleOver", over)
    end

    if ply:GetNW2Bool("IW4MantleFast", false) ~= fast then
        ply:SetNW2Bool("IW4MantleFast", fast)
    end

    if math_abs(ply:GetNW2Float("IW4MantleStartAt", 0) - startAt) > 0.0005 then
        ply:SetNW2Float("IW4MantleStartAt", startAt)
    end

    if math_abs(ply:GetNW2Float("IW4MantleDuration", 0) - duration) > 0.0005 then
        ply:SetNW2Float("IW4MantleDuration", duration)
    end

    if ply:GetNW2Int("IW4MantleSerial", 0) ~= serial then
        ply:SetNW2Int("IW4MantleSerial", serial)
    end
end

local function IsMantleDebugEnabled()
    return GetConVarBool("iw4_mantle_debug", false)
end

local function SyncMantleDebugState(ply, data)
    if not SERVER or not IsValid(ply) then return end

    local reason = ""
    local age = 0
    if IsMantleDebugEnabled() and data then
        reason = data.lastRejectReason or ""
        age = data.lastRejectAge or 0
    end

    if ply:GetNW2String("IW4MantleReject", "") ~= reason then
        ply:SetNW2String("IW4MantleReject", reason)
    end

    if math_abs(ply:GetNW2Float("IW4MantleRejectAge", 0) - age) > 0.0005 then
        ply:SetNW2Float("IW4MantleRejectAge", age)
    end
end

local function ClearMantleRejectReason(ply, data)
    if (data.lastRejectReason or "") == "" and (data.lastRejectAge or 0) == 0 then
        return
    end

    data.lastRejectReason = ""
    data.lastRejectAge = 0
    if data.silent then return end
    SyncMantleDebugState(ply, data)
end

local function SetMantleRejectReason(ply, data, reason, currentTime)
    reason = reason or ""
    local age = 0
    if currentTime and (data.requestPressedAt or 0) > 0 then
        age = math_max(currentTime - data.requestPressedAt, 0)
    end

    if (data.lastRejectReason or "") == reason and math_abs((data.lastRejectAge or 0) - age) <= 0.0005 then
        return
    end

    data.lastRejectReason = reason
    data.lastRejectAge = age
    if data.silent then return end
    SyncMantleDebugState(ply, data)
    SendMantleCancel(ply, data)
end

local function ClearMantleRequest(data)
    data.requestExpireAt = 0
    data.requestPressedAt = 0
end

local function QueueMantleRequest(data, duration, currentTime)
    currentTime = currentTime or CurTime()
    local requestDuration = duration or MANTLE_JUMP_BUFFER

    data.requestPressedAt = currentTime
    data.requestExpireAt = math_max(data.requestExpireAt or 0, currentTime + requestDuration)
end

local function HasMantleRequest(data, currentTime)
    return (data.requestExpireAt or 0) >= currentTime
end

local function ResetMantleState(ply, data)
    data = data or GetMantleData(ply)
    local wasActive = data.active and true or false

    data.active = false
    data.startAt = 0
    data.duration = 0
    data.bucketHeight = 0
    data.traversal = "none"
    data.over = false
    data.fast = false
    ClearMantleRequest(data)
    data.startPos = nil
    data.targetPos = nil
    data.arcHeight = 0
    data.endVelocity = vector_origin
    data.lastMoveOrigin = nil
    data.lastCancelAt = 0
    SyncMantleState(ply, data)
    if wasActive then
        SendMantleEnd(ply, data)
    end
end

if CLIENT then
    net.Receive(NET_MANTLE_BEGIN, function()
        local serial = net.ReadUInt(16)
        local startAt = net.ReadFloat()
        local duration = net.ReadFloat()
        local bucketHeight = net.ReadUInt(8)
        local traversal = net.ReadString()
        local over = net.ReadBool()
        local fast = net.ReadBool()
        local startPos = net.ReadVector()
        local targetPos = net.ReadVector()
        local arcHeight = net.ReadFloat()
        local endVelocity = net.ReadVector()
        local ply = LocalPlayer()
        if not IsValid(ply) then return end

        local data = GetMantleData(ply)
        local currentTime = CurTime()
        if duration <= 0 or startAt + duration + MANTLE_FAILSAFE_EXTRA < currentTime then return end
        if serial ~= 0 and serial == (data.lastFinishedSerial or 0) then return end

        data.active = true
        data.startAt = startAt
        data.duration = duration
        data.bucketHeight = bucketHeight
        data.traversal = traversal
        data.over = over
        data.fast = fast
        data.startPos = startPos
        data.targetPos = targetPos
        data.arcHeight = arcHeight
        data.endVelocity = endVelocity
        data.lastMoveOrigin = startPos
        data.serial = serial
        if serial ~= 0 then
            data.lastFinishedSerial = 0
        end
        ClearMantleRequest(data)
        ClearMantleRejectReason(ply, data)
    end)
    net.Receive(NET_MANTLE_END, function()
        local serial = net.ReadUInt(16)
        local ply = LocalPlayer()
        if not IsValid(ply) then return end

        local data = GetMantleData(ply)
        if serial == 0 then
            if data.active then
                ResetMantleState(ply, data)
            end
            return
        end

        if (data.serial or 0) ~= 0 and serial ~= data.serial then
            return
        end

        data.lastFinishedSerial = serial
        ResetMantleState(ply, data)
        data.cooldownUntil = CurTime() + MANTLE_COOLDOWN
    end)
end

function IW4Mantle.IsEnabled()
    if not GetConVarBool("iw4_enabled", true) then return false end
    return GetConVarBool("iw4_mantle_enabled", true)
end

function IW4Mantle.BufferJumpIntent(ply, duration)
    if not IsValid(ply) then return end

    local data = GetMantleData(ply)
    QueueMantleRequest(data, duration)
    ClearMantleRejectReason(ply, data)
end

function IW4Mantle.IsMantling(ply)
    if not IsValid(ply) then return false end

    if ShouldUsePredictedMantleState(ply) then
        return GetMantleData(ply).active and true or false
    end

    return ply:GetNW2Bool("IW4Mantling", false)
end

function IW4Mantle.GetBucketHeight(ply)
    if not IsValid(ply) then return 0 end

    if ShouldUsePredictedMantleState(ply) then
        return GetMantleData(ply).bucketHeight or 0
    end

    return ply:GetNW2Int("IW4MantleHeight", 0)
end

function IW4Mantle.IsOverMantle(ply)
    if not IsValid(ply) then return false end

    if ShouldUsePredictedMantleState(ply) then
        return GetMantleData(ply).over and true or false
    end

    return ply:GetNW2Bool("IW4MantleOver", false)
end

function IW4Mantle.IsFastMantle(ply)
    if not IsValid(ply) then return false end

    if ShouldUsePredictedMantleState(ply) then
        return GetMantleData(ply).fast and true or false
    end

    return ply:GetNW2Bool("IW4MantleFast", false)
end

function IW4Mantle.GetTraversal(ply)
    if not IsValid(ply) then return "none" end

    if ShouldUsePredictedMantleState(ply) then
        return GetMantleData(ply).traversal or "none"
    end

    local bucketHeight = ply:GetNW2Int("IW4MantleHeight", 0)
    if bucketHeight <= 0 then
        return "none"
    end

    if not ply:GetNW2Bool("IW4MantleOver", false) then
        return "up"
    end

    return GetOverTraversal(bucketHeight)
end

function IW4Mantle.GetState(ply)
    if not IsValid(ply) then return nil end

    local data = ShouldUsePredictedMantleState(ply) and GetMantleData(ply) or nil

    return {
        active = IW4Mantle.IsMantling(ply),
        bucketHeight = IW4Mantle.GetBucketHeight(ply),
        traversal = IW4Mantle.GetTraversal(ply),
        over = IW4Mantle.IsOverMantle(ply),
        fast = IW4Mantle.IsFastMantle(ply),
        startAt = data and data.startAt or ply:GetNW2Float("IW4MantleStartAt", 0),
        duration = data and data.duration or ply:GetNW2Float("IW4MantleDuration", 0),
        serial = data and data.serial or ply:GetNW2Int("IW4MantleSerial", 0),
        rejectReason = IW4Mantle.GetLastRejectReason and IW4Mantle.GetLastRejectReason(ply) or "",
        rejectAge = IW4Mantle.GetLastRejectAge and IW4Mantle.GetLastRejectAge(ply) or 0,
    }
end

function IW4Mantle.GetLastRejectReason(ply)
    if not IsValid(ply) then return "" end

    if ShouldUsePredictedMantleState(ply) then
        return GetMantleData(ply).lastRejectReason or ""
    end

    return ply:GetNW2String("IW4MantleReject", "")
end

function IW4Mantle.GetLastRejectAge(ply)
    if not IsValid(ply) then return 0 end

    if ShouldUsePredictedMantleState(ply) then
        return GetMantleData(ply).lastRejectAge or 0
    end

    return ply:GetNW2Float("IW4MantleRejectAge", 0)
end

function PLAYER:IW4IsMantling()
    return IW4Mantle.IsMantling(self)
end

local function GetMantleForward(ply)
    local forward = ply:EyeAngles():Forward()
    forward.z = 0

    if forward:LengthSqr() <= 0.0001 then
        return Vector(1, 0, 0)
    end

    forward:Normalize()
    return forward
end

local function GetMantleHull(ply)
    local mins, maxs = ply:GetHull()
    if not mins or not maxs then
        return Vector(-16, -16, 0), Vector(16, 16, 72)
    end

    return Vector(math_max(mins.x, -12), math_max(mins.y, -12), mins.z), Vector(math_min(maxs.x, 12), math_min(maxs.y, 12), maxs.z)
end

local function PlayMantleSound(ply, solution)
    if not SERVER or not IsValid(ply) then return end
    if #MANTLE_SOUNDS == 0 then return end

    local soundPath = MANTLE_SOUNDS[math_random(#MANTLE_SOUNDS)]
    local pitch = (solution and solution.fast) and math_random(102, 108) or math_random(98, 104)
    local volume = (solution and solution.over) and 0.75 or 0.8
    ply:EmitSound(soundPath, 75, pitch, volume, CHAN_BODY)
end

local function ClearMantleInput(cmd)
    local blockedButtons = IN_FORWARD + IN_BACK + IN_MOVELEFT + IN_MOVERIGHT + IN_SPEED + IN_DUCK + IN_JUMP
        + IN_ATTACK + IN_ATTACK2 + IN_RELOAD + IN_GRENADE1 + IN_GRENADE2 + IN_ALT1 + IN_ALT2

    cmd:SetForwardMove(0)
    cmd:SetSideMove(0)
    cmd:SetUpMove(0)
    cmd:SetButtons(bit_band(cmd:GetButtons(), bit_bnot(blockedButtons)))
    cmd:RemoveKey(IN_FORWARD)
    cmd:RemoveKey(IN_BACK)
    cmd:RemoveKey(IN_MOVELEFT)
    cmd:RemoveKey(IN_MOVERIGHT)
    cmd:RemoveKey(IN_SPEED)
    cmd:RemoveKey(IN_DUCK)
    cmd:RemoveKey(IN_JUMP)
    cmd:RemoveKey(IN_ATTACK)
    cmd:RemoveKey(IN_ATTACK2)
    cmd:RemoveKey(IN_RELOAD)
    cmd:RemoveKey(IN_GRENADE1)
    cmd:RemoveKey(IN_GRENADE2)
    cmd:RemoveKey(IN_ALT1)
    cmd:RemoveKey(IN_ALT2)
end

local mantleTraceIgnore
local function MantleTraceFilterFunc(ent)
    if ent == mantleTraceIgnore then return false end
    if not IsValid(ent) then return true end
    if ent:IsPlayer() or ent:IsNPC() then return false end
    if ent.IsNextBot and ent:IsNextBot() then return false end
    if ent:IsRagdoll() then return false end

    if ent:IsWeapon() then return false end
    local collisionGroup = ent:GetCollisionGroup()
    if collisionGroup == COLLISION_GROUP_WEAPON
        or collisionGroup == COLLISION_GROUP_DEBRIS
        or collisionGroup == COLLISION_GROUP_DEBRIS_TRIGGER
        or collisionGroup == COLLISION_GROUP_INTERACTIVE_DEBRIS then
        return false
    end

    return true
end

local function MantleTraceFilter(ply)
    mantleTraceIgnore = ply
    return MantleTraceFilterFunc
end

local MANTLE_SWEEP_HULL_HEIGHT = 24
local MANTLE_PATH_LIP_CLEARANCE = 6

local function SweepMantleHull(ply, fromPos, toPos)
    local mins, maxs = GetMantleHull(ply)
    local sweep = util.TraceHull({
        start = fromPos,
        endpos = toPos,
        mins = mins,
        maxs = Vector(maxs.x, maxs.y, math_min(maxs.z, MANTLE_SWEEP_HULL_HEIGHT)),
        filter = MantleTraceFilter(ply),
        mask = MASK_PLAYERSOLID,
    })
    if sweep.StartSolid then
        return fromPos, true
    end

    return sweep.HitPos, sweep.Hit
end

local function CanOccupyHullAt(ply, origin, mins, maxs)
    local trace = util.TraceHull({
        start = origin,
        endpos = origin,
        mins = mins,
        maxs = maxs,
        filter = ply,
        mask = MASK_PLAYERSOLID,
    })
    return not trace.StartSolid and not trace.AllSolid
end

local function HasOpenSpaceAbove(ply, topPos, clearance)
    local trace = util.TraceHull({
        start = topPos + Vector(0, 0, 2),
        endpos = topPos + Vector(0, 0, 2 + clearance),
        mins = Vector(-10, -10, 0),
        maxs = Vector(10, 10, 0),
        filter = MantleTraceFilter(ply),
        mask = MASK_PLAYERSOLID,
    })
    return not trace.Hit and not trace.StartSolid and not trace.AllSolid
end

local function GetNearestMantleBucket(height)
    local bestHeight = nil
    local bestDelta = math_huge

    for _, bucketHeight in ipairs(MANTLE_BUCKET_HEIGHTS) do
        local delta = math_abs(height - bucketHeight)
        if delta < bestDelta then
            bestDelta = delta
            bestHeight = bucketHeight
        end
    end

    if not bestHeight or bestDelta > MANTLE_HEIGHT_TOLERANCE then
        return nil
    end

    return bestHeight
end

GetOverTraversal = function(height)
    if height <= 27 then
        return "over_low"
    end

    if height <= 45 then
        return "over_mid"
    end

    return "over_high"
end

local function IsInvalidMantleEntity(ent)
    if not IsValid(ent) then return false end

    local moveType = ent:GetMoveType()
    if moveType == MOVETYPE_FLY or moveType == MOVETYPE_FLYGRAVITY then
        return true
    end

    if ent:GetCollisionGroup() == COLLISION_GROUP_DEBRIS then
        return true
    end

    return ent.IsPlayerHolding and ent:IsPlayerHolding()
end

local function GetMantleBucketForHeight(height)
    return GetNearestMantleBucket(math_min(height, MANTLE_BUCKET_HEIGHTS[#MANTLE_BUCKET_HEIGHTS]))
        or MANTLE_BUCKET_HEIGHTS[#MANTLE_BUCKET_HEIGHTS]
end

local function FindMW2MantleSolution(ply, data, origin, forward, mins, maxs, velocity, fastMantle)
    local standMins, standMaxs = ply:GetHull()
    local targetHeight = standMaxs and standMaxs.z or maxs.z
    local shoulderOrigin = origin + Vector(0, 0, MW2_MANTLE_DETECTION_HEIGHT)
    local shoulderTrace = util.TraceHull({
        start = shoulderOrigin,
        endpos = shoulderOrigin + forward * MW2_MANTLE_RANGE,
        mins = Vector(-12, -12, 0),
        maxs = Vector(12, 12, 8),
        filter = MantleTraceFilter(ply),
        mask = MASK_PLAYERSOLID,
    })
    if not shoulderTrace.Hit or shoulderTrace.HitSky or shoulderTrace.StartSolid or shoulderTrace.AllSolid then
        SetMantleRejectReason(ply, data, "no_front_wall", CurTime())
        return nil
    end

    if shoulderTrace.HitNormal.z > MANTLE_FRONT_WALL_MAX_NORMAL_Z then
        SetMantleRejectReason(ply, data, "front_is_slope", CurTime())
        return nil
    end

    if IsInvalidMantleEntity(shoulderTrace.Entity) then
        SetMantleRejectReason(ply, data, "front_entity_invalid", CurTime())
        return nil
    end

    local wallDir = -shoulderTrace.HitNormal
    wallDir.z = 0
    if wallDir:LengthSqr() < 0.01 then wallDir = Vector(forward.x, forward.y, 0) end
    wallDir:Normalize()
    local topHitZ, targetOrigin
    for _, depth in ipairs({ 4, 10, 16, 22, 30 }) do
        local probe = shoulderTrace.HitPos + wallDir * depth
        local tt = util.TraceHull({
            start = probe + Vector(0, 0, 44),
            endpos = probe - Vector(0, 0, 44),
            mins = Vector(-6, -6, 0),
            maxs = Vector(6, 6, 2),
            filter = MantleTraceFilter(ply),
            mask = MASK_PLAYERSOLID,
        })
        if tt.Hit and not tt.StartSolid and not tt.AllSolid and tt.HitNormal.z >= MANTLE_SURFACE_NORMAL_Z then
            local hd = tt.HitPos.z - origin.z
            if hd >= MW2_MANTLE_MIN_HEIGHT and hd <= MW2_MANTLE_MAX_HEIGHT then
                local cand = tt.HitPos + Vector(0, 0, 2)
                if CanOccupyHullAt(ply, cand, Vector(-16, -16, 0), Vector(16, 16, targetHeight)) then
                    topHitZ = tt.HitPos.z
                    targetOrigin = cand
                    break
                end
            end
        end
    end

    if not targetOrigin then
        SetMantleRejectReason(ply, data, "no_top_surface", CurTime())
        return nil
    end

    local heightDiff = topHitZ - origin.z
    local bucketHeight = GetMantleBucketForHeight(heightDiff)
    return {
        startPos = origin,
        targetPos = targetOrigin,
        duration = GetUpMantleDuration(bucketHeight, fastMantle),
        bucketHeight = bucketHeight,
        traversal = "up",
        over = false,
        fast = fastMantle,
        arcHeight = MW2_MANTLE_ARC,
        endVelocity = forward * 10,
    }
end

local function FindMW2VaultSolution(ply, data, origin, forward, mins, maxs, velocity, fastMantle)
    local standMins, standMaxs = ply:GetHull()
    local targetHeight = standMaxs and standMaxs.z or maxs.z

    local groundTrace = util.TraceLine({
        start = origin + Vector(0, 0, 5),
        endpos = origin - Vector(0, 0, 30),
        filter = MantleTraceFilter(ply),
    })
    if not groundTrace.Hit then
        SetMantleRejectReason(ply, data, "ground_required", CurTime())
        return nil
    end

    local waistOrigin = origin + Vector(0, 0, MW2_VAULT_DETECTION_HEIGHT)
    local waistTrace = util.TraceHull({
        start = waistOrigin,
        endpos = waistOrigin + forward * MW2_MANTLE_RANGE,
        mins = Vector(-12, -12, 0),
        maxs = Vector(12, 12, 5),
        filter = MantleTraceFilter(ply),
        mask = MASK_PLAYERSOLID,
    })
    if not waistTrace.Hit or waistTrace.HitSky or waistTrace.StartSolid or waistTrace.AllSolid then
        SetMantleRejectReason(ply, data, "no_front_wall", CurTime())
        return nil
    end

    if waistTrace.HitNormal.z > MANTLE_FRONT_WALL_MAX_NORMAL_Z then
        SetMantleRejectReason(ply, data, "front_is_slope", CurTime())
        return nil
    end

    if IsInvalidMantleEntity(waistTrace.Entity) then
        SetMantleRejectReason(ply, data, "front_entity_invalid", CurTime())
        return nil
    end

    local headroomTrace = util.TraceHull({
        start = origin,
        endpos = origin + Vector(0, 0, targetHeight),
        mins = Vector(-16, -16, 0),
        maxs = Vector(16, 16, 15),
        filter = MantleTraceFilter(ply),
        mask = MASK_PLAYERSOLID,
    })
    if headroomTrace.Hit then
        SetMantleRejectReason(ply, data, "headroom_blocked", CurTime())
        return nil
    end

    local wallDir = -waistTrace.HitNormal
    local topTrace = util.TraceHull({
        start = waistTrace.HitPos + wallDir * MW2_VAULT_TOP_OFFSET + Vector(0, 0, 40),
        endpos = waistTrace.HitPos + wallDir * MW2_VAULT_TOP_OFFSET - Vector(0, 0, 40),
        mins = Vector(-8, -8, 0),
        maxs = Vector(8, 8, 2),
        filter = MantleTraceFilter(ply),
        mask = MASK_PLAYERSOLID,
    })
    if not topTrace.Hit or topTrace.StartSolid or topTrace.AllSolid then
        SetMantleRejectReason(ply, data, "no_top_surface", CurTime())
        return nil
    end

    if not HasOpenSpaceAbove(ply, topTrace.HitPos, MW2_VAULT_TOP_CLEARANCE) then
        SetMantleRejectReason(ply, data, "obstacle_too_tall", CurTime())
        return nil
    end

    local targetOrigin = topTrace.HitPos + forward * MW2_VAULT_LANDING_FORWARD + Vector(0, 0, 3)
    if not CanOccupyHullAt(ply, targetOrigin, Vector(-16, -16, 0), Vector(16, 16, targetHeight)) then
        SetMantleRejectReason(ply, data, "target_blocked", CurTime())
        return nil
    end

    local farGround = util.TraceLine({
        start = targetOrigin + Vector(0, 0, 4),
        endpos = targetOrigin - Vector(0, 0, MW2_VAULT_MAX_HEIGHT + 24),
        filter = MantleTraceFilter(ply),
        mask = MASK_PLAYERSOLID,
    })
    if not farGround.Hit or (topTrace.HitPos.z - farGround.HitPos.z) < 12 then
        SetMantleRejectReason(ply, data, "no_far_drop", CurTime())
        return nil
    end

    local heightDiff = topTrace.HitPos.z - origin.z
    if heightDiff < MW2_VAULT_MIN_HEIGHT or heightDiff > MW2_VAULT_MAX_HEIGHT then
        SetMantleRejectReason(ply, data, "height_invalid", CurTime())
        return nil
    end

    local bucketHeight = GetMantleBucketForHeight(heightDiff)
    local overTraversal = GetOverTraversal(bucketHeight)
    local overTier = string_gsub(overTraversal, "over_", "")
    return {
        startPos = origin,
        targetPos = targetOrigin,
        duration = GetOverMantleDuration(overTier, fastMantle),
        bucketHeight = bucketHeight,
        traversal = overTraversal,
        over = true,
        fast = fastMantle,
        arcHeight = MW2_VAULT_ARC,
        endVelocity = forward * 200,
    }
end

local function IsMantleStateBroken(data, currentTime)
    if not data.active then
        return false
    end

    if not data.startPos or not data.targetPos then
        return true
    end

    if (data.startAt or 0) <= 0 or (data.duration or 0) <= 0 then
        return true
    end

    return currentTime > ((data.startAt or 0) + (data.duration or 0) + MANTLE_FAILSAFE_EXTRA)
end

local function CanAttemptAirborneMantle(ply, data, currentTime, velocity)
    if ply:OnGround() then
        return true, nil
    end

    local airborneFor = currentTime - (data.lastGroundAt or 0)
    if airborneFor > MANTLE_AIRBORNE_ENTRY_WINDOW then
        return false, "airborne_too_long"
    end

    if velocity and velocity.z > MANTLE_MAX_UPWARD_SPEED then
        return false, "rising_too_fast"
    end

    return true, nil
end

local function CanAttemptMantleRequest(ply, data, currentTime, cmd, mv)
    local movingForward = cmd:GetForwardMove() > 0 or cmd:KeyDown(IN_FORWARD)
    if not HasMantleRequest(data, currentTime) then
        SetMantleRejectReason(ply, data, "request_expired", currentTime)
        return false
    end

    if not movingForward then
        SetMantleRejectReason(ply, data, "forward_required", currentTime)
        return false
    end

    if currentTime < (data.cooldownUntil or 0) then
        SetMantleRejectReason(ply, data, "cooldown", currentTime)
        return false
    end

    if ply:GetMoveType() ~= MOVETYPE_WALK or ply:InVehicle() or ply:WaterLevel() >= 2 or ply:GetMoveType() == MOVETYPE_LADDER then
        SetMantleRejectReason(ply, data, "movement_state", currentTime)
        return false
    end

    if ply:Crouching() or cmd:KeyDown(IN_DUCK) then
        SetMantleRejectReason(ply, data, "stand_required", currentTime)
        return false
    end

    if IW4Prone and IW4Prone.IsProne and IW4Prone.IsProne(ply) then
        SetMantleRejectReason(ply, data, "prone", currentTime)
        return false
    end

    if IW4Prone and (
        (IW4Prone.IsEnteringTransition and IW4Prone.IsEnteringTransition(ply))
        or (IW4Prone.IsExitingTransition and IW4Prone.IsExitingTransition(ply))
    ) then
        SetMantleRejectReason(ply, data, "prone_transition", currentTime)
        return false
    end

    local canAttemptAirborne, rejectReason = CanAttemptAirborneMantle(ply, data, currentTime, mv:GetVelocity())
    if not canAttemptAirborne then
        SetMantleRejectReason(ply, data, rejectReason, currentTime)
        return false
    end

    return true
end

local function HasWalkableStepAhead(ply, origin, forward, mins, maxs)
    local hx = math_min(math_max(maxs.x, 6), 10)
    local hy = math_min(math_max(maxs.y, 6), 10)
    for _, dist in ipairs(MANTLE_STEP_FORWARD_SAMPLES) do
        local probe = origin + forward * dist
        local tr = util.TraceHull({
            start = probe + Vector(0, 0, MANTLE_STEP_RISE_MAX + 6),
            endpos = probe + Vector(0, 0, 2),
            mins = Vector(-hx, -hy, 0),
            maxs = Vector(hx, hy, 0),
            filter = MantleTraceFilter(ply),
            mask = MASK_PLAYERSOLID,
        })
        if tr.Hit and not tr.StartSolid and not tr.AllSolid and tr.HitNormal.z >= MANTLE_SURFACE_NORMAL_Z then
            local rise = tr.HitPos.z - origin.z
            if rise >= MANTLE_STEP_RISE_MIN and rise <= MANTLE_STEP_RISE_MAX then
                return true
            end
        end
    end

    return false
end

local function FindMantleSolution(ply, data, origin, velocity)
    local forward = GetMantleForward(ply)
    origin = origin or ply:GetPos()
    local mins, maxs = GetMantleHull(ply)
    local walkSpeed = ply:GetWalkSpeed() or 200
    velocity = velocity or ply:GetVelocity()
    local speed2D = velocity:Length2D()
    local fastMantle = (IW4Sprint and IW4Sprint.IsActive and IW4Sprint.IsActive(ply) or false)
        or speed2D > walkSpeed * 1.1

    local groundTr = util.TraceLine({
        start = origin,
        endpos = origin - Vector(0, 0, MANTLE_STEP_RISE_MAX + 4),
        filter = MantleTraceFilter(ply),
        mask = MASK_PLAYERSOLID,
    })
    if groundTr.Hit and not groundTr.StartSolid
        and HasWalkableStepAhead(ply, origin, forward, mins, maxs) then
        SetMantleRejectReason(ply, data, "stairs_walkable", CurTime())
        return nil
    end

    if ply:OnGround() then
        local vaultSolution = FindMW2VaultSolution(ply, data, origin, forward, mins, maxs, velocity, fastMantle)
        if vaultSolution then
            return vaultSolution
        end
    end

    return FindMW2MantleSolution(ply, data, origin, forward, mins, maxs, velocity, fastMantle)
end

local availScratch = { silent = true }

function IW4Mantle.IsAvailable(ply)
    if not IsValid(ply) or not ply:Alive() then return false end
    if not IW4Mantle.IsEnabled() then return false end

    local data = GetMantleData(ply)
    if data.active then return false end

    local now = CurTime()
    if now < (data.cooldownUntil or 0) then return false end
    if ply:GetMoveType() ~= MOVETYPE_WALK then return false end
    if ply:Crouching() then return false end
    if not ply:OnGround() then return false end
    if IW4Prone and IW4Prone.IsProne and IW4Prone.IsProne(ply) then return false end

    if now < (data._availCheckUntil or 0) then
        return data._availResult and true or false
    end
    data._availCheckUntil = now + 0.08

    availScratch.silent = true
    availScratch.requestPressedAt = 0
    local solution = FindMantleSolution(ply, availScratch, ply:GetPos(), ply:GetVelocity())
    data._availResult = solution ~= nil
    return data._availResult
end

local function BeginMantle(ply, data, origin, velocity, startAt)
    local solution = FindMantleSolution(ply, data, origin, velocity)
    if not solution then
        return false
    end

    ClearMantleRejectReason(ply, data)
    data.active = true
    if SERVER then
        NextMantleSerial(data)
    end
    data.startAt = startAt or CurTime()
    data.duration = solution.duration
    data.bucketHeight = solution.bucketHeight
    data.traversal = solution.traversal
    data.over = solution.over
    data.fast = solution.fast
    data.startPos = solution.startPos
    data.targetPos = solution.targetPos
    data.arcHeight = solution.arcHeight or 0
    data.endVelocity = solution.endVelocity
    data.lastMoveOrigin = solution.startPos
    PlayMantleSound(ply, solution)
    SyncMantleState(ply, data)
    SendMantleBegin(ply, data)
    return true
end

local function SmoothStep(fraction)
    fraction = math_Clamp(fraction, 0, 1)
    return fraction * fraction * fraction * (fraction * (fraction * 6 - 15) + 10)
end

local MANTLE_RISE_END_FRACTION = 0.6
local MANTLE_TRAVERSE_START_FRACTION = 0.5

local MANTLE_CAMERA_ROLL = 1.6

local function GetMantleCameraOrigin(data, currentTime)
    local fraction = math_Clamp((currentTime - data.startAt) / math_max(data.duration, 0.001), 0, 1)
    local origin = LerpVector(fraction, data.startPos, data.targetPos)
    return origin + Vector(0, 0, math.sin(fraction * math.pi) * (data.arcHeight or 0)), fraction
end

local function GetMantleMoveOrigin(data, currentTime)
    local fraction = math_Clamp((currentTime - data.startAt) / math_max(data.duration, 0.001), 0, 1)
    local startPos = data.startPos
    local targetPos = data.targetPos
    local rise = SmoothStep(math_min(fraction / MANTLE_RISE_END_FRACTION, 1))
    local traverse = 0
    if fraction > MANTLE_TRAVERSE_START_FRACTION then
        traverse = SmoothStep((fraction - MANTLE_TRAVERSE_START_FRACTION) / (1 - MANTLE_TRAVERSE_START_FRACTION))
    end

    local peakZ = math_max(startPos.z, targetPos.z) + math_min(data.arcHeight or 0, MANTLE_PATH_LIP_CLEARANCE)
    local origin = Vector(
        startPos.x + (targetPos.x - startPos.x) * traverse,
        startPos.y + (targetPos.y - startPos.y) * traverse,
        startPos.z + (peakZ - startPos.z) * rise - (peakZ - targetPos.z) * traverse
    )
    return origin, fraction
end

hook.Add("PlayerDisconnected", "IW4Mantle_Cleanup", function(ply)
    mantleData[ply:EntIndex()] = nil
end)
hook.Add("PlayerSpawn", "IW4Mantle_Reset", function(ply)
    local data = GetMantleData(ply)
    data.jumpWasDown = false
    data.lastGroundAt = CurTime()
    data.cooldownUntil = 0
    ResetMantleState(ply, data)
end)
hook.Add("StartCommand", "IW4Mantle_StartCommand", function(ply, cmd)
    if not IsValid(ply) then return end

    local data = GetMantleData(ply)
    local jumpDown = cmd:KeyDown(IN_JUMP)
    local currentTime = GetCommandTime(cmd)
    if not ply:Alive() or not IW4Mantle.IsEnabled() then
        data.jumpWasDown = jumpDown
        data.cooldownUntil = 0
        ResetMantleState(ply, data)
        return
    end

    if data.active then
        if IsMantleStateBroken(data, currentTime) then
            ResetMantleState(ply, data)
            data.jumpWasDown = jumpDown
            return
        end

        ClearMantleInput(cmd)
        data.jumpWasDown = jumpDown
        return
    end

    if ply:OnGround() then
        data.lastGroundAt = currentTime
    end

    local jumpPressed = jumpDown and not data.jumpWasDown
    if jumpPressed then
        QueueMantleRequest(data, MANTLE_JUMP_BUFFER, currentTime)
        ClearMantleRejectReason(ply, data)
    elseif not HasMantleRequest(data, currentTime) and (data.requestExpireAt or 0) > 0 then
        SetMantleRejectReason(ply, data, "request_expired", currentTime)
        ClearMantleRequest(data)
    end

    data.jumpWasDown = jumpDown
end)
hook.Add("SetupMove", "IW4Mantle_SetupMove", function(ply, mv, cmd)
    if not IsValid(ply) then return end

    local data = GetMantleData(ply)
    local currentTime = GetCommandTime(cmd)
    if not data.active then
        if ply:OnGround() then
            data.lastGroundAt = currentTime
        else
            local airborneFor = currentTime - (data.lastGroundAt or 0)
            local movingForward = cmd:GetForwardMove() > 0 or cmd:KeyDown(IN_FORWARD)
            if airborneFor <= MANTLE_AIRBORNE_ENTRY_WINDOW and movingForward
                and not ply:Crouching() and not cmd:KeyDown(IN_DUCK)
                and currentTime >= (data.cooldownUntil or 0) then
                QueueMantleRequest(data, MANTLE_JUMP_BUFFER, currentTime)
            end
        end

        local mayBeginHere = SERVER or ply:OnGround()
        if mayBeginHere
            and HasMantleRequest(data, currentTime)
            and CanAttemptMantleRequest(ply, data, currentTime, cmd, mv)
            and BeginMantle(ply, data, mv:GetOrigin(), mv:GetVelocity(), currentTime) then
            ClearMantleRequest(data)
            ClearMantleInput(cmd)
        elseif not HasMantleRequest(data, currentTime) and (data.requestExpireAt or 0) > 0 then
            SetMantleRejectReason(ply, data, "request_expired", currentTime)
            ClearMantleRequest(data)
        end

        return
    end

    if IsMantleStateBroken(data, currentTime) then
        ResetMantleState(ply, data)
        return
    end

    ClearMantleInput(cmd)
    local mantleOrigin, fraction = GetMantleMoveOrigin(data, currentTime)
    local clampedOrigin = SweepMantleHull(ply, mv:GetOrigin(), mantleOrigin)
    mv:SetVelocity(vector_origin)
    mv:SetOrigin(clampedOrigin)
    data.lastMoveOrigin = clampedOrigin

    if fraction >= 1 then
        data.cooldownUntil = currentTime + MANTLE_COOLDOWN

        local finalOrigin, blocked = SweepMantleHull(ply, clampedOrigin, data.targetPos)
        mv:SetOrigin(finalOrigin)
        mv:SetVelocity(blocked and vector_origin or (data.endVelocity or vector_origin))
        hook.Run("IW4MantleFinished", ply, data.traversal, data.bucketHeight, data.over, data.fast)
        ResetMantleState(ply, data)
    end
end)
if CLIENT then
    hook.Add("CalcView", "IW4Mantle_CalcView", function(ply, pos, angles, fov)
        if not IsValid(ply) or not ply:Alive() then return end
        if not ShouldUsePredictedMantleState(ply) then return end

        local data = GetMantleData(ply)
        if not data.active or not data.startPos or not data.targetPos then
            return
        end

        local currentTime = CurTime()
        if IsMantleStateBroken(data, currentTime) then
            return
        end

        local camOrigin, fraction = GetMantleCameraOrigin(data, currentTime)
        local eyeOffset = ply:EyePos() - ply:GetPos()
        local actualEye = ply:GetPos() + eyeOffset
        local desiredEye = camOrigin + eyeOffset

        local camAngles = Angle(
            angles.p,
            angles.y,
            angles.r + math.sin(fraction * math.pi) * MANTLE_CAMERA_ROLL
        )
        local clampTr = util.TraceHull({
            start = actualEye,
            endpos = desiredEye,
            mins = Vector(-4, -4, -4),
            maxs = Vector(4, 4, 4),
            filter = MantleTraceFilter(ply),
            mask = MASK_PLAYERSOLID,
        })
        return {
            origin = clampTr.StartSolid and actualEye or clampTr.HitPos,
            angles = camAngles,
            fov = fov,
            drawviewer = ply:ShouldDrawLocalPlayer(),
        }
    end)
end
