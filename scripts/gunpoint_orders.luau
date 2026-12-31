-- Gunpoint Orders 1.2: aim a gun at somebody and tell them what to do.
-- For LMB 0.9.1 + VISE 1.2.1 (game build 1.0.2.1). Offline story mode only.
--
-- While you aim at somebody on foot:
--   tap T (controller: D-pad up)    intimidate: you tell them to get down, their hands go up, they
--                                   drop to their knees and beg. Tap again to threaten them again.
--   hold T (controller: D-pad up)   a small menu with every order
-- Settings are in IVY (F6), below Clothes, and in the shared Mods list (F7).
--
-- Only ordinary adults can be given orders: see lib/gunpoint_orders_people.luau.
-- Needs lib/gunpoint_orders_data.luau and lib/gunpoint_orders_people.luau.
-- Remove the mod by deleting these three files.

local UI = require("ui_kit")
local People = require("gunpoint_orders_people")
local Data = require("gunpoint_orders_data")

local Draw = UI.draw
local COLORS = UI.look.colors

local MOST_PEOPLE = 5       -- people under control at once
local ORDER_RANGE = 25.0    -- how far away you can give an order (metres)
local LEAVE_RANGE = 60.0    -- further away than this, people are let go
local HOLD_SECONDS = 0.28   -- a longer press opens the menu
local REAL_HIT = 5          -- health lost at once that counts as being hit; less is an old wound bleeding
local KEEP_TARGET = 0.7     -- the target stays this long after the crosshair slips off
local VERBOSE = true        -- writes what happens to vise.log, for testing

local NOBODY = string.rep("\0", 16)

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

local KEYS = { "T", "G", "H", "B", "N", "Y", "U" }
local PADS = { "DPAD_UP", "DPAD_DOWN", "DPAD_LEFT", "DPAD_RIGHT" }
local PAD_WORDS = { "D-pad up", "D-pad down", "D-pad left", "D-pad right" }

local settings = {
    on = true,
    always_obey = true,
    obey = 80,      -- percent
    hold = 10,      -- seconds a pose stays after you stop aiming
    voices = true,
    my_voice = true,
    hint = true,
    key = "T",
    pad = "DPAD_UP",
}

for name, default in pairs(settings) do
    local saved = vise.storage.get(name)
    if type(saved) == type(default) then
        settings[name] = saved
    end
end

local function index_of(list, value)
    for i, entry in ipairs(list) do
        if entry == value then
            return i
        end
    end
    return nil
end

if index_of(KEYS, settings.key) == nil then
    settings.key = "T"
end
if index_of(PADS, settings.pad) == nil then
    settings.pad = "DPAD_UP"
end
settings.obey = math.clamp(settings.obey, 0, 100)
settings.hold = math.clamp(settings.hold, 0, 60)

local function set(name, value)
    settings[name] = value
    vise.storage.set(name, value)
end

-- Since 1.2 people simply do what you say. Switched on once; after that it is your choice.
if vise.storage.get("simple") ~= true then
    set("always_obey", true)
    vise.storage.set("simple", true)
end

---------------------------------------------------------------------------
-- Small helpers
---------------------------------------------------------------------------

local clock = 0
local reported = {}

local function log(text)
    vise.log(string.sub("gunpoint_orders: " .. text, 1, 250))
end

local function note(text)
    if VERBOSE then
        log(text)
    end
end

-- Calls the game. Gives nil when the call fails, and logs each failing call once.
local function call(name, sig, ...)
    local ok, a, b, c = pcall(vise.native.call, name, sig, ...)
    if not ok then
        if not reported[name] then
            reported[name] = true
            log(name .. " failed: " .. tostring(a))
        end
        return nil
    end
    return a, b, c
end

local function anim(what, ...)
    local ok, result = pcall(vise.anim[what], ...)
    if not ok then
        if not reported[what] then
            reported[what] = true
            log("anim." .. what .. " failed: " .. tostring(result))
        end
        return nil
    end
    return result
end

local function pick(list)
    return list[math.random(1, #list)]
end

local function place(entity)
    return call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", entity, true)
end

local function distance(a, b)
    local ax, ay, az = place(a)
    local bx, by, bz = place(b)
    if ax == nil or bx == nil then
        return math.huge
    end
    return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2 + (az - bz) ^ 2)
end

local function exists(entity)
    return call("ENTITY::DOES_ENTITY_EXIST", "h->b", entity) == true
end

local function dead(entity)
    return call("ENTITY::IS_ENTITY_DEAD", "h->b", entity) == true
end

local function in_vehicle(ped)
    return call("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", ped, false, false, false) == true
end

local function armed(ped)
    return call("WEAPON::IS_PED_ARMED", "h,i32->b", ped, 7) == true
end

local message, message_until = nil, 0

local function tell(text)
    message, message_until = text, clock + 2.5
end

---------------------------------------------------------------------------
-- Voices
---------------------------------------------------------------------------

-- Speech kinds are named by the unfinished one-at-a-time hash of their name: the game adds the
-- number of the line and finishes it. Checked: "generic_greet" gives 0x9C023ECA.
local function speech_hash(name)
    if type(name) == "number" then
        return name
    end
    local h = 0
    for i = 1, #name do
        h = (h + string.byte(name, i)) % 4294967296
        h = (h + bit32.lshift(h, 10)) % 4294967296
        h = bit32.bxor(h, bit32.rshift(h, 6))
    end
    return h
end

-- Every kind of line once, as { hash, mood, name }.
local function flatten(moods)
    local out = {}
    for mood, names in pairs(moods) do
        for _, name in ipairs(names) do
            out[#out + 1] = { speech_hash(name), mood, tostring(name) }
        end
    end
    return out
end

local THEIR_KINDS = flatten(Data.LINES)
local MY_KINDS = flatten(Data.MY_LINES)
local PROBES_PER_TICK = 10
local WIDE_PER_TICK = 80

-- Lines found earlier with the wide search (see Data.WIDE_MINE), by who said them.
local function add_found(kinds, names, means)
    local known = {}
    for _, kind in ipairs(kinds) do
        known[kind[1]] = true
    end
    for _, name in ipairs(names) do
        local hash = speech_hash(name)
        if not known[hash] then
            for _, entry in ipairs(means) do
                local fits = false
                for _, word in ipairs(entry[2]) do
                    fits = fits or string.find(name, word, 1, true) ~= nil
                end
                if fits then
                    known[hash] = true
                    kinds[#kinds + 1] = { hash, entry[1], name }
                    break
                end
            end
        end
    end
end

local function saved_names(who)
    local names = vise.storage.get("found_" .. who)
    return type(names) == "table" and names or nil
end

for _, who in ipairs({ "jason", "lucia", "jason2", "lucia2" }) do
    add_found(MY_KINDS, saved_names(who) or {}, Data.MEANS_MINE)
end
for _, who in ipairs({ "m", "f" }) do
    add_found(THEIR_KINDS, saved_names(who) or {}, Data.MEANS_THEIRS)
end

local function new_voice(kinds)
    return { kinds = kinds, asked = 0, has = {}, names = {}, misses = {}, recent = {}, quiet_until = 0 }
end

-- Asks the game, a few at a time, which kinds of line this voice has.
local function learn_voice(ped, voice, who)
    if voice.asked >= #voice.kinds then
        return
    end
    for _ = 1, PROBES_PER_TICK do
        voice.asked += 1
        local kind = voice.kinds[voice.asked]
        if kind == nil then
            voice.asked = #voice.kinds
            break
        end
        if call("AUDIO::DOES_CONTEXT_EXIST_FOR_THIS_PED", "h,u32,b->b", ped, kind[1], false) == true then
            voice.has[kind[2]] = voice.has[kind[2]] or {}
            table.insert(voice.has[kind[2]], kind[1])
            voice.names[kind[1]] = kind[3]
        end
    end
    if voice.asked >= #voice.kinds then
        local names = {}
        for _, name in pairs(voice.names) do
            names[#names + 1] = name
        end
        table.sort(names)
        note(who .. " voice has " .. #names .. " kinds of line")
        for i = 1, #names, 6 do
            note("  " .. table.concat(names, " ", i, math.min(i + 5, #names)))
        end
    end
end

-- The voices of people you aimed at, so that they can speak right after your first order.
local voices, voice_count = {}, 0

local function voice_of(ped)
    if voices[ped] == nil then
        if voice_count >= 40 then
            voices, voice_count = {}, 0
        end
        voices[ped] = new_voice(THEIR_KINDS)
        voice_count += 1
    end
    return voices[ped]
end

-- One wide search at a time, a few names per frame.
local search = nil

local function start_search(who, ped, words)
    if search == nil and saved_names(who) == nil then
        search = { who = who, ped = ped, words = words, at = { 1, 1, 1 }, found = {}, asked = 0 }
        note("looking for more lines: " .. who)
    end
end

local function run_search()
    local s = search
    if s == nil then
        return
    elseif not exists(s.ped) then
        search = nil -- gone before the end: starts again with somebody else
        return
    end
    for _ = 1, WIDE_PER_TICK do
        local a = s.words[1][s.at[1]]
        if a == nil then
            vise.storage.set("found_" .. s.who, s.found)
            note(s.who .. ": " .. #s.found .. " lines out of " .. s.asked .. " names")
            for i = 1, #s.found, 6 do
                note("  " .. table.concat(s.found, " ", i, math.min(i + 5, #s.found)))
            end
            local mine = #s.who > 1 -- "m" and "f" are people in the street
            add_found(mine and MY_KINDS or THEIR_KINDS, s.found, mine and Data.MEANS_MINE or Data.MEANS_THEIRS)
            search = nil
            return
        end
        local name = a
        for i = 2, 3 do
            local word = s.words[i][s.at[i]]
            if word ~= "" then
                name = name .. "_" .. word
            end
        end
        s.asked += 1
        if #s.found < 150
            and call("AUDIO::DOES_CONTEXT_EXIST_FOR_THIS_PED", "h,u32,b->b", s.ped, speech_hash(name), false) == true then
            table.insert(s.found, name)
        end
        s.at[3] += 1
        if s.words[3][s.at[3]] == nil then
            s.at[3] = 1
            s.at[2] += 1
            if s.words[2][s.at[2]] == nil then
                s.at[2] = 1
                s.at[1] += 1
            end
        end
    end
end

local speech = buffer.create(128)

-- How a line is asked for: { kind of request, force }. The first is what the game's own scripts
-- use; the others are the ones VISE's notes describe. When three lines in a row stay silent the
-- next one is tried, and the first that is heard is kept.
local STYLES = { { 0xA7D938A5, 0 }, { 0xF85DD899, 0 }, { 0x3CA9FB81, 0 }, { 0xA7D938A5, 1 }, { 0xF85DD899, 1 } }
local style, style_works, style_silent = 1, false, 0
local LOAD_SECONDS = 2.5 -- a line may need this long before it is heard

local function speak(ped, hash, to)
    buffer.fill(speech, 0, 0, 128)
    buffer.writeu32(speech, 0x10, hash)
    buffer.writei32(speech, 0x14, STYLES[style][2])
    buffer.writei32(speech, 0x18, -1)
    buffer.writeu32(speech, 0x1C, STYLES[style][1])
    buffer.writei32(speech, 0x24, 4)
    buffer.writei32(speech, 0x28, 2)
    if to ~= nil then
        buffer.writestring(speech, 0x2C, to, 16)
    end
    buffer.writei32(speech, 0x40, 2)
    buffer.writeu32(speech, 0x44, 0x00010101)
    return call("AUDIO::PLAY_PED_AMBIENT_SPEECH_NATIVE", "h,buf->b", ped, speech) == true
end

local function talking(ped)
    return call("AUDIO::IS_AMBIENT_SPEECH_PLAYING", "h->b", ped) == true
        or (call("AUDIO::_GET_PLAYING_SPEECH_CONTEXT", "h->u32", ped) or 0) ~= 0
end

-- The line to say: from the first of these moods that this voice has, not one said just before.
local function choose_line(voice, moods)
    for _, mood in ipairs(moods) do
        local fresh, any = {}, {}
        for _, hash in ipairs(voice.has[mood] or {}) do
            if (voice.misses[hash] or 0) < 2 then
                any[#any + 1] = hash
                if table.find(voice.recent, hash) == nil then
                    fresh[#fresh + 1] = hash
                end
            end
        end
        if #fresh > 0 then
            return pick(fresh)
        elseif #any > 0 then
            return pick(any)
        end
    end
    return nil
end

local function say(ped, voice, moods, to)
    if voice.check ~= nil or clock < voice.quiet_until or talking(ped) then
        return false
    end
    local hash = choose_line(voice, moods)
    if hash == nil then
        return false
    end
    voice.check = { hash = hash, at = clock, answer = speak(ped, hash, to), style = style }
    table.insert(voice.recent, 1, hash)
    voice.recent[4] = nil
    return true
end

-- Was the line really said? With a request that works, a line that stays silent twice is not used
-- again. True when a line stayed silent.
local function check_line(ped, voice)
    local check = voice.check
    if check == nil then
        return false
    end
    local name = tostring(voice.names[check.hash])
    if talking(ped) then
        voice.check = nil
        voice.quiet_until = clock + 1.0
        if check.style == style then
            style_works = true
        end
        note(string.format("heard: %s (request %d, after %.1f s)", name, check.style, clock - check.at))
        return false
    elseif clock < check.at + LOAD_SECONDS then
        return false
    end
    voice.check = nil
    local last = call("AUDIO::_GET_LAST_PLAYED_SPEECH_FOR_PED", "h->u32", ped) or 0
    note(string.format("silent: %s (request %d, answer %s, last said %08X, asked %08X)", name, check.style,
        tostring(check.answer), last, check.hash))
    if style_works then
        voice.misses[check.hash] = (voice.misses[check.hash] or 0) + 1
    elseif check.style == style then
        style_silent += 1
        if style_silent >= 3 then
            style_silent = 0
            style = style % #STYLES + 1
        end
    end
    return true
end

local me = nil          -- your ped
local my_voice = nil
local my_voice_ped = nil

local my_next, my_next_until = nil, 0

-- Your line with an order. Still busy with the last one: it comes right after, or not at all when
-- that takes too long.
local function i_say(mood, to)
    if (mood == "hands" or mood == "money")
        and People.in_shop(call("ENTITY::GET_ENTITY_MODEL", "h->u64", to)) then
        mood = "shop"
    end
    my_next, my_next_until = mood, clock + 2.5
end

local function my_turn()
    if my_next == nil then
        return
    elseif not settings.my_voice or my_voice == nil or clock > my_next_until then
        my_next = nil
    elseif say(me, my_voice, { my_next, "threat" }, nil) then
        my_next = nil
    end
end

---------------------------------------------------------------------------
-- People under control
---------------------------------------------------------------------------

local people = {}   -- handle -> record
local refused = {}  -- handle -> until when people who fought back or ran are left alone
local REFUSE_SECONDS = 45

local function count_people()
    local n = 0
    for _ in pairs(people) do
        n += 1
    end
    return n
end

local function play(r, dict, clip, opts)
    r.playing = { dict, clip }
    return anim("play", r.ped, dict, clip, opts)
end

local ONCE = { loop = false, hold_last_frame = true, blend_in = 0.35, blend_out = 0.35 }
local ON = { loop = true, blend_in = 0.5, blend_out = 0.4 }
local WALKING = { loop = true, upper_body = true, secondary = true, movable = true, blend_in = 0.4, blend_out = 0.4 }

-- A step: { dict = needed first, run = what to do, wait = seconds until the next step,
--           check = the next step also waits for this, limit = but no longer than this }
local function once(movement)
    local clip = pick(movement[2])
    return {
        dict = movement[1],
        run = function(r)
            play(r, movement[1], clip[1], ONCE)
        end,
        wait = math.max(0.2, clip[2] - 0.35),
    }
end

local function lying(r)
    return call("PED::IS_PED_USING_SCENARIO_HASH", "h,u32->b", r.ped, Data.LIE_DOWN.hash) == true
end

-- The steps from where somebody is now to standing.
local function steps_up(r)
    if r.posture == "knees" then
        return { once(Data.FROM_KNEES) }
    elseif r.posture == "ground" then
        return { {
            run = function()
                call("PED::SET_PED_SHOULD_PLAY_NORMAL_SCENARIO_EXIT", "h->", r.ped)
                call("TASK::CLEAR_PED_TASKS", "h,b,b->", r.ped, false, false)
            end,
            wait = 1.0,
            check = function()
                return not lying(r)
            end,
            limit = Data.LIE_DOWN.exit,
        } }
    elseif r.posture == "walking" then
        return { {
            run = function()
                anim("stop", r.ped, Data.HANDS_WALK[1], Data.HANDS_WALK[2], 0.4)
                call("TASK::CLEAR_PED_TASKS", "h,b,b->", r.ped, false, false)
            end,
            wait = 0.3,
        } }
    end
    return {}
end

-- The steps from where somebody is now to their knees.
local function steps_to_knees(r)
    if r.posture == "knees" then
        return {}
    end
    local steps = steps_up(r)
    steps[#steps + 1] = once(Data.TO_KNEES)
    return steps
end

local function start(r, pose, posture, steps, idle)
    r.pose, r.posture = pose, posture
    r.steps, r.step, r.step_at, r.step_limit = steps, 0, clock, nil
    r.idle, r.idle_at, r.idle_last = idle, 0, nil
    r.load_since = nil
end

local release

local function run_steps(r)
    while r.steps ~= nil and clock >= r.step_at do
        local before = r.steps[r.step]
        if before ~= nil and before.check ~= nil and clock < r.step_limit and not before.check() then
            return
        end
        local step = r.steps[r.step + 1]
        if step == nil then
            r.steps = nil
            return
        end
        if step.dict ~= nil and anim("has_dict_loaded", step.dict) ~= true then
            if r.load_since == nil then
                r.load_since = clock
                anim("request_dict", step.dict)
            elseif clock - r.load_since > 4 then
                log("this animation did not load: " .. step.dict)
                r.steps = nil
                release(r, "stop")
            end
            return
        end
        r.load_since = nil
        r.step += 1
        step.run(r)
        r.step_at = clock + (step.wait or 0)
        r.step_limit = r.step_at + (step.limit or 0)
        if people[r.ped] ~= r then
            return
        end
    end
end

-- Goes on with a pose: another variation each time, blended into the last one.
local function run_idle(r)
    if r.steps ~= nil or r.idle == nil or clock < r.idle_at then
        return
    end
    r.idle(r)
end

local function idle_on_knees(r)
    local list = Data.KNEES_IDLE[r.sex]
    local n = math.random(1, #list)
    if n == r.idle_last then
        n = n % #list + 1
    end
    local entry = list[n]
    if anim("has_dict_loaded", entry[1]) ~= true then
        anim("request_dict", entry[1])
        r.idle_at = clock + 0.1
        return
    end
    r.idle_last = n
    play(r, entry[1], entry[2], ON)
    r.idle_at = clock + entry[3] * math.random(1, 2)
end

-- Begging: pleads, holds the pose for a moment, pleads again.
local function idle_begging(r)
    if r.pleaded then
        r.pleaded = false
        idle_on_knees(r)
        r.idle_at = clock + 9 + math.random() * 6
        return
    end
    if anim("has_dict_loaded", Data.BEG[1]) ~= true then
        anim("request_dict", Data.BEG[1])
        r.idle_at = clock + 0.1
        return
    end
    local clip = pick(Data.BEG[2])
    if clip[1] == r.last_plea then
        clip = Data.BEG[2][index_of(Data.BEG[2], clip) % #Data.BEG[2] + 1]
    end
    r.last_plea = clip[1]
    r.pleaded = true
    play(r, Data.BEG[1], clip[1], ONCE)
    r.idle_at = clock + clip[2] - 0.35
end

---------------------------------------------------------------------------
-- Poses
---------------------------------------------------------------------------

local hands_step

-- Ducks away for a moment and goes back to the pose.
local function flinch(r)
    if r.steps ~= nil or r.leaving or clock < (r.flinch_at or 0) then
        return
    end
    r.flinch_at = clock + 5
    if r.posture == "knees" then
        r.pleaded = true
        start(r, r.pose, "knees", { once(Data.FLINCH_ON_KNEES) }, r.idle)
    elseif r.posture == "standing" and r.pose == "hands" then
        start(r, "hands", "standing", { once(Data.FLINCH_STANDING), hands_step(r) }, nil)
    end
end

hands_step = function(r)
    return {
        run = function()
            r.playing = nil
            call("TASK::TASK_HANDS_UP", "h,i32,h,i32,i32->", r.ped, -1, r.turned and NOBODY or me, -1, 0)
        end,
        wait = 1.0,
    }
end

local function pose_hands(r)
    local steps = steps_up(r)
    steps[#steps + 1] = hands_step(r)
    start(r, "hands", "standing", steps, nil)
end

local function pose_knees(r)
    start(r, "knees", "knees", steps_to_knees(r), idle_on_knees)
end

local function pose_beg(r)
    r.pleaded = false
    start(r, "beg", "knees", steps_to_knees(r), idle_begging)
end

-- Everything in one go: hands up, down on the knees, begging.
local function pose_intimidated(r)
    local steps = {}
    if r.posture ~= "knees" then
        steps = steps_up(r)
        steps[#steps + 1] = hands_step(r)
        steps[#steps].wait = 0.9 + math.random() * 0.7
        steps[#steps + 1] = once(Data.TO_KNEES)
    end
    r.pleaded = false
    start(r, "beg", "knees", steps, idle_begging)
end

local function pose_down(r)
    local steps = steps_up(r)
    steps[#steps + 1] = {
        run = function()
            r.playing = nil
            local heading = call("ENTITY::GET_ENTITY_HEADING", "h->f32", r.ped) or 0
            call("TASK::TASK_START_SCENARIO_IN_PLACE_HASH", "h,u32,i32,b,u32,f32,b->",
                r.ped, Data.LIE_DOWN.hash, -1, true, 0, heading, false)
        end,
        wait = Data.LIE_DOWN.enter,
    }
    steps[#steps + 1] = {
        run = function()
            if not lying(r) then
                note("lying down did not start for this person")
                tell("They won't lie down here")
                r.posture = "standing"
                pose_hands(r)
            end
        end,
    }
    start(r, "down", "ground", steps, nil)
end

local function pose_turn(r)
    r.turned = not r.turned
    if r.posture == "knees" then
        local go_on = r.idle
        start(r, r.pose, "knees", { once(Data.TURN_ON_KNEES) }, go_on)
        return
    end
    local steps = steps_up(r)
    steps[#steps + 1] = {
        run = function()
            r.playing = nil
            local heading = (call("ENTITY::GET_ENTITY_HEADING", "h->f32", r.ped) or 0) + math.pi
            if heading > math.pi then
                heading -= 2 * math.pi
            end
            call("TASK::TASK_ACHIEVE_HEADING", "h,f32,i32->", r.ped, heading, 2500)
        end,
        wait = 1.8,
    }
    steps[#steps + 1] = hands_step(r)
    start(r, "hands", "standing", steps, nil)
end

-- ahead: they walk in front of you, otherwise behind you.
local function pose_walk(r, ahead)
    r.turned = false
    local steps = steps_up(r)
    steps[#steps + 1] = {
        dict = Data.HANDS_WALK[1],
        run = function()
            call("TASK::TASK_FOLLOW_TO_OFFSET_OF_ENTITY", "h,h,v3,f32,i32,f32,b,b,b,b,b->",
                r.ped, me, 0.0, ahead and 3.5 or -1.8, 0.0, 1.0, -1, 0.8, false, true, false, false, false)
        end,
        wait = 0.25,
    }
    steps[#steps + 1] = {
        run = function()
            play(r, Data.HANDS_WALK[1], Data.HANDS_WALK[2], WALKING)
        end,
        wait = 0.5,
    }
    start(r, ahead and "ahead" or "follow", "walking", steps, nil)
end

local WALLET = 0x96F2DE61 -- PATHSET_PLAYER_CURRENCY

local function pose_money(r)
    r.paid = true
    local on_knees = r.posture == "knees"
    local movement = on_knees and Data.MONEY_ON_KNEES or Data.MONEY_STANDING
    local pose, idle = r.pose, r.idle
    local steps = {}
    if not on_knees then
        steps = steps_up(r)
    end
    local give = once(movement)
    local whole = give.wait
    give.wait = whole * 0.6
    steps[#steps + 1] = give
    steps[#steps + 1] = {
        run = function()
            local amount = math.random(8, 140)
            if call("VISE::_ADD_CASH", "u32,i64->i64", WALLET, amount) ~= nil then
                tell("+$" .. amount)
            end
        end,
        wait = whole * 0.4,
    }
    if on_knees then
        start(r, pose, "knees", steps, idle)
    else
        steps[#steps + 1] = hands_step(r)
        start(r, "hands", "standing", steps, nil)
    end
end

local function drop_weapon(r)
    call("WEAPON::MAKE_PED_DROP_WEAPON", "h,b,i32,b,b->h", r.ped, true, 0, true, false)
    r.weapon_check = clock + 0.8
end

---------------------------------------------------------------------------
-- Taking somebody under control and letting them go
---------------------------------------------------------------------------

local function mute(r, on)
    call("AUDIO::STOP_PED_SPEAKING", "h,b->", r.ped, on)
end

local function hold_events(ped, on)
    call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", ped, on)
    call("PED::SET_PED_KEEP_TASK", "h,b->", ped, on)
end

local function forget(r)
    people[r.ped] = nil
    if exists(r.ped) then
        if r.quiet then
            mute(r, false)
        end
        hold_events(r.ped, false)
    end
end

local function run_away(ped)
    call("TASK::TASK_FLEE_PED", "h,h,i32,u64->", ped, me or NOBODY, 4, "0x0000000000000000")
end

-- how: "run"   they get up and run away
--      "now"   they run away at once (hurt or knocked over: the game moves them already)
--      "stop"  everything stops at once (the mod is switched off or reloaded)
release = function(r, how)
    if people[r.ped] ~= r then
        return
    end
    if how == "stop" or how == "now" or not exists(r.ped) or dead(r.ped) then
        local alive = exists(r.ped) and not dead(r.ped)
        forget(r)
        if alive then
            if r.playing ~= nil then
                anim("stop", r.ped, r.playing[1], r.playing[2], 0.4)
            end
            call("TASK::CLEAR_PED_TASKS", "h,b,b->", r.ped, false, false)
            if how == "now" then
                run_away(r.ped)
            end
        end
        return
    end
    if r.leaving then
        return
    end
    r.leaving = true
    r.pending = nil
    r.leave_by = clock + 12
    if r.quiet then
        r.quiet = false
        mute(r, false)
    end
    r.next_line = clock + 0.5
    local steps = steps_up(r)
    steps[#steps + 1] = {
        run = function()
            forget(r)
            run_away(r.ped)
        end,
    }
    start(r, "leaving", "standing", steps, nil)
end

local function take(ped, sex)
    local r = {
        ped = ped, sex = sex, pose = "none", posture = "standing",
        armed = armed(ped), health = call("ENTITY::GET_ENTITY_HEALTH", "h->i32", ped) or 0,
        aimed_at = clock, voice = voice_of(ped), next_line = math.huge, next_check = 0,
        said = 0,
    }
    people[ped] = r
    hold_events(ped, true)
    return r
end

-- What somebody does with your first order.
local function reaction(r)
    if settings.always_obey then
        return "obey"
    end
    local chance = settings.obey / 100
    if r.armed then
        chance *= 0.6
    end
    if math.random() < chance then
        return "obey"
    end
    return r.armed and "fight" or "run"
end

local MOODS = {
    hands = "surrender", knees = "scared", beg = "beg", down = "scared", ahead = "scared", follow = "scared",
    leaving = "leaving", none = "shocked",
}

local function moods_of(r)
    local mood = MOODS[r.pose] or "scared"
    if r.say_next ~= nil then
        mood, r.say_next = r.say_next, nil
    elseif r.pose ~= "leaving" and r.pose ~= "beg" and r.said > 0 then
        mood = pick({ "scared", "surrender", "beg" })
    end
    local moods = { mood }
    for _, other in ipairs(Data.INSTEAD[mood] or {}) do
        moods[#moods + 1] = other
    end
    return moods
end

---------------------------------------------------------------------------
-- Orders
---------------------------------------------------------------------------

local ORDERS = {
    { id = "intimidate", label = "Intimidate", mine = "knees", run = pose_intimidated,
      when = function(r) return r == nil or r.pose ~= "beg" end },
    { id = "hands", label = "Hands up", mine = "hands", run = pose_hands },
    { id = "knees", label = "On your knees", mine = "knees", run = pose_knees },
    { id = "beg", label = "Beg for your life", mine = "threat", run = pose_beg },
    { id = "down", label = "Lie face down", mine = "down", run = pose_down },
    { id = "threaten", label = "Threaten again", mine = "again", keeps_pose = true, says = "beg", run = flinch,
      when = function(r) return r ~= nil and r.posture ~= "walking" end },
    { id = "turn", label = "Turn around", mine = "hands", run = pose_turn,
      when = function(r) return r == nil or r.posture ~= "ground" end },
    { id = "ahead", label = "Walk ahead of me", mine = "walk", run = function(r) pose_walk(r, true) end },
    { id = "follow", label = "Follow me", mine = "walk", run = function(r) pose_walk(r, false) end },
    { id = "weapon", label = "Drop your weapon", mine = "weapon", run = drop_weapon, keeps_pose = true,
      when = function(r, ped) return armed(ped) end },
    { id = "money", label = "Hand over your money", mine = "money", run = pose_money, says = "robbed",
      when = function(r) return r == nil or (not r.paid and r.posture ~= "ground") end },
    { id = "quiet", label = "Be quiet", mine = "quiet", keeps_pose = true,
      run = function(r) r.quiet = true; mute(r, true) end,
      when = function(r) return r ~= nil and not r.quiet end },
    { id = "talk", label = "You can talk", mine = "threat", keeps_pose = true,
      run = function(r) r.quiet = false; mute(r, false) end,
      when = function(r) return r ~= nil and r.quiet == true end },
    { id = "stay", label = "Stay there", mine = "threat", keeps_pose = true,
      run = function(r) r.stay = true; tell("They stay until you let them go") end,
      when = function(r) return r ~= nil and not r.stay end },
    { id = "go", label = "Let them go", mine = "go", run = function(r) release(r, "run") end,
      when = function(r) return r ~= nil end },
}

local BY_ID = {}
for _, order in ipairs(ORDERS) do
    BY_ID[order.id] = order
end

local function fight_back(r)
    forget(r)
    refused[r.ped] = clock + REFUSE_SECONDS
    if settings.voices then
        say(r.ped, r.voice, { "fight", "shocked" }, me)
    end
    call("TASK::TASK_COMBAT_PED", "h,h,u32,i32,i32,i32->", r.ped, me, 0, 16, 0, 0)
end

local function give_order(ped, sex, order)
    local r = people[ped]
    if r ~= nil and (r.leaving or r.pending ~= nil) then
        return
    end
    i_say(order.mine, ped)
    if r == nil then
        if count_people() >= MOST_PEOPLE then
            tell("You can't watch more than " .. MOST_PEOPLE .. " people")
            return
        end
        r = take(ped, sex)
        local does = reaction(r)
        note("order " .. order.id .. ": new person (" .. sex .. (r.armed and ", armed" or "") .. ") will " .. does)
        if does == "fight" then
            fight_back(r)
            return
        elseif does == "run" then
            refused[ped] = clock + REFUSE_SECONDS
            release(r, "now")
            if settings.voices then
                say(ped, r.voice, { "leaving", "scared", "shocked" }, me)
            end
            return
        end
        if order.keeps_pose then
            pose_hands(r)
        end
    else
        note("order " .. order.id .. " from " .. r.pose)
    end
    r.aimed_at = clock
    -- They need a moment to take in what you said, then they do it.
    r.pending, r.pending_at = order, clock + 0.35 + math.random() * 0.55
    r.next_line = math.huge
end

local function carry_out(r)
    local order = r.pending
    if order == nil or clock < r.pending_at then
        return
    end
    r.pending = nil
    r.say_next = order.says
    r.next_line = clock + 0.6 + math.random() * 0.8
    order.run(r)
end

local floor_until = 0 -- one person talks at a time

-- One answer to an order, then only now and then something more.
local function speak_up(r)
    if not settings.voices or r.quiet or clock < r.next_line or r.voice.asked < #r.voice.kinds then
        return
    end
    if clock < floor_until or my_next ~= nil or (me ~= nil and talking(me)) then
        r.next_line = clock + 0.4
        return
    end
    if say(r.ped, r.voice, moods_of(r), me) then
        r.said += 1
        floor_until = clock + 2.5
    end
    r.next_line = clock + 9 + math.random() * 7 + math.min(r.said, 4) * 2
end

-- The next order when the button is only tapped.
local function next_order(r)
    if r ~= nil and (r.pose == "beg" or r.pose == "down") then
        return BY_ID.threaten
    end
    return BY_ID.intimidate
end

---------------------------------------------------------------------------
-- Who you aim at
---------------------------------------------------------------------------

local aim_out = buffer.create(32)
local target, target_sex, target_until = nil, nil, 0
local aiming = false

-- "m" or "f" when this ped may be given orders, else nil.
local function may_order(ped)
    if ped == me or clock < (refused[ped] or 0) or not exists(ped) or dead(ped) then
        return nil
    end
    local sex = People.sex(call("ENTITY::GET_ENTITY_MODEL", "h->u64", ped))
    if sex == nil
        or call("PED::IS_PED_HUMAN", "h->b", ped) ~= true
        or call("PED::IS_PED_RAGDOLL", "h->b", ped) == true
        or in_vehicle(ped)
        or distance(me, ped) > ORDER_RANGE then
        return nil
    end
    return sex
end

local function look_at_target()
    aiming = false
    local player = call("PLAYER::GET_PLAYER_INDEX", "->i32")
    if player == nil or call("PLAYER::IS_PLAYER_FREE_AIMING", "i32->b", player) ~= true
        or in_vehicle(me) or not armed(me) then
        target = nil
        return
    end
    aiming = true
    buffer.fill(aim_out, 0, 0, 32)
    if call("PLAYER::GET_ENTITY_PLAYER_IS_FREE_AIMING_AT", "i32,buf->b", player, aim_out) == true then
        local ped = buffer.readstring(aim_out, 0, 16)
        if ped ~= NOBODY then
            local sex = may_order(ped)
            if sex ~= nil then
                target, target_sex, target_until = ped, sex, clock + KEEP_TARGET
                learn_voice(ped, voice_of(ped), sex == "f" and "her" or "his")
                return
            end
        end
    end
    if clock > target_until or (target ~= nil and not exists(target)) then
        target = nil
    end
end

---------------------------------------------------------------------------
-- Buttons and the menu
---------------------------------------------------------------------------

local menu = { open = false, rows = {}, chosen = 1 }
local held = {}
local press_at = nil
local on_pad = false

-- True in the frame a button goes down.
local function went_down(name, is_down)
    local before = held[name]
    held[name] = is_down
    return is_down and not before
end

local function key(name)
    return vise.input.is_down(name) == true
end

local function pad(name)
    return vise.input.pad_is_down(name) == true
end

local DIGITS = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "MINUS", "EQUALS" }
local DIGIT_WORDS = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "=" }

local function open_menu()
    local r = people[target]
    menu.rows = {}
    for _, order in ipairs(ORDERS) do
        if order.when == nil or order.when(r, target) then
            table.insert(menu.rows, order)
        end
    end
    menu.ped, menu.sex = target, target_sex
    menu.open = true
    local suggested = next_order(r)
    menu.chosen = index_of(menu.rows, suggested) or 1
end

local function choose(n)
    local order = menu.rows[n]
    if order == nil then
        return
    end
    menu.open = false
    if may_order(menu.ped) ~= nil then
        give_order(menu.ped, menu.sex, order)
    end
end

-- Game controls switched off while they are used here (the same ones as in the UI kit).
local PAD_ACTIONS = {
    DPAD_UP = { 0x4CF871D0 },                 -- phone
    DPAD_DOWN = { 0x0F39B3D4, 0x972F8D1E },   -- radar mode, character wheel
    DPAD_LEFT = {},
    DPAD_RIGHT = { 0xB73BCA77, 0xF19BE385 },  -- context, context secondary
}
local MENU_ACTIONS = {
    0x4CF871D0, 0x0F39B3D4, 0x972F8D1E, 0xB73BCA77, 0xF19BE385,
    0x8FFC75D6, -- sprint (A)
    0xE30CD707, -- reload (B)
    0xB2F377E8, -- melee (B)
}

local function block(list)
    for _, control in ipairs(list) do
        call("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, control, false)
    end
end

local menu_released = true -- the button that opened the menu was let go again

local function buttons()
    if key("RMB") then
        on_pad = false
    elseif pad("LT") then
        on_pad = true
    end
    local down = key(settings.key) or pad(settings.pad)
    local pressed = went_down("order", down)
    local up = went_down("up", key("UP") or pad("DPAD_UP"))
    local below = went_down("down", key("DOWN") or pad("DPAD_DOWN"))
    local accept = went_down("accept", key("RETURN") or pad("A"))
    local back = went_down("back", key("BACK") or pad("B"))
    local digit = nil
    for i, name in ipairs(DIGITS) do
        if went_down(name, key(name)) then
            digit = i
        end
    end

    if menu.open then
        block(MENU_ACTIONS)
        if not down then
            menu_released = true
        end
        if not aiming or back or not exists(menu.ped) or (pressed and key(settings.key)) then
            menu.open = false
            press_at = nil
        elseif digit ~= nil then
            choose(digit)
        elseif accept then
            choose(menu.chosen)
        elseif up and menu_released then
            menu.chosen = (menu.chosen - 2) % #menu.rows + 1
        elseif below then
            menu.chosen = menu.chosen % #menu.rows + 1
        end
        return
    end

    if target == nil then
        press_at = nil
        return
    end
    block(PAD_ACTIONS[settings.pad])
    if pressed then
        press_at = clock
    end
    if press_at ~= nil then
        if down and clock - press_at >= HOLD_SECONDS then
            press_at = nil
            menu_released = false
            open_menu()
        elseif not down then
            press_at = nil
            give_order(target, target_sex, next_order(people[target]))
        end
    end
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------

local WHITE = COLORS.text
local INK = COLORS.ink
local PANEL = { 32, 32, 44, 0.9 }
local SOFT = { 249, 249, 249, 0.55 }

-- A keyboard key or a controller button, h high. Returns its width.
local function draw_button(x, y, h, key_name, pad_name)
    if on_pad then
        local w, bh = Draw.button_size(pad_name, h)
        Draw.icon(pad_name, x, y + (h - bh) / 2, w, bh)
        return w
    end
    local size = h * 0.62
    local w = math.max(h, Draw.measure(key_name, size, "heavy") + h * 0.5)
    Draw.round_rect(x, y, w, h, h * 0.2, WHITE)
    Draw.text(key_name, x + w / 2, y + h * 0.17, { size = size, face = "heavy", color = INK, align = "center" })
    return w
end

local function order_button(x, y, h)
    return draw_button(x, y, h, settings.key, "btn_" .. string.lower(settings.pad))
end

local ROW, HEAD, FOOT, WIDE = 34, 40, 40, 320

local function draw_menu()
    local h = HEAD + #menu.rows * ROW + FOOT
    local x = Draw.width() / 2 + 170
    local y = (Draw.height() - h) / 2
    Draw.round_rect(x, y, WIDE, h, 10, PANEL)
    Draw.text("ORDERS", x + 16, y + 11, { size = 19, face = "heavy", color = COLORS.pink })
    Draw.text(count_people() .. " / " .. MOST_PEOPLE, x + WIDE - 16, y + 12,
        { size = 17, face = "bold", color = SOFT, align = "right" })
    for i, order in ipairs(menu.rows) do
        local top = y + HEAD + (i - 1) * ROW
        local chosen = i == menu.chosen
        if chosen then
            Draw.round_rect(x + 8, top, WIDE - 16, ROW - 2, 6, WHITE)
        end
        Draw.text(order.label, x + 18, top + 6, { size = 20, face = "bold", color = chosen and INK or WHITE })
        if not on_pad then
            Draw.text(DIGIT_WORDS[i] or "", x + WIDE - 20, top + 7,
                { size = 18, face = "bold", color = chosen and INK or SOFT, align = "right" })
        end
    end
    local foot = y + h - FOOT + 9
    local w = draw_button(x + 16, foot, 22, "Enter", "btn_a")
    Draw.text("Choose", x + 24 + w, foot + 2, { size = 17, face = "bold", color = SOFT })
    local x2 = x + WIDE / 2 + 20
    w = draw_button(x2, foot, 22, settings.key, "btn_b")
    Draw.text("Close", x2 + 8 + w, foot + 2, { size = 17, face = "bold", color = SOFT })
end

local function draw_hint()
    local r = people[target]
    if r ~= nil and r.leaving then
        return
    end
    local x, y = Draw.width() / 2 + 60, Draw.height() / 2 + 46
    local w = order_button(x, y, 24)
    Draw.text(next_order(r).label, x + w + 9, y + 2, { size = 19, face = "bold", color = WHITE, shadow = true })
end

UI.hud(function()
    if menu.open then
        draw_menu()
    elseif target ~= nil and settings.hint then
        draw_hint()
    end
    if message ~= nil and clock < message_until then
        Draw.text(message, Draw.width() / 2, Draw.height() / 2 + 120,
            { size = 21, face = "bold", color = WHITE, align = "center", shadow = true })
    end
end)

---------------------------------------------------------------------------
-- Settings page, in the shared Mods list
---------------------------------------------------------------------------

-- Built again each time it opens: the settings can be changed from IVY too.
local settings_page = {}

function settings_page.open()
    local page = UI.page({ title = "Gunpoint Orders", tabs = {
        { name = "Orders", rows = {
            UI.toggle("Gunpoint Orders", settings.on, function(v) set("on", v) end,
                { desc = "Aim at somebody and tap the order button, or hold it for every order." }),
            UI.toggle("Everyone Always Obeys", settings.always_obey, function(v) set("always_obey", v) end,
                { desc = "Nobody runs away or fights back." }),
            UI.slider("Obey Chance", { min = 0, max = 100, step = 5, value = settings.obey,
                desc = "How many people do what you say, in percent. Armed people obey less often." },
                function(v) set("obey", v) end),
            UI.slider("Hold Time", { min = 0, max = 60, step = 5, value = settings.hold,
                desc = "Seconds people stay in their pose after you stop aiming." },
                function(v) set("hold", v) end),
        } },
        { name = "Voices", rows = {
            UI.toggle("People Talk", settings.voices, function(v) set("voices", v) end,
                { desc = "People beg, cry and give up with their own voice." }),
            UI.toggle("You Talk", settings.my_voice, function(v) set("my_voice", v) end,
                { desc = "Jason or Lucia says something with an order, when they have a line for it." }),
        } },
        { name = "Controls", rows = {
            UI.choice("Keyboard", KEYS, index_of(KEYS, settings.key), function(v) set("key", v) end,
                { desc = "The order button on the keyboard." }),
            UI.choice("Controller", PAD_WORDS, index_of(PADS, settings.pad), function(_, i) set("pad", PADS[i]) end,
                { desc = "The order button on the controller, only while you aim at somebody." }),
            UI.toggle("Show The Hint", settings.hint, function(v) set("hint", v) end,
                { desc = "Shows the button next to the crosshair when you can give an order." }),
        } },
    } })
    page:open()
end

UI.mods_pad = nil -- no controller buttons for the Mods list: LB + RB belongs to the weapon wheel
UI.register("Gunpoint Orders", settings_page, { desc = "Aim at people and tell them what to do." })

---------------------------------------------------------------------------
-- The same settings for other menus (IVY shows them below Clothes)
---------------------------------------------------------------------------

local let_everybody_go

local function on_off(value)
    return value and "On" or "Off"
end

-- The rows to show: { header = true, label } or { id, label, value, once = true for a button }.
local function shared_rows()
    return {
        { header = true, label = "Orders" },
        { id = "on", label = "Gunpoint Orders", value = on_off(settings.on) },
        { id = "always_obey", label = "Everyone Always Obeys", value = on_off(settings.always_obey) },
        { id = "obey", label = "Obey Chance", value = settings.obey .. "%" },
        { id = "hold", label = "Hold Time", value = settings.hold .. " seconds" },
        { header = true, label = "Voices" },
        { id = "voices", label = "People Talk", value = on_off(settings.voices) },
        { id = "my_voice", label = "You Talk", value = on_off(settings.my_voice) },
        { header = true, label = "Controls" },
        { id = "key", label = "Keyboard Button", value = settings.key },
        { id = "pad", label = "Controller Button", value = PAD_WORDS[index_of(PADS, settings.pad)] },
        { id = "hint", label = "Show The Hint", value = on_off(settings.hint) },
        { header = true, label = "Right Now" },
        { id = "release", label = "Let Everyone Go", value = count_people() .. " / " .. MOST_PEOPLE, once = true },
    }
end

local STEPS = { obey = { 0, 100, 5 }, hold = { 0, 60, 5 } }
local LISTS = { key = KEYS, pad = PADS }

-- Changes one setting. dir: 1 or -1; around: goes on at the other end instead of stopping there.
local function shared_change(id, dir, around)
    dir = dir == -1 and -1 or 1
    if id == "release" then
        let_everybody_go()
    elseif type(settings[id]) == "boolean" then
        set(id, not settings[id])
    elseif STEPS[id] ~= nil then
        local low, high, step = STEPS[id][1], STEPS[id][2], STEPS[id][3]
        local value = settings[id] + dir * step
        if around and value > high then
            value = low
        end
        set(id, math.clamp(value, low, high))
    elseif LISTS[id] ~= nil then
        local list = LISTS[id]
        set(id, list[(index_of(list, settings[id]) - 1 + dir) % #list + 1])
    end
end

local function shared_title()
    return "Gunpoint Orders", "Aim at people and tell them what to do", on_off(settings.on)
end

-- For Melee Moves: lets go of somebody without sending them away. Gives how they are, or nil.
local function hand_over(hex)
    for ped, r in pairs(people) do
        if (string.gsub(ped, ".", function(c) return string.format("%02X", string.byte(c)) end)) == hex then
            local posture = r.posture
            people[ped] = nil
            if r.quiet then
                call("AUDIO::STOP_PED_SPEAKING", "h,b->", ped, false)
            end
            call("PED::SET_PED_KEEP_TASK", "h,b->", ped, false)
            return posture
        end
    end
    return nil
end

for name, fn in pairs({ rows = shared_rows, change = shared_change, title = shared_title, hand_over = hand_over }) do
    local ok, problem = pcall(vise.exports.provide, "gunpoint_orders." .. name, fn)
    if not ok then
        log("settings are not shared with IVY: " .. tostring(problem))
    end
end

---------------------------------------------------------------------------
-- Every frame
---------------------------------------------------------------------------

local function look_after(r)
    if not exists(r.ped) or dead(r.ped) then
        forget(r)
        return
    end
    if clock >= r.next_check then
        r.next_check = clock + 0.2
        local health = call("ENTITY::GET_ENTITY_HEALTH", "h->i32", r.ped) or r.health
        -- Only really on the ground when seen twice in a row: a stumble does not count.
        r.fallen = call("PED::IS_PED_RAGDOLL", "h->b", r.ped) == true and (r.fallen or 0) + 1 or 0
        local why = nil
        if health <= r.health - REAL_HIT then
            why = "lost health, " .. r.health .. " to " .. health
        elseif r.fallen >= 2 then
            why = "knocked over"
        elseif in_vehicle(r.ped) then
            why = "in a vehicle"
        end
        if why ~= nil then
            note("let go in pose " .. r.pose .. ": " .. why
                .. (call("PED::IS_PED_SHOOTING", "h->b", me) == true and " (you are shooting)" or ""))
            release(r, "now")
            return
        end
        r.health = health
        local far = distance(me, r.ped)
        if far > LEAVE_RANGE then
            release(r, "now")
            return
        end
        if aiming and far <= ORDER_RANGE then
            r.aimed_at = clock
        end
        if not r.stay and not r.leaving and clock - r.aimed_at > settings.hold then
            release(r, "run")
        end
    end
    if r.leaving and clock > r.leave_by then
        release(r, "now")
        return
    end
    if r.weapon_check ~= nil and clock >= r.weapon_check then
        r.weapon_check = nil
        r.armed = armed(r.ped)
        note("weapon dropped: " .. tostring(not r.armed))
    end
    carry_out(r)
    if people[r.ped] ~= r then
        return
    end
    run_steps(r)
    if people[r.ped] ~= r then
        return
    end
    run_idle(r)
    learn_voice(r.ped, r.voice, r.sex == "f" and "her" or "his")
    check_line(r.ped, r.voice)
    speak_up(r)
end

let_everybody_go = function()
    for _, r in pairs(table.clone(people)) do
        release(r, "stop")
    end
    menu.open, target = false, nil
end

-- Who you play, by the number the game gives (the same ones as in VISE's protagonist_switcher).
local MY_NAMES = { [0x072B3FF4] = "jason", [0xD058819F] = "lucia" }
local my_model = nil
local next_shot = 0

local function game_tick()
    me = call("PLAYER::PLAYER_PED_ID", "->h")
    if me == nil or not vise.native.handle_valid(me) then
        me = nil
        return
    end
    my_model = call("PLAYER::_GET_PLAYER_CHARACTER_HASH", "i32->u32", 0)
    if not settings.on or dead(me) then
        if next(people) ~= nil or target ~= nil then
            let_everybody_go()
        end
        return
    end
    if settings.my_voice and aiming then
        if my_voice_ped ~= me then
            my_voice_ped, my_voice = me, new_voice(MY_KINDS)
        end
        learn_voice(me, my_voice, "your")
    end
    if my_voice ~= nil and my_voice_ped == me then
        check_line(me, my_voice)
        my_turn()
    end
    look_at_target()
    buttons()
    if target ~= nil and search == nil then
        if settings.my_voice and MY_NAMES[my_model] ~= nil then
            start_search(MY_NAMES[my_model], me, Data.WIDE_MINE)
            start_search(MY_NAMES[my_model] .. "2", me, Data.WIDE_ORDERS)
        end
        start_search(target_sex, target, Data.WIDE_THEIRS)
    end
    run_search()
    if next(people) ~= nil and clock >= next_shot and call("PED::IS_PED_SHOOTING", "h->b", me) == true then
        next_shot = clock + 1
        for _, r in pairs(people) do
            flinch(r)
        end
    end
    for _, r in pairs(table.clone(people)) do
        if people[r.ped] == r then
            look_after(r)
        end
    end
end

vise.on_tick(function(dt)
    clock += dt
    if vise.native.available() then
        local ok, problem = pcall(game_tick)
        if not ok and not reported.tick then
            reported.tick = true
            log("stopped by an error: " .. tostring(problem))
        end
    end
    local ok, problem = pcall(UI.tick, dt)
    if not ok and not reported.ui then
        reported.ui = true
        log("drawing failed: " .. tostring(problem))
    end
end)

vise.on_unload(function(reason)
    if reason ~= "shutdown" and vise.native.available() then
        pcall(let_everybody_go)
    end
end)

log("loaded: aim at somebody, then tap or hold " .. settings.key .. " (controller: D-pad)")
