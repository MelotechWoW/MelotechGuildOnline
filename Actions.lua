local _, ns = ...

function ns.SetupGuildActions(module)
    local frame=module.frame
    local actions={}
    module.actions=actions
    local menu,details,infoClip,selectedName,focusedName
    local menuWidth=160
    local gamepadReady=false
    local browsing, registered = false, false
    local selecting=false
    -- Registration can outlive focus when another window opens.
    local focused
    local function ownsRows()
        return browsing and (focused == frame or (focused ~= nil and focused == menu and selecting))
    end
    local quietFooters=setmetatable({},{__mode="k"})
    local function QuietFooter(footer)
        if not footer then return end
        if footer.Refresh and not quietFooters[footer] then
            quietFooters[footer]=true
            hooksecurefunc(footer,"Refresh",function() QuietFooter(footer) end)
        end
        if footer.inputLegend then footer.inputLegend:SetAlpha(0) end
    end
    local contextClick,contextInput
    local function BindContextKey()
        if not ownsRows() or not registered or not module.db.enabled or not contextClick or InCombatLockdown() then return end
        if contextClick:IsShown() then return end
        contextClick:Show()
        SecureHandlerExecute(contextInput,[[self:SetBindingClick(true,"PAD4","MelotechGuildOnlineContextClick")]])
    end
    local function ClearContextKey()
        if not contextClick or not contextClick:IsShown() then return end
        -- The secure state handler clears its own key on combat entry.
        -- Insecure callbacks never change protected bindings during combat.
        contextClick:Hide()
        if not InCombatLockdown() then SecureHandlerExecute(contextInput,[[self:ClearBindings()]]) end
    end
    local Text = ns.CleanText
    local function HighlightMember()
        for _,row in ipairs(module.rows) do
            local active=menu and menu:IsShown() and row:IsShown() and row.member and row.member.actionName==menu.memberName
            row.contextHighlight:SetShown(active and true or false)
            row.contextMark:SetShown(active and true or false)
        end
    end
    local function EnterSelection()
        if InCombatLockdown() or not menu or not menu:IsShown() then return end
        selecting=true
        BindContextKey()
    end
    local function LeaveSelection()
        if not menu or not menu:IsShown() then return end
        selecting=false; ClearContextKey()
    end
    local linkedRows=setmetatable({},{__mode="k"})
    local function LinkMembers()
        if InCombatLockdown() then return end
        local visible,owner={},nil
        for _,row in ipairs(module.rows) do
            if row:IsShown() and row.member then
                visible[#visible+1]=row
                if menu and row.member.actionName==menu.memberName then owner=row end
            end
        end
        if menu and menu:IsShown() and not owner then menu:Hide(); return end
        if menu and menu:IsShown() then
            if owner then
                local lift=owner==visible[#visible] and 12 or 0
                menu:ClearAllPoints(); menu:SetPoint("BOTTOMRIGHT",owner,"BOTTOMLEFT",-8,lift)
            end
        end
        if not focused then return end
        if menu and menu:IsShown() then
            for _,button in ipairs({menu.view,menu.group,menu.Close}) do
                SmartNavigation_AddJumpNavigationOverride(button,SMART_NAV_INPUT_DIRECTION.RIGHT,owner)
            end
        end
        for index,row in ipairs(visible) do
            SmartNavigation_AddJumpNavigationOverride(row,SMART_NAV_INPUT_DIRECTION.UP,visible[index-1] or row)
            SmartNavigation_AddJumpNavigationOverride(row,SMART_NAV_INPUT_DIRECTION.DOWN,visible[index+1] or row)
            if menu and menu:IsShown() then SmartNavigation_AddJumpNavigationOverride(row,SMART_NAV_INPUT_DIRECTION.LEFT,menu.view)
            else SmartNavigation_ClearJumpNavigationOverridesInDirection(row,SMART_NAV_INPUT_DIRECTION.LEFT) end
            if not linkedRows[row] then
                linkedRows[row]=true
                SmartNavigation_RegisterOutgoingDirNavCallback(row,SMART_NAV_INPUT_DIRECTION.LEFT,LeaveSelection)
            end
        end
    end
    local function Resolve(name)
        if not name or not IsInGuild() then return end
        local i=module.indices[name]
        if i then
            local full,rank,_,level,class,zone,note,officer,online,_,_,_,_,mobile,_,_,guid=GetGuildRosterInfo(i)
            if not issecretvalue(full) and full==name then
                return {name=full,rank=Text(rank),level=module.MemberLevel(guid, level),
                    class=Text(class),zone=Text(zone),note=module.db.showNotes and Text(note) or "",
                    officer=module.ShowOfficerNotes() and Text(officer) or "",
                    online=not issecretvalue(online) and online and not (not issecretvalue(mobile) and mobile),
                    guid=not issecretvalue(guid) and guid or nil}
            end
        end
    end
    local function GroupUnit(member)
        if not member or not member.guid then return end
        local units={"player"}
        local raid=IsInRaid()
        local count=raid and GetNumGroupMembers() or GetNumSubgroupMembers()
        for i=1,count do units[#units+1]=(raid and "raid" or "party")..i end
        for _,unit in ipairs(units) do
            local guid=UnitGUID(unit)
            if not issecretvalue(guid) and guid and guid==member.guid then return unit end
        end
    end
    local function PartyMemberName(member)
        local unit=GroupUnit(member)
        if not unit or unit=="player" then return end
        -- Resolve the live party/raid unit by GUID, then use its native name.
        -- Guild display names/notes are never used as removal identifiers.
        if GetUnitName then
            local name=GetUnitName(unit,true)
            if not issecretvalue(name) and type(name)=="string" and name~="" then return name end
        end
        local name,realm
        if UnitFullName then name,realm=UnitFullName(unit) else name,realm=UnitName(unit) end
        if issecretvalue(name) or type(name)~="string" or name=="" then return end
        if not issecretvalue(realm) and type(realm)=="string" and realm~="" then return name.."-"..realm end
        return name
    end
    local function GroupAction(member)
        if not member then return nil,"Member is no longer in the guild." end
        if not member.guid then return nil,"Waiting for member information." end
        local unit=GroupUnit(member)
        if InCombatLockdown() then return nil,"Group actions are available outside combat." end
        if unit=="player" then
            if IsInGroup() then return "leave" end
            return nil
        end
        if unit then
            if (LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE)) or
                (C_PartyInfo and C_PartyInfo.ChallengeModeRestrictionsActive and C_PartyInfo.ChallengeModeRestrictionsActive()) then
                return "remove","This group does not allow direct removal."
            end
            local instance=IsInInstance and select(2,IsInInstance())
            if instance=="pvp" or instance=="arena" then return "remove","This group does not allow direct removal." end
            local allowed=(UnitIsGroupLeader and UnitIsGroupLeader("player")) or
                (UnitIsGroupAssistant and UnitIsGroupAssistant("player"))
            if allowed then return "remove" end
            return "remove","Only the group leader or an assistant can remove members."
        end
        if not member.online then return "invite","This member is offline." end
        if IsInGroup() and not IsInRaid() and not (UnitIsGroupLeader and UnitIsGroupLeader("player")) then
            local inviteType=GetDisplayedInviteType and GetDisplayedInviteType(member.guid)
            if inviteType=="SUGGEST_INVITE" or (not GetDisplayedInviteType and C_PartyInfo and C_PartyInfo.InviteUnit
                and not (UnitIsGroupAssistant and UnitIsGroupAssistant("player")) and not (C_PartyInfo.CanInvite and C_PartyInfo.CanInvite())) then
                if (LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE)) or
                    (C_PartyInfo and C_PartyInfo.ChallengeModeRestrictionsActive and C_PartyInfo.ChallengeModeRestrictionsActive()) then
                    return "suggest","This group does not allow invite suggestions."
                end
                if C_PartyInfo and C_PartyInfo.IsPartyFull and C_PartyInfo.IsPartyFull() then
                    return "suggest",ERR_GROUP_FULL or "The party is full."
                end
                return "suggest"
            end
        end
        local canInvite=C_PartyInfo and C_PartyInfo.CanInvite
        local allowed=canInvite and canInvite() or (not canInvite and (not IsInGroup() or
            (UnitIsGroupLeader and UnitIsGroupLeader("player")) or (UnitIsGroupAssistant and UnitIsGroupAssistant("player"))))
        if allowed then return "invite" end
        return "invite","You cannot invite members to this group."
    end
    local function Label(parent,text,x,y,width,size,color)
        local label=parent:CreateFontString(nil,"OVERLAY","GameFontHighlight")
        label:SetFont([[Fonts\FRIZQT__.TTF]],size or 12,"")
        label:SetPoint("TOPLEFT",x,y); label:SetWidth(width); label:SetJustifyH("LEFT")
        label:SetTextColor(unpack(color or {.94,.90,.80})); label:SetText(text)
        return label
    end
    local function Dialog(name,width,height)
        local dialog=CreateFrame("Frame",name,UIParent,"BackdropTemplate,DefaultDialogPanelTemplate,GamepadBaseDialogTemplate")
        dialog:SetSize(width,height); dialog:SetPoint("CENTER"); dialog:SetFrameStrata("DIALOG")
        dialog:SetToplevel(true)
        dialog:SetClampedToScreen(true); dialog:EnableMouse(true); dialog:Hide()
        dialog:SetBackdrop({bgFile=[[Interface\Buttons\WHITE8X8]],edgeFile=[[Interface\Tooltips\UI-Tooltip-Border]],edgeSize=8})
        dialog:SetBackdropColor(.025,.022,.018,1)
        dialog:SetBackdropBorderColor(.49,.39,.23,1)
        dialog.title=Label(dialog,"",12,-10,width-24,11,{1,.82,0})
        local function Button(text,y,callback)
            local button=CreateFrame("Button",nil,dialog)
            button:SetPoint("TOPLEFT",7,y); button:SetSize(width-14,22)
            local label=Label(button,"",7,-4,width-28,12)
            button.menuLabel=label
            button:SetFontString(label)
            button:SetHighlightTexture([[Interface\QuestFrame\UI-QuestTitleHighlight]])
            button:SetText(text)
            button:SetScript("OnClick",callback)
            return button
        end
        dialog.Close=Button("Cancel",-76,function() dialog:Hide() end)
        function dialog:SmartNavigationCloseHandler() self:Hide(); return true end
        local function PositionFooter()
            QuietFooter(dialog.gamepadFooter)
        end
        dialog:HookScript("OnShow",PositionFooter)
        hooksecurefunc(dialog,"FocusGamepad",PositionFooter)
        InputUtil.RegisterGamepadInit(dialog,function()
            GamepadBaseDialogMixin.InitGamepad(dialog)
            PositionFooter()
            if dialog:IsShown() and not InCombatLockdown() then GamepadMode.FrameControlsManager:FrameShown(dialog) end
        end)
        PositionFooter()
        UISpecialFrames[#UISpecialFrames+1]=name
        return dialog,Button
    end
    local function RefreshDetails()
        if not details or not details:IsShown() then return end
        local member=Resolve(details.memberName)
        if not member or not member.online then details:Hide(); return end
        details.summary:SetText((member.level and ("Level "..member.level.." ") or "")..member.class)
        details.location:SetText(member.zone~="" and member.zone or "Location unavailable")
        -- Only the read-only info frames resize. Leave the gamepad dialog and focus alone.
        local y=44
        local function Note(heading,label,text)
            local visible=text~=""
            heading:SetShown(visible)
            label:SetText(text)
            label:SetShown(visible)
            if not visible then return end
            heading:ClearAllPoints(); heading:SetPoint("TOPLEFT",12,-y)
            label:ClearAllPoints(); label:SetPoint("TOPLEFT",12,-y-14)
            y=y+14+math.ceil(label:GetStringHeight())+12
        end
        Note(details.noteHeading,details.note,member.note)
        Note(details.officerHeading,details.officer,member.officer)
        details:SetHeight(y+4)
        infoClip:SetSize(menuWidth,y+4)
    end
    local function ShowDetails(name)
        if InCombatLockdown() or not Resolve(name) then return end
        if not details then
            -- Read-only submenu: no second native dialog, footer or focus owner.
            infoClip=CreateFrame("Frame",nil,menu)
            infoClip:SetPoint("BOTTOMRIGHT",menu,"TOPRIGHT",0,0)
            infoClip:SetSize(menuWidth,150); infoClip:SetClipsChildren(true)
            infoClip:SetClampedToScreen(true); infoClip:EnableMouse(false); infoClip:Hide()
            details=CreateFrame("Frame",nil,infoClip,"BackdropTemplate")
            details:SetSize(menuWidth,150); details:SetFrameLevel(menu:GetFrameLevel()+10)
            details:EnableMouse(false); details:Hide()
            details:SetBackdrop({bgFile=[[Interface\Buttons\WHITE8X8]],edgeFile=[[Interface\Tooltips\UI-Tooltip-Border]],edgeSize=8})
            details:SetBackdropColor(.19,.135,.065,1); details:SetBackdropBorderColor(.55,.40,.21,1)
            details.title=Label(details,"",12,-10,222,11,{1,.82,0})
            details.title:Hide()
            module.memberDetails=details
            details.summary=Label(details,"",12,-10,222,11)
            details.location=Label(details,"",12,-26,222,10,{.72,.67,.56})
            details.noteHeading=Label(details,"Note",12,-64,222,9,{.72,.67,.56})
            details.note=Label(details,"",12,-78,222,12)
            details.officerHeading=Label(details,"Officer note",12,-104,222,9,{.72,.67,.56})
            details.officer=Label(details,"",12,-118,222,12)
            for _,label in ipairs({details.summary,details.location,details.noteHeading,details.note,details.officerHeading,details.officer}) do
                label:SetWidth(menuWidth-24)
            end
            local reveal=details:CreateAnimationGroup()
            details.reveal=reveal
            local fade=reveal:CreateAnimation("Alpha")
            fade:SetFromAlpha(0); fade:SetToAlpha(1); fade:SetDuration(.18); fade:SetSmoothing("OUT")
            local slide=reveal:CreateAnimation("Translation")
            slide:SetOffset(0,16); slide:SetDuration(.18); slide:SetSmoothing("OUT")
            local function Settle()
                details:ClearAllPoints(); details:SetPoint("BOTTOMRIGHT",infoClip,"BOTTOMRIGHT",0,0)
                details:SetAlpha(1)
            end
            reveal:SetScript("OnFinished",Settle); reveal:SetScript("OnStop",Settle)
            details:HookScript("OnHide",function()
                reveal:Stop(); details:SetAlpha(1); infoClip:Hide()
            end)
            module.infoClip=infoClip
        end
        details.memberName=name
        details.reveal:Stop()
        details:ClearAllPoints()
        details:SetPoint("BOTTOMRIGHT",infoClip,"BOTTOMRIGHT",0,-16)
        infoClip:Show(); details:Show(); RefreshDetails()
        details.reveal:Play()
    end
    local function RefreshMenu()
        if not menu or not menu:IsShown() then return end
        local member=Resolve(menu.memberName)
        if not member or not member.online then menu:Hide(); return end
        local kind,reason=GroupAction(member)
        if menu.kind~=kind then menu.confirm=false end
        menu.kind=kind
        menu.group:SetText(kind=="leave" and (menu.confirm and "Confirm Leave Group" or "Leave Group") or
            (kind=="remove" and (IsInRaid() and "Remove from Raid" or "Remove from Party") or
            (kind=="suggest" and (SUGGEST_INVITE or "Suggest Invite") or "Invite to Group")))
        menu.view:SetText("Info")
        menu.group:SetShown(kind~=nil)
        menu.group:SetEnabled(kind~=nil and reason==nil)
        menu.group.menuLabel:SetTextColor(unpack(kind and not reason and {.94,.90,.80} or {.45,.43,.38}))
        local messageText=reason or menu.failure or (menu.confirm and "Leave your current group?" or "")
        menu.reason:SetText(messageText)
        local nextTop=kind and 56 or 30
        menu.reason:ClearAllPoints(); menu.reason:SetPoint("TOPLEFT",14,-nextTop)
        local message=messageText~=""
        menu.reason:SetShown(message)
        if not InCombatLockdown() then
            local width=menuWidth
            menu:SetWidth(width); menu.title:SetWidth(width-24); menu.reason:SetWidth(width-28)
            for _,button in ipairs({menu.view,menu.group,menu.Close}) do
                button:SetWidth(width-14); button.menuLabel:SetWidth(width-28)
            end
            local extra=message and math.ceil(menu.reason:GetStringHeight())+10 or 0
            menu.Close:ClearAllPoints(); menu.Close:SetPoint("TOPLEFT",7,-nextTop-extra)
            menu:SetHeight(nextTop+30+extra)
        end
        HighlightMember(); LinkMembers()
    end
    local function ShowMenu(name,row)
        if InCombatLockdown() or not Resolve(name) then return end
        if not menu then
            local Button
            menu,Button=Dialog("MelotechGuildOnlineMemberMenu",menuWidth,86)
            menu.title:Hide()
            menu:SetClampRectInsets(0,0,0,0)
            module.memberMenu=menu
            hooksecurefunc(menu,"FocusGamepad",function()
                if not menu:IsShown() then return end
                focused=menu
                LinkMembers()
            end)
            hooksecurefunc(menu,"UnfocusGamepad",function()
                if focused==menu then focused=nil; ClearContextKey() end
            end)
            menu:HookScript("OnHide",function()
                if details and details:IsShown() then details:Hide() end
                if focused==menu then focused=nil end
                selecting=false; HighlightMember(); LinkMembers()
                if focused==frame then BindContextKey() else ClearContextKey() end
            end)
            function menu:SmartNavigationCloseHandler()
                if InCombatLockdown() then return true end
                if selecting then
                    selecting=false; self:Hide()
                    if browsing then frame:SmartNavigationCloseHandler() end
                    return true
                end
                if details and details:IsShown() then details:Hide() else self:Hide() end
                return true
            end
            menu.view=Button("Info",-8,function()
                if not menu:IsShown() or InCombatLockdown() then return end
                if details and details:IsShown() then details:Hide() else ShowDetails(menu.memberName) end
            end)
            local submenu=menu.view:CreateTexture(nil,"ARTWORK")
            submenu:SetColorTexture(.72,.51,.23,1); submenu:SetWidth(2)
            submenu:SetPoint("TOPLEFT",0,-3); submenu:SetPoint("BOTTOMLEFT",0,3)
            menu.flyoutMark=submenu
            menu.group=Button("Invite to Group",-30,function()
                if not menu:IsShown() then return end
                local member=Resolve(menu.memberName)
                local kind,reason=GroupAction(member)
                if reason or not kind or kind~=menu.kind then menu.confirm=false; RefreshMenu(); return end
                if kind=="leave" and not menu.confirm then menu.confirm=true; RefreshMenu(); return end
                if kind=="invite" or kind=="suggest" then
                    local invite=(C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
                    if invite then invite(member.name) end
                elseif kind=="remove" then
                    local uninvite=(C_PartyInfo and C_PartyInfo.UninviteUnit) or UninviteUnit
                    local name=PartyMemberName(member)
                    if not uninvite or not name then
                        menu.failure="Party member information unavailable. Try again."
                        RefreshMenu(); return
                    end
                    uninvite(name,nil,true)
                else
                    local leave=(C_PartyInfo and C_PartyInfo.LeaveParty) or LeaveParty
                    if leave then leave() end
                end
                menu:Hide()
            end)
            menu.reason=Label(menu,"",14,-76,182,10,{.72,.67,.56})
            for _,button in ipairs({menu.view,menu.group,menu.Close}) do
                SmartNavigation_RegisterOutgoingDirNavCallback(button,SMART_NAV_INPUT_DIRECTION.RIGHT,EnterSelection)
            end
        end
        selecting=false; ClearContextKey()
        menu.memberName=name; menu.confirm=false; menu.kind=nil; menu.failure=nil
        if details then details:Hide() end
        menu:ClearAllPoints(); menu:SetPoint("BOTTOMRIGHT",row,"BOTTOMLEFT",-8,0)
        menu:Show(); RefreshMenu()
        if focused==menu then SmartNavigation:SetTargetButtonForFrame(menu,menu.view) end
    end
    function actions.Select(row)
        if not module.db.enabled or InCombatLockdown() or not row:IsShown() or not row.member then return end
        selectedName=row.member.actionName
        ShowMenu(selectedName,row)
    end
    function actions.BeforeRender()
        if not ownsRows() or InCombatLockdown() then focusedName=nil; return end
        local button=SmartNavigation and SmartNavigation:GetCurrentButton()
        focusedName=button and button:GetParent()==frame and button.member and button.member.actionName or nil
    end
    local function Register()
        if browsing and gamepadReady and not InCombatLockdown() and frame:IsShown() then
            -- Register only after explicit user intent. No addon-written
            -- skipAutoFocus/returnToPlayerControl fields enter native state.
            local manager=GamepadMode.FrameControlsManager
            registered = true
            manager:FrameShown(frame)
        end
    end
    function actions.RefreshOpen()
        if menu and menu:IsShown() then
            RefreshDetails()
            RefreshMenu()
        end
    end
    function actions.Refresh()
        actions.RefreshOpen()
        if not ownsRows() then return end
        if not (module.rows[1] and module.rows[1].member) then actions.Close(); return end
        if not (menu and menu:IsShown()) then HighlightMember(); LinkMembers() end
        local owner=focused
        if focusedName and not InCombatLockdown() and owner then
            for _,row in ipairs(module.rows) do
                if row:IsShown() and row.member and row.member.actionName==focusedName then
                    SmartNavigation:SetTargetButtonForFrame(owner,row); return
                end
            end
            for _,row in ipairs(module.rows) do
                if row:IsShown() and row.member then SmartNavigation:SetTargetButtonForFrame(owner,row); return end
            end
        end
    end
    function frame:OnSmartNavFocus()
        if not browsing or focused~=frame or InCombatLockdown() then return end
        for _,row in ipairs(module.rows) do
            if row:IsShown() and row.member and row.member.actionName==selectedName then
                SmartNavigation:SetTargetButtonForFrame(frame,row); return
            end
        end
        if module.rows[1] and module.rows[1].member then
            SmartNavigation:SetTargetButtonForFrame(frame,module.rows[1])
        end
    end
    function frame:SmartNavigationCloseHandler()
        if InCombatLockdown() then return true end
        actions.Close()
        return true
    end
    -- Footer is prompt-only. It must never create/cache/activate a binding
    -- group: doing so from addon code contaminates the shared native stack.
    frame.FocusGamepad=GamepadBaseDialogMixin.FocusGamepad
    frame.UnfocusGamepad=GamepadBaseDialogMixin.UnfocusGamepad
    hooksecurefunc(frame,"FocusGamepad",function()
        if not registered or not browsing then return end
        focused=frame
        LinkMembers()
        QuietFooter(frame.gamepadFooter)
        BindContextKey()
    end)
    hooksecurefunc(frame,"UnfocusGamepad",function()
        if focused==frame then focused=nil; ClearContextKey() end
    end)
    local function Initialize()
        if InCombatLockdown() then return end
        if not InputUtil.IsGamepadUIEnabled() then return end
        if not GamepadSharedUtility or not GamepadSharedUtility.CreatePromptedBinding
            or not GamepadMode or not GamepadMode.FrameControlsManager then return end
        if not gamepadReady then
            local footer=GamepadSharedUtility.CreatePromptedBindingFooter(frame)
            local options=GamepadSharedUtility.CreatePromptedBinding(GAMEPAD_FACE_TOP,nil,CONTEXT_ACTION_LABEL_OPTIONS or "Options")
            footer:AddPromptedBinding(options); footer:AddStandardSelectPrompt(); footer:AddStandardBackPrompt(); footer:Finalize()
            frame.gamepadFooter=footer
            QuietFooter(footer)
            contextClick=CreateFrame("Button","MelotechGuildOnlineContextClick",UIParent)
            contextClick:Hide(); contextClick:RegisterForClicks("AnyUp")
            contextClick:SetScript("OnClick",function()
                if InCombatLockdown() or not InputUtil.IsGamepadUIEnabled() or
                    not contextClick:IsShown() then return end
                local active=SmartNavigation:GetActiveFrame()
                if active~=frame and not (active==menu and selecting) then return end
                local button=SmartNavigation:GetCurrentButton()
                if button and button:GetParent()==frame then actions.Select(button) end
            end)
            contextInput=CreateFrame("Frame",nil,UIParent,"SecureHandlerStateTemplate")
            contextInput:SetAttribute("_onstate-guildcombat",[[
                if newstate == "combat" then self:ClearBindings() end
            ]])
            module.contextClick=contextClick
            module.contextInput=contextInput
            gamepadReady=true
        end
        RegisterStateDriver(contextInput,"guildcombat","[combat] combat; safe")
        Register()
    end
    local deferred = CreateFrame("Frame")
    local function finishClose()
        deferred:UnregisterEvent("PLAYER_REGEN_ENABLED")
        if not registered then return end
        registered = false
        UnregisterStateDriver(contextInput,"guildcombat")
        GamepadMode.FrameControlsManager:FrameHidden(frame)
    end
    deferred:SetScript("OnEvent",finishClose)
    function actions.Close()
        browsing = false
        focused = nil
        selecting = false
        ClearContextKey()
        if menu then menu:Hide() end
        if details then details:Hide() end
        if not registered then return end
        if InCombatLockdown() then
            deferred:RegisterEvent("PLAYER_REGEN_ENABLED")
        else
            finishClose()
        end
    end
    frame:HookScript("OnHide",function()
        if browsing or (menu and menu:IsShown()) then actions.Close() end
    end)
    InputUtil.RegisterForInterfaceTransitions(frame)
    InputUtil.RegisterGamepadUninit(frame,actions.Close)
    function actions.Toggle()
        if browsing or (menu and menu:IsShown()) then actions.Close(); return end
        if not module.db.enabled or not frame:IsShown() or InCombatLockdown()
            or not InputUtil.IsGamepadUIEnabled() or not module.rows[1] or not module.rows[1].member then return end
        if registered or (GamepadMode and GamepadMode.FrameControlsManager and GamepadMode.FrameControlsManager.isUIFocused) then return end
        browsing = true
        local ok, failure = pcall(function()
            Initialize()
            if not registered then browsing = false; return end
            frame:OnSmartNavFocus()
        end)
        if not ok then
            actions.Close()
            error(failure, 0)
        end
    end
    function actions.Combat(entering)
        if entering then
            ClearContextKey()
        elseif ownsRows() then
            BindContextKey()
        end
        actions.RefreshOpen()
    end
end
