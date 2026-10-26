local IW4 = IW4

local IsValid = IsValid
local bit_band = bit.band

local FEEDBACK = {STANDARD = 0, BODY_ARMOR = 1, END_GAME = 2, SCAVENGER = 3}
local FEEDBACK_BITS = 2
local MELEE_OR_IMPACT = DMG_CLUB + DMG_SLASH + DMG_CRUSH
local FREE_TEAMS = {[TEAM_UNASSIGNED] = true, [TEAM_CONNECTING] = true, [TEAM_SPECTATOR] = true}

util.AddNetworkString("IW4_DamageFeedback")

local function Enabled()
    if not IW4.Enabled() then return false end
    return IW4.Setting("iw4_hitsounds")
end

local function IsTarget(ent)
    return ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot()
end

local function FeedbackType(victim, dmg)
    if not victim:IsPlayer() then return FEEDBACK.STANDARD end
    if IW4.HasPerk(victim, "specialty_armorvest")
        or (dmg:IsExplosionDamage() and IW4.HasPerk(victim, "_specialty_blastshield")) then
        return FEEDBACK.BODY_ARMOR
    end
    if IW4.HasPerk(victim, "specialty_combathigh") then return FEEDBACK.END_GAME end
    return FEEDBACK.STANDARD
end

local function TeamGame()
    if not GAMEMODE.TeamBased then return false end
    local playable = 0
    for id in pairs(team.GetAllTeams()) do
        if not FREE_TEAMS[id] then playable = playable + 1 end
    end
    return playable > 1
end

local function IsTeamKill(victim, attacker)
    if not victim:IsPlayer() or not TeamGame() then return false end
    local team = victim:Team()
    return not FREE_TEAMS[team] and team == attacker:Team()
end

local function IsHeadShot(victim, dmg)
    return victim.IW4HitGroup == HITGROUP_HEAD and bit_band(dmg:GetDamageType(), MELEE_OR_IMPACT) == 0
end

local function RememberHitGroup(ent, hitgroup)
    ent.IW4HitGroup = hitgroup
end

function IW4.ScavengerFeedback(ply)
    if not Enabled() then return end
    net.Start("IW4_DamageFeedback")
    net.WriteUInt(IW4.Setting("iw4_hardcore") and FEEDBACK.STANDARD or FEEDBACK.SCAVENGER, FEEDBACK_BITS)
    net.Send(ply)
end

hook.Add("ScalePlayerDamage", "IW4_DamageFeedback", RememberHitGroup)
hook.Add("ScaleNPCDamage", "IW4_DamageFeedback", RememberHitGroup)

hook.Add("PostEntityTakeDamage", "IW4_DamageFeedback", function(victim, dmg, took)
    local headShot = IsHeadShot(victim, dmg)
    victim.IW4HitGroup = nil
    if not took or not IsTarget(victim) or not Enabled() then return end
    local attacker = dmg:GetAttacker()
    if not IsValid(attacker) or not attacker:IsPlayer() or attacker == victim or dmg:GetDamage() <= 0 then return end

    net.Start("IW4_DamageFeedback")
    net.WriteUInt(FeedbackType(victim, dmg), FEEDBACK_BITS)
    net.Send(attacker)

    if headShot and victim:Health() <= 0 and not IsTeamKill(victim, attacker) then
        IW4.PlayLocalSound(attacker, "bullet_impact_headshot_2")
    end
end)
