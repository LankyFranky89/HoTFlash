-- HoT Flash: a green glow on the edge of a unit frame while your own HoT is on that
-- person. It is steady at first and pulses faster and faster near the end.
--
-- The game hides auras and their timers from addons in combat, so this addon never
-- reads them there. Each frame gets one of the game's own aura containers, which finds
-- your HoT that ends first. The only thing the game will color by time left is a timer
-- text. So the glow IS a timer text, written in a font whose letters are strips of glow,
-- and the pulse is a color curve: time left in, brightness out.

local ADDON, ns = ...
local FONT = "Interface\\AddOns\\" .. ADDON .. "\\Glow.ttf"
local FILTER = "HELPFUL|PLAYER" -- only yours
local R, G, B = 0.2, 1, 0.3
local BRIGHT, DIM = 1, 0.08

ns.defaults = { target = true, party = true, raid = true, player = true, seconds = 6, size = 8, glow = true, icons = true, iconSize = 18 }

local function say(msg) print("|cff33ff55HoT Flash|r: " .. msg) end
ns.Say = say
local errors = {}
local function try(what, fn, ...)
    local ok, res = pcall(fn, ...)
    if ok then return res end
    if not errors[what] then
        errors[what] = tostring(res)
        say(what .. " failed: " .. tostring(res))
    end
end
local function secret(v) return issecretvalue and issecretvalue(v) end

-- ---------------------------------------------------------------- your HoTs
-- Known ranks. Others with the same name are added from your spellbook and your casts.
local KNOWN = {
    774, 1058, 1430, 2090, 2091, 3627, 8910, 9839, 9840, 9841, 25299,   -- Rejuvenation
    8936, 8938, 8939, 8940, 8941, 9750, 9856, 9857, 9858,               -- Regrowth
    48438, 53248, 53249, 53251,                                         -- Wild Growth
    139, 6074, 6075, 6076, 6077, 6078, 10927, 10928, 10929, 25315,      -- Renew
    61295, 61299, 61300, 61301,                                         -- Riptide
}
local NAMES = { "Rejuvenation", "Regrowth", "Wild Growth", "Renew", "Riptide" }
local hotNames, hotIDs = {}, {}
ns.hotNames, ns.hotIDs = hotNames, hotIDs

local containers = {} -- every aura container in use
local function useIDs()
    for _, c in ipairs(containers) do
        for side in pairs(c.sides) do
            pcall(c.box.SetAuraSlotCandidateFilters, c.box, side, { includeSpellIDs = hotIDs })
        end
        if c.iconBox then
            pcall(c.iconBox.SetAuraGroupCandidateFilters, c.iconBox, "hots", { includeSpellIDs = hotIDs })
        end
    end
end

local function learn(id, name)
    if secret(id) or secret(name) or type(id) ~= "number" then return end
    name = name or C_Spell.GetSpellName(id)
    if not name or secret(name) or not hotNames[name] or hotIDs[id] then return end
    hotIDs[id] = true
    ns.db.learned[id] = true
    return true
end

local function readSpellbook()
    local new
    local bank = Enum.SpellBookSpellBank.Player
    for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
        local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
        for i = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
            local item = C_SpellBook.GetSpellBookItemInfo(i, bank)
            if item and item.spellID and learn(item.spellID, item.name) then new = true end
        end
    end
    if new then useIDs() end
end

-- The buff can have another ID than the spell. Out of combat it can be read.
local function readBuffs()
    if InCombatLockdown() then return end
    local new
    for _, unit in ipairs({ "player", "target", "party1", "party2", "party3", "party4" }) do
        pcall(function()
            for i = 1, 40 do
                local a = C_UnitAuras.GetAuraDataByIndex(unit, i, FILTER)
                if not a then break end
                if learn(a.spellId, a.name) then new = true end
            end
        end)
    end
    if new then useIDs() end
end

local function setupSpells()
    for _, name in ipairs(NAMES) do hotNames[name] = true end
    for _, id in ipairs(KNOWN) do
        hotIDs[id] = true
        local name = C_Spell.GetSpellName(id)
        if name then hotNames[name] = true end -- the name in your game's language
    end
    for id in pairs(ns.db.learned) do hotIDs[id] = true end
    try("Reading your spellbook", readSpellbook)
end

-- ---------------------------------------------------------------- the pulse
-- Pulses per second go evenly from SLOW to FAST. Top speed is 3 a second on purpose:
-- faster flashing can be a problem for people with photosensitive epilepsy.
local SLOW, FAST = 0.6, 3
function ns.PulsePoints(seconds)
    -- whole pulses plus a half, so it starts bright and ends dark
    local pulses = math.floor(seconds * (SLOW + FAST) / 2) + 0.5
    if pulses > seconds * (SLOW + FAST) / 2 then pulses = pulses - 1 end
    pulses = math.max(pulses, 0.5)
    local scale = pulses / (seconds * (SLOW + FAST) / 2)
    local f0, f1 = SLOW * scale, FAST * scale
    local a = (f1 - f0) / (2 * seconds)
    local points = {}
    for half = 0, pulses * 2 do
        local t = (-f0 + math.sqrt(f0 * f0 + 4 * a * half / 2)) / (2 * a)
        points[#points + 1] = { math.max(0, seconds - t), half % 2 == 0 and BRIGHT or DIM }
    end
    return points -- { time left, brightness }, from the start of the pulsing to the end
end

local function makeCurve()
    local curve = C_CurveUtil.CreateColorCurve()
    curve:SetType(Enum.LuaCurveType.Cosine)
    local points = ns.PulsePoints(ns.db.seconds)
    for i = #points, 1, -1 do
        curve:AddPoint(points[i][1], CreateColor(R, G, B, points[i][2]))
    end
    curve:AddPoint(86400, CreateColor(R, G, B, BRIGHT))
    return curve
end

-- ---------------------------------------------------------------- the glow
-- One side of a frame: a strip of glow letters, longer than needed and cut off at the edge.
local SIDES = {
    TOP    = { "TOPLEFT",    "LEFT",  ("T"):rep(60) },
    BOTTOM = { "BOTTOMLEFT", "LEFT",  ("B"):rep(60) },
    LEFT   = { "TOPLEFT",    "LEFT",  ("L\n"):rep(9) .. "L" },
    RIGHT  = { "TOPRIGHT",   "RIGHT", ("R\n"):rep(9) .. "R" },
}

-- The same look made of plain textures: a thin line and a fade inwards.
function ns.PlainEdge(parent, side, strength)
    local size = ns.db.size
    local flat = side == "TOP" or side == "BOTTOM"
    for part = 1, 2 do
        local t = parent:CreateTexture(nil, "ARTWORK", nil, part)
        t:SetTexture("Interface\\Buttons\\WHITE8X8")
        local thick = part == 1 and size or 2
        if flat then
            t:SetPoint(side .. "LEFT"); t:SetPoint(side .. "RIGHT")
            t:SetHeight(thick)
        else
            t:SetPoint("TOP" .. side); t:SetPoint("BOTTOM" .. side)
            t:SetWidth(thick)
        end
        if part == 2 then
            t:SetVertexColor(R, G, B, strength)
        else
            local on, off = CreateColor(R, G, B, strength * 0.8), CreateColor(R, G, B, 0)
            if flat then t:SetGradient("VERTICAL", side == "TOP" and off or on, side == "TOP" and on or off)
            else t:SetGradient("HORIZONTAL", side == "LEFT" and on or off, side == "LEFT" and off or on) end
        end
    end
end

local function paint(owner, area, side)
    local info, size = SIDES[side], ns.db.size
    local flat = side == "TOP" or side == "BOTTOM"
    local edge = CreateFrame("Frame", nil, owner) -- cuts off everything inside it
    edge:SetAllPoints(area)
    edge:SetClipsChildren(true)
    edge:EnableMouse(false)
    local cut = CreateFrame("Frame", nil, edge)
    cut:SetAllPoints(area)
    cut:EnableMouse(false)

    -- a dimmer edge of plain textures that stays between the pulses
    ns.PlainEdge(cut, side, 0.5)

    local text = cut:CreateFontString(nil, "OVERLAY")
    -- the side letters are 8 times as tall as they are wide
    if text:SetFont(FONT, flat and size or size * 8, "") == false then
        errors["The pulse"] = "the glow font did not load, so the edge stays steady" -- see /hf check
        return nil
    end
    text:SetPoint(info[1])
    text:SetJustifyH(info[2])
    text:SetJustifyV("TOP")
    text:SetSpacing(0)
    text:SetShadowOffset(0, 0)
    text:SetTextColor(R, G, B, BRIGHT)
    return text
end

-- The strip, with the time left behind it. Numbers are blank in the glow font; they
-- are there so the text keeps changing and the game keeps coloring it.
local function makeFormatter(side)
    local f = C_StringUtil.CreateNumericRuleFormatter()
    f:SetBreakpoints({ { threshold = 0, format = SIDES[side][3] .. "%.1f" } })
    return f
end

local function makeBinding(side, curve)
    local b = C_DurationUtil.CreateDurationTextBinding()
    b:SetFormatter(makeFormatter(side))
    b:SetTextColorCurve(curve, Enum.DurationTextBindingProperty.RemainingDuration)
    b:SetUpdateInterval(0.03)
    return b
end

-- ---------------------------------------------------------------- icons
-- One icon per HoT with the seconds left above it. Also used by the demo.
function ns.IconSize(group)
    return group == "raid" and math.floor(ns.db.iconSize * 0.8 + 0.5) or ns.db.iconSize
end

function ns.DressIcon(f, size)
    local textSize = math.max(8, math.floor(size * 0.62 + 0.5))
    f:SetSize(size, size + textSize)
    local edge = f:CreateTexture(nil, "BACKGROUND")
    edge:SetPoint("BOTTOMLEFT"); edge:SetPoint("BOTTOMRIGHT")
    edge:SetHeight(size)
    edge:SetColorTexture(0, 0, 0, 1)
    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("BOTTOMLEFT", 1, 1)
    icon:SetSize(size - 2, size - 2)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local time = f:CreateFontString(nil, "OVERLAY")
    time:SetFont(STANDARD_TEXT_FONT, textSize, "OUTLINE")
    time:SetPoint("BOTTOM", f, "BOTTOM", 1, size)
    time:SetTextColor(1, 1, 1)
    return icon, time
end

local function secondsFormatter()
    local f = C_StringUtil.CreateNumericRuleFormatter()
    f:SetBreakpoints({ { threshold = 0, step = 1, rounding = Enum.NumericRuleFormatRounding.Up, format = "%.0f" } })
    return f
end

-- The game picks, sorts and updates these itself, so they are exact in combat too.
-- Blizzard's raid-style frames already show your HoTs as small icons without a number, and an
-- addon can't turn those off without breaking them in combat. There only the seconds are shown,
-- next to Blizzard's icons. Returns the icon size, the corner, and how far in from it.
local function blizzardIcons(f)
    local size = f.GetBuffAuraSize and f:GetBuffAuraSize() or 11
    local layout = f.GetAuraOrganizationType and f:GetAuraOrganizationType()
    if layout == Enum.RaidAuraOrganizationType.BuffsTopDebuffsBottom then
        return size, "TOPRIGHT", -3, -3 - size -- icons along the top: the seconds go under them
    end
    local bar = f.GetPowerBarUsedHeight and f:GetPowerBarUsedHeight() or 0
    return size, "BOTTOMRIGHT", -3, 2 + bar + size
end

local function layoutKey(rec)
    return rec.compact and strjoin(" ", tostringall(blizzardIcons(rec.frame))) or nil
end

local function buildIcons(rec, holder)
    local size, corner, x, y = ns.IconSize(rec.group), "BOTTOMRIGHT", -2, 2
    if rec.compact then size, corner, x, y = blizzardIcons(rec.frame) end
    local box = CreateFrame("AuraContainer", nil, holder, "CustomAuraContainerTemplate")
    box:SetSize(1, 1)
    box:SetPoint(corner, holder, corner, x, y)
    box:SetFrameLevel(holder:GetFrameLevel() + 8) -- above the glow
    box:EnableMouse(false)
    box:SetEditModePreviewEnabled(false)
    box:SetUnit(rec.unit or "none")
    box:AddAuraGroup("hots", FILTER, {
        maxFrameCount = 4,
        candidateFilters = { includeSpellIDs = hotIDs },
        sortMethod = AuraContainerSortMethod.ExpirationOnly, -- the one that ends first is on the left
        layout = { elementSpacing = rec.compact and 1 or 2 },
        initializeFrame = function(b)
            b:EnableMouse(false)
            try("The HoT icons", function()
                local icon, time
                if rec.compact then
                    local textSize = math.max(9, math.floor(size * 0.85 + 0.5))
                    b:SetSize(math.max(size, textSize * 1.25), textSize)
                    time = b:CreateFontString(nil, "OVERLAY")
                    time:SetFont(STANDARD_TEXT_FONT, textSize, "OUTLINE")
                    time:SetPoint("CENTER")
                    time:SetTextColor(1, 1, 1)
                else
                    icon, time = ns.DressIcon(b, size)
                    b:SetIcon(icon)
                end
                b:SetDurationText(time, { textFormatter = secondsFormatter() })
            end)
        end,
    })
    rec.iconBox = box
end

-- ---------------------------------------------------------------- frames
local attached = {} -- [unit frame] = its glow
ns.attached = attached
local curve, dirty

local function build(rec)
    rec.layoutKey = layoutKey(rec)
    curve = curve or makeCurve()
    local f = rec.frame
    local holder = CreateFrame("Frame", nil, f)
    holder:SetAllPoints(rec.area)
    holder:SetFrameLevel(math.min(f:GetFrameLevel() + 14, 9999))
    holder:EnableMouse(false)
    rec.holder = holder
    local box = CreateFrame("AuraContainer", nil, holder, "CustomAuraContainerTemplate")
    box:SetAllPoints(holder)
    box:EnableMouse(false)
    box:SetEditModePreviewEnabled(false)
    box:SetUnit(rec.unit or "none")
    rec.box, rec.sides = box, {}
    for side in pairs(ns.db.glow and SIDES or {}) do
        box:AddAuraSlot(side, FILTER, {
            candidateFilters = { includeSpellIDs = hotIDs },
            sortMethod = AuraContainerSortMethod.ExpirationOnly, -- the one that ends first
            initializeFrame = function(b)
                b:SetSize(1, 1) -- the glow reaches outside it, so clicks still land on the unit frame
                b:SetPoint("CENTER", box, "CENTER")
                b:EnableMouse(false)
                try("The glow", function()
                    local text = paint(b, box, side)
                    if text then b:SetDurationText(text, { binding = makeBinding(side, curve) }) end
                end)
            end,
        })
        rec.sides[side] = true
    end
    containers[#containers + 1] = rec
    if ns.db.icons then try("Adding the HoT icons", buildIcons, rec, holder) end
    holder:SetShown(ns.db[rec.group] and true or false)
end

local function follow(rec)
    local unit = rec.frame:GetAttribute("unit")
    if secret(unit) or type(unit) ~= "string" or unit == "" then unit = nil end
    if unit == rec.unit then return end
    rec.unit = unit
    if rec.box then pcall(rec.box.SetUnit, rec.box, unit or "none") end
    if rec.iconBox then pcall(rec.iconBox.SetUnit, rec.iconBox, unit or "none") end
end

local function unbuild(rec)
    for i = #containers, 1, -1 do if containers[i] == rec then table.remove(containers, i) end end
    if rec.box then pcall(rec.box.SetUnit, rec.box, "none") end
    if rec.iconBox then pcall(rec.iconBox.SetUnit, rec.iconBox, "none") end
    if rec.holder then rec.holder:Hide() end
    rec.box, rec.iconBox, rec.holder = nil, nil, nil
end

local function attach(f, group, area, compact)
    if f and attached[f] then
        local rec = attached[f]
        follow(rec)
        if rec.compact and rec.holder and rec.layoutKey ~= layoutKey(rec) then -- resized in Edit Mode
            unbuild(rec)
            try("Adding the glow to a frame", build, rec)
        end
        return
    end
    if not f or (f.IsForbidden and f:IsForbidden()) then return end
    local rec = { frame = f, group = group, area = area or f, compact = compact }
    attached[f] = rec
    follow(rec)
    try("Adding the glow to a frame", build, rec)
    -- Blizzard's raid-style frames need that script for themselves; see the hook below
    if not compact then
        f:HookScript("OnAttributeChanged", function(_, name) if name == "unit" then follow(rec) end end)
    end
end

if CompactUnitFrame_SetUnit then
    hooksecurefunc("CompactUnitFrame_SetUnit", function(f)
        local rec = attached[f]
        if rec then follow(rec) end
    end)
end

local function findFrames()
    if InCombatLockdown() then dirty = true return end
    -- Nu-Perl, also when it runs inside Frankenstein UI
    attach(_G.NuPerl_player, "player")
    attach(_G.NuPerl_target, "target")
    attach(_G.NuPerl_focus, "target")
    for i = 1, 5 do attach(_G["NuPerl_party" .. i], "party") end
    for i = 1, 8 do
        local h = _G["NuPerl_raidGroup" .. i]
        for n = 1, 5 do attach(h and h:GetAttribute("child" .. n), "raid") end
    end
    -- Blizzard's. The big ones have empty space around them, so follow their artwork
    local p, t, fo = PlayerFrame, TargetFrame, FocusFrame
    attach(p, "player", p and p.PlayerFrameContainer and p.PlayerFrameContainer.FrameTexture)
    attach(t, "target", t and t.TargetFrameContainer and t.TargetFrameContainer.FrameTexture)
    attach(fo, "target", fo and fo.TargetFrameContainer and fo.TargetFrameContainer.FrameTexture)
    for i = 1, 4 do
        local m = PartyFrame and PartyFrame["MemberFrame" .. i]
        attach(m, "party", m and m.Texture)
    end
    for i = 1, 5 do attach(_G["CompactPartyFrameMember" .. i], "party", nil, true) end
    for i = 1, 40 do attach(_G["CompactRaidFrame" .. i], "raid", nil, true) end
    for i = 1, 8 do
        for n = 1, 5 do attach(_G["CompactRaidGroup" .. i .. "Member" .. n], "raid", nil, true) end
    end
end

local waiting
local function findSoon()
    if waiting then return end
    waiting = true
    C_Timer.After(0.5, function() waiting = false; findFrames() end)
end

local function lookAgain(match)
    for _, rec in pairs(attached) do
        if rec.box and rec.unit and (not match or rec.unit == match) then
            pcall(rec.box.UpdateAllAuras, rec.box)
            if rec.iconBox then pcall(rec.iconBox.UpdateAllAuras, rec.iconBox) end
        end
    end
end

-- after a change in the options
function ns.ShowHide()
    for _, rec in pairs(attached) do
        if rec.holder then rec.holder:SetShown(ns.db[rec.group] and true or false) end
    end
    ns.RefreshDemo()
end

local rebuildAsked
function ns.Rebuild()
    if rebuildAsked then return end
    rebuildAsked = true
    C_Timer.After(0.6, function()
        rebuildAsked = false
        if InCombatLockdown() then ns.rebuildLater = true return end
        curve = nil
        for _, rec in pairs(attached) do
            unbuild(rec)
            try("Adding the glow to a frame", build, rec)
        end
        ns.RefreshDemo()
    end)
end

-- ---------------------------------------------------------------- test
-- The same glow on the frames you can see now, with a made-up HoT.
-- A glow with a made-up HoT, for the test and the demo. Nothing is hidden here, so it is
-- drawn with plain textures and follows the same curve as the real one.
function ns.Brightness(left, points)
    if left >= points[1][1] then return points[1][2] end
    for i = 2, #points do
        local a, b = points[i - 1], points[i]
        if left >= b[1] then
            local t = (1 - math.cos((left - b[1]) / (a[1] - b[1]) * math.pi)) / 2
            return b[2] + (a[2] - b[2]) * t
        end
    end
    return points[#points][2]
end

function ns.MakeGlow(holder)
    local inner = CreateFrame("Frame", nil, holder)
    inner:SetAllPoints(holder)
    inner:Hide()
    for side in pairs(ns.db.glow and SIDES or {}) do ns.PlainEdge(inner, side, 1) end
    local glow, points, ends = {}, ns.PulsePoints(ns.db.seconds), 0
    local function show()
        -- never darker than the edge that stays between the real pulses
        inner:SetAlpha(math.max(0.3, ns.Brightness(math.max(0, ends - GetTime()), points)))
    end
    inner:SetScript("OnUpdate", show)
    function glow:Start(from, length)
        ends = from + length
        show()
        inner:Show()
    end
    function glow:SetEnd(time) ends = time end
    function glow:Stop() inner:Hide() end
    return glow
end

-- A new frame on top of every unit frame on screen that is ticked in the options.
function ns.RealHolders()
    local list = {}
    for f, rec in pairs(attached) do
        if f:IsVisible() and ns.db[rec.group] then
            local holder = CreateFrame("Frame", nil, f)
            holder:SetAllPoints(rec.area)
            holder:SetFrameLevel(math.min(f:GetFrameLevel() + 15, 9999))
            holder:EnableMouse(false)
            holder.group, holder.compact = rec.group, rec.compact
            list[#list + 1] = holder
        end
    end
    return list
end

local tests = {}
local function endTest()
    for _, glow in ipairs(tests) do glow:Stop() end
    wipe(tests)
end
function ns.Test()
    endTest()
    if not ns.db.glow then say("the glow is turned off in the options. Type /hf demo to see the icons.") return end
    local length = ns.db.seconds + 4
    for _, holder in ipairs(ns.RealHolders()) do
        local glow = ns.MakeGlow(holder)
        glow:Start(GetTime(), length)
        tests[#tests + 1] = glow
    end
    local n, mine = #tests, tests[1]
    if n == 0 then say("No frames to test on. Target yourself and try again, or type /hf demo.") return end
    C_Timer.After(length, function()
        if mine == tests[1] then endTest() end -- otherwise another test has started
    end)
    say(("Testing on %d frame%s: %d seconds steady, then the pulse."):format(n, n == 1 and "" or "s", 4))
end

function ns.Status()
    local count, seen = {}, 0
    for f, rec in pairs(attached) do
        if rec.box then count[rec.group] = (count[rec.group] or 0) + 1 end
        if f:IsVisible() then seen = seen + 1 end
    end
    say(("frames ready: player %d, target and focus %d, party %d, raid %d (%d on screen now)"):format(
        count.player or 0, count.target or 0, count.party or 0, count.raid or 0, seen))
    local ids = 0
    for _ in pairs(hotIDs) do ids = ids + 1 end
    local names = {}
    for name in pairs(hotNames) do names[#names + 1] = name end
    table.sort(names)
    say(("HoTs: %s (%d spell IDs)"):format(table.concat(names, ", "), ids))
    for what, err in pairs(errors) do say("error in " .. what .. ": " .. err) end
end

ns.Paint, ns.MakeBinding, ns.FONT, ns.Errors = paint, makeBinding, FONT, errors

-- ---------------------------------------------------------------- start
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(_, e, unit, _, spellID)
    if e == "PLAYER_LOGIN" then
        HoTFlashDB = HoTFlashDB or {}
        ns.db = HoTFlashDB
        for k, v in pairs(ns.defaults) do if ns.db[k] == nil then ns.db[k] = v end end
        ns.db.learned = ns.db.learned or {}
        setupSpells()
        try("The options page", ns.MakeOptions)
        for _, name in ipairs({ "PLAYER_ENTERING_WORLD", "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_ENABLED",
            "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "SPELLS_CHANGED", "EDIT_MODE_LAYOUTS_UPDATED" }) do
            pcall(ev.RegisterEvent, ev, name)
        end
        ev:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
        findSoon()
    elseif e == "PLAYER_TARGET_CHANGED" then lookAgain("target")
    elseif e == "PLAYER_FOCUS_CHANGED" then lookAgain("focus")
    elseif e == "SPELLS_CHANGED" then try("Reading your spellbook", readSpellbook)
    elseif e == "UNIT_SPELLCAST_SUCCEEDED" then
        if secret(spellID) then return end
        if learn(spellID) then useIDs() end
        if hotIDs[spellID] and not InCombatLockdown() then C_Timer.After(0.4, readBuffs) end
    else
        if e == "PLAYER_REGEN_ENABLED" then
            if ns.rebuildLater then ns.rebuildLater = nil; ns.Rebuild() end
            if not dirty then return end
            dirty = nil
        end
        findSoon()
        if e == "GROUP_ROSTER_UPDATE" then lookAgain() end -- "raid5" can be somebody else now
    end
end)

SLASH_HOTFLASH1, SLASH_HOTFLASH2 = "/hotflash", "/hf"
SlashCmdList.HOTFLASH = function(msg)
    msg = (msg or ""):lower():trim()
    if msg == "test" then ns.Test()
    elseif msg == "demo" then ns.ToggleDemo()
    elseif msg == "lab" then ns.Lab()
    elseif msg == "check" then ns.Status()
    elseif InCombatLockdown() then say("The options open after the fight.")
    elseif ns.category then Settings.OpenToCategory(ns.category:GetID())
    end
end
