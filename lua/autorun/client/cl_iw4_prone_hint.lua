surface.CreateFont("IW4_ProneHint", {
    font = "Conduit ITC Light", size = 52, weight = 300, antialias = true, shadow = true,
})
local HOLD = 1.6
local FADE = 0.35

hook.Add("HUDPaint", "IW4_ProneBlockedHint", function()
    local at = IW4Prone and IW4Prone.ProneBlockedAt
    if not at then return end

    local age = RealTime() - at
    if age > HOLD then return end

    local alpha = 255
    if age > HOLD - FADE then
        alpha = math.floor(255 * (HOLD - age) / FADE)
    end

    draw.SimpleText("You cannot go prone here", "IW4_ProneHint",
        math.floor(ScrW() * 0.5), math.floor(ScrH() * 0.79),
        Color(255, 255, 255, alpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end)
