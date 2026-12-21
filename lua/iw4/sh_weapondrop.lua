local IW4 = IW4

local CurTime = CurTime
local IsValid = IsValid
local ipairs = ipairs
local math_sqrt = math.sqrt
local next = next
local pairs = pairs
local util_TraceLine = util.TraceLine

local USE_RADIUS = 128
local USE_RADIUS_SQR = USE_RADIUS * USE_RADIUS
local VIEW_SCORE = 256
local NOT_GRABBABLE_SCORE = 10000
local ACTIVATE_DELAY = 1
local PRIMARY_LIMIT = 2

local NEVER_DROP = {
    weapon_physgun = true,
    weapon_physcannon = true,
    gmod_tool = true,
    gmod_camera = true,
    weapon_fists = true,
    weapon_medkit = true,
    weapon_bugbait = true
}

local WeaponDrop = {}
IW4.WeaponDrop = WeaponDrop

WeaponDrop.ACTIVATE_DELAY = ACTIVATE_DELAY

local visibilityFilter = {nil, nil}
local visibility = {output = {}, filter = visibilityFilter, mask = MASK_SOLID}
local trackedWeapons = {}

local function TrackWeapon(ent)
    if IsValid(ent) and ent:IsWeapon() then trackedWeapons[ent] = true end
end

hook.Add("OnEntityCreated", "IW4_WeaponDropTrack", TrackWeapon)
hook.Add("EntityRemoved", "IW4_WeaponDropTrack", function(ent)
    trackedWeapons[ent] = nil
end)
for _, ent in ents.Iterator() do TrackWeapon(ent) end

function WeaponDrop.MayDrop(wep)
    return IsValid(wep) and wep:IsWeapon() and not NEVER_DROP[wep:GetClass()] and wep:GetPrimaryAmmoType() >= 0
end

function WeaponDrop.IsDropped(ent)
    return IsValid(ent) and ent:IsWeapon() and not IsValid(ent:GetOwner()) and ent:GetNW2Bool("IW4Dropped", false)
end

function WeaponDrop.IsActive(ent)
    return CurTime() >= ent:GetNW2Float("IW4DropActive", 0)
end

function WeaponDrop.PrimaryCount(ply)
    local count = 0
    for _, wep in ipairs(ply:GetWeapons()) do
        if WeaponDrop.MayDrop(wep) then count = count + 1 end
    end
    return count
end

function WeaponDrop.InventoryFull(ply)
    return WeaponDrop.PrimaryCount(ply) >= PRIMARY_LIMIT
end

function WeaponDrop.CanUse(ply, ent)
    return WeaponDrop.IsActive(ent) and not ply:HasWeapon(ent:GetClass())
end

local function Visible(ply, eye, ent)
    visibility.start = eye
    visibility.endpos = ent:WorldSpaceCenter()
    visibilityFilter[1], visibilityFilter[2] = ply, ent
    return not util_TraceLine(visibility).Hit
end

function WeaponDrop.UseTarget(ply)
    if next(trackedWeapons) == nil then return nil end
    local eye = ply:EyePos()
    local forward = ply:GetAimVector()
    local ex, ey, ez = eye.x, eye.y, eye.z
    local fx, fy, fz = forward.x, forward.y, forward.z
    local best, bestScore
    for ent in pairs(trackedWeapons) do
        if not IsValid(ent) then
            trackedWeapons[ent] = nil
        elseif WeaponDrop.IsDropped(ent) then
            local pos = ent:GetPos()
            local dx, dy, dz = pos.x - ex, pos.y - ey, pos.z - ez
            local distSqr = dx * dx + dy * dy + dz * dz
            if distSqr <= USE_RADIUS_SQR and distSqr > 0 and Visible(ply, eye, ent) then
                local distance = math_sqrt(distSqr)
                local dot = (dx * fx + dy * fy + dz * fz) / distance
                local score = (1 - (dot + 1) * 0.5) * VIEW_SCORE + distance
                if not WeaponDrop.CanUse(ply, ent) then score = score + NOT_GRABBABLE_SCORE end
                if bestScore == nil or score < bestScore then
                    best, bestScore = ent, score
                end
            end
        end
    end
    if best ~= nil and WeaponDrop.CanUse(ply, best) then return best, bestScore end
end

local UseList = {}
IW4.UseList = UseList

local candidates = {}

function UseList.Best(ply)
    if ply:GetNW2Bool("IW4UseDisabled", false) then return nil end
    local best
    if IW4.Enabled() and IW4.Setting("iw4_weapon_pickup") then
        local weapon, score = WeaponDrop.UseTarget(ply)
        if weapon ~= nil then best = {Entity = weapon, Score = score, Weapon = true, Hint = {Kind = "item"}} end
    end
    hook.Run("IW4_UseCandidates", ply, candidates)
    local count = #candidates
    if count > 0 then
        for i = 1, count do
            local candidate = candidates[i]
            if best == nil or candidate.Score < best.Score then best = candidate end
            candidates[i] = nil
        end
    end
    return best
end
