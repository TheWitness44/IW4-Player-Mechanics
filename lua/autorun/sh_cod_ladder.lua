if SERVER then
    AddCSLuaFile()
end

IW4Movement = IW4Movement or {}

local IsValid = IsValid
local timer_Simple = timer.Simple

local cv_enabled, cv_mw2_spd, cv_holster, cv_block, cv_mantle_holster

local LADDER_CLIMB_SPEED = 128
local DEFAULT_LADDER_CLIMB_SPEED = 200
local DEFAULT_WALK_SPEED = 200
local DEFAULT_RUN_SPEED = 400

local MW2_WALK_SPEED = 190
local MW2_SPRINT_SPEED = 285

local wasOnLadder = {}
local traversalStoredWeapons = {}

local function GetConVarBool(name, defaultValue)
    if IW4Config and IW4Config.IsServerEditableConVar and IW4Config.IsServerEditableConVar(name) and IW4Config.GetServerBool then
        return IW4Config.GetServerBool(name, defaultValue)
    end

    local conVar = GetConVar(name)
    if not conVar then return defaultValue and true or false end
    return conVar:GetBool()
end

local function RunMovementSpeedModifierHooks(ply, walkSpeed, runSpeed, ladderSpeed)
    local hookTable = hook.GetTable()
    local speedHooks = hookTable and hookTable["IW4_ModifyMovementSpeeds"]
    if not speedHooks then
        return walkSpeed, runSpeed, ladderSpeed
    end

    for _, callback in pairs(speedHooks) do
        local newWalk, newRun, newLadder = callback(ply, walkSpeed, runSpeed, ladderSpeed)
        if isnumber(newWalk) and newWalk > 0 then
            walkSpeed = newWalk
        end

        if isnumber(newRun) and newRun > 0 then
            runSpeed = newRun
        end

        if isnumber(newLadder) and newLadder > 0 then
            ladderSpeed = newLadder
        end
    end

    return walkSpeed, runSpeed, ladderSpeed
end

local function ShouldUseMW2Speed()
    if not GetConVarBool("iw4_enabled", true) then return false end
    return GetConVarBool("iw4_mw2_speed", false)
end

function IW4Movement.GetBaseMovementSpeeds(_ply)
    local useMW2Speed = ShouldUseMW2Speed()
    return useMW2Speed and MW2_WALK_SPEED or DEFAULT_WALK_SPEED,
        useMW2Speed and MW2_SPRINT_SPEED or DEFAULT_RUN_SPEED,
        useMW2Speed and LADDER_CLIMB_SPEED or DEFAULT_LADDER_CLIMB_SPEED
end

local function ResolveMovementSpeeds(ply)
    local walkSpeed, runSpeed, ladderSpeed = IW4Movement.GetBaseMovementSpeeds(ply)
    return RunMovementSpeedModifierHooks(ply, walkSpeed, runSpeed, ladderSpeed)
end

local function ApplyMovementSpeeds(ply)
    if not IsValid(ply) then return end

    local walkSpeed, runSpeed, ladderSpeed = ResolveMovementSpeeds(ply)
    ply:SetLadderClimbSpeed(ladderSpeed)
    ply:SetWalkSpeed(walkSpeed)
    ply:SetRunSpeed(runSpeed)
end

local function ScheduleMovementSpeedApply(ply)
    if not IsValid(ply) then return end

    ApplyMovementSpeeds(ply)
    timer_Simple(0, function()
        if IsValid(ply) then
            ApplyMovementSpeeds(ply)
        end
    end)
    timer_Simple(0.05, function()
        if IsValid(ply) then
            ApplyMovementSpeeds(ply)
        end
    end)
end

local function RefreshAllMovementSpeeds()
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) then
            ScheduleMovementSpeedApply(ply)
        end
    end
end

function IW4Movement.ApplyMovementSpeeds(ply)
    ApplyMovementSpeeds(ply)
end

function IW4Movement.RefreshPlayerMovementSpeeds(ply)
    if not IsValid(ply) then return end
    ScheduleMovementSpeedApply(ply)
end

function IW4Movement.RefreshAllMovementSpeeds()
    RefreshAllMovementSpeeds()
end

if SERVER then
    hook.Add("PlayerSpawn", "IW4_PlayerSetup", function(ply)
        wasOnLadder[ply:EntIndex()] = false
        traversalStoredWeapons[ply:EntIndex()] = nil
        ScheduleMovementSpeedApply(ply)
    end)
    hook.Add("PlayerInitialSpawn", "IW4_PlayerInitialSetup", function(ply)
        wasOnLadder[ply:EntIndex()] = false
        traversalStoredWeapons[ply:EntIndex()] = nil
        ScheduleMovementSpeedApply(ply)
    end)
    timer_Simple(0, RefreshAllMovementSpeeds)
end

if SERVER then
    cvars.AddChangeCallback("iw4_mw2_speed", function(name, old, new)
        cv_mw2_spd = nil
        RefreshAllMovementSpeeds()
    end, "IW4_SpeedUpdate")
    cvars.AddChangeCallback("iw4_enabled", function(name, old, new)
        cv_enabled = nil
        RefreshAllMovementSpeeds()
    end, "IW4_EnableSpeedUpdate")
end

hook.Add("PlayerDisconnected", "CoD_Ladder_Cleanup", function(ply)
    wasOnLadder[ply:EntIndex()] = nil
    traversalStoredWeapons[ply:EntIndex()] = nil
end)
local function IsTFABasedWeapon(wep)
    if not IsValid(wep) then return false end
    if wep.IsTFAWeapon then return true end

    local className = wep:GetClass()
    return isstring(className) and string.StartWith(className, "tfa_")
end

local function IsArcCWBasedWeapon(wep)
    if not IsValid(wep) then return false end
    if wep.ArcCW then return true end

    local className = wep:GetClass()
    return isstring(className) and string.StartWith(className, "arccw_")
end

local function IsARC9BasedWeapon(wep)
    if not IsValid(wep) then return false end
    if wep.ARC9 then return true end

    local className = wep:GetClass()
    return isstring(className) and string.StartWith(className, "arc9_")
end

local function CallWeaponMethod(wep, methodName, ...)
    if not IsValid(wep) then return nil end

    local method = wep[methodName]
    if not isfunction(method) then return nil end

    local ok, result = pcall(method, wep, ...)
    if not ok then
        ErrorNoHalt("[IW4 Movement] Traversal weapon " .. methodName .. " failed for " .. tostring(wep) .. ": " .. tostring(result) .. "\n")
        return nil
    end

    return result
end

local function CancelTraversalWeaponAim(wep)
    if not IsValid(wep) then return end

    if wep.GetIronSights and wep.SetIronSightsRaw and wep:GetIronSights() then
        wep:SetIronSightsRaw(false)
    end

    if wep.SetIronSights then
        wep:SetIronSights(false)
    end

    if wep.SetInSights then
        wep:SetInSights(false)
    end

    if wep.SetSprinting then
        wep:SetSprinting(false)
    end
end

local function BeginTraversalWeaponHolster(wep)
    if not IsValid(wep) then return end

    CancelTraversalWeaponAim(wep)
    if IsTFABasedWeapon(wep) and TFA and TFA.Enum then
        if wep.SetSwapTarget then
            wep:SetSwapTarget(NULL)
        end

        if wep.SetStatus and TFA.Enum.STATUS_HOLSTER_READY then
            wep:SetStatus(TFA.Enum.STATUS_HOLSTER_READY, CurTime())
        end

        if wep.SetProceduralHolsterProgress then
            wep:SetProceduralHolsterProgress(1)
        end

        return
    end

    if IsArcCWBasedWeapon(wep) then
        if wep.SetHolster_Entity then
            wep:SetHolster_Entity(NULL)
        end

        if wep.SetHolster_Time then
            wep:SetHolster_Time(0)
        end

        CallWeaponMethod(wep, "FinishHolster")
        return
    end

    if IsARC9BasedWeapon(wep) then
        if wep.SetHolster_Entity then
            wep:SetHolster_Entity(NULL)
        end

        if wep.SetHolsterTime then
            wep:SetHolsterTime(0)
        end

        CallWeaponMethod(wep, "Holster", NULL)
        return
    end

    CallWeaponMethod(wep, "Holster", NULL)
end

local function EndTraversalWeaponHolster(wep)
    if not IsValid(wep) then return end

    if IsTFABasedWeapon(wep) and TFA and TFA.Enum then
        if wep.SetSwapTarget then
            wep:SetSwapTarget(NULL)
        end

        if wep.SetProceduralHolsterProgress then
            wep:SetProceduralHolsterProgress(0)
        end

        if wep.SetStatus and TFA.Enum.STATUS_IDLE then
            wep:SetStatus(TFA.Enum.STATUS_IDLE, CurTime())
        end
    elseif IsArcCWBasedWeapon(wep) then
        if wep.SetHolster_Entity then
            wep:SetHolster_Entity(NULL)
        end

        if wep.SetHolster_Time then
            wep:SetHolster_Time(0)
        end
    elseif IsARC9BasedWeapon(wep) then
        if wep.SetHolster_Entity then
            wep:SetHolster_Entity(NULL)
        end

        if wep.SetHolsterTime then
            wep:SetHolsterTime(0)
        end
    end

    CallWeaponMethod(wep, "Deploy")
end

local function ApplyTraversalWeaponUnequip(ply, shouldUnequip)
    if not SERVER or not IsValid(ply) then return end

    local idx = ply:EntIndex()
    local activeWeapon = ply:GetActiveWeapon()
    local storedWeapon = traversalStoredWeapons[idx]

    if shouldUnequip then
        if storedWeapon and storedWeapon.holstered then
            return
        end

        if IsValid(activeWeapon) then
            if activeWeapon.GetIronSights and activeWeapon.SetIronSightsRaw and activeWeapon:GetIronSights() then
                activeWeapon:SetIronSightsRaw(false)
            end

            traversalStoredWeapons[idx] = {
                weapon = activeWeapon,
                class = activeWeapon:GetClass(),
                noDraw = activeWeapon:GetNoDraw(),
            }
            activeWeapon:SetNoDraw(true)
            BeginTraversalWeaponHolster(activeWeapon)
            traversalStoredWeapons[idx].holstered = true
        elseif not storedWeapon then
            traversalStoredWeapons[idx] = {}
        end

        return
    end

    if storedWeapon then
        local restoreWeapon = nil
        if IsValid(storedWeapon.weapon) and storedWeapon.weapon:GetOwner() == ply then
            restoreWeapon = storedWeapon.weapon
        elseif storedWeapon.class and ply:HasWeapon(storedWeapon.class) then
            restoreWeapon = ply:GetWeapon(storedWeapon.class)
        end

        if IsValid(restoreWeapon) then
            restoreWeapon:SetNoDraw(storedWeapon.noDraw and true or false)
            EndTraversalWeaponHolster(restoreWeapon)
        end
    end

    traversalStoredWeapons[idx] = nil
end

hook.Add("StartCommand", "CoD_Ladder_InputBlock", function(ply, cmd)
    if not IsValid(ply) or not ply:Alive() then return end
    if not GetConVarBool("iw4_enabled", true) then return end
    if not GetConVarBool("iw4_ladder_holster", true) then return end
    if ply:GetMoveType() ~= MOVETYPE_LADDER then return end

    cmd:RemoveKey(IN_ATTACK)
    cmd:RemoveKey(IN_ATTACK2)
    cmd:RemoveKey(IN_RELOAD)
    cmd:RemoveKey(IN_GRENADE1)
    cmd:RemoveKey(IN_GRENADE2)
    cmd:RemoveKey(IN_ALT1)
    cmd:RemoveKey(IN_ALT2)
end)
hook.Add("SetupMove", "CoD_Ladder_Holster", function(ply, mv, cmd)
    if not IsValid(ply) or not ply:Alive() then return end

    if not GetConVarBool("iw4_enabled", true) then
        ApplyTraversalWeaponUnequip(ply, false)
        return
    end

    local onLadder = ply:GetMoveType() == MOVETYPE_LADDER
    local isMantling = IW4Mantle and IW4Mantle.IsMantling and IW4Mantle.IsMantling(ply) or false
    local idx = ply:EntIndex()
    local prevOnLadder = wasOnLadder[idx] or false

    local shouldUnequip = (onLadder and GetConVarBool("iw4_ladder_holster", true))
        or (isMantling and GetConVarBool("iw4_mantle_holster", true))
    if onLadder and not prevOnLadder then
        local wep = ply:GetActiveWeapon()
        if IsValid(wep) and wep.IsTFAWeapon and wep.GetIronSights and wep.SetIronSightsRaw and wep:GetIronSights() then
            wep:SetIronSightsRaw(false)
        end
    end

    ApplyTraversalWeaponUnequip(ply, shouldUnequip)
    wasOnLadder[idx] = onLadder
end)
hook.Add("PlayerSwitchWeapon", "IW4_Traversal_BlockSwitch", function(ply, oldWep, newWep)
    if not IsValid(ply) or not ply:Alive() then return end

    if not GetConVarBool("iw4_enabled", true) then return end

    local onLadder = ply:GetMoveType() == MOVETYPE_LADDER
    local isMantling = IW4Mantle and IW4Mantle.IsMantling and IW4Mantle.IsMantling(ply) or false
    local traversalUnequipped = (onLadder and GetConVarBool("iw4_ladder_holster", true))
        or (isMantling and GetConVarBool("iw4_mantle_holster", true))
    if traversalUnequipped then
        return true
    end
end)
if CLIENT then
    local clientTraversalViewModelHidden = false

    hook.Add("Think", "IW4_Traversal_ViewModel", function()
        local ply = LocalPlayer()
        if not IsValid(ply) or not ply:Alive() then return end

        local shouldHide = GetConVarBool("iw4_enabled", true) and (
            (GetConVarBool("iw4_ladder_holster", true) and ply:GetMoveType() == MOVETYPE_LADDER)
            or (GetConVarBool("iw4_mantle_holster", true) and ply.IW4IsMantling and ply:IW4IsMantling())
        ) or false

        if shouldHide == clientTraversalViewModelHidden then
            return
        end

        ply:DrawViewModel(not shouldHide)
        clientTraversalViewModelHidden = shouldHide
    end)
end
