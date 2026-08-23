if SERVER then
    AddCSLuaFile()
end

IW4Sprint = IW4Sprint or {}

local NET_SPRINT_STATE = "IW4Sprint_State"

if SERVER then
    util.AddNetworkString(NET_SPRINT_STATE)
end

local PLAYER = FindMetaTable("Player")
local CurTime   = CurTime
local FrameTime = FrameTime
local IsValid   = IsValid
local bit_bor   = bit.bor
local math_abs  = math.abs
local math_Clamp = math.Clamp
local math_max  = math.max
local math_min  = math.min
local string_find = string.find
local string_lower = string.lower

local cv_enabled, cv_stamina

local function GetConVarBool(name, defaultValue)
    if IW4Config and IW4Config.IsServerEditableConVar and IW4Config.IsServerEditableConVar(name) and IW4Config.GetServerBool then
        return IW4Config.GetServerBool(name, defaultValue)
    end

    local conVar = GetConVar(name)
    if not conVar then return defaultValue and true or false end
    return conVar:GetBool()
end

local function IsIW4Enabled()
    return GetConVarBool("iw4_enabled", true)
end

local SPRINT_DURATION = 4
local SPRINT_REGEN_DELAY = 0
local SPRINT_REGEN_RATE = 0.333
local SPRINT_DRAIN_RATE = 1 / SPRINT_DURATION
local SPRINT_MIN_STAMINA = 1 / SPRINT_DURATION
local SPRINT_EXHAUST_COMPAT_GRACE = 0.25
local PRONE_SPRINT_QUEUE_GRACE = 0.15

local MELEE_HOLD_TYPES = {
    knife = true,
    melee = true,
    melee2 = true,
    fist = true,
}

local meleeClassCache = {}

local sprintData = {}

local function GetSprintEntry(ply)
    local idx = ply:EntIndex()
    if not sprintData[idx] then
        sprintData[idx] = {
            stamina = 1,
            lastSprintTime = 0,
            sprintActive = false,
            shiftWasDown = false,
            attack2WasDown = false,
            suppressADSUntilRelease = false,
            wasSprinting = false,
            queuedStandSprintUntil = 0,
            exhaustedCompatUntil = 0,
            wasMantling = false,
            resumeAfterMantle = false,
        }
    end
    return sprintData[idx]
end

local function LowerText(value)
    if value == nil then return "" end
    return string_lower(tostring(value))
end

local function GetWeaponClassName(wep)
    if not IsValid(wep) or not wep.GetClass then return "" end
    return wep:GetClass() or ""
end

local function GetWeaponHoldType(wep)
    if not IsValid(wep) then return "" end

    if wep.GetHoldType then
        local holdType = wep:GetHoldType()
        if holdType and holdType ~= "" then
            return LowerText(holdType)
        end
    end

    return LowerText(wep.DefaultHoldType or wep.HoldType)
end

local function IsMeleeSprintGateWeapon(wep)
    if not IsValid(wep) then return false end
    if wep.IsMelee == true or wep.IsKnife == true then return true end

    local className = GetWeaponClassName(wep)
    local cached = meleeClassCache[className]
    if cached ~= nil then return cached end

    local holdType = GetWeaponHoldType(wep)
    if MELEE_HOLD_TYPES[holdType] then
        meleeClassCache[className] = true
        return true
    end

    if CoD_Loadout and CoD_Loadout.IsMeleeClass and CoD_Loadout.IsMeleeClass(className) then
        meleeClassCache[className] = true
        return true
    end

    local stored = weapons and weapons.GetStored and weapons.GetStored(className)
    if istable(stored) and (stored.IsMelee == true or stored.IsKnife == true or MELEE_HOLD_TYPES[LowerText(stored.HoldType or stored.DefaultHoldType)]) then
        meleeClassCache[className] = true
        return true
    end

    local categoryText = LowerText(tostring(wep.SubCategory or "") .. " " .. tostring(wep.Category or "") .. " " .. tostring(wep.Type or ""))
    if string_find(categoryText, "melee", 1, true) or string_find(categoryText, "knife", 1, true) then
        meleeClassCache[className] = true
        return true
    end

    local lowerClass = LowerText(className)
    local isMelee = string_find(lowerClass, "melee", 1, true)
        or string_find(lowerClass, "knife", 1, true)
        or string_find(lowerClass, "riotshield", 1, true)
        or string_find(lowerClass, "riot_shield", 1, true)
    meleeClassCache[className] = isMelee and true or false
    return meleeClassCache[className]
end

local function ShouldUsePredictedSprintState(ply)
    if SERVER then return true end
    local localPly = LocalPlayer()
    return IsValid(localPly) and ply == localPly
end

local function HasUnlimitedSprint(ply)
    return IsValid(ply) and ply:GetNWBool("CoD_Marathon", false) or false
end

local function SyncSprintState(ply, data)
    if not SERVER or not IsValid(ply) then return end

    local ct = CurTime()
    local stamina = HasUnlimitedSprint(ply) and 1 or math_Clamp(data and data.stamina or 1, 0, 1)
    local sprintActive = data and data.sprintActive and true or false
    local queuedStandSprint = data and (data.queuedStandSprintUntil or 0) > ct or false
    local exhaustedCompatUntil = data and data.exhaustedCompatUntil or 0

    if ply:GetNW2Bool("IW4SprintActive", false) ~= sprintActive then
        ply:SetNW2Bool("IW4SprintActive", sprintActive)
    end

    if math_abs(ply:GetNW2Float("IW4SprintStamina", 1) - stamina) > 0.0005 then
        ply:SetNW2Float("IW4SprintStamina", stamina)
    end

    if ply:GetNW2Bool("IW4SprintQueued", false) ~= queuedStandSprint then
        ply:SetNW2Bool("IW4SprintQueued", queuedStandSprint)
    end

    if math_abs(ply:GetNW2Float("IW4SprintCompatUntil", 0) - exhaustedCompatUntil) > 0.0005 then
        ply:SetNW2Float("IW4SprintCompatUntil", exhaustedCompatUntil)
    end

    if data then
        local forceNet = data.forceSprintSync
        local staminaDelta = math_abs((data.lastNetStamina or 1) - stamina)
        local stateChanged = data.lastNetActive ~= sprintActive
            or data.lastNetQueued ~= queuedStandSprint
            or math_abs((data.lastNetCompatUntil or 0) - exhaustedCompatUntil) > 0.0005

        if forceNet or stateChanged or staminaDelta >= 0.015 or ct >= (data.nextSprintNetAt or 0) then
            net.Start(NET_SPRINT_STATE)
                net.WriteBool(sprintActive)
                net.WriteFloat(stamina)
                net.WriteFloat(math_max(0, (data.queuedStandSprintUntil or 0) - ct))
                net.WriteFloat(math_max(0, exhaustedCompatUntil - ct))
                net.WriteFloat(math_max(0, ct - (data.lastSprintTime or 0)))
            net.Send(ply)
            data.forceSprintSync = false
            data.lastNetActive = sprintActive
            data.lastNetStamina = stamina
            data.lastNetQueued = queuedStandSprint
            data.lastNetCompatUntil = exhaustedCompatUntil
            data.nextSprintNetAt = ct + 0.10
        end
    end
end

if CLIENT then
    net.Receive(NET_SPRINT_STATE, function()
        local ply = LocalPlayer()
        if not IsValid(ply) then return end

        local data = GetSprintEntry(ply)
        local ct = CurTime()
        local sprintActive = net.ReadBool()
        local stamina = net.ReadFloat()
        local queuedRemaining = net.ReadFloat()
        local compatRemaining = net.ReadFloat()
        local lastSprintAge = net.ReadFloat()
        data.sprintActive = sprintActive
        data.stamina = math_Clamp(stamina, 0, 1)
        data.queuedStandSprintUntil = queuedRemaining > 0 and (ct + queuedRemaining) or 0
        data.exhaustedCompatUntil = compatRemaining > 0 and (ct + compatRemaining) or 0
        data.lastSprintTime = ct - math_max(0, lastSprintAge)
        data.wasSprinting = sprintActive

    end)
end

function IW4Sprint.IsActive(ply)
    if not IsValid(ply) then return false end

    if ShouldUsePredictedSprintState(ply) then
        return GetSprintEntry(ply).sprintActive and true or false
    end

    return ply:GetNW2Bool("IW4SprintActive", false)
end

function IW4Sprint.GetStamina(ply)
    if not IsValid(ply) then return 0 end
    if HasUnlimitedSprint(ply) then return 1 end
    if ShouldUsePredictedSprintState(ply) then
        return math_Clamp(GetSprintEntry(ply).stamina or 0, 0, 1)
    end

    return math_Clamp(ply:GetNW2Float("IW4SprintStamina", 1), 0, 1)
end

function IW4Sprint.IsQueuedStandSprint(ply)
    if not IsValid(ply) then return false end
    if ShouldUsePredictedSprintState(ply) then
        return (GetSprintEntry(ply).queuedStandSprintUntil or 0) > CurTime()
    end

    return ply:GetNW2Bool("IW4SprintQueued", false)
end

function IW4Sprint.IsExhaustionCompatActive(ply)
    if not IsValid(ply) then return false end
    if ShouldUsePredictedSprintState(ply) then
        return (GetSprintEntry(ply).exhaustedCompatUntil or 0) > CurTime()
    end

    return ply:GetNW2Float("IW4SprintCompatUntil", 0) > CurTime()
end

function IW4Sprint.GetState(ply)
    return {
        active = IW4Sprint.IsActive(ply),
        stamina = IW4Sprint.GetStamina(ply),
        queuedStandSprint = IW4Sprint.IsQueuedStandSprint(ply),
        exhaustionCompat = IW4Sprint.IsExhaustionCompatActive(ply),
    }
end

function PLAYER:IW4IsSprintActive()
    return IW4Sprint.IsActive(self)
end

function PLAYER:IW4GetSprintStamina()
    return IW4Sprint.GetStamina(self)
end

if PLAYER.IsSprinting and not PLAYER.IW4OrigIsSprinting then
    PLAYER.IW4OrigIsSprinting = PLAYER.IsSprinting

    function PLAYER:IsSprinting()
        if IsValid(self) and IsIW4Enabled() then
            return IW4Sprint.IsActive(self)
        end

        return self:IW4OrigIsSprinting()
    end
end

hook.Add("PlayerDisconnected", "CoD_Sprint_Cleanup", function(ply)
    sprintData[ply:EntIndex()] = nil
end)
hook.Add("PlayerSpawn", "CoD_Sprint_Reset", function(ply)
    local data = GetSprintEntry(ply)
    data.stamina = 1
    data.lastSprintTime = 0
    data.sprintActive = false
    data.shiftWasDown = false
    data.attack2WasDown = false
    data.suppressADSUntilRelease = false
    data.wasSprinting = false
    data.queuedStandSprintUntil = 0
    data.exhaustedCompatUntil = 0
    data.wasMantling = false
    data.resumeAfterMantle = false
    data.forceSprintSync = true
    SyncSprintState(ply, data)
end)
local function IsWeaponBaseSprintKeyHeld(owner)
    if not IsValid(owner) or not owner:IsPlayer() then return false end

    if not IsIW4Enabled() then return owner:KeyDown(IN_SPEED) end

    local sprintActive = IW4Sprint.IsActive(owner)
    local exhaustionCompat = IW4Sprint.IsExhaustionCompatActive(owner)
    if not sprintActive and not exhaustionCompat then return false end

    if not owner:OnGround() then return false end
    if owner:Crouching() then return false end

    local moveType = owner:GetMoveType()
    if moveType == MOVETYPE_LADDER or moveType == MOVETYPE_NOCLIP then
        return false
    end

    return true
end

local function ShouldUseWeaponBaseSprintCompat(owner)
    if not IsWeaponBaseSprintKeyHeld(owner) then return false end
    if not owner:KeyDown(IN_FORWARD + IN_BACK + IN_MOVELEFT + IN_MOVERIGHT) then
        return false
    end

    return true
end

local function BypassSprintForNoclip(ply, cmd, data, ct, dt)
    if ply:GetMoveType() ~= MOVETYPE_NOCLIP then return false end

    data.shiftWasDown = cmd:KeyDown(IN_SPEED)
    data.attack2WasDown = cmd:KeyDown(IN_ATTACK2)
    if data.sprintActive or data.queuedStandSprintUntil ~= 0 or data.exhaustedCompatUntil ~= 0 or data.wasSprinting then
        if data.wasSprinting then
            data.lastSprintTime = ct
        end

        data.sprintActive = false
        data.queuedStandSprintUntil = 0
        data.exhaustedCompatUntil = 0
        data.suppressADSUntilRelease = false
        data.wasSprinting = false
        data.forceSprintSync = true
    end

    if HasUnlimitedSprint(ply) then
        data.stamina = 1
    elseif GetConVarBool("iw4_sprint_stamina", true) and ct - (data.lastSprintTime or 0) >= SPRINT_REGEN_DELAY then
        data.stamina = math_min(1, (data.stamina or 1) + SPRINT_REGEN_RATE * dt)
    else
        data.stamina = math_Clamp(data.stamina or 1, 0, 1)
    end

    SyncSprintState(ply, data)
    return true
end

local function InstallWeaponBaseSprintCompat()
    if not weapons or not weapons.GetStored then return end

    local arc9Base = weapons.GetStored("arc9_base")
    if arc9Base and arc9Base.GetIsWalking and not arc9Base.IW4OrigArc9GetIsWalking then
        arc9Base.IW4OrigArc9GetIsWalking = arc9Base.GetIsWalking

        function arc9Base:GetIsWalking()
            if IsWeaponBaseSprintKeyHeld(self:GetOwner()) then
                return false
            end

            return self:IW4OrigArc9GetIsWalking()
        end
    end

    if arc9Base and arc9Base.GetIsSprintingCheck and not arc9Base.IW4OrigArc9GetIsSprintingCheck then
        arc9Base.IW4OrigArc9GetIsSprintingCheck = arc9Base.GetIsSprintingCheck

        function arc9Base:GetIsSprintingCheck()
            local owner = self:GetOwner()
            if not ShouldUseWeaponBaseSprintCompat(owner) then
                return self:IW4OrigArc9GetIsSprintingCheck()
            end

            local meleeWeapon = IsMeleeSprintGateWeapon(self)
            if not meleeWeapon and owner:KeyDown(IN_ATTACK2) then return false end
            if self:GetInSights() then return false end
            if self:GetCustomize() then return false end

            if (self:GetAnimLockTime() > CurTime()) and self:GetProcessedValue("NoSprintWhenLocked", true) then
                return false
            end

            if not meleeWeapon and self:GetProcessedValue("ShootWhileSprint", true) and owner:KeyDown(IN_ATTACK) then
                return false
            end

            if self:GetGrenadePrimed() then return false end
            return true
        end
    end

    local arccwBase = weapons.GetStored("arccw_base")
    if arccwBase and arccwBase.InSprint and not arccwBase.IW4OrigArcCWInSprint then
        arccwBase.IW4OrigArcCWInSprint = arccwBase.InSprint

        function arccwBase:InSprint(stable)
            if ShouldUseWeaponBaseSprintCompat(self:GetOwner()) then
                return true
            end

            return self:IW4OrigArcCWInSprint(stable)
        end
    end
end

InstallWeaponBaseSprintCompat()
timer.Simple(0, InstallWeaponBaseSprintCompat)
hook.Add("InitPostEntity", "IW4_Sprint_WeaponBaseCompat", InstallWeaponBaseSprintCompat)
hook.Add("OnReloaded", "IW4_Sprint_WeaponBaseCompat", InstallWeaponBaseSprintCompat)
hook.Add("StartCommand", "CoD_SprintStamina", function(ply, cmd)
    if not IsValid(ply) or not ply:Alive() then return end

    ply.m_bIW4RawSpeedDown = cmd:KeyDown(IN_SPEED)
    local data = GetSprintEntry(ply)
    if not IsIW4Enabled() then
        data.sprintActive = false
        data.queuedStandSprintUntil = 0
        data.exhaustedCompatUntil = 0
        data.suppressADSUntilRelease = false
        data.forceSprintSync = true
        if data.wasSprinting then
            data.lastSprintTime = CurTime()
            data.wasSprinting = false
        end
        SyncSprintState(ply, data)
        return
    end

    local dt = FrameTime()
    if dt <= 0 then return end
    local ct = CurTime()
    if BypassSprintForNoclip(ply, cmd, data, ct, dt) then return end

    local shiftDown = cmd:KeyDown(IN_SPEED)
    local attackDown = cmd:KeyDown(IN_ATTACK)
    local attack2Down = cmd:KeyDown(IN_ATTACK2)
    local onGround = ply:OnGround()
    local movingForward = cmd:KeyDown(IN_FORWARD)
    local duckHeld = cmd:KeyDown(IN_DUCK)
    local duckToggled = IW4Prone and IW4Prone.IsDuckToggled and IW4Prone.IsDuckToggled(ply)
    local crouching = duckHeld or duckToggled
    local isProne = ply.IW4IsProne and ply:IW4IsProne()
    local queuedStandSprint = data.queuedStandSprintUntil > ct
    local isMantling = IW4Mantle and IW4Mantle.IsMantling and IW4Mantle.IsMantling(ply)
    local hasUnlimitedSprint = HasUnlimitedSprint(ply)
    local wep
    local wepCached = false
    local canADS
    local isADS
    local function GetActiveWeapon()
        if not wepCached then
            wep = ply:GetActiveWeapon()
            wepCached = true
        end

        return wep
    end

    local function GetTFAADSState()
        if canADS ~= nil then return canADS, isADS, wep end

        wep = GetActiveWeapon()
        canADS = IsValid(wep) and wep.IsTFAWeapon and wep.GetIronSightsRaw
        isADS = canADS and wep:GetIronSights() or false
        return canADS, isADS, wep
    end

    if data.suppressADSUntilRelease then
        if attack2Down then
            local weaponCanADS, weaponADS, activeWeapon = GetTFAADSState()
            if weaponCanADS then
                if weaponADS and activeWeapon.SetIronSightsRaw then
                    activeWeapon:SetIronSightsRaw(false)
                    isADS = false
                end

                cmd:RemoveKey(IN_ATTACK2)
                attack2Down = false
            else
                data.suppressADSUntilRelease = false
            end
        else
            data.suppressADSUntilRelease = false
        end
    end

    if hasUnlimitedSprint and data.stamina ~= 1 then
        data.stamina = 1
    end

    if not queuedStandSprint and data.queuedStandSprintUntil ~= 0 then
        data.queuedStandSprintUntil = 0
    end

    if isMantling then
        data.resumeAfterMantle = data.sprintActive or data.resumeAfterMantle
        data.wasMantling = true
        data.sprintActive = false
        data.queuedStandSprintUntil = 0
        data.shiftWasDown = false
        data.attack2WasDown = false
        data.suppressADSUntilRelease = false
        data.exhaustedCompatUntil = 0
        data.forceSprintSync = true
        if data.wasSprinting then
            data.lastSprintTime = ct
            data.wasSprinting = false
        end
        SyncSprintState(ply, data)
        return
    end

    if data.wasMantling then
        data.wasMantling = false
        local _, resumeADS = GetTFAADSState()
        if data.resumeAfterMantle and onGround and movingForward and (hasUnlimitedSprint or data.stamina >= SPRINT_MIN_STAMINA) and not crouching and not resumeADS
            and ply:GetMoveType() ~= MOVETYPE_LADDER then
            data.sprintActive = true
            data.exhaustedCompatUntil = 0
            data.forceSprintSync = true
        end
        data.resumeAfterMantle = false
    end

    if shiftDown and not data.shiftWasDown and IW4Prone and IW4Prone.TrySprintCancel and (isProne or duckToggled) then
        if isProne and movingForward and onGround and (hasUnlimitedSprint or data.stamina >= SPRINT_MIN_STAMINA)
            and ply:GetMoveType() ~= MOVETYPE_LADDER
            and IW4Prone.CanStandFromProne and IW4Prone.CanStandFromProne(ply) then
            local standDelay = IW4Prone.GetStandTransitionTime and IW4Prone.GetStandTransitionTime() or 0.4
            data.queuedStandSprintUntil = ct + standDelay + PRONE_SPRINT_QUEUE_GRACE
            queuedStandSprint = true
        end

        if IW4Prone.TrySprintCancel(ply, ct) then
            isProne = false
            duckHeld = false
            duckToggled = false
            crouching = false
        end
    end

    if isProne then
        data.sprintActive = false
        data.suppressADSUntilRelease = false
        data.forceSprintSync = true
        data.shiftWasDown = shiftDown
        data.attack2WasDown = attack2Down

        if data.wasSprinting then
            data.lastSprintTime = ct
            data.wasSprinting = false
        end
        SyncSprintState(ply, data)
        return
    end

    if queuedStandSprint then
        local _, queuedADS = GetTFAADSState()
        if not movingForward or ((not hasUnlimitedSprint) and data.stamina < SPRINT_MIN_STAMINA) or ply:GetMoveType() == MOVETYPE_LADDER or queuedADS then
            data.queuedStandSprintUntil = 0
            queuedStandSprint = false
        elseif not crouching and onGround then
            data.sprintActive = true
            data.queuedStandSprintUntil = 0
            data.exhaustedCompatUntil = 0
            data.forceSprintSync = true
            queuedStandSprint = false
        end
    end

    if shiftDown and not data.shiftWasDown then
        local weaponCanADS, weaponADS, activeWeapon = GetTFAADSState()
        if weaponCanADS and weaponADS and onGround and movingForward and (hasUnlimitedSprint or data.stamina >= SPRINT_MIN_STAMINA) and not crouching then
            activeWeapon:SetIronSightsRaw(false)
            data.suppressADSUntilRelease = attack2Down
            cmd:RemoveKey(IN_ATTACK2)
            attack2Down = false
            isADS = false
            data.sprintActive = true
            data.exhaustedCompatUntil = 0
            data.forceSprintSync = true
        elseif onGround and movingForward and (hasUnlimitedSprint or data.stamina >= SPRINT_MIN_STAMINA) and not crouching and not weaponADS
            and ply:GetMoveType() ~= MOVETYPE_LADDER then
            data.sprintActive = true
            data.exhaustedCompatUntil = 0
            data.forceSprintSync = true
        end
    end
    data.shiftWasDown = shiftDown

    if data.sprintActive then
        local activeWeapon = GetActiveWeapon()
        local meleeWeapon = IsMeleeSprintGateWeapon(activeWeapon)
        if attackDown and IsValid(activeWeapon) and not meleeWeapon then
            data.sprintActive = false
            data.suppressADSUntilRelease = false
            data.exhaustedCompatUntil = 0
            data.forceSprintSync = true
        end

        if data.sprintActive and not movingForward then
            data.sprintActive = false
            data.forceSprintSync = true
        end

        if data.sprintActive and (not hasUnlimitedSprint) and data.stamina <= 0 then
            data.sprintActive = false
            data.exhaustedCompatUntil = math_max(data.exhaustedCompatUntil or 0, ct + SPRINT_EXHAUST_COMPAT_GRACE)
            data.lastSprintTime = ct
            data.wasSprinting = false
            data.forceSprintSync = true
        end

        if data.sprintActive and ply:GetMoveType() == MOVETYPE_LADDER then
            data.sprintActive = false
            data.forceSprintSync = true
        end

        if data.sprintActive and not meleeWeapon then
            local weaponCanADS, weaponADS = GetTFAADSState()
            if weaponCanADS and weaponADS then
                data.sprintActive = false
                data.suppressADSUntilRelease = false
                data.forceSprintSync = true
            elseif weaponCanADS and attack2Down and not data.attack2WasDown then
                data.sprintActive = false
                data.forceSprintSync = true
            end
        end

        if data.sprintActive and crouching then
            data.sprintActive = false
            data.forceSprintSync = true
        end

        if not data.sprintActive then
            data.suppressADSUntilRelease = false
        end
    end
    data.attack2WasDown = attack2Down

    if hasUnlimitedSprint then
        data.stamina = 1
        data.exhaustedCompatUntil = 0

        if data.sprintActive then
            data.wasSprinting = true
        elseif data.wasSprinting then
            data.lastSprintTime = ct
            data.wasSprinting = false
        end
    elseif GetConVarBool("iw4_sprint_stamina", true) then
        if data.sprintActive and data.stamina > 0 then
            data.stamina = math_max(0, data.stamina - SPRINT_DRAIN_RATE * dt)
            data.wasSprinting = true

            if data.stamina <= 0 then
                data.sprintActive = false
                data.exhaustedCompatUntil = math_max(data.exhaustedCompatUntil or 0, ct + SPRINT_EXHAUST_COMPAT_GRACE)
                data.lastSprintTime = ct
                data.wasSprinting = false
                data.forceSprintSync = true
            end
        else
            if data.wasSprinting then
                data.lastSprintTime = ct
                data.wasSprinting = false
            end

            if ct - data.lastSprintTime >= SPRINT_REGEN_DELAY then
                data.stamina = math_min(1, data.stamina + SPRINT_REGEN_RATE * dt)
            end
        end
    else
        data.stamina = 1
        data.exhaustedCompatUntil = 0
    end

    if data.sprintActive then
        cmd:SetButtons(bit_bor(cmd:GetButtons(), IN_SPEED))
    else
        cmd:RemoveKey(IN_SPEED)
    end

    SyncSprintState(ply, data)
end)
cvars.AddChangeCallback("iw4_enabled", function()
    cv_enabled = nil
end, "IW4_Sprint_InvalidateEnabled")
cvars.AddChangeCallback("iw4_sprint_stamina", function()
    cv_stamina = nil
end, "IW4_Sprint_InvalidateStamina")
