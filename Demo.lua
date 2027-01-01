-- /hf demo: a pretend party and raid with pretend HoTs, plus the glow on your real frames.
-- Runs in a loop until you turn it off or a fight starts.
local _, ns = ...

local PEOPLE = {
    { "Tankerella", "WARRIOR" }, { "Healiam", "PRIEST" }, { "Barkley", "DRUID" }, { "Frostina", "MAGE" }, { "Stabitha", "ROGUE" },
    { "Totemic", "SHAMAN" }, { "Bubbles", "PALADIN" }, { "Huntard", "HUNTER" }, { "Dotty", "WARLOCK" }, { "Moobert", "DRUID" },
    { "Shieldon", "PALADIN" }, { "Zapp", "SHAMAN" }, { "Sneakers", "ROGUE" }, { "Icey", "MAGE" }, { "Prayrie", "PRIEST" },
    { "Smashley", "WARRIOR" }, { "Impson", "WARLOCK" }, { "Arrowyn", "HUNTER" }, { "Leafy", "DRUID" }, { "Renewton", "PRIEST" },
}
-- pretend HoTs: picture and length in seconds
local HOTS = {
    { "Interface\\Icons\\Spell_Nature_Rejuvenation", 12 },
    { "Interface\\Icons\\Spell_Nature_ResistNature", 21 }, -- Regrowth
    { "Interface\\Icons\\Spell_Holy_Renew", 15 },
}

local panel, running
local plays = {} -- everything that glows in the demo

-- Each one has its own HoTs, pauses and starting points, so they are never in step.
local function add(holder, box, group, i)
    local p = { glow = ns.MakeGlow(holder), holder = holder, box = box, hots = {}, icons = {} }
    if not box or i % 7 ~= 0 then -- a few people never get a HoT
        local which = i % 3 + 1
        p.hots[1] = { HOTS[which][1], HOTS[which][2], 2 + i % 4, (i * 7.3) % 20 }
        if i % 2 == 0 then -- every other one has a second HoT
            local other = which == 2 and 1 or 2
            p.hots[2] = { HOTS[other][1], HOTS[other][2], 4 + i % 3, (i * 11.9) % 25 }
        end
    end
    if ns.db.icons and not holder.compact then -- Blizzard's raid-style frames have their own icons
        local size = ns.IconSize(group)
        for n = 1, #p.hots do
            local f = CreateFrame("Frame", nil, holder)
            f:SetFrameLevel(holder:GetFrameLevel() + 8)
            f:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -2 - (n - 1) * (size + 2), 2)
            f.icon, f.time = ns.DressIcon(f, size)
            f:Hide()
            p.icons[n] = f
        end
    end
    plays[#plays + 1] = p
end

local function update(now)
    for _, p in ipairs(plays) do
        local on = {}
        for _, hot in ipairs(p.hots) do
            local at = (now - p.start + hot[4]) % (hot[2] + hot[3])
            if at < hot[2] then on[#on + 1] = { hot[1], hot[2] - at } end
        end
        table.sort(on, function(a, b) return a[2] < b[2] end) -- the one that ends first leads
        if on[1] then
            p.glow:SetEnd(now + on[1][2])
            if not p.on then p.glow:Start(now, on[1][2]) end
        elseif p.on then p.glow:Stop() end
        p.on = on[1] ~= nil
        for n, f in ipairs(p.icons) do
            local hot = on[#on - n + 1] -- the first icon frame is the one furthest right
            f:SetShown(hot ~= nil)
            if hot then
                f.icon:SetTexture(hot[1])
                f.time:SetText(("%d"):format(math.ceil(hot[2])))
            end
        end
        if p.box then -- health goes up with a HoT and down without
            local step = #p.hots == 0 and 0 or (#on * 0.05 - (on[1] and 0 or 0.12)) * (now - (p.last or now))
            p.health = math.min(0.95, math.max(0.3, (p.health or 0.8) + step))
            p.last = now
            p.box.bar:SetValue(p.health)
        end
    end
end

local function makeBox(i, w, h)
    local b = CreateFrame("Frame", nil, panel)
    b:SetSize(w, h)
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.05, 0.06, 1)
    local bar = CreateFrame("StatusBar", nil, b)
    bar:SetPoint("TOPLEFT", 1, -1); bar:SetPoint("BOTTOMRIGHT", -1, 1)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetMinMaxValues(0, 1)
    local who = PEOPLE[(i - 1) % #PEOPLE + 1]
    local c = RAID_CLASS_COLORS[who[2]]
    bar:SetStatusBarColor(c.r * 0.7, c.g * 0.7, c.b * 0.7)
    local name = bar:CreateFontString(nil, "OVERLAY")
    name:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
    name:SetPoint("TOPLEFT", 5, -5)
    name:SetText(who[1])
    b.bar = bar
    return b
end

local function label(text, x, y, size)
    local t = panel:CreateFontString(nil, "OVERLAY")
    t:SetFont(STANDARD_TEXT_FONT, size, "")
    t:SetTextColor(1, 0.82, 0)
    t:SetPoint("TOPLEFT", x, y)
    t:SetText(text)
end

local function makePanel()
    panel = CreateFrame("Frame", "HoTFlashDemo", UIParent)
    panel:SetSize(500, 312)
    panel:SetFrameStrata("MEDIUM")
    panel:SetClampedToScreen(true)
    local pos = ns.db.demoPos
    if pos then panel:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else panel:SetPoint("CENTER", 0, 120) end
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, rel, x, y = self:GetPoint()
        ns.db.demoPos = { point, rel, x, y }
    end)
    local bg = panel:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.08, 0.08, 0.09, 0.92)
    local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 0, 0)
    close:SetScript("OnClick", function() ns.StopDemo() end)

    label("HoT Flash demo", 12, -11, 14)
    label("Party", 12, -38, 11)
    label("Raid", 180, -38, 11)
    panel.boxes = {}
    for i = 1, 5 do
        local b = makeBox(i, 150, 44)
        b:SetPoint("TOPLEFT", 12, -56 - (i - 1) * 49)
        panel.boxes[i] = b
    end
    for i = 1, 20 do
        local b = makeBox(i, 72, 44)
        b:SetPoint("TOPLEFT", 180 + math.floor((i - 1) / 5) * 77, -56 - (i - 1) % 5 * 49)
        panel.boxes[5 + i] = b
    end
    panel:SetScript("OnUpdate", function(self, elapsed)
        self.wait = (self.wait or 0) - elapsed
        if self.wait > 0 then return end
        self.wait = 0.05
        update(GetTime())
    end)
end

local function clear()
    for _, p in ipairs(plays) do p.glow:Stop(); p.holder:Hide() end
    wipe(plays)
end

local function fill()
    clear()
    for i, box in ipairs(panel.boxes) do
        local holder = CreateFrame("Frame", nil, box)
        holder:SetAllPoints(box)
        holder:SetFrameLevel(box:GetFrameLevel() + 5)
        add(holder, box, i <= 5 and "party" or "raid", i)
    end
    local n = 0
    for _, holder in ipairs(ns.RealHolders()) do n = n + 1; add(holder, nil, holder.group, n) end
    local now = GetTime()
    for _, p in ipairs(plays) do p.start = now end
    update(now)
end

function ns.StopDemo(why)
    if not running then return end
    running = false
    clear()
    panel:Hide()
    ns.Say("demo off" .. (why and " (" .. why .. ")" or "") .. ".")
end

function ns.ToggleDemo()
    if running then return ns.StopDemo() end
    if InCombatLockdown() then ns.Say("the demo can't start in a fight.") return end
    if not panel then makePanel() end
    running = true
    panel:Show()
    fill()
    ns.Say("demo on. The green on your real frames is pretend too. Type /hf demo again to stop.")
end

-- after a change in the options, show it straight away
function ns.RefreshDemo()
    if running then fill() end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:SetScript("OnEvent", function() ns.StopDemo("a fight started") end)
