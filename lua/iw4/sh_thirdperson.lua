local IW4 = IW4

local IsValid = IsValid
local math_Clamp = math.Clamp
local math_NormalizeAngle = math.NormalizeAngle
local math_floor = math.floor
local util_TraceHull = util.TraceHull
local util_TraceLine = util.TraceLine

local Weapons = IW4.Weapons
local BOOL = IW4.STATE_BOOL

local ThirdPerson = {}
IW4.ThirdPerson = ThirdPerson

local MODE_OFF = 0
local MODE_EVERYONE = 2
local OFFSET_X, OFFSET_Y, OFFSET_Z = -120, 0, 14
local ADS_X, ADS_Y, ADS_Z = -60, -20, 4
local CAMERA_HALF = 4
local AIM_RANGE = 8192
local AIM_CLAMP = 30

ThirdPerson.FOV_SCALE = 0.8999999761581421
ThirdPerson.ADS_TIME_SCALE = 2
ThirdPerson.CROSSHAIR_OFFSET = 0.3499999940395355

local hullResult = {}
local hull = {
    mins = Vector(-CAMERA_HALF, -CAMERA_HALF, -CAMERA_HALF),
    maxs = Vector(CAMERA_HALF, CAMERA_HALF, CAMERA_HALF),
    mask = MASK_PLAYERSOLID,
    output = hullResult
}
local lineResult = {}
local line = {mask = MASK_SHOT, output = lineResult}
local pivot, camera, target = Vector(), Vector(), Vector()
local clThirdPerson = CLIENT and IW4.ClientSetting("iw4_cl_thirdperson") or nil

local function Wanted(ply)
    local mode = math_floor(IW4.SettingNumber("iw4_thirdperson"))
    if mode == MODE_OFF then return false end
    if mode == MODE_EVERYONE then return true end
    if CLIENT then return clThirdPerson:GetBool() end
    return ply:GetInfoNum("iw4_cl_thirdperson", 0) ~= 0
end

function ThirdPerson.Active(ply, wep)
    if not IW4.Enabled() or not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return false end
    if CLIENT and ply ~= LocalPlayer() then return false end
    if ply:InVehicle() or ply:GetObserverMode() ~= OBS_MODE_NONE or ply:GetViewEntity() ~= ply then return false end
    if not Wanted(ply) then return false end
    wep = wep or ply:GetActiveWeapon()
    return not (Weapons.HasScopeOverlay(wep) and Weapons.AimFraction(wep) >= 1)
end

function ThirdPerson.Side(ply)
    return ply:GetDTBool(BOOL.thirdPersonSwap) and -1 or 1
end

function ThirdPerson.CrosshairOffset(ply)
    if ThirdPerson.Active(ply) then return ThirdPerson.CROSSHAIR_OFFSET end
    return 0
end

local function Sweep(from, to, ply)
    hull.start = from
    hull.endpos = to
    hull.filter = ply
    util_TraceHull(hull)
    return hullResult.HitPos
end

function ThirdPerson.Camera(ply, eye, angles, ads, side, scoped)
    local adsY, adsZ = ADS_Y * side, ADS_Z
    if scoped then adsY, adsZ = 0, 0 end
    local x = (ADS_X - OFFSET_X) * ads + OFFSET_X
    local y = (adsY - OFFSET_Y) * ads + OFFSET_Y
    local z = (adsZ - OFFSET_Z) * ads + OFFSET_Z

    local forward, right, up = angles:Forward(), angles:Right(), angles:Up()
    pivot:SetUnpacked(eye.x - right.x * y + up.x * z, eye.y - right.y * y + up.y * z, eye.z - right.z * y + up.z * z)
    pivot:Set(Sweep(eye, pivot, ply))
    camera:SetUnpacked(forward.x * x + pivot.x, forward.y * x + pivot.y, forward.z * x + pivot.z)
    camera:Set(Sweep(pivot, camera, ply))
    return camera, forward
end

function ThirdPerson.GunAngles(ply, eye, angles, cameraPos, forward)
    target:SetUnpacked(forward.x * AIM_RANGE + cameraPos.x, forward.y * AIM_RANGE + cameraPos.y,
        forward.z * AIM_RANGE + cameraPos.z)
    line.start = cameraPos
    line.endpos = target
    line.filter = ply
    util_TraceLine(line)
    local aim = (lineResult.HitPos - eye):Angle()
    local pitch = math_Clamp(math_NormalizeAngle(aim.p - angles.p), -AIM_CLAMP, AIM_CLAMP)
    local yaw = math_Clamp(math_NormalizeAngle(aim.y - angles.y), -AIM_CLAMP, AIM_CLAMP)
    return pitch, yaw
end

local function Shooter(ent)
    if ent:IsPlayer() then return ent end
    if not ent:IsWeapon() then return nil end
    local owner = ent:GetOwner()
    if IsValid(owner) and owner:IsPlayer() and owner:GetActiveWeapon() == ent then return owner end
end

local refiring = false

hook.Add("EntityFireBullets", "IW4_ThirdPersonAim", function(ent, data)
    if refiring then return end
    local ply = Shooter(ent)
    if ply == nil then return end
    local wep = ply:GetActiveWeapon()
    if not ThirdPerson.Active(ply, wep) then return end
    local eye, angles = ply:EyePos(), ply:EyeAngles()
    local ads = Weapons.AimFraction(wep)
    local cameraPos, forward = ThirdPerson.Camera(ply, eye, angles, ads, ThirdPerson.Side(ply),
        Weapons.HasScopeOverlay(wep))
    local pitch, yaw = ThirdPerson.GunAngles(ply, eye, angles, cameraPos, forward)
    if pitch == 0 and yaw == 0 then return end
    local dir = data.Dir:Angle()
    dir.p = dir.p + pitch
    dir.y = dir.y + yaw
    data.Dir = dir:Forward()
    refiring = true
    local ok, err = pcall(ent.FireBullets, ent, data)
    refiring = false
    if not ok then ErrorNoHaltWithStack(err) end
    return false
end)
