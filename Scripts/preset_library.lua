-- Saved appearance browser on the creator's preset page. Native indices stay intact.
local M={}
local H=require('UEHelpers')
local store=require('preset_store')
local function valid(o) return o and o:IsValid() end
local function construct(cls,tree)
    return assert(StaticConstructObject(assert(StaticFindObject('/Script/UMG.'..cls)),tree,0,0,0,false,false,nil,nil,nil))
end
local function caption(tree,label)
    local t=construct('TextBlock',tree); t:SetText(FText(label)); return t
end
local function button(tree,label,parent)
    local b=construct('Button',tree); local t=caption(tree,label); b:SetContent(t); local slot=parent:AddChildToVerticalBox(b); slot:SetPadding({Left=0,Top=4,Right=0,Bottom=4}); b:SetBackgroundColor({R=0.10,G=0.10,B=0.10,A=1}); return b,t
end
local function place(canvas,widget,x,y,width,height)
    local slot=canvas:AddChildToCanvas(widget)
    slot:SetAnchors({Minimum={X=x,Y=y},Maximum={X=x,Y=y}})
    slot:SetAlignment({X=0,Y=0}); slot:SetPosition({X=0,Y=0}); slot:SetSize({X=width,Y=height})
end
function M.detach(s)
    if not s or not s.presetLibrary then return end
    local p=s.presetLibrary; s.presetLibrary=nil; s.customPresetsOpen=nil
    if valid(s.widget) and p.disabledCreator then pcall(function() s.widget:SetIsEnabled(p.creatorEnabled) end) end
    if valid(p.widget) then pcall(function() p.widget:RemoveFromParent() end) end
end
function M.back(s)
    local p=s.presetLibrary; if not p then return end
    s.customPresetsOpen=nil; p.panel:SetVisibility(1); p.toggle:SetToolTipText(FText('Saved presets'))
    if p.disabledCreator and valid(s.widget) then s.widget:SetIsEnabled(p.creatorEnabled); p.disabledCreator=nil end
    if valid(s.controller) and valid(s.widget) and not s.closing then
        StaticFindObject('/Script/UMG.Default__WidgetBlueprintLibrary'):SetInputMode_UIOnlyEx(s.controller,s.widget,0,true)
        s.widget:SetKeyboardFocus()
    end
    s.pendingPresetIndex=nil; s.inputs={}; s.presetObservedIndex=s.widget.SelectPresetIndex
    s.presetAcceptDown=s.controller.RODUIManagerRef:IsInputPressed(1)==true
end
local function render(p)
    local start=(p.page-1)*8
    for i=1,8 do
        local entry=p.entries[start+i]
        p.rows[i]:SetVisibility(entry and 0 or 1)
        p.labels[i]:SetText(FText(entry and entry.name or ''))
    end
    p.message:SetText(FText(#p.entries==0 and 'No saved presets found.' or ('Page '..p.page..' / '..math.max(1,math.ceil(#p.entries/8))..'')))
end
function M.open(s)
    local p=s.presetLibrary; assert(p,'Preset browser unavailable')
    assert(s.widget.MainSwitchingTab.TabWidget.CurrentIndex==0,'Open the Presets page first')
    assert(type(IterateGameDirectories)=='function','Directory listing API unavailable')
    p.entries,p.errors=store.list(p.folder,IterateGameDirectories())
    for _,err in ipairs(p.errors) do p.log('Skipped preset: '..err) end
    p.page=1; render(p)
    if not p.disabledCreator then p.creatorEnabled=s.widget:GetIsEnabled() end
    s.widget:SetIsEnabled(false); p.disabledCreator=true
    s.customPresetsOpen=true; p.panel:SetVisibility(0); p.toggle:SetToolTipText(FText('Close saved presets'))
    StaticFindObject('/Script/UMG.Default__WidgetBlueprintLibrary'):SetInputMode_UIOnlyEx(s.controller,p.widget,0,true)
    p.widget:SetKeyboardFocus(); s.pendingPresetIndex=nil
    p.log('Saved preset browser opened: '..#p.entries..' entries')
end
function M.apply(s,index)
    local p=s.presetLibrary; assert(p and s.customPresetsOpen,'Saved preset browser is closed')
    local entry=assert(p.entries[(p.page-1)*8+index],'Select a preset first')
    -- Reload at confirmation so replaced/imported files never apply stale values.
    local value=store.load(p.folder,entry.file)
    local bridge=require('selection_bridge'); assert(bridge.api.active(s.widget),'Creator no longer active')
    local dm=FindFirstOf('RODDataManager'); assert(valid(dm),'Appearance data manager unavailable')
    local assets=dm:GetAvatarCustomizeData(); assert(valid(assets),'Appearance assets unavailable')
    for field,map in pairs({HeadGearID='HeadGearPartsDataAsMap',HeadID='JawPartsDataAsMap',MoleID='MolePartsDataAsMap',FrecklesID='FrecklesPartsDataAsMap'}) do
        local id=value.parts[field]; assert(id==-1 or assets[map]:Contains(id),'Preset uses unavailable '..field)
    end
    for field,map in pairs({Eyebrows='EyebrowPartsDataAsMap',Eyeline='EyelinePartsDataAsMap',Pupil='PupilPartsDataAsMap',Nose='NosePartsDataAsMap'}) do
        local id=value.appearance[field]; assert(id==-1 or assets[map]:Contains(id),'Preset uses unavailable '..field)
    end
    bridge.api.commit(s.widget,value)
    p.log('Saved preset applied: '..entry.name)
    M.back(s)
end
function M.attach(s,folder,log)
    if s.presetLibrary then return end
    local lib=StaticFindObject('/Script/UMG.Default__WidgetBlueprintLibrary')
    local template=StaticFindObject('/Game/ROD/Widget/Cockpit/Information/WBP_DialogWindow.WBP_DialogWindow_C')
    assert(valid(template),'Preset browser dialog template unavailable')
    local w=lib:Create(H.GetWorld(),template,s.controller); assert(valid(w),'Could not create preset browser')
    local p={widget=w,folder=folder,log=log,rows={},labels={},down={},entries={},page=1}
    s.presetLibrary=p
    local ok,err=pcall(function()
        local tree=w.WidgetTree; local canvas=construct('CanvasPanel',tree); tree.RootWidget=canvas
        p.toggle=construct('Button',tree)
        p.toggle:SetBackgroundColor({R=1,G=1,B=1,A=0})
        p.toggle:SetToolTipText(FText('Saved presets'))
        local icon=construct('CanvasPanel',tree); p.toggle:SetContent(icon)
        local function line(x,y,width,height,angle)
            local bar=construct('Border',tree)
            bar:SetBrushColor({R=0.95,G=0.76,B=0.30,A=1})
            local slot=icon:AddChildToCanvas(bar)
            slot:SetPosition({X=x,Y=y}); slot:SetSize({X=width,Y=height})
            if angle then bar:SetRenderTransformAngle(angle) end
        end
        line(0,0,44,2); line(0,42,44,2)
        line(0,0,2,44); line(42,0,2,44)
        line(22,14,4,24)
        line(12,15,17,4,-45); line(21,15,17,4,45)
        place(canvas,p.toggle,0.374,0.855,48,48)
        p.toggle.Slot:SetPosition({X=4.8,Y=0}) -- Ten percent of the icon width.
        p.panel=construct('Border',tree); p.panel:SetBrushColor({R=0.02,G=0.02,B=0.035,A=0.99})
        p.panel:SetPadding({Left=22,Top=18,Right=22,Bottom=18}); place(canvas,p.panel,0.15,0.19,520,610)
        local box=construct('VerticalBox',tree); p.panel:SetContent(box)
        box:AddChildToVerticalBox(caption(tree,'Saved presets'))
        box:AddChildToVerticalBox(caption(tree,'Click a preset to apply it.'))
        for i=1,8 do p.rows[i],p.labels[i]=button(tree,'',box) end
        p.message=caption(tree,''); box:AddChildToVerticalBox(p.message)
        p.save=button(tree,'Save current appearance',box)
        p.previous=button(tree,'Previous page',box); p.next=button(tree,'Next page',box)
        p.back=button(tree,'Close',box); p.panel:SetVisibility(1)
        -- Children receive mouse events; empty canvas never covers the native menu.
        canvas:SetVisibility(4); w:AddToViewport(9000)
        w:SetVisibility(4)
        local function poll()
            if s.presetLibrary~=p then return end
            local good,problem=pcall(function()
                if s.closing or not valid(w) or not valid(s.widget) or not valid(s.controller) then M.detach(s); return end
                local active=s.controller.RODUIManagerRef:GetCurrentMenuWidget()
                if not valid(active) or active:GetFullName()~=s.widget:GetFullName() then M.detach(s); return end
                if require('preset_prompt').state then return end
                local presetTab=s.widget.MainSwitchingTab.TabWidget.CurrentIndex==0
                if not presetTab and s.customPresetsOpen then M.back(s) end
                if p.visibleTab~=presetTab then w:SetVisibility(presetTab and 4 or 1); p.visibleTab=presetTab end
                if not presetTab then return end
                local function clicked(b)
                    local down=b:IsPressed()==true; local name=b:GetFullName()
                    local edge=down and not p.down[name]; p.down[name]=down; return edge
                end
                local toggle=p.toggleRequested; p.toggleRequested=nil
                if clicked(p.toggle) then toggle=true end
                if toggle then if s.customPresetsOpen then M.back(s) else M.open(s) end; return end
                if not s.customPresetsOpen then return end
                if clicked(p.save) then
                    require('preset_prompt').open(require('selection_bridge').api.capture(s.widget),p.folder,p.log,s)
                    return
                end
                local previous=clicked(p.previous)
                local next=clicked(p.next)
                if previous or next then p.page=math.max(1,math.min(math.max(1,math.ceil(#p.entries/8)),p.page+(previous and -1 or 1))); render(p) end
                if clicked(p.back) then M.back(s); return end
                local selected
                for i,b in ipairs(p.rows) do if b:IsVisible() and clicked(b) then selected=i end end
                if selected and #p.entries>0 then M.apply(s,selected) end
            end)
            if not good then
                log('Saved preset browser failed: '..tostring(problem))
                if s.customPresetsOpen then pcall(function() M.back(s) end) end
                if valid(p.message) then p.message:SetText(FText(tostring(problem))) end
            end
            if s.presetLibrary==p then ExecuteInGameThreadWithDelay(16,poll) end
        end
        ExecuteInGameThreadWithDelay(16,poll)
    end)
    if not ok then M.detach(s); error(err) end
end
return M
