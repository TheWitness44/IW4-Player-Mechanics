local IW4 = IW4

local bit_band = bit.band
local math_abs = math.abs
local math_cos = math.cos
local math_max = math.max
local math_min = math.min
local math_rad = math.rad
local math_sin = math.sin
local math_sqrt = math.sqrt

local PMF = IW4.PMF
local DVAR = IW4.DVAR
local HULL = IW4.HULL
local HasFlag = IW4.HasFlag
local SetFlag = IW4.SetFlag
local Stance = IW4.Stance
local Walk = IW4.Walk
local Slide = IW4.Slide
local Debug = IW4.Debug

local Ladder = {}
IW4.Ladder = Ladder

local GRAB_DELAY = 300
local REACH_AIR = 32
local REACH_GROUND = 20
local PUSH_OFF_SPEED = 128
local LADDER_MASK = CONTENTS_LADDER
local WALL_OCCLUDE_SQ = 12 * 12
local SIDE_PROBE_SIN = math_sin(math_rad(25))
local SIDE_PROBE_COS = math_cos(math_rad(25))

local NET_USEABLE_LADDERS = "IW4_UseableLadders"
local useableLadders = {}

local traceData = {mask = LADDER_MASK}
local traceResult = {}
traceData.output = traceResult
local probeMins, probeMaxs = Vector(), Vector()
local probeStart, probeEnd = Vector(), Vector()

local wallTraceData = {mask = MASK_PLAYERSOLID, collisiongroup = COLLISION_GROUP_PLAYER}
local wallTraceResult = {}
wallTraceData.output = wallTraceResult
local wallStart, wallEnd = Vector(), Vector()

if SERVER then
    util.AddNetworkString(NET_USEABLE_LADDERS)

    local function ResolveLadderPoint(ent, pos, raw)
        if not isvector(raw) then return nil end
        local world = ent:LocalToWorld(raw)
        if pos:LengthSqr() > 1 and raw:DistToSqr(pos) > world:DistToSqr(pos) then
            return world
        end
        return raw
    end

    local function DetectWallNormal(cx, cy, cz)
        local dirs = {{1, 0}, {-1, 0}, {0, 1}, {0, -1}}
        local bestDist = 28
        local bestNx, bestNy = 0, 0
        for i = 1, 4 do
            local dx, dy = dirs[i][1], dirs[i][2]
            wallStart:SetUnpacked(cx, cy, cz)
            wallEnd:SetUnpacked(cx + dx * 28, cy + dy * 28, cz)
            wallTraceData.start = wallStart
            wallTraceData.endpos = wallEnd
            wallTraceData.filter = nil
            wallTraceData.mask = MASK_SOLID_BRUSHONLY
            util.TraceLine(wallTraceData)
            if wallTraceResult.Hit and not wallTraceResult.StartSolid then
                local d = wallTraceResult.Fraction * 28
                if d < bestDist then
                    bestDist = d
                    bestNx, bestNy = wallTraceResult.HitNormal.x, wallTraceResult.HitNormal.y
                    local len = math_sqrt(bestNx * bestNx + bestNy * bestNy)
                    if len > 0.01 then
                        bestNx, bestNy = bestNx / len, bestNy / len
                    else
                        bestNx, bestNy = -dx, -dy
                    end
                end
            end
        end
        wallTraceData.mask = MASK_PLAYERSOLID
        return bestNx, bestNy
    end

    local function CollectUseableLadders()
        useableLadders = {}
        for _, ent in ipairs(ents.FindByClass("func_useableladder")) do
            if not IsValid(ent) then continue end
            local pos = ent:GetPos()
            local p0 = ResolveLadderPoint(ent, pos, ent:GetInternalVariable("point0"))
            local p1 = ResolveLadderPoint(ent, pos, ent:GetInternalVariable("point1"))
            if not p0 or not p1 then
                local mins, maxs = ent:WorldSpaceAABB()
                local cx, cy = (mins.x + maxs.x) * 0.5, (mins.y + maxs.y) * 0.5
                p0 = Vector(cx, cy, mins.z)
                p1 = Vector(cx, cy, maxs.z)
            end
            if p0.z > p1.z then p0, p1 = p1, p0 end
            local nx, ny = DetectWallNormal((p0.x + p1.x) * 0.5, (p0.y + p1.y) * 0.5, (p0.z + p1.z) * 0.5)
            useableLadders[#useableLadders + 1] = {
                x0 = p0.x, y0 = p0.y, z0 = p0.z,
                x1 = p1.x, y1 = p1.y, z1 = p1.z,
                nx = nx, ny = ny
            }
        end
    end

    local function SendUseableLadders(target)
        net.Start(NET_USEABLE_LADDERS)
        net.WriteUInt(#useableLadders, 12)
        for i = 1, #useableLadders do
            local l = useableLadders[i]
            net.WriteFloat(l.x0)
            net.WriteFloat(l.y0)
            net.WriteFloat(l.z0)
            net.WriteFloat(l.x1)
            net.WriteFloat(l.y1)
            net.WriteFloat(l.z1)
            net.WriteFloat(l.nx)
            net.WriteFloat(l.ny)
        end
        if target then
            net.Send(target)
        else
            net.Broadcast()
        end
    end

    local function RefreshUseableLadders()
        CollectUseableLadders()
        SendUseableLadders(nil)
    end

    hook.Add("InitPostEntity", "IW4_CollectUseableLadders", RefreshUseableLadders)
    hook.Add("PostCleanupMap", "IW4_CollectUseableLadders", RefreshUseableLadders)
    hook.Add("PlayerInitialSpawn", "IW4_SendUseableLadders", function(ply)
        timer.Simple(1, function()
            if IsValid(ply) then SendUseableLadders(ply) end
        end)
    end)

    if #ents.GetAll() > 0 then
        CollectUseableLadders()
        SendUseableLadders(nil)
    end
else
    net.Receive(NET_USEABLE_LADDERS, function()
        local count = net.ReadUInt(12)
        local list = {}
        for i = 1, count do
            list[i] = {
                x0 = net.ReadFloat(), y0 = net.ReadFloat(), z0 = net.ReadFloat(),
                x1 = net.ReadFloat(), y1 = net.ReadFloat(), z1 = net.ReadFloat(),
                nx = net.ReadFloat(), ny = net.ReadFloat()
            }
        end
        useableLadders = list
    end)
end

local function Probe(ply, origin, dx, dy, dz, distance, height, pullBack)
    local half = HULL.WIDTH - 2
    probeMins:SetUnpacked(-half, -half, 2)
    probeMaxs:SetUnpacked(half, half, height)
    if pullBack and pullBack > 0 then
        probeStart:SetUnpacked(origin.x - dx * pullBack, origin.y - dy * pullBack, origin.z)
        probeEnd:SetUnpacked(origin.x + dx * distance, origin.y + dy * distance, origin.z + dz * distance)
    else
        probeStart:Set(origin)
        probeEnd:SetUnpacked(origin.x + dx * distance, origin.y + dy * distance, origin.z + dz * distance)
    end
    traceData.start = probeStart
    traceData.endpos = probeEnd
    traceData.mins = probeMins
    traceData.maxs = probeMaxs
    traceData.filter = ply
    util.TraceHull(traceData)
    return traceResult
end

local function IsLadder(tr)
    return (tr.Fraction < 1 or tr.StartSolid) and bit_band(tr.Contents, CONTENTS_LADDER) ~= 0
end

local function IsWallOccluded(ply, origin, targetX, targetY, targetZ, height)
    local cz = origin.z + height * 0.5
    wallStart:SetUnpacked(origin.x, origin.y, cz)
    wallEnd:SetUnpacked(targetX, targetY, targetZ)
    wallTraceData.start = wallStart
    wallTraceData.endpos = wallEnd
    wallTraceData.filter = ply
    wallTraceData.mask = MASK_PLAYERSOLID
    util.TraceLine(wallTraceData)
    if not wallTraceResult.Hit or wallTraceResult.StartSolid then return false end
    local ex = targetX - wallTraceResult.HitPos.x
    local ey = targetY - wallTraceResult.HitPos.y
    local ez = targetZ - wallTraceResult.HitPos.z
    return (ex * ex + ey * ey + ez * ez) > WALL_OCCLUDE_SQ
end

local function ResolveBrushNormal(ply, origin, dx, dy, dz, distance, height, tr)
    local nx, ny, nz = tr.HitNormal.x, tr.HitNormal.y, tr.HitNormal.z
    if tr.StartSolid or (nx * nx + ny * ny) < 0.05 or math_abs(nz) > 0.7 then
        local back = Probe(ply, origin, dx, dy, dz, distance, height, 20)
        if IsLadder(back) and not back.StartSolid then
            nx, ny, nz = back.HitNormal.x, back.HitNormal.y, back.HitNormal.z
        end
    end
    if (nx * nx + ny * ny) < 0.05 or math_abs(nz) > 0.7 then
        local len = math_sqrt(dx * dx + dy * dy)
        if len > 0.001 then
            return -dx / len, -dy / len, 0
        end
        return 1, 0, 0
    end
    local len = math_sqrt(nx * nx + ny * ny + nz * nz)
    if len > 0.001 then
        return nx / len, ny / len, nz / len
    end
    return 1, 0, 0
end

local function ProbeBrushLadder(ply, ps, input, origin, onGround, distance, height)
    local onLadderAirborne = HasFlag(ps.flags, PMF.LADDER) and not onGround
    if onLadderAirborne then
        local n = ps.ladderNormal
        local tr = Probe(ply, origin, -n.x, -n.y, -n.z, distance, height, 0)
        if IsLadder(tr) then return tr, -n.x, -n.y, -n.z end
        return nil
    end

    local fx, fy = input.flatForward.x, input.flatForward.y
    local tr = Probe(ply, origin, fx, fy, 0, distance, height, 0)
    if IsLadder(tr) then return tr, fx, fy, 0 end

    if input.rightmove ~= 0 then
        local wx = fx * input.forwardmove + input.flatRight.x * input.rightmove
        local wy = fy * input.forwardmove + input.flatRight.y * input.rightmove
        local wlen = math_sqrt(wx * wx + wy * wy)
        if wlen > 0.001 then
            wx, wy = wx / wlen, wy / wlen
            tr = Probe(ply, origin, wx, wy, 0, distance, height, 0)
            if IsLadder(tr) then return tr, wx, wy, 0 end
        end
    end

    if input.forwardmove > 0 then
        local lx = fx * SIDE_PROBE_COS - fy * SIDE_PROBE_SIN
        local ly = fx * SIDE_PROBE_SIN + fy * SIDE_PROBE_COS
        tr = Probe(ply, origin, lx, ly, 0, distance, height, 0)
        if IsLadder(tr) then return tr, lx, ly, 0 end

        local rx = fx * SIDE_PROBE_COS + fy * SIDE_PROBE_SIN
        local ry = -fx * SIDE_PROBE_SIN + fy * SIDE_PROBE_COS
        tr = Probe(ply, origin, rx, ry, 0, distance, height, 0)
        if IsLadder(tr) then return tr, rx, ry, 0 end
    end

    return nil
end

local function FindUseableLadder(ply, ps, input, origin, onGround, height)
    if #useableLadders == 0 then return nil end

    local onLadder = HasFlag(ps.flags, PMF.LADDER)
    local maxDist = onLadder and (HULL.WIDTH + 24) or (onGround and (HULL.WIDTH + 18) or (HULL.WIDTH + 22))
    local maxDistSq = maxDist * maxDist
    local fx, fy = input.flatForward.x, input.flatForward.y
    local bestLadder, bestDistSq = nil, maxDistSq
    local bestNx, bestNy = 0, 0

    for i = 1, #useableLadders do
        local l = useableLadders[i]
        if onLadder and not onGround and origin.z >= l.z1 - 4 then continue end
        if origin.z + height < l.z0 - 6 or origin.z > l.z1 + 8 then continue end

        local dz = l.z1 - l.z0
        local t = dz > 0.001 and ((origin.z + height * 0.5 - l.z0) / dz) or 0
        if t < 0 then t = 0 elseif t > 1 then t = 1 end
        local cx = l.x0 + (l.x1 - l.x0) * t
        local cy = l.y0 + (l.y1 - l.y0) * t
        local cz = l.z0 + dz * t

        local toX, toY = cx - origin.x, cy - origin.y
        local distSq = toX * toX + toY * toY
        if distSq > bestDistSq then continue end

        local dist = math_sqrt(distSq)
        if not onLadder then
            if dist > 0.001 then
                local dot = (toX * fx + toY * fy) / dist
                if dot < 0.35 then continue end
            end
            if IsWallOccluded(ply, origin, cx, cy, cz, height) then continue end
        end

        local nx, ny = l.nx, l.ny
        if nx == 0 and ny == 0 then
            if dist > 0.001 then
                nx, ny = -toX / dist, -toY / dist
            else
                nx, ny = -fx, -fy
            end
        elseif dist > 0.001 and (-toX * nx - toY * ny) < -0.2 then
            nx, ny = -toX / dist, -toY / dist
        end

        bestDistSq = distSq
        bestLadder = l
        bestNx, bestNy = nx, ny
    end

    if bestLadder then
        return bestNx, bestNy
    end
    return nil
end

local function Drop(ps)
    if HasFlag(ps.flags, PMF.LADDER) then
        ps.flags = SetFlag(SetFlag(ps.flags, PMF.LADDER, false), PMF.LADDER_FALL, true)
    end
end

Ladder.Drop = Drop

local function DescribeProbe(tr)
    if not tr then return "no-hit" end
    return string.format("probe %.3f contents %#x n %s", tr.Fraction, tr.Contents, Debug.Vec(tr.HitNormal))
end

local function CheckLadder(ply, ps, input, origin, onGround, now, debug)
    if onGround then
        ps.flags = SetFlag(ps.flags, PMF.LADDER_FALL, false)
    end
    local timed = bit_band(ps.flags, PMF.HARDLANDING + PMF.KNOCKBACK) ~= 0
    if ps.pmTime ~= 0 and not HasFlag(ps.flags, PMF.LADDER) and timed then return debug and "timed" or nil end

    local stance = Stance.EffectiveStance(ps)
    if HasFlag(ps.flags, PMF.LADDER_FALL) or stance == 1 or stance == 3 then
        Drop(ps)
        return debug and ("fall or stance " .. stance) or nil
    end
    if now - ps.jumpTime < GRAB_DELAY then
        Drop(ps)
        return debug and "jumped" or nil
    end

    local height = Stance.HullHeight(ps)
    local distance = onGround and REACH_GROUND or REACH_AIR
    local wantsGrab = not onGround or input.forwardmove > 0

    local tr, pdx, pdy, pdz = ProbeBrushLadder(ply, ps, input, origin, onGround, distance, height)
    if tr and wantsGrab then
        if HasFlag(ps.flags, PMF.LADDER) then return debug and ("keep " .. DescribeProbe(tr)) or nil end
        if not IsWallOccluded(ply, origin, tr.HitPos.x, tr.HitPos.y, origin.z + height * 0.5, height) then
            local nx, ny, nz = ResolveBrushNormal(ply, origin, pdx, pdy, pdz, distance, height, tr)
            ps.ladderNormal:SetUnpacked(nx, ny, nz)
            ps.flags = SetFlag(ps.flags, PMF.LADDER, true)
            return debug and ("grab " .. DescribeProbe(tr)) or nil
        end
    end

    if wantsGrab then
        local unx, uny = FindUseableLadder(ply, ps, input, origin, onGround, height)
        if unx then
            if HasFlag(ps.flags, PMF.LADDER) then return debug and "keep useable" or nil end
            ps.ladderNormal:SetUnpacked(unx, uny, 0)
            ps.flags = SetFlag(ps.flags, PMF.LADDER, true)
            return debug and "grab useable" or nil
        end
    end

    Drop(ps)
    return debug and ("drop " .. DescribeProbe(tr)) or nil
end

function Ladder.Check(ply, ps, input, origin, onGround, now)
    local was = HasFlag(ps.flags, PMF.LADDER)
    local debug = Debug.On("ladder")
    local result = CheckLadder(ply, ps, input, origin, onGround, now, debug)
    if not debug then return end
    if not was and not HasFlag(ps.flags, PMF.LADDER) then return end
    Debug.Log("ladder", string.format("check origin %s vel %s ground %s fwd %d side %d pitch %.1f flags %#x normal %s | %s",
        Debug.Vec(origin), Debug.Vec(ply:GetVelocity()), tostring(onGround), input.forwardmove, input.rightmove,
        input.angles.p, ps.flags, Debug.Vec(ps.ladderNormal), result or "?"))
end

function Ladder.PushOff(ps, vel, input)
    vel.z = vel.z * 0.75
    local fx, fy = input.flatForward.x, input.flatForward.y
    local length = math_sqrt(fx * fx + fy * fy)
    if length > 0 then fx, fy = fx / length, fy / length end
    local n = ps.ladderNormal
    local facing = n.y * fy + n.x * fx
    local dx, dy = fx, fy
    if facing < 0 then
        local back = (n.z * 0 + n.x * fx + n.y * fy) * -2
        dx, dy = fx + n.x * back, fy + n.y * back
        local dz = back * n.z
        length = math_sqrt(dx * dx + dy * dy + dz * dz)
        if length > 0 then dx, dy = dx / length, dy / length end
    end
    vel.x, vel.y = dx * PUSH_OFF_SPEED, dy * PUSH_OFF_SPEED
    ps.flags = SetFlag(ps.flags, PMF.LADDER, false)
end

local function LadderAccelerate(vel, dx, dy, dz, wishSpeed, frametime)
    local wx, wy, wz = dx * wishSpeed - vel.x, dy * wishSpeed - vel.y, wishSpeed * dz - vel.z
    local length = math_sqrt(wx * wx + wy * wy + wz * wz)
    if length > 0 then wx, wy, wz = wx / length, wy / length, wz / length end
    local step = frametime * 9 * wishSpeed
    if length < step then step = length end
    vel:SetUnpacked(wx * step + vel.x, wy * step + vel.y, step * wz + vel.z)
end

function Ladder.Move(ply, ps, input, vel, origin, onGround, now, frametime)
    if Walk.CheckJump(ps, input, now) then
        Walk.JumpStart(ps, vel, origin, DVAR.g_gravity, now)
        Ladder.PushOff(ps, vel, input)
        Walk.AirMove(ply, ps, input, vel, frametime)
        return true
    end

    local pitch = math.rad(input.angles.p)
    local climb = (-math.sin(pitch) + 0.25) * 2.5
    if climb > 1 then climb = 1 elseif climb < -1 then climb = -1 end

    local n = ps.ladderNormal
    local rx, ry = input.flatRight.x, input.flatRight.y
    local into = rx * n.x + ry * n.y
    local px, py, pz = rx - n.x * into, ry - n.y * into, -n.z * into

    local base = Walk.AirCmdScale(ply, ps, input)
    local wx, wy, wz = 0, 0, 0
    if input.forwardmove ~= 0 then
        wz = climb * 0.5 * base * input.forwardmove
    end
    if input.rightmove ~= 0 then
        local lateral = base * 0.2000000029802322 * input.rightmove
        wx, wy, wz = px * lateral, py * lateral, lateral * pz + wz
    end
    local wishSpeed = math_sqrt(wx * wx + wy * wy + wz * wz)
    local dx, dy, dz = 0, 0, 0
    if wishSpeed > 0 then dx, dy, dz = wx / wishSpeed, wy / wishSpeed, wz / wishSpeed end
    LadderAccelerate(vel, dx, dy, dz, wishSpeed, frametime)

    local gravityStep = DVAR.g_gravity * frametime
    if input.forwardmove == 0 then
        if vel.z <= 0 then
            vel.z = math_min(vel.z + gravityStep, 0)
        else
            vel.z = math_max(vel.z - gravityStep, 0)
        end
    end

    if input.rightmove == 0 then
        local lx, ly = px, py
        local length = math_sqrt(lx * lx + ly * ly)
        if length > 0 then lx, ly = lx / length, ly / length end
        local lateral = vel.y * ly + lx * vel.x
        if lateral ~= 0 then
            vel.x, vel.y = lx * -lateral + vel.x, -lateral * ly + vel.y
            local damp = frametime * lateral * 16
            if math_abs(damp) < math_abs(lateral) then
                local keep = lateral - damp
                vel.x, vel.y = lx * keep + vel.x, keep * ly + vel.y
            end
        end
    end

    if not onGround then
        local d = n.y * vel.y + n.x * vel.x
        vel.x, vel.y = n.x * -d + vel.x, -d * n.y + vel.y
        if vel.x ~= 0 or vel.y ~= 0 or vel.z ~= 0 then
            if vel.z * vel.z >= vel.y * vel.y + vel.x * vel.x then
                vel.x, vel.y = vel.x - n.x * 50, vel.y - n.y * 50
            end
        end
    end
    return false
end

local slideState = {}
local hullMins, hullMaxs = Vector(), Vector()

function Ladder.Collide(ply, ps, mv, ground, onGround, frametime)
    local origin, vel = mv:GetOrigin(), mv:GetVelocity()
    slideState.x, slideState.y, slideState.z = origin.x, origin.y, origin.z
    slideState.vx, slideState.vy, slideState.vz = vel.x, vel.y, vel.z
    local height = Stance.HullHeight(ps)
    hullMins:SetUnpacked(-HULL.WIDTH, -HULL.WIDTH, 0)
    hullMaxs:SetUnpacked(HULL.WIDTH, HULL.WIDTH, height)
    Slide.StepSlideMove(ply, ps, slideState, frametime, onGround and ground or nil, hullMins, hullMaxs, nil, onGround)
    origin:SetUnpacked(slideState.x, slideState.y, slideState.z)
    vel:SetUnpacked(slideState.vx, slideState.vy, slideState.vz)
    mv:SetOrigin(origin)
    mv:SetVelocity(vel)

    local tr = Slide.Trace(ply, origin.x, origin.y, origin.z + 0.25, origin.x, origin.y, origin.z - 0.25, hullMins, hullMaxs)
    local grounded = tr.Fraction < 1 and not tr.StartSolid and tr.HitNormal.z >= 0.7 and not (vel.z > 0 and vel:Dot(tr.HitNormal) > 10)
    ply:SetGroundEntity(grounded and tr.Entity or NULL)

    if not Debug.On("ladder") then return end
    Debug.Log("ladder", string.format("collide origin %s vel %s ground %s (trace %.3f n %s)", Debug.Vec(origin), Debug.Vec(vel),
        tostring(grounded), tr.Fraction, Debug.Vec(tr.HitNormal)))
end

function Ladder.ClampView(ps, yaw, onGround)
    if not HasFlag(ps.flags, PMF.LADDER) or onGround or DVAR.bg_ladder_yawcap == 0 then return yaw end
    local n = ps.ladderNormal
    local facing = IW4.VecToYaw(n.x, n.y) + 180
    local delta = IW4.AngleDelta(facing, yaw)
    local cap = DVAR.bg_ladder_yawcap
    if cap < delta or -cap > delta then
        if cap >= delta then
            return facing + cap
        end
        return facing - cap
    end
    return yaw
end
