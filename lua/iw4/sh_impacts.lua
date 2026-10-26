local IW4 = IW4

local IsValid = IsValid
local bit_band = bit.band
local ipairs = ipairs

local Weapons = IW4.Weapons

local NET_IMPACT = "IW4_FleshImpact"
local ALIASES = {"bullet_small_flesh", "bullet_large_flesh", "bullet_ap_flesh", "bulletspray_small_flesh"}
local ALIAS_BITS = 2

local Impacts = {}
IW4.Impacts = Impacts

function Impacts.Enabled()
    return IW4.Enabled() and IW4.Setting("iw4_flesh_impacts")
end

if CLIENT then
    net.Receive(NET_IMPACT, function()
        local victim = net.ReadPlayer()
        local offset = net.ReadVector()
        local alias = ALIASES[net.ReadUInt(ALIAS_BITS) + 1]
        if not IsValid(victim) or victim:IsDormant() then return end
        IW4.PlayAliasAt(alias, victim:GetPos() + offset)
    end)
    return
end

util.AddNetworkString(NET_IMPACT)

local BULLET_DAMAGE = bit.bor(DMG_BULLET, DMG_BUCKSHOT)
local ALIAS_INDEX = {}
for index, name in ipairs(ALIASES) do
    ALIAS_INDEX[name] = index - 1
end

local recipients = RecipientFilter()

local function Send(victim, offset, alias, filter)
    net.Start(NET_IMPACT)
    net.WritePlayer(victim)
    net.WriteVector(offset)
    net.WriteUInt(ALIAS_INDEX[alias], ALIAS_BITS)
    net.Send(filter)
end

local function DamageWeapon(dmg)
    local inflictor = dmg:GetInflictor()
    if IsValid(inflictor) and inflictor:IsWeapon() then return inflictor end
    local attacker = dmg:GetAttacker()
    if IsValid(attacker) and attacker.GetActiveWeapon ~= nil then return attacker:GetActiveWeapon() end
end

hook.Add("PostEntityTakeDamage", "IW4_FleshImpact", function(victim, dmg, took)
    if not took or not victim:IsPlayer() or not Impacts.Enabled() then return end
    if dmg:GetDamage() <= 0 or bit_band(dmg:GetDamageType(), BULLET_DAMAGE) == 0 or dmg:IsExplosionDamage() then return end

    local pos = dmg:GetDamagePosition()
    local offset = pos - victim:GetPos()
    local impact, rifleBullet = Weapons.BulletImpact(DamageWeapon(dmg))

    recipients:RemoveAllPlayers()
    recipients:AddPVS(pos)
    recipients:RemovePlayer(victim)
    if recipients:GetCount() > 0 then Send(victim, offset, impact .. "_flesh", recipients) end

    local small = not rifleBullet or victim:LastHitGroup() == HITGROUP_HEAD
    if not victim:IsBot() then Send(victim, offset, small and "bullet_small_flesh" or "bullet_large_flesh", victim) end
end)
