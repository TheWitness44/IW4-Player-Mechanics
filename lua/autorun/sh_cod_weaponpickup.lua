local PICKUP_RANGE = 110

local function GetConVarBool(name, defaultValue)
	if IW4Config and IW4Config.IsServerEditableConVar and IW4Config.IsServerEditableConVar(name) and IW4Config.GetServerBool then
		return IW4Config.GetServerBool(name, defaultValue)
	end

	local conVar = GetConVar(name)
	if not conVar then return defaultValue and true or false end
	return conVar:GetBool()
end

local function PickupEnabled()
	return GetConVarBool("iw4_enabled", true) and GetConVarBool("iw4_weapon_pickup", true)
end

local function IsWorldGun(ent)
	return IsValid(ent) and ent:IsWeapon() and not IsValid(ent:GetOwner()) and ent:GetNW2Bool("IW4WorldGun", false)
end

local function FindWorldGun(ply)
	local eye = ply:EyePos()
	local aim = ply:GetAimVector()
	local best, bestDot

	for _, ent in ipairs(ents.FindInSphere(eye, PICKUP_RANGE)) do
		if IsWorldGun(ent) then
			local to = ent:WorldSpaceCenter() - eye
			local dist = math.max(to:Length(), 1)
			local dot = aim:Dot(to) / dist

			if dot > 0.7 and (not bestDot or dot > bestDot) then
				local los = util.TraceLine({
					start = eye,
					endpos = ent:WorldSpaceCenter() + Vector(0, 0, 2),
					filter = ply,
					mask = MASK_SOLID_BRUSHONLY,
				})
				if not los.Hit then
					best, bestDot = ent, dot
				end
			end
		end
	end

	return best
end

if CLIENT then
	surface.CreateFont("IW4_PickupHint", {
		font = "Conduit ITC Light", size = 52, weight = 300, antialias = true, shadow = true,
	})
	local KEY_COLOR = Color(255, 209, 0)
	local TEXT_COLOR = Color(255, 255, 255)
	local useKey, nextKeyCheck = "F", 0
	local function GetUseKey()
		if CurTime() >= nextKeyCheck then
			nextKeyCheck = CurTime() + 1
			local k = input.LookupBinding("+use") or input.LookupBinding("use")
			useKey = k and string.upper(k) or "F"
		end
		return useKey
	end

	local target, nextTraceAt = nil, 0

	hook.Add("HUDPaint", "IW4_PickupHint", function()
		local ply = LocalPlayer()
		if not IsValid(ply) or not ply:Alive() then return end
		if not PickupEnabled() then return end

		if RealTime() >= nextTraceAt then
			nextTraceAt = RealTime() + 0.1
			target = FindWorldGun(ply)
		end

		if not IsValid(target) then return end

		local name = target.GetPrintName and target:GetPrintName() or target:GetClass()
		local pre = "Press "
		local mid = ply:HasWeapon(target:GetClass()) and " to take ammo from " or " to swap for "
		local key = GetUseKey()
		surface.SetFont("IW4_PickupHint")
		local wPre = surface.GetTextSize(pre)
		local wKey = surface.GetTextSize(key)
		local wMid = surface.GetTextSize(mid)
		local wName = surface.GetTextSize(name)
		local cy = math.floor(ScrH() * 0.84)
		local x = math.floor(ScrW() * 0.5 - (wPre + wKey + wMid + wName) * 0.5)
		draw.SimpleText(pre, "IW4_PickupHint", x, cy, TEXT_COLOR, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		x = x + wPre
		draw.SimpleText(key, "IW4_PickupHint", x, cy, KEY_COLOR, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		x = x + wKey
		draw.SimpleText(mid, "IW4_PickupHint", x, cy, TEXT_COLOR, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		x = x + wMid
		draw.SimpleText(name, "IW4_PickupHint", x, cy, TEXT_COLOR, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end)
	return
end

local function AbsorbAmmo(ply, wep)
	local clip1 = math.max(wep:Clip1(), 0)
	local clip2 = math.max(wep:Clip2(), 0)
	if clip1 > 0 and wep:GetPrimaryAmmoType() >= 0 then
		ply:GiveAmmo(clip1, wep:GetPrimaryAmmoType())
	end
	if clip2 > 0 and wep:GetSecondaryAmmoType() >= 0 then
		ply:GiveAmmo(clip2, wep:GetSecondaryAmmoType())
	end

	wep:Remove()
end

hook.Add("PlayerCanPickupWeapon", "IW4WeaponPickup_Gate", function(ply, wep)
	if wep.IW4PickupApproved then
		wep.IW4PickupApproved = nil
		return true
	end

	if not wep:GetNW2Bool("IW4WorldGun", false) then return end
	if not PickupEnabled() then return end

	if ply:Alive() and ply:HasWeapon(wep:GetClass()) then
		AbsorbAmmo(ply, wep)
	end

	return false
end)
hook.Add("KeyPress", "IW4WeaponPickup_Use", function(ply, key)
	if key ~= IN_USE or not SERVER then return end
	if not IsValid(ply) or not ply:Alive() then return end
	if not PickupEnabled() then return end

	local target = FindWorldGun(ply)
	if not target then return end

	if ply:HasWeapon(target:GetClass()) then
		AbsorbAmmo(ply, target)
		return
	end

	local cur = ply:GetActiveWeapon()
	local class = target:GetClass()
	target.IW4PickupApproved = true
	target:SetNW2Bool("IW4WorldGun", false)
	ply:PickupWeapon(target)
	if not IsValid(target:GetOwner()) then
		target:SetNW2Bool("IW4WorldGun", true)
		return
	end

	ply:SelectWeapon(class)
	if IsValid(cur) and cur ~= target then
		ply:DropWeapon(cur)
		if not IsValid(cur:GetOwner()) then
			cur:SetNW2Bool("IW4WorldGun", true)
		end
	end
end)
