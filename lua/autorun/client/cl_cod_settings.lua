if SERVER then return end

local NET_UPDATE_CONFIG = "IW4_Update_Config"

local CONFIG_PANEL_BG = Color(245, 245, 245, 255)
local CONFIG_PANEL_BORDER = Color(210, 210, 210, 255)
local CONFIG_TITLE_COLOR = Color(0, 0, 0, 255)
local CONFIG_TEXT_COLOR = Color(0, 0, 0, 255)
local CONFIG_SUBTEXT_COLOR = Color(35, 35, 35, 255)
local CLIENT_CAMERA_SETTINGS = {
    { label = "Sprint Viewbob", cvar = "iw4_cl_sprint_viewbob", help = "Adds IW4-style camera movement while sprinting." },
    { label = "Landing Viewbob", cvar = "iw4_cl_landing_viewbob", help = "Adds a small camera dip when hitting the ground." },
    { label = "Stance Smoothing", cvar = "iw4_cl_stance_smooth", help = "Smooths the camera height through crouch and prone changes at render rate." },
    { label = "Stance HUD Icon", cvar = "iw4_cl_stance_hud", help = "Bottom-left stand/crouch/prone indicator." },
}

local CLIENT_FOOTSTEP_SETTINGS = {
    { label = "MW2 Footstep Sounds", cvar = "iw4_cl_footsteps", help = "Use the custom MW2 footstep sound set locally." },
    { label = "MW2 Timing", cvar = "iw4_cl_footstep_timing", help = "When disabled, footsteps use the engine's default timing." },
    { label = "Gear Foley", cvar = "iw4_cl_foley", help = "Play cloth and gear movement sounds." },
    { label = "Landing Sounds", cvar = "iw4_cl_landing_sound", help = "Play IW4-style landing impact sounds." },
}

local CLIENT_TERRAIN_SETTINGS = {
    { label = "Stone / Concrete", cvar = "iw4_cl_foot_stone" },
    { label = "Dirt / Gravel", cvar = "iw4_cl_foot_dirt" },
    { label = "Grass", cvar = "iw4_cl_foot_grass" },
    { label = "Metal", cvar = "iw4_cl_foot_metal" },
    { label = "Wood", cvar = "iw4_cl_foot_wood" },
    { label = "Carpet / Soft", cvar = "iw4_cl_foot_carpet" },
    { label = "Snow / Ice", cvar = "iw4_cl_foot_snow" },
    { label = "Water", cvar = "iw4_cl_foot_water" },
    { label = "Mud", cvar = "iw4_cl_foot_mud" },
    { label = "Glass", cvar = "iw4_cl_foot_glass" },
}

local SERVER_SETTING_GROUPS = {
    {
        title = "System",
        description = "Global enable switches for the IW4 movement layer.",
        toggles = {
            { label = "Enable IW4 Movement", cvar = "iw4_enabled", help = "Master toggle for the movement system." },
        }
    },
    {
        title = "Movement",
        description = "Core speed, jump, ADS, and stamina behavior.",
        toggles = {
            { label = "MW2 Movement Speeds", cvar = "iw4_mw2_speed", help = "Use IW4-like walk and sprint speeds instead of vanilla movement speeds." },
            { label = "ADS Walk Slowdown", cvar = "iw4_ads_slowdown", help = "Reduce walk speed while aiming down sights." },
            { label = "Jump Penalty", cvar = "iw4_jump_penalty", help = "Apply jump power drain and landing slowdown." },
            { label = "Sprint Stamina", cvar = "iw4_sprint_stamina", help = "Drain and recover stamina during sprinting." },
            { label = "No Bullet Pushback", cvar = "iw4_no_bullet_pushback", help = "Bullets no longer shove players (CoD hit response). Explosions still push." },
            { label = "Hit Sounds", cvar = "iw4_hitsounds", help = "MW2 flesh impacts on bullet hits and the headshot ping for the attacker." },
            { label = "Strafe Jumping", cvar = "iw4_strafejump", help = "Campaign speedrun tech: build speed mid-air with diagonal strafes and smooth turns. Off is stock MW2 MP air control." },
            { label = "Death Weapon Drop", cvar = "iw4_death_drop", help = "Drop your last primary weapon where you died, MW2 style. Empty guns stay holstered." },
            { label = "Health Regen", cvar = "iw4_health_regen", help = "MW2 regeneration: healing starts 5 seconds after the last hit." },
            { label = "Weapon Pickup", cvar = "iw4_weapon_pickup", help = "Dropped guns need [use] to swap instead of auto-pickup; walking over a carried gun's twin takes its ammo." },
        }
    },
    {
        title = "Prone",
        description = "Crouch-hold prone mechanics and crawl collision tuning.",
        toggles = {
            { label = "Enable Prone", cvar = "iw4_prone_enabled", help = "Allow tap-to-crouch and hold-to-prone behavior." },
        },
        sliders = {
        }
    },
    {
        title = "Traversal",
        description = "Mantle and ladder weapon presentation controls.",
        toggles = {
            { label = "Enable Mantling", cvar = "iw4_mantle_enabled", help = "Allow IW4-style mantle and vault traversal." },
            { label = "Mantle Weapon Lower", cvar = "iw4_mantle_holster", help = "Temporarily hide or lower weapons while mantling." },
            { label = "Ladder Weapon Handling", cvar = "iw4_ladder_holster", help = "Lower the weapon and block firing/reloading while climbing ladders." },
        }
    },
    {
        title = "Footsteps",
        description = "Server-side footstep rules and sound occlusion.",
        toggles = {
            { label = "Silent Crouch / Prone Walk", cvar = "iw4_silent_crouch", help = "Suppress footsteps while crouching or crawling." },
            { label = "Silent ADS Walk", cvar = "iw4_silent_ads", help = "Suppress footsteps while walking in ADS." },
            { label = "Wall Occlusion", cvar = "iw4_wall_occlusion", help = "Muffle footsteps heard through walls." },
        }
    },
}

local function CreateConfigText(parent, text, font, color, marginLeft, marginTop, marginRight, marginBottom)
    local label = vgui.Create("DLabel", parent)
    label:Dock(TOP)
    label:DockMargin(marginLeft or 0, marginTop or 0, marginRight or 0, marginBottom or 0)
    label:SetFont(font or "DermaDefault")
    label:SetTextColor(color or CONFIG_TEXT_COLOR)
    label:SetWrap(true)
    label:SetAutoStretchVertical(true)
    label:SetText(text or "")
    if label.SetDark then
        label:SetDark(true)
    end

    return label
end

local function CreateConfigSection(panel, title, description)
    local section = vgui.Create("DPanel")
    section:Dock(TOP)
    section:DockMargin(8, 8, 8, 0)
    section:DockPadding(12, 10, 12, 10)
    section.Paint = function(_, w, h)
        draw.RoundedBox(0, 0, 0, w, h, CONFIG_PANEL_BG)
        surface.SetDrawColor(CONFIG_PANEL_BORDER)
        surface.DrawOutlinedRect(0, 0, w, h, 1)
    end
    section.PerformLayout = function(self)
        self:SizeToChildren(false, true)
    end

    CreateConfigText(section, title, "DermaDefaultBold", CONFIG_TITLE_COLOR)
    if description and description ~= "" then
        CreateConfigText(section, description, "DermaDefault", CONFIG_SUBTEXT_COLOR, 0, 4, 0, 0)
    end

    local content = vgui.Create("DPanel", section)
    content:Dock(TOP)
    content:DockMargin(0, 10, 0, 0)
    content.Paint = nil
    content.PerformLayout = function(self)
        self:SizeToChildren(false, true)
    end

    panel:AddItem(section)
    return content
end

local function CreateCollapsibleSection(panel, title, description, expanded)
    local category = vgui.Create("DCollapsibleCategory")
    category:SetLabel(title)
    category:SetExpanded(expanded ~= false)
    category:DockMargin(8, 8, 8, 0)
    local contents = vgui.Create("DPanel", category)
    contents:DockPadding(12, 8, 12, 8)
    contents.Paint = function(_, w, h)
        draw.RoundedBox(0, 0, 0, w, h, CONFIG_PANEL_BG)
    end
    contents.PerformLayout = function(self)
        self:SizeToChildren(false, true)
    end
    category:SetContents(contents)
    if description and description ~= "" then
        CreateConfigText(contents, description, "DermaDefault", CONFIG_SUBTEXT_COLOR, 0, 0, 0, 8)
    end

    panel:AddItem(category)
    return contents
end

local function IsServerConfigEditor()
    local ply = LocalPlayer()
    if not IsValid(ply) then return false end
    return ply:GetNW2Bool("IW4CanEditConfig", ply:IsAdmin())
end

local function SendServerConfigUpdate(cvarName, value)
    net.Start(NET_UPDATE_CONFIG)
    net.WriteString(cvarName)
    net.WriteString(tostring(value))
    net.SendToServer()
end

local function GetLocalCvarBool(cvarName, defaultValue)
    local conVar = GetConVar(cvarName)
    if not conVar then return defaultValue and true or false end
    return conVar:GetBool()
end

local function GetLocalCvarFloat(cvarName, defaultValue)
    local conVar = GetConVar(cvarName)
    if not conVar then return defaultValue end
    return conVar:GetFloat()
end

local function GetServerConfigDefault(cvarName, fallback)
    local def = IW4Config and IW4Config.ServerConfigDefsByName and IW4Config.ServerConfigDefsByName[cvarName]
    if not def then return fallback end
    return tonumber(def.default) or fallback
end

local function GetServerCvarBool(cvarName)
    local defaultValue = tobool(GetServerConfigDefault(cvarName, 0))
    if IW4Config and IW4Config.GetServerBool then
        return IW4Config.GetServerBool(cvarName, defaultValue)
    end

    local cvar = GetConVar(cvarName)
    return cvar and cvar:GetBool() or defaultValue
end

local function GetServerCvarFloat(cvarName, defaultValue)
    defaultValue = GetServerConfigDefault(cvarName, defaultValue)
    if IW4Config and IW4Config.GetServerFloat then
        return IW4Config.GetServerFloat(cvarName, defaultValue)
    end

    local cvar = GetConVar(cvarName)
    return cvar and cvar:GetFloat() or defaultValue
end

local function AddConfigToggle(parent, label, helpText, getValue, setValue, canEdit)
    canEdit = canEdit or function() return true end

    local row = vgui.Create("DPanel", parent)
    row:Dock(TOP)
    row:DockMargin(0, 0, 0, 10)
    row.Paint = nil
    row.PerformLayout = function(self)
        self:SizeToChildren(false, true)
    end

    local syncing = false
    local checkBox = vgui.Create("DCheckBoxLabel", row)
    checkBox:Dock(TOP)
    checkBox:SetText(label)
    checkBox:SetValue(getValue() and 1 or 0)
    checkBox:SizeToContents()
    if IsValid(checkBox.Label) then
        checkBox.Label:SetFont("DermaDefaultBold")
        checkBox.Label:SetTextColor(CONFIG_TEXT_COLOR)
        if checkBox.Label.SetDark then
            checkBox.Label:SetDark(true)
        end
    end

    checkBox.Think = function(self)
        local expected = getValue() and true or false
        if self:GetChecked() ~= expected then
            syncing = true
            self:SetChecked(expected)
            syncing = false
        end

        if IsValid(self.Label) then
            self.Label:SetTextColor(CONFIG_TEXT_COLOR)
        end

        if IsValid(self.Button) then
            self.Button:SetEnabled(canEdit())
        end
    end

    checkBox.OnChange = function(self, checked)
        if syncing then return end
        if not canEdit() then
            syncing = true
            self:SetChecked(getValue())
            syncing = false
            return
        end

        setValue(checked)
    end

    if helpText and helpText ~= "" then
        CreateConfigText(row, helpText, "DermaDefault", CONFIG_SUBTEXT_COLOR, 24, 2, 0, 0)
    end
end

local function AddConfigSlider(parent, label, helpText, getValue, setValue, minValue, maxValue, decimals, canEdit)
    canEdit = canEdit or function() return true end
    decimals = decimals or 0

    local row = vgui.Create("DPanel", parent)
    row:Dock(TOP)
    row:DockMargin(0, 0, 0, 12)
    row.Paint = nil
    row.PerformLayout = function(self)
        self:SizeToChildren(false, true)
    end

    local slider = vgui.Create("DNumSlider", row)
    slider:Dock(TOP)
    slider:SetText(label)
    slider:SetMinMax(minValue, maxValue)
    slider:SetDecimals(decimals)
    slider:SetValue(getValue())
    if IsValid(slider.Label) then
        slider.Label:SetFont("DermaDefaultBold")
        slider.Label:SetTextColor(CONFIG_TEXT_COLOR)
        if slider.Label.SetDark then
            slider.Label:SetDark(true)
        end
    end

    local syncing = false
    slider.Think = function(self)
        local expected = getValue()
        if math.abs((self:GetValue() or minValue) - expected) > 0.001 then
            syncing = true
            self:SetValue(expected)
            syncing = false
        end

        self:SetEnabled(canEdit())
    end

    slider.OnValueChanged = function(_, value)
        if syncing then return end
        if not canEdit() then
            syncing = true
            slider:SetValue(getValue())
            syncing = false
            return
        end

        if decimals > 0 then
            setValue(string.format("%." .. decimals .. "f", value))
        else
            setValue(tostring(math.Round(value)))
        end
    end

    if helpText and helpText ~= "" then
        CreateConfigText(row, helpText, "DermaDefault", CONFIG_SUBTEXT_COLOR, 0, 2, 0, 0)
    end
end

local function AddConfigButton(parent, label, helpText, command)
    local row = vgui.Create("DPanel", parent)
    row:Dock(TOP)
    row:DockMargin(0, 0, 0, 10)
    row.Paint = nil
    row.PerformLayout = function(self)
        self:SizeToChildren(false, true)
    end

    local button = vgui.Create("DButton", row)
    button:Dock(TOP)
    button:SetTall(24)
    button:SetText(label)
    button.DoClick = function()
        RunConsoleCommand(command)
    end

    if helpText and helpText ~= "" then
        CreateConfigText(row, helpText, "DermaDefault", CONFIG_SUBTEXT_COLOR, 0, 4, 0, 0)
    end
end

local function AddLocalToggle(parent, setting)
    AddConfigToggle(
        parent,
        setting.label,
        setting.help or "",
        function()
            return GetLocalCvarBool(setting.cvar, true)
        end,
        function(checked)
            RunConsoleCommand(setting.cvar, checked and "1" or "0")
        end
    )
end

local function AddServerToggle(parent, setting)
    AddConfigToggle(
        parent,
        setting.label,
        setting.help or "",
        function()
            return GetServerCvarBool(setting.cvar)
        end,
        function(checked)
            SendServerConfigUpdate(setting.cvar, checked and "1" or "0")
        end,
        IsServerConfigEditor
    )
end

local function AddServerSlider(parent, setting)
    AddConfigSlider(
        parent,
        setting.label,
        setting.help or "",
        function()
            return GetServerCvarFloat(setting.cvar, setting.min)
        end,
        function(value)
            SendServerConfigUpdate(setting.cvar, value)
        end,
        setting.min,
        setting.max,
        setting.decimals or 0,
        IsServerConfigEditor
    )
end

local function PopulateClientSettings(panel)
    local clientSection = CreateConfigSection(
        panel,
        "Client Settings",
        "These options only affect your local experience."
    )
    CreateConfigText(clientSection, "Camera", "DermaDefaultBold", CONFIG_TITLE_COLOR, 0, 0, 0, 8)
    for _, setting in ipairs(CLIENT_CAMERA_SETTINGS) do
        AddLocalToggle(clientSection, setting)
    end

    CreateConfigText(clientSection, "Footsteps", "DermaDefaultBold", CONFIG_TITLE_COLOR, 0, 4, 0, 8)
    for _, setting in ipairs(CLIENT_FOOTSTEP_SETTINGS) do
        AddLocalToggle(clientSection, setting)
    end

    AddConfigSlider(
        clientSection,
        "Footstep Volume",
        "Local volume for custom MW2 footstep sounds.",
        function()
            return GetLocalCvarFloat("iw4_cl_footstep_volume", 0.55)
        end,
        function(value)
            RunConsoleCommand("iw4_cl_footstep_volume", value)
        end,
        0,
        1,
        2
    )
    CreateConfigText(clientSection, "Prone", "DermaDefaultBold", CONFIG_TITLE_COLOR, 0, 4, 0, 4)
    CreateConfigText(clientSection, "Crouch key: tap = crouch toggle, hold = prone.", "DermaDefault", CONFIG_SUBTEXT_COLOR, 0, 0, 0, 2)
    AddConfigButton(clientSection, "Test Prone Toggle", "Optional manual prone bind: bind c \"iw4_prone_toggle\"", "iw4_prone_toggle")
    local terrainSection = CreateCollapsibleSection(
        panel,
        "Terrain Sounds",
        "Choose which local MW2 footstep material families can play.",
        true
    )
    for _, setting in ipairs(CLIENT_TERRAIN_SETTINGS) do
        AddLocalToggle(terrainSection, setting)
    end
end

local function PopulateServerSettings(panel)
    local serverSection = CreateConfigSection(
        panel,
        "Server Settings",
        "These options affect the whole server and require IW4 config access to change. Unauthorized changes are rejected server-side."
    )
    if not IW4Config or not IW4Config.IsServerEditableConVar then
        CreateConfigText(serverSection, "Server settings are still loading. Reopen this panel after the game finishes loading.", "DermaDefault", CONFIG_SUBTEXT_COLOR, 0, 0, 0, 0)
        return
    end

    if not IsServerConfigEditor() then
        CreateConfigText(serverSection, "You can view server-wide settings here, but only admins or users with IW4 config access can change them.", "DermaDefault", CONFIG_SUBTEXT_COLOR, 0, 0, 0, 8)
    end

    for groupIndex, group in ipairs(SERVER_SETTING_GROUPS) do
        if groupIndex > 1 then
            CreateConfigText(serverSection, group.title, "DermaDefaultBold", CONFIG_TITLE_COLOR, 0, 8, 0, 4)
        else
            CreateConfigText(serverSection, group.title, "DermaDefaultBold", CONFIG_TITLE_COLOR, 0, 0, 0, 4)
        end

        if group.description and group.description ~= "" then
            CreateConfigText(serverSection, group.description, "DermaDefault", CONFIG_SUBTEXT_COLOR, 0, 0, 0, 8)
        end

        for _, setting in ipairs(group.toggles or {}) do
            AddServerToggle(serverSection, setting)
        end

        for _, setting in ipairs(group.sliders or {}) do
            AddServerSlider(serverSection, setting)
        end
    end
end

hook.Add("AddToolMenuCategories", "IW4_ToolCategory", function()
    spawnmenu.AddToolCategory("Utilities", "IW4 Movement", "#IW4 Movement")
end)
hook.Add("PopulateToolMenu", "IW4_Settings", function()
    spawnmenu.AddToolMenuOption("Utilities", "IW4 Movement", "iw4_config", "Config", "", "", function(panel)
        panel:ClearControls()
        CreateConfigText(panel, "IW4 Movement Mechanics", "DermaLarge", CONFIG_TITLE_COLOR, 8, 8, 8, 0)
        CreateConfigText(panel, "Tidy client and server settings for MW2-style movement, traversal, prone, and footstep behavior.", "DermaDefault", CONFIG_SUBTEXT_COLOR, 8, 4, 8, 0)
        PopulateClientSettings(panel)
        PopulateServerSettings(panel)
    end)
end)
