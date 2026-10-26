local IW4 = IW4

local FrameNumber = FrameNumber
local FrameTime = FrameTime
local IsValid = IsValid
local LocalPlayer = LocalPlayer
local ScrH = ScrH
local ScrW = ScrW
local math_abs = math.abs
local math_atan = math.atan
local math_deg = math.deg
local math_floor = math.floor
local math_max = math.max
local math_min = math.min
local math_rad = math.rad
local math_tan = math.tan
local surface_DrawRect = surface.DrawRect
local surface_SetDrawColor = surface.SetDrawColor

local ThirdPerson = IW4.ThirdPerson
local Weapons = IW4.Weapons

local toggle = IW4.ClientSetting("iw4_cl_thirdperson")

local SIDE_RATE = 8
local SIDE_SNAP = 0.001
local FOV_TAN_Y = 0.75
local CROSSHAIR_REFERENCE = 1080
local CROSSHAIR_GAP = 5
local CROSSHAIR_LENGTH = 8
local CROSSHAIR_THICKNESS = 2

local side = 1
local view = {origin = Vector(), angles = Angle(), drawviewer = true}

local function Approach(target, current, dt)
    local delta = target - current
    local step = delta * SIDE_RATE * dt
    if math_abs(delta) > SIDE_SNAP and math_abs(step) <= math_abs(delta) then return current + step end
    return target
end

local activeFrame, active = -1, false

local function LocalActive()
    local frame = FrameNumber()
    if frame ~= activeFrame then
        activeFrame = frame
        local ply = LocalPlayer()
        active = IsValid(ply) and ThirdPerson.Active(ply)
    end
    return active
end

hook.Add("ShouldDrawLocalPlayer", "IW4_ThirdPerson", function(ply)
    if ply == LocalPlayer() and LocalActive() then return true end
end)

hook.Add("CalcView", "IW4_ThirdPerson", function(ply, origin, angles, fov)
    local wep = ply:GetActiveWeapon()
    if ply ~= LocalPlayer() or not ThirdPerson.Active(ply, wep) then return end
    side = Approach(ThirdPerson.Side(ply), side, FrameTime())
    local ads = Weapons.AimFraction(wep)
    local effects = IW4.ViewEffects
    if effects ~= nil then effects.Shake(ply, angles, origin) end
    local camera = ThirdPerson.Camera(ply, origin, angles, ads, side, Weapons.HasScopeOverlay(wep))
    fov = ((math_min(fov, Weapons.AdsFov(wep, fov)) - fov) * ads + fov) * ThirdPerson.FOV_SCALE

    view.origin:Set(camera)
    view.angles:Set(angles)
    view.angles.p = angles.p + math_deg(math_atan(ThirdPerson.CROSSHAIR_OFFSET * math_tan(math_rad(fov * 0.5)) * FOV_TAN_Y))
    if effects ~= nil then effects.Kick(ply, view.angles) end
    view.fov = fov
    return view
end)

hook.Add("PreDrawViewModel", "IW4_ThirdPerson", function()
    if LocalActive() then return true end
end)

local function UsesEngineCrosshair(wep)
    if not IsValid(wep) then return false end
    if Weapons.BaseOf(wep) ~= nil then return false end
    return wep.DrawCrosshair ~= false
end

hook.Add("HUDShouldDraw", "IW4_ThirdPerson", function(name)
    if name == "CHudCrosshair" and LocalActive() then return false end
end)

hook.Add("HUDPaint", "IW4_ThirdPerson", function()
    if not LocalActive() or not UsesEngineCrosshair(LocalPlayer():GetActiveWeapon()) then return end
    local scale = ScrH() / CROSSHAIR_REFERENCE
    local x = math_floor(ScrW() * 0.5)
    local y = math_floor(ScrH() * 0.5 * (1 - ThirdPerson.CROSSHAIR_OFFSET))
    local gap = math_floor(CROSSHAIR_GAP * scale)
    local length = math_floor(CROSSHAIR_LENGTH * scale)
    local thickness = math_floor(math_max(CROSSHAIR_THICKNESS * scale, 1))
    local half = math_floor(thickness * 0.5)
    surface_SetDrawColor(255, 255, 255, 220)
    surface_DrawRect(x - gap - length, y - half, length, thickness)
    surface_DrawRect(x + gap, y - half, length, thickness)
    surface_DrawRect(x - half, y - gap - length, thickness, length)
    surface_DrawRect(x - half, y + gap, thickness, length)
end)

concommand.Add("iw4_togglethirdperson", function()
    RunConsoleCommand(toggle:GetName(), toggle:GetBool() and "0" or "1")
end)
