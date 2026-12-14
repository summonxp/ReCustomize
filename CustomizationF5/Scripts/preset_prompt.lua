-- Preset naming dialog; exclusively owns text input until save/cancel.
local M={}
local H=require('UEHelpers')
local function valid(o) return o and o:IsValid() end
local function construct(cls,tree) return assert(StaticConstructObject(assert(StaticFindObject('/Script/UMG.'..cls)),tree,0,0,0,false,false,nil,nil,nil)) end
local function text(s) return FText(s) end
function M.close()
    local s=M.state; M.state=nil; if not s then return end
    if valid(s.widget) then pcall(function() s.widget:RemoveFromParent() end) end
    for i=#(s.suspendedInputs or {}),1,-1 do
        local item=s.suspendedInputs[i]
        if valid(item.widget) then pcall(function() item.widget:SetInputEnable(item.enabled) end) end
    end
    if s.owner then
        if not s.owner.closing and s.owner.presetLibrary then
            local p=s.owner.presetLibrary
            p.widget:SetVisibility(4)
            StaticFindObject('/Script/UMG.Default__WidgetBlueprintLibrary'):SetInputMode_UIOnlyEx(s.controller,p.widget,0,true)
            p.widget:SetKeyboardFocus()
            require('preset_library').open(s.owner)
        end
        return
    end
    if valid(s.controller) then
        if s.moveLocked then s.controller:SetIgnoreMoveInput(false) end
        if s.lookLocked then s.controller:SetIgnoreLookInput(false) end
        if s.pawnDisabled and valid(s.pawn) then s.pawn:EnableInput(s.controller) end
        s.controller.bShowMouseCursor=s.cursor
        StaticFindObject('/Script/UMG.Default__WidgetBlueprintLibrary'):SetInputMode_GameOnly(s.controller,true)
    end
end
function M.open(value,folder,log,owner)
    assert(not M.state,'Preset prompt already open')
    local controller=H.GetPlayerController(); local pawn=H.GetPlayer(); assert(valid(controller) and valid(pawn),'Load into gameplay first')
    if not owner then assert(not valid(controller.RODUIManagerRef:GetCurrentMenuWidget()),'Close other menus first')
    else assert(owner.customPresetsOpen and valid(owner.widget),'Preset browser is closed') end
    local template=StaticFindObject('/Game/ROD/Widget/Cockpit/Information/WBP_DialogWindow.WBP_DialogWindow_C')
    assert(valid(template),'Dialog template unavailable')
    local lib=StaticFindObject('/Script/UMG.Default__WidgetBlueprintLibrary')
    local w=lib:Create(H.GetWorld(),template,controller); assert(valid(w),'Could not create preset prompt')
    local s={controller=controller,pawn=pawn,widget=w,cursor=controller.bShowMouseCursor,stage='ask',value=value,folder=folder,log=log,choice=1,owner=owner}
    M.state=s
    local ok,err=pcall(function()
        s.suspendedInputs={}
        local function suspend(widget)
            local enabled=widget:IsInputEnable()
            s.suspendedInputs[#s.suspendedInputs+1]={widget=widget,enabled=enabled}
            widget:SetInputEnable(false)
        end
        -- Suspend native input dispatch as well as Slate's widget enabled state.
        -- The naming dialog's ordinary UMG controls receive input exclusively.
        if owner then
            suspend(owner.widget)
            suspend(owner.presetLibrary.widget)
            owner.presetLibrary.widget:SetVisibility(1)
        end
        suspend(w)
        local tree=w.WidgetTree; assert(valid(tree),'Dialog widget tree unavailable')
        local canvas=construct('CanvasPanel',tree); tree.RootWidget=canvas
        -- The native dialog template can inherit hit-test-invisible visibility.
        -- Keep containers transparent to hit testing, but allow their children.
        canvas:SetVisibility(4)
        local border=construct('Border',tree); border:SetBrushColor({R=0.025,G=0.025,B=0.04,A=0.98}); border:SetPadding({Left=28,Top=24,Right=28,Bottom=24})
        local slot=canvas:AddChildToCanvas(border); slot:SetAnchors({Minimum={X=0.5,Y=0.5},Maximum={X=0.5,Y=0.5}}); slot:SetAlignment({X=0.5,Y=0.5}); slot:SetSize({X=660,Y=310}); slot:SetPosition({X=0,Y=0})
        border:SetVisibility(4)
        local box=construct('VerticalBox',tree); border:SetContent(box); box:SetVisibility(4)
        s.title=construct('TextBlock',tree); s.title:SetText(text('Save this appearance as a preset?')); box:AddChildToVerticalBox(s.title)
        s.entry=construct('EditableTextBox',tree); s.entry:SetText(text('My Preset')); s.entry:SetIsReadOnly(false); s.entry:SetIsEnabled(true); s.entry:SetVisibility(1); box:AddChildToVerticalBox(s.entry)
        s.entry.ClearKeyboardFocusOnCommit=false
        s.entry.SelectAllTextWhenFocused=false
        s.message=construct('TextBlock',tree); s.message:SetText(text('Choose Yes or No.')); box:AddChildToVerticalBox(s.message)
        local row=construct('HorizontalBox',tree); box:AddChildToVerticalBox(row)
        s.buttons={}; s.labels={}
        for i,label in ipairs({'Yes','No'}) do
            local button=construct('Button',tree); button.IsFocusable=false
            local caption=construct('TextBlock',tree); caption:SetText(text(label)); button:SetContent(caption); row:AddChildToHorizontalBox(button); s.buttons[i]=button; s.labels[i]=caption
        end
        w:SetIsEnabled(true); w:SetVisibility(4); w:AddToViewport(10000)
        if not owner then
        controller:SetIgnoreMoveInput(true); s.moveLocked=true
        controller:SetIgnoreLookInput(true); s.lookLocked=true
        pawn:DisableInput(controller); s.pawnDisabled=true
        end
        controller.bShowMouseCursor=true; lib:SetInputMode_UIOnlyEx(controller,w,0,true); w:SetKeyboardFocus()
        local function choose(index)
            if index==2 then M.close(); return end
            if s.stage=='ask' then
                s.stage='name'; s.title:SetText(text('Name your preset')); s.entry:SetVisibility(0); s.labels[1]:SetText(text('Save')); s.labels[2]:SetText(text('Cancel'))
                s.message:SetText(text('Enter a name, then click Save.'))
                s.nameFocusPending=true
                return
            end
            local name=s.entry:GetText():ToString()
            local saved,detail=require('preset_store').save(folder,name,value,s.stage=='overwrite')
            if not saved and detail=='exists' then s.stage='overwrite'; s.title:SetText(text('Replace the existing preset?')); s.labels[1]:SetText(text('Replace')); s.entry:SetIsReadOnly(true); return end
            log('Preset data saved: '..detail); M.close()
        end
        local function poll()
            if M.state~=s then return end
            local done,problem=pcall(function()
                if not valid(w) or not valid(controller) then M.close(); return end
                -- The Yes button is detected on mouse-down. Wait for release so
                -- Slate cannot replace the text-field focus with button focus.
                if s.nameFocusPending and not controller:IsInputKeyDown({KeyName=FName('LeftMouseButton')}) then
                    s.nameFocusPending=nil
                    lib:SetInputMode_UIOnlyEx(controller,s.entry,0,true)
                    s.entry:SetIsReadOnly(false); s.entry:SetIsEnabled(true); s.entry:SetVisibility(0)
                    s.entry:SetUserFocus(controller)
                    s.entry:SetKeyboardFocus()
                    log('Preset name input enabled; dialog visibility='..tostring(w:GetVisibility())..' field enabled='..tostring(s.entry:GetIsEnabled())..' readOnly='..tostring(s.entry.IsReadOnly))
                end
                if s.cancel then M.close(); return end
                local selected=s.accept and s.choice or nil; s.accept=nil
                for i,b in ipairs(s.buttons) do local down=b:IsPressed(); if down and not (s.down or {})[i] then selected=i end; s.down=s.down or {}; s.down[i]=down end
                if selected then local good,msg=pcall(function() choose(selected) end); if not good then s.message:SetText(text(tostring(msg):gsub('^.-:%d+: ',''))) end end
            end)
            if not done then log('Preset dialog failed: '..tostring(problem)); pcall(M.close); return end
            if M.state==s then ExecuteInGameThreadWithDelay(16,poll) end
        end
        ExecuteInGameThreadWithDelay(16,poll)
    end)
    if not ok then pcall(M.close); error(err) end
end
function M.install()
    RegisterKeyBind(0x1B,function() if M.state then M.state.cancel=true end end)
    RegisterKeyBind(0x0D,function() if M.state then M.state.accept=true end end)
    for _,key in ipairs({0x25,0x27}) do RegisterKeyBind(key,function() if M.state and M.state.stage~='name' then M.state.choice=3-M.state.choice end end) end
end
return M
