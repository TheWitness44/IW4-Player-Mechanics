local AIR_ACCELERATE = 1.0

local function GetConVarBool(name, defaultValue)
	if IW4Config and IW4Config.IsServerEditableConVar and IW4Config.IsServerEditableConVar(name) and IW4Config.GetServerBool then
		return IW4Config.GetServerBool(name, defaultValue)
	end

	local conVar = GetConVar(name)
	if not conVar then return defaultValue and true or false end
	return conVar:GetBool()
end

hook.Add("SetupMove", "IW4StrafeJump_AirAccel", function(ply, mv, cmd)
	if not GetConVarBool("iw4_enabled", true) or not GetConVarBool("iw4_strafejump", false) then return end
	if ply:GetMoveType() ~= MOVETYPE_WALK or ply:InVehicle() then return end
	if ply:OnGround() or ply:WaterLevel() > 0 then return end
	if IW4Mantle and IW4Mantle.IsMantling and IW4Mantle.IsMantling(ply) then return end

	local fm = cmd:GetForwardMove()
	local sm = cmd:GetSideMove()
	if fm == 0 and sm == 0 then return end

	local yaw = Angle(0, cmd:GetViewAngles().yaw, 0)
	local wishvel = yaw:Forward() * fm + yaw:Right() * sm
	wishvel.z = 0
	if wishvel:IsZero() then return end

	local wishdir = wishvel:GetNormalized()
	local wishspeed = math.min(wishvel:Length(), mv:GetMaxSpeed())
	if wishspeed <= 0 then return end

	local vel = mv:GetVelocity()
	local currentspeed = vel.x * wishdir.x + vel.y * wishdir.y
	local addspeed = wishspeed - currentspeed
	if addspeed <= 0 then return end

	local accelspeed = math.min(AIR_ACCELERATE * engine.TickInterval() * wishspeed, addspeed)
	vel.x = vel.x + wishdir.x * accelspeed
	vel.y = vel.y + wishdir.y * accelspeed
	mv:SetVelocity(vel)
end)
