if SERVER then
	AddCSLuaFile()
end

IW4Prone = IW4Prone or {}

local PLAYER = FindMetaTable("Player")
IW4Prone.STATE_NONE = 0
IW4Prone.STATE_PRONE = 1

local CurTime = CurTime
local IsValid = IsValid
local bit_band = bit.band
local bit_bnot = bit.bnot
local bit_bor = bit.bor
local math_abs = math.abs
local math_Clamp = math.Clamp
local math_max = math.max
local math_AngleDifference = math.AngleDifference
local math_NormalizeAngle = math.NormalizeAngle
local timer_Simple = timer.Simple
local engine_TickInterval = engine and engine.TickInterval

local cv_enabled, cv_prone_enabled, cv_prone_debug_disable

local function GetConVarBool(name, defaultValue)
	if IW4Config and IW4Config.IsServerEditableConVar and IW4Config.IsServerEditableConVar(name) and IW4Config.GetServerBool then
		return IW4Config.GetServerBool(name, defaultValue)
	end

	local conVar = GetConVar(name)
	if not conVar then return defaultValue and true or false end
	return conVar:GetBool()
end

local function GetConVarFloat(name, defaultValue)
	if IW4Config and IW4Config.IsServerEditableConVar and IW4Config.IsServerEditableConVar(name) and IW4Config.GetServerFloat then
		return IW4Config.GetServerFloat(name, defaultValue)
	end

	local conVar = GetConVar(name)
	if not conVar then return defaultValue end
	return conVar:GetFloat()
end

local MW2_PRONE_SPEED_SCALE = 0.15
local MW2_BASE_SPEED = 190
local MW2_PRONE_HULL_HEIGHT = 30
local MW2_PRONE_VIEW_HEIGHT = 11
local PRONE_TOGGLE_COOLDOWN = 0.15
local FORCE_DUCK_WINDOW = 0.2

local STAND_TO_PRONE_TIME = 0.6
local CROUCH_TO_PRONE_TIME = 0.4
local PRONE_TO_CROUCH_TIME = 0.4
local CROUCH_TO_STAND_TIME = 0.2
local PRONE_HOLD_COMMIT_DELAY = 0.3
local PRONE_ATTACK_MIN_LOCK = 0.08
local MAX_COMMAND_TIME_OFFSET = 0.25
local MAX_NET_TIME_COMPENSATION = 0.20
local NET_PRONE_TOGGLE = "IW4Prone_RequestToggle"

local ACTION_TOGGLE_PRONE = 0
local ACTION_EXIT_PRONE_DUCK = 2
local ACTION_EXIT_PRONE_STAND = 3
local ACTION_SET_DUCK_TOGGLED = 4
local ACTION_PRONE_JUMP_EXIT = 5
local ACTION_BEGIN_ENTER_PRONE = 6
local ACTION_CANCEL_ENTER_PRONE = 7

local proneData = {}

if SERVER then
	util.AddNetworkString(NET_PRONE_TOGGLE)
end

local function SendProneAction(action, duckToggled)
	if not CLIENT then return end

	net.Start(NET_PRONE_TOGGLE)
	net.WriteUInt(action, 3)
	if action == ACTION_SET_DUCK_TOGGLED then
		net.WriteBool(duckToggled and true or false)
	elseif action == ACTION_BEGIN_ENTER_PRONE then
		net.WriteFloat(duckToggled or 0)
	end
	net.SendToServer()
end

local function GetProneData(ply)
	local idx = ply:EntIndex()
	if not proneData[idx] then
		proneData[idx] = {
			nextToggleAt = 0,
			sequenceToken = 0,
			forceDuckUntil = 0,
			duckToggled = false,
			duckDimensionsForced = false,
			duckPressedAt = 0,
			duckTapToggledOn = false,
			duckWasDown = false,
			jumpWasDown = false,
			jumpSuppressUntil = 0,
			duckHoldHandled = false,
			suppressDuckExitUntilReleased = false,
			suppressProneEnterUntilReleased = false,
			attack2WasDown = false,
			forwardWasDown = false,
			backWasDown = false,
			moveLeftWasDown = false,
			moveRightWasDown = false,
			proneADSMoveBreak = false,
			enterProneTransitionStartAt = 0,
			enterProneTransitionDuration = 0,
			enterProneTransitionStartMins = nil,
			enterProneTransitionStartMaxs = nil,
			enterProneTransitionStartViewOffset = nil,
			exitProneTransitionStartAt = 0,
			exitProneTransitionDuration = 0,
			exitProneTransitionStartMins = nil,
			exitProneTransitionStartMaxs = nil,
			exitProneTransitionStartViewOffset = nil,
			queuedStanceStepAt = 0,
			queuedStanceStepToken = 0,
			queuedStanceStepCallback = nil,
			proneFireLockUntil = 0,
			proneWantsLowered = false,
			proneWeaponLowered = false,
			baseStandMins = nil,
			baseStandMaxs = nil,
			baseDuckMins = nil,
			baseDuckMaxs = nil,
			baseViewOffset = nil,
			baseViewOffsetDucked = nil,
		}
	end
	return proneData[idx]
end

local function GetCommandTime(cmd)
	local currentTime = CurTime()
	if CLIENT then return currentTime end

	if not cmd or not cmd.TickCount or not engine_TickInterval then return currentTime end

	local tickCount = cmd:TickCount()
	if not tickCount or tickCount <= 0 then return currentTime end

	local commandTime = tickCount * engine_TickInterval()
	if math_abs(commandTime - currentTime) > MAX_COMMAND_TIME_OFFSET then
		return currentTime
	end

	return commandTime
end

local function GetNetCompensatedStartAt(ply)
	local currentTime = CurTime()
	if not SERVER or not IsValid(ply) or not ply.Ping then return currentTime end

	local oneWayLatency = math_Clamp((ply:Ping() or 0) / 2000, 0, MAX_NET_TIME_COMPENSATION)
	return currentTime - oneWayLatency
end

local function ShouldUsePredictedProneState(ply)
	if SERVER then return true end

	if game.SinglePlayer() then return false end

	local localPly = LocalPlayer()
	return IsValid(localPly) and ply == localPly
end

local function SyncProneState(ply, data)
	if not SERVER or not IsValid(ply) then return end

	data = data or GetProneData(ply)
	local duckToggled = data.duckToggled and true or false
	local enterStartAt = data.enterProneTransitionStartAt or 0
	local enterDuration = data.enterProneTransitionDuration or 0
	local exitStartAt = data.exitProneTransitionStartAt or 0
	local exitDuration = data.exitProneTransitionDuration or 0

	if ply:GetNW2Bool("IW4DuckToggled", false) ~= duckToggled then
		ply:SetNW2Bool("IW4DuckToggled", duckToggled)
	end

	if math_abs(ply:GetNW2Float("IW4ProneEnterStart", 0) - enterStartAt) > 0.0005 then
		ply:SetNW2Float("IW4ProneEnterStart", enterStartAt)
	end

	if math_abs(ply:GetNW2Float("IW4ProneEnterDuration", 0) - enterDuration) > 0.0005 then
		ply:SetNW2Float("IW4ProneEnterDuration", enterDuration)
	end

	if math_abs(ply:GetNW2Float("IW4ProneExitStart", 0) - exitStartAt) > 0.0005 then
		ply:SetNW2Float("IW4ProneExitStart", exitStartAt)
	end

	if math_abs(ply:GetNW2Float("IW4ProneExitDuration", 0) - exitDuration) > 0.0005 then
		ply:SetNW2Float("IW4ProneExitDuration", exitDuration)
	end
end

local function HasRemoteTransitionWindow(ply, startKey, durationKey, ct)
	ct = ct or CurTime()
	local startAt = ply:GetNW2Float(startKey, 0)
	local duration = ply:GetNW2Float(durationKey, 0)
	return startAt > 0 and duration > 0 and ct <= (startAt + duration)
end

local function HasProneMovementInput(cmd)
	if not cmd then return false end

	return math_abs(cmd:GetForwardMove()) > 0 or math_abs(cmd:GetSideMove()) > 0
end

local function HasProneMovementPress(data, forwardDown, backDown, moveLeftDown, moveRightDown)
	return (forwardDown and not data.forwardWasDown)
		or (backDown and not data.backWasDown)
		or (moveLeftDown and not data.moveLeftWasDown)
		or (moveRightDown and not data.moveRightWasDown)
end

local function UpdateProneInputState(data, attack2Down, forwardDown, backDown, moveLeftDown, moveRightDown)
	data.attack2WasDown = attack2Down
	data.forwardWasDown = forwardDown
	data.backWasDown = backDown
	data.moveLeftWasDown = moveLeftDown
	data.moveRightWasDown = moveRightDown
end

local function ClearProneMovement(cmd)
	cmd:SetForwardMove(0)
	cmd:SetSideMove(0)
	cmd:SetUpMove(0)
	cmd:SetButtons(bit_band(cmd:GetButtons(), bit_bnot(IN_FORWARD + IN_BACK + IN_MOVELEFT + IN_MOVERIGHT)))
	cmd:RemoveKey(IN_FORWARD)
	cmd:RemoveKey(IN_BACK)
	cmd:RemoveKey(IN_MOVELEFT)
	cmd:RemoveKey(IN_MOVERIGHT)
end

local function UpdateProneFireLock(ply, data, cmd, ct)
	local fireLockUntil = data.proneFireLockUntil or 0
	local attackDown = cmd:KeyDown(IN_ATTACK)
	if attackDown then
		fireLockUntil = math_max(fireLockUntil, ct + PRONE_ATTACK_MIN_LOCK)
	end

	local wep = ply:GetActiveWeapon()
	if IsValid(wep) and (attackDown or fireLockUntil > ct) and wep.GetNextPrimaryFire then
		local nextPrimaryFire = wep:GetNextPrimaryFire()
		if nextPrimaryFire > ct then
			fireLockUntil = math_max(fireLockUntil, nextPrimaryFire)
		end
	end

	if fireLockUntil <= ct then
		fireLockUntil = 0
	end

	data.proneFireLockUntil = fireLockUntil
	return fireLockUntil > ct
end

local function ApplyProneWeaponLowering(ply, cmd, data)
	data = data or GetProneData(ply)
	local wep = ply:GetActiveWeapon()
	local shouldLower = ply:IW4IsProne()
		and data.proneWantsLowered
		and IsValid(wep)
		and wep.IsTFAWeapon
		and wep.SetSprinting

	if shouldLower then
		if not data.proneWeaponLowered and wep.GetIronSights and wep.SetIronSightsRaw and wep:GetIronSights() then
			wep:SetIronSightsRaw(false)
		end

		if not wep.GetSprinting or not wep:GetSprinting() then
			wep:SetSprinting(true)
		end
		data.proneWeaponLowered = true
		return
	end

	if data.proneWeaponLowered and IsValid(wep) and wep.IsTFAWeapon and wep.SetSprinting then
		local sprinting = (IW4Sprint and IW4Sprint.IsActive and IW4Sprint.IsActive(ply))
			or (cmd and cmd:KeyDown(IN_SPEED) or false)
		if not sprinting and ply:GetMoveType() ~= MOVETYPE_LADDER then
			if not wep.GetSprinting or wep:GetSprinting() then
				wep:SetSprinting(false)
			end
		end
	end

	data.proneWeaponLowered = false
end

local function IsDuckStaged(ply, data)
	if not IsValid(ply) then return false end

	data = data or GetProneData(ply)
	return ply:Crouching() or data.duckToggled or (data.forceDuckUntil or 0) > CurTime()
end

local function GetEnterProneDelay(ply, data)
	if IsDuckStaged(ply, data) then
		return CROUCH_TO_PRONE_TIME
	end

	return STAND_TO_PRONE_TIME
end

local function GetProneToStandDelay()
	return PRONE_TO_CROUCH_TIME + CROUCH_TO_STAND_TIME
end

function IW4Prone.GetStandTransitionTime()
	return GetProneToStandDelay()
end

local function ClearQueuedStanceStep(data)
	data.queuedStanceStepAt = 0
	data.queuedStanceStepToken = 0
	data.queuedStanceStepCallback = nil
end

local function BeginStanceSequence(ply)
	local data = GetProneData(ply)
	data.sequenceToken = (data.sequenceToken or 0) + 1
	ClearQueuedStanceStep(data)
	return data, data.sequenceToken
end

local function CancelStanceSequence(ply)
	local data = GetProneData(ply)
	data.sequenceToken = (data.sequenceToken or 0) + 1
	ClearQueuedStanceStep(data)
	return data
end

local function QueueStanceSequenceStep(ply, token, delay, callback, startAt)
	local data = GetProneData(ply)
	data.queuedStanceStepToken = token
	data.queuedStanceStepAt = (startAt or CurTime()) + math_max(delay or 0, 0)
	data.queuedStanceStepCallback = callback
end

local function ProcessQueuedStanceStep(ply, data, currentTime)
	local callback = data.queuedStanceStepCallback
	if not callback then return false end

	if data.sequenceToken ~= data.queuedStanceStepToken then
		ClearQueuedStanceStep(data)
		return false
	end

	if currentTime < (data.queuedStanceStepAt or 0) then return false end

	ClearQueuedStanceStep(data)
	callback(ply, data)
	SyncProneState(ply, data)
	return true
end

local function ClearEnterProneTransition(data)
	data.enterProneTransitionStartAt = 0
	data.enterProneTransitionDuration = 0
	data.enterProneTransitionStartMins = nil
	data.enterProneTransitionStartMaxs = nil
	data.enterProneTransitionStartViewOffset = nil
end

local function ClearExitProneTransition(data)
	data.exitProneTransitionStartAt = 0
	data.exitProneTransitionDuration = 0
	data.exitProneTransitionStartMins = nil
	data.exitProneTransitionStartMaxs = nil
	data.exitProneTransitionStartViewOffset = nil
end

local function HasEnterProneTransition(data, ct)
	ct = ct or CurTime()
	local startAt = data.enterProneTransitionStartAt or 0
	local duration = data.enterProneTransitionDuration or 0
	return startAt > 0 and duration > 0 and ct <= (startAt + duration)
end

local function HasExitProneTransition(data, ct)
	ct = ct or CurTime()
	local startAt = data.exitProneTransitionStartAt or 0
	local duration = data.exitProneTransitionDuration or 0
	return startAt > 0 and duration > 0 and ct <= (startAt + duration)
end

function IW4Prone.IsEnteringTransition(ply, ct)
	if not IsValid(ply) then return false end

	if ShouldUsePredictedProneState(ply) then
		return HasEnterProneTransition(GetProneData(ply), ct)
	end

	return HasRemoteTransitionWindow(ply, "IW4ProneEnterStart", "IW4ProneEnterDuration", ct)
end

function IW4Prone.IsExitingTransition(ply, ct)
	if not IsValid(ply) then return false end

	if ShouldUsePredictedProneState(ply) then
		return HasExitProneTransition(GetProneData(ply), ct)
	end

	return HasRemoteTransitionWindow(ply, "IW4ProneExitStart", "IW4ProneExitDuration", ct)
end

function IW4Prone.GetEnterTransitionDuration(ply)
	if not IsValid(ply) then return 0 end

	if ShouldUsePredictedProneState(ply) then
		return GetProneData(ply).enterProneTransitionDuration or 0
	end

	return ply:GetNW2Float("IW4ProneEnterDuration", 0)
end

function IW4Prone.GetExitTransitionDuration(ply)
	if not IsValid(ply) then return 0 end

	if ShouldUsePredictedProneState(ply) then
		return GetProneData(ply).exitProneTransitionDuration or 0
	end

	return ply:GetNW2Float("IW4ProneExitDuration", 0)
end

function IW4Prone.IsEnabled()
	if not GetConVarBool("iw4_enabled", true) then return false end
	if GetConVarBool("iw4_debug_disable_prone", false) then return false end
	return GetConVarBool("iw4_prone_enabled", true)
end

function IW4Prone.GetSpeed(ply)
	local base = IsValid(ply) and ply:GetWalkSpeed() or MW2_BASE_SPEED
	return base * MW2_PRONE_SPEED_SCALE
end

function IW4Prone.GetHeight()
	return MW2_PRONE_HULL_HEIGHT
end

function IW4Prone.GetState(ply)
	if not IsValid(ply) then return IW4Prone.STATE_NONE end
	if ShouldUsePredictedProneState(ply) then
		return GetProneData(ply).state or IW4Prone.STATE_NONE
	end

	return ply:GetNW2Int("IW4ProneState", IW4Prone.STATE_NONE)
end

function IW4Prone.IsProne(ply)
	return IW4Prone.GetState(ply) == IW4Prone.STATE_PRONE
end

function PLAYER:IW4GetProneState()
	return IW4Prone.GetState(self)
end

function PLAYER:IW4IsProne()
	return IW4Prone.IsProne(self)
end

function IW4Prone.IsDuckToggled(ply)
	if not IsValid(ply) then return false end

	if ShouldUsePredictedProneState(ply) then
		return GetProneData(ply).duckToggled or false
	end

	return ply:GetNW2Bool("IW4DuckToggled", false)
end

function PLAYER:IW4IsDuckToggled()
	return IW4Prone.IsDuckToggled(self)
end

function IW4Prone.SetDuckToggled(ply, enabled)
	if not IsValid(ply) then return false end
	GetProneData(ply).duckToggled = enabled and true or false
	return true
end

local function CacheBaseDimensions(ply)
	if not IsValid(ply) or ply:IW4IsProne() then return end

	local data = GetProneData(ply)
	if data.duckDimensionsForced then return end
	data.baseStandMins, data.baseStandMaxs = ply:GetHull()
	data.baseDuckMins, data.baseDuckMaxs = ply:GetHullDuck()
	data.baseViewOffset = ply:GetViewOffset()
	data.baseViewOffsetDucked = ply:GetViewOffsetDucked()
end

local function GetBaseHull(ply, ducked)
	CacheBaseDimensions(ply)
	local data = GetProneData(ply)
	if ducked then
		return data.baseDuckMins or Vector(-16, -16, 0), data.baseDuckMaxs or Vector(16, 16, 36)
	end

	return data.baseStandMins or Vector(-16, -16, 0), data.baseStandMaxs or Vector(16, 16, 72)
end

local function GetProneHull(ply)
	local mins, maxs = GetBaseHull(ply, false)
	return mins, Vector(maxs.x, maxs.y, IW4Prone.GetHeight())
end

local function GetProneViewOffset(ply)
	CacheBaseDimensions(ply)
	local data = GetProneData(ply)
	local base = data.baseViewOffsetDucked or data.baseViewOffset or Vector(0, 0, 28)
	return Vector(base.x, base.y, MW2_PRONE_VIEW_HEIGHT)
end

local stanceTraceIgnore
local function StanceTraceFilterFunc(ent)
	if ent == stanceTraceIgnore then return false end
	if not IsValid(ent) then return true end
	if ent:IsPlayer() or ent:IsNPC() then return false end
	if ent.IsNextBot and ent:IsNextBot() then return false end
	if ent:IsRagdoll() then return false end

	if ent:IsWeapon() then return false end
	local collisionGroup = ent:GetCollisionGroup()
	if collisionGroup == COLLISION_GROUP_WEAPON
		or collisionGroup == COLLISION_GROUP_DEBRIS
		or collisionGroup == COLLISION_GROUP_DEBRIS_TRIGGER
		or collisionGroup == COLLISION_GROUP_INTERACTIVE_DEBRIS then
		return false
	end

	return true
end

local function CanOccupyHull(ply, mins, maxs)
	stanceTraceIgnore = ply
	local trace = util.TraceHull({
		start = ply:GetPos(),
		endpos = ply:GetPos(),
		mins = mins,
		maxs = maxs,
		filter = StanceTraceFilterFunc,
		mask = MASK_PLAYERSOLID,
	})
	return not trace.StartSolid and not trace.AllSolid
end

local PRONE_FIT_PROBE = Vector(6, 6, 6)
local PRONE_FIT_SWEEP_RISE = 24
local PRONE_FIT_BODY_LENGTH = 44
local PRONE_FIT_MIN_CLEAR = 17
local PRONE_FIT_MAX_FEET_DROP = 121

local function CanFitProneBody(ply, bodyYaw)
	local back = -Angle(0, bodyYaw or ply:EyeAngles().yaw, 0):Forward()
	local start = ply:GetPos() + Vector(0, 0, PRONE_FIT_SWEEP_RISE)
	stanceTraceIgnore = ply
	local sweep = util.TraceHull({
		start = start,
		endpos = start + back * PRONE_FIT_BODY_LENGTH,
		mins = -PRONE_FIT_PROBE,
		maxs = PRONE_FIT_PROBE,
		filter = StanceTraceFilterFunc,
		mask = MASK_PLAYERSOLID,
	})
	local clearLen = 6 + sweep.Fraction * PRONE_FIT_BODY_LENGTH
	if sweep.StartSolid or clearLen < PRONE_FIT_MIN_CLEAR then return false end

	local feet = start + back * math.min(clearLen, PRONE_FIT_BODY_LENGTH)
	stanceTraceIgnore = ply
	local drop = util.TraceHull({
		start = feet,
		endpos = feet - Vector(0, 0, PRONE_FIT_SWEEP_RISE + PRONE_FIT_MAX_FEET_DROP),
		mins = -PRONE_FIT_PROBE,
		maxs = PRONE_FIT_PROBE,
		filter = StanceTraceFilterFunc,
		mask = MASK_PLAYERSOLID,
	})
	return drop.Hit
end

local PRONE_YAW_CAP = 85
local PRONE_YAW_RATE = 70

local function UpdateProneBodyYaw(ply, data, cmd)
	local ang = cmd:GetViewAngles()
	local viewYaw = ang.yaw
	local bodyYaw = data.proneBodyYaw or viewYaw
	local delta = math_AngleDifference(viewYaw, bodyYaw)
	if math_abs(delta) > PRONE_YAW_CAP then
		local want = delta - (delta > 0 and PRONE_YAW_CAP or -PRONE_YAW_CAP)
		local maxStep = PRONE_YAW_RATE * (engine_TickInterval and engine_TickInterval() or 0.015)
		local steppedYaw = math_NormalizeAngle(bodyYaw + math_Clamp(want, -maxStep, maxStep))
		if CanFitProneBody(ply, steppedYaw) then
			bodyYaw = steppedYaw
			delta = math_AngleDifference(viewYaw, bodyYaw)
		end

		if math_abs(delta) > PRONE_YAW_CAP then
			ang.yaw = math_NormalizeAngle(bodyYaw + (delta > 0 and PRONE_YAW_CAP or -PRONE_YAW_CAP))
			cmd:SetViewAngles(ang)
		end
	end

	data.proneBodyYaw = bodyYaw
end

if CLIENT then
	hook.Add("CreateMove", "IW4Prone_ProneYawClamp", function(cmd)
		local ply = LocalPlayer()
		if not IsValid(ply) or not ply:Alive() or not ply:IW4IsProne() then return end

		local bodyYaw = GetProneData(ply).proneBodyYaw
		if not bodyYaw then return end

		local ang = cmd:GetViewAngles()
		local delta = math_AngleDifference(ang.yaw, bodyYaw)
		if math_abs(delta) <= PRONE_YAW_CAP then return end

		ang.yaw = math_NormalizeAngle(bodyYaw + (delta > 0 and PRONE_YAW_CAP or -PRONE_YAW_CAP))
		cmd:SetViewAngles(ang)
	end)
end

local function SetProneState(ply, state)
	local oldState = IW4Prone.GetState(ply)
	if oldState == state then return end

	local data = GetProneData(ply)
	data.proneBodyYaw = nil
	data.state = state

	if SERVER then
		ply:SetNW2Int("IW4ProneState", state)
		ply:SetNW2Bool("IW4Prone", state == IW4Prone.STATE_PRONE)
		SyncProneState(ply, data)
	end

	if ply.DoCustomAnimEvent then
		ply:DoCustomAnimEvent(PLAYERANIMEVENT_CUSTOM, 1942)
	elseif ply.AnimRestartMainSequence then
		ply:AnimRestartMainSequence()
	end

	hook.Run("IW4Prone_OnStateChanged", ply, oldState, state)
end

local function LerpBetween(fromVec, toVec, frac)
	return fromVec + (toVec - fromVec) * frac
end

local function EaseFrac(t)
	t = math_Clamp(t, 0, 1)
	return t * t * t * (t * (t * 6 - 15) + 10)
end

local math_ease = math.ease
local EaseProneViewIn  = (math_ease and math_ease.OutBounce) or EaseFrac
local EaseProneViewOut = (math_ease and math_ease.InSine) or EaseFrac

local function CopyVector(vec, fallback)
	vec = vec or fallback or vector_origin
	return Vector(vec.x, vec.y, vec.z)
end

local function ApplyForcedDimensions(ply, mins, maxs, viewOffset)
	local data = GetProneData(ply)
	ply:SetHull(mins, maxs)
	ply:SetHullDuck(mins, maxs)
	ply:SetViewOffset(viewOffset)
	ply:SetViewOffsetDucked(viewOffset)
	if ply.SetCurrentViewOffset then
		ply:SetCurrentViewOffset(viewOffset)
	end
	data.duckDimensionsForced = true
end

local function RestoreBaseDimensions(ply)
	CacheBaseDimensions(ply)
	local standMins, standMaxs = GetBaseHull(ply, false)
	local duckMins, duckMaxs = GetBaseHull(ply, true)
	local data = GetProneData(ply)
	ply:SetHull(standMins, standMaxs)
	ply:SetHullDuck(duckMins, duckMaxs)
	ply:SetViewOffset(data.baseViewOffset or Vector(0, 0, 64))
	ply:SetViewOffsetDucked(data.baseViewOffsetDucked or Vector(0, 0, 28))
	if ply.SetCurrentViewOffset then
		ply:SetCurrentViewOffset(data.baseViewOffset or Vector(0, 0, 64))
	end
	data.duckDimensionsForced = false
end

local function ApplyDuckDimensions(ply)
	CacheBaseDimensions(ply)
	local duckMins, duckMaxs = GetBaseHull(ply, true)
	local data = GetProneData(ply)
	local duckViewOffset = data.baseViewOffsetDucked or data.baseViewOffset or Vector(0, 0, 28)
	ApplyForcedDimensions(ply, duckMins, duckMaxs, duckViewOffset)
end

local function ApplyProneDimensions(ply)
	local mins, maxs = GetProneHull(ply)
	local viewOffset = GetProneViewOffset(ply)
	ApplyForcedDimensions(ply, mins, maxs, viewOffset)
end

local PRONE_BODYFALL_COUNTS = { dirt = 5, metal = 3, stone = 5, water = 3, wood = 4 }
local PRONE_BODYFALL_MAT = {
	[MAT_DIRT] = "dirt", [MAT_GRASS] = "dirt", [MAT_SAND] = "dirt",
	[MAT_FOLIAGE] = "dirt", [MAT_SNOW] = "dirt",
	[MAT_SLOSH] = "water",
	[MAT_METAL] = "metal", [MAT_GRATE] = "metal", [MAT_VENT] = "metal", [MAT_COMPUTER] = "metal",
	[MAT_WOOD] = "wood",
}

if SERVER then
	for surf, count in pairs(PRONE_BODYFALL_COUNTS) do
		for i = 1, count do
			resource.AddFile(string.format("sound/cod/prone/bodyfall_%s%02d.wav", surf, i))
		end
	end
end

local function GetProneLandSound(ply)
	local origin = ply:GetPos()
	local tr = util.TraceLine({
		start = origin + Vector(0, 0, 8),
		endpos = origin - Vector(0, 0, 32),
		filter = ply,
		mask = MASK_SOLID_BRUSHONLY,
	})
	local surf = (tr.Hit and PRONE_BODYFALL_MAT[tr.MatType]) or "stone"
	local count = PRONE_BODYFALL_COUNTS[surf] or 5
	return string.format("cod/prone/bodyfall_%s%02d.wav", surf, math.random(1, count))
end

local function BeginEnterProneTransition(ply, duration, startAt)
	if not IsValid(ply) or not ply:Alive() or ply:IW4IsProne() then return false end

	local data = GetProneData(ply)
	if HasEnterProneTransition(data) then return true end

	CacheBaseDimensions(ply)
	local startMins, startMaxs = ply:GetHull()
	local startViewOffset
	if ply.GetCurrentViewOffset then
		startViewOffset = ply:GetCurrentViewOffset()
	end
	if not startViewOffset then
		startViewOffset = IsDuckStaged(ply, data)
			and (data.baseViewOffsetDucked or data.baseViewOffset or Vector(0, 0, 28))
			or (data.baseViewOffset or Vector(0, 0, 64))
	end

	data.enterProneTransitionStartAt = startAt or CurTime()
	data.enterProneTransitionDuration = math_max(duration or CROUCH_TO_PRONE_TIME, 0.001)
	data.enterProneTransitionStartMins = CopyVector(startMins)
	data.enterProneTransitionStartMaxs = CopyVector(startMaxs)
	data.enterProneTransitionStartViewOffset = CopyVector(startViewOffset)
	data.forceDuckUntil = math_max(data.forceDuckUntil or 0,
		data.enterProneTransitionStartAt + data.enterProneTransitionDuration + FORCE_DUCK_WINDOW)
	SyncProneState(ply, data)
	if SERVER then
		ply:EmitSound(GetProneLandSound(ply), 70, math.random(96, 104), 0.45, CHAN_BODY)
	end

	return true
end

local function BeginExitProneTransition(ply, duration, startAt)
	if not IsValid(ply) or not ply:Alive() or not ply:IW4IsProne() then return false end

	local data = GetProneData(ply)
	if HasExitProneTransition(data) then return true end

	CacheBaseDimensions(ply)
	local startMins, startMaxs = ply:GetHull()
	local startViewOffset
	if ply.GetCurrentViewOffset then
		startViewOffset = ply:GetCurrentViewOffset()
	end
	if not startViewOffset then
		startViewOffset = GetProneViewOffset(ply)
	end

	data.exitProneTransitionStartAt = startAt or CurTime()
	data.exitProneTransitionDuration = math_max(duration or PRONE_TO_CROUCH_TIME, 0.001)
	data.exitProneTransitionStartMins = CopyVector(startMins)
	data.exitProneTransitionStartMaxs = CopyVector(startMaxs)
	data.exitProneTransitionStartViewOffset = CopyVector(startViewOffset)
	SyncProneState(ply, data)
	return true
end

local function TryCommitEnterProneTransition(ply, data, heldDuration, startAt)
	if not IsValid(ply) or ply:IW4IsProne() or data.duckHoldHandled then return false end
	if heldDuration < PRONE_HOLD_COMMIT_DELAY then return false end

	local transitionDuration = GetEnterProneDelay(ply, data)
	data.duckHoldHandled = true
	data.suppressDuckExitUntilReleased = true
	if not BeginEnterProneTransition(ply, transitionDuration, startAt) then return false end
	SendProneAction(ACTION_BEGIN_ENTER_PRONE, transitionDuration)
	return true
end

local function CancelEnterProneTransition(ply, keepDuck)
	if not IsValid(ply) then return false end

	local data = GetProneData(ply)
	if not HasEnterProneTransition(data) then return false end

	ClearEnterProneTransition(data)
	if keepDuck then
		ApplyDuckDimensions(ply)
	else
		RestoreBaseDimensions(ply)
	end

	SyncProneState(ply, data)
	return true
end

local function UpdateExitProneTransition(ply, currentTime)
	if not IsValid(ply) or not ply:Alive() then return false end
	currentTime = currentTime or CurTime()
	local data = GetProneData(ply)
	local startAt = data.exitProneTransitionStartAt or 0
	local duration = data.exitProneTransitionDuration or 0
	if startAt == 0 or duration <= 0 then return false end

	local frac = math_Clamp((currentTime - startAt) / duration, 0, 1)
	local proneMins = data.exitProneTransitionStartMins or GetProneHull(ply)
	local proneMaxs = data.exitProneTransitionStartMaxs or select(2, GetProneHull(ply))
	local duckMins, duckMaxs = GetBaseHull(ply, true)
	local proneViewOffset = data.exitProneTransitionStartViewOffset or GetProneViewOffset(ply)
	local duckViewOffset = data.baseViewOffsetDucked or data.baseViewOffset or Vector(0, 0, 28)
	local ef = EaseFrac(frac)
	local vf = EaseProneViewOut(frac)
	ApplyForcedDimensions(
		ply,
		LerpBetween(proneMins, duckMins, ef),
		LerpBetween(proneMaxs, duckMaxs, ef),
		LerpBetween(proneViewOffset, duckViewOffset, vf)
	)
	if frac < 1 then return true end

	data.exitProneTransitionStartAt = 0
	data.exitProneTransitionDuration = 0

	if SERVER then
		local canExit = IW4Prone.CanExitProne(ply)
		if not canExit then
			ApplyProneDimensions(ply)
			return false
		end

		IW4Prone.ExitProneToDuck(ply)
	else
		ApplyDuckDimensions(ply)
		SetProneState(ply, IW4Prone.STATE_NONE)
		data.forceDuckUntil = math_max(data.forceDuckUntil or 0, currentTime + FORCE_DUCK_WINDOW)
		data.duckToggled = true
	end

	return true
end

local function UpdateEnterProneTransition(ply, currentTime)
	if not IsValid(ply) or not ply:Alive() then return false end
	currentTime = currentTime or CurTime()
	local data = GetProneData(ply)
	local startAt = data.enterProneTransitionStartAt or 0
	local duration = data.enterProneTransitionDuration or 0
	if startAt == 0 or duration <= 0 then return false end

	local frac = math_Clamp((currentTime - startAt) / duration, 0, 1)
	local duckMins = data.enterProneTransitionStartMins or GetBaseHull(ply, true)
	local duckMaxs = data.enterProneTransitionStartMaxs or select(2, GetBaseHull(ply, true))
	local proneMins, proneMaxs = GetProneHull(ply)
	local duckViewOffset = data.enterProneTransitionStartViewOffset or data.baseViewOffsetDucked or data.baseViewOffset or Vector(0, 0, 28)
	local proneViewOffset = GetProneViewOffset(ply)
	local ef = EaseFrac(frac)
	local vf = EaseProneViewIn(frac)
	ApplyForcedDimensions(
		ply,
		LerpBetween(duckMins, proneMins, ef),
		LerpBetween(duckMaxs, proneMaxs, ef),
		LerpBetween(duckViewOffset, proneViewOffset, vf)
	)
	if frac < 1 then return true end

	data.enterProneTransitionStartAt = 0
	data.enterProneTransitionDuration = 0

	if SERVER then
		if not IW4Prone.CanEnterProne(ply) then
			ApplyDuckDimensions(ply)
			return false
		end

		IW4Prone.EnterProne(ply)
	else
		ApplyProneDimensions(ply)
		SetProneState(ply, IW4Prone.STATE_PRONE)
		data.duckHoldHandled = true
	end

	return true
end

function IW4Prone.CanUseWeapon(ply, wep)
	if not IsValid(wep) then return true end
	if wep.IW4ProneBlocked then return false end

	local allowed = hook.Run("IW4Prone_CanUseWeapon", ply, wep)
	if allowed == false then return false end

	return true
end

function IW4Prone.CanEnterProne(ply)
	if not IW4Prone.IsEnabled() or not IsValid(ply) or not ply:Alive() then
		return false
	end

	if ply:IW4IsProne() then return false end
	if ply:InVehicle() or ply:GetMoveType() ~= MOVETYPE_WALK then return false end
	if not ply:OnGround() or ply:WaterLevel() >= 1 or ply:IsFrozen() then return false end
	if not IW4Prone.CanUseWeapon(ply, ply:GetActiveWeapon()) then return false end

	if not CanFitProneBody(ply) then
		if CLIENT and IsFirstTimePredicted() and ply == LocalPlayer() then
			IW4Prone.ProneBlockedAt = RealTime()
		end
		return false
	end

	local allowed = hook.Run("IW4Prone_CanEnterProne", ply)
	if allowed == false then return false end

	return true
end

function IW4Prone.CanExitProne(ply)
	if not IsValid(ply) or not ply:Alive() then return false, false end

	local standMins, standMaxs = GetBaseHull(ply, false)
	if CanOccupyHull(ply, standMins, standMaxs) then
		return true, false
	end

	local duckMins, duckMaxs = GetBaseHull(ply, true)
	if CanOccupyHull(ply, duckMins, duckMaxs) then
		return true, true
	end

	return false, false
end

local function CanStandHere(ply)
	local standMins, standMaxs = GetBaseHull(ply, false)
	return CanOccupyHull(ply, standMins, standMaxs)
end

function IW4Prone.CanStandFromProne(ply)
	if not IsValid(ply) or not ply:Alive() then return false end
	return CanStandHere(ply)
end

function IW4Prone.EnterProne(ply)
	if not IW4Prone.CanEnterProne(ply) then return false end

	CacheBaseDimensions(ply)
	ClearEnterProneTransition(GetProneData(ply))
	ClearExitProneTransition(GetProneData(ply))
	ApplyProneDimensions(ply)
	SetProneState(ply, IW4Prone.STATE_PRONE)
	local data = GetProneData(ply)
	data.forceDuckUntil = 0
	data.duckToggled = false
	return true
end

function IW4Prone.BeginToggleToProne(ply, startAt)
	if not IW4Prone.CanEnterProne(ply) then return false end

	local enterDelay = GetEnterProneDelay(ply)
	CancelStanceSequence(ply)
	return BeginEnterProneTransition(ply, enterDelay, startAt)
end

function IW4Prone.BeginToggleToDuck(ply, startAt)
	local canExit = IW4Prone.CanExitProne(ply)
	if not canExit then return false end

	local data, token = BeginStanceSequence(ply)
	data.duckToggled = true
	data.forceDuckUntil = math_max(data.forceDuckUntil or 0, CurTime() + PRONE_TO_CROUCH_TIME + FORCE_DUCK_WINDOW)
	data.duckPressedAt = 0
	data.duckHoldHandled = true
	data.suppressProneEnterUntilReleased = true

	local started = BeginExitProneTransition(ply, PRONE_TO_CROUCH_TIME, startAt)
	if started then
		QueueStanceSequenceStep(ply, token, PRONE_TO_CROUCH_TIME + 0.03, function(seqPly)
			local seqData = GetProneData(seqPly)
			if IW4Prone.IsProne(seqPly) or HasExitProneTransition(seqData) then
				IW4Prone.ExitProneToDuck(seqPly)
			end
		end, startAt)
	end

	return started
end

function IW4Prone.ExitProne(ply, stayDucked)
	local canExit, forceDuck = IW4Prone.CanExitProne(ply)
	if not canExit then return false end

	ClearEnterProneTransition(GetProneData(ply))
	ClearExitProneTransition(GetProneData(ply))
	RestoreBaseDimensions(ply)
	SetProneState(ply, IW4Prone.STATE_NONE)
	local data = GetProneData(ply)
	local shouldDuck = stayDucked or forceDuck
	data.forceDuckUntil = shouldDuck and (CurTime() + FORCE_DUCK_WINDOW) or 0
	data.duckToggled = shouldDuck
	return true
end

function IW4Prone.ExitProneToDuck(ply)
	local canExit = IW4Prone.CanExitProne(ply)
	if not canExit then return false end

	ClearEnterProneTransition(GetProneData(ply))
	ClearExitProneTransition(GetProneData(ply))
	ApplyDuckDimensions(ply)
	SetProneState(ply, IW4Prone.STATE_NONE)
	local data = GetProneData(ply)
	data.forceDuckUntil = math_max(data.forceDuckUntil or 0, CurTime() + FORCE_DUCK_WINDOW)
	data.duckToggled = true
	return true
end

function IW4Prone.BeginToggleToStand(ply, startAt)
	local canExit = IW4Prone.CanExitProne(ply)
	if not canExit then return false end

	local totalDelay = GetProneToStandDelay()
	local data, token = BeginStanceSequence(ply)
	data.duckToggled = true
	data.forceDuckUntil = math_max(data.forceDuckUntil or 0, (startAt or CurTime()) + totalDelay + 0.02)
	BeginExitProneTransition(ply, PRONE_TO_CROUCH_TIME, startAt)
	QueueStanceSequenceStep(ply, token, totalDelay, function(seqPly, seqData)
		if IW4Prone.IsProne(seqPly) then return end
		if not IW4Prone.CanStandFromProne(seqPly) then return end
		seqData.forceDuckUntil = 0
		seqData.duckToggled = false
	end, startAt)
	return true
end

function IW4Prone.ExitProneToStand(ply)
	if not IW4Prone.IsProne(ply) or not IW4Prone.CanStandFromProne(ply) then return false end

	ClearEnterProneTransition(GetProneData(ply))
	ClearExitProneTransition(GetProneData(ply))
	RestoreBaseDimensions(ply)
	SetProneState(ply, IW4Prone.STATE_NONE)
	local data = GetProneData(ply)
	data.forceDuckUntil = 0
	data.duckToggled = false
	return true
end

function IW4Prone.TryDuckExit(ply, startAt)
	if not IsValid(ply) or not ply:Alive() or not IW4Prone.IsProne(ply) then return false end

	if HasExitProneTransition(GetProneData(ply)) then return false end

	local canExit = IW4Prone.CanExitProne(ply)
	if not canExit then return false end

	if SERVER then
		CancelStanceSequence(ply)
		return IW4Prone.BeginToggleToDuck(ply, startAt)
	end

	CancelStanceSequence(ply)
	if not IW4Prone.BeginToggleToDuck(ply, startAt) then return false end
	SendProneAction(ACTION_EXIT_PRONE_DUCK)
	return true
end

function IW4Prone.TrySprintCancel(ply, startAt)
	local data = GetProneData(ply)
	if not IsValid(ply) or not ply:Alive() then return false end

	if IW4Prone.IsProne(ply) then
		local canExit = IW4Prone.CanExitProne(ply)
		if not canExit then return false end

		if SERVER then
			CancelStanceSequence(ply)
			IW4Prone.BeginToggleToStand(ply, startAt)
			return false
		end

		IW4Prone.BeginToggleToStand(ply, startAt)
		SendProneAction(ACTION_EXIT_PRONE_STAND)
		return false
	end

	if not data.duckToggled then return false end
	if not IW4Prone.CanStandFromProne(ply) then return false end

	CancelStanceSequence(ply)
	data.forceDuckUntil = 0
	data.duckToggled = false

	if CLIENT then
		SendProneAction(ACTION_SET_DUCK_TOGGLED, false)
	end

	return true
end

function IW4Prone.TryJumpStand(ply, startAt)
	if not IsValid(ply) or not ply:Alive() or not IW4Prone.IsProne(ply) then return false end
	local canExit, forceDuck = IW4Prone.CanExitProne(ply)
	if not canExit then return false end

	local canStand = not forceDuck and IW4Prone.CanStandFromProne(ply)
	if not canStand then
		if SERVER then
			CancelStanceSequence(ply)
			return IW4Prone.BeginToggleToDuck(ply, startAt)
		end

		CancelStanceSequence(ply)
		if not IW4Prone.BeginToggleToDuck(ply, startAt) then return false end
		SendProneAction(ACTION_EXIT_PRONE_DUCK)
		return true
	end

	local standDelay = GetProneToStandDelay()
	if SERVER then
		local data = GetProneData(ply)
		data.jumpSuppressUntil = (startAt or CurTime()) + standDelay + 0.1
		return IW4Prone.BeginToggleToStand(ply, startAt)
	end

	local data = GetProneData(ply)
	if not IW4Prone.BeginToggleToStand(ply, startAt) then return false end
	data.jumpSuppressUntil = (startAt or CurTime()) + standDelay + 0.1
	SendProneAction(ACTION_PRONE_JUMP_EXIT)
	return true
end

function IW4Prone.ToggleProne(ply)
	if IW4Prone.IsProne(ply) then
		return IW4Prone.ExitProne(ply)
	end

	return IW4Prone.EnterProne(ply)
end

function IW4Prone.ResetProne(ply)
	if not IsValid(ply) then return end

	RestoreBaseDimensions(ply)
	SetProneState(ply, IW4Prone.STATE_NONE)
	local data = GetProneData(ply)
	data.sequenceToken = (data.sequenceToken or 0) + 1
	data.forceDuckUntil = 0
	data.duckToggled = false
	data.duckDimensionsForced = false
	data.duckPressedAt = 0
	data.duckWasDown = false
	data.jumpWasDown = false
	data.jumpSuppressUntil = 0
	data.duckHoldHandled = false
	data.suppressDuckExitUntilReleased = false
	data.suppressProneEnterUntilReleased = false
	data.duckTapToggledOn = false
	ClearQueuedStanceStep(data)
	ClearEnterProneTransition(data)
	ClearExitProneTransition(data)
	if ply:Alive() and not CanStandHere(ply) then
		ApplyDuckDimensions(ply)
		data.forceDuckUntil = CurTime() + FORCE_DUCK_WINDOW
	end

	if SERVER then
		ply:SetNW2Bool("IW4Prone", false)
	end
	SyncProneState(ply, data)
	return true
end

local function ScheduleBaseCache(ply)
	if not SERVER then return end

	timer_Simple(0, function()
		if IsValid(ply) and not ply:IW4IsProne() then
			CacheBaseDimensions(ply)
		end
	end)
	timer_Simple(0.05, function()
		if IsValid(ply) and not ply:IW4IsProne() then
			CacheBaseDimensions(ply)
		end
	end)
end

if CLIENT then
	concommand.Add("iw4_prone_toggle", function()
		if not IW4Prone.IsEnabled() then return end
		local ply = LocalPlayer()
		if not IsValid(ply) or not ply:Alive() then return end

		local data = GetProneData(ply)
		local ct = CurTime()
		if ct < (data.nextToggleAt or 0) then return end
		data.nextToggleAt = ct + PRONE_TOGGLE_COOLDOWN

		if HasEnterProneTransition(data, ct) then
			CancelStanceSequence(ply)
			CancelEnterProneTransition(ply, true)
		elseif IW4Prone.IsProne(ply) then
			if not HasExitProneTransition(data, ct) then
				IW4Prone.BeginToggleToStand(ply)
			end
		else
			data.duckHoldHandled = true
			BeginEnterProneTransition(ply, GetEnterProneDelay(ply, data))
		end

		SendProneAction(ACTION_TOGGLE_PRONE)
	end, nil, "Toggle IW4 prone")
	local proneWasAlive = true
	local proneLastDeaths = 0
	local proneMismatchSince = 0
	hook.Add("Think", "IW4Prone_ClientLifeReset", function()
		local ply = LocalPlayer()
		if not IsValid(ply) then return end

		local alive = ply:Alive()
		local deaths = ply:Deaths() or 0
		if alive ~= proneWasAlive or deaths ~= proneLastDeaths then
			proneWasAlive = alive
			proneLastDeaths = deaths
			proneMismatchSince = 0
			IW4Prone.ResetProne(ply)
			return
		end

		if not alive then return end

		local data = GetProneData(ply)
		local predicted = data.state or IW4Prone.STATE_NONE
		local authoritative = ply:GetNW2Int("IW4ProneState", IW4Prone.STATE_NONE)
		if predicted == authoritative
			or HasEnterProneTransition(data)
			or HasExitProneTransition(data)
			or data.queuedStanceStepCallback ~= nil
			or HasRemoteTransitionWindow(ply, "IW4ProneEnterStart", "IW4ProneEnterDuration")
			or HasRemoteTransitionWindow(ply, "IW4ProneExitStart", "IW4ProneExitDuration") then
			proneMismatchSince = 0
			return
		end

		local ct = CurTime()
		if proneMismatchSince == 0 then
			proneMismatchSince = ct
			return
		end

		if ct - proneMismatchSince < 0.5 then return end
		proneMismatchSince = 0

		if authoritative == IW4Prone.STATE_PRONE then
			ApplyProneDimensions(ply)
			SetProneState(ply, IW4Prone.STATE_PRONE)
		else
			IW4Prone.ResetProne(ply)
		end
	end)
else
	net.Receive(NET_PRONE_TOGGLE, function(_, ply)
		if not IsValid(ply) or not ply:Alive() then return end

		local action = net.ReadUInt(3)
		local data = GetProneData(ply)
		local compensatedStartAt = GetNetCompensatedStartAt(ply)
		if action == ACTION_SET_DUCK_TOGGLED then
			CancelStanceSequence(ply)
			local enabled = net.ReadBool()
			CancelEnterProneTransition(ply, enabled)
			ClearExitProneTransition(data)
			data.duckToggled = enabled
			data.forceDuckUntil = enabled and (CurTime() + FORCE_DUCK_WINDOW) or 0
			SyncProneState(ply, data)
			return
		end

		if action == ACTION_BEGIN_ENTER_PRONE then
			CancelStanceSequence(ply)
			ClearExitProneTransition(data)
			BeginEnterProneTransition(ply, net.ReadFloat(), compensatedStartAt)
			SyncProneState(ply, data)
			return
		end

		if action == ACTION_CANCEL_ENTER_PRONE then
			CancelEnterProneTransition(ply, true)
			SyncProneState(ply, data)
			return
		end

		if action == ACTION_TOGGLE_PRONE then
			local ct = CurTime()
			if ct < data.nextToggleAt then return end
			data.nextToggleAt = ct + PRONE_TOGGLE_COOLDOWN

			if HasEnterProneTransition(data, ct) then
				CancelStanceSequence(ply)
				CancelEnterProneTransition(ply, true)
			elseif IW4Prone.IsProne(ply) then
				if not HasExitProneTransition(data, ct) then
					IW4Prone.BeginToggleToStand(ply, compensatedStartAt)
				end
			else
				IW4Prone.BeginToggleToProne(ply, compensatedStartAt)
			end

			SyncProneState(ply, data)
			return
		end

		if action == ACTION_EXIT_PRONE_DUCK then
			CancelStanceSequence(ply)
			CancelEnterProneTransition(ply, true)
			IW4Prone.BeginToggleToDuck(ply, compensatedStartAt)
		elseif action == ACTION_EXIT_PRONE_STAND then
			CancelStanceSequence(ply)
			CancelEnterProneTransition(ply, false)
			IW4Prone.BeginToggleToStand(ply, compensatedStartAt)
		elseif action == ACTION_PRONE_JUMP_EXIT then
			CancelEnterProneTransition(ply, false)
			data.jumpSuppressUntil = compensatedStartAt + GetProneToStandDelay() + 0.1
			IW4Prone.BeginToggleToStand(ply, compensatedStartAt)
		end

		SyncProneState(ply, data)
	end)
end

hook.Add("StartCommand", "IW4Prone_StartCommand", function(ply, cmd)
	if not IsValid(ply) then return end

	local data = GetProneData(ply)
	local ct = GetCommandTime(cmd)
	ProcessQueuedStanceStep(ply, data, ct)
	local duckDown = cmd:KeyDown(IN_DUCK)
	local jumpDown = cmd:KeyDown(IN_JUMP)
	local rawDuckDown = duckDown
	local rawJumpDown = jumpDown
	local shiftDown = cmd:KeyDown(IN_SPEED)
	local attack2Down = cmd:KeyDown(IN_ATTACK2)
	local attack2RawDown = attack2Down
	local forwardDown = cmd:KeyDown(IN_FORWARD)
	local backDown = cmd:KeyDown(IN_BACK)
	local moveLeftDown = cmd:KeyDown(IN_MOVELEFT)
	local moveRightDown = cmd:KeyDown(IN_MOVERIGHT)
	local enabled = IW4Prone.IsEnabled()
	if data.jumpSuppressUntil > ct then
		cmd:SetButtons(bit_band(cmd:GetButtons(), bit_bnot(IN_JUMP)))
		cmd:RemoveKey(IN_JUMP)
		jumpDown = false
	elseif data.jumpSuppressUntil ~= 0 then
		data.jumpSuppressUntil = 0
	end

	if not ply:Alive() or not enabled then
		if SERVER and data.duckDimensionsForced and not ply:IW4IsProne() then
			RestoreBaseDimensions(ply)
		end
		data.sequenceToken = (data.sequenceToken or 0) + 1
		data.forceDuckUntil = 0
		data.duckToggled = false
		data.duckDimensionsForced = false
		data.duckWasDown = rawDuckDown
		data.jumpWasDown = rawJumpDown
		data.jumpSuppressUntil = 0
		data.duckTapToggledOn = false
		data.suppressDuckExitUntilReleased = false
		data.suppressProneEnterUntilReleased = false
		CancelEnterProneTransition(ply, false)
		ClearExitProneTransition(data)
		data.proneADSMoveBreak = false
		data.proneFireLockUntil = 0
		data.proneWantsLowered = false
		ApplyProneWeaponLowering(ply, cmd, data)
		UpdateProneInputState(data, attack2RawDown, forwardDown, backDown, moveLeftDown, moveRightDown)
		if not duckDown then
			data.duckPressedAt = 0
			data.duckHoldHandled = false
		end
		SyncProneState(ply, data)
		return
	end

	if IW4Mantle and IW4Mantle.IsMantling and IW4Mantle.IsMantling(ply) then
		data.duckWasDown = duckDown
		data.jumpWasDown = false
		data.proneADSMoveBreak = false
		data.proneFireLockUntil = 0
		data.proneWantsLowered = false
		ApplyProneWeaponLowering(ply, cmd, data)
		UpdateProneInputState(data, attack2RawDown, forwardDown, backDown, moveLeftDown, moveRightDown)
		SyncProneState(ply, data)
		return
	end

	if ply:IW4IsProne() then
		UpdateProneBodyYaw(ply, data, cmd)
		if not rawDuckDown and data.suppressDuckExitUntilReleased then
			data.suppressDuckExitUntilReleased = false
		end

		if rawJumpDown and not data.jumpWasDown and IW4Prone.TryJumpStand(ply, ct) then
			cmd:SetButtons(bit_band(cmd:GetButtons(), bit_bnot(IN_JUMP)))
			cmd:RemoveKey(IN_JUMP)
			jumpDown = false
		elseif rawDuckDown and not data.duckWasDown and not data.suppressDuckExitUntilReleased and IW4Prone.TryDuckExit(ply, ct) then
			cmd:SetButtons(bit_band(cmd:GetButtons(), bit_bnot(IN_DUCK)))
			cmd:RemoveKey(IN_DUCK)
			duckDown = false
		end
	end

	if CLIENT then
		if data.suppressProneEnterUntilReleased then
			if not rawDuckDown then
				data.suppressProneEnterUntilReleased = false
				data.duckPressedAt = 0
				data.duckHoldHandled = false
				data.duckTapToggledOn = false
			end
		elseif duckDown and not data.duckWasDown then
			data.duckPressedAt = ct
			data.duckHoldHandled = false

			if not ply:IW4IsProne() and not data.duckToggled and not ply:Crouching()
				and not HasEnterProneTransition(data, ct) then
				data.duckToggled = true
				data.forceDuckUntil = ct + FORCE_DUCK_WINDOW
				data.duckTapToggledOn = true
				SendProneAction(ACTION_SET_DUCK_TOGGLED, true)
			else
				data.duckTapToggledOn = false
			end
		elseif duckDown and data.duckWasDown and not HasEnterProneTransition(data, ct) and not ply:IW4IsProne() then
			TryCommitEnterProneTransition(ply, data, ct - data.duckPressedAt, ct)
		elseif not duckDown and data.duckWasDown then
			if HasEnterProneTransition(data, ct) and not data.duckHoldHandled then
				CancelEnterProneTransition(ply, true)
				SendProneAction(ACTION_CANCEL_ENTER_PRONE)
			end

			if not data.duckHoldHandled and not data.duckTapToggledOn and not ply:IW4IsProne() then
				data.duckToggled = false
				data.forceDuckUntil = 0
				SendProneAction(ACTION_SET_DUCK_TOGGLED, false)
			end

			data.duckPressedAt = 0
			data.duckHoldHandled = false
			data.duckTapToggledOn = false
		end

		data.duckWasDown = rawDuckDown
		if jumpDown and not data.jumpWasDown and IW4Prone.TryJumpStand(ply, ct) then
			jumpDown = false
		end
		data.jumpWasDown = rawJumpDown
		if not ply:IW4IsProne() and data.duckToggled and data.forceDuckUntil <= ct and shiftDown and not duckDown and IW4Prone.CanStandFromProne(ply) then
			data.forceDuckUntil = 0
			data.duckToggled = false
			SendProneAction(ACTION_SET_DUCK_TOGGLED, false)
		end
	end

	if SERVER then
		data.duckWasDown = rawDuckDown
		data.jumpWasDown = rawJumpDown
	end

	if ply:IW4IsProne() then
		local proneMoveInput = HasProneMovementInput(cmd)
		local proneMovePressed = HasProneMovementPress(data, forwardDown, backDown, moveLeftDown, moveRightDown)
		local proneFireLocked = UpdateProneFireLock(ply, data, cmd, ct)
		local wep = ply:GetActiveWeapon()
		local canADS = IsValid(wep) and wep.IsTFAWeapon and wep.GetIronSights and wep.SetIronSightsRaw
		local isADS = canADS and wep:GetIronSights() or false

		if canADS then
			if not attack2Down then
				data.proneADSMoveBreak = false
			elseif data.proneADSMoveBreak and (proneMoveInput or forwardDown or backDown or moveLeftDown or moveRightDown) then
				cmd:SetButtons(bit_band(cmd:GetButtons(), bit_bnot(IN_ATTACK2)))
				cmd:RemoveKey(IN_ATTACK2)
				attack2Down = false
			else
				if data.proneADSMoveBreak then
					data.proneADSMoveBreak = false
				end

				if proneMovePressed and data.attack2WasDown then
					data.proneADSMoveBreak = true
					if isADS then
						wep:SetIronSightsRaw(false)
					end

					cmd:SetButtons(bit_band(cmd:GetButtons(), bit_bnot(IN_ATTACK2)))
					cmd:RemoveKey(IN_ATTACK2)
					attack2Down = false
				elseif attack2Down then
					ClearProneMovement(cmd)
					proneMoveInput = false
				end
			end
		else
			data.proneADSMoveBreak = false
		end

		data.proneWantsLowered = proneMoveInput and not proneFireLocked and not attack2Down

		if proneFireLocked then
			ClearProneMovement(cmd)
		end
	else
		data.proneADSMoveBreak = false
		data.proneFireLockUntil = 0
		data.proneWantsLowered = false
	end

	local standBlocked = not ply:IW4IsProne()
		and (data.duckDimensionsForced or ply:Crouching())
		and not CanStandHere(ply)
	if not ply:IW4IsProne() and (standBlocked or data.forceDuckUntil > ct or data.duckToggled or HasEnterProneTransition(data, ct)) then
		cmd:SetButtons(bit_bor(cmd:GetButtons(), IN_DUCK))
	end

	if not ply:IW4IsProne() and data.duckDimensionsForced then
		local keepDuckDimensions = standBlocked or duckDown or data.duckToggled or data.forceDuckUntil > ct or ply:Crouching() or HasEnterProneTransition(data, ct)
		if not keepDuckDimensions then
			RestoreBaseDimensions(ply)
		end
	end

	if not ply:IW4IsProne() then
		data.proneBodyYaw = nil
		UpdateProneInputState(data, attack2RawDown, forwardDown, backDown, moveLeftDown, moveRightDown)
		SyncProneState(ply, data)
		return
	end

	if HasExitProneTransition(data, ct) and (data.duckToggled or data.forceDuckUntil > ct) then
		cmd:SetButtons(bit_bor(cmd:GetButtons(), IN_DUCK))
		cmd:SetButtons(bit_band(cmd:GetButtons(), bit_bnot(IN_JUMP)))
		cmd:RemoveKey(IN_JUMP)
	else
		cmd:SetButtons(bit_band(cmd:GetButtons(), bit_bnot(IN_DUCK + IN_JUMP)))
		cmd:RemoveKey(IN_DUCK)
		cmd:RemoveKey(IN_JUMP)
	end
	UpdateProneInputState(data, attack2RawDown, forwardDown, backDown, moveLeftDown, moveRightDown)
	SyncProneState(ply, data)
end)
hook.Add("SetupMove", "IW4Prone_SetupMove", function(ply, mv, cmd)
	if not IsValid(ply) then return end

	local data = GetProneData(ply)
	local ct = GetCommandTime(cmd)
	ProcessQueuedStanceStep(ply, data, ct)
	local enteringProne = UpdateEnterProneTransition(ply, ct)
	local exitingProne = UpdateExitProneTransition(ply, ct)
	if not ply:Alive() then
		ApplyProneWeaponLowering(ply, cmd, data)
		SyncProneState(ply, data)
		return
	end

	if enteringProne then
		ApplyProneWeaponLowering(ply, cmd, data)
		SyncProneState(ply, data)
		return
	end

	if not ply:IW4IsProne() then
		ApplyProneWeaponLowering(ply, cmd, data)
		SyncProneState(ply, data)
		return
	end

	if exitingProne and not ply:IW4IsProne() then
		ApplyProneWeaponLowering(ply, cmd, data)
		SyncProneState(ply, data)
		return
	end

	if SERVER then
		local moveType = ply:GetMoveType()
		SyncProneState(ply, data)
		if not IW4Prone.IsEnabled() then
			IW4Prone.ResetProne(ply)
			return
		end

		if moveType == MOVETYPE_LADDER then
			if not IW4Prone.ExitProne(ply) then
				IW4Prone.ResetProne(ply)
			end
			return
		end

		if moveType ~= MOVETYPE_WALK or ply:InVehicle() or ply:WaterLevel() >= 1 then
			IW4Prone.ResetProne(ply)
			return
		end
	end

	local maxSpeed = IW4Prone.GetSpeed(ply)
	mv:SetMaxSpeed(math.min(mv:GetMaxSpeed(), maxSpeed))
	mv:SetMaxClientSpeed(math.min(mv:GetMaxClientSpeed(), maxSpeed))
	local vel = mv:GetVelocity()
	local speed2D = vel:Length2D()
	if speed2D > maxSpeed then
		local scale = maxSpeed / speed2D
		vel.x = vel.x * scale
		vel.y = vel.y * scale
		mv:SetVelocity(vel)
	end

	ApplyProneWeaponLowering(ply, cmd, data)
end)
if SERVER then
	hook.Add("PlayerSpawn", "IW4Prone_PlayerSpawn", function(ply)
		IW4Prone.ResetProne(ply)
		ScheduleBaseCache(ply)
	end)
	hook.Add("PlayerDeath", "IW4Prone_PlayerDeath", function(ply)
		IW4Prone.ResetProne(ply)
	end)
	hook.Add("PlayerSilentDeath", "IW4Prone_PlayerSilentDeath", function(ply)
		IW4Prone.ResetProne(ply)
	end)
	hook.Add("PlayerDisconnected", "IW4Prone_PlayerDisconnected", function(ply)
		proneData[ply:EntIndex()] = nil
	end)
	hook.Add("PlayerNoClip", "IW4Prone_PlayerNoClip", function(ply, desired)
		if desired and ply:IW4IsProne() then
			IW4Prone.ResetProne(ply)
		end
	end)
	hook.Add("CanPlayerEnterVehicle", "IW4Prone_CanPlayerEnterVehicle", function(ply)
		if not ply:IW4IsProne() then return end
		if not IW4Prone.ExitProne(ply) then return false end
	end)
else
	hook.Add("EntityRemoved", "IW4Prone_ClientCleanup", function(ent)
		if ent:IsPlayer() then
			proneData[ent:EntIndex()] = nil
		end
	end)
end
