if SERVER then
    AddCSLuaFile()
end

IW4Jump = IW4Jump or {}

local PLAYER = FindMetaTable("Player")
local CurTime   = CurTime
local FrameTime = FrameTime
local IsValid   = IsValid
local bit_band  = bit.band
local bit_bnot  = bit.bnot
local math_abs  = math.abs
local math_Clamp = math.Clamp
local math_min  = math.min
local math_max  = math.max

local cv_enabled, cv_ads_slow, cv_jump_pen

local function GetConVarBool(name, defaultValue)
    if IW4Config and IW4Config.IsServerEditableConVar and IW4Config.IsServerEditableConVar(name) and IW4Config.GetServerBool then
        return IW4Config.GetServerBool(name, defaultValue)
    end

    local conVar = GetConVar(name)
    if not conVar then return defaultValue and true or false end
    return conVar:GetBool()
end

local FULL_JUMP_POWER = 200
local MIN_JUMP_POWER = 80
local JUMP_POWER_DRAIN = 0.55
local JUMP_POWER_REGEN_RATE = 1.5
local JUMP_POWER_REGEN_DELAY = 0.3
local SUCCESSIVE_JUMP_DELAY = 0.15
local JUMP_PRESS_BUFFER = 0.25
local LAND_SLOWDOWN_DURATION = 0.35
local LAND_SPEED_SCALE = 0.55
local LAND_MIN_AIR_TIME = 0.12
local LAND_MIN_IMPACT_SPEED = 140

local FALL_MIN_HEIGHT = 128
local FALL_MAX_HEIGHT = 300
local MW2_GRAVITY = 800

local function EaseFrac(t)
    t = math_Clamp(t, 0, 1)
    return t * t * t * (t * (t * 6 - 15) + 10)
end

local jumpData = {}

local function GetJumpData(ply)
    local idx = ply:EntIndex()
    if not jumpData[idx] then
        jumpData[idx] = {
            jumpPower = 1,
            landTime = -1,
            wasInAir = false,
            wasOnGround = true,
            groundTime = 0,
            nextJumpAllowedAt = 0,
            inputJumpWasDown = false,
            scWasInAir = false,
            activeJumpPower = 1,
            jumpPressAt = -1,
        }
    end
    return jumpData[idx]
end

local function ShouldUsePredictedJumpState(ply)
    if SERVER then return true end
    local localPly = LocalPlayer()
    return IsValid(localPly) and ply == localPly
end

local function SyncJumpState(ply, data)
    if not SERVER or not IsValid(ply) then return end

    local jumpPower = math_Clamp(data and data.jumpPower or 1, 0, 1)
    local airborne = data and data.wasInAir and true or false
    local landTime = data and data.landTime or -1

    if math_abs(ply:GetNW2Float("IW4JumpPower", 1) - jumpPower) > 0.0005 then
        ply:SetNW2Float("IW4JumpPower", jumpPower)
    end

    if ply:GetNW2Bool("IW4JumpAirborne", false) ~= airborne then
        ply:SetNW2Bool("IW4JumpAirborne", airborne)
    end

    if math_abs(ply:GetNW2Float("IW4JumpLandTime", -1) - landTime) > 0.0005 then
        ply:SetNW2Float("IW4JumpLandTime", landTime)
    end
end

function IW4Jump.GetPower(ply)
    if not IsValid(ply) then return 0 end
    if ShouldUsePredictedJumpState(ply) then
        return math_Clamp(GetJumpData(ply).jumpPower or 0, 0, 1)
    end

    return math_Clamp(ply:GetNW2Float("IW4JumpPower", 1), 0, 1)
end

function IW4Jump.IsAirborne(ply)
    if not IsValid(ply) then return false end
    if ShouldUsePredictedJumpState(ply) then
        return GetJumpData(ply).wasInAir and true or false
    end

    return ply:GetNW2Bool("IW4JumpAirborne", false)
end

function IW4Jump.GetLandTime(ply)
    if not IsValid(ply) then return -1 end
    if ShouldUsePredictedJumpState(ply) then
        return GetJumpData(ply).landTime or -1
    end

    return ply:GetNW2Float("IW4JumpLandTime", -1)
end

function IW4Jump.GetLandingRecoveryDuration()
    return LAND_SLOWDOWN_DURATION
end

function IW4Jump.GetLandingFraction(ply)
    local landTime = IW4Jump.GetLandTime(ply)
    if landTime < 0 then return 0 end

    local elapsed = CurTime() - landTime
    return 1 - math_Clamp(elapsed / LAND_SLOWDOWN_DURATION, 0, 1)
end

function IW4Jump.IsLanding(ply)
    return IW4Jump.GetLandingFraction(ply) > 0
end

function PLAYER:IW4GetJumpPower()
    return IW4Jump.GetPower(self)
end

function PLAYER:IW4IsAirborne()
    return IW4Jump.IsAirborne(self)
end

hook.Add("PlayerDisconnected", "CoD_MW2_Jump_Cleanup", function(ply)
    jumpData[ply:EntIndex()] = nil
end)
hook.Add("PlayerSpawn", "CoD_MW2_Jump_Reset", function(ply)
    local data = GetJumpData(ply)
    data.jumpPower = 1
    data.landTime = -1
    data.wasInAir = false
    data.wasOnGround = true
    data.groundTime = CurTime()
    data.nextJumpAllowedAt = 0
    data.inputJumpWasDown = false
    data.scWasInAir = false
    data.activeJumpPower = 1
    data.jumpPressAt = -1
    SyncJumpState(ply, data)
end)
hook.Add("StartCommand", "CoD_MW2_JumpDelay", function(ply, cmd)
    if not IsValid(ply) or not ply:Alive() then return end

    local data = GetJumpData(ply)
    local jumpDown = cmd:KeyDown(IN_JUMP)
    local jumpPressed = jumpDown and not data.inputJumpWasDown

    if ply.IW4IsProne and ply:IW4IsProne() then
        data.inputJumpWasDown = jumpDown
        return
    end

    if IW4Mantle and IW4Mantle.IsMantling and IW4Mantle.IsMantling(ply) then
        data.wasInAir = false
        data.wasOnGround = true
        data.groundTime = CurTime()
        data.landTime = -1
        data.nextJumpAllowedAt = 0
        data.inputJumpWasDown = jumpDown
        SyncJumpState(ply, data)
        return
    end

    if not GetConVarBool("iw4_enabled", true) then
        data.inputJumpWasDown = jumpDown
        SyncJumpState(ply, data)
        return
    end
    if not GetConVarBool("iw4_jump_penalty", true) then
        data.jumpPower = 1
        data.nextJumpAllowedAt = 0
        data.inputJumpWasDown = jumpDown
        SyncJumpState(ply, data)
        return
    end

    local onGround = ply:OnGround()
    local ct = CurTime()
    if jumpPressed then
        data.jumpPressAt = ct
    end

    if onGround and data.scWasInAir and data.jumpPower < 0.999 then
        data.nextJumpAllowedAt = ct + SUCCESSIVE_JUMP_DELAY
    end
    if not onGround and not data.scWasInAir then
        data.jumpPressAt = -1
    end
    data.scWasInAir = not onGround

    if onGround and jumpDown then
        local pressBuffered = ct - (data.jumpPressAt or -1) <= JUMP_PRESS_BUFFER
        if not pressBuffered or ct < data.nextJumpAllowedAt then
            if jumpPressed and IW4Mantle and IW4Mantle.IsEnabled and IW4Mantle.BufferJumpIntent
                and IW4Mantle.IsEnabled()
                and (cmd:GetForwardMove() > 0 or cmd:KeyDown(IN_FORWARD)) then
                IW4Mantle.BufferJumpIntent(ply)
            end

            cmd:SetButtons(bit_band(cmd:GetButtons(), bit_bnot(IN_JUMP)))
            cmd:RemoveKey(IN_JUMP)
        end
    end

    data.inputJumpWasDown = jumpDown
end)
hook.Add("SetupMove", "CoD_MW2_JumpMove", function(ply, mv, cmd)
    if not IsValid(ply) or not ply:Alive() then return end
    local data = GetJumpData(ply)
    if IW4Mantle and IW4Mantle.IsMantling and IW4Mantle.IsMantling(ply) then
        data.wasInAir = false
        data.wasOnGround = true
        data.groundTime = CurTime()
        data.landTime = -1
        data.nextJumpAllowedAt = 0
        SyncJumpState(ply, data)
        return
    end

    local jumpPenaltyEnabled = GetConVarBool("iw4_jump_penalty", true)
    if not GetConVarBool("iw4_enabled", true) then
        data.wasInAir = not ply:OnGround()
        data.wasOnGround = ply:OnGround()
        SyncJumpState(ply, data)
        return
    end

    local onGround = ply:OnGround()
    local ct = CurTime()
    local dt = FrameTime()
    local firstPredict = IsFirstTimePredicted()
    if firstPredict and not onGround then
        if not data.wasInAir then
            data.airborneStartAt = ct
            data.fallSpeed = 0
        end

        local verticalSpeed = mv:GetVelocity().z
        if verticalSpeed < 0 then
            data.fallSpeed = -verticalSpeed
        end
    end

    if jumpPenaltyEnabled and firstPredict then
        if onGround and data.wasInAir then
            if ct - (data.airborneStartAt or ct) >= LAND_MIN_AIR_TIME
                and (data.fallSpeed or 0) >= LAND_MIN_IMPACT_SPEED then
                data.landTime = ct
            end

            if data.jumpPower < 0.999 then
                data.nextJumpAllowedAt = ct + SUCCESSIVE_JUMP_DELAY
            end
        end
    end

    if SERVER and onGround and data.wasInAir and GetConVarBool("iw4_enabled", true) then
        local height = (data.fallSpeed or 0) ^ 2 / (2 * MW2_GRAVITY)
        if height > FALL_MIN_HEIGHT and not (ply.IW4IsProne and ply:IW4IsProne()) then
            local damage = math.floor(math_min((height - FALL_MIN_HEIGHT) / (FALL_MAX_HEIGHT - FALL_MIN_HEIGHT), 1) * 100)
            if damage > 0 then
                local dmg = DamageInfo()
                dmg:SetDamage(damage)
                dmg:SetAttacker(game.GetWorld())
                dmg:SetInflictor(game.GetWorld())
                dmg:SetDamageType(DMG_FALL)
                ply:TakeDamageInfo(dmg)
            end
        end
    end

    if firstPredict then
        data.wasInAir = not onGround
    end

    if firstPredict then
        if onGround then
            if not data.wasOnGround then
                data.groundTime = ct
            end
            data.wasOnGround = true
        else
            data.wasOnGround = false
        end
    end

    if jumpPenaltyEnabled and onGround and dt > 0 and firstPredict then
        local groundElapsed = ct - data.groundTime
        if groundElapsed >= JUMP_POWER_REGEN_DELAY then
            data.jumpPower = math_min(1, data.jumpPower + JUMP_POWER_REGEN_RATE * dt)
        end
    end

    if jumpPenaltyEnabled and onGround and data.landTime >= 0 then
        local elapsed = ct - data.landTime
        if elapsed < LAND_SLOWDOWN_DURATION then
            local frac = elapsed / LAND_SLOWDOWN_DURATION
            local currentScale = LAND_SPEED_SCALE + (1 - LAND_SPEED_SCALE) * EaseFrac(frac)
            local vel = mv:GetVelocity()
            local speed2D = vel:Length2D()
            local maxSpeed = (ply:GetRunSpeed() or 400) * currentScale
            if speed2D > maxSpeed then
                local scale = maxSpeed / speed2D
                vel.x = vel.x * scale
                vel.y = vel.y * scale
                mv:SetVelocity(vel)
            end
        end
    end

    if jumpPenaltyEnabled and mv:KeyDown(IN_JUMP) and onGround then
        local vel = mv:GetVelocity()
        local speed2D = vel:Length2D()
        local walkSpeed = ply:GetWalkSpeed() or 200

        if speed2D > walkSpeed then
            local scale = walkSpeed / speed2D
            vel.x = vel.x * scale
            vel.y = vel.y * scale
            mv:SetVelocity(vel)
        end
    end

    if GetConVarBool("iw4_ads_slowdown", true) and onGround then
        local wep = ply:GetActiveWeapon()
        if IsValid(wep) and wep.IsTFAWeapon and wep.GetIronSights and wep:GetIronSights() then
            local vel = mv:GetVelocity()
            local speed2D = vel:Length2D()
            local adsScale = 0.4
            if wep.GetStatL then
                adsScale = wep:GetStatL("AimingDownSightsSpeedMultiplier", 0.4) or 0.4
            end
            if ply:GetNW2Bool("CoD_Stalker", false) then
                adsScale = math.min(1, adsScale * 1.175)
            end
            local adsMaxSpeed = (ply:GetWalkSpeed() or 200) * adsScale
            if speed2D > adsMaxSpeed then
                local scale = adsMaxSpeed / speed2D
                vel.x = vel.x * scale
                vel.y = vel.y * scale
                mv:SetVelocity(vel)
            end
        end
    end

    SyncJumpState(ply, data)
end)
if SERVER then
    hook.Add("GetFallDamage", "CoD_MW2_FallDamage", function(ply, speed)
        if not GetConVarBool("iw4_enabled", true) then return end
        return 0
    end)
end

hook.Add("FinishMove", "CoD_MW2_JumpPower", function(ply, mv)
    if not IsValid(ply) or not ply:Alive() then return end
    if IW4Mantle and IW4Mantle.IsMantling and IW4Mantle.IsMantling(ply) then return end

    local data = GetJumpData(ply)
    if not GetConVarBool("iw4_enabled", true) then return end
    if not GetConVarBool("iw4_jump_penalty", true) then return end

    if not ply:OnGround() and data.wasOnGround then
        local vel = mv:GetVelocity()
        if vel.z > 0 then
            local power
            if IsFirstTimePredicted() then
                power = data.jumpPower
                data.activeJumpPower = power

                data.jumpPower = data.jumpPower * JUMP_POWER_DRAIN

                data.groundTime = CurTime()
            else
                power = data.activeJumpPower or data.jumpPower
            end

            local scaledZ = FULL_JUMP_POWER * math_max(power, MIN_JUMP_POWER / FULL_JUMP_POWER)
            vel.z = scaledZ
            mv:SetVelocity(vel)
        end
    end

    SyncJumpState(ply, data)
end)
