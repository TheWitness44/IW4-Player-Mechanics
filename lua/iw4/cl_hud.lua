local IW4 = IW4

local IsValid = IsValid
local LocalPlayer = LocalPlayer
local RealTime = RealTime
local ScrH = ScrH
local ScrW = ScrW
local bit_band = bit.band
local input_LookupKeyBinding = input.LookupKeyBinding
local ipairs = ipairs
local math_abs = math.abs
local math_floor = math.floor
local math_min = math.min
local pairs = pairs
local string_byte = string.byte
local string_lower = string.lower
local surface_DrawPoly = surface.DrawPoly
local surface_SetDrawColor = surface.SetDrawColor
local surface_SetMaterial = surface.SetMaterial

local PMF = IW4.PMF
local BUTTON = IW4.BUTTON
local INT = IW4.STATE_INT
local Input = IW4.Input
local Weapons = IW4.Weapons
local WeaponDrop = IW4.WeaponDrop
local FONTS = IW4.HUD_FONTS
local STRINGS = IW4.HUD_STRINGS

local enabled = IW4.ClientSetting("iw4_cl_stance_hud")
local hintPrints = IW4.ClientSetting("iw4_cl_stance_hints")
local position = IW4.ClientSetting("iw4_cl_stance_hud_pos")
local hitmarker = IW4.ClientSetting("iw4_cl_hitmarker")

local HUD_FADE_STANCE = 1700
local HUD_FADE_TIME = 700
local HINT_TIME = 3000
local HINT_FADE_TIME = 1000
local INVALID_CMD_DURATION = 1800
local INVALID_CMD_BLINK = 600
local STANCE_BUTTONS = BUTTON.PRONE + BUTTON.CROUCH + BUTTON.DOWN

local VIRTUAL_WIDTH = 640
local VIRTUAL_HEIGHT = 480
local VIRTUAL_ASPECT = 1.333333373069763
local ALIGN_CENTER = 2
local ALIGN_ADJUSTABLE_MIN = 8
local ALIGN_ADJUSTABLE_MAX = 10
local FONT_UNIT = 48
local FALLBACK_GLYPH = 46
local UI_SMALL_FONT = 0.25
local UI_BIG_FONT = 0.4000000059604645
local UI_EXTRA_BIG_FONT = 0.550000011920929

local HEALTH_X, HEALTH_TOP = 16, -48
local ICON_SIZE = 80
local ICON_CONTENT_BOTTOM = 58
local ICON_GAP = 4
local LAYOUTS = {
    [0] = {x = -84, y = -76, w = -ICON_SIZE, h = ICON_SIZE, horz = ALIGN_ADJUSTABLE_MAX},
    [1] = {x = HEALTH_X, y = HEALTH_TOP - ICON_GAP - ICON_CONTENT_BOTTOM, w = ICON_SIZE, h = ICON_SIZE,
        horz = ALIGN_ADJUSTABLE_MIN}
}
local STANCE_TEXT_SCALE = 0.550000011920929
local HINT_SPACING = 1.5
local DENIED_X, DENIED_Y = 0, -130
local FEEDBACK_X, FEEDBACK_Y, FEEDBACK_W, FEEDBACK_H = -12, -12, 24, 48
local FEEDBACK_FADE = 1000
local FEEDBACK_SCAVENGER = 3
local FEEDBACK_SHAPES = {[FEEDBACK_SCAVENGER] = {x = -36, y = 32, w = 64, h = 32, fade = 2500}}
local FEEDBACK_BITS = 2
local HINT_X, HINT_Y, HINT_W, HINT_H = 0, 70, 40, 40
local HINT_TEXT_SCALE = 0.375
local HINT_FADE_TIME = 100
local HINT_ICON_WIDE, HINT_ICON_TALL = 2, 1
local HINT_ICON_DROP = 1.5
local SELECTION_MARGIN = 6
local DENIED_TEXT_SCALE = 0.375

local CARET, ZERO, NINE = 94, 48, 57
local NEWLINE, CARRIAGE = 10, 13

local STAND, CROUCH, PRONE = IW4.Stance.STAND, IW4.Stance.CROUCH, IW4.Stance.PRONE

local COLOR_CODES = {
    [0] = {0, 0, 0},
    [1] = {255, 92, 92},
    [2] = {0, 255, 0},
    [3] = {255, 255, 0},
    [4] = {0, 0, 255},
    [5] = {0, 255, 255},
    [6] = {255, 92, 255}
}

local HINT_STRINGS = {"PLATFORM_STANCEHINT_STAND", "PLATFORM_STANCEHINT_CROUCH", "PLATFORM_STANCEHINT_PRONE"}

local HINT_COMMANDS = {
    [STAND] = {
        {},
        {"gocrouch", "togglecrouch", "lowerstance", "+movedown"},
        {"goprone", "+prone"}
    },
    [CROUCH] = {
        {"+gostand", "raisestance", "+moveup"},
        {},
        {"goprone", "lowerstance", "toggleprone", "+prone"}
    },
    [PRONE] = {
        {"+gostand", "toggleprone"},
        {"gocrouch", "togglecrouch", "raisestance", "+movedown", "+moveup"},
        {}
    }
}

local BINDS = {
    ["+activate"] = {"+use"},
    ["+gostand"] = {"+jump"},
    togglecrouch = {"iw4_togglecrouch", "+duck"},
    gocrouch = {"iw4_gocrouch"},
    ["+movedown"] = {"+iw4_movedown"},
    goprone = {"iw4_goprone"},
    ["+prone"] = {"+iw4_prone"},
    toggleprone = {"iw4_toggleprone"},
    weapnext = {"invnext"}
}

local DENIED_STRINGS = {
    {"GAME_STAND_BLOCKED", "GAME_STAND_BLOCKED_WEAPON"},
    {"GAME_CROUCH_BLOCKED", "GAME_CROUCH_BLOCKED_WEAPON"},
    {"CGAME_PRONE_BLOCKED", "CGAME_PRONE_BLOCKED_WEAPON"}
}

local fontMaterial = Material("iw4/hud/gamefonts_pc.png", "smooth")
local STANCE_MATERIALS = {
    [STAND] = Material("iw4/hud/stance_stand.png", "smooth"),
    [CROUCH] = Material("iw4/hud/stance_crouch.png", "smooth"),
    [PRONE] = Material("iw4/hud/stance_prone.png", "smooth")
}

local FEEDBACK_MATERIALS = {
    [0] = Material("iw4/hud/damage_feedback.png", "smooth"),
    [1] = Material("iw4/hud/damage_feedback_blastshield.png", "smooth"),
    [2] = Material("iw4/hud/damage_feedback_endgame.png", "smooth"),
    [3] = Material("iw4/hud/scavenger_pickup.png", "smooth")
}

local KEYS = {}

local function AddKey(code, keynum, name)
    if code == nil then return end
    KEYS[#KEYS + 1] = {code = code, keynum = keynum, name = name}
end

local function BuildKeys()
    for i = 0, 9 do
        AddKey(KEY_0 + i, ZERO + i, string.char(ZERO + i))
    end
    for i = 0, 25 do
        AddKey(KEY_A + i, 97 + i, string.char(65 + i))
    end
    local printable = {
        {KEY_LBRACKET, "["}, {KEY_RBRACKET, "]"}, {KEY_SEMICOLON, ";"}, {KEY_APOSTROPHE, "'"},
        {KEY_BACKQUOTE, "`"}, {KEY_COMMA, ","}, {KEY_PERIOD, "."}, {KEY_SLASH, "/"}, {KEY_BACKSLASH, "\\"},
        {KEY_MINUS, "-"}, {KEY_EQUAL, "="}
    }
    for _, key in ipairs(printable) do
        AddKey(key[1], string_byte(key[2]), key[2])
    end
    local named = {
        {KEY_TAB, 9, "KEY_TAB"}, {KEY_ENTER, 13, "KEY_ENTER"}, {KEY_ESCAPE, 27, "KEY_ESCAPE"},
        {KEY_SPACE, 32, "KEY_SPACE"}, {KEY_BACKSPACE, 127, "KEY_BACKSPACE"}, {KEY_CAPSLOCK, 151, "KEY_CAPSLOCK"},
        {KEY_BREAK, 153, "KEY_PAUSE"}, {KEY_UP, 154, "KEY_UPARROW"}, {KEY_DOWN, 155, "KEY_DOWNARROW"},
        {KEY_LEFT, 156, "KEY_LEFTARROW"}, {KEY_RIGHT, 157, "KEY_RIGHTARROW"}, {KEY_LALT, 158, "KEY_ALT"},
        {KEY_RALT, 158, "KEY_ALT"}, {KEY_LCONTROL, 159, "KEY_CTRL"}, {KEY_RCONTROL, 159, "KEY_CTRL"},
        {KEY_LSHIFT, 160, "KEY_SHIFT"}, {KEY_RSHIFT, 160, "KEY_SHIFT"}, {KEY_INSERT, 161, "KEY_INS"},
        {KEY_DELETE, 162, "KEY_DEL"}, {KEY_PAGEDOWN, 163, "KEY_PGDN"}, {KEY_PAGEUP, 164, "KEY_PGUP"},
        {KEY_HOME, 165, "KEY_HOME"}, {KEY_END, 166, "KEY_END"}, {KEY_PAD_7, 182, "KEY_KP_HOME"},
        {KEY_PAD_8, 183, "KEY_KP_UPARROW"}, {KEY_PAD_9, 184, "KEY_KP_PGUP"}, {KEY_PAD_4, 185, "KEY_KP_LEFTARROW"},
        {KEY_PAD_5, 186, "KEY_KP_5"}, {KEY_PAD_6, 187, "KEY_KP_RIGHTARROW"}, {KEY_PAD_1, 188, "KEY_KP_END"},
        {KEY_PAD_2, 189, "KEY_KP_DOWNARROW"}, {KEY_PAD_3, 190, "KEY_KP_PGDN"}, {KEY_PAD_ENTER, 191, "KEY_KP_ENTER"},
        {KEY_PAD_0, 192, "KEY_KP_INS"}, {KEY_PAD_DECIMAL, 193, "KEY_KP_DEL"}, {KEY_PAD_DIVIDE, 194, "KEY_KP_SLASH"},
        {KEY_PAD_MINUS, 195, "KEY_KP_MINUS"}, {KEY_PAD_PLUS, 196, "KEY_KP_PLUS"},
        {KEY_NUMLOCK, 197, "KEY_KP_NUMLOCK"}, {KEY_PAD_MULTIPLY, 198, "KEY_KP_STAR"},
        {MOUSE_LEFT, 200, "KEY_MOUSE1"}, {MOUSE_RIGHT, 201, "KEY_MOUSE2"}, {MOUSE_MIDDLE, 202, "KEY_MOUSE3"},
        {MOUSE_4, 203, "KEY_MOUSE4"}, {MOUSE_5, 204, "KEY_MOUSE5"}, {MOUSE_WHEEL_DOWN, 205, "KEY_MWHEELDOWN"},
        {MOUSE_WHEEL_UP, 206, "KEY_MWHEELUP"}
    }
    for _, key in ipairs(named) do
        AddKey(key[1], key[2], STRINGS[key[3]] or key[3])
    end
    for i = 0, 11 do
        AddKey(KEY_F1 + i, 167 + i, STRINGS["KEY_F" .. (i + 1)])
    end
    table.sort(KEYS, function(a, b)
        if a.keynum ~= b.keynum then return a.keynum < b.keynum end
        return a.code < b.code
    end)
end

BuildKeys()

local scaleX, scaleY, screenW, screenH = 1, 1, 0, 0

local function UpdatePlacement()
    local w, h = ScrW(), ScrH()
    if w == screenW and h == screenH then return end
    screenW, screenH = w, h
    scaleX = math_min(screenH * VIRTUAL_ASPECT, screenW) / VIRTUAL_WIDTH
    scaleY = screenH / VIRTUAL_HEIGHT
end

local function PlaceX(x, align)
    if align == ALIGN_CENTER then return x * scaleX + screenW * 0.5 end
    if align == ALIGN_ADJUSTABLE_MIN then return x * scaleX end
    return x * scaleX + screenW
end

local function PlaceY(y, align)
    if align == ALIGN_CENTER then return 0.5 * screenH + y * scaleY end
    return y * scaleY + screenH
end

local vertices = {{x = 0, y = 0, u = 0, v = 0}, {x = 0, y = 0, u = 0, v = 0}, {x = 0, y = 0, u = 0, v = 0},
    {x = 0, y = 0, u = 0, v = 0}}

local function DrawQuad(x, y, w, h, s0, t0, s1, t1)
    local a, b, c, d = vertices[1], vertices[2], vertices[3], vertices[4]
    a.x, a.y, a.u, a.v = x, y, s0, t0
    b.x, b.y, b.u, b.v = x + w, y, s1, t0
    c.x, c.y, c.u, c.v = x + w, y + h, s1, t1
    d.x, d.y, d.u, d.v = x, y + h, s0, t1
    surface_DrawPoly(vertices)
end

local function DefaultFont(scale)
    local size = scaleY * scale
    if UI_SMALL_FONT >= size then return FONTS.small end
    if UI_EXTRA_BIG_FONT <= size then return FONTS.extraBig end
    if UI_BIG_FONT > size then return FONTS.normal end
    return FONTS.big
end

local function Glyph(font, letter)
    return font.glyphs[letter] or font.glyphs[FALLBACK_GLYPH]
end

local function IsColorCode(text, i)
    local nextByte = string_byte(text, i + 1)
    return nextByte ~= nil and nextByte >= ZERO and nextByte <= NINE
end

local function TextWidth(font, text)
    local widest, width = 0, 0
    local i, length = 1, #text
    while i <= length do
        local letter = string_byte(text, i)
        if letter == NEWLINE or letter == CARRIAGE then
            width = 0
        elseif letter == CARET and IsColorCode(text, i) then
            i = i + 1
        else
            width = width + Glyph(font, letter)[3]
            if width > widest then widest = width end
        end
        i = i + 1
    end
    return widest
end

local function NormalizedScale(font, scale)
    return scale * FONT_UNIT / font.height
end

local function UITextWidth(font, text, scale)
    return math_floor(TextWidth(font, text) * NormalizedScale(font, scale))
end

local function UITextHeight(font, scale)
    return math_floor(font.height * NormalizedScale(font, scale))
end

local function DrawText(font, text, x, y, horz, vert, scale, r, g, b, alpha)
    local normalized = NormalizedScale(font, scale)
    local xScale, yScale = normalized * scaleX, normalized * scaleY
    local left = math_floor(PlaceX(x, horz) + 0.5) - xScale * 0.5
    local penX, penY = left, math_floor(PlaceY(y, vert) + 0.5) - yScale * 0.5
    local glyphs = font.glyphs
    surface_SetMaterial(fontMaterial)
    surface_SetDrawColor(r, g, b, alpha)
    local i, length = 1, #text
    while i <= length do
        local letter = string_byte(text, i)
        if letter == CARET and IsColorCode(text, i) then
            i = i + 1
            local color = COLOR_CODES[string_byte(text, i) - ZERO]
            if color ~= nil then
                surface_SetDrawColor(color[1], color[2], color[3], alpha)
            else
                surface_SetDrawColor(r, g, b, alpha)
            end
        elseif letter == NEWLINE then
            penX = left
            penY = font.height * yScale + penY
        elseif letter == CARRIAGE then
            penX = left
        else
            local glyph = glyphs[letter] or glyphs[FALLBACK_GLYPH]
            if glyph[4] > 0 then
                DrawQuad(glyph[1] * xScale + penX, glyph[2] * yScale + penY, glyph[4] * xScale, glyph[5] * yScale,
                    glyph[6], glyph[7], glyph[8], glyph[9])
            end
            penX = glyph[3] * xScale + penX
        end
        i = i + 1
    end
end

local function IsBoundTo(binding, commands)
    binding = string_lower(binding)
    for _, command in ipairs(commands) do
        if binding == command then return true end
    end
    return false
end

local keyTextCache = {}
local keyTextExpires = 0
local KEY_CACHE_TTL = 0.75

local function KeyText(command)
    local now = RealTime()
    if now >= keyTextExpires then
        for k in pairs(keyTextCache) do keyTextCache[k] = nil end
        keyTextExpires = now + KEY_CACHE_TTL
    end
    local cached = keyTextCache[command]
    if cached ~= nil then return cached or nil end
    local commands = BINDS[command]
    if commands == nil then
        keyTextCache[command] = false
        return nil
    end
    local first, second
    for _, key in ipairs(KEYS) do
        local binding = input_LookupKeyBinding(key.code)
        if binding ~= nil and binding ~= "" and IsBoundTo(binding, commands) then
            if first == nil then
                first = key
            elseif key.keynum ~= first.keynum then
                second = key
                break
            end
        end
    end
    local result
    if first == nil then
        result = false
    elseif second == nil then
        result = first.name
    else
        result = first.name .. " " .. STRINGS.KEY_OR .. " " .. second.name
    end
    keyTextCache[command] = result
    return result or nil
end

local hintLines = {}

local function BuildHints(stance)
    local lists = HINT_COMMANDS[stance]
    if lists == nil then return end
    for slot = 1, 3 do
        hintLines[slot] = false
        for _, command in ipairs(lists[slot]) do
            local keys = KeyText(command)
            if keys ~= nil then
                hintLines[slot] = string.gsub(STRINGS[HINT_STRINGS[slot]], "&&1", (string.gsub(keys, "%%", "%%%%")), 1)
                break
            end
        end
    end
end

local function DisplayedStance(flags)
    if bit_band(flags, PMF.PRONE) ~= 0 then return PRONE end
    if bit_band(flags, PMF.DUCKED) ~= 0 then return CROUCH end
    return STAND
end

local shownAt = 0
local lastButtons = 0
local lastFlags = 0
local changedAt = 0
local deniedKind, deniedAt, deniedWeapon = 0, 0, false
local DENIED_TEXT = -1
local deniedText
local feedbackKind, feedbackAt = 0, nil
local hintTarget, hintLostAt = nil, nil

local function UpdateShown(now)
    local buttons = Input.StanceButtons()
    if bit_band(bit.bxor(buttons, lastButtons), STANCE_BUTTONS) ~= 0 or bit_band(buttons, STANCE_BUTTONS) ~= 0 then
        if shownAt < now then shownAt = now end
    end
    lastButtons = buttons
    if shownAt ~= 0 and HUD_FADE_STANCE < now - shownAt then shownAt = 0 end
end

local function StanceAlpha(now)
    if shownAt == 0 then return 0 end
    local left = HUD_FADE_STANCE - (now - shownAt)
    if left <= 0 then return 0 end
    if left < HUD_FADE_TIME then return left / HUD_FADE_TIME end
    return 1
end

local function DrawHints(layout, now, alpha)
    local font = FONTS.objective
    local count = 0
    for slot = 1, 3 do
        if hintLines[slot] then count = count + 1 end
    end
    local textHeight = UITextHeight(font, STANCE_TEXT_SCALE)
    local y = layout.h * 0.5 + layout.y - HINT_SPACING
    if count == 1 then
        y = textHeight * 0.5 + y
    elseif count == 3 then
        y = y - (0.5 * textHeight + HINT_SPACING)
    end
    local left = changedAt - now + HINT_TIME
    local hintAlpha = left <= HINT_FADE_TIME and left * 0.001 or 1
    if hintAlpha > alpha then hintAlpha = alpha end
    for slot = 1, 3 do
        local line = hintLines[slot]
        if line then
            DrawText(font, line, layout.w + layout.x, y, layout.horz, ALIGN_ADJUSTABLE_MAX, STANCE_TEXT_SCALE, 255,
                255, 255, hintAlpha * 255)
            y = textHeight + HINT_SPACING + y
        end
    end
end

local function DrawStance(ply, now)
    local alpha = StanceAlpha(now)
    if alpha == 0 then return end
    local flags = IW4.ShouldSimulate(ply) and ply:GetDTInt(INT.flags) or 0
    local stanceFlags = bit_band(flags, PMF.PRONE + PMF.DUCKED)
    if hintPrints:GetBool() then
        if lastFlags ~= stanceFlags then
            changedAt = now
            BuildHints(DisplayedStance(stanceFlags))
        end
    else
        changedAt = 0
    end
    lastFlags = stanceFlags
    local layout = LAYOUTS[position:GetInt()] or LAYOUTS[0]
    if hintPrints:GetBool() and changedAt + HINT_TIME > now then
        DrawHints(layout, now, alpha)
    end
    surface_SetMaterial(STANCE_MATERIALS[DisplayedStance(stanceFlags)])
    surface_SetDrawColor(255, 255, 255, alpha * alpha * 255)
    local mirrored = layout.w < 0
    DrawQuad(PlaceX(layout.x, layout.horz), PlaceY(layout.y, ALIGN_ADJUSTABLE_MAX), math_abs(layout.w) * scaleX,
        layout.h * scaleY, mirrored and 1 or 0, 0, mirrored and 0 or 1, 1)
end

local function DrawDenied(now)
    if deniedKind == 0 then return end
    local text = deniedKind == DENIED_TEXT and deniedText or STRINGS[DENIED_STRINGS[deniedKind][deniedWeapon and 2 or 1]]
    local font = DefaultFont(DENIED_TEXT_SCALE)
    local alpha = (now - deniedAt) % INVALID_CMD_BLINK / INVALID_CMD_BLINK
    local x = DENIED_X - math_floor(UITextWidth(font, text, DENIED_TEXT_SCALE) * 0.5)
    DrawText(font, text, x, DENIED_Y, ALIGN_CENTER, ALIGN_CENTER, DENIED_TEXT_SCALE, 255, 255, 255, alpha * 255)
end

local function DrawFeedback(now)
    if feedbackAt == nil then return end
    local shape = FEEDBACK_SHAPES[feedbackKind]
    local alpha = 1 - (now - feedbackAt) / (shape and shape.fade or FEEDBACK_FADE)
    if alpha <= 0 then
        feedbackAt = nil
        return
    end
    if not hitmarker:GetBool() or gui.IsGameUIVisible() then return end
    surface_SetMaterial(FEEDBACK_MATERIALS[feedbackKind] or FEEDBACK_MATERIALS[0])
    surface_SetDrawColor(255, 255, 255, alpha * 255)
    local x, y = shape and shape.x or FEEDBACK_X, shape and shape.y or FEEDBACK_Y
    y = y - math_floor(IW4.ThirdPerson.CrosshairOffset(LocalPlayer()) * VIRTUAL_HEIGHT * 0.5)
    local w, h = shape and shape.w or FEEDBACK_W, shape and shape.h or FEEDBACK_H
    DrawQuad(PlaceX(x, ALIGN_CENTER), PlaceY(y, ALIGN_CENTER), w * scaleX, h * scaleY, 0, 0, 1, 1)
end

local baseSelection

local function DrawWeaponIcon(wep, x, y, w, h, alpha)
    if baseSelection == nil then
        local base = weapons.GetStored("weapon_base")
        baseSelection = base and base.DrawWeaponSelection or false
    end
    if wep.DrawWeaponSelection ~= nil and wep.DrawWeaponSelection ~= baseSelection then
        wep:DrawWeaponSelection(x - SELECTION_MARGIN, y - SELECTION_MARGIN, w + SELECTION_MARGIN * 2,
            h + SELECTION_MARGIN * 2, alpha)
    elseif wep.WepSelectIcon ~= nil then
        surface.SetTexture(wep.WepSelectIcon)
        surface_SetDrawColor(255, 255, 255, alpha)
        surface.DrawTexturedRect(x, y, w, h)
    end
end

local function KeyName(code)
    for _, key in ipairs(KEYS) do
        if key.code == code then return key.name end
    end
end

local function HintText(text, keys)
    return (string.gsub(text, "&&1", (string.gsub(keys or STRINGS.KEY_UNBOUND, "%%", "%%%%")), 1))
end

local function HintKeys(hint)
    if hint.KeyCode ~= nil then return KeyName(hint.KeyCode) end
    return KeyText(hint.Command or "+activate")
end

local function DrawHintIcon(material, x, y, w, h, alpha)
    surface.SetMaterial(material)
    surface_SetDrawColor(255, 255, 255, alpha)
    surface.DrawTexturedRect(PlaceX(x, ALIGN_CENTER), PlaceY(y, ALIGN_CENTER), w * scaleX, h * scaleY)
end

local function DrawItemHint(ply, target, alpha)
    local hint = target.Hint
    local prompt, name, wide, tall
    if target.Weapon then
        prompt = HintText(STRINGS[WeaponDrop.InventoryFull(ply) and "PLATFORM_SWAPWEAPONS" or "PLATFORM_PICKUPNEWWEAPON"],
            KeyText("+activate"))
        name, wide, tall = target.Entity:GetPrintName(), HINT_ICON_WIDE, HINT_ICON_TALL
        if name:sub(1, 1) == "#" then name = language.GetPhrase(name:sub(2)) end
    else
        prompt, name, wide, tall = HintText(hint.Text, HintKeys(hint)), hint.Name, hint.IconWide, hint.IconTall
    end
    local font = DefaultFont(HINT_TEXT_SCALE)
    local promptWidth = UITextWidth(font, prompt, HINT_TEXT_SCALE)
    local textHeight = UITextHeight(font, HINT_TEXT_SCALE)
    local x = (UITextWidth(font, name, HINT_TEXT_SCALE) + promptWidth) * -0.5
    local y = 0.5 * textHeight + HINT_Y
    DrawText(font, prompt, x, y, ALIGN_CENTER, ALIGN_CENTER, HINT_TEXT_SCALE, 255, 255, 255, alpha * 255)
    DrawText(font, " " .. name, x + promptWidth, y, ALIGN_CENTER, ALIGN_CENTER, HINT_TEXT_SCALE, 255, 255, 255,
        alpha * 255)

    local iconWide, iconTall = HINT_W * wide, HINT_H * tall
    local iconY = HINT_Y - HINT_H * 0.5 * tall + textHeight * HINT_ICON_DROP
    if target.Weapon then
        DrawWeaponIcon(target.Entity, PlaceX(iconWide * -0.5, ALIGN_CENTER), PlaceY(iconY, ALIGN_CENTER),
            iconWide * scaleX, iconTall * scaleY, alpha * 255)
    else
        DrawHintIcon(hint.Icon, iconWide * -0.5, iconY, iconWide, iconTall, alpha * 255)
    end
end

local function DrawIconHint(hint, alpha)
    local text = HintText(hint.Text, HintKeys(hint))
    local font = DefaultFont(HINT_TEXT_SCALE)
    local textWidth = UITextWidth(font, text, HINT_TEXT_SCALE)
    local iconWide, iconTall = HINT_W * hint.IconWide, HINT_H * hint.IconTall
    local x = (iconWide + textWidth) * -0.5
    DrawText(font, text, x, 0.5 * UITextHeight(font, HINT_TEXT_SCALE) + HINT_Y, ALIGN_CENTER, ALIGN_CENTER,
        HINT_TEXT_SCALE, 255, 255, 255, alpha * 255)
    DrawHintIcon(hint.Icon, x + textWidth, HINT_Y - HINT_H * 0.5 * hint.IconTall, iconWide, iconTall, alpha * 255)
end

local function DrawTextHint(hint, alpha)
    local text = HintText(hint.Text, HintKeys(hint))
    local font = DefaultFont(HINT_TEXT_SCALE)
    DrawText(font, text, UITextWidth(font, text, HINT_TEXT_SCALE) * -0.5,
        0.5 * UITextHeight(font, HINT_TEXT_SCALE) + HINT_Y, ALIGN_CENTER, ALIGN_CENTER, HINT_TEXT_SCALE, 255, 255, 255,
        alpha * 255)
end

local HINT_POLL_MS = 66
local lastHintPoll = 0
local cachedHint = nil

local function DrawCursorHint(ply, now)
    local alive = ply:Alive()
    if not alive then
        cachedHint = nil
    elseif now - lastHintPoll >= HINT_POLL_MS or (cachedHint ~= nil and not IsValid(cachedHint.Entity)) then
        lastHintPoll = now
        cachedHint = IW4.UseList.Best(ply)
    end
    local target = cachedHint
    if target ~= nil then
        hintTarget, hintLostAt = target, nil
    elseif hintTarget ~= nil and hintLostAt == nil then
        hintLostAt = now
    end
    if hintTarget == nil or not IsValid(hintTarget.Entity) then
        hintTarget = nil
        return
    end
    local alpha = 1
    if hintLostAt ~= nil then
        alpha = 1 - (now - hintLostAt) / HINT_FADE_TIME
        if alpha <= 0 then
            hintTarget, hintLostAt = nil, nil
            return
        end
    end
    local hint = hintTarget.Hint
    if hint.Kind == "item" then
        DrawItemHint(ply, hintTarget, alpha)
    elseif hint.Kind == "icon" then
        DrawIconHint(hint, alpha)
    else
        DrawTextHint(hint, alpha)
    end
end

local function Visible(ply)
    if not enabled:GetBool() or not IW4.Enabled() then return false end
    if not IsValid(ply) or not ply:Alive() or ply:InVehicle() or gui.IsGameUIVisible() then return false end
    return hook.Run("HUDShouldDraw", "IW4StanceHUD") ~= false
end

function IW4.ShowDeniedText(text)
    if deniedKind ~= DENIED_TEXT or deniedText ~= text then
        deniedKind = DENIED_TEXT
        deniedText = text
        deniedAt = IW4.Now()
    end
end

function IW4.DrawHUDText(fontName, text, x, y, scale, r, g, b, alpha)
    local font = FONTS[fontName] or DefaultFont(scale)
    DrawText(font, text, x - math_floor(UITextWidth(font, text, scale) * 0.5), y, ALIGN_CENTER, ALIGN_CENTER, scale,
        r, g, b, alpha)
end

hook.Add("IW4_StanceEvent", "IW4_StanceHUD", function(_, reason)
    if DENIED_STRINGS[reason] == nil then return end
    local now = IW4.Now()
    if deniedKind ~= reason then
        deniedKind = reason
        deniedAt = now
    end
    deniedWeapon = Weapons.BlocksProne(LocalPlayer():GetActiveWeapon())
end)

local HIT_ALERT = "IW4.HitAlert"
local hitAlert = IW4.SOUND_ALIASES.mp_hit_alert[1]
sound.Add({name = HIT_ALERT, channel = CHAN_STATIC, level = 0, volume = {hitAlert[2], hitAlert[3]},
    pitch = {hitAlert[4] * 100, hitAlert[5] * 100}, sound = "#" .. hitAlert[1]})

net.Receive("IW4_DamageFeedback", function()
    feedbackKind = net.ReadUInt(FEEDBACK_BITS)
    feedbackAt = IW4.Now()
    local ply = LocalPlayer()
    if feedbackKind ~= FEEDBACK_SCAVENGER and IsValid(ply) then ply:EmitSound(HIT_ALERT) end
end)

local LOWER_MESSAGE_Y = 70
local LOWER_MESSAGE_SCALE = 0.4
local LOWER_MESSAGE_ALPHA = 0.85
local PROGRESS_Y, PROGRESS_W, PROGRESS_H, PROGRESS_BORDER = -61, 120, 9, 4
local PROGRESS_TEXT_Y = -75
local PROGRESS_TEXT_SCALE = 0.3
local PROGRESS_BG_ALPHA = 0.5
local COPYCAT_ICON_X, COPYCAT_ICON_Y, COPYCAT_ICON_SIZE, COPYCAT_ICON_GROWN = 16, 16, 48, 512
local COPYCAT_TEXT_X, COPYCAT_TEXT_Y = 62, 18
local COPYCAT_TEXT_SCALE = 0.4
local COPYCAT_ICON_FADE, COPYCAT_TEXT_FADE = 0.25, 0.5
local COPYCAT_SHOWN, COPYCAT_USED = 1, 2

local progressBackground = Material("iw4/hud/progress_bar_background.png", "smooth")
local copycatIcon = Material("iw4/hud/cardicon_copycat.png", "smooth")

local function Bindings(text)
    return (string.gsub(text, "%[{(.-)}%]", function(command)
        return (string.gsub(KeyText(command) or STRINGS.KEY_UNBOUND, "%%", "%%%%"))
    end))
end

local function DrawPic(material, x, y, w, h, r, g, b, a)
    surface_SetMaterial(material)
    surface_SetDrawColor(r, g, b, a)
    surface.DrawTexturedRect(PlaceX(x, ALIGN_CENTER), PlaceY(y, ALIGN_CENTER), w * scaleX, h * scaleY)
end

local function DrawLowerMessage(ply)
    local key = ply:GetNW2String("IW4LowerMessage", "")
    local text = key ~= "" and STRINGS[key]
    if not text then return end
    text = Bindings(text)
    local font = DefaultFont(LOWER_MESSAGE_SCALE)
    DrawText(font, text, UITextWidth(font, text, LOWER_MESSAGE_SCALE) * -0.5,
        0.5 * UITextHeight(font, LOWER_MESSAGE_SCALE) + LOWER_MESSAGE_Y, ALIGN_CENTER, ALIGN_CENTER,
        LOWER_MESSAGE_SCALE, 255, 255, 255, LOWER_MESSAGE_ALPHA * 255)
end

local function DrawProgressBar(ply)
    local key = ply:GetNW2String("IW4ProgressText", "")
    if key == "" then return end
    local start, finish = ply:GetNW2Float("IW4ProgressStart", 0), ply:GetNW2Float("IW4ProgressEnd", 0)
    local y = PROGRESS_Y - ply:GetNW2Int("IW4ProgressOffset", 0)
    local fraction = finish > start and math.Clamp((CurTime() - start) / (finish - start), 0, 1) or 1
    local width = math.max(math_floor(PROGRESS_W * fraction + 0.5), 1)
    DrawPic(progressBackground, (PROGRESS_W + PROGRESS_BORDER) * -0.5, y - (PROGRESS_H + PROGRESS_BORDER) * 0.5,
        PROGRESS_W + PROGRESS_BORDER, PROGRESS_H + PROGRESS_BORDER, 0, 0, 0, PROGRESS_BG_ALPHA * 255)
    DrawPic(progressBackground, PROGRESS_W * -0.5, y - PROGRESS_H * 0.5, width, PROGRESS_H, 255, 255, 255, 255)
    local text = STRINGS[key]
    if not text then return end
    local font = FONTS.hudBig
    local textY = PROGRESS_TEXT_Y - ply:GetNW2Int("IW4ProgressOffset", 0)
    DrawText(font, text, UITextWidth(font, text, PROGRESS_TEXT_SCALE) * -0.5,
        0.5 * UITextHeight(font, PROGRESS_TEXT_SCALE) + textY, ALIGN_CENTER, ALIGN_CENTER, PROGRESS_TEXT_SCALE,
        255, 255, 255, 255)
end

local function DrawCopycat(ply)
    local state = ply:GetNW2Int("IW4CopycatPrompt", 0)
    if state ~= COPYCAT_SHOWN and state ~= COPYCAT_USED then return end
    local textAlpha, iconAlpha, size = 1, 1, COPYCAT_ICON_SIZE
    if state == COPYCAT_USED then
        local since = CurTime() - ply:GetNW2Float("IW4CopycatUsedAt", 0)
        textAlpha = math.max(1 - since / COPYCAT_TEXT_FADE, 0)
        local grow = math.min(since / COPYCAT_ICON_FADE, 1)
        iconAlpha = 1 - grow
        size = COPYCAT_ICON_SIZE + (COPYCAT_ICON_GROWN - COPYCAT_ICON_SIZE) * grow
    end
    if iconAlpha > 0 then
        DrawPic(copycatIcon, COPYCAT_ICON_X, COPYCAT_ICON_Y, size, size, 255, 255, 255, iconAlpha * 255)
    end
    local text = STRINGS.PLATFORM_PRESS_TO_COPYCAT
    if textAlpha > 0 and text then
        text = Bindings(text)
        local font = FONTS.small
        DrawText(font, text, COPYCAT_TEXT_X, COPYCAT_TEXT_Y + UITextHeight(font, COPYCAT_TEXT_SCALE), ALIGN_CENTER,
            ALIGN_CENTER, COPYCAT_TEXT_SCALE, 255, 255, 255, textAlpha * 255)
    end
end

local function DrawPerkElements(ply)
    if not IsValid(ply) or gui.IsGameUIVisible() then return end
    DrawLowerMessage(ply)
    DrawProgressBar(ply)
    DrawCopycat(ply)
end

hook.Add("HUDPaint", "IW4_StanceHUD", function()
    local ply = LocalPlayer()
    local now = IW4.Now()
    UpdateShown(now)
    if deniedAt + INVALID_CMD_DURATION < now then deniedKind = 0 end
    UpdatePlacement()
    if Visible(ply) then
        DrawStance(ply, now)
        DrawDenied(now)
    end
    DrawFeedback(now)
    if IsValid(ply) and not gui.IsGameUIVisible() then DrawCursorHint(ply, now) end
    DrawPerkElements(ply)
end)
