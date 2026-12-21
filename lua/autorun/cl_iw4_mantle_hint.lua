if SERVER then
    resource.AddFile("materials/vgui/iw4/hint_mantle.png")
    return
end

local CurTime = CurTime
local IsValid = IsValid
local LocalPlayer = LocalPlayer
local ScrH = ScrH
local ScrW = ScrW
local draw_SimpleText = draw.SimpleText
local math_floor = math.floor
local math_max = math.max
local surface_DrawTexturedRect = surface.DrawTexturedRect
local surface_GetTextSize = surface.GetTextSize
local surface_SetDrawColor = surface.SetDrawColor
local surface_SetFont = surface.SetFont
local surface_SetMaterial = surface.SetMaterial

local mantleHintCvar = CreateClientConVar("iw4_mantle_hint", "1", true, false,
    "Show the 'Press [jump] to Mantle' prompt when a ledge is climbable.")
local hintMat = Material("vgui/iw4/hint_mantle.png", "smooth")
surface.CreateFont("IW4_MantleHint", {
    font = "Conduit ITC Light", size = 52, weight = 300, antialias = true, shadow = true,
})
local KEY_COLOR = Color(255, 209, 0)
local TEXT_COLOR = Color(255, 255, 255)
local jumpKey, nextKeyCheck = "SPACE", 0
local function GetJumpKey()
    local now = CurTime()
    if now >= nextKeyCheck then
        nextKeyCheck = now + 1
        local k = input.LookupBinding("+jump") or input.LookupBinding("jump")
        jumpKey = k and string.upper(k) or "SPACE"
    end
    return jumpKey
end

hook.Add("HUDPaint", "IW4_MantleHint", function()
    if not mantleHintCvar:GetBool() then return end

    local ply = LocalPlayer()
    if not IsValid(ply) or not ply:Alive() then return end
    if not (IW4Mantle and IW4Mantle.IsAvailable and IW4Mantle.IsAvailable(ply)) then return end

    local key = GetJumpKey()
    local pre, mid = "Press ", " to "

    surface_SetFont("IW4_MantleHint")
    local wPre, th = surface_GetTextSize(pre)
    local wKey = surface_GetTextSize(key)
    local wMid = surface_GetTextSize(mid)
    local iconSize = math_floor(th * 1.45)
    local gap = math_max(2, math_floor(th * 0.12))
    local totalW = wPre + wKey + wMid + gap + iconSize

    local cy = math_floor(ScrH() * 0.84)
    local x = math_floor(ScrW() * 0.5 - totalW * 0.5)
    draw_SimpleText(pre, "IW4_MantleHint", x, cy, TEXT_COLOR, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    x = x + wPre
    draw_SimpleText(key, "IW4_MantleHint", x, cy, KEY_COLOR, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    x = x + wKey
    draw_SimpleText(mid, "IW4_MantleHint", x, cy, TEXT_COLOR, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    x = x + wMid + gap

    surface_SetMaterial(hintMat)
    surface_SetDrawColor(255, 255, 255, 255)
    surface_DrawTexturedRect(x, math_floor(cy - iconSize * 0.5), iconSize, iconSize)
end)
