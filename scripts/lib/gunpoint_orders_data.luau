-- Gunpoint Orders: animations and voice lines (scripts/lib/gunpoint_orders_data.luau)
--
-- Every dictionary and clip below is in the game's own files (build 1.0.2.1); the number after a
-- clip is its length in seconds. Nothing here is made up or added to the game.

local Data = {}

local SCARED = "gameplay@interaction_ped@intimidation@"
local ROBBERY = "gameplay@interaction_ped@handover@robbery@victim@toss@"

---------------------------------------------------------------------------
-- Movements that play once: { dictionary, { { clip, seconds }, ... } }
---------------------------------------------------------------------------

Data.TO_KNEES = { SCARED .. "on_foot@transition@to_on_knees@in_place@direct",
    { { "to_on_knees_a", 2.87 }, { "to_on_knees_b", 2.53 } } }

Data.FROM_KNEES = { SCARED .. "on_knees@transition@to_on_foot@in_place@direct",
    { { "to_on_foot_a", 3.0 }, { "to_on_foot_b", 3.2 } } }

Data.TURN_ON_KNEES = { SCARED .. "on_knees@idle@idle_turn",
    { { "idle_turn_back_left_-180", 3.27 }, { "idle_turn_back_right_180", 3.2 } } }

-- Pleading on the knees.
Data.BEG = { SCARED .. "on_knees@react@timid@high@in_place@fwd",
    { { "react_a", 5.27 }, { "react_b", 5.3 }, { "react_c", 4.77 }, { "react_d", 5.0 },
      { "react_e", 5.03 }, { "react_f", 4.3 }, { "react_g", 4.07 }, { "react_h", 3.57 } } }

-- Ducking away from a threat or a shot.
Data.FLINCH_STANDING = { SCARED .. "on_foot@flinch",
    { { "flinch_a", 2.9 }, { "flinch_b", 2.9 }, { "flinch_c", 2.9 }, { "flinch_d", 2.9 }, { "flinch_e", 2.9 } } }
Data.FLINCH_ON_KNEES = { SCARED .. "on_knees@flinch",
    { { "flinch_a", 2.8 }, { "flinch_b", 2.9 }, { "flinch_c", 2.9 }, { "flinch_d", 2.83 }, { "flinch_e", 2.9 } } }

Data.MONEY_STANDING = { ROBBERY .. "default_01@rh@stand@pocket", { { "front_0", 5.8 } } }
Data.MONEY_ON_KNEES = { ROBBERY .. "default_01@rh@knees@pocket", { { "front_0", 4.53 } } }

---------------------------------------------------------------------------
-- Poses that go on: { { dictionary, clip, seconds }, ... }
---------------------------------------------------------------------------

Data.KNEES_IDLE = {
    m = {
        { SCARED .. "on_knees@idle@variations@idle_a", "idle", 9.47 },
        { SCARED .. "on_knees@idle@variations@idle_b", "idle", 9.83 },
        { SCARED .. "on_knees@idle@variations@idle_c", "idle", 13.03 },
        { SCARED .. "on_knees@idle@variations@idle_d", "idle", 9.47 },
    },
    f = {
        { SCARED .. "on_knees_female@idle@variations@idle_a", "idle", 9.47 },
        { SCARED .. "on_knees_female@idle@variations@idle_b", "idle", 9.83 },
        { SCARED .. "on_knees_female@idle@variations@idle_c", "idle", 13.03 },
        { SCARED .. "on_knees_female@idle@variations@idle_d", "idle", 9.47 },
    },
}

-- Hands up while walking (played on the upper body only).
Data.HANDS_WALK = { "gameplay@interaction_ped@surrender@idle", "idle_walk", 10.0 }

-- Lying face down, arms up: a scenario of the game, with its own way down and up.
Data.LIE_DOWN = { hash = 0x3EE4A4DE, enter = 7.0, exit = 8.0 }

---------------------------------------------------------------------------
-- Voice lines
--
-- Ambient speech is asked for by the name of the kind of line. Which kinds an NPC has depends on
-- the NPC's voice, so the mod asks the game first (DOES_CONTEXT_EXIST_FOR_THIS_PED) and never
-- plays a kind that the voice does not have.
-- Names marked "files" were read from the game's own speech banks; the others are only candidates.
---------------------------------------------------------------------------

Data.LINES = {
    beg = {
        "beg", "begging", "beg_for_life", "beg_for_mercy", "plead", "pleading", "gun_beg", "intimidated_beg",
        "hostage_beg", "robbery_beg", "mercy", "dont_shoot", "dont_kill_me", "please_dont", "victim_beg",
        "just_leave_me", -- files
    },
    surrender = {
        "combat_surrender", -- files
        "surrender", "surrendering", "give_up", "hands_up", "intimidated", "intimidated_gen", "intimidated_med",
        "intimidated_high", "intimidated_again", "intimidated_response", "gun_cool", "comply", "obey",
    },
    scared = {
        "generic_frightened_high", "combat_cower_overwhelmed", "snap_reaction_ongoing", -- files
        "generic_frightened_med", "generic_frightened", "generic_frightened_low", "frightened", "scared", "panic",
        "cower", "cowering", "shop_scared", "gun_threat", "threatened", "threatened_gun", "held_at_gunpoint",
    },
    shocked = {
        "generic_shocked_high", "generic_shocked", "caught_off_guard", "snap_reaction_sudden", -- files
        "vocal_fx_attacked_reaction", "vocal_fx_provoked_confused", "provoked_confused", -- files
        "generic_shocked_med", "gun_reaction", "gun_drawn_reaction", "weapon_drawn_reaction",
    },
    cry = {
        "cry", "crying", "sob", "sobbing", "whimper", "whimpering", "vocal_fx_cry", "vocal_fx_sob",
        "vocal_fx_whimper", "vocal_fx_scared", "vocal_fx_frightened",
    },
    robbed = {
        "robbed", "mugged", "being_robbed", "robbery_comply", "robbery_victim", "robbery_give_money",
        "handover_money", "hand_over", "give_money", "take_my_money", "take_it", "gave_money",
    },
    leaving = {
        "combat_flee", "im_leaving", -- files
        "generic_flee", "flee", "fleeing", "gun_run", "thanks_for_mercy",
    },
    fight = {
        "generic_curse_high", "generic_outrage_insult", "close_range_do_or_die", "desperate_charge", -- files
        "generic_curse", "generic_insult_high", "fight", "fight_back", "challenge_accepted",
    },
}

-- What is said instead when a voice has nothing of a kind, closest first.
Data.INSTEAD = {
    beg = { "cry", "surrender", "scared", "shocked" },
    surrender = { "beg", "scared", "shocked" },
    scared = { "shocked", "beg", "cry" },
    shocked = { "scared" },
    cry = { "beg", "scared", "shocked" },
    robbed = { "surrender", "beg", "scared", "shocked" },
    leaving = { "scared", "shocked" },
    fight = { "shocked" },
}

-- What Jason or Lucia says with an order, when their voice has it. The first names of each kind were
-- found in Jason's own voice in the running game on 2026-12-31.
Data.MY_LINES = {
    threat = { "gun_threat", "intimidation_threaten", "hostage_threaten", "rob_threaten",
        "last_warning", "final_warning", "challenge_threaten", "threaten", "intimidate" },
    -- About a register and all the money: only for people who work in a shop.
    shop = { "rob_start", "rob_start_low" },
    hands = { "show_me_your_hands_combat", "hold_it", "hold_up", "dont_move_high" },
    knees = { "hostage_get_down", "get_on_the_ground_combat", "get_down_high", "get_down" },
    again = { "hostage_get_down_again", "gun_threat", "intimidation_threaten", "hostage_threaten", "rob_threaten" },
    down = { "hostage_get_down", "get_on_the_ground_combat", "stay_down", "get_down" },
    weapon = { "gun_threat", "drop_the_weapon_low", "drop_the_weapon_high", "drop_the_gun_final_warning" },
    walk = { "move_up", "keep_moving", "move_along", "keep_going" },
    quiet = { "hostage_shut_up", "warn_shut_up", "hostage_calm", "shut_up", "stop_that", "quit_it" },
    money = { "rob_threaten", "demand_money", "give_money" },
    go = { "get_out", "move_along" },
}

---------------------------------------------------------------------------
-- Looking for more lines
--
-- The names of most lines are not known. Once for Jason, once for Lucia and once for a man and a
-- woman in the street, the mod asks the game about every name made of these words (first, first +
-- second, first + second + third) and remembers the ones that exist. Nothing is played for this.
---------------------------------------------------------------------------

local LAST = { "", "high", "med", "low", "male", "female", "again" }

Data.WIDE_MINE = {
    { "rob", "robbery", "mug", "mugging", "holdup", "hold_up", "stickup", "stick_up", "threaten", "threat",
      "intimidate", "intimidation", "gun", "gunpoint", "aim", "hostage", "command", "order", "demand", "interrogate",
      "antagonize", "antagonise", "provoke", "taunt", "warn", "warning", "confront", "crowd_control", "combat", "shop_rob" },
    { "", "threaten", "threat", "start", "begin", "demand", "demand_money", "hurry", "hurry_up", "repeat", "nag", "idle",
      "money", "give_money", "wallet", "register", "safe", "bag", "hands_up", "hands", "get_down", "down", "knees",
      "on_knees", "kneel", "ground", "beg", "shut_up", "quiet", "dont_move", "stay", "stay_down", "stay_back", "get_back",
      "walk", "move", "turn_around", "drop_weapon", "drop_gun", "resist", "refuse", "comply", "success", "done", "finish",
      "leave", "thanks", "fail", "warning", "last_warning", "final_warning", "kill", "shoot", "insult", "response", "reply",
      "victim", "ped", "driver", "clerk", "group", "aim", "melee", "command", "greet", "first" },
    LAST,
}

-- A second round for the words of an order itself.
Data.WIDE_ORDERS = {
    { "hostage", "warn", "intimidation", "gun", "kidnap", "captive", "prisoner", "escort", "arrest", "carjack", "jack",
      "stop", "freeze", "get", "dont", "hands", "stay", "shut", "move", "keep", "turn", "drop", "give", "kneel", "down",
      "back", "follow", "come", "go", "let", "run", "calm", "look", "melee", "chase", "ped", "victim", "enemy", "civilian",
      "bystander", "witness" },
    { "", "down", "up", "back", "away", "around", "over", "here", "out", "off", "still", "there", "quiet", "moving", "walking",
      "running", "talking", "screaming", "move", "go", "stop", "wait", "follow", "come", "come_here", "turn_around", "kneel",
      "knees", "on_knees", "on_your_knees", "on_ground", "on_the_ground", "hands_up", "hands_behind_head", "face_down",
      "lie_down", "beg", "freeze", "calm", "calm_down", "dont_move", "dont_run", "dont_scream", "stay_calm", "stay_quiet",
      "stay_down", "stay_there", "stay_put", "release", "let_go", "leave", "get_lost", "go_away", "run_away", "drop_it",
      "drop_gun", "drop_weapon", "weapon", "gun", "money", "wallet", "phone", "threat", "threaten", "warning", "warn", "kill",
      "shoot", "escape", "resist", "struggle", "comply", "idle", "start", "nag", "command", "order", "instruct", "instruction" },
    LAST,
}

Data.WIDE_THEIRS = {
    { "plead", "beg", "gun", "gunpoint", "rob", "robbed", "robbery", "mugged", "mugging", "intimidated", "intimidate",
      "threatened", "threaten", "victim", "hostage", "surrender", "comply", "cower", "frightened", "scared", "panic", "cry",
      "sob", "whimper", "fear", "generic", "vocal_fx", "aimed_at", "hands_up", "holdup" },
    { "", "plead", "beg", "beg_for_life", "mercy", "for_life", "cry", "sob", "whimper", "scream", "gasp", "scared",
      "frightened", "terrified", "panic", "shocked", "surrender", "hands_up", "comply", "obey", "refuse", "resist", "defy",
      "give_money", "money", "wallet", "take_it", "handover", "no_money", "run", "flee", "leave", "let_go", "released",
      "thanks", "response", "reply", "react", "reaction", "start", "idle", "loop", "kneel", "knees", "ground", "cower",
      "help", "stop", "dont_shoot", "dont_kill", "please", "kids", "family", "threatened", "robbed", "insult", "fight",
      "cool", "calm", "victim", "hostage", "nervous", "whisper" },
    LAST,
}

-- What a found line is used for: the first entry with a word that is in its name.
Data.MEANS_MINE = {
    { "shop", { "rob_", "register", "safe", "clerk", "shop" } },
    { "hands", { "hands" } }, { "knees", { "knee", "get_down", "ground", "_down" } }, { "weapon", { "drop" } },
    { "money", { "money", "wallet", "register", "safe", "bag", "demand" } }, { "quiet", { "quiet", "shut" } },
    { "walk", { "walk", "move" } }, { "go", { "thanks", "leave", "done", "finish", "success" } }, { "threat", { "" } },
}
Data.MEANS_THEIRS = {
    { "beg", { "beg", "plead", "mercy", "life", "please", "dont_", "kids", "family" } },
    { "cry", { "cry", "sob", "whimper" } },
    { "robbed", { "money", "wallet", "take_it", "handover", "robbed" } },
    { "leaving", { "run", "flee", "leave", "let_go", "released", "thanks" } },
    { "fight", { "refuse", "resist", "defy", "insult", "fight" } },
    { "surrender", { "surrender", "hands_up", "comply", "obey", "cool", "calm" } },
    { "scared", { "scare", "fright", "terrif", "panic", "cower", "fear", "nervous", "threat", "intimid", "gun", "hostage", "victim", "scream", "gasp" } },
}

return Data
