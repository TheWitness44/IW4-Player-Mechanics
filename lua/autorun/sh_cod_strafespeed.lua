local STRAFE_SCALE = 0.8
local BACK_SCALE = 0.7
local SPRINT_STRAFE_SCALE = 0.667

local math_abs = math.abs
local math_max = math.max

local function GetConVarBool(name, defaultValue)
	if IW4Config and IW4Config.IsServerEditableConVar and IW4Config.IsServerEditableConVar(name) and IW4Config.GetServerBool then
		return IW4Config.GetServerBool(name, defaultValue)
	end

	local conVar = GetConVar(name)
	if not conVar then return defaultValue and true or false end
	return conVar:GetBool()
end

hook.Add("SetupMove", "IW4StrafeSpeed_Directional", function(ply, mv, cmd)
	if not GetConVarBool("iw4_enabled", true) then return end
	if ply:GetMoveType() ~= MOVETYPE_WALK or ply:InVehicle() or ply:WaterLevel() >= 2 then return end
	if IW4Mantle and IW4Mantle.IsMantling and IW4Mantle.IsMantling(ply) then return end

	local fm = cmd:GetForwardMove()
	local sm = cmd:GetSideMove()
	if fm == 0 and sm == 0 then return end

	local afm = math_abs(fm)
	local asm = math_abs(sm)
	local sideScale = (IW4Sprint and IW4Sprint.IsActive and IW4Sprint.IsActive(ply)) and SPRINT_STRAFE_SCALE or STRAFE_SCALE

	local f = fm < 0 and afm * BACK_SCALE or afm
	local s = asm * sideScale
	local dirScale = math_max(f, s) / math_max(afm, asm)
	if dirScale >= 1 then return end

	mv:SetMaxSpeed(mv:GetMaxSpeed() * dirScale)
	mv:SetMaxClientSpeed(mv:GetMaxClientSpeed() * dirScale)
end)
