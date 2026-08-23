if CLIENT then return end

local NEVER_DROP = {
	weapon_physgun = true,
	weapon_fists = true,
	weapon_medkit = true,
	gmod_tool = true,
	gmod_camera = true,
}

local MAX_DROPPED = 24

local function GetConVarBool(name, defaultValue)
	if IW4Config and IW4Config.IsServerEditableConVar and IW4Config.IsServerEditableConVar(name) and IW4Config.GetServerBool then
		return IW4Config.GetServerBool(name, defaultValue)
	end

	local conVar = GetConVar(name)
	if not conVar then return defaultValue and true or false end
	return conVar:GetBool()
end

local function MayDropWeapon(wep)
	return IsValid(wep) and not NEVER_DROP[wep:GetClass()]
end

hook.Add("PlayerSwitchWeapon", "IW4DeathDrop_Track", function(ply, oldWep, newWep)
	if MayDropWeapon(newWep) then
		ply.IW4LastDroppable = newWep
	end
end)
local dropped = {}

local function TrackDropped(wep)
	dropped[#dropped + 1] = wep

	while #dropped > MAX_DROPPED do
		local old = table.remove(dropped, 1)
		if IsValid(old) and not IsValid(old:GetOwner()) then
			old:Remove()
		end
	end
end

hook.Add("DoPlayerDeath", "IW4DeathDrop", function(ply)
	if not GetConVarBool("iw4_enabled", true) or not GetConVarBool("iw4_death_drop", true) then return end

	local wep = ply:GetActiveWeapon()
	if not MayDropWeapon(wep) then
		wep = ply.IW4LastDroppable
	end
	if not IsValid(wep) or wep:GetOwner() ~= ply then return end

	if math.max(wep:Clip1(), 0) + math.max(wep:Clip2(), 0) <= 0 then return end

	ply:DropWeapon(wep)
	if IsValid(wep:GetOwner()) then return end

	wep:SetNW2Bool("IW4WorldGun", true)
	local phys = wep:GetPhysicsObject()
	if IsValid(phys) then
		phys:SetVelocity(ply:GetVelocity() * 0.5 + Vector(0, 0, 60))
	end

	TrackDropped(wep)
end)
