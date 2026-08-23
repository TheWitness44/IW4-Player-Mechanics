if SERVER then
    AddCSLuaFile()
end

IW4Config = IW4Config or {}

local SV_FLAGS = bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED, FCVAR_NOTIFY)
local NET_UPDATE_CONFIG = "IW4_Update_Config"
local NET_REQUEST_CONFIG_ACCESS = "IW4_Request_ConfigAccess"
local NET_SYNC_CONFIG_ACCESS = "IW4_Sync_ConfigAccess"
local NET_SYNC_CONFIG_VALUES = "IW4_Sync_ConfigValues"
local IW4_CONFIG_ACCESS = "iw4 config"
local SERVER_COMMAND_INTERVAL = 0.1
local SERVER_COMMAND_VALUE_MAX = 128

IW4Config.ServerConfigDefs = {
    { name = "iw4_enabled", default = "1", desc = "Enable IW4 Movement Mechanics", min = 0, max = 1 },
    { name = "iw4_mw2_speed", default = "1", desc = "MW2 movement speeds (190/285) vs vanilla (200/400)", min = 0, max = 1 },
    { name = "iw4_silent_crouch", default = "1", desc = "Silent footsteps when crouching or prone", min = 0, max = 1 },
    { name = "iw4_silent_ads", default = "1", desc = "Silent footsteps when aiming down sights", min = 0, max = 1 },
    { name = "iw4_ads_slowdown", default = "1", desc = "Reduce walk speed while aiming down sights", min = 0, max = 1 },
    { name = "iw4_jump_penalty", default = "1", desc = "Jump power drain and landing slowdown", min = 0, max = 1 },
    { name = "iw4_mantle_enabled", default = "1", desc = "Enable IW4-style mantling", min = 0, max = 1 },
    { name = "iw4_mantle_debug", default = "0", desc = "Expose mantle rejection state for debugging", min = 0, max = 1 },
    { name = "iw4_mantle_holster", default = "1", desc = "Temporarily unequip the active weapon while mantling", min = 0, max = 1 },
    { name = "iw4_ladder_holster", default = "1", desc = "Lower the weapon and block weapon input on ladders", min = 0, max = 1 },
    { name = "iw4_prone_enabled", default = "1", desc = "Enable IW4 prone mechanics", min = 0, max = 1 },
    { name = "iw4_debug_disable_prone", default = "0", desc = "Disable IW4 prone mechanics while debugging animation integration", min = 0, max = 1 },
    { name = "iw4_sprint_stamina", default = "1", desc = "Enable sprint stamina drain", min = 0, max = 1 },
    { name = "iw4_wall_occlusion", default = "1", desc = "Muffle footsteps heard through walls", min = 0, max = 1 },
    { name = "iw4_no_bullet_pushback", default = "1", desc = "Bullets do not shove players (CoD hit response); explosions still push", min = 0, max = 1 },
    { name = "iw4_hitsounds", default = "1", desc = "MW2 flesh impact sounds and the attacker headshot ping", min = 0, max = 1 },
    { name = "iw4_strafejump", default = "0", desc = "CoD campaign strafe jumping (Quake air acceleration)", min = 0, max = 1 },
    { name = "iw4_death_drop", default = "1", desc = "Drop the held weapon on death (MW2 rules)", min = 0, max = 1 },
    { name = "iw4_health_regen", default = "1", desc = "MW2 health regeneration (5s delay, fast heal)", min = 0, max = 1 },
    { name = "iw4_weapon_pickup", default = "1", desc = "MW2 use-to-swap pickup on dropped guns", min = 0, max = 1 },
}

IW4Config.ServerEditableConVars = {}
IW4Config.ServerConfigDefsByName = {}

for _, def in ipairs(IW4Config.ServerConfigDefs) do
    IW4Config.ServerEditableConVars[def.name] = true
    IW4Config.ServerConfigDefsByName[def.name] = def

    if SERVER and not GetConVar(def.name) then
        CreateConVar(def.name, def.default, SV_FLAGS, def.desc, def.min, def.max)
    end
end

function IW4Config.IsServerEditableConVar(name)
    return IW4Config.ServerEditableConVars[name] == true
end

function IW4Config.GetServerString(name, defaultValue)
    if CLIENT and IW4Config.ClientServerValues and IW4Config.ClientServerValues[name] ~= nil then
        return IW4Config.ClientServerValues[name]
    end

    local conVar = GetConVar(name)
    if not conVar then return defaultValue end
    return conVar:GetString()
end

function IW4Config.GetServerBool(name, defaultValue)
    local value = IW4Config.GetServerString(name, nil)
    if value == nil then return defaultValue and true or false end
    return tobool(value)
end

function IW4Config.GetServerFloat(name, defaultValue)
    local value = IW4Config.GetServerString(name, nil)
    if value == nil then return defaultValue end

    return tonumber(value) or defaultValue
end

function IW4Config.PlayerHasConfigAccess(ply)
    if not IsValid(ply) then
        return false
    end

    if ply:IsAdmin() then
        return true
    end

    if ply.IsUserGroup and (ply:IsUserGroup("admin") or ply:IsUserGroup("superadmin")) then
        return true
    end

    if ply.GetUserGroup then
        local userGroup = ply:GetUserGroup()
        if userGroup == "admin" or userGroup == "superadmin" then
            return true
        end
    end

    if ply.query and ply:query(IW4_CONFIG_ACCESS) then
        return true
    end

    if ULib and ULib.ucl and ULib.ucl.query then
        if ULib.ucl.query(ply, IW4_CONFIG_ACCESS) then
            return true
        end
    end

    return false
end

if SERVER then
    local function SendConfigValues(ply)
        net.Start(NET_SYNC_CONFIG_VALUES)
        net.WriteUInt(#IW4Config.ServerConfigDefs, 8)
        for _, def in ipairs(IW4Config.ServerConfigDefs) do
            local conVar = GetConVar(def.name)
            net.WriteString(def.name)
            net.WriteString(conVar and conVar:GetString() or tostring(def.default or ""))
        end

        if IsValid(ply) then
            net.Send(ply)
        else
            net.Broadcast()
        end
    end

    local function BroadcastConfigValues()
        SendConfigValues(nil)
    end

    local function SanitizeConVarValue(conVarName, value)
        if value == nil then return nil end

        local def = IW4Config.ServerConfigDefsByName and IW4Config.ServerConfigDefsByName[conVarName]
        if not def then return nil end

        value = tostring(value)
        if value == "" or #value > SERVER_COMMAND_VALUE_MAX then return nil end

        local numericValue = tonumber(value)
        if not numericValue then return nil end

        if isnumber(def.min) then
            numericValue = math.max(numericValue, def.min)
        end

        if isnumber(def.max) then
            numericValue = math.min(numericValue, def.max)
        end

        if numericValue == math.floor(numericValue) then
            return tostring(math.floor(numericValue))
        end

        return tostring(numericValue)
    end

    local function QueueConVarChange(conVarName, conVarValue, ply)
        if not IW4Config.IsServerEditableConVar(conVarName) then return end
        conVarValue = SanitizeConVarValue(conVarName, conVarValue)
        if not conVarValue then return end

        timer.Create("iw4_cvarchange_" .. conVarName, SERVER_COMMAND_INTERVAL, 1, function()
            if not IW4Config.IsServerEditableConVar(conVarName) then return end
            local conVar = GetConVar(conVarName)
            if not conVar then return end

            RunConsoleCommand(conVarName, conVarValue)
            timer.Simple(0, function()
                BroadcastConfigValues()
                conVar = GetConVar(conVarName)
                if IsValid(ply) and conVar then
                    ply:ChatPrint("[IW4] " .. conVarName .. " is now " .. conVar:GetString() .. ".")
                end
            end)
        end)
    end

    local function RegisterConfigAccess()
        if ULib and ULib.ucl and ULib.ucl.registerAccess then
            ULib.ucl.registerAccess(IW4_CONFIG_ACCESS, ULib.ACCESS_ADMIN, "Allows changing IW4 Movement server settings.", "IW4 Movement")
        end
    end

    local function SyncConfigAccess(ply)
        if not IsValid(ply) then return end
        ply:SetNW2Bool("IW4CanEditConfig", IW4Config.PlayerHasConfigAccess(ply))
    end

    RegisterConfigAccess()
    util.AddNetworkString(NET_UPDATE_CONFIG)
    util.AddNetworkString(NET_REQUEST_CONFIG_ACCESS)
    util.AddNetworkString(NET_SYNC_CONFIG_ACCESS)
    util.AddNetworkString(NET_SYNC_CONFIG_VALUES)
    local function SendConfigAccess(ply)
        if not IsValid(ply) then return end
        local hasAccess = IW4Config.PlayerHasConfigAccess(ply)
        ply:SetNW2Bool("IW4CanEditConfig", hasAccess)
        net.Start(NET_SYNC_CONFIG_ACCESS)
        net.WriteBool(hasAccess)
        net.Send(ply)
        SendConfigValues(ply)
    end

    net.Receive(NET_UPDATE_CONFIG, function(_, ply)
        if not IsValid(ply) or not IW4Config.PlayerHasConfigAccess(ply) then
            if IsValid(ply) then
                ply:ChatPrint("[IW4] You do not have access to change server settings.")
            end
            return
        end

        local conVarName = net.ReadString()
        local conVarValue = net.ReadString()
        if not IW4Config.IsServerEditableConVar(conVarName) then
            ply:ChatPrint("[IW4] Rejected unknown server setting: " .. tostring(conVarName))
            return
        end

        local conVar = GetConVar(conVarName)
        if not conVar then
            ply:ChatPrint("[IW4] Rejected missing server setting: " .. tostring(conVarName))
            return
        end

        conVarValue = SanitizeConVarValue(conVarName, conVarValue)
        if not conVarValue then
            ply:ChatPrint("[IW4] Rejected invalid value for " .. tostring(conVarName) .. ".")
            return
        end

        local realtime = RealTime()
        if (ply.__IW4_NextServerCommand or 0) > realtime then return end
        ply.__IW4_NextServerCommand = realtime + SERVER_COMMAND_INTERVAL

        QueueConVarChange(conVarName, conVarValue, ply)
    end)
    net.Receive(NET_REQUEST_CONFIG_ACCESS, function(_, ply)
        if not IsValid(ply) then return end

        local realtime = RealTime()
        if (ply.__IW4_NextConfigRequest or 0) > realtime then return end
        ply.__IW4_NextConfigRequest = realtime + SERVER_COMMAND_INTERVAL

        SendConfigAccess(ply)
    end)
    for _, def in ipairs(IW4Config.ServerConfigDefs) do
        cvars.AddChangeCallback(def.name, function()
            timer.Simple(0, BroadcastConfigValues)
        end, "IW4_ConfigValueSync_" .. def.name)
    end

    hook.Add("PlayerInitialSpawn", "IW4_ConfigAccessInitialSync", function(ply)
        timer.Simple(0, function()
            SendConfigAccess(ply)
        end)
    end)
    hook.Add("PlayerSpawn", "IW4_ConfigAccessSpawnSync", function(ply)
        SendConfigAccess(ply)
    end)
    hook.Add("ULXLoaded", "IW4_ConfigAccessRegister_ULX", function()
        RegisterConfigAccess()
        for _, ply in ipairs(player.GetAll()) do
            SendConfigAccess(ply)
        end
    end)
    if ULib and ULib.HOOK_UCLAUTH then
        hook.Add(ULib.HOOK_UCLAUTH, "IW4_ConfigAccessSync_UCLAUTH", function(ply)
            SendConfigAccess(ply)
        end)
    end

    hook.Add("UCLChanged", "IW4_ConfigAccessSync_UCLChanged", function()
        RegisterConfigAccess()
        for _, ply in ipairs(player.GetAll()) do
            SendConfigAccess(ply)
        end
    end)
    timer.Simple(0, function()
        RegisterConfigAccess()
        for _, ply in ipairs(player.GetAll()) do
            SendConfigAccess(ply)
        end
    end)
end

if CLIENT then
    IW4Config.ClientServerValues = IW4Config.ClientServerValues or {}

    local function RequestConfigValues()
        net.Start(NET_REQUEST_CONFIG_ACCESS)
        net.SendToServer()
    end

    net.Receive(NET_SYNC_CONFIG_VALUES, function()
        local count = net.ReadUInt(8)
        for _ = 1, count do
            IW4Config.ClientServerValues[net.ReadString()] = net.ReadString()
        end
    end)
    hook.Add("InitPostEntity", "IW4_RequestConfigValues", RequestConfigValues)
    timer.Simple(1, RequestConfigValues)
    CreateClientConVar("iw4_cl_footsteps",       "1", false, false, "Enable MW2 footstep sounds",                0, 1)
    CreateClientConVar("iw4_cl_footstep_timing", "1", false, false, "MW2 footstep timing (0 = vanilla engine)",   0, 1)
    CreateClientConVar("iw4_cl_footstep_volume", "0.55", false, false, "MW2 footstep volume",                     0, 1)
    CreateClientConVar("iw4_cl_sprint_viewbob",  "1", false, false, "Sprint camera bob",                         0, 1)
    CreateClientConVar("iw4_cl_landing_viewbob", "1", false, false, "Landing camera bob",                        0, 1)
    CreateClientConVar("iw4_cl_stance_smooth",   "1", false, false, "Render-rate eye smoothing on stance changes", 0, 1)
    CreateClientConVar("iw4_cl_foley",           "1", false, false, "Gear foley rattle sounds",                  0, 1)
    CreateClientConVar("iw4_cl_landing_sound",   "1", false, false, "Landing impact sounds",                     0, 1)
    CreateClientConVar("iw4_cl_stance_hud",      "1", false, false, "Stance HUD icon",                           0, 1)
    CreateClientConVar("iw4_cl_foot_stone",  "1", false, false, "Stone/concrete footstep sounds", 0, 1)
    CreateClientConVar("iw4_cl_foot_dirt",   "1", false, false, "Dirt/gravel footstep sounds",    0, 1)
    CreateClientConVar("iw4_cl_foot_grass",  "1", false, false, "Grass footstep sounds",          0, 1)
    CreateClientConVar("iw4_cl_foot_metal",  "1", false, false, "Metal footstep sounds",          0, 1)
    CreateClientConVar("iw4_cl_foot_wood",   "1", false, false, "Wood footstep sounds",           0, 1)
    CreateClientConVar("iw4_cl_foot_carpet", "1", false, false, "Carpet/soft footstep sounds",    0, 1)
    CreateClientConVar("iw4_cl_foot_snow",   "1", false, false, "Snow/ice footstep sounds",       0, 1)
    CreateClientConVar("iw4_cl_foot_water",  "1", false, false, "Water footstep sounds",          0, 1)
    CreateClientConVar("iw4_cl_foot_mud",    "1", false, false, "Mud footstep sounds",            0, 1)
    CreateClientConVar("iw4_cl_foot_glass",  "1", false, false, "Glass footstep sounds",          0, 1)
end
