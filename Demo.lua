-- /hf demo: a pretend party and raid with pretend HoTs, plus the glow on your real frames.
-- Runs in a loop until you turn it off or a fight starts.
local _, ns = ...

local PEOPLE = {
    { "Tankerella", "WARRIOR" }, { "Healiam", "PRIEST" }, { "Barkley", "DRUID" }, { "Frostina", "MAGE" }, { "Stabitha", "ROGUE" },
    { "Totemic", "SHAMAN" }, { "Bubbles", "PALADIN" }, { "Huntard", "HUNTER" }, { "Dotty", "WARLOCK" }, { "Moobert", "DRUID" },
    { "Shieldon", "PALADIN" }, { "Zapp", "SHAMAN" }, { "Sneakers", "ROGUE" }, { "Icey", "MAGE" }, { "Prayrie", "PRIEST" },
    { "Smashley", "WARRIOR" }, { "Impson", "WARLOCK" }, { "Arrowyn", "HUNTER" }, { "Leafy", "DRUID" }, { "Renewton", "PRIEST" },
}
local LENGTHS = { 12, 15, 21 } -- how long the pretend HoTs last

local panel, running
local plays = {} -- everything that glows in the demo

-- Each one has its own HoT length, pause and starting point, so they are never in step.
local function add(holder, box, i)
    plays[#plays + 1] = {
        glow = ns.MakeGlow(holder), holder = holder, box = box,
        length = LENGTHS[i % 3 + 1], pause = 2 + i % 4,
        offset = (i * 7.3) % 20,
        never = box and i % 7 == 0, -- a few people never get a HoT
    }
end

local function update(now)
    for _, p in ipairs(plays) do
        local at = (now - p.start + p.offset) % (p.length + p.pause)
        local on = at < p.length and not p.never
        if on and not p.on then p.glow:Start(now - at, p.length)
        elseif p.on and not on then p.glow:Stop() end
        p.on = on
        if p.box then
            local health
            if p.never then health = 0.95
            elseif on then health = 0.45 + 0.5 * at / p.length               -- healing up
            else health = 0.95 - 0.5 * (at - p.length) / p.pause end         -- getting hit
            p.box.bar:SetValue(health)
            p.box.time:SetText(on and ("%d"):format(math.ceil(p.length - at)) or "")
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
    name:SetPoint("TOP", 0, -8)
    name:SetText(who[1])
    local time = bar:CreateFontString(nil, "OVERLAY")
    time:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    time:SetPoint("BOTTOM", 0, 7)
    b.bar, b.time = bar, time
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
        add(holder, box, i)
    end
    local n = 0
    for _, holder in ipairs(ns.RealHolders()) do n = n + 1; add(holder, nil, n) end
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
