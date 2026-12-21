local IW4 = IW4

local IsValid = IsValid
local LocalPlayer = LocalPlayer
local math_atan2 = math.atan2
local math_cos = math.cos
local math_deg = math.deg
local math_min = math.min
local math_rad = math.rad
local math_random = math.random
local math_sin = math.sin
local next = next
local pairs = pairs
local surface_DrawPoly = surface.DrawPoly
local surface_DrawTexturedRect = surface.DrawTexturedRect
local surface_SetDrawColor = surface.SetDrawColor
local surface_SetMaterial = surface.SetMaterial

local Weapons = IW4.Weapons
local Explosions = IW4.Explosions
local FLOAT = IW4.STATE_FLOAT

local VIRTUAL_WIDTH = 640
local VIRTUAL_HEIGHT = 480
local VIRTUAL_ASPECT = 1.333333373069763
local SCOPED_FRACTION = 0.009999999776482582

local DAMAGE_SLOTS = 12
local DAMAGE_WIDTH = 128
local DAMAGE_HEIGHT = 64
local DAMAGE_OFFSET = 128
local DAMAGE_TIME = 6000
local DAMAGE_JITTER = 20

local GRENADE_MAX = 32
local GRENADE_RANGE_FRAG = 250
local GRENADE_RANGE_PAD = 23
local GRENADE_RANGE_FLASH = 500
local GRENADE_MAX_HEIGHT = 104
local GRENADE_SPEED = 100
local FLASH_SPEED = 1
local FLASH_ENABLED = false
local GRENADE_ICON_SIZE = 25
local GRENADE_OFFSET = 50
local POINTER_WIDTH = 25
local POINTER_HEIGHT = 12
local POINTER_PIVOT_X = 12
local POINTER_PIVOT_Y = 27
local PULSE_FREQUENCY = 1.7
local PULSE_MAX = 1.85
local PULSE_MIN = 0.3
local TWO_PI_MS = 0.006283185444772243
local CEILING_TRACE = 1024
local NO_CEILING = 3.4028234663852886e38

local MATERIALS = {
    hit = Material("iw4/hud/hit_direction.png", "smooth"),
    grenade = Material("iw4/hud/hud_grenadeicon.png", "smooth"),
    throwback = Material("iw4/hud/hud_grenadethrowback.png", "smooth"),
    flash = Material("iw4/hud/hud_flashbangicon.png", "smooth"),
    pointer = Material("iw4/hud/hud_grenadepointer.png", "smooth")
}

local damageDirection = IW4.ClientSetting("iw4_cl_damage_direction")
local grenadeIndicator = IW4.ClientSetting("iw4_cl_grenade_indicator")

local scaleX, scaleY, centerX, centerY = 1, 1, 0, 0
local lastScrW, lastScrH = -1, -1

local function UpdatePlacement()
    local w, h = ScrW(), ScrH()
    if w == lastScrW and h == lastScrH then return end
    lastScrW, lastScrH = w, h
    scaleX = math_min(h * VIRTUAL_ASPECT, w) / VIRTUAL_WIDTH
    scaleY = h / VIRTUAL_HEIGHT
    centerX, centerY = w * 0.5, h * 0.5
end

local function AngleNormalize360(angle)
    return angle % 360
end

local function VecToYaw(x, y)
    if x == 0 and y == 0 then return 0 end
    local yaw = math_deg(math_atan2(y, x))
    if yaw < 0 then yaw = yaw + 360 end
    return yaw
end

local quad = {{x = 0, y = 0, u = 0, v = 0}, {x = 0, y = 0, u = 1, v = 0}, {x = 0, y = 0, u = 1, v = 1},
    {x = 0, y = 0, u = 0, v = 1}}

local function DrawRotatedQuad(cx, cy, points, degrees)
    local radians = math_rad(degrees)
    local c, s = math_cos(radians), math_sin(radians)
    local vx, vy = cx / scaleX, cy / scaleY
    for i = 1, 4 do
        local px, py = points[i * 2 - 1] / scaleX, points[i * 2] / scaleY
        local vertex = quad[i]
        vertex.x = (px * c + vx - py * s) * scaleX
        vertex.y = (px * s + vy + py * c) * scaleY
    end
    surface_DrawPoly(quad)
end

local function Scoped(wep)
    return Weapons.HasScopeOverlay(wep) and Weapons.AimFraction(wep) > SCOPED_FRACTION
end

local function Hidden(ply)
    if not IsValid(ply) or not ply:Alive() or ply:InVehicle() or ply:GetObserverMode() ~= OBS_MODE_NONE then return true end
    return gui.IsGameUIVisible() or Scoped(ply:GetActiveWeapon())
end

local hits = {}
for i = 1, DAMAGE_SLOTS do hits[i] = {start = 0, duration = 0, yaw = 0} end

local function ClearHits()
    for i = 1, DAMAGE_SLOTS do
        local hit = hits[i]
        hit.start, hit.duration, hit.yaw = 0, 0, 0
    end
end

net.Receive("IW4_DamageDirection", function()
    local yawByte = net.ReadUInt(8)
    local slot = hits[1]
    for i = 2, DAMAGE_SLOTS do
        if hits[i].start < slot.start then slot = hits[i] end
    end
    slot.start = IW4.Now()
    slot.duration = DAMAGE_TIME
    slot.yaw = AngleNormalize360(yawByte / 255 * 360 + (math_random() - 0.5) * DAMAGE_JITTER)
end)

local damagePoints = {0, 0, 0, 0, 0, 0, 0, 0}

local function DrawDamageDirection(ply, now)
    local halfWidth = DAMAGE_WIDTH * scaleX * 0.5
    local inner = DAMAGE_OFFSET * scaleY
    local outer = DAMAGE_HEIGHT * scaleY + inner
    damagePoints[1], damagePoints[2] = halfWidth, outer
    damagePoints[3], damagePoints[4] = -halfWidth, outer
    damagePoints[5], damagePoints[6] = -halfWidth, inner
    damagePoints[7], damagePoints[8] = halfWidth, inner
    local viewYaw = AngleNormalize360(ply:EyeAngles().y)
    surface_SetMaterial(MATERIALS.hit)
    for i = 1, DAMAGE_SLOTS do
        local hit = hits[i]
        local elapsed = now - hit.start
        if elapsed > 0 and elapsed < hit.duration then
            surface_SetDrawColor(255, 255, 255, math_min(2 - elapsed * 2 / hit.duration, 1) * 255)
            DrawRotatedQuad(centerX, centerY, damagePoints, viewYaw - hit.yaw)
        end
    end
end

local grenades = {}
local motion = {}

local function Track(ent)
    local info = Explosions.Info(ent)
    if info ~= nil and info.indicator ~= nil then grenades[ent] = info end
end

hook.Add("OnEntityCreated", "IW4_GrenadeIndicator", function(ent)
    if not IsValid(ent) or ent:EntIndex() <= 0 or ent:IsPlayer() or ent:IsWeapon() or ent:IsNPC() or ent:IsRagdoll() then return end
    local info = Explosions.Info(ent)
    if info ~= nil then
        if info.indicator ~= nil then grenades[ent] = info end
        return
    end
    timer.Simple(0, function()
        if IsValid(ent) then Track(ent) end
    end)
end)

hook.Add("EntityRemoved", "IW4_GrenadeIndicator", function(ent)
    grenades[ent] = nil
    motion[ent] = nil
end)

for _, ent in ents.Iterator() do Track(ent) end

local function SpeedSquared(ent, pos, now)
    local last = motion[ent]
    if last == nil then
        motion[ent] = {px = pos.x, py = pos.y, pz = pos.z, time = now, speed = math.huge}
        return math.huge
    end
    local dt = (now - last.time) * 0.001
    if dt > 0 then
        local dx, dy, dz = pos.x - last.px, pos.y - last.py, pos.z - last.pz
        last.speed = (dx * dx + dy * dy + dz * dz) / (dt * dt)
        last.px, last.py, last.pz, last.time = pos.x, pos.y, pos.z, now
    end
    return last.speed
end

local ceilingResult = {}
local ceilingEnd = Vector()
local ceilingTrace = {mask = CONTENTS_SOLID, endpos = ceilingEnd, output = ceilingResult}
local ceilingFrame, ceilingHeight = -1, NO_CEILING

local function HeightToCeiling(ply)
    local frame = FrameNumber()
    if ceilingFrame == frame then return ceilingHeight end
    ceilingFrame = frame
    local origin = ply:GetPos()
    ceilingTrace.start = origin
    ceilingEnd:SetUnpacked(origin.x, origin.y, origin.z + CEILING_TRACE)
    ceilingTrace.filter = ply
    util.TraceLine(ceilingTrace)
    ceilingHeight = ceilingResult.Hit and ceilingResult.Fraction * CEILING_TRACE or NO_CEILING
    return ceilingHeight
end

local function InRange(ply, info, dx, dy, dz)
    local range
    if info.indicator == "flash" then
        range = GRENADE_RANGE_FLASH
    else
        range = GRENADE_RANGE_FRAG == 0 and 0 or math.max(GRENADE_RANGE_FRAG, info.radius or 0) + GRENADE_RANGE_PAD
    end
    if dx * dx + dy * dy + dz * dz > range * range then return false end
    if dz >= 0 then
        if info.sticky then return true end
        local limit = math_min(GRENADE_MAX_HEIGHT + ply:GetDTFloat(FLOAT.vhCurrent), HeightToCeiling(ply))
        return dz <= limit
    end
    return dz >= -GRENADE_MAX_HEIGHT
end

local function GrenadeMaterial(ply, ent, info)
    if info.indicator == "flash" then return FLASH_ENABLED and MATERIALS.flash or nil end
    if ent.IW4CanThrowBack ~= nil and ent:IW4CanThrowBack(ply) then return MATERIALS.throwback end
    return MATERIALS.grenade
end

local pointerPoints = {0, 0, 0, 0, 0, 0, 0, 0}

local function DrawGrenade(material, dx, dy, viewYaw, alpha)
    local rel = AngleNormalize360(VecToYaw(dx, dy) - viewYaw)
    local radians = math_rad(rel)
    local s, c = math_sin(radians), math_cos(radians)
    local pivotX = centerX - s * GRENADE_OFFSET * scaleX
    local pivotY = centerY - c * GRENADE_OFFSET * scaleY
    surface_SetDrawColor(255, 255, 255, alpha * 255)

    surface_SetMaterial(MATERIALS.pointer)
    pointerPoints[1], pointerPoints[2] = -POINTER_PIVOT_X * scaleX, -POINTER_PIVOT_Y * scaleY
    pointerPoints[3], pointerPoints[4] = (POINTER_WIDTH - POINTER_PIVOT_X) * scaleX, -POINTER_PIVOT_Y * scaleY
    pointerPoints[5], pointerPoints[6] = (POINTER_WIDTH - POINTER_PIVOT_X) * scaleX, (POINTER_HEIGHT - POINTER_PIVOT_Y) * scaleY
    pointerPoints[7], pointerPoints[8] = -POINTER_PIVOT_X * scaleX, (POINTER_HEIGHT - POINTER_PIVOT_Y) * scaleY
    DrawRotatedQuad(pivotX, pivotY, pointerPoints, -rel)

    surface_SetMaterial(material)
    local half = GRENADE_ICON_SIZE * 0.5
    surface_DrawTexturedRect(centerX - (half + s * GRENADE_OFFSET) * scaleX, centerY - (half + c * GRENADE_OFFSET) * scaleY,
        GRENADE_ICON_SIZE * scaleX, GRENADE_ICON_SIZE * scaleY)
end

local function PulseAlpha(now)
    local half = (PULSE_MAX - PULSE_MIN) * 0.5
    local alpha = math_sin(now * TWO_PI_MS * PULSE_FREQUENCY) * half + half + PULSE_MIN
    if alpha < 0 then return 0 end
    if alpha > 1 then return 1 end
    return alpha
end

local function DrawGrenades(ply, now)
    if next(grenades) == nil then return end
    local origin = ply:GetPos()
    local ox, oy, oz = origin.x, origin.y, origin.z
    local viewYaw = ply:EyeAngles().y
    local alpha = PulseAlpha(now)
    local count = 0
    for ent, info in pairs(grenades) do
        if not IsValid(ent) then
            grenades[ent] = nil
        elseif not ent:IsDormant() then
            local pos = ent:GetPos()
            local speedSquared = SpeedSquared(ent, pos, now)
            local limit = info.indicator == "flash" and FLASH_SPEED or GRENADE_SPEED
            local dx, dy, dz = pos.x - ox, pos.y - oy, pos.z - oz
            local material = GrenadeMaterial(ply, ent, info)
            if material ~= nil and speedSquared <= limit * limit and InRange(ply, info, dx, dy, dz) then
                DrawGrenade(material, dx, dy, viewYaw, alpha)
                count = count + 1
                if count >= GRENADE_MAX then return end
            end
        end
    end
end

local wasAlive = false

hook.Add("HUDPaint", "IW4_Indicators", function()
    local ply = LocalPlayer()
    if not IsValid(ply) then return end
    local alive = ply:Alive()
    if alive and not wasAlive then ClearHits() end
    wasAlive = alive
    if not IW4.Enabled() or Hidden(ply) then return end
    UpdatePlacement()
    local now = IW4.Now()
    if damageDirection:GetBool() and IW4.Shellshock.FlashedTime(ply, now) == 0 then DrawDamageDirection(ply, now) end
    if grenadeIndicator:GetBool() then DrawGrenades(ply, now) end
end)
