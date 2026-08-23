if SERVER then
    AddCSLuaFile()
end

if not SERVER then return end

local bit_band = bit.band
local bit_bor = bit.bor

local SUPPRESSED_DAMAGE_TYPES = bit_bor(DMG_BULLET, DMG_BUCKSHOT, DMG_SNIPER)
local function GetConVarBool(name, defaultValue)
    if IW4Config and IW4Config.IsServerEditableConVar and IW4Config.IsServerEditableConVar(name) and IW4Config.GetServerBool then
        return IW4Config.GetServerBool(name, defaultValue)
    end

    local conVar = GetConVar(name)
    if not conVar then return defaultValue and true or false end
    return conVar:GetBool()
end

local function IsEnabled()
    if not GetConVarBool("iw4_enabled", true) then return false end
    return GetConVarBool("iw4_no_bullet_pushback", true)
end

local function ShouldSuppressDamageForce(ent, damageInfo)
    if not IsValid(ent) or not ent:IsPlayer() then return false end
    if not IsEnabled() then return false end

    local damageType = damageInfo:GetDamageType()
    if bit_band(damageType, DMG_BLAST) ~= 0 then return false end

    return bit_band(damageType, SUPPRESSED_DAMAGE_TYPES) ~= 0
end

hook.Add("EntityTakeDamage", "IW4DamageForce_Suppress", function(ent, damageInfo)
    if not ShouldSuppressDamageForce(ent, damageInfo) then return end

    if ent:IsEFlagSet(EFL_NO_DAMAGE_FORCES) then return end

    ent:AddEFlags(EFL_NO_DAMAGE_FORCES)
    ent._iw4SuppressedDamageForce = true

    timer.Simple(0, function()
        if IsValid(ent) and ent._iw4SuppressedDamageForce then
            ent._iw4SuppressedDamageForce = nil
            ent:RemoveEFlags(EFL_NO_DAMAGE_FORCES)
        end
    end)
end)
hook.Add("PostEntityTakeDamage", "IW4DamageForce_Restore", function(ent)
    if not IsValid(ent) or not ent._iw4SuppressedDamageForce then return end

    ent._iw4SuppressedDamageForce = nil
    ent:RemoveEFlags(EFL_NO_DAMAGE_FORCES)
end)
