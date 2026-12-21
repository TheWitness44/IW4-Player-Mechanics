local IW4 = IW4

local CurTime = CurTime
local IsValid = IsValid
local Vector = Vector
local ipairs = ipairs
local math_huge = math.huge
local math_max = math.max
local math_min = math.min
local math_random = math.random
local player_Iterator = player.Iterator
local table_remove = table.remove

local WeaponDrop = IW4.WeaponDrop
local Footsteps = IW4.Footsteps

local DROP_FORWARD_SPEED = 10
local DROP_UP_SPEED_BASE = 10
local DROP_UP_SPEED_RAND = 5
local DROP_HORZ_SPEED_RAND = 100
local DEATH_DROP_LIFETIME = 60
local MAX_DROPPED = 16
local EVICT_GRACE = 0.05
local SWAP_RAISE = 2
local PICKUP_HOLD_TIME = 0.25

local gmodMaxAmmo = GetConVar("gmod_maxammo")

local dropped = {}

local function DeathDropEnabled()
    return IW4.Enabled() and IW4.Setting("iw4_death_drop")
end

local function PickupEnabled()
    return IW4.Enabled() and IW4.Setting("iw4_weapon_pickup")
end

local function CRandom()
    return math_random() * 2 - 1
end

local function LeftClip(wep)
    if wep.IsAkimbo ~= nil and wep:IsAkimbo() and wep.GetAkimboClip ~= nil then return wep:GetAkimboClip() end
    return 0
end

local function AmmoMax(ammoType)
    local override = gmodMaxAmmo:GetInt()
    if override > 0 then return override end
    local max = game.GetAmmoMax(ammoType)
    if max < 0 then return math_huge end
    return max
end

local function DistanceToPlayers(ent)
    local pos = ent:GetPos()
    local nearest = math_huge
    for _, ply in player_Iterator() do
        if ply:Alive() then
            nearest = math_min(nearest, pos:DistToSqr(ply:GetPos()))
        end
    end
    return nearest
end

local function Forget(ent)
    for i = #dropped, 1, -1 do
        if dropped[i] == ent or not WeaponDrop.IsDropped(dropped[i]) then table_remove(dropped, i) end
    end
end

local function EvictFarthest()
    Forget()
    if #dropped < MAX_DROPPED then return end
    local now = CurTime()
    local farthest, farthestDistance = nil, -1
    for _, ent in ipairs(dropped) do
        local distance = ent.IW4DroppedAt >= now - EVICT_GRACE and 0 or DistanceToPlayers(ent)
        if distance > farthestDistance then
            farthest, farthestDistance = ent, distance
        end
    end
    if IsValid(farthest) then
        Forget(farthest)
        farthest:Remove()
    end
end

local function MarkDropped(wep, stock)
    EvictFarthest()
    wep:SetNW2Bool("IW4Dropped", true)
    wep:SetNW2Float("IW4DropActive", CurTime() + WeaponDrop.ACTIVATE_DELAY)
    wep.IW4Stock = stock
    wep.IW4DroppedAt = CurTime()
    dropped[#dropped + 1] = wep
end

local function Launch(wep, yaw)
    local phys = wep:GetPhysicsObject()
    if not IsValid(phys) then return end
    local forward = Angle(0, yaw, 0):Forward()
    phys:SetVelocity(Vector(forward.x * DROP_FORWARD_SPEED + CRandom() * DROP_HORZ_SPEED_RAND,
        forward.y * DROP_FORWARD_SPEED + CRandom() * DROP_HORZ_SPEED_RAND,
        CRandom() * DROP_UP_SPEED_RAND + DROP_UP_SPEED_BASE))
end

local function PickupSound(ply)
    Footsteps.Event(ply, Footsteps.EVENT.ITEM_PICKUP, 0, true)
end

hook.Add("PlayerSpawn", "IW4_WeaponDrop", function(ply)
    ply.IW4DroppedDeathWeapon = nil
    ply.IW4LastDroppable = nil
    ply.IW4PickupHold = nil
end)

hook.Add("PlayerSwitchWeapon", "IW4_WeaponDrop", function(ply, _, newWeapon)
    if not ply:Alive() and IW4.Enabled() then return true end
    if WeaponDrop.MayDrop(newWeapon) then ply.IW4LastDroppable = newWeapon end
end)

hook.Add("DoPlayerDeath", "IW4_WeaponDrop", function(ply)
    if not DeathDropEnabled() or ply.IW4DroppedDeathWeapon then return end
    local wep = ply.IW4LastDroppable
    if not IsValid(wep) or wep:GetOwner() ~= ply then wep = nil end
    if wep == nil and WeaponDrop.MayDrop(ply:GetActiveWeapon()) then wep = ply:GetActiveWeapon() end
    if not IsValid(wep) or wep:GetOwner() ~= ply then return end

    local ammoType = wep:GetPrimaryAmmoType()
    local clipRight, clipLeft = math_max(wep:Clip1(), 0), math_max(LeftClip(wep), 0)
    local stock = ply:GetAmmoCount(ammoType)
    if clipRight + clipLeft + stock + math_max(wep:Clip2(), 0) <= 0 then return end
    if clipRight == 0 and clipLeft == 0 then return end

    stock = math_min(stock, AmmoMax(ammoType))
    if ply:GetActiveWeapon() == wep then ply:SetActiveWeapon(NULL) end
    ply:DropWeapon(wep)
    if IsValid(wep:GetOwner()) then return end
    ply.IW4DroppedDeathWeapon = true
    MarkDropped(wep, stock)
    local droppedAt = wep.IW4DroppedAt
    Launch(wep, ply:EyeAngles().y)
    timer.Simple(DEATH_DROP_LIFETIME, function()
        if WeaponDrop.IsDropped(wep) and wep.IW4DroppedAt == droppedAt then
            Forget(wep)
            wep:Remove()
        end
    end)
end)

local function TakeAmmo(ply, wep)
    local ammoType = wep:GetPrimaryAmmoType()
    local have = ply:GetAmmoCount(ammoType)
    local room = AmmoMax(ammoType) - have
    if room <= 0 then return false end
    local offered = (wep.IW4Stock or 0) + math_max(wep:Clip1(), 0) + math_max(LeftClip(wep), 0)
    local taken = math_min(offered, room)
    if taken <= 0 then return false end
    ply:GiveAmmo(taken, ammoType, true)
    PickupSound(ply)
    Forget(wep)
    wep:Remove()
    return true
end

hook.Add("PlayerCanPickupWeapon", "IW4_WeaponDrop", function(ply, wep)
    if wep.IW4PickupApproved then return end
    if not wep:GetNW2Bool("IW4Dropped", false) or not PickupEnabled() then return end
    if ply:Alive() and WeaponDrop.IsActive(wep) and ply:HasWeapon(wep:GetClass()) then TakeAmmo(ply, wep) end
    return false
end)

local function DropForSwap(ply, target)
    local current = ply:GetActiveWeapon()
    if not WeaponDrop.MayDrop(current) then return false end
    local pos, ang = target:GetPos(), target:GetAngles()
    ply:DropWeapon(current)
    if IsValid(current:GetOwner()) then return false end
    current:SetPos(pos + Vector(0, 0, SWAP_RAISE))
    current:SetAngles(ang)
    local phys = current:GetPhysicsObject()
    if IsValid(phys) then
        phys:SetVelocity(vector_origin)
        phys:SetAngleVelocity(vector_origin)
    end
    MarkDropped(current, 0)
    return true
end

local function PickUpApproved(ply, wep)
    wep.IW4PickupApproved = true
    ply:PickupWeapon(wep)
    wep.IW4PickupApproved = nil
    return wep:GetOwner() == ply
end

local function TakeBack(ply, wep)
    if not WeaponDrop.IsDropped(wep) or not PickUpApproved(ply, wep) then return end
    Forget(wep)
    wep:SetNW2Bool("IW4Dropped", false)
    wep.IW4Stock = nil
    ply:SelectWeapon(wep:GetClass())
end

local function Pickup(ply, target)
    local swapped
    if WeaponDrop.InventoryFull(ply) then
        swapped = ply:GetActiveWeapon()
        if not DropForSwap(ply, target) then return end
    end
    local stock, class = target.IW4Stock or 0, target:GetClass()
    if not PickUpApproved(ply, target) then
        if IsValid(swapped) then TakeBack(ply, swapped) end
        return
    end
    Forget(target)
    target:SetNW2Bool("IW4Dropped", false)
    target.IW4Stock = nil
    if stock > 0 then ply:GiveAmmo(stock, target:GetPrimaryAmmoType(), true) end
    ply:SelectWeapon(class)
    PickupSound(ply)
end

hook.Add("KeyPress", "IW4_WeaponDrop", function(ply, key)
    if key ~= IN_USE or not ply:Alive() then return end
    local target = IW4.UseList.Best(ply)
    if target == nil then return end
    if target.Weapon then
        ply.IW4PickupHold = {Entity = target.Entity, ReadyAt = CurTime() + PICKUP_HOLD_TIME}
    else
        hook.Run("IW4_Use", ply, target)
    end
end)

hook.Add("KeyRelease", "IW4_WeaponDrop", function(ply, key)
    if key == IN_USE then ply.IW4PickupHold = nil end
end)

hook.Add("PlayerDisconnected", "IW4_WeaponDrop", function(ply)
    ply.IW4PickupHold = nil
end)

hook.Add("Think", "IW4_WeaponDropPickupHold", function()
    local now = CurTime()
    for _, ply in player_Iterator() do
        local hold = ply.IW4PickupHold
        if hold ~= nil then
            if not ply:Alive() or not ply:KeyDown(IN_USE) or not IsValid(hold.Entity) then
                ply.IW4PickupHold = nil
            elseif now >= hold.ReadyAt then
                ply.IW4PickupHold = nil
                if WeaponDrop ~= nil and PickupEnabled() and WeaponDrop.UseTarget(ply) == hold.Entity then
                    Pickup(ply, hold.Entity)
                end
            end
        end
    end
end)
