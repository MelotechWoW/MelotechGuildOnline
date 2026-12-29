local addonName, ns = ...
ns.version = C_AddOns.GetAddOnMetadata(addonName, "Version")

local db, roster
local corners = { "Top left", "Top right", "Bottom left", "Bottom right" }
local controls = {
    { "enabled", "Enabled", true, "Show the roster. Use /melotechguildonline to toggle gamepad focus." },
    "Header",
    { "showTabard", "Show guild tabard", true, "Show your guild shield in the roster header." },
    { "showGuildName", "Show guild name", true, "Show your guild name in the roster header." },
    { "showOnlineCount", "Show online count", true, "Show the number of guild members online in brackets." },
    "Members",
    { "showFullNames", "Show full names", false, "Include last names." },
    { "showZone", "Show zone", false, "Show each member's current zone after their name." },
    { "showNotes", "Show notes", false, "Display public notes in the roster." },
    { "showOfficerNotes", "Show officer notes", true, "Display officer notes when permitted." },
    { "streamerMode", "Streamer mode", false, "Hide notes in the roster and member info and use full names." },
    "Panel",
    { "boxWidth", "Minimum width", 272, "Allow room for names and notes.", 70, 700 },
    { "boxHeight", "Minimum height", 57, "The roster expands as members come online.", 20, 400 },
    { "transparency", "Background transparency (%)", 43, "Adjust the roster background.", 0, 100 },
    { "growFrom", "Grow from", 4, "Keep this corner fixed as the roster changes size.", 1, #corners, corners },
    "Font",
    { "fontSize", "Font size", 13, "Set member text size.", 9, 24 },
}

function ns.IsEnabled()
    return db ~= nil and db.enabled
end

local function apply(key)
    if db.enabled then
        if not roster then roster = ns.CreateRoster(db) end
        if key == "enabled" then roster.Start() else roster.Style(key) end
    elseif roster and key == "enabled" then
        roster.Stop()
    end
end

local function addControl(category, spec)
    local key, label, default, tip, low, high, labels = unpack(spec)
    local numeric = low ~= nil
    if type(db[key]) ~= type(default) or (numeric and (db[key] < low or db[key] > high or db[key] % 1 ~= 0)) then
        db[key] = default
    end
    if labels then
        -- Keep choices inline so gamepad navigation stays on the settings row.
        local setting = Settings.RegisterAddOnSetting(category, addonName .. "_" .. key,
            key, db, Settings.VarType.Number, label, default)
        local previous = db[key]
        setting:SetValueChangedCallback(function(_, value)
            if type(value) ~= "number" or value % 1 ~= 0 or value < low or value > high then
                db[key] = previous
                return
            end
            if value == previous then return end
            if key == "growFrom" and not db.enabled then
                db.previousCorner = db.previousCorner or previous
            end
            previous = value
            apply(key)
        end)
        local options = Settings.CreateSliderOptions(low, high, 1)
        options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
            return labels[value] or ""
        end)
        Settings.CreateSlider(category, setting, options, tip)
        return
    end

    local function get() return db[key] end
    local function set(value)
        if type(value) ~= type(default) or db[key] == value then return end
        if numeric and (value % 1 ~= 0 or value < low or value > high) then return end
        db[key] = value
        apply(key)
    end
    local setting = Settings.RegisterProxySetting(category, addonName .. "_" .. key,
        numeric and Settings.VarType.Number or Settings.VarType.Boolean, label, default, get, set)
    if numeric then
        local options = Settings.CreateSliderOptions(low, high, 1)
        options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, tostring)
        Settings.CreateSlider(category, setting, options, tip)
    else
        Settings.CreateCheckbox(category, setting, tip)
    end
end

local macroName = "Guild Online"
local command = "/melotechguildonline"
local macroIcon = "Interface\\AddOns\\" .. addonName .. "\\GuildOnline.tga"
-- Recognize the original tabard shortcut without editing existing macros.
local iconName = "INV_Shirt_GuildTabard_01"
local iconPath = "Interface\\Icons\\" .. iconName
local iconID = GetFileIDFromPath and GetFileIDFromPath(iconPath .. ".blp")
local function macroTexture()
    if GetFileIDFromPath then
        local id = GetFileIDFromPath(macroIcon)
        if not id or id == 0 then
            local stem = macroIcon:gsub("%.tga$", "")
            id = GetFileIDFromPath(stem)
        end
        if type(id) == "number" and id ~= 0 then return id end
    end
    return macroIcon
end

local function matchesIcon(icon)
    -- Older path-based creations can have no stored texture. The caller
    -- still requires a unique account macro with the exact name and body.
    if icon == nil or icon == 0 or icon == "" or icon == macroTexture() then return true end
    if icon == iconName or icon == iconPath or (iconID and icon == iconID) then return true end
    if icon ~= nil and icon == db.createdMacroIcon then return true end
    if type(icon) ~= "string" then return false end
    local path = icon:lower():gsub("/", "\\"):gsub("%.tga$", ""):gsub("^interface\\icons\\", "")
    return path == macroIcon:lower():gsub("%.tga$", "")
end

local function matchesBody(index)
    local body = GetMacroBody(index)
    return type(body) == "string" and body:match("^%s*(.-)%s*$") == command
end

-- Check both macro scopes by name and recheck on click
-- because macro indices can change after any edit.
local function macroState()
    local account, character = GetNumMacros()
    local limit = Constants.MacroConsts.MAX_ACCOUNT_MACROS
    local match
    for slot = 1, account + character do
        local index = slot <= account and slot or limit + slot - account
        local name, icon = GetMacroInfo(index)
        if name and name:lower() == macroName:lower() then
            if match or index > limit or name ~= macroName or not matchesBody(index)
                or not matchesIcon(icon) then
                return "Name in Use"
            end
            match = index
        end
    end
    if match then return "Remove Macro", match end
    if account >= limit then return "Macros Full" end
    return "Create Macro"
end

local function macroLabel()
    local label = macroState()
    return label
end

local function updateMacroButton(button)
    local label = macroLabel()
    if button:GetText() == label then return end
    button:SetText(label)
    -- Rebuild only the visible tooltip owned by this button, keeping its anchor.
    if SettingsTooltip and SettingsTooltip:IsShown() and SettingsTooltip:GetOwner() == button
        and button.tooltipFunc then
        SettingsTooltip:ClearLines()
        button.tooltipFunc()
        SettingsTooltip:Show()
    end
end

local function toggleMacro(button)
    local label, index = macroState()
    if button:GetText() ~= label then
        updateMacroButton(button)
        return
    end
    if InCombatLockdown() then
        UIErrorsFrame:AddMessage("Leave combat to change macros.", 1, .3, .2)
        return
    end
    if index then
        DeleteMacro(index)
        db.createdMacroIcon = nil
    elseif label == "Create Macro" then
        CreateMacro(macroName, macroTexture(), command, false)
        -- The account list can be sorted and the client may substitute an icon.
        -- Capture only the new account entry after the conflict-free preflight.
        db.createdMacroIcon = nil
        for slot = 1, GetNumMacros() do
            local name, icon = GetMacroInfo(slot)
            if name == macroName and matchesBody(slot) then
                if type(icon) == "number" or type(icon) == "string" then
                    db.createdMacroIcon = icon
                end
                break
            end
        end
    else
        local message = label == "Name in Use" and "A different macro already uses the name Guild Online."
            or "Free an account macro slot first."
        UIErrorsFrame:AddMessage(message, 1, .3, .2)
        return
    end
    updateMacroButton(button)
end

local function addMacroButton(category)
    local header = "|T" .. macroIcon .. ":24:24|t  " .. macroName .. "\n\n"
    local function tip()
        if macroLabel() == "Remove Macro" then
            return header .. "Deletes the Guild Online macro for all characters on this account.\n\n"
                .. "The addon and your settings stay in place. You can recreate the macro here at any time."
        end
        return header .. "Bind the Guild Online macro to a gamepad button to focus the guild panel.\n\n"
            .. "Prefer to make your own macro? Put this command on a line by itself.\n\n" .. command
    end
    local row = CreateSettingsButtonInitializer("", macroLabel, toggleMacro, tip,
        false, nil, updateMacroButton, "UPDATE_MACROS")
    Settings.RegisterInitializer(category, row)

    -- Blizzard's plain label row has no input scripts. Restore its defaults on reuse.
    local help = Settings.CreateElementInitializer("SettingsAddOnDisabledLabelTemplate", {})
    function help:InitFrame(frame)
        frame.Text:SetFontObject(GameFontHighlight)
        frame.Text:SetText("Manage the macro that focuses the guild panel from a gamepad button or action bar.")
    end
    function help:Resetter(frame)
        frame.Text:SetFontObject(GameFontRed)
        frame.Text:SetText(ADDON_DISABLED)
    end
    Settings.RegisterInitializer(category, help)
end

-- Local textures can get a different negative file ID each session.
-- Only refresh the exact account shortcut we recorded at creation.
local function refreshMacroIcon(self, event)
    self:UnregisterEvent(event)
    self:SetScript("OnEvent", nil)
    if not db.enabled or InCombatLockdown() then return end
    local _, index = macroState()
    if not index then return end
    local _, icon = GetMacroInfo(index)
    if icon ~= db.createdMacroIcon then return end
    local current = macroTexture()
    if type(current) ~= "number" or current == icon then return end
    EditMacro(index, nil, current, nil)
    local _, applied = GetMacroInfo(index)
    if applied == current then db.createdMacroIcon = current end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, _, name)
    if name ~= addonName then return end
    self:UnregisterEvent("ADDON_LOADED")
    self:SetScript("OnEvent", nil)
    if type(MelotechGuildOnlineDB) ~= "table" then MelotechGuildOnlineDB = {} end
    db = MelotechGuildOnlineDB
    db.blockedCall = nil
    db.dropdownProbe = nil
    -- Older offsets were always relative to the right edge.
    if db.growFrom == nil then db.growFrom = db.growUp == false and 2 or 4 end
    db.growUp = nil
    local root = Settings.RegisterVerticalLayoutCategory("Melotech Guild Online")
    local button = CreateSecureDelegate and CreateSecureDelegate(CreateSettingsButtonInitializer)
        or CreateSettingsButtonInitializer
    local function section(title)
        local page = Settings.RegisterVerticalLayoutSubcategory(root, title)
        local function open()
            if InCombatLockdown() then return end
            if C_SettingsUtil and C_SettingsUtil.OpenSettingsPanel and securecallfunction then
                securecallfunction(C_SettingsUtil.OpenSettingsPanel, page:GetID())
            end
        end
        Settings.RegisterInitializer(root, button(title, OPEN or "Open", open, nil, false))
        return page
    end
    local page = root
    for _, spec in ipairs(controls) do
        if type(spec) == "string" then
            page = section(spec)
        else
            addControl(page, spec)
        end
    end
    addMacroButton(section("Macro"))
    Settings.RegisterAddOnCategory(root)

    SLASH_MELOTECHGUILDONLINE1 = command
    SlashCmdList.MELOTECHGUILDONLINE = function()
        if db.enabled and roster then roster.actions.Toggle() end
    end
    apply("enabled")
    if db.enabled and type(db.createdMacroIcon) == "number" and db.createdMacroIcon < 0 then
        self:SetScript("OnEvent", refreshMacroIcon)
        self:RegisterEvent("PLAYER_LOGIN")
    end
end)
