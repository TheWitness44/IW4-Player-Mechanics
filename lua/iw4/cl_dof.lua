local IW4 = IW4

local IsValid = IsValid
local LocalPlayer = LocalPlayer
local ScrH = ScrH
local ScrW = ScrW
local bit_rshift = bit.rshift
local cam_End2D = cam.End2D
local cam_IgnoreZ = cam.IgnoreZ
local cam_Start2D = cam.Start2D
local math_abs = math.abs
local math_exp = math.exp
local math_floor = math.floor
local math_frexp = math.frexp
local math_ldexp = math.ldexp
local math_max = math.max
local math_sqrt = math.sqrt
local mesh_AdvanceVertex = mesh.AdvanceVertex
local mesh_Begin = mesh.Begin
local mesh_End = mesh.End
local mesh_Position = mesh.Position
local mesh_TexCoord = mesh.TexCoord
local render_OverrideAlphaWriteEnable = render.OverrideAlphaWriteEnable
local render_OverrideBlend = render.OverrideBlend
local render_PopRenderTarget = render.PopRenderTarget
local render_PushRenderTarget = render.PushRenderTarget
local render_SetMaterial = render.SetMaterial

local ThirdPerson = IW4.ThirdPerson

local enabled = IW4.ClientSetting("iw4_cl_thirdperson_dof")

local SHADER_REV = "a"
local DOF = {
    viewModelStart = 0, viewModelEnd = 0,
    nearStart = 0, nearEnd = 110, farStart = 512, farEnd = 4096,
    nearBlur = 6, farBlur = 1.799999952316284
}
local Z_NEAR = 4
local Z_NEAR_DEPTHHACK = 0.10000000149011612
local DOF_BIAS = 0.5
local DEPTH_SCALE = 4000
local LERP_SMALL = 671.9999885559082
local LERP_MEDIUM = 1727.999954223633
local REFERENCE_HEIGHT = 480
local BLUR_SCALE = 0.25
local QUARTER_SHIFT = 2
local MIN_RADIUS = 0.32950511574745178
local MAX_2D_RADIUS = 1.3895604610443115
local MAX_1D_RADIUS = 6.497750282287598
local MAX_1D_RADIUS_SQ = 42.22076034545898
local MAX_PASSES = 32
local MAX_TAPS = 8
local TAPS_2D = 2
local MIN_TAP_WEIGHT = 0.009999999776482582
local MIN_TAP_TOTAL = 0.0010000000474974513
local PARITY_EPSILON = 9.313225746154785e-10
local FLOAT_MANTISSA = 16777216
local RT_FLAGS = 4 + 8 + 256 + 512

local function Float32(value)
    if value == 0 then return 0 end
    local mantissa, exponent = math_frexp(value)
    return math_ldexp(math_floor(mantissa * FLOAT_MANTISSA + 0.5) / FLOAT_MANTISSA, exponent)
end

local function NearEquation(startDist, endDist, zNear, scale)
    if math_max(startDist, zNear) < endDist then
        return Float32(scale / (startDist - endDist)), Float32(endDist / (endDist - startDist))
    end
    local half = Float32(zNear * 0.5)
    return Float32(scale / (0 - half)), Float32(half / half)
end

local function FarEquation(startDist, endDist, zNear)
    if math_max(startDist, zNear) < endDist then
        return Float32(1 / (endDist - startDist)), Float32(startDist / (startDist - endDist))
    end
    return 0, 0
end

local function Taps(count, sigma, srcSize, dstSize)
    local ratio = Float32(srcSize / dstSize)
    local centre = math_floor(ratio + PARITY_EPSILON) % 2 == 1 and 0 or 0.5
    local falloff = Float32(-0.5 / (sigma * sigma))
    local offsets, weights, total = {}, {}, 0
    for i = 0, count - 1 do
        local x0, x1 = 2 * i + centre, 2 * i + 1 + centre
        local g0 = Float32(math_exp(Float32(x0 * Float32(x0 * falloff))))
        local g1 = Float32(math_exp(Float32(x1 * Float32(x1 * falloff))))
        if i == 0 and centre == 0 then g0 = Float32(g0 * 0.5) end
        local weight = Float32(g1 + g0)
        weights[i + 1] = weight
        if weight == 0 then
            offsets[i + 1] = Float32((x1 + x0) * 0.5 / srcSize)
        else
            offsets[i + 1] = Float32((g0 * x0 + g1 * x1) / (weight * srcSize))
        end
        total = total + weight
    end
    if total <= MIN_TAP_TOTAL then
        weights[1] = 0.5
        return 1, offsets, weights
    end
    local scale = Float32(0.5 / total)
    local used = count
    for i = count, 1, -1 do
        weights[i] = Float32(weights[i] * scale)
        if weights[i] < MIN_TAP_WEIGHT then used = i end
    end
    return used, offsets, weights
end

local function AxisPass(passes, horizontal, sigma, size)
    local used, offsets, weights = Taps(MAX_TAPS, sigma, size, size)
    passes[#passes + 1] = {horizontal = horizontal, count = used, offsets = offsets, weights = weights}
end

local function SmallPasses(passes, radius, width, height)
    for _, horizontal in ipairs({true, false}) do
        local size = horizontal and width or height
        local _, offsets, weights = Taps(TAPS_2D, radius, size, size)
        passes[#passes + 1] = {horizontal = horizontal, count = TAPS_2D, offsets = offsets, weights = weights}
    end
end

local function PlanBlur(radiusX, radiusY, width, height)
    local passes = {}
    while #passes < MAX_PASSES do
        if radiusX < MIN_RADIUS and radiusY < MIN_RADIUS then return passes end
        if math_abs(radiusX - radiusY) < MIN_RADIUS then
            local mean = Float32((radiusX + radiusY) * 0.5)
            if mean <= MAX_2D_RADIUS then
                SmallPasses(passes, mean, width, height)
                return passes
            end
        end
        if radiusY >= radiusX then
            local sigma = radiusY
            if radiusY > MAX_1D_RADIUS then
                sigma = MAX_1D_RADIUS
                radiusY = Float32(math_sqrt(Float32(radiusY * radiusY - MAX_1D_RADIUS_SQ)))
            else
                radiusY = 0
            end
            AxisPass(passes, false, sigma, height)
        else
            local sigma = radiusX
            if radiusX >= MAX_1D_RADIUS then
                sigma = MAX_1D_RADIUS
                radiusX = Float32(math_sqrt(Float32(radiusX * radiusX - MAX_1D_RADIUS_SQ)))
            else
                radiusX = 0
            end
            AxisPass(passes, true, sigma, width)
        end
    end
    return passes
end

local function LerpConstants(height)
    local small = Float32(Float32(Float32(LERP_SMALL / height) / DOF.nearBlur) ^ DOF_BIAS)
    local medium = Float32(Float32(Float32(LERP_MEDIUM / height) / DOF.nearBlur) ^ DOF_BIAS)
    local large = 1 - medium
    local scale = {-1 / small, -1 / (medium - small), -1 / large, 1 / large}
    local bias = {1, medium / (medium - small), 1 / large, -medium / large}
    return scale, bias
end

local function Constants(width, height)
    local nearScale, nearBias = NearEquation(DOF.nearStart, DOF.nearEnd, Z_NEAR, 1)
    local farScale, farBias = FarEquation(DOF.farStart, DOF.farEnd, Z_NEAR)
    local viewModelScale, viewModelBias = NearEquation(DOF.viewModelStart, DOF.viewModelEnd, Z_NEAR_DEPTHHACK, 1)
    local lerpScale, lerpBias = LerpConstants(height)
    local radius = Float32(height * Float32(DOF.nearBlur * BLUR_SCALE) / REFERENCE_HEIGHT)
    return {
        scene = {nearScale, farScale, nearBias, farBias},
        viewModel = {viewModelScale, 0, viewModelBias, Float32(Float32(DOF.farBlur / DOF.nearBlur) ^ DOF_BIAS)},
        lerpScale = lerpScale,
        lerpBias = lerpBias,
        radius = radius
    }
end

local AXES = {"x", "y", "z", "w"}
local TEXTURE_KEYS = {"basetexture", "texture1", "texture2", "texture3"}

local generation = (IW4.DofGeneration or 0) + 1
IW4.DofGeneration = generation

local function SetConstants(material, register, values)
    for i = 1, 4 do material:SetFloat("$c" .. register .. "_" .. AXES[i], values[i] or 0) end
end

local function Pass(name, shader, textures)
    local params = {
        ["$pixshader"] = "iw4_dof_" .. SHADER_REV .. "_" .. shader,
        ["$vertexshader"] = "iw4_dof_" .. SHADER_REV .. "_vs30",
        ["$linearwrite"] = "1",
        ["$copyalpha"] = "1",
        ["$ignorez"] = "1",
        ["$depthtest"] = "0"
    }
    for i, texture in ipairs(textures) do
        params["$" .. TEXTURE_KEYS[i]] = texture:GetName()
        params["$linearread_" .. TEXTURE_KEYS[i]] = "1"
    end
    local material = CreateMaterial(name .. "_g" .. generation, "screenspace_general", params)
    for i, texture in ipairs(textures) do material:SetTexture("$" .. TEXTURE_KEYS[i], texture) end
    return material
end

local function Target(name, width, height)
    return GetRenderTargetEx(name, width, height, RT_SIZE_LITERAL, MATERIAL_RT_DEPTH_NONE, RT_FLAGS, 0,
        IMAGE_FORMAT_RGBA8888)
end

local setup = {width = 0, height = 0}

local function BlurMaterials(prefix, passes, source, pingPong, final)
    local list = {}
    local from = source
    for index, pass in ipairs(passes) do
        local to = index == #passes and final or pingPong[index % 2 + 1]
        local material = Pass(prefix .. "_blur" .. index, pass.horizontal and "blurh_ps30" or "blurv_ps30", {from})
        for tap = 1, MAX_TAPS do
            local used = tap <= pass.count
            local register, slot = math_floor((tap - 1) / 2), (tap - 1) % 2 * 2
            material:SetFloat("$c" .. register .. "_" .. AXES[slot + 1], used and pass.offsets[tap] or 0)
            material:SetFloat("$c" .. register .. "_" .. AXES[slot + 2], used and pass.weights[tap] or 0)
        end
        list[index] = {material = material, target = to}
        from = to
    end
    return list
end

local function Setup()
    local width, height = ScrW(), ScrH()
    if setup.width == width and setup.height == height then return setup end
    local key = width .. "x" .. height
    local quarterW = math_max(bit_rshift(width, QUARTER_SHIFT), 1)
    local quarterH = math_max(bit_rshift(height, QUARTER_SHIFT), 1)
    local prefix = "iw4_dof_" .. SHADER_REV .. "_" .. key
    local scene = render.GetScreenEffectTexture()
    local depth = render.GetResolvedFullFrameDepth()
    local shrunk = Target(prefix .. "_post1", quarterW, quarterH)
    local blurred = Target(prefix .. "_post0", quarterW, quarterH)
    local pingPong = {Target(prefix .. "_pingpong0", quarterW, quarterH), Target(prefix .. "_pingpong1", quarterW, quarterH)}
    local c = Constants(width, height)

    local downsample = Pass(prefix .. "_downsample", "downsample_ps30", {scene, depth})
    SetConstants(downsample, 0, {1 / width, 1 / height, DEPTH_SCALE, 0})
    SetConstants(downsample, 1, c.scene)
    SetConstants(downsample, 2, c.viewModel)

    local passes = PlanBlur(c.radius, c.radius, quarterW, quarterH)
    local nearCoc = Pass(prefix .. "_nearcoc", "nearcoc_ps30", {blurred, shrunk})
    local smallBlur = Pass(prefix .. "_smallblur", "smallblur_ps30", {pingPong[1]})
    local composite = Pass(prefix .. "_composite", "ps30", {scene, shrunk, blurred, depth})
    SetConstants(composite, 0, c.lerpScale)
    SetConstants(composite, 1, c.lerpBias)
    SetConstants(composite, 2, {c.scene[2], c.scene[4], c.viewModel[4], DEPTH_SCALE})

    setup = {
        key = key, width = width, height = height, shrunk = shrunk, blurred = blurred, pingPong = pingPong,
        downsample = downsample, blur = BlurMaterials(prefix, passes, shrunk, pingPong, blurred),
        copy = #passes == 0 and Pass(prefix .. "_copy", "smallblur_ps30", {shrunk}) or nil,
        nearCoc = nearCoc, smallBlur = smallBlur, composite = composite
    }
    return setup
end

local corners = {Vector(), Vector(), Vector(), Vector()}
local CORNER_UV = {{0, 0}, {1, 0}, {1, 1}, {0, 1}}

local function Draw(material, width, height)
    corners[2].x, corners[3].x, corners[3].y, corners[4].y = width, width, height, height
    render_SetMaterial(material)
    mesh_Begin(MATERIAL_QUADS, 1)
    for i = 1, 4 do
        mesh_Position(corners[i])
        mesh_TexCoord(0, CORNER_UV[i][1], CORNER_UV[i][2])
        mesh_AdvanceVertex()
    end
    mesh_End()
end

local function DrawInto(target, material)
    render_PushRenderTarget(target)
    cam_Start2D()
    cam_IgnoreZ(true)
    render_OverrideBlend(true, BLEND_ONE, BLEND_ZERO, BLENDFUNC_ADD, BLEND_ONE, BLEND_ZERO, BLENDFUNC_ADD)
    render_OverrideAlphaWriteEnable(true, true)
    Draw(material, target:Width(), target:Height())
    render_OverrideAlphaWriteEnable(false)
    render_OverrideBlend(false)
    cam_IgnoreZ(false)
    cam_End2D()
    render_PopRenderTarget()
end

local function Active()
    if not enabled:GetBool() or not IW4.Enabled() then return false end
    local ply = LocalPlayer()
    return IsValid(ply) and ThirdPerson.Active(ply)
end

hook.Add("NeedsDepthPass", "IW4_ThirdPersonDOF", function()
    if Active() then return true end
end)

hook.Add("RenderScreenspaceEffects", "IW4_ThirdPersonDOF", function()
    if not Active() then return end
    render.UpdateScreenEffectTexture()
    local s = Setup()
    DrawInto(s.shrunk, s.downsample)
    for _, pass in ipairs(s.blur) do DrawInto(pass.target, pass.material) end
    if s.copy ~= nil then DrawInto(s.blurred, s.copy) end
    DrawInto(s.pingPong[1], s.nearCoc)
    DrawInto(s.shrunk, s.smallBlur)
    cam_Start2D()
    cam_IgnoreZ(true)
    render_OverrideBlend(true, BLEND_ONE, BLEND_ZERO, BLENDFUNC_ADD)
    Draw(s.composite, s.width, s.height)
    render_OverrideBlend(false)
    cam_IgnoreZ(false)
    cam_End2D()
end)
