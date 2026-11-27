-- Timbermaw Tracker: Timbermaw Hold reputation, kills left and pending turn-ins.
-- Values are those reported for WoW Forever (November 2026).

local ADDON_NAME, ns = ...
local DEV_MODE = ns.devMode == true -- set by Dev.lua, present only on a development machine

local FACTION_ID = 576
local REP_PER_KILL = 5          -- normal Deadwood / Winterfall furbolg
local REP_PER_TURNIN = 50
local ITEMS_PER_TURNIN = 5
local ITEMS = {
    { id = 21377, label = "Feathers" }, -- Deadwood Headdress Feather
    { id = 21383, label = "Beads" },    -- Winterfall Spirit Beads
}

-- Normal Deadwood (Felwood) and Winterfall (Winterspring) furbolgs counted in the kill total,
-- by NPC ID (warcraft.wiki.gg, November 2026). Named and rare furbolgs are not counted.
local FURBOLGS = {
    [7153] = true, [7154] = true, [7155] = true, [7156] = true, [7157] = true, [7158] = true, -- Deadwood
    [7438] = true, [7439] = true, [7440] = true, [7441] = true, [7442] = true,               -- Winterfall
    [10916] = true, [14372] = true,                                                          -- Winterfall
}

-- Lower bound of each standing, in absolute reputation (1 = Hated ... 8 = Exalted).
local THRESHOLDS = { -42000, -6000, -3000, 0, 3000, 9000, 21000, 42000 }
local EXALTED_MAX = 43000
local CAPS = { honored = 6, revered = 7 }
local STANDING_KEYS = { neutral = 4, friendly = 5, honored = 6, revered = 7, exalted = 8 }
local STANDING_FALLBACK = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }

-- Window style per standing: anything below Friendly uses the Neutral one.
local TOOLTIP_BORDER = "Interface\\Tooltips\\UI-Tooltip-Border"
local DIALOG_BORDER = "Interface\\DialogFrame\\UI-DialogBox-Border"
local STYLES = {
    [4] = { edge = TOOLTIP_BORDER, size = 16, inset = 4, pad = 10, border = { 0.6, 0.6, 0.6 }, bg = { 0, 0, 0 }, title = "ffd100" },
    -- accent: tint of the ornaments (bottom sprig from Friendly, laurels from Honored).
    [5] = { edge = TOOLTIP_BORDER, size = 16, inset = 4, pad = 10, border = { 0.25, 0.85, 0.25 }, bg = { 0, 0.04, 0 }, title = "40ff40",
            accent = { 0.25, 0.85, 0.25 } },
    [6] = { edge = DIALOG_BORDER, size = 24, inset = 6, pad = 14, border = { 0.55, 0.75, 1 }, bg = { 0.02, 0.05, 0.12 }, title = "4da6ff",
            accent = { 0.45, 0.85, 0.4 }, laurel = true },
    [7] = { edge = DIALOG_BORDER, size = 24, inset = 6, pad = 14, border = { 1, 0.82, 0.2 }, bg = { 0.08, 0.03, 0.12 }, title = "c080ff", icons = 1,
            accent = { 0.85, 0.88, 0.95 }, laurel = true, dragon = "Rare" },
    [8] = { edge = DIALOG_BORDER, size = 32, inset = 8, pad = 16, border = { 1, 0.75, 0.1 }, bg = { 0.12, 0.07, 0 }, title = "ff8000", icons = 2, glow = true,
            accent = { 1, 0.8, 0.25 }, laurel = true, dragon = "Elite" },
}

-- Ornaments drawn by tools/make-laurel.ps1: the left laurel branch (mirrored for the right
-- side) and the small sprig on the bottom edge.
local LAUREL_TEXTURE = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Laurel"
local SPRIG_TEXTURE = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Sprig"
-- Dragon taken from the game's own target frame (silver = rare, gold = elite). The crop keeps the
-- portrait ring and the dragon around it; the values are estimates of the 256x128 texture layout.
local DRAGON_TEXTURE = "Interface\\TargetingFrame\\UI-TargetingFrame-"
local DRAGON_CROP = { 146 / 256, 1, 0, 100 / 128 }
local DRAGON_SIZE = { 110, 100 }
local PORTRAIT = { x = 4, y = -12, size = 64 }

local DEFAULTS = { cap = "revered", diplo = 0, shown = true }

local GetCount = (C_Item and C_Item.GetItemCount) or GetItemCount
local GetIcon = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
local GetCVarBool = (C_CVar and C_CVar.GetCVarBool) or GetCVarBool
local db, charDb -- account-wide settings, per-character kill total
local countedDeaths = {} -- GUIDs already counted this session: a death is seen by several units
local lastRep, previewStanding, currentStyle

local function Format(n)
    return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n)
end

local function StandingName(id)
    return _G["FACTION_STANDING_LABEL" .. id] or STANDING_FALLBACK[id]
end

local function StandingOf(rep)
    for id = #THRESHOLDS, 1, -1 do
        if rep >= THRESHOLDS[id] then
            return id
        end
    end
    return 1
end

-- Standing, reputation earned in it and size of it: 6, 5400, 12000.
local function Progress(rep)
    local id = StandingOf(rep)
    local floor = THRESHOLDS[id]
    return id, rep - floor, (THRESHOLDS[id + 1] or EXALTED_MAX) - floor
end

-- "Honored 5,400 / 12,000"
local function DescribeRep(rep)
    local id, earned, size = Progress(rep)
    return string.format("%s %s / %s", StandingName(id), Format(earned), Format(size))
end

local function GetCurrentRep()
    if C_Reputation and C_Reputation.GetFactionDataByID then
        local data = C_Reputation.GetFactionDataByID(FACTION_ID)
        if data and data.name then
            return data.currentStanding
        end
    end
    if GetFactionInfoByID then
        local name, _, _, _, _, barValue = GetFactionInfoByID(FACTION_ID)
        if name then
            return barValue
        end
    end
    return nil
end

local function IconTag(itemId)
    return "|T" .. (GetIcon(itemId) or "Interface\\Icons\\INV_Misc_QuestionMark") .. ":14:14|t"
end

local function Title(style)
    local title = "|cff" .. style.title .. "Timbermaw Hold|r"
    if style.icons == 1 then
        return IconTag(ITEMS[1].id) .. " " .. title
    elseif style.icons == 2 then
        return IconTag(ITEMS[1].id) .. " " .. title .. " " .. IconTag(ITEMS[2].id)
    end
    return title
end

-- Returns the window text in three parts: above the kills line, the kills line, below it.
local function BuildText(rep, style)
    local mult = 1 + 0.02 * db.diplo
    local top = { Title(style), "Standing: " .. DescribeRep(rep) }
    local bottom = {}

    local turnIns, counts = 0, {}
    for _, item in ipairs(ITEMS) do
        local n = GetCount(item.id, true) or 0
        turnIns = turnIns + math.floor(n / ITEMS_PER_TURNIN)
        counts[#counts + 1] = item.label .. ": " .. n
    end
    local itemRep = math.floor(turnIns * REP_PER_TURNIN * mult)
    top[#top + 1] = table.concat(counts, "   ")
    top[#top + 1] = "Furbolgs killed: " .. Format(charDb.kills)
    if not GetCVarBool("nameplateShowEnemies") then
        top[#top + 1] = "|cff999999Show enemy nameplates (Ctrl+V) to count kills.|r"
    end

    if rep >= THRESHOLDS[8] then
        top[#top + 1] = "|cff00ff00Exalted reached!|r"
        return table.concat(top, "\n"), "", ""
    end

    if turnIns > 0 then
        top[#top + 1] = string.format("Turn-ins ready: %d (+%s) -> %s",
            turnIns, Format(itemRep), DescribeRep(math.min(rep + itemRep, EXALTED_MAX - 1)))
    else
        top[#top + 1] = "Turn-ins ready: none"
    end

    local kills
    local capId = CAPS[db.cap]
    local capRep = THRESHOLDS[capId]
    if rep < capRep then
        kills = string.format("Kills until %s: %s", StandingName(capId),
            Format(math.ceil((capRep - rep) / (REP_PER_KILL * mult))))
        bottom[#bottom + 1] = "|cff999999Keep your items: kills stop giving rep there, items don't.|r"
    else
        kills = "Kills no longer give rep: items only."
    end

    local missingRep = THRESHOLDS[8] - (math.max(rep, capRep) + itemRep)
    if missingRep > 0 then
        local itemsMissing = math.ceil(missingRep / (REP_PER_TURNIN * mult)) * ITEMS_PER_TURNIN
        bottom[#bottom + 1] = "Items still needed for Exalted: " .. Format(itemsMissing)
    else
        bottom[#bottom + 1] = "|cff00ff00Enough items for Exalted.|r"
    end

    return table.concat(top, "\n"), kills, table.concat(bottom, "\n")
end

-- Window --------------------------------------------------------------------

local frame = CreateFrame("Frame", "TimbermawTrackerFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate")
frame:SetWidth(300)
frame:SetClampedToScreen(true)
frame:SetMovable(true)
frame:EnableMouse(true)
frame:RegisterForDrag("LeftButton")
frame:SetScript("OnDragStart", frame.StartMoving)
frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relativePoint, x, y = self:GetPoint()
    db.point = { point, relativePoint, x, y }
end)

local function NewText()
    local fs = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetWidth(270)
    fs:SetJustifyH("LEFT")
    return fs
end
local topText, killsText, bottomText = NewText(), NewText(), NewText()
killsText:SetPoint("TOPLEFT", topText, "BOTTOMLEFT", 0, -2)
bottomText:SetPoint("TOPLEFT", killsText, "BOTTOMLEFT", 0, -2)

-- An additive layer over the background, used by the gain flash and the Exalted glow.
local function NewLight()
    local tex = frame:CreateTexture(nil, "ARTWORK")
    tex:SetTexture("Interface\\Buttons\\WHITE8X8")
    tex:SetBlendMode("ADD")
    tex:SetAlpha(0)
    return tex, tex:CreateAnimationGroup()
end

local function AddFade(group, from, to, duration, order)
    local anim = group:CreateAnimation("Alpha")
    anim:SetFromAlpha(from)
    anim:SetToAlpha(to)
    anim:SetDuration(duration)
    anim:SetOrder(order)
end

-- Soft golden shimmer on any Timbermaw gain.
local flash, flashAnim = NewLight()
flash:SetVertexColor(1, 0.85, 0.4)
AddFade(flashAnim, 0, 0.3, 0.15, 1)
AddFade(flashAnim, 0.3, 0, 0.6, 2)

-- Slow breathing glow at Exalted.
local glow, glowAnim = NewLight()
AddFade(glowAnim, 0.03, 0.12, 1.5, 1)
AddFade(glowAnim, 0.12, 0.03, 1.5, 2)
glowAnim:SetLooping("REPEAT")

-- The kills line blinks green twice when it goes down.
local killsAnim = killsText:CreateAnimationGroup()
AddFade(killsAnim, 1, 0.3, 0.12, 1)
AddFade(killsAnim, 0.3, 1, 0.12, 2)
AddFade(killsAnim, 1, 0.3, 0.12, 3)
AddFade(killsAnim, 0.3, 1, 0.12, 4)
killsAnim:SetScript("OnFinished", function() killsText:SetTextColor(1, 1, 1) end)

-- Decorations drawn above the border: standing dial, sprig from Friendly, laurels from Honored,
-- dragon badge from Revered.
local decor = CreateFrame("Frame", nil, frame)
decor:SetAllPoints()
decor:SetFrameLevel(frame:GetFrameLevel() + 3)

-- Standing dial: a small plaque centered on the top edge, with the standing and a thin bar.
local dial = CreateFrame("Frame", nil, decor, BackdropTemplateMixin and "BackdropTemplate")
dial:SetSize(120, 30)
dial:SetPoint("CENTER", frame, "TOP", 0, 8)
dial:SetBackdrop({
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = TOOLTIP_BORDER,
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
})
local dialText = dial:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
dialText:SetPoint("TOP", 0, -5)
local dialBar = CreateFrame("StatusBar", nil, dial)
dialBar:SetSize(96, 4)
dialBar:SetPoint("BOTTOM", 0, 6)
dialBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
dialBar:SetMinMaxValues(0, 1)
local dialBarBg = dialBar:CreateTexture(nil, "BACKGROUND")
dialBarBg:SetAllPoints()
dialBarBg:SetColorTexture(0, 0, 0, 0.6)

local sprig = decor:CreateTexture(nil, "ARTWORK")
sprig:SetTexture(SPRIG_TEXTURE)
sprig:SetSize(64, 32)
sprig:SetPoint("CENTER", frame, "BOTTOM", 0, -2)

local laurels = {}
for side = 1, 2 do
    local tex = decor:CreateTexture(nil, "ARTWORK")
    tex:SetTexture(LAUREL_TEXTURE)
    tex:SetSize(56, 112)
    if side == 1 then
        tex:SetPoint("BOTTOMRIGHT", frame, "BOTTOMLEFT", 14, -10)
    else
        tex:SetTexCoord(1, 0, 0, 1)
        tex:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", -14, -10)
    end
    laurels[side] = tex
end

local badge = CreateFrame("Frame", nil, decor)
badge:SetSize(DRAGON_SIZE[1], DRAGON_SIZE[2])
badge:SetPoint("TOPLEFT", frame, "TOPRIGHT", -46, 44)
local portrait = badge:CreateTexture(nil, "BACKGROUND")
portrait:SetSize(PORTRAIT.size, PORTRAIT.size)
portrait:SetPoint("TOPLEFT", PORTRAIT.x, PORTRAIT.y)
local dragon = badge:CreateTexture(nil, "ARTWORK")
dragon:SetAllPoints()
dragon:SetTexCoord(unpack(DRAGON_CROP))
badge:Hide()

local function Flash(blinkKills)
    flashAnim:Stop()
    flashAnim:Play()
    if not blinkKills then
        return
    end
    killsAnim:Stop()
    killsText:SetTextColor(0.4, 1, 0.4)
    killsAnim:Play()
end

local function ApplyStyle(style)
    if style == currentStyle then
        return
    end
    currentStyle = style
    local i = style.inset
    frame:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = style.edge,
        tile = true, tileSize = 16, edgeSize = style.size,
        insets = { left = i, right = i, top = i, bottom = i },
    })
    frame:SetBackdropColor(style.bg[1], style.bg[2], style.bg[3], 0.85)
    frame:SetBackdropBorderColor(unpack(style.border))
    for _, light in ipairs({ flash, glow }) do
        light:ClearAllPoints()
        light:SetPoint("TOPLEFT", i, -i)
        light:SetPoint("BOTTOMRIGHT", -i, i)
    end
    topText:ClearAllPoints()
    topText:SetPoint("TOPLEFT", style.pad, -style.pad)
    frame:SetWidth(270 + 2 * style.pad)
    glow:SetVertexColor(unpack(style.border))
    if style.glow then
        glowAnim:Play()
    else
        glowAnim:Stop()
    end
    dial:SetBackdropColor(style.bg[1], style.bg[2], style.bg[3], 0.95)
    dial:SetBackdropBorderColor(unpack(style.border))
    dialBar:SetStatusBarColor(unpack(style.accent or style.border))
    sprig:SetShown(style.accent ~= nil)
    for _, laurel in ipairs(laurels) do
        laurel:SetShown(style.laurel == true)
    end
    if style.accent then
        sprig:SetVertexColor(unpack(style.accent))
        for _, laurel in ipairs(laurels) do
            laurel:SetVertexColor(unpack(style.accent))
        end
    end
    if style.dragon then
        local icon = GetIcon(ITEMS[1].id)
        if not (icon and pcall(SetPortraitToTexture, portrait, icon)) then
            portrait:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        end
        dragon:SetTexture(DRAGON_TEXTURE .. style.dragon)
        dragon:SetTexCoord(unpack(DRAGON_CROP))
        badge:Show()
    else
        badge:Hide()
    end
end

local function Refresh()
    if not db then
        return
    end
    local rep = GetCurrentRep()
    if rep and lastRep and rep > lastRep then
        Flash(lastRep < THRESHOLDS[CAPS[db.cap]])
    end
    lastRep = rep
    if not frame:IsShown() then
        return
    end

    local style = STYLES[math.max(previewStanding or StandingOf(rep or 0), 4)]
    ApplyStyle(style)
    dial:SetShown(rep ~= nil)
    if rep then
        local top, kills, bottom = BuildText(rep, style)
        topText:SetText(top)
        killsText:SetText(kills)
        bottomText:SetText(bottom)
        local standing, earned, size = Progress(rep)
        dialText:SetText("|cff" .. style.title .. StandingName(previewStanding or standing) .. "|r")
        dialBar:SetValue(earned / size)
    else
        topText:SetText("Timbermaw Hold not discovered yet.")
        killsText:SetText("")
        bottomText:SetText("")
    end
    frame:SetHeight(topText:GetStringHeight() + killsText:GetStringHeight()
        + bottomText:GetStringHeight() + 4 + 2 * style.pad)
end

local function PlaceFrame()
    frame:ClearAllPoints()
    if db.point then
        frame:SetPoint(db.point[1], UIParent, db.point[2], db.point[3], db.point[4])
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 200)
    end
end

local function SetShown(shown)
    db.shown = shown
    frame:SetShown(shown)
    Refresh()
end

-- Events --------------------------------------------------------------------

-- The combat log is refused on this client, so a kill is a furbolg seen dying (as target, focus
-- or nameplate) while tapped by the player or their group. UNIT_HEALTH does not fire when a
-- corpse is targeted later, so only deaths seen as they happen are counted.
local function OnUnitHealth(unit)
    if not charDb or not UnitIsDead(unit) or UnitIsTapDenied(unit) then
        return
    end
    local guid = UnitGUID(unit)
    if not guid or countedDeaths[guid] then
        return
    end
    -- Creature GUID: "Creature-0-server-instance-zone-npcId-spawn".
    local unitType, _, _, _, _, npcId = strsplit("-", guid)
    if unitType == "Creature" and FURBOLGS[tonumber(npcId)] then
        countedDeaths[guid] = true
        charDb.kills = charDb.kills + 1
        Refresh()
    end
end

frame:SetScript("OnEvent", function(_, event, arg1)
    if event == "UNIT_HEALTH" then
        OnUnitHealth(arg1)
        return
    end
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON_NAME then
            return
        end
        TimbermawTrackerDB = TimbermawTrackerDB or {}
        db = TimbermawTrackerDB
        for key, value in pairs(DEFAULTS) do
            if db[key] == nil then
                db[key] = value
            end
        end
        TimbermawTrackerCharDB = TimbermawTrackerCharDB or {}
        charDb = TimbermawTrackerCharDB
        charDb.kills = charDb.kills or 0
        PlaceFrame()
        SetShown(db.shown)
        return
    end
    Refresh()
end)

frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("UPDATE_FACTION")
frame:RegisterEvent("BAG_UPDATE")
frame:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
frame:RegisterEvent("UNIT_HEALTH")
frame:RegisterEvent("CVAR_UPDATE") -- enemy nameplates switched on or off

-- Slash commands ------------------------------------------------------------

local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cffffd100Timbermaw Tracker:|r " .. msg)
end

SLASH_TIMBERMAWTRACKER1 = "/grume"
SLASH_TIMBERMAWTRACKER2 = "/timbermaw"
SlashCmdList.TIMBERMAWTRACKER = function(input)
    local cmd, arg = strtrim(input or ""):lower():match("^(%S*)%s*(.-)$")
    if cmd == "" then
        SetShown(not frame:IsShown())
    elseif cmd == "cap" and CAPS[arg] then
        db.cap = arg
        Print("kills stop counting at " .. StandingName(CAPS[arg]) .. ".")
        Refresh()
    elseif cmd == "diplo" and tonumber(arg) and tonumber(arg) >= 0 and tonumber(arg) <= 5 then
        db.diplo = math.floor(tonumber(arg))
        Print("Diplomat rank set to " .. db.diplo .. " (+" .. db.diplo * 2 .. "% rep).")
        Refresh()
    elseif cmd == "reset" then
        db.point = nil
        PlaceFrame()
        SetShown(true)
    elseif DEV_MODE and cmd == "preview" and (STANDING_KEYS[arg] or arg == "off") then
        previewStanding = STANDING_KEYS[arg]
        SetShown(true)
        Flash(true)
    else
        Print("/grume - show or hide the window")
        Print("/grume cap honored|revered - standing where kills stop giving rep")
        Print("/grume diplo 0-5 - your Diplomat legacy perk rank")
        if DEV_MODE then
            Print("/grume preview neutral|friendly|honored|revered|exalted|off - try a window style")
        end
        Print("/grume reset - move the window back to the center")
    end
end
