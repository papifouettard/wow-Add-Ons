-- AutoReact: run automatic actions in reaction to what happens around you.
--
-- The addon is built around "rules". A rule reacts to combat log entries
-- (onCombatLog) and/or to regular game events (events table), and usually
-- answers with an emote through React().
--
-- Emotes are aimed at a player by NAME (DoEmote's second argument). This never
-- changes your target or your pet's target: addons are not allowed to change
-- the target anyway (TargetUnit / TargetLastTarget are protected functions).

local ADDON_NAME, ns = ...

local band = bit.band

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

-- Each rule adds its own defaults under rules[key] when it is registered.
local DEFAULTS = {
    enabled = true,
    debug = false,
    -- Minimum seconds between two emotes, all rules together. Off (0) by default:
    -- each rule has its own per-person "cooldown" option instead.
    -- (Renamed from emoteCooldown, so an old saved value is dropped at load.)
    globalCooldown = 0,
    rules = {},
}

local db
local playerGUID

local function CopyDefaults(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            CopyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
    return dst
end

-- Drop saved options that no longer exist (renamed or removed in a newer version).
local function PruneUnknown(defaults, saved)
    for k, v in pairs(saved) do
        if defaults[k] == nil then
            saved[k] = nil
        elseif type(v) == "table" and type(defaults[k]) == "table" then
            PruneUnknown(defaults[k], v)
        end
    end
end

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99AutoReact|r: " .. tostring(msg))
end

local function Debug(msg)
    if db and db.debug then
        Print("|cff999999" .. tostring(msg) .. "|r")
    end
end

-- Faction of each playable race, keyed by the English race token
-- returned by GetPlayerInfoByGUID. Neutral races (Pandaren) are absent.
local RACE_FACTION = {
    Human = "Alliance", Dwarf = "Alliance", NightElf = "Alliance", Gnome = "Alliance",
    Draenei = "Alliance", Worgen = "Alliance",
    Orc = "Horde", Scourge = "Horde", Tauren = "Horde", Troll = "Horde",
    BloodElf = "Horde", Goblin = "Horde",
}

local function IsPlayerFlags(flags)
    return flags and band(flags, COMBATLOG_OBJECT_TYPE_PLAYER) ~= 0
end

-- True when the combat log unit is a player of the opposite faction.
-- Uses the race when it is known, and falls back to the hostile flag.
local function IsEnemyPlayer(guid, flags)
    if not guid or not IsPlayerFlags(flags) then return false end

    local _, _, _, englishRace = GetPlayerInfoByGUID(guid)
    local theirs = englishRace and RACE_FACTION[englishRace]
    local mine = UnitFactionGroup("player")
    if theirs and mine then
        return theirs ~= mine
    end
    return band(flags, COMBATLOG_OBJECT_REACTION_HOSTILE) ~= 0
end

-- True when the combat log unit is another friendly player.
local function IsOtherFriendlyPlayer(guid, flags)
    return guid and guid ~= playerGUID and IsPlayerFlags(flags)
        and band(flags, COMBATLOG_OBJECT_REACTION_FRIENDLY) ~= 0
end

-- Unit token of a group member (or of a group member's pet) from its GUID.
local function FindGroupUnitByGUID(guid, includePets)
    local prefix, count
    if IsInRaid() then
        prefix, count = "raid", 40
    elseif IsInGroup() then
        prefix, count = "party", 4
    else
        return nil
    end
    for i = 1, count do
        local unit = prefix .. i
        if UnitGUID(unit) == guid then return unit end
        if includePets then
            local pet = prefix .. "pet" .. i
            if UnitGUID(pet) == guid then return pet end
        end
    end
    if includePets and UnitGUID("pet") == guid then return "pet" end
    return nil
end

-- Call fn(unit) for every member of your party or raid (yourself excluded).
local function ForEachGroupUnit(fn)
    if IsInRaid() then
        for i = 1, 40 do
            local unit = "raid" .. i
            if UnitExists(unit) and not UnitIsUnit(unit, "player") then fn(unit) end
        end
    elseif IsInGroup() then
        for i = 1, 4 do
            local unit = "party" .. i
            if UnitExists(unit) then fn(unit) end
        end
    end
end

-- Localized name of a spell, with the API of old and recent clients.
local function GetSpellNameById(spellId)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(spellId) end
    if GetSpellInfo then return (GetSpellInfo(spellId)) end
end

-- Rogue's Blind. The combat log of some Classic clients reports spell id 0,
-- so the localized spell name is checked too.
local BLIND_SPELL_ID = 2094
local function IsBlind(spellId, spellName)
    if spellId == BLIND_SPELL_ID then return true end
    return spellName ~= nil and spellName == GetSpellNameById(BLIND_SPELL_ID)
end

-- Turn a Blizzard format string ("%s won: %s", "%1$s ... %3$s") into a Lua
-- pattern. Also returns, for each capture, the format argument it holds.
local MAGIC_CHARS = "[%^%$%(%)%%%.%[%]%*%+%-%?]"
local function FormatToPattern(fmt)
    local parts, captures, nextArg, i = {}, {}, 1, 1
    while i <= #fmt do
        local index, kind, stop = fmt:match("^%%(%d*)%$?([sd])()", i)
        if kind then
            local arg = tonumber(index) or nextArg
            nextArg = arg + 1
            captures[#captures + 1] = arg
            parts[#parts + 1] = (kind == "d") and "(%d+)" or "(.+)"
            i = stop
        else
            local c = fmt:sub(i, i)
            if c:find(MAGIC_CHARS) then c = "%" .. c end
            parts[#parts + 1] = c
            i = i + 1
        end
    end
    return "^" .. table.concat(parts) .. "$", captures
end

---------------------------------------------------------------------------
-- Emotes and cooldowns
---------------------------------------------------------------------------

-- DoEmote is replaced by C_ChatInfo.PerformEmote in recent clients.
local PerformEmote = DoEmote or (C_ChatInfo and C_ChatInfo.PerformEmote)

local lastEmoteAt = -math.huge
local queued = 0
local MAX_QUEUED = 3

-- Play an emote right away, ignoring the global cooldown.
-- "none" makes an untargeted emote instead of using the current target.
local function EmoteNow(token, targetName)
    lastEmoteAt = GetTime()
    PerformEmote(token, targetName or "none")
    Debug(("/%s %s"):format(token:lower(), targetName or ""))
end

-- Play an emote aimed at targetName (untargeted when nil).
-- When the global cooldown (if any) is running, the emote is dropped, or
-- delayed when canWait is true. Returns true if played or delayed.
local function Emote(token, targetName, canWait)
    local wait = db.globalCooldown - (GetTime() - lastEmoteAt)
    if wait > 0 then
        if not canWait or queued >= MAX_QUEUED then
            Debug(("/%s dropped (global cooldown)"):format(token:lower()))
            return false
        end
        queued = queued + 1
        C_Timer.After(wait, function()
            queued = queued - 1
            Emote(token, targetName, true)
        end)
        return true
    end
    EmoteNow(token, targetName)
    return true
end

-- Per-person cooldowns, grouped by name so that several rules can share one.
local cooldowns = {}

local function IsReady(group, key, seconds)
    local last = cooldowns[group] and cooldowns[group][key]
    return not last or GetTime() - last >= seconds
end

local function MarkUsed(group, key)
    cooldowns[group] = cooldowns[group] or {}
    cooldowns[group][key] = GetTime()
end

local function PruneCooldowns()
    local now = GetTime()
    for _, entries in pairs(cooldowns) do
        for key, t in pairs(entries) do
            if now - t > 600 then entries[key] = nil end
        end
    end
end

-- React to a person with the rule's emote, if the rule's per-person
-- cooldown allows it. personKey is usually the GUID.
local function React(rule, cfg, personKey, personName, canWait)
    if not personKey then return false end
    local group = rule.cooldownGroup or rule.key
    if not IsReady(group, personKey, cfg.cooldown) then return false end
    local target = cfg.target and personName or nil
    if Emote(cfg.emote, target, canWait) then
        MarkUsed(group, personKey)
        return true
    end
    return false
end

---------------------------------------------------------------------------
-- Rule engine
---------------------------------------------------------------------------

local rules = {}

-- rule = {
--   key = "unique_key",           -- settings live in db.rules[key]
--   description = "what it does",
--   defaults = { enabled = true, emote = "...", cooldown = 30, target = true, ... },
--   cooldownGroup = "name",       -- optional, shares per-person cooldowns with other rules
--   onCombatLog = function(rule, cfg, ...) end,          -- receives CombatLogGetCurrentEventInfo()
--   events = { EVENT_NAME = function(rule, cfg, ...) end },
-- }
local function RegisterRule(rule)
    rules[#rules + 1] = rule
    DEFAULTS.rules[rule.key] = rule.defaults
end
ns.RegisterRule = RegisterRule

---------------------------------------------------------------------------
-- Rule: /spit at enemy players who attack you
---------------------------------------------------------------------------

do
    local ATTACK_EVENTS = {
        SWING_DAMAGE = true, SWING_MISSED = true,
        RANGE_DAMAGE = true, RANGE_MISSED = true,
        SPELL_DAMAGE = true, SPELL_MISSED = true,
        SPELL_PERIODIC_DAMAGE = true, SPELL_PERIODIC_MISSED = true,
        SPELL_AURA_APPLIED = true, -- only debuffs, see below
    }

    RegisterRule({
        key = "spit",
        description = "Emote at players of the opposite faction who attack you",
        defaults = { enabled = true, emote = "SPIT", cooldown = 30, target = true },

        onCombatLog = function(rule, cfg, _, subevent, _, srcGUID, srcName, srcFlags, _, dstGUID, _, _, _,
                               spellId, spellName, _, auraType)
            if dstGUID ~= playerGUID or not ATTACK_EVENTS[subevent] then return end
            -- Blind has its own rule ("blind"), which takes precedence.
            if subevent == "SPELL_AURA_APPLIED"
                and (auraType ~= "DEBUFF" or IsBlind(spellId, spellName)) then return end
            if srcGUID == playerGUID or not IsEnemyPlayer(srcGUID, srcFlags) then return end
            React(rule, cfg, srcGUID, srcName)
        end,
    })
end

---------------------------------------------------------------------------
-- Rules: /wave at players who heal you, /thank players who buff you.
-- They share their per-person cooldown, so a heal-over-time (a buff that
-- heals) does not trigger both.
---------------------------------------------------------------------------

do
    local HEAL_EVENTS = { SPELL_HEAL = true, SPELL_PERIODIC_HEAL = true }

    RegisterRule({
        key = "heal",
        description = "Emote at other players who heal you",
        defaults = { enabled = true, emote = "WAVE", cooldown = 120, target = true },
        cooldownGroup = "gratitude",

        onCombatLog = function(rule, cfg, _, subevent, _, srcGUID, srcName, srcFlags, _, dstGUID)
            if dstGUID ~= playerGUID or not HEAL_EVENTS[subevent] then return end
            if not IsOtherFriendlyPlayer(srcGUID, srcFlags) then return end
            React(rule, cfg, srcGUID, srcName)
        end,
    })

    RegisterRule({
        key = "buff",
        description = "Emote at other players who buff you",
        defaults = { enabled = true, emote = "THANK", cooldown = 120, target = true },
        cooldownGroup = "gratitude",

        onCombatLog = function(rule, cfg, _, subevent, _, srcGUID, srcName, srcFlags, _, dstGUID, _, _, _, ...)
            if dstGUID ~= playerGUID or subevent ~= "SPELL_AURA_APPLIED" then return end
            if select(4, ...) ~= "BUFF" then return end
            if not IsOtherFriendlyPlayer(srcGUID, srcFlags) then return end
            React(rule, cfg, srcGUID, srcName)
        end,
    })
end

---------------------------------------------------------------------------
-- Rule: /cheer when you (or your pet) kill a player of the opposite faction
---------------------------------------------------------------------------

RegisterRule({
    key = "kill",
    description = "Emote when you or your pet kill a player of the opposite faction",
    defaults = { enabled = true, emote = "CHEER", cooldown = 0, target = true },

    onCombatLog = function(rule, cfg, _, subevent, _, _, _, srcFlags, _, dstGUID, dstName, dstFlags)
        if subevent ~= "PARTY_KILL" then return end
        if not srcFlags or band(srcFlags, COMBATLOG_OBJECT_AFFILIATION_MINE) == 0 then return end
        if not IsEnemyPlayer(dstGUID, dstFlags) then return end
        React(rule, cfg, dstGUID, dstName, true)
    end,
})

---------------------------------------------------------------------------
-- Rule: /idiot at players of your faction, not in your group, who target you.
-- Only players the client gives a unit token for can be checked: your
-- target, your mouseover and visible nameplates (turn on friendly player
-- nameplates to catch more of them).
---------------------------------------------------------------------------

do
    local function CheckTargeter(rule, cfg, unit)
        if not unit or not UnitExists(unit) or not UnitIsPlayer(unit) then return end
        if UnitIsUnit(unit, "player") or not UnitIsUnit(unit .. "target", "player") then return end
        if UnitInParty(unit) or UnitInRaid(unit) then return end
        local mine = UnitFactionGroup("player")
        if not mine or UnitFactionGroup(unit) ~= mine then return end
        React(rule, cfg, UnitGUID(unit), GetUnitName(unit, true))
    end

    RegisterRule({
        key = "targeted",
        description = "Emote at players of your faction, not in your group, who target you",
        defaults = { enabled = true, emote = "IDIOT", cooldown = 60, target = true },

        events = {
            UNIT_TARGET = CheckTargeter,
            NAME_PLATE_UNIT_ADDED = CheckTargeter,
            UPDATE_MOUSEOVER_UNIT = function(rule, cfg) CheckTargeter(rule, cfg, "mouseover") end,
            PLAYER_TARGET_CHANGED = function(rule, cfg) CheckTargeter(rule, cfg, "target") end,
        },
    })
end

---------------------------------------------------------------------------
-- Rule: laugh when someone near you does /idiot.
-- Text emotes are only received within /say range. The emote is recognised
-- by a piece of its text ("match" option); with debug on, every text emote
-- received is printed so the text can be checked in your client language.
---------------------------------------------------------------------------

RegisterRule({
    key = "laugh",
    description = "Emote when someone near you does /idiot",
    defaults = { enabled = true, emote = "LAUGH", cooldown = 30, target = true, match = "idiot" },

    events = {
        CHAT_MSG_TEXT_EMOTE = function(rule, cfg, text, sender, _, _, _, _, _, _, _, _, _, guid)
            if not text or not sender or sender == "" then return end
            if guid == playerGUID or (not guid and sender == UnitName("player")) then return end
            Debug(("text emote from %s: %s"):format(sender, text))
            if cfg.match == "" or not text:lower():find(cfg.match:lower(), 1, true) then return end
            React(rule, cfg, guid or sender, sender)
        end,
    },
})

---------------------------------------------------------------------------
-- Rule: /cry at a group member who dies
---------------------------------------------------------------------------

RegisterRule({
    key = "death",
    description = "Emote at a group member who dies",
    defaults = { enabled = true, emote = "CRY", cooldown = 10, target = true, includePets = false },

    onCombatLog = function(rule, cfg, _, subevent, _, _, _, _, _, dstGUID, dstName)
        if subevent ~= "UNIT_DIED" or dstGUID == playerGUID then return end
        local unit = FindGroupUnitByGUID(dstGUID, cfg.includePets)
        if not unit then return end

        if not UnitIsPlayer(unit) then
            React(rule, cfg, dstGUID, dstName, true)
            return
        end

        -- Wait a moment so that a hunter's Feign Death is not taken for a death.
        C_Timer.After(0.3, function()
            if UnitGUID(unit) ~= dstGUID or not UnitIsDeadOrGhost(unit) then return end
            if UnitIsFeignDeath and UnitIsFeignDeath(unit) then return end
            React(rule, cfg, dstGUID, GetUnitName(unit, true) or dstName, true)
        end)
    end,
})

---------------------------------------------------------------------------
-- Rule: congratulate a player near you who levels up.
-- Levels are known only for players with a unit token (group members,
-- target, mouseover, nameplates). A level is remembered when the player is
-- first seen, so a player who simply appears does not count as a level up.
---------------------------------------------------------------------------

do
    local knownLevel = {}

    local function Remember(unit)
        if not unit or not UnitIsPlayer(unit) then return end
        local guid, level = UnitGUID(unit), UnitLevel(unit)
        if guid and level and level > 0 then knownLevel[guid] = level end
    end

    RegisterRule({
        key = "levelup",
        description = "Emote at a player near you who levels up",
        defaults = { enabled = true, emote = "CONGRATULATE", cooldown = 0, target = true },

        events = {
            NAME_PLATE_UNIT_ADDED = function(_, _, unit) Remember(unit) end,
            PLAYER_TARGET_CHANGED = function() Remember("target") end,
            UPDATE_MOUSEOVER_UNIT = function() Remember("mouseover") end,
            GROUP_ROSTER_UPDATE = function() ForEachGroupUnit(Remember) end,
            PLAYER_ENTERING_WORLD = function() ForEachGroupUnit(Remember) end,

            UNIT_LEVEL = function(rule, cfg, unit)
                if not unit or not UnitIsPlayer(unit) or UnitIsUnit(unit, "player") then return end
                local guid, level = UnitGUID(unit), UnitLevel(unit)
                if not guid or not level or level <= 0 then return end
                local before = knownLevel[guid]
                knownLevel[guid] = level
                if not before or level <= before or not UnitIsVisible(unit) then return end
                React(rule, cfg, guid, GetUnitName(unit, true), true)
            end,
        },
    })
end

---------------------------------------------------------------------------
-- Rule: cheer at a friendly player who lands a killing blow near you
---------------------------------------------------------------------------

RegisterRule({
    key = "allykill",
    description = "Emote at a friendly player who lands a killing blow near you",
    defaults = { enabled = true, emote = "CHEER", cooldown = 60, target = true },

    onCombatLog = function(rule, cfg, _, subevent, _, srcGUID, srcName, srcFlags)
        if subevent ~= "PARTY_KILL" or not IsOtherFriendlyPlayer(srcGUID, srcFlags) then return end
        React(rule, cfg, srcGUID, srcName, true)
    end,
})

---------------------------------------------------------------------------
-- Rule: call for help when your health drops below a threshold.
-- Priority rule: it ignores every cooldown and repeats the emote. It fires
-- again only after your health went back above the threshold.
---------------------------------------------------------------------------

do
    local armed = true

    RegisterRule({
        key = "lowhealth",
        description = "Call for help when your health drops below the threshold (no anti-spam)",
        defaults = { enabled = true, emote = "HELPME", threshold = 20, repeats = 2 },

        events = {
            UNIT_HEALTH = function(_, cfg, unit)
                if unit ~= "player" then return end
                local max = UnitHealthMax("player")
                if not max or max <= 0 then return end
                if UnitIsDeadOrGhost("player") then armed = false; return end

                if UnitHealth("player") * 100 / max >= cfg.threshold then
                    armed = true
                    return
                end
                if not armed then return end
                armed = false
                -- Space the repeats a little: the server throttles emotes.
                for i = 1, math.max(1, cfg.repeats) do
                    C_Timer.After((i - 1) * 0.5, function() EmoteNow(cfg.emote) end)
                end
            end,
        },
    })
end

---------------------------------------------------------------------------
-- Rule: emote when you (or your pet) interrupt an enemy's spell.
-- The emote is aimed at the enemy only when it is a player: emotes are
-- aimed by name, which is not reliable for creatures.
---------------------------------------------------------------------------

RegisterRule({
    key = "interrupt",
    description = "Emote when you or your pet interrupt an enemy's spell",
    defaults = { enabled = true, emote = "CHICKEN", cooldown = 0, target = true },

    onCombatLog = function(rule, cfg, _, subevent, _, _, _, srcFlags, _, dstGUID, dstName, dstFlags)
        if subevent ~= "SPELL_INTERRUPT" then return end
        if not srcFlags or band(srcFlags, COMBATLOG_OBJECT_AFFILIATION_MINE) == 0 then return end
        if not dstFlags or band(dstFlags, COMBATLOG_OBJECT_REACTION_FRIENDLY) ~= 0 then return end
        React(rule, cfg, dstGUID, IsPlayerFlags(dstFlags) and dstName or nil, true)
    end,
})

---------------------------------------------------------------------------
-- Rule: yawn at a rogue who blinds you
---------------------------------------------------------------------------

RegisterRule({
    key = "blind",
    description = "Emote at a rogue who blinds you",
    defaults = { enabled = true, emote = "YAWN", cooldown = 0, target = true },

    onCombatLog = function(rule, cfg, _, subevent, _, srcGUID, srcName, srcFlags, _, dstGUID, _, _, _,
                           spellId, spellName)
        if subevent ~= "SPELL_AURA_APPLIED" or dstGUID ~= playerGUID then return end
        if not IsBlind(spellId, spellName) then return end
        React(rule, cfg, srcGUID or "unknown", IsPlayerFlags(srcFlags) and srcName or nil, true)
    end,
})

---------------------------------------------------------------------------
-- Rule: drool at someone who wins a loot roll, in a dungeon or a raid.
-- The winner is read from the loot message, using the game's own localized
-- format strings, so it works in any client language.
---------------------------------------------------------------------------

do
    local LOOT_WON_FORMATS = {
        "LOOT_ROLL_WON",
        "LOOT_ROLL_WON_NO_SPAM_NEED", "LOOT_ROLL_WON_NO_SPAM_GREED",
        "LOOT_ROLL_WON_NO_SPAM_DE", "LOOT_ROLL_WON_NO_SPAM_TRANSMOG",
    }
    local patterns

    local function WinnerFromMessage(text)
        if not patterns then
            patterns = {}
            for _, key in ipairs(LOOT_WON_FORMATS) do
                local fmt = _G[key]
                if type(fmt) == "string" then
                    local pattern, captures = FormatToPattern(fmt)
                    patterns[#patterns + 1] = { pattern = pattern, captures = captures }
                end
            end
        end
        for _, entry in ipairs(patterns) do
            local values = { text:match(entry.pattern) }
            if values[1] then
                for i, arg in ipairs(entry.captures) do
                    if arg == 1 then return values[i] end -- the winner is the first argument
                end
            end
        end
    end

    RegisterRule({
        key = "loot",
        description = "Emote at someone who wins a loot roll in a dungeon or raid",
        defaults = { enabled = true, emote = "DROOL", cooldown = 0, target = true },

        events = {
            CHAT_MSG_LOOT = function(rule, cfg, text)
                local _, instanceType = IsInInstance()
                if instanceType ~= "party" and instanceType ~= "raid" then return end
                local winner = text and WinnerFromMessage(text)
                if not winner then return end
                -- The name may come as a player link: |Hplayer:...|h[Name]|h
                winner = winner:match("|h%[?([^%]|]+)%]?|h") or winner
                if winner == UnitName("player") then return end
                React(rule, cfg, winner, winner, true)
            end,
        },
    })
end

---------------------------------------------------------------------------
-- Event dispatch
---------------------------------------------------------------------------

local frame = CreateFrame("Frame")

local function OnCombatLog()
    for i = 1, #rules do
        local rule = rules[i]
        if rule.onCombatLog then
            local cfg = db.rules[rule.key]
            if cfg.enabled then
                rule.onCombatLog(rule, cfg, CombatLogGetCurrentEventInfo())
            end
        end
    end
end

local function OnRuleEvent(event, ...)
    for i = 1, #rules do
        local rule = rules[i]
        local handler = rule.events and rule.events[event]
        if handler then
            local cfg = db.rules[rule.key]
            if cfg.enabled then
                handler(rule, cfg, ...)
            end
        end
    end
end

frame:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        if ... == ADDON_NAME then
            AutoReactDB = CopyDefaults(DEFAULTS, AutoReactDB or {})
            PruneUnknown(DEFAULTS, AutoReactDB)
            db = AutoReactDB
            frame:UnregisterEvent("ADDON_LOADED")
        end
        return
    elseif event == "PLAYER_LOGIN" then
        playerGUID = UnitGUID("player")
        Print(("loaded (%s). Type /autoreact for help."):format(db.enabled and "on" or "off"))
        return
    elseif event == "PLAYER_REGEN_ENABLED" then
        PruneCooldowns()
    end

    if not db or not db.enabled or not playerGUID then return end
    if event == "COMBAT_LOG_EVENT_UNFILTERED" then
        OnCombatLog()
    else
        OnRuleEvent(event, ...)
    end
end)

frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
frame:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
for _, rule in ipairs(rules) do
    if rule.events then
        for event in pairs(rule.events) do
            frame:RegisterEvent(event)
        end
    end
end

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------

local function OnOff(value)
    return value and "|cff00ff00on|r" or "|cffff0000off|r"
end

local function FormatValue(value)
    if type(value) == "boolean" then return OnOff(value) end
    return tostring(value)
end

local function FindRule(key)
    key = key and key:lower()
    for _, rule in ipairs(rules) do
        if rule.key == key then return rule end
    end
end

-- Option names are matched without case, as chat input often is lowercase.
local function FindOption(cfg, name)
    name = name:lower()
    for k in pairs(cfg) do
        if k:lower() == name then return k end
    end
end

local function PrintStatus()
    Print(("addon %s, debug %s, global cooldown %s"):format(OnOff(db.enabled), OnOff(db.debug),
        db.globalCooldown > 0 and (db.globalCooldown .. "s") or OnOff(false)))
    for _, rule in ipairs(rules) do
        local cfg = db.rules[rule.key]
        local options = {}
        for k, v in pairs(cfg) do
            if k ~= "enabled" then options[#options + 1] = k .. "=" .. FormatValue(v) end
        end
        table.sort(options)
        Print(("  [%s] %s - %s"):format(rule.key, OnOff(cfg.enabled), rule.description))
        Print("      " .. table.concat(options, ", "))
    end
end

local function PrintHelp()
    local keys = {}
    for _, rule in ipairs(rules) do keys[#keys + 1] = rule.key end
    Print("commands:")
    Print("  /autoreact on | off             - enable or disable the addon")
    Print("  /autoreact status               - show every rule and its options")
    Print("  /autoreact rule <rule> on|off   - enable or disable one rule")
    Print("  /autoreact set <rule> <option> <value> - change an option, e.g.")
    Print("      /autoreact set spit emote RUDE")
    Print("      /autoreact set spit cooldown 60")
    Print("      /autoreact set death includePets on")
    Print("  /autoreact gcd <seconds>        - minimum delay between two emotes, all rules (0 = off)")
    Print("  /autoreact test <rule>          - play the rule's emote once")
    Print("  /autoreact debug                - toggle debug messages")
    Print("rules: " .. table.concat(keys, ", "))
end

local function SetOption(key, optionName, raw)
    local rule = FindRule(key)
    if not rule then Print("unknown rule: " .. tostring(key)); return end
    local cfg = db.rules[rule.key]
    local option = FindOption(cfg, optionName)
    if not option then Print("unknown option: " .. optionName); return end

    local current, value = cfg[option], nil
    if type(current) == "boolean" then
        raw = raw:lower()
        if raw == "on" or raw == "true" then value = true
        elseif raw == "off" or raw == "false" then value = false end
    elseif type(current) == "number" then
        value = tonumber(raw) and math.max(0, tonumber(raw))
    elseif option == "emote" then
        value = raw:upper()
    else
        value = raw
    end
    if value == nil then Print("invalid value: " .. raw); return end

    cfg[option] = value
    Print(("%s.%s = %s"):format(rule.key, option, FormatValue(value)))
end

SLASH_AUTOREACT1 = "/autoreact"
SLASH_AUTOREACT2 = "/areact"
SlashCmdList.AUTOREACT = function(msg)
    local cmd, rest = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
    cmd = cmd:lower()

    if cmd == "on" or cmd == "off" then
        db.enabled = (cmd == "on")
        Print("addon " .. OnOff(db.enabled))
    elseif cmd == "status" then
        PrintStatus()
    elseif cmd == "rule" then
        local key, state = rest:lower():match("^(%S+)%s+(%S+)$")
        local rule = FindRule(key)
        if rule and (state == "on" or state == "off") then
            db.rules[rule.key].enabled = (state == "on")
            Print(("rule %s %s"):format(rule.key, OnOff(state == "on")))
        else
            PrintHelp()
        end
    elseif cmd == "set" then
        local key, option, value = rest:match("^(%S+)%s+(%S+)%s+(.+)$")
        if key then SetOption(key, option, value) else PrintHelp() end
    elseif cmd == "gcd" and tonumber(rest) then
        db.globalCooldown = math.max(0, tonumber(rest))
        Print(("global cooldown set to %ss"):format(db.globalCooldown))
    elseif cmd == "test" then
        local rule = FindRule(rest ~= "" and rest or "spit")
        if rule then
            PerformEmote(db.rules[rule.key].emote, "none")
        else
            PrintHelp()
        end
    elseif cmd == "debug" then
        db.debug = not db.debug
        Print("debug " .. OnOff(db.debug))
    else
        PrintHelp()
    end
end
