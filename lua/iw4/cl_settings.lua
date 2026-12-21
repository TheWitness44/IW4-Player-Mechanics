local IW4 = IW4

local IsValid = IsValid
local LocalPlayer = LocalPlayer
local RealTime = RealTime
local ipairs = ipairs
local math_Round = math.Round
local tonumber = tonumber

local Settings = IW4.Settings

local CATEGORY = "IW4 Player Mechanics"
local ACCESS_REFRESH = 1
local PENDING_TIMEOUT = 1
local SLIDER_SEND_DELAY = 0.15

local PLAYER_GROUPS = {
    {
        title = "HUD",
        settings = {
            {name = "iw4_cl_stance_hud", label = "Stance Indicator",
                help = "Enable/Disables the stance guy."},
            {name = "iw4_cl_stance_hud_pos", label = "Indicator Position", choices = {"Default", "Above Health"}},
            {name = "iw4_cl_stance_hints", label = "Stance Hints",
                help = "Enables/Disables Stance Hints."},
            {name = "iw4_cl_hitmarker", label = "Hitmarkers",
                help = "Enable/Disables hitmarkers."},
            {name = "iw4_mantle_hint", label = "Mantle Prompt",
                help = "Enables/Disables the mantling prompt."},
            {name = "iw4_cl_blood_overlay", label = "Blood Overlay",
                help = "Enable/Disable the low health blood screen."},
            {name = "iw4_cl_damage_direction", label = "Damage Direction",
                help = "Enable/Disable the red marker that points at whoever hurt you."},
            {name = "iw4_cl_grenade_indicator", label = "Grenade Indicator",
                help = "Enable/Disable the grenade icon and arrow for live grenades near you."}
        }
    },
    {
        title = "Camera",
        settings = {
            {name = "iw4_cl_thirdperson", label = "Third Person",
                help = "Enable/Disable MW2's third person camera (if the server allows it). Bind: iw4_togglethirdperson. Sprint while fully aimed swaps shoulders."},
            {name = "iw4_cl_thirdperson_dof", label = "Third Person Depth of Field",
                help = "Enable/Disable the depth of field blur in third person."},
            {name = "iw4_cl_explosion_effects", label = "Explosion Effects",
                help = "Enable/Disable the screen shake, dirt on the screen and shellshock afterimage from explosions."}
        }
    },
    {
        title = "Sound",
        settings = {
            {name = "iw4_cl_footsteps", label = "Footsteps",
                help = "Enable/Disable the footstep sounds. Best used when you have another footstep sound addon."},
            {name = "iw4_cl_footstep_volume", label = "Footstep Volume",
                help = "How loud the footstep, landing and gear rattle sounds are."},
            {name = "iw4_cl_prone_thud", label = "Prone Thud",
                help = "Enable/Disable the custom prone sounds"},
            {name = "iw4_cl_voice", label = "Voice",
                choices = {"Auto", "Male", "Female", "Male (Russian)", "Female (Russian)"}},
            {name = "iw4_cl_pain_audio", label = "Low Health Hearing",
                help = "Enable/Disable the muffled hearing at low health."}
        }
    }
}

local SERVER_GROUPS = {
    {
        title = "General",
        settings = {
            {name = "iw4_enabled", label = "MW2 Player Movement",
                help = "Enable/Disable the addon."},
            {name = "iw4_animations", label = "MW2 Player Animations",
                help = "Enable/Disable MW2 player animations."},
            {name = "iw4_explosion_deaths", label = "Explosion Death Animations",
                help = "Enable/Disable the flailing explosion deaths (MW2 singleplayer's). Off plays MW2 multiplayer's."}
        }
    },
    {
        title = "Movement",
        settings = {
            {name = "iw4_prone", label = "Prone", help = "Allow Proning."},
            {name = "iw4_mantle", label = "Mantling", help = "Allow Mantling."},
            {name = "iw4_sprint_unlimited", label = "Unlimited Sprint",
                help = "Allow unlimited sprint without Marathon."},
            {name = "iw4_fall_damage", label = "Fall Damage",
                help = "Enable/Disable MW2 fall damage."}
        }
    },
    {
        title = "Combat",
        settings = {
            {name = "iw4_health_regen", label = "Health Regeneration",
                help = "Enable/Disable MW2 health regen."},
            {name = "iw4_hitsounds", label = "Hit Feedback",
                help = "Enable/Disable hitmarker Sounds."},
            {name = "iw4_flesh_impacts", label = "Flesh Impacts",
                help = "Enable/Disable flesh impacts for everyone."},
            {name = "iw4_no_bullet_pushback", label = "MW2 Knockback",
                help = "No more insane bullet pushback when getting shot."},
            {name = "iw4_death_drop", label = "Death Weapon Drop",
                help = "Enable/Disable CoD weapon dropping."},
            {name = "iw4_weapon_pickup", label = "Weapon Pickup",
                help = "Enable/Disable picking up dropped weapons."},
            {name = "iw4_shellshock", label = "Explosion Shellshock",
                help = "Enable/Disable the short slowdown and screen effect when an explosion hurts you."},
            {name = "iw4_death_sounds", label = "Death Sounds",
                help = "Enable/Disable MW2 death screams (Ghosts' female voice for female players)."}
        }
    },
    {
        title = "Health",
        settings = {
            {name = "iw4_max_health", label = "Max Health", lockedBy = "iw4_hardcore",
                help = "Health players spawn with. MW2: 100."},
            {name = "iw4_health_regen_time", label = "Regen Delay", lockedBy = "iw4_hardcore",
                help = "Seconds before health regenerates. 0 turns regen off like Hardcore. MW2: 5."}
        }
    },
    {
        title = "Movement Tuning",
        settings = {
            {name = "iw4_move_speed", label = "Move Speed", help = "How fast players move. MW2: 190."},
            {name = "iw4_sprint_time", label = "Sprint Time", help = "Seconds of sprint without Marathon. MW2: 4."},
            {name = "iw4_jump_height", label = "Jump Height", help = "How high players jump. MW2: 39."},
            {name = "iw4_gravity", label = "Gravity", help = "Player gravity. MW2: 800."},
            {name = "iw4_fall_damage_min", label = "Fall Damage Height",
                help = "Falls higher than this hurt. MW2: 128."},
            {name = "iw4_fall_damage_max", label = "Max Fall Damage Height",
                help = "Falls this high do 100 damage. MW2: 300."}
        }
    },
    {
        title = "Gameplay Modifiers",
        settings = {
            {name = "iw4_hardcore", label = "Hardcore",
                help = "Enable/Disable MW2 Hardcore health: 30 max health, no regen."},
            {name = "iw4_almighty_push", label = "Almighty Push",
                help = "Enable/Disable getting launched when you walk into vehicles and other physics objects."},
            {name = "iw4_headshots_only", label = "Headshots Only", choices = {"Off", "On", "One Shot"},
                help = "Only headshots and melee hurt players and NPCs. One Shot makes every headshot a kill."},
            {name = "iw4_thirdperson", label = "Third Person", choices = {"Off", "Player Choice", "Everyone"},
                help = "MW2's third person camera. Player Choice lets everyone turn it on in their own menu."}
        }
    }
}

local CONTROLS = {
    "Crouch Key: Tap to crouch or stand back up, hold to go prone (hold again while prone to stand).",
    "Optional Binds: iw4_togglecrouch, iw4_toggleprone, iw4_gocrouch, iw4_goprone, and the hold binds +iw4_prone and +iw4_movedown. Example: bind c iw4_toggleprone"
}

local canEdit = false
local accessCheckedAt = nil

local function CanEdit()
    local now = RealTime()
    if accessCheckedAt == nil or now - accessCheckedAt >= ACCESS_REFRESH then
        accessCheckedAt = now
        local ply = LocalPlayer()
        if IsValid(ply) then
            Settings.HasAccess(ply, function(allowed)
                canEdit = allowed
            end)
        end
    end
    return canEdit
end

local function AddGroup(panel, title)
    local form = vgui.Create("DForm", panel)
    form:SetName(title)
    panel:AddItem(form)
    return form
end

local function AddChoice(form, entry)
    local cvar = Settings.Get(entry.name).cvar
    local combo = form:ComboBox(entry.label)
    for index, choice in ipairs(entry.choices) do
        combo:AddChoice(choice, index - 1)
    end
    combo:ChooseOptionID(cvar:GetInt() + 1)
    combo.OnSelect = function(_, _, _, value)
        cvar:SetInt(value)
    end
    combo.Think = function()
        local id = cvar:GetInt() + 1
        if combo:GetSelectedID() ~= id then combo:ChooseOptionID(id) end
    end
end

local function AddPlayerSetting(form, entry)
    if entry.choices ~= nil then
        AddChoice(form, entry)
        return
    end
    local setting = Settings.Get(entry.name)
    if setting.min ~= nil then
        form:NumSlider(entry.label, entry.name, setting.min, setting.max, setting.decimals or 0)
        form:ControlHelp(entry.help)
        return
    end
    form:CheckBox(entry.label, entry.name)
    form:ControlHelp(entry.help)
end

local function Locked(entry)
    return entry.lockedBy ~= nil and IW4.Setting(entry.lockedBy)
end

local function AddServerSlider(form, entry)
    local setting = Settings.Get(entry.name)
    local cvar = setting.cvar
    local slider = form:NumSlider(entry.label, nil, setting.min, setting.max, setting.decimals)
    local syncing, pending, pendingUntil = false, nil, 0
    local unsent, sendAt = nil, 0

    local function Show(value)
        if slider:GetValue() == value then return end
        syncing = true
        slider:SetValue(value)
        syncing = false
    end

    Show(cvar:GetFloat())

    slider.Think = function()
        local now = RealTime()
        if unsent ~= nil and now >= sendAt then
            pending, pendingUntil = unsent, now + PENDING_TIMEOUT
            Settings.Request(entry.name, unsent)
            unsent = nil
        end
        local value = cvar:GetFloat()
        if pending ~= nil and (value == pending or now > pendingUntil) then pending = nil end
        if pending ~= nil then value = pending end
        if unsent == nil and not slider:IsEditing() then Show(value) end
        local editable = CanEdit() and not Locked(entry)
        if slider:IsEnabled() ~= editable then slider:SetEnabled(editable) end
    end

    slider.OnValueChanged = function(_, value)
        if syncing then return end
        if not CanEdit() or Locked(entry) then
            Show(cvar:GetFloat())
            return
        end
        unsent, sendAt = math_Round(value, setting.decimals), RealTime() + SLIDER_SEND_DELAY
    end

    form:ControlHelp(entry.help)
end

local function AddServerChoice(form, entry)
    local cvar = Settings.Get(entry.name).cvar
    local combo = form:ComboBox(entry.label)
    for index, choice in ipairs(entry.choices) do
        combo:AddChoice(choice, index - 1)
    end
    local syncing, pending, pendingUntil = false, nil, 0

    local function Show(value)
        local id = value + 1
        if combo:GetSelectedID() == id then return end
        syncing = true
        combo:ChooseOptionID(id)
        syncing = false
    end

    Show(cvar:GetInt())

    combo.Think = function()
        local value = cvar:GetInt()
        if pending ~= nil and (value == pending or RealTime() > pendingUntil) then pending = nil end
        if pending ~= nil then value = pending end
        Show(value)
        local editable = CanEdit()
        if combo:IsEnabled() ~= editable then combo:SetEnabled(editable) end
    end

    combo.OnSelect = function(_, _, _, value)
        if syncing then return end
        if not CanEdit() then
            Show(cvar:GetInt())
            return
        end
        pending, pendingUntil = value, RealTime() + PENDING_TIMEOUT
        Settings.Request(entry.name, value)
    end

    form:ControlHelp(entry.help)
end

local function AddServerSetting(form, entry)
    if entry.choices ~= nil then
        AddServerChoice(form, entry)
        return
    end
    if Settings.Get(entry.name).numeric then
        AddServerSlider(form, entry)
        return
    end
    local cvar = Settings.Get(entry.name).cvar
    local box = form:CheckBox(entry.label)
    local syncing, pending, pendingUntil = false, nil, 0

    local function Show(value)
        if box:GetChecked() == value then return end
        syncing = true
        box:SetChecked(value)
        syncing = false
    end

    Show(cvar:GetBool())

    box.Think = function()
        local value = cvar:GetBool()
        if pending ~= nil and (value == pending or RealTime() > pendingUntil) then pending = nil end
        if pending ~= nil then value = pending end
        Show(value)
        if IsValid(box.Button) then box.Button:SetEnabled(CanEdit()) end
    end

    box.OnChange = function(_, checked)
        if syncing then return end
        if not CanEdit() then
            Show(cvar:GetBool())
            return
        end
        pending, pendingUntil = checked, RealTime() + PENDING_TIMEOUT
        Settings.Request(entry.name, checked)
    end

    form:ControlHelp(entry.help)
end

local function ResetPlayerSettings()
    for _, setting in ipairs(Settings.CLIENT) do
        setting.cvar:SetString(setting.default)
    end
end

local function ResetServerSettings()
    if not CanEdit() then return end
    for _, setting in ipairs(Settings.SERVER) do
        local default = tonumber(setting.default)
        if setting.cvar:GetFloat() ~= default then Settings.Request(setting.name, default) end
    end
end

local function BuildPlayerPanel(panel)
    panel:Help("Your own HUD and sound options.")
    for _, group in ipairs(PLAYER_GROUPS) do
        local form = AddGroup(panel, group.title)
        for _, entry in ipairs(group.settings) do
            AddPlayerSetting(form, entry)
        end
    end

    local controls = AddGroup(panel, "Controls")
    for _, line in ipairs(CONTROLS) do
        controls:Help(line)
    end

    panel:Button("Reset to defaults").DoClick = ResetPlayerSettings
end

local function BuildServerPanel(panel)
    panel:Help("Rules for everyone on the server. Changing them needs admin, or the \"" .. Settings.PRIVILEGE
        .. "\" permission from your admin mod.")
    for _, group in ipairs(SERVER_GROUPS) do
        local form = AddGroup(panel, group.title)
        for _, entry in ipairs(group.settings) do
            AddServerSetting(form, entry)
        end
    end

    panel:Button("Reset to defaults").DoClick = ResetServerSettings
end

hook.Add("AddToolMenuCategories", "IW4_Settings", function()
    spawnmenu.AddToolCategory("Utilities", CATEGORY, CATEGORY)
end)

hook.Add("PopulateToolMenu", "IW4_Settings", function()
    spawnmenu.AddToolMenuOption("Utilities", CATEGORY, "iw4_player", "Player", "", "", BuildPlayerPanel)
    spawnmenu.AddToolMenuOption("Utilities", CATEGORY, "iw4_server", "Server", "", "", BuildServerPanel)
end)
