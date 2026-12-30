-- Options > AddOns > HoT Flash
local _, ns = ...

function ns.MakeOptions()
    local category, layout = Settings.RegisterVerticalLayoutCategory("HoT Flash")
    ns.category = category

    local function setting(key, name, changed)
        local s = Settings.RegisterAddOnSetting(category, "HoTFlash_" .. key, key, ns.db,
            type(ns.defaults[key]), name, ns.defaults[key])
        s:SetValueChangedCallback(changed)
        return s
    end
    local function tick(key, name, tip, changed)
        Settings.CreateCheckbox(category, setting(key, name, changed or ns.ShowHide), tip)
    end
    local function slider(key, name, low, high, unit, tip)
        local o = Settings.CreateSliderOptions(low, high, 1)
        o:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(v) return v .. unit end)
        Settings.CreateSlider(category, setting(key, name, ns.Rebuild), o, tip)
    end

    tick("target", "Glow on Target and Focus", "Your target's frame and your focus frame glow while your HoT is on them.")
    tick("party", "Glow on Party", "Party frames glow while your HoT is on that person.")
    tick("raid", "Glow on Raid", "Raid frames glow while your HoT is on that person.")
    tick("player", "Glow on Yourself", "Your own frame glows while your HoT is on you.")
    slider("seconds", "Start Pulsing At", 3, 12, " sec", "The glow is steady until this many seconds are left. Then it pulses, faster and faster.")
    slider("size", "Glow Size", 4, 14, "", "How far the glow reaches in from the edge of the frame.")
    tick("icons", "Show HoT Icons", "Shows an icon for each of your HoTs in the bottom right corner of the frame, with the seconds left above it.", ns.Rebuild)
    slider("iconSize", "HoT Icon Size", 12, 30, "", "Icons on raid frames are a bit smaller than this.")
    layout:AddInitializer(CreateSettingsButtonInitializer("Example", "Test the Glow", ns.Test,
        "Shows the glow with a made-up HoT on the frames you can see now. Also: /hf test", true))

    layout:AddInitializer(CreateSettingsButtonInitializer("Demo Mode", "Start or Stop", ns.ToggleDemo,
        "Shows a pretend party and raid with pretend HoTs, and the glow on your real frames. Stops when a fight starts. Also: /hf demo", true))

    Settings.RegisterAddOnCategory(category)
end
