if SERVER then return end

local GREEDY_CALCVIEW_HOOKS = {
    "GrapplingHookDynamicCameraSystem",
}

local function IW4CameraActive(ply)
    if IW4Mantle and IW4Mantle.IsMantling and IW4Mantle.IsMantling(ply) then
        return true
    end

    if not ply:Alive() then
        local conVar = GetConVar("iw4_dynabase_death_animations")
        return conVar and conVar:GetBool() or false
    end

    return false
end

local wrapped = {}

timer.Create("IW4CameraCompat_Wrap", 2, 0, function()
    local calcViewHooks = hook.GetTable().CalcView
    if not calcViewHooks then return end

    for _, name in ipairs(GREEDY_CALCVIEW_HOOKS) do
        local fn = calcViewHooks[name]

        if fn and wrapped[name] ~= fn then
            local orig = fn
            local wrapper
            wrapper = function(ply, ...)
                if IsValid(ply) and ply == LocalPlayer() and IW4CameraActive(ply) then
                    return
                end

                return orig(ply, ...)
            end

            hook.Add("CalcView", name, wrapper)
            wrapped[name] = wrapper
        end
    end
end)
