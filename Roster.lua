local _, ns = ...

local function clean(value)
    if issecretvalue(value) or type(value) ~= "string" then return "" end
    return (value:gsub("[\r\n]+", " "):gsub("|", "||"))
end

ns.CleanText = clean

local function compare(a, b)
    if a.inParty ~= b.inParty then return a.inParty end
    if a.inParty and a.partyOrder ~= b.partyOrder then return a.partyOrder < b.partyOrder end
    if a.level ~= b.level then return (a.level or 0) > (b.level or 0) end
    return a.sortName < b.sortName
end

function ns.CreateRoster(appearance)
    local frame = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    frame:Hide()
    local module = { frame = frame, db = appearance, indices = {} }
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetBackdrop({
        bgFile = [[Interface\Buttons\WHITE8X8]],
        edgeFile = [[Interface\Tooltips\UI-Tooltip-Border]],
        edgeSize = 9, insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    frame:SetBackdropBorderColor(.55, .48, .36)
    local anchors = { "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }
    local function place()
        local anchor = anchors[appearance.previousCorner] or anchors[appearance.growFrom]
        local x = anchor:find("LEFT") and 30 or -30
        local y = anchor:find("BOTTOM") and 100 or -100
        frame:ClearAllPoints()
        frame:SetPoint(anchor, UIParent, anchor, appearance.x or x, appearance.y or y)
    end
    local function savePosition()
        local anchor = anchors[appearance.growFrom]
        appearance.x = anchor:find("LEFT") and (frame:GetLeft() - UIParent:GetLeft())
            or (frame:GetRight() - UIParent:GetRight())
        appearance.y = anchor:find("BOTTOM") and (frame:GetBottom() - UIParent:GetBottom())
            or (frame:GetTop() - UIParent:GetTop())
        appearance.previousCorner = nil
        place()
    end
    local moving
    local function startDrag()
        if InCombatLockdown() then return end
        moving = true
        frame:StartMoving()
    end
    local function stopDrag()
        if not moving then return end
        moving = nil
        frame:StopMovingOrSizing()
        savePosition()
    end
    frame:SetScript("OnDragStart", startDrag)
    frame:SetScript("OnDragStop", stopDrag)
    local status
    local heading = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")

    heading:SetWordWrap(false)
    local guildName = ""

    -- Scale the native Communities artwork together, keeping the class icon centerline.
    local shieldWidth = 24
    local shieldScale = shieldWidth / 52
    local shield, emblem, border
    local function refreshHeader()
        local name = appearance.showGuildName and IsInGuild() and clean(GetGuildInfo("player")) or ""
        local changed = name ~= guildName
        guildName = name
        local info = appearance.showTabard and IsInGuild() and SetLargeGuildTabardTextures
            and C_GuildInfo.GetGuildTabardInfo and C_GuildInfo.GetGuildTabardInfo("player")
        if info and (not info.emblemFileID or info.emblemFileID == 0) then info = nil end
        if info and not shield then
            shield = frame:CreateTexture(nil, "ARTWORK")
            shield:SetAtlas("communities-guildbanner-background")
            shield:SetSize(shieldWidth, 51 * shieldScale)
            emblem = frame:CreateTexture(nil, "OVERLAY")
            emblem:SetSize(36 * shieldScale, 42 * shieldScale)
            emblem:SetPoint("CENTER", shield, "TOP", 0, -20 * shieldScale)
            border = frame:CreateTexture(nil, "OVERLAY", nil, 1)
            border:SetAtlas("communities-guildbanner-border")
            border:SetAllPoints(shield)
        end
        if not shield then return changed end
        changed = changed or shield:IsShown() ~= (not not info)
        if info then SetLargeGuildTabardTextures("player", emblem, shield, border, info) end
        shield:SetShown(not not info)
        emblem:SetShown(not not info)
        border:SetShown(not not info)
        return changed
    end

    local partyBackground = frame:CreateTexture(nil, "BACKGROUND")
    partyBackground:SetColorTexture(.24,.16,.07,.72)
    partyBackground:Hide()
    local partyRule = frame:CreateTexture(nil, "BORDER")
    partyRule:SetColorTexture(.67,.49,.25,1)
    partyRule:SetHeight(1)
    partyRule:Hide()
    module.partyBackground,module.partyRule=partyBackground,partyRule

    local members = {}
    local rows = {}
    module.rows = rows
    local offset = 0
    local maxRows = 10

    local function CreateRow()
        local row = CreateFrame("Button", nil, frame)
        row:RegisterForClicks("LeftButtonUp","RightButtonUp")
        row:SetHighlightTexture([[Interface\QuestFrame\UI-QuestTitleHighlight]])
        row.contextHighlight=row:CreateTexture(nil,"BACKGROUND")
        row.contextHighlight:SetAllPoints(); row.contextHighlight:SetColorTexture(.46,.31,.11,.55); row.contextHighlight:Hide()
        row.contextMark=row:CreateTexture(nil,"BORDER")
        row.contextMark:SetWidth(2); row.contextMark:SetPoint("TOPLEFT",-4,0); row.contextMark:SetPoint("BOTTOMLEFT",-4,0)
        row.contextMark:SetColorTexture(.95,.72,.30,1); row.contextMark:Hide()
        row:SetScript("OnClick",function(self,button)
            module.actions.Select(self)
        end)
        row:RegisterForDrag("LeftButton")
        row:SetScript("OnDragStart",startDrag)
        row:SetScript("OnDragStop",stopDrag)
        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        row.zone = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.zone:SetTextColor(0.55, 0.55, 0.55)
        row.zone:SetJustifyH("LEFT")
        row.zone:SetWordWrap(false)
        row.zone:SetPoint("LEFT", row.name, "RIGHT", 7, 0)
        row.zone:Hide()

        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetTexture([[Interface\Glues\CharacterCreate\UI-CharacterCreate-Classes]])
        row.icon:SetPoint("LEFT")
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 7, 0)
        row.note = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.note:SetTextColor(0.55, 0.55, 0.55)
        row.note:SetWordWrap(false)
        row.note:SetJustifyH("LEFT")
        row.note:SetPoint("LEFT", row.name, "RIGHT", 7, 0)
        row.publicNote = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.publicNote:SetTextColor(0.55, 0.55, 0.55)
        row.publicNote:SetWordWrap(false)
        row.publicNote:SetJustifyH("LEFT")
        row.level = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.level:SetPoint("RIGHT")
        row.level:SetJustifyH("RIGHT")
        return row
    end

    function module.ShowOfficerNotes()
        if not appearance.showOfficerNotes then return false end
        local canView = C_GuildInfo.CanViewOfficerNote or CanViewOfficerNote
        local allowed = canView and canView()
        return not issecretvalue(allowed) and allowed == true
    end

    local function RenderRoster()
        module.actions.BeforeRender()
        local showNotes = appearance.showNotes
        local showOfficerNotes = module.ShowOfficerNotes()
        local count = #members
        local visible = math.min(count, maxRows)
        offset = Clamp(offset, 0, math.max(0, count - maxRows))
        local title = status or guildName
        if not status and appearance.showOnlineCount then
            title = guildName .. (guildName == "" and "[" or " [") .. count .. "]"
        end
        heading:SetText(title)
        heading:SetShown(title ~= "")

        local rowHeight = appearance.fontSize + 8
        local hasShield = shield and shield:IsShown()
        local hasHeader = hasShield or title ~= ""
        -- Each row already adds 3 units above and below its icon, matching the 10-unit side inset.
        local headerHeight = hasShield and 35 or (hasHeader and 25 or 7)
        local contentHeight = headerHeight + 7 + visible * rowHeight
        local panelHeight = math.max(appearance.boxHeight, contentHeight)
        local extra = panelHeight - contentHeight
        local topPadding = not hasHeader and extra / 2 or (appearance.growFrom >= 3 and extra or 0)
        local iconSize = appearance.fontSize + 2
        local countInset = hasShield and iconSize + 7 or 0
        heading:ClearAllPoints()
        if hasShield then
            shield:ClearAllPoints()
            shield:SetPoint("TOPLEFT", frame, "TOPLEFT", 10 + (iconSize - shieldWidth) / 2, -7 - topPadding)
            -- Align the text with the visual center of the shield above its pointed tip.
            heading:SetPoint("LEFT", shield, "CENTER", iconSize / 2 + 7, 2)
        else
            heading:SetPoint("LEFT", frame, "TOPLEFT", 10, -15 - topPadding)
        end
        local width = hasHeader and heading:GetStringWidth() + countInset or 0
        local widestDetails, widestLevel = 0, 0
        local widestZone = 0
        local widestName, widestNote, widestOfficerNote = 0, 0, 0
        local firstPartyRow, lastPartyRow, lastPartyIndex
        local fontFile, _, flags = GameFontHighlight:GetFont()
        for index = 1, visible do
            local member = members[offset + index]
            local row = rows[index] or CreateRow()
            rows[index] = row
            row.member=member
            -- All labels share the same font. Check the live row before restyling it.
            local currentFile, currentSize, currentFlags = row.name:GetFont()
            if currentFile ~= fontFile or currentSize ~= appearance.fontSize or currentFlags ~= flags then
                row.name:SetFont(fontFile, appearance.fontSize, flags)
                row.zone:SetFont(fontFile, appearance.fontSize, flags)
                row.note:SetFont(fontFile, appearance.fontSize, flags)
                row.publicNote:SetFont(fontFile, appearance.fontSize, flags)
                row.level:SetFont(fontFile, appearance.fontSize, flags)
            end
            row.level:SetText(member.level or "")
            row.level:SetPoint("RIGHT", row, "RIGHT", 0, 0)
            if member.inParty then
                firstPartyRow = firstPartyRow or row
                lastPartyRow = row
                lastPartyIndex = offset + index
            end
            widestLevel = math.max(widestLevel, row.level:GetStringWidth())
            row.name:SetText(appearance.showFullNames and member.fullName or member.name)
            if member.zone ~= "" then
                row.zone:SetText(member.zone)
                widestZone = math.max(widestZone, math.ceil(row.zone:GetUnboundedStringWidth()))
                row.zone:Show()
            elseif row.zone:IsShown() then
                row.zone:Hide()
            end
            row.note:SetText(showOfficerNotes and member.note or "")
            row.publicNote:SetText(showNotes and member.publicNote or "")
            local officerWidth = showOfficerNotes and member.note ~= "" and math.min(math.ceil(row.note:GetUnboundedStringWidth()), 360) or 0
            local noteWidth = showNotes and member.publicNote ~= "" and math.min(math.ceil(row.publicNote:GetUnboundedStringWidth()), 360) or 0
            row.note:SetShown(officerWidth > 0)
            row.publicNote:SetShown(noteWidth > 0)
            widestName = math.max(widestName, math.ceil(row.name:GetUnboundedStringWidth()))
            widestNote = math.max(widestNote, noteWidth)
            widestOfficerNote = math.max(widestOfficerNote, officerWidth)
            local coords = member.classFile and CLASS_ICON_TCOORDS[member.classFile]
            row.icon:SetSize(iconSize, iconSize)
            if coords then
                row.icon:SetTexCoord(unpack(coords))
            end
            row.icon:SetShown(coords ~= nil)

            row:SetHeight(rowHeight)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -headerHeight - topPadding - (index - 1) * rowHeight)
            row:Show()
        end
        for index = visible + 1, #rows do
            rows[index].member=nil
            rows[index]:Hide()
        end

        widestDetails = appearance.fontSize + 2 + 7 + widestName
        if widestZone > 0 then widestDetails = widestDetails + 7 + widestZone end
        local noteX = widestDetails + 7
        if widestNote > 0 then widestDetails = widestDetails + 7 + widestNote end
        local officerX = widestDetails + 7
        if widestOfficerNote > 0 then widestDetails = widestDetails + 7 + widestOfficerNote end
        if widestLevel > 0 then
            widestDetails = widestDetails + 16 + widestLevel
        end
        width = math.max(width, widestDetails)
        local panelWidth = math.max(appearance.boxWidth, math.ceil(width) + 20)
        frame:SetSize(panelWidth, panelHeight)
        for index = 1, visible do
            local row = rows[index]
            row:SetWidth(panelWidth - 20)
            row.name:SetWidth(math.max(1, widestName))
            if widestZone > 0 then row.zone:SetWidth(widestZone) end
            row.publicNote:ClearAllPoints(); row.publicNote:SetPoint("LEFT",row,"LEFT",noteX,0)
            row.publicNote:SetWidth(math.max(1,widestNote))
            row.note:ClearAllPoints(); row.note:SetPoint("LEFT",row,"LEFT",officerX,0)
            row.note:SetWidth(math.max(1,widestOfficerNote))
        end
        partyBackground:ClearAllPoints()
        partyRule:ClearAllPoints()
        if firstPartyRow then
            partyBackground:SetPoint("TOPLEFT", firstPartyRow, "TOPLEFT", -4, 0)
            partyBackground:SetPoint("BOTTOMRIGHT", lastPartyRow, "BOTTOMRIGHT", 4, 0)
            partyRule:SetPoint("BOTTOMLEFT", lastPartyRow, "BOTTOMLEFT", -4, 0)
            partyRule:SetPoint("BOTTOMRIGHT", lastPartyRow, "BOTTOMRIGHT", 4, 0)
        end
        partyBackground:SetShown(firstPartyRow ~= nil)
        local nextMember=lastPartyIndex and members[lastPartyIndex+1]
        partyRule:SetShown(firstPartyRow ~= nil and not (nextMember and nextMember.inParty))
        frame:EnableMouseWheel(count > maxRows)
        module.actions.Refresh()
    end

    local function GetPartyGUIDs()
        local guids = {}
        if IsInGroup() and not IsInRaid() then
            local playerGUID = UnitGUID("player")
            if not issecretvalue(playerGUID) and playerGUID then
                guids[playerGUID] = 0
            end
            for index = 1, GetNumSubgroupMembers() do
                local guid = UnitGUID("party" .. index)
                if not issecretvalue(guid) and guid then
                    guids[guid] = index
                end
            end
        end
        return guids
    end

    local pending, retry, resetOffset, guildDirty
    local nextRequest = 0
    local function request()
        if not appearance.enabled or not IsInGuild() then return end
        local now = GetTime()
        if now >= nextRequest then
            nextRequest = now + 10
            C_GuildInfo.GuildRoster()
        end
    end
    local cache, spare, nextIndices = {}, {}, {}
    local function clearRoster(message)
        wipe(cache)
        wipe(spare)
        wipe(module.indices)
        wipe(nextIndices)
        wipe(members)
        status, offset = message, 0
        RenderRoster()
    end

    local incomplete

    -- Party changes affect order and highlighting, not guild membership.
    local function refreshParty(force)
        local party = GetPartyGUIDs()
        local count = 0
        for _, member in ipairs(members) do
            local order = member.guid and party[member.guid]
            if order ~= member.partyOrder then
                member.partyOrder = order
                force = true
            end
            if order then count = count + 1 end
        end
        if not force then
            -- Leadership can change without changing the party order.
            module.actions.RefreshOpen()
            return
        end
        for _, member in ipairs(members) do
            member.inParty = count >= 2 and member.partyOrder ~= nil
        end
        table.sort(members, compare)
        RenderRoster()
    end

    -- PLAYER_LEVEL_UP can precede both UnitLevel and the guild roster refresh.
    local pendingLevel
    local function playerLevel()
        local level = UnitLevel("player")
        if issecretvalue(level) or not level or level < 1 then return pendingLevel end
        if pendingLevel and level < pendingLevel then return pendingLevel end
        pendingLevel = nil
        return level
    end

    function module.MemberLevel(guid, fallback)
        if issecretvalue(fallback) then fallback = nil end
        if issecretvalue(guid) or not guid then return fallback end
        local player = UnitGUID("player")
        if not issecretvalue(player) and player == guid then return playerLevel() or fallback end
        return fallback
    end

    local lastOfficerAccess
    local function update(force)
        if not IsInGuild() then
            if retry then retry:Cancel(); retry = nil end
            clearRoster("Not in a guild")
            return
        end
        incomplete = false
        local total = GetNumGuildMembers()
        if issecretvalue(total) or type(total) ~= "number" or total == 0 then
            if #members == 0 then clearRoster("Loading guild roster...")
            elseif force or (lastOfficerAccess and not module.ShowOfficerNotes()) then RenderRoster() end
            if not retry then
                retry = C_Timer.NewTimer(10, function()
                    retry = nil
                    request()
                    update(false)
                end)
            end
            return
        end
        if retry then retry:Cancel(); retry = nil end
        local player = UnitGUID("player")
        if issecretvalue(player) then player = nil end
        local officerAccess = module.ShowOfficerNotes()
        local count, changed = 0, force or status ~= nil
        wipe(spare)
        wipe(nextIndices)
        for i = 1, total do
            local name, _, _, level, _, zone, public, officer, online, _, class,
                _, _, mobile, _, _, guid = GetGuildRosterInfo(i)
            if issecretvalue(name) or issecretvalue(online) then
                incomplete = true
                if force or (lastOfficerAccess and not officerAccess) then RenderRoster() end
                return
            end
            if type(name) == "string" and online and (issecretvalue(mobile) or not mobile) then
                if issecretvalue(guid) then guid = nil end
                if issecretvalue(level) then level = nil end
                if player and guid == player then level = playerLevel() or level end
                if issecretvalue(class) then class = nil end
                if not appearance.showZone or issecretvalue(zone) then zone = nil end
                if not appearance.showNotes or issecretvalue(public) then public = nil end
                if not officerAccess or issecretvalue(officer) then officer = nil end
                count = count + 1
                local member = cache[name]
                if not member or member.guid ~= guid or member.level ~= level or member.classFile ~= class
                    or member.rawZone ~= zone or member.rawPublic ~= public or member.rawOfficer ~= officer then
                    changed = true
                    member = {
                        actionName = name, fullName = clean(name), sortName = name:lower(),
                        name = clean(name:match("^[^%s%-]+") or name),
                        guid = guid, level = level, classFile = class,
                        rawZone = zone, zone = clean(zone),
                        rawPublic = public, rawOfficer = officer, publicNote = clean(public), note = clean(officer),
                    }
                end
                spare[name] = member
                nextIndices[name] = i
            end
        end
        lastOfficerAccess = officerAccess
        cache, spare = spare, cache
        module.indices, nextIndices = nextIndices, module.indices
        wipe(spare)
        if not changed and count == #members then
            refreshParty(false)
            return
        end
        status = nil
        wipe(members)
        for _, member in pairs(cache) do
            members[#members + 1] = member
        end
        refreshParty(true)
    end

    frame:SetScript("OnMouseWheel", function(_, delta)
        offset = offset + (delta > 0 and -1 or 1)
        RenderRoster()
    end)

    ns.SetupGuildActions(module)
    function module.Style(key)
        if not key or key == "showTabard" or key == "showGuildName" then refreshHeader() end
        frame:SetBackdropColor(.04, .035, .025, 1 - appearance.transparency / 100)
        if key == "growFrom" then savePosition() end
        if key == "showZone" or key == "showNotes" or key == "showOfficerNotes" then
            -- Keep the current member selected while the same roster is refreshed.
            update(true)
        else
            RenderRoster()
        end
    end

    local function flush()
        pending = nil
        local full, reset = guildDirty, resetOffset
        guildDirty, resetOffset = false, false
        if full or status or incomplete or retry or not IsInGuild() or module.ShowOfficerNotes() ~= lastOfficerAccess then
            update(reset)
        else
            refreshParty(reset)
        end
    end
    local function onEvent(_, event, value)
        if event == "PLAYER_LEVEL_UP" then
            local level = value
            if issecretvalue(level) or type(level) ~= "number" or level < 1 then return end
            pendingLevel = level
            local player = UnitGUID("player")
            if issecretvalue(player) or not player then return end
            for _, member in ipairs(members) do
                if member.guid == player then
                    if member.level ~= level then
                        member.level = level
                        table.sort(members, compare)
                        RenderRoster()
                    end
                    break
                end
            end
            return
        end
        local clubID = value
        if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
            module.actions.Combat(event == "PLAYER_REGEN_DISABLED")
            if event == "PLAYER_REGEN_ENABLED" and incomplete then update(true) end
            return
        end
        if event:match("^CLUB_MEMBER") and C_Club and C_Club.GetGuildClubId then
            local guildID = C_Club.GetGuildClubId()
            if not issecretvalue(clubID) and not issecretvalue(guildID)
                and clubID and guildID and clubID ~= guildID then return end
        end
        if event == "PLAYER_GUILD_UPDATE" or event == "PLAYER_ENTERING_WORLD"
            or (event == "GUILD_ROSTER_UPDATE" and ((appearance.showGuildName and guildName == "")
                or (appearance.showTabard and (not shield or not shield:IsShown())))) then
            if refreshHeader() then RenderRoster() end
        end
        if event == "PLAYER_GUILD_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
            if event == "PLAYER_GUILD_UPDATE" then clearRoster("Loading guild roster...") end
            request()
        end
        if event == "GROUP_ROSTER_UPDATE" then
            if offset ~= 0 then offset, resetOffset = 0, true end
        else
            guildDirty = true
        end
        if not pending then pending = C_Timer.NewTimer(.08, flush) end
    end

    function module.Start()
        if type(appearance.x) ~= "number" or type(appearance.y) ~= "number" then
            appearance.x, appearance.y = nil, nil
        end
        place()
        status = "Loading guild roster..."
        module.Style()
        frame:Show()
        frame:SetScript("OnEvent", onEvent)
        for _, event in ipairs({
            "PLAYER_LEVEL_UP", "PLAYER_ENTERING_WORLD", "PLAYER_GUILD_UPDATE", "GUILD_ROSTER_UPDATE",
            "GROUP_ROSTER_UPDATE", "CLUB_MEMBER_UPDATED", "CLUB_MEMBER_PRESENCE_UPDATED",
            "CLUB_MEMBER_ADDED", "CLUB_MEMBER_REMOVED", "CLUB_MEMBER_ROLE_UPDATED",
            "CLUB_MEMBERS_UPDATED", "CLUB_ADDED", "CLUB_REMOVED",
            "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
        }) do frame:RegisterEvent(event) end
        request()
        update(true)
        if appearance.previousCorner then savePosition() end
    end

    function module.Stop()
        stopDrag()
        frame:UnregisterAllEvents()
        resetOffset, incomplete, guildDirty = false, false, false
        frame:SetScript("OnEvent", nil)
        if pending then pending:Cancel(); pending = nil end
        if retry then retry:Cancel(); retry = nil end
        module.actions.Close()
        frame:Hide()
        clearRoster(nil)
    end
    return module
end
