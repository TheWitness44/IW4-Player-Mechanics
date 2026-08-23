if SERVER then
    AddCSLuaFile()
    AddCSLuaFile("wos/dynabase/registers/iw4_movement_extend.lua")
end

IW4DynaBase = IW4DynaBase or {}

local SOURCE_NAME = "IW4MovementProne"
local MODEL_PATH = "models/player/iw4/iw4_animset.mdl"
local REGISTER_FILE = "wos/dynabase/registers/iw4_movement_extend.lua"
local REGISTER_INCLUDE_VERSION = MODEL_PATH .. "#autorun-v19"
local WORKSHOP_ID_CVAR = "iw4_movement_workshop_id"
local REALM_NAME = SERVER and "server" or "client"

local RESOURCE_FILES = {
    "models/player/iw4/iw4_dynabase_shared_anims.mdl",
    "models/player/iw4/iw4_dynabase_shared_anims.vvd",
    "models/player/iw4/iw4_dynabase_shared_anims.dx80.vtx",
    "models/player/iw4/iw4_dynabase_shared_anims.dx90.vtx",
    "models/player/iw4/iw4_animset.mdl",
    "models/player/iw4/iw4_animset.vvd",
    "models/player/iw4/iw4_animset.dx80.vtx",
    "models/player/iw4/iw4_animset.dx90.vtx",
}

local PRONE_IDLE_SEQUENCE_NAMES = {
    default = {
        "pb_prone_aim",
        "pb_prone_hold",
    },
    akimbo = {
        "pb_prone_aim_akimbo",
        "pb_prone_aim_pistol",
        "pb_prone_aim",
        "pb_prone_hold",
    },
    grenade = {
        "pb_prone_aim_grenade",
        "pb_prone_aim",
        "pb_prone_hold",
    },
    pistol = {
        "pb_prone_aim_pistol",
        "pb_prone_aim",
        "pb_prone_hold",
    },
    sniper = {
        "pb_prone_aim_sniper",
        "pb_prone_aim",
        "pb_prone_hold",
    },
    launcher = {
        "pb_prone_aim_rpg",
        "pb_prone_aim",
        "pb_prone_hold",
    },
    melee = {
        "pb_prone_hold",
        "pb_prone_aim",
    },
    special = {
        "pb_prone_aim_grenade",
        "pb_prone_aim",
        "pb_prone_hold",
    },
}

local PRONE_SEQUENCE_NAMES = {
    idle = PRONE_IDLE_SEQUENCE_NAMES.default,
    forward = {
        default = { "pb_prone_crawl" },
        akimbo = { "pb_prone_crawl_akimbo", "pb_prone_crawl_pistol", "pb_prone_crawl" },
        grenade = { "pb_prone_grenade_crawl", "pb_prone_crawl_hold", "pb_prone_crawl" },
        launcher = { "pb_prone_crawl_hold", "pb_prone_crawl" },
        melee = { "pb_prone_crawl_hold", "pb_prone_crawl" },
        pistol = { "pb_prone_crawl_pistol", "pb_prone_crawl" },
        special = { "pb_prone_grenade_crawl", "pb_prone_crawl_hold", "pb_prone_crawl" },
    },
    back = {
        default = { "pb_prone_crawl_back" },
        akimbo = { "pb_prone_crawl_back_akimbo", "pb_prone_crawl_pistol_back", "pb_prone_crawl_back" },
        grenade = { "pb_prone_grenade_crawl_back", "pb_prone_crawl_back_hold", "pb_prone_crawl_back" },
        launcher = { "pb_prone_crawl_back_hold", "pb_prone_crawl_back" },
        melee = { "pb_prone_crawl_back_hold", "pb_prone_crawl_back" },
        pistol = { "pb_prone_crawl_pistol_back", "pb_prone_crawl_back" },
        special = { "pb_prone_grenade_crawl_back", "pb_prone_crawl_back_hold", "pb_prone_crawl_back" },
    },
    left = {
        default = { "pb_prone_crawl_left" },
        akimbo = { "pb_prone_crawl_left_akimbo", "pb_prone_pistol_crawl_left", "pb_prone_crawl_left" },
        grenade = { "pb_prone_grenade_crawl_left", "pb_prone_crawl_left_hold", "pb_prone_crawl_left" },
        launcher = { "pb_prone_crawl_left_hold", "pb_prone_crawl_left" },
        melee = { "pb_prone_crawl_left_hold", "pb_prone_crawl_left" },
        pistol = { "pb_prone_pistol_crawl_left", "pb_prone_crawl_left" },
        special = { "pb_prone_grenade_crawl_left", "pb_prone_crawl_left_hold", "pb_prone_crawl_left" },
    },
    right = {
        default = { "pb_prone_crawl_right" },
        akimbo = { "pb_prone_crawl_right_akimbo", "pb_prone_pistol_crawl_right", "pb_prone_crawl_right" },
        grenade = { "pb_prone_grenade_crawl_right", "pb_prone_crawl_right_hold", "pb_prone_crawl_right" },
        launcher = { "pb_prone_crawl_right_hold", "pb_prone_crawl_right" },
        melee = { "pb_prone_crawl_right_hold", "pb_prone_crawl_right" },
        pistol = { "pb_prone_pistol_crawl_right", "pb_prone_crawl_right" },
        special = { "pb_prone_grenade_crawl_right", "pb_prone_crawl_right_hold", "pb_prone_crawl_right" },
    },
}

local PRONE_TRANSITION_SEQUENCE_NAMES = {
    enter = { "pb_crouch2prone" },
    exit = { "pb_prone2crouch", "pb_prone_2_crouch", "pb_prone2crouchrun", "pb_prone2crouch_shield" },
}

local CROUCH_IDLE_SEQUENCE_NAMES = {
    default = { "pb_crouch_ads", "pb_crouch_aim", "pb_crouch_aim_rifle", "pb_crouch_aim_camera", "a_aimlayer_camera_crouch_neutral" },
    akimbo = { "pb_crouch_ads_pistol", "pb_crouch_aim_akimbo", "pb_crouch_aim_dual", "a_aimlayer_dual_crouch_neutral", "pb_crouch_aim_pistol", "pb_crouch_aim" },
    grenade = { "pb_crouch_ads" },
    launcher = { "pb_crouch_ads_rpg", "pb_crouch_aim_rpg", "a_aimlayer_rpg_crouch_neutral", "pb_crouch_aim" },
    melee = { "pb_crouch_ads", "pb_crouch_aim_knife", "pb_crouch_aim_melee", "a_aimlayer_knife_crouch_neutral", "a_aimlayer_melee2_crouch_neutral", "pb_crouch_aim" },
    pistol = { "pb_crouch_ads_pistol", "pb_crouch_aim_pistol", "a_aimlayer_pistol_crouch_neutral", "pb_crouch_aim" },
    special = { "pb_crouch_ads", "pb_crouch_aim_special", "a_aimlayer_physgun_crouch_neutral", "a_aimlayer_magic_crouch_neutral", "pb_crouch_aim" },
}

local CROUCH_SEQUENCE_NAMES = {
    idle = CROUCH_IDLE_SEQUENCE_NAMES.default,
}

local CROUCH_TRANSITION_SEQUENCE_NAMES = {
    exit = { "pb_crouch2stand", "pb_crouch_2_stand", "mp_crouch_2_stand" },
}

local STAND_IDLE_SEQUENCE_NAMES = {
    default = { "pb_stand_alert", "pb_hold_idle" },
    default_ads = { "pb_stand_ads", "pb_rifle_idlea_ads", "pb_rifle_idleb_ads", "pb_stand_alert" },
    akimbo = { "pb_stand_alert_akimbo", "pb_stand_alert", "pb_hold_idle" },
    akimbo_ads = { "pb_stand_alert_akimbo", "pb_stand_ads", "pb_rifle_idlea_ads", "pb_stand_alert" },
    grenade = { "pb_stand_alert", "pb_hold_idle" },
    grenade_ads = { "pb_stand_ads", "pb_rifle_idlea_ads", "pb_stand_alert" },
    launcher = { "pb_stand_alert_rpg", "pb_stand_alert", "pb_hold_idle" },
    launcher_ads = { "pb_stand_ads_rpg", "pb_stand_alert_rpg", "pb_stand_ads", "pb_stand_alert" },
    melee = { "pb_hold_idle", "pb_stand_alert" },
    melee_ads = { "pb_stand_ads", "pb_hold_idle", "pb_stand_alert" },
    mg = { "pb_stand_alert", "pb_hold_idle" },
    mg_ads = { "pb_stand_ads_mg", "pb_stand_ads", "pb_stand_alert" },
    pistol = { "pb_stand_alert_pistol", "pb_stand_alert", "pb_hold_idle" },
    pistol_ads = { "pb_stand_ads_pistol", "pb_stand_alert_pistol", "pb_stand_ads", "pb_stand_alert" },
    shield = { "pb_stand_alert_shield", "pb_stand_alert", "pb_hold_idle" },
    shield_ads = { "pb_stand_alert_shield", "pb_stand_ads", "pb_stand_alert" },
    special = { "pb_hold_idle", "pb_stand_alert" },
    special_ads = { "pb_stand_ads", "pb_hold_idle", "pb_stand_alert" },
}

local STAND_SEQUENCE_NAMES = {
    idle = STAND_IDLE_SEQUENCE_NAMES.default,
    walk = {
        forward = {
            default = { "pb_stand_shoot_walk_forward" },
            akimbo = { "pb_walk_forward_akimbo", "pb_stand_shoot_walk_forward" },
            grenade = { "pb_stand_shoot_walk_forward" },
            launcher = { "pb_walk_forward_rpg_ads", "pb_stand_shoot_walk_forward" },
            melee = { "pb_hold_run", "pb_stand_shoot_walk_forward" },
            mg = { "pb_walk_forward_mg", "pb_stand_shoot_walk_forward" },
            pistol = { "pb_combatwalk_forward_loop_pistol", "pb_stand_shoot_walk_forward" },
            shield = { "pb_walk_forward_shield", "pb_stand_shoot_walk_forward" },
            special = { "pb_hold_run", "pb_stand_shoot_walk_forward" },
        },
        back = {
            default = { "pb_stand_shoot_walk_back" },
            akimbo = { "pb_walk_back_akimbo", "pb_stand_shoot_walk_back" },
            grenade = { "pb_stand_shoot_walk_back" },
            launcher = { "pb_walk_back_rpg_ads", "pb_stand_shoot_walk_back" },
            melee = { "pb_hold_run_back", "pb_stand_shoot_walk_back" },
            mg = { "pb_stand_shoot_walk_back" },
            pistol = { "pb_combatwalk_back_loop_pistol", "pb_stand_shoot_walk_back" },
            shield = { "pb_walk_back_shield", "pb_stand_shoot_walk_back" },
            special = { "pb_hold_run_back", "pb_stand_shoot_walk_back" },
        },
        left = {
            default = { "pb_stand_shoot_walk_left" },
            akimbo = { "pb_walk_left_akimbo", "pb_stand_shoot_walk_left" },
            grenade = { "pb_stand_shoot_walk_left" },
            launcher = { "pb_walk_left_rpg_ads", "pb_stand_shoot_walk_left" },
            melee = { "pb_hold_run_left", "pb_stand_shoot_walk_left" },
            mg = { "pb_stand_shoot_walk_left" },
            pistol = { "pb_combatwalk_left_loop_pistol", "pb_stand_shoot_walk_left" },
            shield = { "pb_walk_left_shield", "pb_stand_shoot_walk_left" },
            special = { "pb_hold_run_left", "pb_stand_shoot_walk_left" },
        },
        right = {
            default = { "pb_stand_shoot_walk_right" },
            akimbo = { "pb_walk_right_akimbo", "pb_stand_shoot_walk_right" },
            grenade = { "pb_stand_shoot_walk_right" },
            launcher = { "pb_walk_right_rpg_ads", "pb_stand_shoot_walk_right" },
            melee = { "pb_hold_run_right", "pb_stand_shoot_walk_right" },
            mg = { "pb_stand_shoot_walk_right" },
            pistol = { "pb_combatwalk_right_loop_pistol", "pb_stand_shoot_walk_right" },
            shield = { "pb_walk_right_shield", "pb_stand_shoot_walk_right" },
            special = { "pb_hold_run_right", "pb_stand_shoot_walk_right" },
        },
    },
    run = {
        forward = {
            default = { "pb_combatrun_forward_loop", "pb_run_fast" },
            akimbo = { "pb_combatrun_forward_akimbo", "pb_combatrun_forward_loop" },
            grenade = { "pb_combatrun_forward_loop_stickgrenade", "pb_combatrun_forward_loop" },
            launcher = { "pb_combatrun_forward_rpg", "pb_combatrun_forward_loop" },
            melee = { "pb_hold_run", "pb_combatrun_forward_loop" },
            mg = { "pb_combatrun_forward_mg", "pb_combatrun_forward_loop" },
            pistol = { "pb_pistol_run_fast", "pb_combatrun_forward_loop" },
            shield = { "pb_combatrun_forward_shield", "pb_combatrun_forward_loop" },
            special = { "pb_hold_run", "pb_combatrun_forward_loop" },
        },
        back = {
            default = { "pb_combatrun_back_loop" },
            akimbo = { "pb_combatrun_back_akimbo", "pb_combatrun_back_loop" },
            grenade = { "pb_combatrun_back_loop_grenade", "pb_combatrun_back_loop" },
            launcher = { "pb_combatrun_back_rpg", "pb_combatrun_back_loop" },
            melee = { "pb_hold_run_back", "pb_combatrun_back_loop" },
            mg = { "pb_combatrun_back_mg", "pb_combatrun_back_loop" },
            pistol = { "pb_combatrun_back_loop_pistol", "pb_combatrun_back_loop" },
            shield = { "pb_combatrun_back_shield", "pb_combatrun_back_loop" },
            special = { "pb_hold_run_back", "pb_combatrun_back_loop" },
        },
        left = {
            default = { "pb_combatrun_left_loop" },
            akimbo = { "pb_combatrun_left_akimbo", "pb_combatrun_left_loop" },
            grenade = { "pb_combatrun_left_loop_grenade", "pb_combatrun_left_loop" },
            launcher = { "pb_combatrun_left_rpg", "pb_combatrun_left_loop" },
            melee = { "pb_hold_run_left", "pb_combatrun_left_loop" },
            mg = { "pb_combatrun_left_mg", "pb_combatrun_left_loop" },
            pistol = { "pb_combatrun_left_loop_pistol", "pb_combatrun_left_loop" },
            shield = { "pb_combatrun_left_shield", "pb_combatrun_left_loop" },
            special = { "pb_hold_run_left", "pb_combatrun_left_loop" },
        },
        right = {
            default = { "pb_combatrun_right_loop" },
            akimbo = { "pb_combatrun_right_akimbo", "pb_combatrun_right_loop" },
            grenade = { "pb_combatrun_right_loop_grenade", "pb_combatrun_right_loop" },
            launcher = { "pb_combatrun_right_rpg", "pb_combatrun_right_loop" },
            melee = { "pb_hold_run_right", "pb_combatrun_right_loop" },
            mg = { "pb_combatrun_right_mg", "pb_combatrun_right_loop" },
            pistol = { "pb_combatrun_right_loop_pistol", "pb_combatrun_right_loop" },
            shield = { "pb_combatrun_right_shield", "pb_combatrun_right_loop" },
            special = { "pb_hold_run_right", "pb_combatrun_right_loop" },
        },
    },
    sprint = {
        forward = {
            default = { "pb_sprint" },
            akimbo = { "pb_sprint_akimbo", "pb_sprint" },
            grenade = { "pb_sprint_gundown", "pb_sprint" },
            launcher = { "pb_sprint_rpg", "pb_sprint" },
            melee = { "pb_sprint_hold", "pb_sprint" },
            mg = { "pb_sprint_mg", "pb_sprint" },
            pistol = { "pb_sprint_pistol", "pb_sprint" },
            shield = { "pb_sprint_shield", "pb_sprint" },
            special = { "pb_sprint_gundown", "pb_sprint_hold", "pb_sprint" },
        },
    },
}

local JUMP_SEQUENCE_NAMES = {
    takeoff = {
        stand = {
            default = { "pb_standjump_takeoff" },
            akimbo = { "pb_standjump_takeoff_pistol", "pb_standjump_takeoff" },
            pistol = { "pb_standjump_takeoff_pistol", "pb_standjump_takeoff" },
        },
        run = {
            default = { "pb_runjump_takeoff", "pb_standjump_takeoff" },
            akimbo = { "pb_runjump_takeoff_pistol", "pb_runjump_takeoff", "pb_standjump_takeoff_pistol" },
            pistol = { "pb_runjump_takeoff_pistol", "pb_runjump_takeoff", "pb_standjump_takeoff_pistol" },
        },
    },
    land = {
        stand = {
            default = { "pb_standjump_land" },
            akimbo = { "pb_standjump_land_pistol", "pb_standjump_land" },
            pistol = { "pb_standjump_land_pistol", "pb_standjump_land" },
        },
        run = {
            default = { "pb_runjump_land", "pb_standjump_land" },
            akimbo = { "pb_runjump_land_pistol", "pb_runjump_land", "pb_standjump_land_pistol" },
            pistol = { "pb_runjump_land_pistol", "pb_runjump_land", "pb_standjump_land_pistol" },
        },
    },
}

local GRENADE_ACTION_SEQUENCE_NAMES = {
    pullpin = {
        stand = {
            default = { "pb_stand_grenade_pullpin" },
            shield = { "pb_shield_grenade_pullpin", "pb_stand_grenade_pullpin" },
        },
        crouch = {
            default = { "pb_crouch_grenade_pullpin", "pb_stand_grenade_pullpin" },
        },
        prone = {
            default = {},
        },
    },
    throw = {
        stand = {
            default = { "pb_stand_grenade_throw" },
            shield = { "pb_stand_grenade_throw" },
        },
        crouch = {
            default = { "pb_crouch_grenade_throw", "pb_stand_grenade_throw" },
        },
        prone = {
            default = {},
        },
    },
}

local DEATH_SEQUENCE_NAMES = {
    stand = {
        "pb_stand_death_chest_blowback",
        "pb_stand_death_chest_spin",
        "pb_stand_death_frontspin",
        "pb_stand_death_head_collapse",
        "pb_stand_death_head_straight_back",
        "pb_stand_death_headchest_topple",
        "pb_stand_death_headshot_slowfall",
        "pb_stand_death_kickup",
        "pb_stand_death_leg",
        "pb_stand_death_leg_kickup",
        "pb_stand_death_legs",
        "pb_stand_death_lowerback",
        "pb_stand_death_neckdeath",
        "pb_stand_death_neckdeath_thrash",
        "pb_stand_death_nervedeath",
        "pb_stand_death_shoulder_stumble",
        "pb_stand_death_shoulderback",
        "pb_stand_death_stumbleforward",
        "pb_stand_death_tumbleback",
    },
    bullet = {
        forward = {
            "pb_stand_death_stumbleforward",
            "pb_stand_death_lowerback",
            "pb_stand_death_frontspin",
        },
        back = {
            "pb_stand_death_chest_blowback",
            "pb_stand_death_head_straight_back",
            "pb_stand_death_kickup",
            "pb_stand_death_tumbleback",
        },
        left = {
            "pb_stand_death_chest_spin",
            "pb_stand_death_frontspin",
            "pb_stand_death_shoulder_stumble",
            "pb_stand_death_shoulderback",
        },
        right = {
            "pb_stand_death_chest_spin",
            "pb_stand_death_frontspin",
            "pb_stand_death_shoulder_stumble",
            "pb_stand_death_shoulderback",
        },
        fallback = {
            "pb_stand_death_chest_blowback",
            "pb_stand_death_chest_spin",
            "pb_stand_death_frontspin",
            "pb_stand_death_head_collapse",
            "pb_stand_death_head_straight_back",
            "pb_stand_death_headchest_topple",
            "pb_stand_death_headshot_slowfall",
            "pb_stand_death_kickup",
            "pb_stand_death_leg",
            "pb_stand_death_leg_kickup",
            "pb_stand_death_legs",
            "pb_stand_death_lowerback",
            "pb_stand_death_neckdeath",
            "pb_stand_death_neckdeath_thrash",
            "pb_stand_death_nervedeath",
            "pb_stand_death_shoulder_stumble",
            "pb_stand_death_shoulderback",
            "pb_stand_death_stumbleforward",
            "pb_stand_death_tumbleback",
        },
    },
    head = {
        "pb_stand_death_head_collapse",
        "pb_stand_death_head_straight_back",
        "pb_stand_death_headchest_topple",
        "pb_stand_death_headshot_slowfall",
        "pb_stand_death_neckdeath",
        "pb_stand_death_neckdeath_thrash",
        "pb_crouch_death_headshot_front",
    },
    leg = {
        "pb_stand_death_leg",
        "pb_stand_death_leg_kickup",
        "pb_stand_death_legs",
    },
    crouch = {
        "pb_crouch_death_clutchchest",
        "pb_crouch_death_falltohands",
        "pb_crouch_death_fetal",
        "pb_crouch_death_flip",
        "pb_crouch_death_headshot_front",
    },
    crouchrun = {
        "pb_crouchrun_death_crumple",
        "pb_crouchrun_death_drop",
    },
    prone = {
        "pb_prone_death_quickdeath",
    },
    run = {
        forward = { "pb_death_run_forward_crumple", "pb_death_run_onfront", "pb_death_run_stumble" },
        back = { "pb_death_run_back", "pb_death_run_stumble" },
        left = { "pb_death_run_left", "pb_death_run_stumble" },
        right = { "pb_death_run_right", "pb_death_run_stumble" },
        fallback = { "pb_death_run_forward_crumple", "pb_death_run_stumble" },
    },
    explosion = {
        stand = {
            forward = { "pb_explosion_death_f1" },
            back = { "pb_explosion_death_b1", "pb_explosion_death_b2", "pb_explosion_death_b3" },
            left = { "pb_explosion_death_l1", "pb_explosion_death_l2" },
            right = { "pb_explosion_death_r1" },
            fallback = {
                "pb_explosion_death_b1",
                "pb_explosion_death_b2",
                "pb_explosion_death_b3",
                "pb_explosion_death_f1",
                "pb_explosion_death_l1",
                "pb_explosion_death_l2",
                "pb_explosion_death_r1",
                "pb_explosive_round_death_chesta",
                "pb_explosive_round_death_chestb",
                "pb_explosive_round_death_jaw",
                "pb_explosive_round_death_leg",
            },
        },
        run = {
            forward = { "pb_explosion_rundeath_f1", "pb_explosion_rundeath_f2", "pb_explosion_rundeath_f3" },
            back = { "pb_explosion_rundeath_b1", "pb_explosion_rundeath_b2" },
            left = { "pb_explosion_rundeath_l1" },
            right = { "pb_explosion_rundeath_r1" },
            fallback = {
                "pb_explosion_rundeath_b1",
                "pb_explosion_rundeath_b2",
                "pb_explosion_rundeath_f1",
                "pb_explosion_rundeath_f2",
                "pb_explosion_rundeath_f3",
                "pb_explosion_rundeath_l1",
                "pb_explosion_rundeath_r1",
            },
        },
    },
    shotgun = {
        forward = { "pb_shotgun_death_front", "pb_shotgun_death_legs" },
        back = { "pb_shotgun_death_back1", "pb_shotgun_death_back2" },
        left = { "pb_shotgun_death_spinl" },
        right = { "pb_shotgun_death_spinr" },
        fallback = {
            "pb_shotgun_death_back1",
            "pb_shotgun_death_back2",
            "pb_shotgun_death_front",
            "pb_shotgun_death_legs",
            "pb_shotgun_death_spinl",
            "pb_shotgun_death_spinr",
        },
    },
    laststand = {
        "pb_laststand_death",
    },
}

local DEATH_FLAT_SEQUENCE_NAMES = {
    "pb_crouch_death_clutchchest",
    "pb_crouch_death_falltohands",
    "pb_crouch_death_fetal",
    "pb_crouch_death_flip",
    "pb_crouch_death_headshot_front",
    "pb_crouchrun_death_crumple",
    "pb_crouchrun_death_drop",
    "pb_death_run_back",
    "pb_death_run_forward_crumple",
    "pb_death_run_left",
    "pb_death_run_onfront",
    "pb_death_run_right",
    "pb_death_run_stumble",
    "pb_explosion_death_b1",
    "pb_explosion_death_b2",
    "pb_explosion_death_b3",
    "pb_explosion_death_f1",
    "pb_explosion_death_l1",
    "pb_explosion_death_l2",
    "pb_explosion_death_r1",
    "pb_explosion_rundeath_b1",
    "pb_explosion_rundeath_b2",
    "pb_explosion_rundeath_f1",
    "pb_explosion_rundeath_f2",
    "pb_explosion_rundeath_f3",
    "pb_explosion_rundeath_l1",
    "pb_explosion_rundeath_r1",
    "pb_explosive_round_death_chesta",
    "pb_explosive_round_death_chestb",
    "pb_explosive_round_death_jaw",
    "pb_explosive_round_death_leg",
    "pb_laststand_death",
    "pb_prone_death_quickdeath",
    "pb_shotgun_death_back1",
    "pb_shotgun_death_back2",
    "pb_shotgun_death_front",
    "pb_shotgun_death_legs",
    "pb_shotgun_death_spinl",
    "pb_shotgun_death_spinr",
    "pb_stand_death_chest_blowback",
    "pb_stand_death_chest_spin",
    "pb_stand_death_frontspin",
    "pb_stand_death_head_collapse",
    "pb_stand_death_head_straight_back",
    "pb_stand_death_headchest_topple",
    "pb_stand_death_headshot_slowfall",
    "pb_stand_death_kickup",
    "pb_stand_death_leg",
    "pb_stand_death_leg_kickup",
    "pb_stand_death_legs",
    "pb_stand_death_lowerback",
    "pb_stand_death_neckdeath",
    "pb_stand_death_neckdeath_thrash",
    "pb_stand_death_nervedeath",
    "pb_stand_death_shoulder_stumble",
    "pb_stand_death_shoulderback",
    "pb_stand_death_stumbleforward",
    "pb_stand_death_tumbleback",
}

local SEQUENCE_NAMES = {
    "mp_crouch_2_stand",
    "mp_prone_2_crouch",
    "mp_prone_crawl",
    "mp_prone_crawl_back",
    "mp_prone_crawl_left",
    "mp_prone_crawl_right",
    "mp_prone_idle_iw6",
    "mp_prone_reload_iw6",
    "pb_crouch2stand",
    "pb_crouch_2_stand",
    "pb_crouch_ads",
    "pb_crouch_ads_pistol",
    "pb_crouch_ads_rpg",
    "pb_crouch_grenade_pullpin",
    "pb_crouch_grenade_throw",
    "pb_crouch_aim",
    "pb_crouch_aim_akimbo",
    "pb_crouch_aim_camera",
    "pb_crouch_aim_dual",
    "pb_crouch_aim_knife",
    "pb_crouch_aim_melee",
    "pb_crouch_aim_pistol",
    "pb_crouch_aim_rifle",
    "pb_crouch_aim_rpg",
    "pb_crouch_aim_slam",
    "pb_crouch_aim_special",
    "pb_crouch_run_back",
    "pb_crouch_run_back_grenade",
    "pb_crouch_run_back_pistol",
    "pb_crouch_run_back_rpg",
    "pb_crouch_run_forward",
    "pb_crouch_run_forward_grenade",
    "pb_crouch_run_forward_pistol",
    "pb_crouch_run_forward_rpg",
    "pb_crouch_run_left",
    "pb_crouch_run_left_grenade",
    "pb_crouch_run_left_pistol",
    "pb_crouch_run_left_rpg",
    "pb_crouch_run_right",
    "pb_crouch_run_right_grenade",
    "pb_crouch_run_right_pistol",
    "pb_crouch_run_right_rpg",
    "pb_crouch_shoot_run_right",
    "pb_crouch_walk_back_akimbo",
    "pb_crouch_walk_back_pistol",
    "pb_crouch_walk_back_rpg",
    "pb_crouch_walk_back_shield",
    "pb_crouch_walk_forward_akimbo",
    "pb_crouch_walk_forward_pistol",
    "pb_crouch_walk_forward_rpg",
    "pb_crouch_walk_forward_shield",
    "pb_crouch_walk_forward_unarmed",
    "pb_crouch_walk_left_akimbo",
    "pb_crouch_walk_left_pistol",
    "pb_crouch_walk_left_rpg",
    "pb_crouch_walk_left_shield",
    "pb_crouch_walk_right_akimbo",
    "pb_crouch_walk_right_pistol",
    "pb_crouch_walk_right_rpg",
    "pb_crouch_walk_right_shield",
    "pb_crouch2prone",
    "pb_prone_2_crouch",
    "pb_prone_aim",
    "pb_prone_aim_akimbo",
    "pb_prone_aim_grenade",
    "pb_prone_aim_pistol",
    "pb_prone_aim_rpg",
    "pb_prone_aim_sniper",
    "pb_prone_bombplant",
    "pb_prone_crawl",
    "pb_prone_crawl_akimbo",
    "pb_prone_crawl_back",
    "pb_prone_crawl_back_akimbo",
    "pb_prone_crawl_back_hold",
    "pb_prone_crawl_hold",
    "pb_prone_crawl_left",
    "pb_prone_crawl_left_akimbo",
    "pb_prone_crawl_left_hold",
    "pb_prone_crawl_pistol",
    "pb_prone_crawl_pistol_back",
    "pb_prone_crawl_right",
    "pb_prone_crawl_right_akimbo",
    "pb_prone_crawl_right_hold",
    "pb_prone_death_quickdeath",
    "pb_prone_grenade_crawl",
    "pb_prone_grenade_crawl_back",
    "pb_prone_grenade_crawl_left",
    "pb_prone_grenade_crawl_right",
    "pb_prone_hold",
    "pb_prone_idle",
    "pb_prone_idle_iw6",
    "pb_prone_paina_holdchest",
    "pb_prone_painb_holdhead",
    "pb_prone_pistol_crawl_left",
    "pb_prone_pistol_crawl_right",
    "pb_prone_pullout_knife",
    "pb_prone_remotecontroller",
    "pb_prone2crouch",
    "pb_prone2crouch_shield",
    "pb_prone2crouchrun",
    "pb_reload_prone_rifle",
    "pt_melee_prone",
    "pt_melee_prone_pistol",
    "pt_prone_pullout_pose",
    "pt_prone_shoot",
    "pt_prone_shoot_akimbo",
    "pt_prone_shoot_auto",
    "pt_prone_shoot_pistol",
    "pt_prone_shoot_rpg",
    "pt_prone_throw_knife",
    "pt_reload_prone_akimbo",
    "pt_reload_prone_auto",
    "pt_reload_prone_pistol",
    "pt_reload_prone_rifle",
    "pt_reload_prone_rpg",
    "pt_rifle_fire_prone",
    "pb_shield_grenade_pullpin",
    "pb_stand_alert",
    "pb_stand_alert_akimbo",
    "pb_stand_alert_mg",
    "pb_stand_alert_pistol",
    "pb_stand_alert_rpg",
    "pb_stand_alert_shield",
    "pb_stand_ads",
    "pb_stand_ads_mg",
    "pb_stand_ads_pistol",
    "pb_stand_ads_rpg",
    "pb_rifle_idlea_ads",
    "pb_rifle_idleb_ads",
    "pb_hold_idle",
    "pb_stand_grenade_pullpin",
    "pb_stand_grenade_throw",
    "pb_stand_shoot_walk_forward",
    "pb_stand_shoot_walk_back",
    "pb_stand_shoot_walk_left",
    "pb_stand_shoot_walk_right",
    "pb_stand_shoot_walk_forward_unarmed",
    "pb_combatwalk_forward_loop_pistol",
    "pb_combatwalk_back_loop_pistol",
    "pb_combatwalk_left_loop_pistol",
    "pb_combatwalk_right_loop_pistol",
    "pb_walk_forward_akimbo",
    "pb_walk_back_akimbo",
    "pb_walk_left_akimbo",
    "pb_walk_right_akimbo",
    "pb_walk_forward_mg",
    "pb_walk_forward_rpg_ads",
    "pb_walk_back_rpg_ads",
    "pb_walk_left_rpg_ads",
    "pb_walk_right_rpg_ads",
    "pb_walk_forward_shield",
    "pb_walk_back_shield",
    "pb_walk_left_shield",
    "pb_walk_right_shield",
    "pb_combatrun_forward_loop",
    "pb_combatrun_back_loop",
    "pb_combatrun_left_loop",
    "pb_combatrun_right_loop",
    "pb_combatrun_back_loop_pistol",
    "pb_combatrun_left_loop_pistol",
    "pb_combatrun_right_loop_pistol",
    "pb_combatrun_forward_loop_stickgrenade",
    "pb_combatrun_back_loop_grenade",
    "pb_combatrun_left_loop_grenade",
    "pb_combatrun_right_loop_grenade",
    "pb_combatrun_forward_akimbo",
    "pb_combatrun_back_akimbo",
    "pb_combatrun_left_akimbo",
    "pb_combatrun_right_akimbo",
    "pb_combatrun_forward_mg",
    "pb_combatrun_back_mg",
    "pb_combatrun_left_mg",
    "pb_combatrun_right_mg",
    "pb_combatrun_forward_rpg",
    "pb_combatrun_back_rpg",
    "pb_combatrun_left_rpg",
    "pb_combatrun_right_rpg",
    "pb_combatrun_forward_shield",
    "pb_combatrun_back_shield",
    "pb_combatrun_left_shield",
    "pb_combatrun_right_shield",
    "pb_hold_run",
    "pb_hold_run_back",
    "pb_hold_run_left",
    "pb_hold_run_right",
    "pb_run_fast",
    "pb_pistol_run_fast",
    "pb_runjump_land",
    "pb_runjump_land_pistol",
    "pb_runjump_takeoff",
    "pb_runjump_takeoff_pistol",
    "pb_standjump_land",
    "pb_standjump_land_pistol",
    "pb_standjump_takeoff",
    "pb_standjump_takeoff_pistol",
    "pb_sprint",
    "pb_sprint_akimbo",
    "pb_sprint_gundown",
    "pb_sprint_hold",
    "pb_sprint_mg",
    "pb_sprint_pistol",
    "pb_sprint_rpg",
    "pb_sprint_shield",
    "pb_climbup",
    "pb_climbdown",
}

local function AddUniqueSequenceName(names, sequenceName)
    for _, existingSequenceName in ipairs(names) do
        if existingSequenceName == sequenceName then
            return
        end
    end

    names[#names + 1] = sequenceName
end

for _, sequenceName in ipairs(DEATH_FLAT_SEQUENCE_NAMES) do
    AddUniqueSequenceName(SEQUENCE_NAMES, sequenceName)
end

IW4DynaBase.SOURCE_NAME = SOURCE_NAME
IW4DynaBase.MODEL_PATH = MODEL_PATH
IW4DynaBase.PRONE_IDLE_SEQUENCE_NAMES = PRONE_IDLE_SEQUENCE_NAMES
IW4DynaBase.PRONE_SEQUENCE_NAMES = PRONE_SEQUENCE_NAMES
IW4DynaBase.PRONE_TRANSITION_SEQUENCE_NAMES = PRONE_TRANSITION_SEQUENCE_NAMES
IW4DynaBase.CROUCH_IDLE_SEQUENCE_NAMES = CROUCH_IDLE_SEQUENCE_NAMES
IW4DynaBase.CROUCH_SEQUENCE_NAMES = CROUCH_SEQUENCE_NAMES
IW4DynaBase.CROUCH_TRANSITION_SEQUENCE_NAMES = CROUCH_TRANSITION_SEQUENCE_NAMES
IW4DynaBase.STAND_IDLE_SEQUENCE_NAMES = STAND_IDLE_SEQUENCE_NAMES
IW4DynaBase.STAND_SEQUENCE_NAMES = STAND_SEQUENCE_NAMES
IW4DynaBase.JUMP_SEQUENCE_NAMES = JUMP_SEQUENCE_NAMES
IW4DynaBase.GRENADE_ACTION_SEQUENCE_NAMES = GRENADE_ACTION_SEQUENCE_NAMES
IW4DynaBase.DEATH_SEQUENCE_NAMES = DEATH_SEQUENCE_NAMES
IW4DynaBase.SEQUENCE_NAMES = SEQUENCE_NAMES

local cv_workshop_id

if SERVER then
    cv_workshop_id = GetConVar(WORKSHOP_ID_CVAR)
    if not cv_workshop_id then
        cv_workshop_id = CreateConVar(WORKSHOP_ID_CVAR, "", { FCVAR_ARCHIVE }, "Workshop file ID for the IW4 Movement Mechanics addon. When set, clients download the addon from Workshop instead of only loose resource files.")
    end
end

function IW4DynaBase.GetCore()
    local wosGlobals = rawget(_G, "wOS")
    local dynabaseEnum = rawget(_G, "WOS_DYNABASE")
    local dynabase = wosGlobals and wosGlobals.DynaBase or nil

    return dynabase, dynabaseEnum
end

function IW4DynaBase.GetSource()
    local dynabase = select(1, IW4DynaBase.GetCore())
    if not dynabase or not dynabase.GetSource then
        return nil
    end

    return dynabase:GetSource(SOURCE_NAME)
end

function IW4DynaBase.GetSequenceNames()
    return SEQUENCE_NAMES
end

function IW4DynaBase.GetProneSequenceNames()
    return PRONE_SEQUENCE_NAMES
end

function IW4DynaBase.GetProneIdleSequenceNames()
    return PRONE_IDLE_SEQUENCE_NAMES
end

function IW4DynaBase.GetProneTransitionSequenceNames()
    return PRONE_TRANSITION_SEQUENCE_NAMES
end

function IW4DynaBase.GetCrouchSequenceNames()
    return CROUCH_SEQUENCE_NAMES
end

function IW4DynaBase.GetCrouchIdleSequenceNames()
    return CROUCH_IDLE_SEQUENCE_NAMES
end

function IW4DynaBase.GetCrouchTransitionSequenceNames()
    return CROUCH_TRANSITION_SEQUENCE_NAMES
end

function IW4DynaBase.GetStandSequenceNames()
    return STAND_SEQUENCE_NAMES
end

function IW4DynaBase.GetStandIdleSequenceNames()
    return STAND_IDLE_SEQUENCE_NAMES
end

function IW4DynaBase.GetJumpSequenceNames()
    return JUMP_SEQUENCE_NAMES
end

function IW4DynaBase.GetGrenadeActionSequenceNames()
    return GRENADE_ACTION_SEQUENCE_NAMES
end

function IW4DynaBase.GetDeathSequenceNames()
    return DEATH_SEQUENCE_NAMES
end

function IW4DynaBase.GetWorkshopID()
    local workshopIDConVar = cv_workshop_id or GetConVar(WORKSHOP_ID_CVAR)
    if not workshopIDConVar then
        return nil
    end

    local workshopID = string.Trim(workshopIDConVar:GetString() or "")
    if workshopID == "" or not workshopID:match("^%d+$") then
        return nil
    end

    return workshopID
end

function IW4DynaBase.GetRestrictionState()
    local content = GetConVar("wos_dynabase_restrict_client_content")
    local extension = GetConVar("wos_dynabase_restrict_client_extension")
    local reanimation = GetConVar("wos_dynabase_restrict_client_reanimation")
    return {
        content = content and content:GetInt() or nil,
        extension = extension and extension:GetInt() or nil,
        reanimation = reanimation and reanimation:GetInt() or nil,
    }
end

local function IncludeRegisterFile()
    if IW4DynaBase._registerFileIncludedByAutorunVersion == REGISTER_INCLUDE_VERSION then
        return
    end

    IW4DynaBase._registerFileIncludedByAutorunVersion = REGISTER_INCLUDE_VERSION
    include(REGISTER_FILE)
end

IncludeRegisterFile()
local function AddDownloadResources()
    if not SERVER or not resource then
        return
    end

    local workshopID = IW4DynaBase.GetWorkshopID()
    if workshopID and resource.AddWorkshop then
        resource.AddWorkshop(workshopID)
        IW4DynaBase._workshopID = workshopID
        IW4DynaBase._usingWorkshopDownload = true
        return
    end

    if not resource.AddFile then
        return
    end

    for _, resourcePath in ipairs(RESOURCE_FILES) do
        resource.AddFile(resourcePath)
    end
    IW4DynaBase._usingWorkshopDownload = false
end

if SERVER then
    AddDownloadResources()
    cvars.AddChangeCallback(WORKSHOP_ID_CVAR, function(_, _, newValue)
        cv_workshop_id = GetConVar(WORKSHOP_ID_CVAR)
        if newValue and newValue:match("^%d+$") then
            AddDownloadResources()
        end
    end, "IW4MovementWorkshopDownload")
end

concommand.Add("iw4_dynabase_status", function(ply)
    if SERVER and IsValid(ply) and not ply:IsAdmin() then
        return
    end

    local dynabase = select(1, IW4DynaBase.GetCore())
    local source = IW4DynaBase.GetSource()
    local restrictions = IW4DynaBase.GetRestrictionState()
    local mountedGenders = IW4DynaBase._mountedGenders or {}
    local dynabaseEnum = rawget(_G, "WOS_DYNABASE")
    print("[IW4-DynaBase] realm=" .. REALM_NAME
        .. " registerFile=" .. tostring(IW4DynaBase._registerFileLoaded)
        .. " registered=" .. tostring(IW4DynaBase._registered)
        .. " source=" .. tostring(source ~= nil)
        .. " shared=" .. tostring(source and source.Shared)
        .. " mountedShared=" .. tostring(mountedGenders[dynabaseEnum and dynabaseEnum.SHARED or 1])
        .. " init=" .. tostring(dynabase and dynabase.InitCompleted)
        .. " contentRestrict=" .. tostring(restrictions.content)
        .. " workshopID=" .. tostring(IW4DynaBase.GetWorkshopID())
        .. " workshopDownload=" .. tostring(IW4DynaBase._usingWorkshopDownload)
        .. " model=" .. MODEL_PATH
        .. " included=" .. tostring(IW4DynaBase._lastIncludedModelPath)
        .. " postLoad=" .. tostring(IW4DynaBase._postLoadModelPath)
        .. " registerError=" .. tostring(IW4DynaBase._lastRegisterError)
        .. " mountError=" .. tostring(IW4DynaBase._lastMountError))
end)
