AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")
local MODEL_PATH = "models/player/iw4/iw4_animset.mdl"
local FALLBACK_SEQUENCE = "pb_prone_death_quickdeath"
local THINK_INTERVAL = 0
local RELEASE_DELAY = 0.15
local GROUND_CLEARANCE = 2
local GROUND_TRACE_UP = 24
local GROUND_TRACE_DOWN = 192
local MAX_GROUND_CORRECTION_PER_TICK = 16

local math_max = math.max
local math_min = math.min
local math_abs = math.abs
local math_Clamp = math.Clamp

local BASE_LERP_TIME = 1.0
local JOINT_LERP_TIME = 3.0
local SHADOW_MAX_SPEED = 4000
local SHADOW_MAX_SPEED_DAMP = 1500
local SHADOW_MAX_ANGULAR = 5000
local SHADOW_MAX_ANGULAR_DAMP = 1800

function ENT:Initialize()
    self:SetModel(MODEL_PATH)
    self:SetNoDraw(true)
    self:SetMaterial("null")
    self:DrawShadow(false)
    self:SetSolid(SOLID_NONE)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetPlaybackRate(1)
    self._iw4LastThink = CurTime()
    self._iw4Duration = 1.5
    self._iw4RemoveAt = CurTime() + self._iw4Duration + RELEASE_DELAY
    self._iw4BoneMap = {}

    self:NextThink(CurTime())
end

local function IsUsablePhysicsObject(physObj)
    return physObj and physObj.IsValid and physObj:IsValid()
end

local function PrepareRagdollForDriving(ragdoll)
    if not IsValid(ragdoll) then return end

    local physCount = ragdoll:GetPhysicsObjectCount()
    for i = 0, physCount - 1 do
        local physObj = ragdoll:GetPhysicsObjectNum(i)
        if IsUsablePhysicsObject(physObj) then
            physObj:EnableMotion(true)
            physObj:EnableGravity(true)
            physObj:SetVelocityInstantaneous(vector_origin)
            physObj:AddAngleVelocity(-physObj:GetAngleVelocity())
            physObj:Wake()
        end
    end
end

local function ReleaseRagdoll(ragdoll)
    if not IsValid(ragdoll) then return end

    local physCount = ragdoll:GetPhysicsObjectCount()
    for i = 0, physCount - 1 do
        local physObj = ragdoll:GetPhysicsObjectNum(i)
        if IsUsablePhysicsObject(physObj) then
            physObj:EnableMotion(true)
            physObj:EnableGravity(true)
            physObj:Wake()
        end
    end
end

function ENT:BuildBoneMap()
    self._iw4BoneMap = {}

    local ragdoll = self.Ragdoll
    if not IsValid(ragdoll) then return end

    local physCount = ragdoll:GetPhysicsObjectCount()
    for physBone = 0, physCount - 1 do
        local ragBone = ragdoll:TranslatePhysBoneToBone(physBone)
        local boneName = ragdoll:GetBoneName(ragBone)
        local animBone = boneName and self:LookupBone(boneName) or nil

        if animBone then
            self._iw4BoneMap[#self._iw4BoneMap + 1] = {
                physBone = physBone,
                animBone = animBone,
            }
        end
    end
end

local function GroundTraceFilter(driver, ragdoll, owner)
    return function(ent)
        if ent == driver or ent == ragdoll or ent == owner then
            return false
        end

        if IsValid(ent) and (ent:IsPlayer() or ent:IsNPC()) then
            return false
        end

        return true
    end
end

function ENT:GetLowestAnimatedBonePosition()
    local lowestPos

    for _, map in ipairs(self._iw4BoneMap or {}) do
        local pos = self:GetBonePosition(map.animBone)
        if pos and (not lowestPos or pos.z < lowestPos.z) then
            lowestPos = pos
        end
    end

    return lowestPos
end

function ENT:ApplyGroundAnchor()
    local ragdoll = self.Ragdoll
    local lowestPos = self:GetLowestAnimatedBonePosition()
    if not lowestPos then return end

    local trace = util.TraceLine({
        start = lowestPos + Vector(0, 0, GROUND_TRACE_UP),
        endpos = lowestPos - Vector(0, 0, GROUND_TRACE_DOWN),
        mask = MASK_SOLID_BRUSHONLY,
        filter = GroundTraceFilter(self, ragdoll, self.OwnerPlayer),
    })
    if not trace.Hit then return end

    local deltaZ = (trace.HitPos.z + GROUND_CLEARANCE) - lowestPos.z
    if math_abs(deltaZ) < 0.5 then return end

    local correction = math_Clamp(deltaZ, -MAX_GROUND_CORRECTION_PER_TICK, MAX_GROUND_CORRECTION_PER_TICK)
    self:SetPos(self:GetPos() + Vector(0, 0, correction))
end

local ROOT_MOTION_HULL_MINS = Vector(-12, -12, 2)
local ROOT_MOTION_HULL_MAXS = Vector(12, 12, 20)
local function RootMotionTraceFilter(driver)
    return function(ent)
        if ent == driver or ent == driver.Ragdoll or ent == driver.OwnerPlayer then
            return false
        end

        if not IsValid(ent) then return true end
        if ent:IsPlayer() or ent:IsNPC() then return false end
        if ent:IsRagdoll() then return false end

        return true
    end
end

function ENT:ApplyRootMotion(previousCycle, currentCycle)
    if not self.GetSequenceMovement or not self.SequenceIndex then return end
    if not previousCycle or not currentCycle or currentCycle <= previousCycle then return end

    local ok, movement, angle = self:GetSequenceMovement(self.SequenceIndex, previousCycle, currentCycle)
    if not ok then return end

    if movement and movement:LengthSqr() > 0.0001 then
        local currentPos = self:GetPos()
        local worldDelta = self:LocalToWorld(movement) - currentPos
        local sweep = util.TraceHull({
            start = currentPos,
            endpos = currentPos + worldDelta,
            mins = ROOT_MOTION_HULL_MINS,
            maxs = ROOT_MOTION_HULL_MAXS,
            filter = RootMotionTraceFilter(self),
            mask = MASK_PLAYERSOLID,
        })
        if not sweep.StartSolid then
            self:SetPos(sweep.HitPos)
        end
    end

    if angle and math_abs(angle.y or 0) > 0.001 then
        local currentAngles = self:GetAngles()
        currentAngles:RotateAroundAxis(currentAngles:Up(), angle.y)
        self:SetAngles(currentAngles)
    end
end

function ENT:Setup(ragdoll, sequenceName, owner)
    if not IsValid(ragdoll) then
        return false, "invalid ragdoll"
    end

    self.Ragdoll = ragdoll
    self.OwnerPlayer = owner
    self.SequenceName = sequenceName
    if IsValid(owner) then
        self:SetPos(owner:GetPos())
        self:SetAngles(owner._iw4DynaBaseDeathAngle or Angle(0, owner:EyeAngles().y, 0))
    else
        self:SetPos(ragdoll:GetPos())
        self:SetAngles(ragdoll:GetAngles())
    end

    local sequence = self:LookupSequence(sequenceName or "")
    local usedSequenceName = sequenceName
    if not sequence or sequence < 0 then
        sequence = self:LookupSequence(FALLBACK_SEQUENCE)
        usedSequenceName = FALLBACK_SEQUENCE
    end

    if not sequence or sequence < 0 then
        return false, "missing sequence " .. tostring(sequenceName)
    end

    self.SequenceIndex = sequence
    self.UsedSequenceName = usedSequenceName
    self:ResetSequence(sequence)
    self:SetCycle(0)
    self:SetPlaybackRate(1)
    self:BuildBoneMap()
    self._iw4PelvisBone = self:LookupBone("ValveBiped.Bip01_Pelvis")
        or (self._iw4BoneMap[1] and self._iw4BoneMap[1].animBone)
    self._iw4LastPelvisPos = nil
    self:ApplyGroundAnchor()
    self._iw4LastCycle = 0
    PrepareRagdollForDriving(ragdoll)
    local duration = self:SequenceDuration(sequence)
    if not duration or duration <= 0 then
        duration = 1.5
    end

    self._iw4StartedAt = CurTime()
    self._iw4Duration = duration
    self._iw4RemoveAt = CurTime() + duration + RELEASE_DELAY

    ragdoll.IW4DeathAnimationDriver = self
    ragdoll.IW4DeathAnimationSequence = usedSequenceName

    return true
end

function ENT:ApplyBodyCollisionClamp()
    local pelvisBone = self._iw4PelvisBone
    if not pelvisBone then return end

    if self.SetupBones then
        self:SetupBones()
    end

    local pelvisPos = self:GetBonePosition(pelvisBone)
    if not pelvisPos then return end

    local lastPos = self._iw4LastPelvisPos
    if not lastPos then
        self._iw4LastPelvisPos = pelvisPos
        return
    end

    if pelvisPos:DistToSqr(lastPos) < 0.01 then
        self._iw4LastPelvisPos = pelvisPos
        return
    end

    local sweep = util.TraceLine({
        start = lastPos,
        endpos = pelvisPos,
        filter = RootMotionTraceFilter(self),
        mask = MASK_PLAYERSOLID,
    })
    local allowedPos
    if sweep.StartSolid then
        allowedPos = lastPos
    elseif sweep.Hit then
        allowedPos = sweep.HitPos + sweep.HitNormal * 2
    else
        self._iw4LastPelvisPos = pelvisPos
        return
    end

    self:SetPos(self:GetPos() + (allowedPos - pelvisPos))
    self._iw4LastPelvisPos = allowedPos
end

function ENT:GetDeathDuration()
    return self._iw4Duration or 1.5
end

function ENT:Release()
    if self._iw4Released then return end
    self._iw4Released = true

    local ragdoll = self.Ragdoll
    if IsValid(ragdoll) and ragdoll.IW4DeathAnimationDriver == self then
        ragdoll.IW4DeathAnimationDriver = nil
    end

    ReleaseRagdoll(ragdoll)
end

function ENT:OnRemove()
    self:Release()
end

function ENT:DriveRagdoll(deltaTime)
    local ragdoll = self.Ragdoll
    if not IsValid(ragdoll) then return false end

    if self.SetupBones then
        self:SetupBones()
    end

    local shadowParams = self._iw4ShadowParams
    if not shadowParams then
        shadowParams = {
            secondstoarrive = 0.015,
            dampfactor = 1,
            teleportdistance = 0,
        }
        self._iw4ShadowParams = shadowParams
    end

    local elapsed = CurTime() - (self._iw4StartedAt or CurTime())
    local baseAuthority = 1 - math_Clamp(elapsed / BASE_LERP_TIME, 0, 1)
    local jointAuthority = 1 - math_Clamp(elapsed / JOINT_LERP_TIME, 0, 1)
    if jointAuthority <= 0 then return true end

    shadowParams.deltatime = math_max(deltaTime, 0.001)
    shadowParams.maxspeed = SHADOW_MAX_SPEED * baseAuthority
    shadowParams.maxspeeddamp = SHADOW_MAX_SPEED_DAMP * baseAuthority
    shadowParams.maxangular = SHADOW_MAX_ANGULAR * jointAuthority
    shadowParams.maxangulardamp = SHADOW_MAX_ANGULAR_DAMP * jointAuthority

    for _, map in ipairs(self._iw4BoneMap or {}) do
        local physObj = ragdoll:GetPhysicsObjectNum(map.physBone)
        if IsUsablePhysicsObject(physObj) then
            local idealPos, idealAng = self:GetBonePosition(map.animBone)
            if idealPos and idealAng then
                physObj:Wake()
                shadowParams.pos = idealPos
                shadowParams.angle = idealAng
                physObj:ComputeShadowControl(shadowParams)
            end
        end
    end

    return true
end

function ENT:Think()
    local currentTime = CurTime()
    local deltaTime = currentTime - (self._iw4LastThink or currentTime)
    self._iw4LastThink = currentTime

    if not IsValid(self.Ragdoll) then
        self:Remove()
        return false
    end

    if currentTime >= (self._iw4RemoveAt or 0) or self:GetCycle() >= 0.995 then
        self:Release()
        self:Remove()
        return false
    end

    local previousCycle = self._iw4LastCycle or self:GetCycle()
    if self.FrameAdvance then
        self:FrameAdvance()
    else
        local elapsed = currentTime - (self._iw4StartedAt or currentTime)
        self:SetCycle(math_min(math_max(elapsed / math_max(self._iw4Duration or 1.5, 0.001), 0), 1))
    end

    local currentCycle = self:GetCycle()
    self:ApplyRootMotion(previousCycle, currentCycle)
    self._iw4LastCycle = currentCycle
    self:ApplyGroundAnchor()
    self:ApplyBodyCollisionClamp()
    self:DriveRagdoll(math_min(deltaTime, 0.1))
    self:NextThink(currentTime + THINK_INTERVAL)
    return true
end
