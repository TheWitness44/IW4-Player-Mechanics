local IW4 = IW4

local IsValid = IsValid
local bit_band = bit.band
local engine_TickCount = engine.TickCount
local math_floor = math.floor
local math_max = math.max

local MODE_OFF = 0
local MODE_ONE_SHOT = 2
local MELEE = DMG_CLUB + DMG_SLASH
local BULLET_DAMAGE = bit.bor(DMG_BULLET, DMG_BUCKSHOT)
local MW2_HEADSHOT_DAMAGE = 150
local NPC_RESISTANCE_MARGIN = 10
local HIT_PROBE = 16

local function Mode()
    if not IW4.Enabled() then return MODE_OFF end
    return math_floor(IW4.SettingNumber("iw4_headshots_only"))
end

local function IsCharacter(ent)
    return IsValid(ent) and (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot())
end

local function Filtered(victim, dmg)
    if Mode() == MODE_OFF or not IsCharacter(victim) or not IsCharacter(dmg:GetAttacker()) then return false end
    return bit_band(dmg:GetDamageType(), MELEE) == 0
end

local function TraceHit(victim, hitgroup, dmg)
    if not Filtered(victim, dmg) then return end
    victim.IW4TraceTick = engine_TickCount()
    if hitgroup ~= HITGROUP_HEAD then return true end
    victim.IW4HeadshotTick = engine_TickCount()
end

hook.Add("ScalePlayerDamage", "IW4_HeadshotsOnly", TraceHit)
hook.Add("ScaleNPCDamage", "IW4_HeadshotsOnly", TraceHit)

if CLIENT then return end

local function LethalDamage(victim)
    local health = math_max(victim:Health(), 1)
    if victim:IsPlayer() then return health + victim:Armor() end
    return health * NPC_RESISTANCE_MARGIN
end

local traceVictim = nil
local function MatchVictim(ent)
    return ent == traceVictim
end

local hitStart, hitEnd = Vector(), Vector()
local hitTraceResult = {}
local hitTrace = {mask = MASK_SHOT, ignoreworld = true, start = hitStart, endpos = hitEnd, filter = MatchVictim, output = hitTraceResult}

local function TracedHitGroup(victim, dmg)
    local direction = dmg:GetDamageForce()
    if direction:IsZero() then return nil end
    direction:Normalize()
    local pos = dmg:GetDamagePosition()
    local dx, dy, dz = direction.x * HIT_PROBE, direction.y * HIT_PROBE, direction.z * HIT_PROBE
    hitStart:SetUnpacked(pos.x - dx, pos.y - dy, pos.z - dz)
    hitEnd:SetUnpacked(pos.x + dx, pos.y + dy, pos.z + dz)
    traceVictim = victim
    util.TraceLine(hitTrace)
    traceVictim = nil
    if hitTraceResult.Entity ~= victim then return nil end
    return hitTraceResult.HitGroup
end

hook.Add("EntityTakeDamage", "IW4_HeadshotsOnly", function(victim, dmg)
    if not Filtered(victim, dmg) then return end
    local tick = engine_TickCount()
    local bullet = bit_band(dmg:GetDamageType(), BULLET_DAMAGE) ~= 0
    if bullet and victim.IW4TraceTick ~= tick and TracedHitGroup(victim, dmg) == HITGROUP_HEAD then
        victim.IW4HeadshotTick = tick
    end
    if victim.IW4HeadshotTick ~= tick or not bullet then
        return true
    end
    if Mode() == MODE_ONE_SHOT then
        dmg:SetDamage(math_max(dmg:GetDamage(), MW2_HEADSHOT_DAMAGE, LethalDamage(victim)))
    end
end)
