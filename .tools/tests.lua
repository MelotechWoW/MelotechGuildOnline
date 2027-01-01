local name = "MelotechGuildOnline"
local toc = assert(io.open(name .. ".toc"))
local manifest = toc:read("*a")
toc:close()
local version = assert(manifest:match("## Version: ([^%s]+)"))
assert(manifest:match("## Title: Melotech: Guild Online%s"))
do
    local function read(path)
        local file = assert(io.open(path, "rb"))
        local contents = file:read("*a")
        file:close()
        return (contents:gsub("\r\n", "\n"))
    end
    assert(manifest:match("## Interface: 16001%s"))
    assert(version:match("^%d+%.%d+%.%d+$"))
    local heading = "## "..version.."\n"
    assert(read("RELEASE.md"):find(heading,1,true)==1, "Release version mismatch")
    assert(read("CHANGELOG.md"):find("# Changelog\n\n"..heading,1,true)==1, "Changelog version mismatch")
    local rules=read(".pkgmeta")
    assert(rules:find("package-as: "..name.."\nmanual-changelog: RELEASE.md\nignore:\n",1,true)==1)
    for _,path in ipairs({".tools",".github","AGENTS.md","RELEASE.md","CHANGELOG.md","README.md"}) do
        assert(rules:find("  - "..path.."\n",1,true), "Missing exclusion: "..path)
    end
    for path in read(".tools/runtime.txt"):gmatch("[^\n]+") do
        assert(#read(path)>0 and not rules:find("  - "..path.."\n",1,true), "Missing runtime file: "..path)
    end
end
assert(manifest:match("## SavedVariables: MelotechGuildOnlineDB%s"))
assert(manifest:find("Actions.lua%s+Roster.lua%s+MelotechGuildOnline.lua"))
local icon = assert(io.open("MelotechSmall.tga", "rb"))
assert(icon:seek("end") == 65554)
icon:close()

local function noop() end
local function yes() return true end
local function no() return false end
local function wipe(t) for k in pairs(t) do t[k] = nil end end
local frames, timers, settings, checks = {}, {}, {}, {}
local requests, scans, draws, reads = 0, 0, 0, 0
local guild, combat, party, gamepad = true, false, false, true
local active, target, bound, driver, invited
local data = {
    {"Ada-Realm", 30}, {"Zed", 60}, {"Bob", 60}, {"Mobile", 70, true}, {"Offline", 70, false, true},
}

local methods = {}
for method in ("SetPoint ClearAllPoints SetWidth SetHeight SetSize SetFont SetJustifyH SetTextColor SetWordWrap " ..
    "SetBackdrop SetBackdropBorderColor SetBackdropColor SetColorTexture SetTexture SetTexCoord SetAllPoints " ..
    "SetHighlightTexture SetFontString RegisterForClicks RegisterForDrag SetMovable SetClampedToScreen " ..
    "EnableMouse EnableMouseWheel SetAttribute SetFrameStrata SetToplevel SetClampRectInsets SetEnabled " ..
    "SetClipsChildren SetFrameLevel SetAlpha SetFromAlpha SetToAlpha SetDuration SetSmoothing SetOffset Play Stop " ..
    "AddPromptedBinding AddStandardSelectPrompt AddStandardBackPrompt Finalize"):gmatch("%S+") do methods[method] = noop end

local function frame(kind, id, parent)
    local f = setmetatable({ parent=parent, events={}, scripts={}, shown=true }, {__index=methods})
    frames[#frames+1] = f
    return f
end
function methods:RegisterEvent(event) self.events[event] = true end
function methods:UnregisterEvent(event) self.events[event] = nil end
function methods:UnregisterAllEvents() wipe(self.events) end
function methods:SetScript(event, fn) assert(event ~= "OnUpdate"); self.scripts[event] = fn end
function methods:HookScript(event, fn) self:SetScript(event, fn) end
function methods:GetParent() return self.parent end
function methods:IsShown() return self.shown end
function methods:Hide()
    if not self.shown then return end
    self.shown = false
    if self.scripts.OnHide then self.scripts.OnHide(self) end
end
function methods:Show() self.shown = true end
function methods:SetShown(value) if value then self:Show() else self:Hide() end end
function methods:SetText(value) self.text = value; draws = draws+1 end
local fontWrites=0
function methods:SetFont(file,size,flags)
    fontWrites=fontWrites+1
    self.fontFile,self.fontSize,self.fontFlags=file,size,flags
end
function methods:GetFont() return self.fontFile,self.fontSize,self.fontFlags end
function methods:GetStringWidth() return 40 end
methods.GetUnboundedStringWidth = methods.GetStringWidth
function methods:GetStringHeight() return 14 end
function methods:SetHeight(h) self.h=h end
function methods:GetHeight() return self.h or 14 end
methods.GetFrameLevel = methods.GetStringHeight
methods.CreateFontString = frame
methods.CreateTexture = frame
methods.CreateAnimationGroup = frame
methods.CreateAnimation = frame

-- Simulate the panel rectangle in UIParent coordinates.
function methods:SetAtlas(atlas) self.atlas=atlas end
function methods:SetPoint(anchor, parent, relative, x, y)
    self.point={anchor,parent,relative,x,y}
    if parent and type(parent) == "table" and parent.screen then
        assert(anchor == relative)
        self.anchor, self.x, self.y = anchor, x, y
    end
end
function methods:SetSize(w, h) self.w, self.h = w, h end
function methods:GetLeft()
    if self.screen then return 0 end
    return self.anchor:find("LEFT") and self.x or 1600 + self.x - self.w
end
function methods:GetRight() return self:GetLeft() + self.w end
function methods:GetBottom()
    if self.screen then return 0 end
    return self.anchor:find("BOTTOM") and self.y or 900 + self.y - self.h
end
function methods:GetTop() return self:GetBottom() + self.h end

local function fire(event, arg)
    for i=1,#frames do
        local f = frames[i]
        if f.events[event] then f.scripts.OnEvent(f,event,arg) end
    end
end
local function flush()
    local queue = timers
    timers = {}
    for _, t in ipairs(queue) do if not t.cancelled then t.fn() end end
end

local navigationLinks = 0
local manager = { shownFrames={}, isUIFocused=false }
local uninit, failAcquire, otherBinding
local function rejectInput()
    error("Unexpected input access", 2)
end
for key in ("SetBinding SetBindingClick ClearBindings EnableGamePadButton EnableGamePadStick SetPropagateKeyboardInput SetFocus ClearFocus"):gmatch("%S+") do
    methods[key]=rejectInput
end
local function allowNavigation()
    assert(active and not combat, "Navigation without focus")
end
function manager:FrameShown(f)
    assert(not active and not combat)
    active = f
    self.isUIFocused=true
    f:FocusGamepad()
    if failAcquire then error("Injected focus failure") end
end
function manager:FrameHidden(f)
    assert(not combat)
    if active==f then
        f:UnfocusGamepad()
        active, target = nil, nil
        self.isUIFocused=false
    end
end
local customIcon = [[Interface\AddOns\MelotechGuildOnline\GuildOnline.tga]]
local texture = assert(io.open("GuildOnline.tga","rb"))
local header = texture:read(18)
assert(header:byte(3)==2 and header:byte(13)==32 and header:byte(15)==32 and header:byte(17)==32)
assert(texture:seek("end")==4114)
texture:close()
local macros, macroRow, macroButton = {}, nil, {}
local writes, messages = 0, 0
local layout, form = {}
local tooltip={count=0}
function tooltip:IsShown() return self.shown end
function tooltip:GetOwner() return self.owner end
function tooltip:ClearLines() self.text=nil end
function tooltip:Show() assert(self.text); self.count=self.count+1 end
function macroButton.tooltipFunc() assert(not tooltip.text); tooltip.text=macroRow.tooltip() end
function macroButton:GetText() return self.text end
function macroButton:SetText(value) self.text=value end
function layout:AddInitializer(row)
    assert(not macroRow and row.nativeButton and not row.InitFrame and not row.GetExtent)
    form[#form+1]="Macro action"
    macroRow=row
    macroButton:SetText(row.label())
end
local function refreshMacro()
    macroRow.refresh(macroButton)
end
local function macroCheck()
    assert(macroButton.text=="Create Macro" and writes==0)
    refreshMacro()
    local function click() macroRow.click(macroButton) end
    combat=true; click(); combat=false
    assert(messages==1 and writes==0)
    tooltip.shown,tooltip.owner,tooltip.text=true,macroButton,macroRow.tooltip()
    click()
    assert(writes==1 and macros[1][1]=="Guild Online" and macros[1][2]==777)
    assert(macros[1][3]=="/melotechguildonline\n" and macroButton.text=="Remove Macro")
    local removal=macroRow.tooltip()
    assert(tooltip.count==1 and tooltip.text==removal)
    tooltip.owner={}
    assert(removal:find(customIcon,1,true) and removal:find("all characters") and not removal:find("Prefer"))
    macros[1][2]=nil
    macros[1][3]="/melotechguildonline\r\n"
    refreshMacro()
    assert(macroButton.text=="Remove Macro")
    macros[1][3]="/melotechguildonline\n/other"
    refreshMacro()
    assert(macroButton.text=="Name in Use")
    assert(tooltip.count==1 and tooltip.text==removal)
    tooltip.owner,tooltip.shown=macroButton,false
    macros[1][3]="/melotechguildonline"
    refreshMacro()
    assert(tooltip.count==1)
    macros[2],macros[1]=macros[1],{"Another",12,"/other"}
    macros[4]={"Guild Online",12345,"/melotechguildonline"}
    click()
    assert(writes==1 and macroButton.text=="Name in Use")
    macros[4]=nil
    macros[2][3]="/edited"; refreshMacro(); click()
    assert(writes==1 and macros[2][3]=="/edited")
    macros[2][3]="/melotechguildonline"; macros[2][2]=99
    refreshMacro(); click()
    assert(writes==1)
    macros[2][2]=12345; refreshMacro()
    assert(macroButton.text=="Remove Macro")
    assert(tooltip.count==1)
    tooltip.shown=true
    macros[2][2]=nil; refreshMacro()
    assert(macroButton.text=="Remove Macro")
    combat=true; click(); combat=false
    assert(writes==1)
    click()
    assert(writes==2 and macros[1][1]=="Another" and not macros[2] and macroButton.text=="Create Macro")
    assert(tooltip.count==2 and tooltip.text==macroRow.tooltip() and tooltip.text:find("gamepad button"))
    tooltip.shown=false
    macros[2]={"Second"}; macros[3]={"Third"}
    refreshMacro(); click()
    assert(writes==2 and macroButton.text=="Macros Full")
    wipe(macros)
    refreshMacro()
end
local category = {}
local pages, opened
local function openPanel(id) opened=id end
local badge, crest, rim, design = nil, nil, nil, 123
local env = {
    SetLargeGuildTabardTextures=function(unit,e,b,r,info)
        assert(unit=="player" and info.emblemFileID and b.atlas=="communities-guildbanner-background"
            and r.atlas=="communities-guildbanner-border")
        badge,crest,rim=b,e,r
    end,
    GameFontRed={}, ADDON_DISABLED="Disabled",
    SettingsTooltip=tooltip,
    Constants={MacroConsts={MAX_ACCOUNT_MACROS=3}},
    GetFileIDFromPath=function(path)
        if path==customIcon then return 777 end
        assert(path=="Interface\\Icons\\INV_Shirt_GuildTabard_01.blp")
        return 12345
    end,
    GetNumMacros=function()
        local count=0
        for i=1,3 do if macros[i] then count=count+1 end end
        return count,macros[4] and 1 or 0
    end,
    GetMacroInfo=function(i) return macros[i][1],macros[i][2] end,
    GetMacroBody=function(i) return macros[i][3] end,
    CreateMacro=function(label, icon, body, perCharacter)
        assert(not combat and not perCharacter and not macros[1])
        writes=writes+1
        assert(icon==777 and body=="/melotechguildonline")
        macros[1]={label,icon,body.."\n"}
        refreshMacro()
    end,
    DeleteMacro=function(index)
        assert(not combat and index==2)
        writes=writes+1
        macros[index]=nil
        refreshMacro()
    end,
    UIErrorsFrame={AddMessage=function() messages=messages+1 end},
    PickupMacro=rejectInput, PickupAction=rejectInput, PlaceAction=rejectInput,
    CreateSettingsListSectionHeaderInitializer=rejectInput,
    C_SettingsUtil={OpenSettingsPanel=openPanel},
    securecallfunction=function(fn,id) assert(fn==openPanel); fn(id) end,
    CreateSecureDelegate=function(fn) return fn end,
    CreateSettingsButtonInitializer=function(title,label,click,tip,tags,tagID,refresh,event)
        if label=="Open" then
            assert(label=="Open" and tags==false)
            return {title=title,click=click}
        end
        assert(title=="")
        assert(tags==false and tagID==nil and event=="UPDATE_MACROS")
        local tooltip=tip
        local tip=tooltip()
        assert(tip:find("|T"..customIcon..":24:24|t  Guild Online\n\n",1,true)==1)
        if label()=="Remove Macro" then
            assert(tip:find("Deletes the Guild Online macro"))
        else
            assert(tip:find("gamepad button") and tip:find("\n\n/melotechguildonline$"))
        end
        return {nativeButton=true,tooltip=tooltip,label=label,click=click,refresh=refresh}
    end,
    SettingsListElementMixin={SetSmartNavCursorAnchor=rejectInput},
    GetBindingAction=rejectInput, SetBinding=rejectInput, SetOverrideBindingClick=rejectInput,
    ClearOverrideBindings=rejectInput, SetOverrideBinding=rejectInput, GetBindingKey=rejectInput,
    CreateFrame=frame, UIParent=frame(), UISpecialFrames={}, SlashCmdList={},
    C_AddOns={GetAddOnMetadata=function(addon, field)
        assert(addon==name and field=="Version"); reads=reads+1; return version
    end},
    Settings={
        VarType={Boolean="boolean", Number="number"},
        CreateElementInitializer=function(template)
            assert(template=="SettingsAddOnDisabledLabelTemplate")
            return {help=true}
        end,
        RegisterVerticalLayoutCategory=function(title)
            assert(title=="Melotech Guild Online"); return category, layout
        end,
        RegisterVerticalLayoutSubcategory=function(parent,title)
            assert(parent==category and not pages[title])
            local page={GetID=function() return title end}
            pages[title]=page
            return page
        end,
        RegisterInitializer=function(cat,row)
            if cat==pages.Macro and row.help then
                assert(macroRow and not row.click)
                local text={}
                function text:SetFontObject(font) self.font=font end
                function text:SetText(value) self.value=value end
                local label={Text=text}
                row:InitFrame(label)
                assert(text.font.GetFont and text.value:find("gamepad button") and text.value:find("guild panel"))
                row:Resetter(label)
                assert(text.value=="Disabled")
                form[#form+1]="Macro help"
                return
            end
            if cat==pages.Macro then return layout:AddInitializer(row) end
            assert(cat==category and pages[row.title])
            form[#form+1]=row.title
            pages[row.title].open=row.click
        end,
        RegisterAddOnSetting=function(cat, variable, key, db, kind, label, default)
            assert(cat==pages.Panel and variable==name.."_"..key and kind==type(default))
            local control={label=label,changes=0}
            function control:SetValueChangedCallback(fn) self.changed=fn end
            function control.get() return db[key] end
            function control.set(value)
                if db[key]==value then return end
                db[key]=value
                control.changes=control.changes+1
                control.changed(control,value)
            end
            settings[label]=control
            return control
        end,
        RegisterProxySetting=function(cat, key, kind, label, default, get, set)
            assert(cat==(label=="Enabled" and category or label=="Font size" and pages.Font
                or kind=="number" and pages.Panel or (label=="Show guild name" or label=="Show guild tabard"
                or label=="Show online count") and pages.Header or pages.Members) and type(default)==kind and key:find(name,1,true)==1)
            settings[label]={get=get,set=set,label=label,id=key}
            return settings[label]
        end,
        CreateCheckbox=function(_, s)
            if s.label=="Enabled" then
                assert(not macroRow, "Enabled must precede the macro button")
            end
            form[#form+1]=s.label
            checks[s.label]=true
        end,
        CreateDropdown=rejectInput,
        CreateSliderOptions=function(low, high, step)
            assert(step==1)
            return {low=low, high=high, SetLabelFormatter=function(self, _, fn) self.format=fn end}
        end,
        CreateSlider=function(_, setting, options)
            form[#form+1]=setting.label
            setting.options=options
        end,
        RegisterAddOnCategory=function(cat) assert(cat==category) end,
    },
    MinimalSliderWithSteppersMixin={Label={Right=1}},
    GetTime=function() return 1 end,
    C_Timer={NewTimer=function(_, fn)
        local t={fn=fn, Cancel=function(self) self.cancelled=true end}
        timers[#timers+1]=t; return t
    end},
    GetGuildInfo=function() return "Test Guild" end,
    issecretvalue=no, IsInGuild=function() return guild end,
    GetNumGuildMembers=function() scans=scans+1; return #data end,
    GetGuildRosterInfo=function(i)
        local m=data[i]
        if not m then return end
        return m[1],nil,nil,m[2],"Mage",m.zone or "Town",m.public or "Public",m.officer or "Officer",not m[4],nil,"MAGE",
            nil,nil,m[3],nil,nil,m[1]
    end,
    C_Club={GetGuildClubId=function() return 1 end},
    C_GuildInfo={GetGuildTabardInfo=function() return {emblemFileID=design} end, GuildRoster=function() requests=requests+1 end, CanViewOfficerNote=yes},
    IsInGroup=function() return party end, IsInRaid=no,
    UnitLevel=function() return data[1][2] end,
    UnitGUID=function(unit) return unit=="player" and "Ada-Realm" or "Zed" end,
    GetNumSubgroupMembers=function() return party and 1 or 0 end,
    C_PartyInfo={CanInvite=yes, InviteUnit=function(member) invited=member end},
    InCombatLockdown=function() return combat end,
    CLASS_ICON_TCOORDS={}, GameFontHighlight={GetFont=function() return "font",12,"" end},
    Clamp=function(n,lo,hi) return math.max(lo,math.min(n,hi)) end, wipe=wipe,
    InputUtil={RegisterGamepadInit=noop, RegisterGamepadUninit=function(_, fn) uninit=fn end, RegisterForInterfaceTransitions=noop,
        IsGamepadUIEnabled=function() return gamepad end},
    GamepadBaseDialogMixin={FocusGamepad=noop,UnfocusGamepad=noop},
    GamepadSharedUtility={CreatePromptedBindingFooter=frame,CreatePromptedBinding=frame},
    GamepadMode={FrameControlsManager=manager}, GAMEPAD_FACE_TOP="Y", CONTEXT_ACTION_LABEL_OPTIONS="Options",
    SmartNavigation={GetActiveFrame=function() return active end,GetCurrentButton=function() return target end,
        SetTargetButtonForFrame=function(_,f,row) if f==active then target=row end end},
    SMART_NAV_INPUT_DIRECTION={UP=1,DOWN=2,LEFT=3,RIGHT=4},
    SmartNavigation_AddJumpNavigationOverride=function() navigationLinks=navigationLinks+1 end, SmartNavigation_ClearJumpNavigationOverridesInDirection=noop,
    SmartNavigation_RegisterOutgoingDirNavCallback=noop,
    hooksecurefunc=function(obj,key,fn)
        local old=obj[key] or noop
        obj[key]=function(...) old(...); fn(...) end
    end,
    SecureHandlerExecute=function(owner,code)
        assert(not combat and not otherBinding, "Unexpected binding write")
        if code:find("PAD4") then
            assert(active and not bound and code:find("MelotechGuildOnlineContextClick"))
            bound=owner
        else
            assert(code:find("ClearBindings") and bound==owner, "Foreign binding clear")
            bound=false
        end
    end,
    RegisterStateDriver=function() assert(not combat); driver=true end,
    UnregisterStateDriver=function() assert(not combat); driver=false end,
}

setmetatable(env,{__index=_G,__newindex=function(t,k,v)
    assert(k==name.."DB" or k=="SLASH_MELOTECHGUILDONLINE1", "Unexpected global: "..k)
    rawset(t,k,v)
end})
env.UIParent.screen = true
env.UIParent:SetSize(1600, 900)
-- Install guards before loading any addon chunk, including cached API references.
for _, key in ipairs({"GetCurrentButton","GetActiveFrame","SetTargetButtonForFrame"}) do
    local original = env.SmartNavigation[key]
    env.SmartNavigation[key] = function(...)
        allowNavigation()
        return original(...)
    end
end
local module
local function boot()
    macroRow=nil
    form={}
    pages={}
    local ns={}
    for path in manifest:gmatch("([%w]+%.lua)") do
        setfenv(assert(loadfile(path)),env)(name,ns)
    end
    assert(ns.CleanText("A\r\nB|C")=="A B||C" and ns.CleanText(nil)=="")
    local create=ns.CreateRoster
    ns.CreateRoster=function(db) module=create(db); return module end
    fire("ADDON_LOADED","Other")
    assert(not ns.IsEnabled())
    fire("ADDON_LOADED",name)
    assert(checks.Enabled,"Expected one registered checkbox")
    assert(table.concat(form,",")=="Enabled,Header,Show guild tabard,Show guild name,Show online count,"
        .."Members,Show full names,Show zone,Show notes,Show officer notes,"
        .."Panel,Minimum width,Minimum height,Background transparency (%),Grow from,Font,Font size,Macro,Macro action,Macro help")
    local previous=combat
    for title,page in pairs(pages) do
        opened=nil
        combat=true; page.open(); assert(not opened)
        combat=false; page.open(); assert(opened==title)
    end
    combat=previous
    assert(ns.version==version and env.SLASH_MELOTECHGUILDONLINE1=="/melotechguildonline")
    return env.SlashCmdList.MELOTECHGUILDONLINE
end

local toggle=boot()
assert(reads==1 and requests==1 and settings.Enabled.get())
local rows=module.rows
assert(#rows==3 and rows[1].name.text=="Bob" and rows[3].name.text=="Ada")
assert(rows[1].note.text=="Officer" and not rows[1].publicNote.shown)
assert(not active and not bound)
local before=draws
for i=1,20 do fire("GUILD_ROSTER_UPDATE") end
assert(#timers==1)
flush()
assert(draws==before and scans==2)
do
    local initial = scans
    for _, event in ipairs({"CLUB_MEMBER_PRESENCE_UPDATED", "CLUB_MEMBER_UPDATED", "CLUB_MEMBERS_UPDATED",
        "CLUB_MEMBER_ADDED", "CLUB_MEMBER_REMOVED", "CLUB_MEMBER_ROLE_UPDATED"}) do
        fire(event, 2)
    end
    assert(#timers==0, "Unrelated community scheduled a guild scan")
    fire("GROUP_ROSTER_UPDATE"); flush()
    assert(scans==initial and draws==before, "Unchanged group rebuilt the roster")
    fire("CLUB_MEMBER_UPDATED", 1); flush()
    assert(scans==initial+1)
    env.C_Club.GetGuildClubId=noop
    fire("CLUB_MEMBER_UPDATED", 2); flush()
    assert(scans==initial+2)
    env.C_Club.GetGuildClubId=function() return 1 end
    party=true
    fire("GROUP_ROSTER_UPDATE"); fire("GUILD_ROSTER_UPDATE"); flush()
    assert(scans==initial+3 and rows[1].member.inParty)
    party=false
    fire("CLUB_MEMBER_ADDED", 1); fire("GROUP_ROSTER_UPDATE"); flush()
    assert(scans==initial+4 and not rows[1].member.inParty)
    party=true
    fire("GROUP_ROSTER_UPDATE"); flush()
    assert(scans==initial+4 and rows[1].member.inParty)
    party=false
    fire("GROUP_ROSTER_UPDATE"); flush()
    assert(scans==initial+4 and not rows[1].member.inParty)
end
do
    local original=env.UnitLevel
    env.UnitLevel=function() return 55 end
    fire("GUILD_ROSTER_UPDATE"); flush()
    assert(rows[3].level.text==55)
    data[1][2]=55
    local beforeLevel=scans
    fire("PLAYER_LEVEL_UP",56)
    assert(scans==beforeLevel and rows[3].level.text==56)
    fire("GUILD_ROSTER_UPDATE"); flush()
    assert(rows[3].level.text==56 and module.MemberLevel("Ada-Realm",55)==56)
    assert(module.MemberLevel("Bob",60)==60)
    env.UnitLevel=function() return 61 end
    fire("GUILD_ROSTER_UPDATE"); flush()
    assert(rows[1].name.text=="Ada" and rows[1].level.text==61)
    data[1][2]=30
    env.UnitLevel=original
    fire("GUILD_ROSTER_UPDATE"); flush()
end
-- Verify addon callbacks while a native window owns focus. This cannot
-- simulate Blizzard's protected execution or its internal Back handler.
local function checkExternalFocus(window)
    local owner, button = {name=window}, {}
    manager.isUIFocused=true
    otherBinding=owner
    active, target = owner, button
    local violations=0
    local function forbidden()
        violations=violations+1
        error("Roster touched external gamepad focus")
    end
    local restore = {}
    local function guard(object, keys)
        for key in keys:gmatch("%S+") do
            local original = assert(object[key])
            restore[#restore+1] = function() object[key] = original end
            object[key] = forbidden
        end
    end
    guard(manager, "FrameShown FrameHidden")
    local ok, message = pcall(manager.FrameShown,manager,module.frame)
    assert(not ok and message:find("Roster touched external gamepad focus",1,true))
    violations=0
    guard(env.SmartNavigation, "GetCurrentButton GetActiveFrame SetTargetButtonForFrame")
    guard(env, "SecureHandlerExecute RegisterStateDriver UnregisterStateDriver")
    guard(env, "SmartNavigation_AddJumpNavigationOverride SmartNavigation_ClearJumpNavigationOverridesInDirection SmartNavigation_RegisterOutgoingDirNavCallback")
    if window=="Options" and writes==0 then macroCheck() end
    for _,label in ipairs({"Show notes","Show officer notes","Show full names"}) do
        local control=settings[label]
        local original=control.get()
        local before=draws
        control.set(original); control.set(nil)
        assert(draws==before)
        control.set(not original); control.set(original)
    end
    do
        local label = "Grow from"
        local control = settings[label]
        local original = control.get()
        local changes = assert(control.changes)
        local options = assert(control.options, "Expected native slider for "..label)
        assert(options.low==1 and options.high==4)
        for i=options.low,options.high do
            local text=options.format(i)
            assert(type(text)=="string" and text~="")
        end
        fire("GUILD_ROSTER_UPDATE"); flush()
        assert(control.changes==changes)
        -- Previewing labels and backing out without a value change.
        assert(control.get()==original)
        local previousDraws = draws
        control.set(original)
        assert(control.changes==changes)
        control.set(nil)
        control.set(0)
        control.set(options.high+1)
        assert(draws==previousDraws and control.get()==original)
        control.set(original==1 and 2 or 1)
        control.set(original)
        assert(control.get()==original and active==owner and target==button)
    end
    -- A roster refresh can arrive while Options or bags have focus.
    data[1][2]=31
    fire("GUILD_ROSTER_UPDATE"); flush()
    data[1][2]=30
    fire("GUILD_ROSTER_UPDATE"); flush()
    assert(violations==0 and active==owner and target==button and not bound and otherBinding==owner)
    for _, reset in ipairs(restore) do reset() end
    active, target, otherBinding = nil, nil, nil
    manager.isUIFocused=false
end
for _,window in ipairs({"Options","Bags","Map"}) do
    manager.isUIFocused=true
    toggle()
    assert(not active and not bound and not driver, "Roster took focus from another window")
    checkExternalFocus(window)
end
assert(writes==2)
local panel = module.frame
do
    local show, name=settings["Show guild tabard"],settings["Show guild name"]
    assert(show.get() and name.get() and badge.shown)
    local online = settings["Show online count"]
    assert(online.get() and checks["Show online count"])
    local count
    for _, region in ipairs(frames) do
        if region.text=="Test Guild [3]" then count=region end
    end
    assert(count.shown and count.point[2]==badge and count.point[3]=="CENTER")
    assert(count.point[4]==rows[1].icon.w/2+7 and count.point[5]==2)
    assert(badge.w==24 and math.abs(badge.h/badge.w-51/52)<0.001)
    assert(badge.point[4]+badge.w/2==10+rows[1].icon.w/2)
    local height, initial=panel.h,scans
    online.set(false); assert(count.text=="Test Guild")
    name.set(false); assert(not count.shown and badge.shown)
    show.set(false)
    assert(panel.h==height-28 and rows[1].point[5]==-7)
    local rowHeight=settings["Font size"].get()+8
    assert(panel.h+rows[3].point[5]-rowHeight==7)
    settings["Minimum height"].set(140)
    assert(-rows[1].point[5]==panel.h+rows[3].point[5]-rowHeight)
    settings["Minimum height"].set(57)
    show.set(true)
    assert(panel.h==height)
    online.set(true); assert(count.shown and count.text=="[3]")
    name.set(true); assert(count.text=="Test Guild [3]")
    show.set(false)
    assert(not badge.shown and not crest.shown and not rim.shown and panel.h==height-10)
    local compactWidth = panel.w
    design=nil; show.set(true)
    assert(not badge.shown and panel.h==height-10 and panel.w==compactWidth and count.point[4]==10)
    show.set(false); design=123; show.set(true)
    assert(badge.shown and badge.point[1]=="TOPLEFT" and panel.h==height and scans==initial)
end
local growth = settings["Grow from"]
assert(growth.options.high==4)
assert(growth.get() == 4 and panel.anchor == "BOTTOMRIGHT")
for i, corner in ipairs({"TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT"}) do
    local left, bottom = panel:GetLeft(), panel:GetBottom()
    assert(growth.options.format(i):upper():gsub(" ","")==corner)
    growth.set(i)
    assert(panel.anchor == corner and panel:GetLeft() == left and panel:GetBottom() == bottom)
    local x = corner:find("LEFT") and panel.GetLeft or panel.GetRight
    local y = corner:find("BOTTOM") and panel.GetBottom or panel.GetTop
    local fixedX, fixedY = x(panel), y(panel)
    settings["Minimum width"].set(290)
    settings["Minimum height"].set(140)
    assert(panel.w == 290 and panel.h == 140 and x(panel) == fixedX and y(panel) == fixedY)
    settings["Minimum width"].set(272)
    settings["Minimum height"].set(57)
    assert(panel:GetLeft() == left and panel:GetBottom() == bottom)
end
party=true
fire("GROUP_ROSTER_UPDATE"); flush()
assert(rows[1].member.inParty and rows[1].name.text=="Ada" and rows[2].name.text=="Zed")
do
    local zone = settings["Show zone"]
    assert(checks["Show zone"] and not zone.get() and not rows[1].zone.shown)
    local width = module.frame.w
    zone.set(true)
    assert(rows[1].zone.shown and rows[1].zone.text=="Town")
    for _,m in ipairs(data) do m.zone="Thunder Bluff" end
    fire("GUILD_ROSTER_UPDATE"); flush()
    assert(rows[1].zone.text=="Thunder Bluff")
    for _,m in ipairs(data) do m.zone="" end
    fire("GUILD_ROSTER_UPDATE"); flush()
    assert(not rows[1].zone.shown and module.frame.w==width)
    for _,m in ipairs(data) do m.zone=nil end
    zone.set(false)
    assert(not rows[1].zone.shown)
end
settings["Show full names"].set(true)
assert(rows[1].name.text=="Ada-Realm" and rows[1].note.shown)
settings["Show full names"].set(false)
env.C_GuildInfo.CanViewOfficerNote=no
fire("GROUP_ROSTER_UPDATE"); flush()
assert(not rows[1].note.shown)
fire("GUILD_ROSTER_UPDATE"); flush()
assert(not rows[1].note.shown)
env.C_GuildInfo.CanViewOfficerNote=yes
fire("GUILD_ROSTER_UPDATE"); flush()
assert(rows[1].note.shown)
assert(navigationLinks==0 and not active and not bound)
gamepad=false; toggle(); assert(not active)
gamepad=true; combat=true; toggle(); assert(not active)
combat=false; toggle()
assert(navigationLinks>0)
assert(active==module.frame and target==rows[1] and bound and driver)
target=rows[2]
local identity=target.member.actionName
party=false
fire("GROUP_ROSTER_UPDATE"); flush()
assert(target.member.actionName==identity)
party=true
fire("GROUP_ROSTER_UPDATE"); flush()
assert(target.member.actionName==identity)
active:SmartNavigationCloseHandler()
assert(not active and not bound and not driver, "Back failed to release focus")
toggle(); toggle(); assert(not active and not bound)
-- A browsing session can remain registered under another window.
for _,window in ipairs({"Options","Bags","Map"}) do
    toggle()
    assert(active==panel and bound)
    panel:UnfocusGamepad()
    assert(not bound, "Focus loss left a binding")
    checkExternalFocus(window)
    active=panel
    manager.isUIFocused=true
    panel:FocusGamepad()
    assert(bound)
    panel:SmartNavigationCloseHandler()
    assert(not driver and not active and not bound)
end

failAcquire=true
local ok, failure=pcall(toggle)
assert(not ok and failure:find("Injected focus failure"))
assert(not active and not bound and not driver)
failAcquire=false
toggle()
gamepad=false
uninit()
assert(not active and not bound and not driver)
gamepad=true
fire("GUILD_ROSTER_UPDATE"); flush()
assert(not active and not bound)
toggle()
panel:UnfocusGamepad()
active, target, otherBinding = {}, {}, {}
local newer, newTarget, newBinding = active, target, otherBinding
settings.Enabled.set(false)
assert(active==newer and target==newTarget and otherBinding==newBinding and not driver)
active, target, otherBinding = nil, nil, nil
manager.isUIFocused=false
settings.Enabled.set(true)
settings.Enabled.set(true)

-- Fail fixtures for input access and incomplete restoration.
local function mustReject(fn, reason)
    local passed, message=pcall(fn)
    assert(not passed and tostring(message):find(reason,1,true), tostring(message))
end
mustReject(function() env.GetBindingAction("PAD2") end, "Unexpected input access")
mustReject(function() env.SetOverrideBindingClick(panel,true,"PAD2","Other") end, "Unexpected input access")
local function released()
    assert(not active and not bound and not driver, "Missing restoration")
end
toggle()
mustReject(released,"Missing restoration")
toggle()
released()
toggle()
active:UnfocusGamepad()
assert(not bound)
active:FocusGamepad()
assert(bound)
combat=true
bound=false -- The game clears the secure binding on combat entry.
fire("PLAYER_REGEN_DISABLED")
assert(not bound)
settings.Enabled.set(false)
assert(not module.frame.shown and not bound)
combat=false
fire("PLAYER_REGEN_ENABLED")
assert(not active and not driver)
settings.Enabled.set(true)
module.actions.Select(rows[3])
local menu=module.memberMenu
menu:FocusGamepad()
menu:UnfocusGamepad()
checkExternalFocus("Options")
assert(menu.shown)
menu.view.scripts.OnClick()
assert(module.memberDetails.shown)
checkExternalFocus("Options")
assert(menu.shown and module.memberDetails.shown)
menu.group.scripts.OnClick()
assert(invited=="Bob" and not menu.shown)
invited=nil
party=true
env.C_PartyInfo.CanInvite=no
rawset(env,"GetDisplayedInviteType",function(guid) assert(guid=="Bob"); return "SUGGEST_INVITE" end)
module.actions.Select(rows[3])
assert(menu.kind=="suggest" and menu.group.text=="Suggest Invite")
env.C_PartyInfo.IsPartyFull=yes
menu.group.scripts.OnClick()
assert(menu.shown and not invited and menu.reason.shown)
env.C_PartyInfo.IsPartyFull=no
rawset(env,"UnitIsGroupLeader",yes)
env.C_PartyInfo.CanInvite=yes
menu.group.scripts.OnClick()
assert(menu.shown and menu.kind=="invite" and not invited)
env.UnitIsGroupLeader=no
env.C_PartyInfo.CanInvite=no
menu.group.scripts.OnClick()
assert(menu.shown and menu.kind=="suggest" and not invited)
menu.group.scripts.OnClick()
assert(invited=="Bob" and not menu.shown)
env.GetDisplayedInviteType=nil
invited=nil
module.actions.Select(rows[3])
assert(menu.kind=="suggest")
menu.group.scripts.OnClick()
assert(invited=="Bob" and not menu.shown)
env.UnitIsGroupLeader=nil
env.C_PartyInfo.CanInvite=yes
env.C_PartyInfo.IsPartyFull=nil
module.actions.Select(rows[3])
data[3][4]=true
fire("GUILD_ROSTER_UPDATE"); flush()
assert(not menu.shown and not rows[3].shown)
invited=nil
menu.group.scripts.OnClick()
assert(not invited and not menu.shown)
for i=1,12 do data[#data+1]={"Member"..i, i} end
fire("GUILD_ROSTER_UPDATE"); flush()
assert(#rows==10)
local previousFonts=fontWrites
module.frame.scripts.OnMouseWheel(nil,-1)
assert(fontWrites==previousFonts, "Scrolling reapplied unchanged fonts")
local fontSize=settings["Font size"]
local originalSize=fontSize.get()
fontSize.set(originalSize+1)
assert(badge.point[4]+badge.w/2==10+rows[1].icon.w/2)
assert(fontWrites==previousFonts+50 and rows[10].level.fontSize==originalSize+1)
fontSize.set(originalSize)
assert(rows[1].name.fontSize==originalSize)
assert(rows[1].name.text=="Zed")
toggle()
fire("GUILD_ROSTER_UPDATE")
local previous=scans
settings.Enabled.set(false)
flush(); toggle()
assert(not active and not bound and not driver and not module.frame.shown and not next(module.frame.events))
assert(scans==previous)
toggle=boot()
assert(not settings.Enabled.get() and scans==previous)
toggle()
fire("PLAYER_ENTERING_WORLD"); fire("GUILD_ROSTER_UPDATE"); flush()
assert(scans==previous and not active)
guild=false
badge=nil
settings.Enabled.set(true)
assert(not module.rows[1] and not badge)
settings.Enabled.set(false)
local saved = env.MelotechGuildOnlineDB
saved.growFrom, saved.growUp, saved.x, saved.y = nil, false, -250, -200
boot()
assert(settings["Grow from"].get() == 2 and saved.growUp == nil)
settings["Grow from"].set(3)
settings.Enabled.set(true)
assert(module.frame.anchor == "BOTTOMLEFT" and module.frame:GetRight() == 1350 and module.frame:GetTop() == 700)
settings.Enabled.set(false)
boot()
assert(settings["Grow from"].get() == 3)
print("Roster, corner growth, settings, gamepad and member action simulations passed")
-- Replay a saved account shortcut across sessions with changing local texture IDs.
local repairs, texture = 0, -2333
env.GetFileIDFromPath=function(path) return path==customIcon and texture or 12345 end
rawset(env,"EditMacro",function(index,label,icon,body)
    assert(index==1 and not label and not body and icon==texture and not combat)
    repairs=repairs+1
    macros[index][2]=icon
end)
local function login()
    boot()
    fire("PLAYER_LOGIN")
    settings.Enabled.set(false)
end
saved.createdMacroIcon=-2300
macros[1]={"Guild Online",-2300,"/melotechguildonline\n"}
login()
assert(repairs==0)
local function enabledLogin()
    saved.enabled=true
    login()
end
enabledLogin()
assert(repairs==1 and saved.createdMacroIcon==texture and macros[1][2]==texture)
enabledLogin()
texture=-2400
combat=true; enabledLogin(); combat=false
macros[1][2]=12345; enabledLogin()
macros[1][2]=-2333
macros[4]=macros[1]; enabledLogin(); macros[4]=nil
macros[1][3]="/wave"; enabledLogin()
assert(repairs==1 and saved.createdMacroIcon==-2333)
print("Macro icon restart simulations passed")

-- Drive the registered native setters while Info stays open, then reload each
-- saved combination in a fresh addon namespace. Never change a name via notes.
do
    guild,party,combat=true,false,false
    data={{"Ada-Realm",30}}
    wipe(macros)
    local function verify(full,public,officer)
        local row,info=module.rows[1],module.memberDetails
        assert(module.memberMenu.shown and info.shown and module.infoClip.shown)
        assert(row.name.text==(full and "Ada-Realm" or "Ada"))
        assert(module.frame.w==math.max(saved.boxWidth,138+(public and 47 or 0)+(officer and 47 or 0)))
        assert(settings["Show full names"].get()==full)
        local function check(cell,heading,label,visible,text)
            assert(cell.shown==visible and heading.shown==visible and label.shown==visible)
            assert(cell.text==(visible and text or "") and label.text==cell.text)
        end
        check(row.publicNote,info.noteHeading,info.note,public,"Public")
        check(row.note,info.officerHeading,info.officer,officer,"Officer")
        local expected=48+(public and 40 or 0)+(officer and 40 or 0)
        assert(info.h==expected and module.infoClip.h==expected and not info.privacy)
        if public then assert(info.noteHeading.point[3]==-44) end
        if officer then assert(info.officerHeading.point[3]==(public and -84 or -44)) end
    end
    local function open()
        module.actions.Select(module.rows[1])
        module.memberMenu.view.scripts.OnClick()
    end
    saved.enabled=true
    saved.boxWidth=70
    saved.fontSize=13
    saved.showZone=false
    saved.showFullNames=false
    saved.showNotes=true
    saved.showOfficerNotes=false
    saved.streamerMode=true
    boot()
    assert(saved.streamerMode==nil and not settings["Streamer mode"])
    open()
    verify(false,true,false)
    for mask=0,7 do
        local full,public,officer=mask>=4,mask%2==1,mask%4>=2
        local names,notes,officers=settings["Show full names"],settings["Show notes"],settings["Show officer notes"]
        assert(names.id==name.."_showFullNames" and notes.id==name.."_showNotes"
            and officers.id==name.."_showOfficerNotes")
        names.set(full)
        local previousOfficer=officers.get()
        notes.set(public)
        verify(full,public,previousOfficer)
        officers.set(officer)
        verify(full,public,officer)
        assert(saved.showFullNames==full and saved.showNotes==public and saved.showOfficerNotes==officer)
        env.C_GuildInfo.CanViewOfficerNote=no
        fire("GUILD_ROSTER_UPDATE"); flush()
        verify(full,public,false)
        env.C_GuildInfo.CanViewOfficerNote=yes
        fire("GUILD_ROSTER_UPDATE"); flush()
        verify(full,public,officer)
        module.Stop()
        saved.streamerMode=mask%2==0
        boot()
        assert(saved.streamerMode==nil and saved.enabled)
        open()
        verify(full,public,officer)
    end
    local getTotal=env.GetNumGuildMembers
    env.GetNumGuildMembers=function() return 0 end
    settings["Show officer notes"].set(false)
    verify(true,true,false)
    settings["Show notes"].set(false)
    verify(true,false,false)
    env.GetNumGuildMembers=getTotal
    combat=true
    settings["Show officer notes"].set(true)
    verify(true,false,true)
    settings["Show notes"].set(true)
    verify(true,true,true)
    combat=false
    data[1].public,data[1].officer="",""
    fire("GUILD_ROSTER_UPDATE"); flush()
    verify(true,false,false)
    settings.Enabled.set(false)
    print("All 8 name and note combinations passed live, permissions and reload checks")
end
