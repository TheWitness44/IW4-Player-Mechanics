local MAIN_POOL = {
	"iw4/hit/mrk_impact_flesh3b.wav",
	"iw4/hit/mrk_impact_flesh8b.wav",
	"iw4/hit/mrk_impact_flesh9b.wav",
	"iw4/hit/mrk_impact_flesh11b.wav",
	"iw4/hit/mrk_impact_flesh12b.wav",
	"iw4/hit/mrk_impact_flesh13b.wav",
	"iw4/hit/mrk_impact_flesh20c.wav",
	"iw4/hit/mrk_impact_flesh21.wav",
	"iw4/hit/impact_flesh_06.wav",
	"iw4/hit/impact_flesh_16.wav",
}

local LAYER_POOL = {
	"iw4/hit/bullet_imp_body_armor.wav",
	"iw4/hit/bullet_imp_body_big.wav",
	"iw4/hit/bullet_imp_body_gear.wav",
	"iw4/hit/bullet_imp_body_sharp.wav",
	"iw4/hit/bullet_imp_body_sharp_bld.wav",
}

local HEADSHOT_POOL = {
	"iw4/hit/mrk_headshot_5.wav",
	"iw4/hit/mrk_headshot_6.wav",
	"iw4/hit/mrk_rico_metal01.wav",
	"iw4/hit/mrk_rico_metal02.wav",
	"iw4/hit/mrk_rico_metal03.wav",
}

if CLIENT then
	net.Receive("IW4_HitConfirm", function()
		local headshot = net.ReadBool()
		surface.PlaySound(MAIN_POOL[math.random(#MAIN_POOL)])
		surface.PlaySound(LAYER_POOL[math.random(#LAYER_POOL)])
		if headshot then
			surface.PlaySound(HEADSHOT_POOL[math.random(#HEADSHOT_POOL)])
		end
	end)
	return
end

for _, pool in ipairs({ MAIN_POOL, LAYER_POOL, HEADSHOT_POOL }) do
	for _, snd in ipairs(pool) do
		resource.AddFile("sound/" .. snd)
	end
end

util.AddNetworkString("IW4_HitConfirm")
local function GetConVarBool(name, defaultValue)
	if IW4Config and IW4Config.IsServerEditableConVar and IW4Config.IsServerEditableConVar(name) and IW4Config.GetServerBool then
		return IW4Config.GetServerBool(name, defaultValue)
	end

	local conVar = GetConVar(name)
	if not conVar then return defaultValue and true or false end
	return conVar:GetBool()
end

local function IsBulletDamage(dmg)
	return dmg:IsDamageType(DMG_BULLET) or dmg:IsDamageType(DMG_BUCKSHOT) or dmg:IsDamageType(DMG_SNIPER)
end

hook.Add("ScalePlayerDamage", "IW4HitSounds_HitGroup", function(ply, hitgroup)
	ply.IW4LastHitGroup = hitgroup
end)
hook.Add("ScaleNPCDamage", "IW4HitSounds_HitGroupNPC", function(npc, hitgroup)
	npc.IW4LastHitGroup = hitgroup
end)
hook.Add("PostEntityTakeDamage", "IW4HitSounds_Impact", function(ent, dmg, took)
	if not took or not IsBulletDamage(dmg) then return end
	if not (ent:IsPlayer() or ent:IsNPC() or (ent.IsNextBot and ent:IsNextBot())) then return end
	if not GetConVarBool("iw4_enabled", true) or not GetConVarBool("iw4_hitsounds", true) then return end

	local hitgroup = ent.IW4LastHitGroup
	ent.IW4LastHitGroup = nil

	if (ent.IW4NextHitSound or 0) > CurTime() then return end
	ent.IW4NextHitSound = CurTime() + 0.05

	ent:EmitSound(MAIN_POOL[math.random(#MAIN_POOL)], 75, 100, 1, CHAN_STATIC)
	ent:EmitSound(LAYER_POOL[math.random(#LAYER_POOL)], 75, 100, 1, CHAN_STATIC)
	local attacker = dmg:GetAttacker()
	if IsValid(attacker) and attacker:IsPlayer() and attacker ~= ent then
		net.Start("IW4_HitConfirm")
		net.WriteBool(hitgroup == HITGROUP_HEAD)
		net.Send(attacker)
	end
end)
