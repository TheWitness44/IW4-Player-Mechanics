if CLIENT then return end

local REGEN_DELAY = 5
local REGEN_TICK = 0.05
local REGEN_RATE = 0.1
local VERY_HURT_RATIO = 0.55

local function GetConVarBool(name, defaultValue)
	if IW4Config and IW4Config.IsServerEditableConVar and IW4Config.IsServerEditableConVar(name) and IW4Config.GetServerBool then
		return IW4Config.GetServerBool(name, defaultValue)
	end

	local conVar = GetConVar(name)
	if not conVar then return defaultValue and true or false end
	return conVar:GetBool()
end

hook.Add("PostEntityTakeDamage", "IW4HealthRegen_Hurt", function(ent, dmg, took)
	if took and ent:IsPlayer() then
		ent.IW4LastHurtAt = CurTime()
	end
end)
timer.Create("IW4HealthRegen", REGEN_TICK, 0, function()
	if not GetConVarBool("iw4_enabled", true) or not GetConVarBool("iw4_health_regen", true) then return end

	local now = CurTime()
	for _, ply in ipairs(player.GetAll()) do
		if ply:Alive() then
			local hp = ply:Health()
			local max = ply:GetMaxHealth()
			if hp > 0 and hp < max and now - (ply.IW4LastHurtAt or 0) >= REGEN_DELAY then
				if hp / max >= VERY_HURT_RATIO then
					ply:SetHealth(max)
				else
					ply:SetHealth(math.min(max, hp + max * REGEN_RATE))
				end
			end
		end
	end
end)
