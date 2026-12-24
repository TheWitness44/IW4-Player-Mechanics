local IW4 = IW4

local CurTime = CurTime
local bit_band = bit.band
local bit_bor = bit.bor
local bit_bnot = bit.bnot
local math_floor = math.floor
local util_PointContents = util.PointContents
local WATER_MASK = bit_bor(CONTENTS_WATER, CONTENTS_SLIME)
local waterProbePos = Vector()

IW4.PMF = {
    PRONE = 0x1,
    DUCKED = 0x2,
    MANTLE = 0x4,
    LADDER = 0x8,
    SIGHT_AIMING = 0x10,
    BACKWARDS_RUN = 0x20,
    WALKING = 0x40,
    HARDLANDING = 0x80,
    KNOCKBACK = 0x100,
    PRONE_MOVE_OVERRIDE = 0x200,
    LADDER_FALL = 0x1000,
    JUMPING = 0x2000,
    SPRINTING = 0x4000,
    NO_SPRINT = 0x20000,
    NO_JUMP = 0x40000,
    SPRINT_DELAY = 0x100000,
    SPRINT_BUTTON_UP = 0x200000,
    VIEW_LERP_DOWN = 0x400000,
    PRONE_CHANGE = 0x800000,
    MANTLE_HINT = 0x1000000
}

IW4.BUTTON = {
    ATTACK = 0x1,
    SPRINT = 0x2,
    MELEE = 0x4,
    RELOAD = 0x10,
    PRONE = 0x100,
    CROUCH = 0x200,
    UP = 0x400,
    ADS = 0x800,
    DOWN = 0x1000,
    FRAG = 0x4000,
    OFFHAND = 0x8000
}

IW4.IN_PRONE = IN_BULLRUSH
IW4.IN_SPRINT_KEY = IN_RUN

IW4.DVAR = {
    g_gravity = 800,
    g_speed = 190,
    jump_height = 39,
    bg_fallDamageMinHeight = 128,
    bg_fallDamageMaxHeight = 300,
    player_backSpeedScale = 0.7,
    player_strafeSpeedScale = 0.8,
    player_sprintSpeedScale = 1.5,
    player_sprintStrafeSpeedScale = 0.667,
    player_sprintTime = 4,
    player_sprintMinTime = 1,
    player_sprintRechargePause = 0,
    player_sprintForwardMinimum = 105,
    player_sprintCameraBob = 0.5,
    player_moveThreshhold = 10,
    player_footstepsThreshhold = 0,
    player_runThreshhold = 110,
    player_view_pitch_up = 85,
    player_view_pitch_down = 85,
    player_lastStandCrawlSpeedScale = 0.2,
    perk_sprintMultiplier = 2,
    perk_sprintRecoveryMultiplierActual = 0.6,
    perk_lightWeightViewBobScale = 0.75,
    perk_footstepVolumePlayer = 0.25,
    perk_footstepVolumeAlly = 0.25,
    perk_footstepVolumeEnemy = 4,
    bg_prone_yawcap = 85,
    bg_ladder_yawcap = 100,
    bg_viewBobMax = 8,
    bg_viewBobAmplitudeStanding = {0.007, 0.007},
    bg_viewBobAmplitudeStandingAds = {0.007, 0.007},
    bg_viewBobAmplitudeDucked = {0.0075, 0.0075},
    bg_viewBobAmplitudeDuckedAds = {0.0075, 0.0075},
    bg_viewBobAmplitudeProne = {0.02, 0.005},
    bg_viewBobAmplitudeSprinting = {0.02, 0.014},
    mantle_check_range = 20,
    mantle_check_radius = 0.1,
    mantle_check_angle = 60,
    mantle_view_yawcap = 60,
    mantle_max_vertical_end_velocity = 0,
    player_strafeAnimCosAngle = 0.5,
    player_turnAnims = true,
    player_move_factor_on_torso = 0,
    player_dmgtimer_timePerPoint = 100,
    player_dmgtimer_maxTime = 750,
    player_dmgtimer_flinchTime = 500,
    player_dmgtimer_stumbleTime = 500,
    player_lean_shift_left = 5,
    player_lean_shift_right = 9,
    player_lean_shift_crouch_left = 4,
    player_lean_shift_crouch_right = 15,
    player_lean_rotate_left = 0.8,
    player_lean_rotate_right = 0.4,
    player_lean_rotate_crouch_left = 0.8,
    player_lean_rotate_crouch_right = 0.3,
    bg_legYawTolerance = 20,
    bg_swingSpeed = 0.2
}

local DVAR = IW4.DVAR
local dvarSettings = {}

for _, setting in ipairs(IW4.Settings.SERVER) do
    if setting.dvar ~= nil then dvarSettings[#dvarSettings + 1] = setting end
end

function IW4.SyncDvars()
    for i = 1, #dvarSettings do
        local setting = dvarSettings[i]
        DVAR[setting.dvar] = setting.cvar:GetFloat()
    end
end

IW4.SyncDvars()
for i = 1, #dvarSettings do
    local setting = dvarSettings[i]
    cvars.AddChangeCallback(setting.name, function()
        DVAR[setting.dvar] = setting.cvar:GetFloat()
    end, "IW4_DvarSync")
end

IW4.VIEW_HEIGHT = {
    STAND = 60,
    CROUCH = 40,
    PRONE = 11,
    LAST_STAND = 22,
    DEAD = 8
}

IW4.HULL = {
    WIDTH = 15,
    STAND = 70,
    CROUCH = 50,
    PRONE = 30
}

local INT = {
    flags = 16,
    pmTime = 17,
    commandTime = 18,
    jumpTime = 19,
    sprintStart = 20,
    sprintEnd = 21,
    sprintMaxLen = 22,
    vhTarget = 23,
    vhLerpTime = 24,
    vhLerpTarget = 25,
    bobCycle = 26,
    buttons = 27,
    mantleTimer = 28,
    mantleTrans = 29,
    landTime = 30,
    stanceEvent = 31
}

local FLOAT = {
    vhCurrent = 16,
    jumpOriginZ = 17,
    proneDirection = 18,
    proneDirectionPitch = 19,
    proneTorsoPitch = 20,
    mantleYaw = 21,
    landChange = 22,
    movementDir = 23,
    legsAnim = 24,
    torsoAnim = 25,
    legsTimer = 26,
    torsoTimer = 27,
    damageTimer = 28,
    damageDuration = 29,
    flinchYawAnim = 30
}

local VECTOR = {
    ladderNormal = 16
}

local BOOL = {
    thirdPersonSwap = 16
}

IW4.STATE_INT = INT
IW4.STATE_FLOAT = FLOAT
IW4.STATE_VECTOR = VECTOR
IW4.STATE_BOOL = BOOL

function IW4.Now()
    return math_floor(CurTime() * 1000 + 0.5)
end

function IW4.HasFlag(flags, flag)
    return bit_band(flags, flag) ~= 0
end

function IW4.SetFlag(flags, flag, on)
    if on then
        return bit_bor(flags, flag)
    end
    return bit_band(flags, bit_bnot(flag))
end

local function PointInWater(x, y, z)
    waterProbePos:SetUnpacked(x, y, z)
    local contents = tonumber(util_PointContents(waterProbePos)) or 0
    return bit_band(contents, WATER_MASK) ~= 0
end

local function InDeepWater(ply, origin)
    if ply:WaterLevel() >= 2 then return true end
    local pos = origin or ply:GetPos()
    local mins, maxs = ply:GetHull()
    return PointInWater(pos.x, pos.y, pos.z + (mins.z + maxs.z) * 0.5)
end

function IW4.NeedsWaterSync(ply, origin)
    local wl = ply:WaterLevel()
    if wl >= 2 then return false end
    local pos = origin or ply:GetPos()
    local mins = ply:GetHull()
    local feetInWater = PointInWater(pos.x, pos.y, pos.z + mins.z + 1)
    return (wl == 0 and feetInWater) or (wl == 1 and not feetInWater)
end

function IW4.ShouldSimulate(ply, origin)
    if not IW4.Enabled() or not ply:Alive() or ply:InVehicle() then return false end
    if ply:GetObserverMode() ~= OBS_MODE_NONE or InDeepWater(ply, origin) then return false end
    local moveType = ply:GetMoveType()
    if moveType == MOVETYPE_WALK then return true end
    if moveType == MOVETYPE_LADDER then return bit_band(ply:GetDTInt(16), 0x8) ~= 0 end
    return moveType == MOVETYPE_NOCLIP and bit_band(ply:GetDTInt(16), 0x4) ~= 0
end

function IW4.NewState()
    return {
        flags = 0,
        pmTime = 0,
        commandTime = 0,
        jumpTime = 0,
        sprintStart = 0,
        sprintEnd = 0,
        sprintMaxLen = 0,
        vhTarget = IW4.VIEW_HEIGHT.STAND,
        vhLerpTime = 0,
        vhLerpTarget = 0,
        bobCycle = 0,
        buttons = 0,
        mantleTimer = 0,
        mantleTrans = 0,
        landTime = 0,
        stanceEvent = 0,
        vhCurrent = IW4.VIEW_HEIGHT.STAND,
        jumpOriginZ = 0,
        proneDirection = 0,
        proneDirectionPitch = 0,
        proneTorsoPitch = 0,
        mantleYaw = 0,
        landChange = 0,
        movementDir = 0,
        legsAnim = 0,
        torsoAnim = 0,
        legsTimer = 0,
        torsoTimer = 0,
        damageTimer = 0,
        damageDuration = 0,
        flinchYawAnim = 0,
        ladderNormal = Vector(),
        thirdPersonSwap = false
    }
end

local savedStates = setmetatable({}, {__mode = "k"})

function IW4.LoadCommandState(ply, ps)
    ps.flags = ply:GetDTInt(16)
    ps.pmTime = ply:GetDTInt(17)
    ps.sprintStart = ply:GetDTInt(20)
    ps.sprintEnd = ply:GetDTInt(21)
    ps.sprintMaxLen = ply:GetDTInt(22)
    ps.vhTarget = ply:GetDTInt(23)
    ps.buttons = ply:GetDTInt(27)
    ps.mantleTimer = ply:GetDTInt(28)
    ps.mantleTrans = ply:GetDTInt(29)
    ps.vhCurrent = ply:GetDTFloat(16)
    ps.proneDirection = ply:GetDTFloat(18)
    ps.proneTorsoPitch = ply:GetDTFloat(20)
    ps.mantleYaw = ply:GetDTFloat(21)
    ps.ladderNormal = ply:GetDTVector(16)
    ps.thirdPersonSwap = ply:GetDTBool(16)
    if ps.vhTarget == 0 then
        ps.vhTarget = IW4.VIEW_HEIGHT.STAND
        ps.vhCurrent = IW4.VIEW_HEIGHT.STAND
    end
    return ps
end

function IW4.LoadState(ply, ps)
    local prev = savedStates[ply]
    if prev == nil then
        prev = {}
        savedStates[ply] = prev
    end

    local v
    v = ply:GetDTInt(16) ps.flags = v prev.flags = v
    v = ply:GetDTInt(17) ps.pmTime = v prev.pmTime = v
    v = ply:GetDTInt(18) ps.commandTime = v prev.commandTime = v
    v = ply:GetDTInt(19) ps.jumpTime = v prev.jumpTime = v
    v = ply:GetDTInt(20) ps.sprintStart = v prev.sprintStart = v
    v = ply:GetDTInt(21) ps.sprintEnd = v prev.sprintEnd = v
    v = ply:GetDTInt(22) ps.sprintMaxLen = v prev.sprintMaxLen = v
    v = ply:GetDTInt(23) ps.vhTarget = v prev.vhTarget = v
    v = ply:GetDTInt(24) ps.vhLerpTime = v prev.vhLerpTime = v
    v = ply:GetDTInt(25) ps.vhLerpTarget = v prev.vhLerpTarget = v
    v = ply:GetDTInt(26) ps.bobCycle = v prev.bobCycle = v
    v = ply:GetDTInt(27) ps.buttons = v prev.buttons = v
    v = ply:GetDTInt(28) ps.mantleTimer = v prev.mantleTimer = v
    v = ply:GetDTInt(29) ps.mantleTrans = v prev.mantleTrans = v
    v = ply:GetDTInt(30) ps.landTime = v prev.landTime = v
    v = ply:GetDTInt(31) ps.stanceEvent = v prev.stanceEvent = v

    v = ply:GetDTFloat(16) ps.vhCurrent = v prev.vhCurrent = v
    v = ply:GetDTFloat(17) ps.jumpOriginZ = v prev.jumpOriginZ = v
    v = ply:GetDTFloat(18) ps.proneDirection = v prev.proneDirection = v
    v = ply:GetDTFloat(19) ps.proneDirectionPitch = v prev.proneDirectionPitch = v
    v = ply:GetDTFloat(20) ps.proneTorsoPitch = v prev.proneTorsoPitch = v
    v = ply:GetDTFloat(21) ps.mantleYaw = v prev.mantleYaw = v
    v = ply:GetDTFloat(22) ps.landChange = v prev.landChange = v
    v = ply:GetDTFloat(23) ps.movementDir = v prev.movementDir = v
    v = ply:GetDTFloat(24) ps.legsAnim = v prev.legsAnim = v
    v = ply:GetDTFloat(25) ps.torsoAnim = v prev.torsoAnim = v
    v = ply:GetDTFloat(26) ps.legsTimer = v prev.legsTimer = v
    v = ply:GetDTFloat(27) ps.torsoTimer = v prev.torsoTimer = v
    v = ply:GetDTFloat(28) ps.damageTimer = v prev.damageTimer = v
    v = ply:GetDTFloat(29) ps.damageDuration = v prev.damageDuration = v
    v = ply:GetDTFloat(30) ps.flinchYawAnim = v prev.flinchYawAnim = v

    local ln = ply:GetDTVector(16)
    ps.ladderNormal = ln
    prev.lnX, prev.lnY, prev.lnZ = ln.x, ln.y, ln.z

    v = ply:GetDTBool(16) ps.thirdPersonSwap = v prev.thirdPersonSwap = v

    if ps.vhTarget == 0 then
        ps.vhTarget = IW4.VIEW_HEIGHT.STAND
        ps.vhCurrent = IW4.VIEW_HEIGHT.STAND
    end
    return ps
end

function IW4.SaveState(ply, ps, force)
    local prev = savedStates[ply]
    if prev == nil then
        prev = {}
        savedStates[ply] = prev
        force = true
    end

    local v
    v = ps.flags if force or prev.flags ~= v then ply:SetDTInt(16, v) prev.flags = v end
    v = ps.pmTime if force or prev.pmTime ~= v then ply:SetDTInt(17, v) prev.pmTime = v end
    v = ps.commandTime if force or prev.commandTime ~= v then ply:SetDTInt(18, v) prev.commandTime = v end
    v = ps.jumpTime if force or prev.jumpTime ~= v then ply:SetDTInt(19, v) prev.jumpTime = v end
    v = ps.sprintStart if force or prev.sprintStart ~= v then ply:SetDTInt(20, v) prev.sprintStart = v end
    v = ps.sprintEnd if force or prev.sprintEnd ~= v then ply:SetDTInt(21, v) prev.sprintEnd = v end
    v = ps.sprintMaxLen if force or prev.sprintMaxLen ~= v then ply:SetDTInt(22, v) prev.sprintMaxLen = v end
    v = ps.vhTarget if force or prev.vhTarget ~= v then ply:SetDTInt(23, v) prev.vhTarget = v end
    v = ps.vhLerpTime if force or prev.vhLerpTime ~= v then ply:SetDTInt(24, v) prev.vhLerpTime = v end
    v = ps.vhLerpTarget if force or prev.vhLerpTarget ~= v then ply:SetDTInt(25, v) prev.vhLerpTarget = v end
    v = ps.bobCycle if force or prev.bobCycle ~= v then ply:SetDTInt(26, v) prev.bobCycle = v end
    v = ps.buttons if force or prev.buttons ~= v then ply:SetDTInt(27, v) prev.buttons = v end
    v = ps.mantleTimer if force or prev.mantleTimer ~= v then ply:SetDTInt(28, v) prev.mantleTimer = v end
    v = ps.mantleTrans if force or prev.mantleTrans ~= v then ply:SetDTInt(29, v) prev.mantleTrans = v end
    v = ps.landTime if force or prev.landTime ~= v then ply:SetDTInt(30, v) prev.landTime = v end
    v = ps.stanceEvent if force or prev.stanceEvent ~= v then ply:SetDTInt(31, v) prev.stanceEvent = v end

    v = ps.vhCurrent if force or prev.vhCurrent ~= v then ply:SetDTFloat(16, v) prev.vhCurrent = v end
    v = ps.jumpOriginZ if force or prev.jumpOriginZ ~= v then ply:SetDTFloat(17, v) prev.jumpOriginZ = v end
    v = ps.proneDirection if force or prev.proneDirection ~= v then ply:SetDTFloat(18, v) prev.proneDirection = v end
    v = ps.proneDirectionPitch if force or prev.proneDirectionPitch ~= v then ply:SetDTFloat(19, v) prev.proneDirectionPitch = v end
    v = ps.proneTorsoPitch if force or prev.proneTorsoPitch ~= v then ply:SetDTFloat(20, v) prev.proneTorsoPitch = v end
    v = ps.mantleYaw if force or prev.mantleYaw ~= v then ply:SetDTFloat(21, v) prev.mantleYaw = v end
    v = ps.landChange if force or prev.landChange ~= v then ply:SetDTFloat(22, v) prev.landChange = v end
    v = ps.movementDir if force or prev.movementDir ~= v then ply:SetDTFloat(23, v) prev.movementDir = v end
    v = ps.legsAnim if force or prev.legsAnim ~= v then ply:SetDTFloat(24, v) prev.legsAnim = v end
    v = ps.torsoAnim if force or prev.torsoAnim ~= v then ply:SetDTFloat(25, v) prev.torsoAnim = v end
    v = ps.legsTimer if force or prev.legsTimer ~= v then ply:SetDTFloat(26, v) prev.legsTimer = v end
    v = ps.torsoTimer if force or prev.torsoTimer ~= v then ply:SetDTFloat(27, v) prev.torsoTimer = v end
    v = ps.damageTimer if force or prev.damageTimer ~= v then ply:SetDTFloat(28, v) prev.damageTimer = v end
    v = ps.damageDuration if force or prev.damageDuration ~= v then ply:SetDTFloat(29, v) prev.damageDuration = v end
    v = ps.flinchYawAnim if force or prev.flinchYawAnim ~= v then ply:SetDTFloat(30, v) prev.flinchYawAnim = v end

    local ln = ps.ladderNormal
    if force or prev.lnX ~= ln.x or prev.lnY ~= ln.y or prev.lnZ ~= ln.z then
        ply:SetDTVector(16, ln)
        prev.lnX, prev.lnY, prev.lnZ = ln.x, ln.y, ln.z
    end

    v = ps.thirdPersonSwap if force or prev.thirdPersonSwap ~= v then ply:SetDTBool(16, v) prev.thirdPersonSwap = v end
end

function IW4.ResetState(ply)
    IW4.SaveState(ply, IW4.NewState(), true)
end

function IW4.GetFlags(ply)
    return ply:GetDTInt(INT.flags)
end

function IW4.GetViewHeightTarget(ply)
    local target = ply:GetDTInt(INT.vhTarget)
    return target ~= 0 and target or IW4.VIEW_HEIGHT.STAND
end
