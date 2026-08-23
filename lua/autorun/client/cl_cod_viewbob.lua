if SERVER then return end

local FrameTime   = FrameTime
local IsValid     = IsValid
local LocalPlayer = LocalPlayer
local Lerp        = Lerp
local math_sin    = math.sin
local math_abs    = math.abs
local math_exp    = math.exp
local math_Clamp  = math.Clamp
local TWO_PI      = 2 * math.pi

local CFG = {
    SPRINT_CYCLE = 1 / (2 * 0.320),
    WALK_CYCLE = 1 / (2 * 0.450),
    SPRINT_PITCH = 0.7,
    SPRINT_ROLL = 1.0,
    SPRINT_YAW = 0.23,
    WALK_PITCH = 0.23,
    WALK_ROLL = 0.23,
    WALK_YAW = 0.05,
    WALK_MIN_SPEED = 40,
    PRONE_CRAWL_PITCH = 0.07,
    PRONE_CRAWL_ROLL = 0.28,
    PRONE_CRAWL_CYCLE = 1 / (2 * 0.8),
    SMOOTH_RATE = 10,
    LAND_DIP_MAX = 7,
    LAND_DEFLECT_TIME = 0.15,
    LAND_RETURN_TIME = 0.3,
    LAND_VEL_MAX = 600,
    LAND_MIN_FALL_SPEED = 140,
    LAND_MIN_AIR_TIME = 0.12,
    STANCE_PITCH_CROUCH_IMPULSE = 0.25,
    STANCE_PITCH_PRONE_IMPULSE = 0.45,
    STANCE_PITCH_MAX = 0.8,
    STANCE_PITCH_RETURN_RATE = 20,
    PRONE_BOUNCE_PITCH_MAX = 1.5,
    PRONE_BOUNCE_DECAY = 8,
    PRONE_BOUNCE_FREQ = 12,
    PRONE_BOUNCE_CROUCH_SCALE = 0.75,
    PRONE_IDLE_PITCH = 0.12,
    PRONE_IDLE_ROLL = 0.07,
    PRONE_IDLE_FREQ = 0.9,
    STANCE_STAND = 0,
    STANCE_CROUCH = 1,
    STANCE_PRONE = 2,
    EYE_SMOOTH_RATE = 18,
    EYE_SNAP_TRIGGER = 1.5,
    EYE_SNAP_DELTA = 56,
}

local S = {
    bobPhase = 0,
    smoothPitch = 0,
    smoothRoll = 0,
    smoothYaw = 0,
    landIntensity = 0,
    landDipZ = 0,
    landTime = 999,
    lastAirborneZ = 0,
    airborneAt = 0,
    wasOnGround = true,
    lastStanceState = nil,
    stancePitch = 0,
    proneBounceTime = 999,
    proneBounceIntensity = 0,
    proneIdlePhase = 0,
    smoothEyeResidual = 0,
    smoothEyePrevTarget = nil,
    lastProneWindowAt = -1,
    wasEnteringProne = false,
    wasExitingProne = false,
}

local function GetConVarBool(name, defaultValue)
    local conVar = GetConVar(name)
    if not conVar then return defaultValue and true or false end
    return conVar:GetBool()
end

local function IsADSActive(ply)
    if not IsValid(ply) then return false end

    local wep = ply:GetActiveWeapon()
    if not IsValid(wep) then return false end

    if wep.GetIronSights and wep:GetIronSights() then return true end
    if wep.GetIronSightsRaw and wep:GetIronSightsRaw() then return true end
    if wep.GetInSights and wep:GetInSights() then return true end

    return false
end

hook.Add("CalcViewModelView", "CoD_MW2_StanceSmoothVM", function(wep, vm, oldPos, oldAng, pos, ang)
    local offset = S.smoothEyeResidual + S.landDipZ
    if offset ~= 0 and pos then
        pos.z = pos.z + offset
    end
end)
local function GetStanceState(ply, isProne)
    if isProne then return CFG.STANCE_PRONE end
    if ply:Crouching() then return CFG.STANCE_CROUCH end
    return CFG.STANCE_STAND
end

local function GetStancePitchImpulse(oldState, newState)
    if oldState == newState then return 0 end

    local descending = newState > oldState
    local delta = math_abs(newState - oldState)
    local magnitude

    if delta >= 2 then
        magnitude = CFG.STANCE_PITCH_CROUCH_IMPULSE + CFG.STANCE_PITCH_PRONE_IMPULSE
    elseif newState == CFG.STANCE_PRONE or oldState == CFG.STANCE_PRONE then
        magnitude = CFG.STANCE_PITCH_PRONE_IMPULSE
    else
        magnitude = CFG.STANCE_PITCH_CROUCH_IMPULSE
    end

    return descending and magnitude or -magnitude
end

hook.Add("Think", "CoD_MW2_LandingDetect", function()
    local ply = LocalPlayer()
    if not IsValid(ply) or not ply:Alive() then
        S.wasOnGround = true
        S.lastAirborneZ = 0
        S.lastStanceState = nil
        S.stancePitch = 0
        S.proneBounceTime = 999
        S.proneBounceIntensity = 0
        return
    end

    local isMantling = ply.IW4IsMantling and ply:IW4IsMantling() or false
    if isMantling then
        S.wasOnGround = true
        S.lastAirborneZ = 0
        S.landIntensity = 0
        S.landTime = 999
        S.landDipZ = 0
        return
    end

    local airborne = IW4Jump and IW4Jump.IsAirborne and IW4Jump.IsAirborne(ply) or not ply:OnGround()
    local onGround = not airborne

    if not onGround then
        if S.wasOnGround then
            S.airborneAt = CurTime()
        end
        S.lastAirborneZ = ply:GetVelocity().z
    end

    if onGround and not S.wasOnGround then
        if S.lastAirborneZ < -CFG.LAND_MIN_FALL_SPEED
            and CurTime() - S.airborneAt >= CFG.LAND_MIN_AIR_TIME
            and GetConVarBool("iw4_cl_landing_viewbob", true) then
            S.landIntensity = math_Clamp(-S.lastAirborneZ / CFG.LAND_VEL_MAX, 0.15, 1)
            S.landTime = 0
        end
        S.lastAirborneZ = 0
    end

    S.wasOnGround = onGround
end)
hook.Add("CalcView", "CoD_MW2_SprintBob", function(ply, pos, angles, fov)
    if not IsValid(ply) or not ply:Alive() then
        S.lastStanceState = nil
        S.stancePitch = 0
        S.proneBounceTime = 999
        S.proneBounceIntensity = 0
        S.smoothEyeResidual = 0
        S.smoothEyePrevTarget = nil
        S.wasEnteringProne = false
        S.wasExitingProne = false
        return
    end

    local dt = FrameTime()
    if dt <= 0 then
        return
    end

    if not GetConVarBool("iw4_enabled", true) then
        S.bobPhase = 0
        S.smoothPitch = 0
        S.smoothRoll = 0
        S.smoothYaw = 0
        S.landIntensity = 0
        S.landTime = 999
        S.landDipZ = 0
        S.lastStanceState = nil
        S.stancePitch = 0
        S.proneBounceTime = 999
        S.proneBounceIntensity = 0
        S.smoothEyeResidual = 0
        S.smoothEyePrevTarget = nil
        S.wasEnteringProne = false
        S.wasExitingProne = false
        return
    end

    local airborne = IW4Jump and IW4Jump.IsAirborne and IW4Jump.IsAirborne(ply) or not ply:OnGround()
    local onGround = not airborne
    local isProne = ply.IW4IsProne and ply:IW4IsProne()
    local isMantling = ply.IW4IsMantling and ply:IW4IsMantling() or false

    if isMantling then
        S.bobPhase = 0
        S.smoothPitch = 0
        S.smoothRoll = 0
        S.smoothYaw = 0
        S.landIntensity = 0
        S.landTime = 999
        S.landDipZ = 0
        S.lastStanceState = nil
        S.stancePitch = 0
        S.proneBounceTime = 999
        S.proneBounceIntensity = 0
        S.smoothEyeResidual = 0
        S.smoothEyePrevTarget = nil
        S.wasEnteringProne = false
        S.wasExitingProne = false
        return
    end

    local enteringProne = IW4Prone and IW4Prone.IsEnteringTransition
        and IW4Prone.IsEnteringTransition(ply) or false
    local exitingProne = IW4Prone and IW4Prone.IsExitingTransition
        and IW4Prone.IsExitingTransition(ply) or false

    if enteringProne and not S.wasEnteringProne then
        S.proneBounceIntensity = ply:Crouching() and CFG.PRONE_BOUNCE_CROUCH_SCALE or 1
        S.proneBounceTime = 0
        S.stancePitch = math_Clamp(S.stancePitch + CFG.STANCE_PITCH_PRONE_IMPULSE, -CFG.STANCE_PITCH_MAX, CFG.STANCE_PITCH_MAX)
    elseif exitingProne and not S.wasExitingProne then
        S.stancePitch = math_Clamp(S.stancePitch - CFG.STANCE_PITCH_PRONE_IMPULSE, -CFG.STANCE_PITCH_MAX, CFG.STANCE_PITCH_MAX)
    end
    S.wasEnteringProne = enteringProne
    S.wasExitingProne = exitingProne

    if GetConVarBool("iw4_cl_stance_smooth", true) and not ply:InVehicle() then
        local targetHeight = (ply.GetCurrentViewOffset and ply:GetCurrentViewOffset() or ply:GetViewOffset()).z

        if enteringProne or exitingProne then
            S.lastProneWindowAt = CurTime()
        end
        local inProneWindow = enteringProne or exitingProne
            or (CurTime() - S.lastProneWindowAt) < 0.15

        if S.smoothEyePrevTarget == nil or not onGround then
            S.smoothEyeResidual = 0
        else
            local delta = S.smoothEyePrevTarget - targetHeight
            local mag = math_abs(delta)
            if mag > CFG.EYE_SNAP_DELTA then
                S.smoothEyeResidual = 0
            elseif mag > CFG.EYE_SNAP_TRIGGER and not inProneWindow then
                S.smoothEyeResidual = S.smoothEyeResidual + delta
            end
        end

        if S.smoothEyeResidual ~= 0 then
            S.smoothEyeResidual = S.smoothEyeResidual * math_exp(-CFG.EYE_SMOOTH_RATE * dt)
            if math_abs(S.smoothEyeResidual) < 0.05 then
                S.smoothEyeResidual = 0
            end

            pos.z = pos.z + S.smoothEyeResidual
        end

        S.smoothEyePrevTarget = targetHeight
    else
        S.smoothEyeResidual = 0
        S.smoothEyePrevTarget = nil
    end

    local stanceState = GetStanceState(ply, isProne)
    if S.lastStanceState == nil then
        S.lastStanceState = stanceState
    elseif not onGround then
        S.lastStanceState = stanceState
    elseif stanceState ~= S.lastStanceState then
        if stanceState ~= CFG.STANCE_PRONE and S.lastStanceState ~= CFG.STANCE_PRONE then
            S.stancePitch = math_Clamp(
                S.stancePitch + GetStancePitchImpulse(S.lastStanceState, stanceState),
                -CFG.STANCE_PITCH_MAX,
                CFG.STANCE_PITCH_MAX
            )
        end

        S.lastStanceState = stanceState
    end

    local stanceLerp = 1 - math_exp(-CFG.STANCE_PITCH_RETURN_RATE * dt)
    S.stancePitch = Lerp(stanceLerp, S.stancePitch, 0)
    if math_abs(S.stancePitch) < 0.001 then S.stancePitch = 0 end

    if isProne then
        S.landTime = 999
        S.landIntensity = 0
    end

    S.landDipZ = 0
    if not isProne and S.landTime < (CFG.LAND_DEFLECT_TIME + CFG.LAND_RETURN_TIME) then
        S.landTime = S.landTime + dt
        local envelope
        if S.landTime < CFG.LAND_DEFLECT_TIME then
            local t = S.landTime / CFG.LAND_DEFLECT_TIME
            envelope = 1 - (1 - t) * (1 - t)
        else
            local ret = math_Clamp((S.landTime - CFG.LAND_DEFLECT_TIME) / CFG.LAND_RETURN_TIME, 0, 1)
            envelope = 1 - (ret * ret * (3 - 2 * ret))
        end
        S.landDipZ = -S.landIntensity * CFG.LAND_DIP_MAX * envelope
    end

    if S.landDipZ ~= 0 then
        pos.z = pos.z + S.landDipZ
    end

    local proneBouncePitch = 0
    if S.proneBounceTime < 1 then
        S.proneBounceTime = S.proneBounceTime + dt
        proneBouncePitch = S.proneBounceIntensity * CFG.PRONE_BOUNCE_PITCH_MAX * math_exp(-CFG.PRONE_BOUNCE_DECAY * S.proneBounceTime) * math_sin(S.proneBounceTime * CFG.PRONE_BOUNCE_FREQ)
    end

    local moveSpeed2D = ply:GetVelocity():Length2D()
    local proneIdlePitch, proneIdleRoll = 0, 0
    if isProne and moveSpeed2D <= 5 and not IsADSActive(ply) then
        S.proneIdlePhase = (S.proneIdlePhase + dt * CFG.PRONE_IDLE_FREQ) % TWO_PI
        proneIdlePitch = math_sin(S.proneIdlePhase) * CFG.PRONE_IDLE_PITCH
        proneIdleRoll  = math_sin(S.proneIdlePhase * 0.5) * CFG.PRONE_IDLE_ROLL
    end

    local targetPitch, targetRoll, targetYaw = 0, 0, 0
    local isADS = IsADSActive(ply)
    local isSprinting = not isProne and not isADS and ((IW4Sprint and IW4Sprint.IsActive and IW4Sprint.IsActive(ply)) or ply:IsSprinting())
    if GetConVarBool("iw4_cl_sprint_viewbob", true) and onGround then
        local cycle, ampPitch, ampRoll, ampYaw = 0, 0, 0, 0

        if isProne then
            if moveSpeed2D > 5 then
                cycle, ampPitch, ampRoll = CFG.PRONE_CRAWL_CYCLE, CFG.PRONE_CRAWL_PITCH, CFG.PRONE_CRAWL_ROLL
            end
        elseif isSprinting then
            cycle, ampPitch, ampRoll, ampYaw = CFG.SPRINT_CYCLE, CFG.SPRINT_PITCH, CFG.SPRINT_ROLL, CFG.SPRINT_YAW
        elseif moveSpeed2D > CFG.WALK_MIN_SPEED then
            local walkSpeed = (ply.GetWalkSpeed and ply:GetWalkSpeed()) or 200
            local frac = math_Clamp(moveSpeed2D / (walkSpeed > 1 and walkSpeed or 200), 0, 1)
            cycle, ampPitch, ampRoll, ampYaw = CFG.WALK_CYCLE, CFG.WALK_PITCH * frac, CFG.WALK_ROLL * frac, CFG.WALK_YAW * frac
        end

        if cycle > 0 then
            S.bobPhase = (S.bobPhase + dt * cycle * TWO_PI) % TWO_PI
            targetPitch = math_sin(S.bobPhase * 2) * ampPitch
            targetRoll  = math_sin(S.bobPhase) * ampRoll
            targetYaw   = math_sin(S.bobPhase) * ampYaw
        end
    end

    local lerpFrac = 1 - math_exp(-CFG.SMOOTH_RATE * dt)
    S.smoothPitch = Lerp(lerpFrac, S.smoothPitch, targetPitch)
    S.smoothRoll  = Lerp(lerpFrac, S.smoothRoll, targetRoll)
    S.smoothYaw   = Lerp(lerpFrac, S.smoothYaw, targetYaw)
    if math_abs(S.smoothPitch) < 0.001 then S.smoothPitch = 0 end
    if math_abs(S.smoothRoll) < 0.001 then S.smoothRoll = 0 end
    if math_abs(S.smoothYaw) < 0.001 then S.smoothYaw = 0 end

    local totalPitch = S.smoothPitch + S.stancePitch + proneBouncePitch + proneIdlePitch
    local totalRoll  = S.smoothRoll + proneIdleRoll
    local totalYaw   = S.smoothYaw

    if totalPitch == 0 and totalRoll == 0 and totalYaw == 0 then return end

    angles.p = angles.p + totalPitch
    angles.r = angles.r + totalRoll
    angles.y = angles.y + totalYaw
end)
