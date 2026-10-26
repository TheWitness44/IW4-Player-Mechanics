IW4 = IW4 or {}

local SHARED = {
    "iw4/sh_settings.lua",
    "iw4/sh_core.lua",
    "iw4/sh_debug.lua",
    "iw4/sh_weapons.lua",
    "iw4/sh_shock_data.lua",
    "iw4/sh_shellshock.lua",
    "iw4/sh_thirdperson.lua",
    "iw4/sh_weapondrop.lua",
    "iw4/sh_sprint.lua",
    "iw4/sh_stance.lua",
    "iw4/sh_walk.lua",
    "iw4/sh_footstep_data.lua",
    "iw4/sh_voice_data.lua",
    "iw4/sh_footsteps.lua",
    "iw4/sh_voice.lua",
    "iw4/sh_impacts.lua",
    "iw4/sh_explosions.lua",
    "iw4/sh_headshots.lua",
    "iw4/sh_slide.lua",
    "iw4/sh_ladder.lua",
    "iw4/sh_mantle_data.lua",
    "iw4/sh_mantle.lua",
    "iw4/sh_anim_data.lua",
    "iw4/sh_anim.lua",
    "iw4/sh_anim_pose.lua",
    "iw4/sh_pmove.lua",
    "iw4/sh_api.lua",
    "iw4/sh_anim_hooks.lua"
}

local CLIENT_FILES = {
    "iw4/cl_input.lua",
    "iw4/cl_view.lua",
    "iw4/cl_thirdperson.lua",
    "iw4/cl_dof.lua",
    "iw4/cl_hud_data.lua",
    "iw4/cl_hud.lua",
    "iw4/cl_blood.lua",
    "iw4/cl_pain_audio.lua",
    "iw4/cl_shock_noise.lua",
    "iw4/cl_explosions.lua",
    "iw4/cl_shock.lua",
    "iw4/cl_indicators.lua",
    "iw4/cl_settings.lua",
    "iw4/cl_anim.lua"
}

local SERVER_FILES = {
    "iw4/sv_fall.lua",
    "iw4/sv_health.lua",
    "iw4/sv_damagefeedback.lua",
    "iw4/sv_indicators.lua",
    "iw4/sv_knockback.lua",
    "iw4/sv_weapondrop.lua",
    "iw4/sv_anim.lua"
}

for _, path in ipairs(SHARED) do
    if SERVER then AddCSLuaFile(path) end
    include(path)
end

for _, path in ipairs(CLIENT_FILES) do
    if SERVER then
        AddCSLuaFile(path)
    else
        include(path)
    end
end

if SERVER then
    for _, path in ipairs(SERVER_FILES) do
        include(path)
    end
end
