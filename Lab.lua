-- /hf lab: finds out which ways of drawing the glow work in the real game.
-- Every row is drawn twice: bright on the left, dim on the right. Measurements are saved
-- in HoTFlashDB.lab, so they can be read from the file after a /reload.
local _, ns = ...
local R, G, B = 0.2, 1, 0.3
local W, H = 150, 40
local panel

local function curve(alpha)
    local c = C_CurveUtil.CreateColorCurve()
    c:SetType(Enum.LuaCurveType.Linear)
    c:AddPoint(0, CreateColor(R, G, B, alpha))
    c:AddPoint(86400, CreateColor(R, G, B, alpha))
    return c
end

local function text(cell, font, size)
    local t = cell:CreateFontString(nil, "OVERLAY")
    cell.log.setfont = tostring(t:SetFont(font, size, ""))
    t:SetPoint("TOPLEFT")
    t:SetJustifyH("LEFT")
    cell.text = t
    return t
end

local function timer(cell, fs, format, alpha)
    local f = C_StringUtil.CreateNumericRuleFormatter()
    f:SetBreakpoints({ { threshold = 0, format = format } })
    local b = C_DurationUtil.CreateDurationTextBinding()
    b:SetFormatter(f)
    b:SetTextColorCurve(curve(alpha), Enum.DurationTextBindingProperty.RemainingDuration)
    b:SetUpdateInterval(0.03)
    b:SetFontString(fs)
    local d = C_DurationUtil.CreateDuration()
    d:SetTimeFromStart(GetTime(), 3600)
    b:SetDuration(d)
    b:Enable()
    cell.binding = b
end

local T = ("T"):rep(12)
local ROWS = {
    { "1 plain texture", function(c, a)
        for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do ns.PlainEdge(c, side, a) end end },
    { "2 glow font", function(c, a) local t = text(c, ns.FONT, 8); t:SetText(T); t:SetTextColor(R, G, B, a) end },
    { "3 glow font, big", function(c, a) local t = text(c, ns.FONT, 40); t:SetText("LLLLTR"); t:SetTextColor(R, G, B, a) end },
    { "4 glow font, cut off", function(c, a)
        local edge = CreateFrame("Frame", nil, c); edge:SetAllPoints(); edge:SetClipsChildren(true)
        local cut = CreateFrame("Frame", nil, edge); cut:SetAllPoints(); cut.log = c.log
        local t = text(cut, ns.FONT, 8); c.text = t; t:SetText(T .. T .. T); t:SetTextColor(R, G, B, a) end },
    { "5 normal font + timer", function(c, a) timer(c, text(c, STANDARD_TEXT_FONT, 14), "TIMER %.1f", a) end },
    { "6 glow font + timer", function(c, a) timer(c, text(c, ns.FONT, 8), T .. "%.1f", a) end },
    { "7 picture in text + timer", function(c, a)
        timer(c, text(c, STANDARD_TEXT_FONT, 14), "|TInterface\\Buttons\\WHITE8X8:14:90:0:0:8:8:0:8:0:8:51:255:77|t%.1f", a) end },
    { "8 as in the addon", function(c, a)
        for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
            local b = ns.MakeBinding(side, curve(a))
            local t = ns.Paint(c, c, side)
            b:SetFontString(t)
            local d = C_DurationUtil.CreateDuration()
            d:SetTimeFromStart(GetTime(), 3600)
            b:SetDuration(d); b:Enable()
            c.text, c.binding = t, b
        end end },
    { "9 on a real buff of yours", function(c, a)
        local box = CreateFrame("AuraContainer", nil, c, "CustomAuraContainerTemplate")
        box:SetAllPoints()
        box:SetEditModePreviewEnabled(false)
        box:SetUnit("player")
        box:AddAuraSlot("lab", "HELPFUL", {
            candidateFilters = { maxDuration = 86400 },
            initializeFrame = function(b)
                b:SetSize(1, 1); b:SetPoint("CENTER", box, "CENTER"); b:EnableMouse(false)
                local ok, err = pcall(function()
                    b:SetDurationText(ns.Paint(b, box, "TOP"), { binding = ns.MakeBinding("TOP", curve(a)) })
                end)
                c.log.button = ok and "ok" or tostring(err)
            end }) end },
}

local function measure(cell)
    local log = cell.log
    local function add(name, fn)
        local ok, a, b, c, d = pcall(fn)
        if issecretvalue and issecretvalue(a) then log[name] = "secret"
        else log[name] = ok and strjoin(" ", tostringall(a, b, c, d)) or "error: " .. tostring(a) end
    end
    local t, b = cell.text, cell.binding
    if t then
        add("font", function() return t:GetFont() end)
        add("size", function() return t:GetStringWidth(), t:GetStringHeight() end)
        add("color", function() return t:GetTextColor() end)
        add("text", function() return t:GetText() end)
        add("visible", function() return t:IsVisible() end)
    end
    if b then
        add("canFormat", function() return b:CanFormatText(), b:CanUpdateFontString(), b:IsEnabled() end)
        add("formatted", function() return b:GetFormattedText() end)
    end
end

function ns.Lab()
    if panel then panel:SetShown(not panel:IsShown()) return end
    panel = CreateFrame("Frame", "HoTFlashLab", UIParent)
    panel:SetSize(560, 40 + #ROWS * (H + 10))
    panel:SetPoint("CENTER")
    panel:SetFrameStrata("DIALOG")
    panel:EnableMouse(true)
    local bg = panel:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.05, 0.06, 1)
    local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT")
    local cells = {}
    ns.db.lab = { build = strjoin(" ", tostringall(GetBuildInfo())) }
    for i, row in ipairs(ROWS) do
        local y = -30 - (i - 1) * (H + 10)
        local name = panel:CreateFontString(nil, "OVERLAY")
        name:SetFont(STANDARD_TEXT_FONT, 12, "")
        name:SetPoint("TOPLEFT", 12, y - 12)
        name:SetText(row[1])
        for n, alpha in ipairs({ 1, 0.3 }) do
            local cell = CreateFrame("Frame", nil, panel)
            cell:SetSize(W, H)
            cell:SetPoint("TOPLEFT", 210 + (n - 1) * (W + 20), y)
            local back = cell:CreateTexture(nil, "BACKGROUND")
            back:SetAllPoints()
            back:SetColorTexture(0.2, 0.2, 0.24, 1)
            cell.log = {}
            ns.db.lab[row[1] .. (n == 1 and " bright" or " dim")] = cell.log
            local ok, err = pcall(row[2], cell, alpha)
            cell.log.draw = ok and "ok" or tostring(err)
            if not ok then name:SetText(row[1] .. " |cffff5555(error)|r") end
            cells[#cells + 1] = cell
        end
    end
    ns.db.lab.errors = CopyTable(ns.Errors)
    C_Timer.After(1, function()
        for _, cell in ipairs(cells) do measure(cell) end
        ns.Say("measured. Press Print Screen now, then type /reload and write \"check\".")
    end)
end
