-- Extras main category: native tab appearance with independent addon pages.
local M={}
local H=require('UEHelpers')
local registry=require('extras_registry')
local deviceFocus=require('creator_device_focus')
local source=debug.getinfo(1,'S').source:gsub('^@',''):gsub('\\','/')
local folder=assert(source:match('^(.*)/Scripts/extras_menu%.lua$'))
local textures={}; local providersLoaded=false
-- Virtual input kinds polled by the Extras page; constant tables, not rebuilt every tick.
local BASELINE_KINDS={1,2,5,6,8,9,13,14,15,16,17,18,19,20}
local ACTION_KINDS={1,2,6,9,13,14,15,16,17,18,19,20}
local function valid(o) local ok,v=pcall(function() return o and o:IsValid() end); return ok and v==true end
local function name(o) return valid(o) and o:GetFullName() or '<none>' end
local function unwrap(o) if valid(o) then return o end; local ok,v=pcall(function() return o:get() end); return ok and v or o end
local function array(a) local t={}; for i=1,#a do t[i]=unwrap(a[i]) end; return t end
local function setArray(o,key,t) o[key]:Empty(); o[key]=t; assert(#o[key]==#t,'Extras array registration failed: '..key) end
local function make(tree,cls) return assert(StaticConstructObject(assert(StaticFindObject('/Script/UMG.'..cls)),tree,0,0,0,false,false,nil,nil,nil)) end
local white={R=.94,G=.93,B=.85,A=1}; local gold={R=1,G=.72,B=.02,A=1}; local gray={R=.25,G=.24,B=.20,A=1}
local function caption(tree,value)
 local t=make(tree,'TextBlock'); t:SetText(FText(value)); t:SetColorAndOpacity({SpecifiedColor=white,ColorUseRule=0}); return t
end
local function texture(path)
 if not textures[path] or not valid(textures[path]) then
  textures[path]=StaticFindObject('/Script/Engine.Default__KismetRenderingLibrary'):ImportFileAsTexture2D(H.GetWorld(),path)
 end
 return assert(valid(textures[path]) and textures[path],'Extras image unavailable: '..path)
end
local function button(tree,content)
 local b=make(tree,'Button'); b.IsFocusable=false; b:SetBackgroundColor({R=1,G=1,B=1,A=0})
 -- Keep the native button style intact. This UE4SS build can crash while
 -- copying nested Slate style structs; ordinary content-slot setters are safe.
 local slot=b:SetContent(content)
 if valid(slot) then
  slot:SetPadding({Left=0,Top=0,Right=0,Bottom=0}); slot:SetHorizontalAlignment(0); slot:SetVerticalAlignment(0)
 end
 return b
end
-- Four thin strokes; the center always stays transparent (no solid box).
local function outlined(tree,content,width,height)
 local size=make(tree,'SizeBox'); size:SetWidthOverride(width); size:SetHeightOverride(height)
 local overlay=make(tree,'Overlay'); size:SetContent(overlay); overlay:AddChildToOverlay(content)
 local canvas=make(tree,'CanvasPanel'); canvas:SetVisibility(3); overlay:AddChildToOverlay(canvas)
 local lines={}
 for _,rect in ipairs({{0,0,width,1},{0,height-1,width,1},{0,0,1,height},{width-1,0,1,height}}) do
  local line=make(tree,'Border'); line:SetBrushColor(gray); lines[#lines+1]=line
  local slot=canvas:AddChildToCanvas(line); slot:SetPosition({X=rect[1],Y=rect[2]}); slot:SetSize({X=rect[3],Y=rect[4]})
 end
 return size,lines
end
local function fittedImage(tree,path)
 local image=make(tree,'Image'); image:SetBrushFromTexture(texture(path),false); image:SetVisibility(3)
 local fit=make(tree,'ScaleBox'); fit:SetStretch(2); fit:SetContent(image)
 return fit
end
local function extrasTabVisual(p)
 -- Extras uses its neutral supplied icon. Remove the native gold selection
 -- overlay and triangle, including after a switch to another main category.
 p.item:SetItemState(1); p.item:UpdateItemState(1); p.item:StopAllAnimations()
 for _,key in ipairs({'Cursor_Current'}) do
  local widget=p.item[key]
  if valid(widget) then widget:SetVisibility(1); widget:SetRenderOpacity(0) end
 end
 p.item.TabIcon:SetColorAndOpacity({R=1,G=1,B=1,A=1})
 if valid(p.item.Current) then p.item.Current:SetVisibility(1); p.item.Current:SetRenderOpacity(0) end
 if valid(p.item.Box) then p.item.Box:SetColorAndOpacity({R=.7,G=.7,B=.7,A=1}) end
end
local function uiSound(p,kind)
 local ok,err=pcall(function()
  local played=p.session.widget:PlayUISound(kind)
  if played==true then return end
  -- A runtime addon can have no entry in the creator's native sound preset.
  -- Fall back to the game's loaded menu events, never replacement audio.
  local eventName=kind==1 and 'Play_UI_InventoryMenu_Select' or
   kind==2 and 'Play_UI_InventoryMenu_BackOut' or 'Play_UI_InventoryMenu_Move'
  local path='/Game/WwiseAudio/Events/UI/UI_Global/'..eventName..'.'..eventName
  local event=StaticFindObject(path)
  if not valid(event) and type(LoadAsset)=='function' then event=LoadAsset(path) end
  assert(valid(event),'Native menu sound event unavailable: '..eventName)
  local audio=StaticFindObject('/Script/AkAudio.Default__AkGameplayStatics')
  audio:PostEventAtLocation(event,{X=0,Y=0,Z=0},{Pitch=0,Yaw=0,Roll=0},p.session.controller)
 end)
 if not ok and not p.soundError then p.soundError=true; p.log('Extras UI sound: '..tostring(err)) end
end
local function rgbHighlight(p,enabled)
 if enabled then
  p.rgbPhase=(p.rgbPhase or 0)+.033
  local phase=p.rgbPhase*1.25
  p.item.Current:SetVisibility(3); p.item.Current:SetRenderOpacity(1)
  p.item.Current:SetColorAndOpacity({R=.40+.35*math.sin(phase),
   G=.40+.35*math.sin(phase+2.094395),B=.40+.35*math.sin(phase+4.188790),A=1})
 elseif p.rgbActive then p.item.Current:SetVisibility(1); p.item.Current:SetRenderOpacity(0) end
 p.item.TabIcon:SetColorAndOpacity({R=1,G=1,B=1,A=1})
 p.rgbActive=enabled
end
local function tintOutline(lines,color) for _,line in ipairs(lines) do line:SetBrushColor(color) end end
local function bar(tree,parent)
 local size=make(tree,'SizeBox'); size:SetHeightOverride(2)
 local border=make(tree,'Border'); border:SetBrushColor(gold); size:SetContent(border)
 parent:AddChildToVerticalBox(size):SetPadding({Left=0,Top=12,Right=0,Bottom=12})
end
local function textValue(value) return type(value)=='string' and value or value:ToString() end
local function headers(p,title,subtitle)
 local tree=p.session.widget.WidgetTree
 local path=name(tree):match('^[^ ]+ (.+)$')
 local header=path and StaticFindObject(path..'.Header')
 if not valid(header) or not valid(header.WidgetTree) then return end
 local headerPath=name(header.WidgetTree):match('^[^ ]+ (.+)$')
 p.mainText=StaticFindObject(headerPath..'.MainTitle'); p.subText=StaticFindObject(headerPath..'.Subtitle')
 if not valid(p.subText) then p.subText=StaticFindObject(headerPath..'.SubTitle') end
 if not p.headerSaved then
  p.headerSaved=true
  if valid(p.mainText) then p.oldMain=textValue(p.mainText:GetText()) end
  if valid(p.subText) then p.oldSub=textValue(p.subText:GetText()) end
 end
 if valid(p.mainText) then p.mainText:SetText(FText(title)) end
 if valid(p.subText) then
  p.subText:SetText(FText(subtitle)); p.subText:SetVisibility(3)
  local parent=p.subText:GetParent(); if valid(parent) then parent:SetVisibility(4) end
 end
 p.textArrow=StaticFindObject(headerPath..'.TextArrow')
 if valid(p.textArrow) then p.textArrow:SetVisibility(3) end
end
local function restoreHeader(p)
 if p.headerSaved then
  if valid(p.mainText) and p.oldMain then p.mainText:SetText(FText(p.oldMain)) end
  if valid(p.subText) and p.oldSub then p.subText:SetText(FText(p.oldSub)) end
 end
 p.headerSaved=nil
end
local function appliedIndex(page)
 if #page.choices==0 then return nil end
 local current=page.current()
 if type(current)=='number' and current%1==0 and current>=1 and current<=#page.choices then return current end
 return nil
end
local function updateApplied(p)
 p.applied=appliedIndex(p.pages[p.page])
 for i,card in ipairs(p.cards) do
  card.marker:SetVisibility(i==p.applied and 3 or 1)
  card.button:SetToolTipText(FText(p.pages[p.page].choices[i].label..(i==p.applied and ' (Applied)' or '')))
 end
end
local function appliedMarker(tree)
 local image=make(tree,'Image')
 image:SetBrushFromTexture(texture(folder..'/assets/extras_applied_check.png'),false)
 image:SetVisibility(3)
 local box=make(tree,'SizeBox'); box:SetWidthOverride(24); box:SetHeightOverride(24); box:SetContent(image)
 return box
end
local function render(p)
 local page=p.pages[p.page]
 for i,tab in ipairs(p.subtabs) do tintOutline(tab.outline,i==p.page and gold or gray) end
 p.cardsPanel:ClearChildren(); p.cards={}
 p.applied=appliedIndex(page); p.focus=p.applied or (#page.choices>0 and 1 or 0)
 for i,choice in ipairs(page.choices) do
  local content=make(p.tree,'VerticalBox')
  local size=make(p.tree,'SizeBox'); size:SetWidthOverride(106); size:SetHeightOverride(106)
  if choice.image then
   size:SetContent(fittedImage(p.tree,choice.image))
  else size:SetContent(caption(p.tree,choice.label)) end
  content:AddChildToVerticalBox(size)
  local overlay=make(p.tree,'Overlay'); overlay:AddChildToOverlay(content)
  local marker=appliedMarker(p.tree); marker:SetVisibility(1)
  local markerSlot=overlay:AddChildToOverlay(marker)
  markerSlot:SetHorizontalAlignment(3); markerSlot:SetVerticalAlignment(3)
  local b=button(p.tree,overlay); b:SetToolTipText(FText(choice.label))
  local frame,outline=outlined(p.tree,b,108,108)
  p.cardsPanel:AddChildToUniformGrid(frame,math.floor((i-1)/5),(i-1)%5)
  p.cards[i]={button=b,frame=frame,outline=outline,marker=marker}
 end
 updateApplied(p)
 headers(p,'Extras',page.title)
 p.message:SetText(FText(page.description or ''))
 p.lastFocus=nil
end
local function shortError(err)
 local text=tostring(err):gsub('^.-:%d+: ','')
 if #text>90 then text=text:sub(1,87)..'...' end
 return text
end
local function apply(p,index)
 local page=p.pages[p.page]
 local ok,err=pcall(page.apply,index,{session=p.session,log=p.log})
 p.message:SetText(FText(ok and '' or ('Could not apply option: '..shortError(err))))
 if ok then
  updateApplied(p); uiSound(p,1)
 else p.log('Extras '..page.id..': '..tostring(err)) end
end
function M.owns() return false end -- Extras never passes native appearance input widgets to the bridge.
function M.detach(s)
 local p=s and s.extrasMenu; if not p then return end
 s.extrasMenu=nil; s.customEarsOpen=nil; s.customExtrasOpen=nil
 deviceFocus.detach(s)
 pcall(restoreHeader,p)
 if valid(p.main) and valid(p.tab) then
  if p.tab.CurrentIndex==4 then p.tab.CurrentIndex=p.previousMain or 0; p.main.Switcher:SetActiveWidgetIndex(p.tab.CurrentIndex) end
  pcall(setArray,p.main,'TabFields',p.oldFields); pcall(setArray,p.tab,'TabItems',p.oldItems)
 end
 for _,w in ipairs({p.mainOverlay,p.item,p.canvas,p.field}) do if valid(w) then pcall(function() w:RemoveFromParent() end) end end
end
function M.attach(s,heads,log)
 if s.extrasMenu then return end
 if not registry.hasBuiltIn then
  registry.register({id='recustomize.ears',title='Ears',order=0,icon=folder..'/assets/ears_tab_icon.png',
   choices={{label='Human',image=folder..'/assets/ears_human.png'},{label='Elf',image=folder..'/assets/ears_elf.png'}},
   current=heads.current_choice,apply=function(index,context) heads.select(index,context.log) end})
  for _,entry in ipairs({{'hats','Hats',10},{'horns','Horns',20},{'tails','Tails',30}}) do
   registry.register({id='recustomize.'..entry[1],title=entry[2],order=entry[3],kind='info',reserved=true,
    icon=folder..'/assets/extras_'..entry[1]..'.png',
    description='No '..entry[1]..' options are installed for Extras yet.'})
  end
  registry.register({id='recustomize.add_category',title='More Categories',order=10000,kind='info',
   icon=folder..'/assets/extras_add.png',
   description='Made for modders. Add your own Extras category, or provide options for Hats, Horns and Tails. See EXTRAS-ADDONS.md included with ReCustomize.'})
  registry.hasBuiltIn=true
 end
 if not providersLoaded then
  providersLoaded=true
  for _,module in ipairs(require('extras_providers')) do
   local ok,err=pcall(function() local provider=require(module); provider(registry,{folder=folder}) end)
   if not ok then log('Extras provider '..tostring(module)..' skipped: '..tostring(err)) end
  end
 end
 local main=s.widget.MainSwitchingTab; local tab=main.TabWidget
 local oldItems,oldFields=array(tab.TabItems),array(main.TabFields)
 assert(#oldItems==4 and #oldFields==4,'Unexpected main category layout')
 local p={session=s,main=main,tab=tab,oldItems=oldItems,oldFields=oldFields,log=log,pages=registry.list(),page=1,down={}}
 s.extrasMenu=p
 local ok,err=pcall(function()
  local lib=StaticFindObject('/Script/UMG.Default__WidgetBlueprintLibrary')
  p.item=lib:Create(H.GetWorld(),oldItems[3]:GetClass(),s.controller)
  p.field=lib:Create(H.GetWorld(),oldFields[3]:GetClass(),s.controller)
  assert(valid(p.item) and valid(p.field),'Extras native tab allocation failed')
  p.item.ItemIndex=4; p.item:SetOwnerInputWidget(tab); p.item:SetItemState(1); p.item:SetMultiSelect(false)
  p.item:SetToolTipText(FText('Extras'))
  assert(valid(p.item.TabIcon),'Extras native tab image unavailable')
  p.item.TabIcon:SetBrushFromTexture(texture(folder..'/assets/extras_tab_icon.png'),false)
  assert(valid(p.item.Current),'Native Extras circle layer unavailable')
  p.item.Current:SetBrushFromTexture(texture(folder..'/assets/extras_rgb_ring_thick.png'),false)
  p.item.TabIcon:SetVisibility(3)
  if valid(p.item.TabName) then p.item.TabName:SetVisibility(1) end
  p.tree=p.field.WidgetTree
  -- Preserve the Head Blueprint root and its native subtab/content slots.
  -- Only replace the copied field's children; never replace the root layout.
  assert(valid(p.field.TabWidget) and valid(p.field.Switcher),'Native Head layout unavailable')
  local tabs=p.field.TabWidget.TabList; tabs:ClearChildren()
  local contentSwitcher=p.field.Switcher; contentSwitcher:ClearChildren()
  p.subtabs={}
  for i,page in ipairs(p.pages) do
   local size=make(p.tree,'SizeBox'); size:SetWidthOverride(60); size:SetHeightOverride(60)
   if page.icon then size:SetContent(fittedImage(p.tree,page.icon)) else size:SetContent(caption(p.tree,page.title)) end
   local b=button(p.tree,size); b:SetToolTipText(FText(page.title))
   local frame,outline=outlined(p.tree,b,64,64)
   tabs:AddChildToHorizontalBox(frame):SetPadding({Left=0,Top=0,Right=6,Bottom=0})
   p.subtabs[i]={button=b,frame=frame,outline=outline}
  end
  p.canvas=make(p.tree,'CanvasPanel')
  local panel=make(p.tree,'Border'); panel:SetBrushColor({R=.13,G=.085,B=.01,A=.38})
  panel:SetPadding({Left=10,Top=12,Right=10,Bottom=12}); p.body=panel
  local panelSlot=p.canvas:AddChildToCanvas(panel)
  panelSlot:SetAnchors({Minimum={X=0,Y=0},Maximum={X=1,Y=1}})
  panelSlot:SetOffsets({Left=0,Top=0,Right=0,Bottom=0})
  local contents=make(p.tree,'VerticalBox'); panel:SetContent(contents)
  p.cardsPanel=make(p.tree,'UniformGridPanel'); p.cardsPanel:SetSlotPadding({Left=0,Top=0,Right=12,Bottom=12})
  local cardSlot=contents:AddChildToVerticalBox(p.cardsPanel); cardSlot:SetHorizontalAlignment(1)
  p.message=caption(p.tree,''); p.message:SetAutoWrapText(true); p.message.Font.Size=16
  contents:AddChildToVerticalBox(p.message)
  for _,bottom in ipairs({false,true}) do
   local line=make(p.tree,'Border'); line:SetBrushColor(gold); line:SetVisibility(3)
   local slot=p.canvas:AddChildToCanvas(line)
   local y=bottom and 1 or 0
   slot:SetAnchors({Minimum={X=0,Y=y},Maximum={X=1,Y=y}})
   slot:SetOffsets({Left=0,Top=bottom and -2 or 0,Right=0,Bottom=2})
  end
  local contentSlot=contentSwitcher:AddChild(p.canvas)
  contentSlot:SetHorizontalAlignment(0); contentSlot:SetVerticalAlignment(0)
  contentSwitcher:SetActiveWidgetIndex(0)
  p.field:SetInputEnable(false)
  -- The copied native tab never receives its original native hover bindings.
  -- A transparent UMG button owns mouse capture; the native tab stays visual.
  p.mainOverlay=make(p.tree,'Overlay')
  p.item:SetVisibility(3)
  p.mainOverlay:AddChildToOverlay(p.item)
  p.mainButton=make(p.tree,'Button'); p.mainButton.IsFocusable=false
  p.mainButton:SetBackgroundColor({R=1,G=1,B=1,A=0})
  local hitSlot=p.mainOverlay:AddChildToOverlay(p.mainButton)
  hitSlot:SetHorizontalAlignment(0); hitSlot:SetVerticalAlignment(0)
  tab.TabList:AddChildToHorizontalBox(p.mainOverlay)
  local fieldSlot=main.Switcher:AddChild(p.field)
  fieldSlot:SetHorizontalAlignment(0); fieldSlot:SetVerticalAlignment(0)
  fieldSlot:SetPadding({Left=0,Top=0,Right=0,Bottom=0})
  p.field:SetRenderScale({X=1,Y=1})
  local items,fields={},{}; for i=1,4 do items[i]=oldItems[i]; fields[i]=oldFields[i] end
  items[5]=p.item; fields[5]=p.field
  setArray(main,'TabFields',fields); setArray(tab,'TabItems',items)
  p.item:SetInputEnable(true)
  deviceFocus.attach(s,log)
  local function edge(key,down) local pressed=down and not p.down[key]; p.down[key]=down; return pressed end
  local function released(button,key) local down=button:IsPressed()==true; local clicked=p.down[key] and not down; p.down[key]=down; return clicked end
  local function poll()
   if s.extrasMenu~=p then return end
   local good,problem=pcall(function()
    if s.closing or not valid(s.widget) or name(s.controller.RODUIManagerRef:GetCurrentMenuWidget())~=name(s.widget) then M.detach(s); return end
    if s.customPresetsOpen or (package.loaded.preset_prompt and package.loaded.preset_prompt.state) then return end
    if deviceFocus.poll(s) then
     -- Rebaseline both input devices without applying the switch press or
     -- manufacturing a click from a mouse button whose capture was released.
     p.down={}
     local manager=s.controller.RODUIManagerRef
     for _,kind in ipairs(BASELINE_KINDS) do p.down[kind]=manager:IsInputPressed(kind)==true end
     p.down.mainClick=p.mainButton:IsPressed()==true
     for i,sub in ipairs(p.subtabs) do p.down['sub'..i]=sub.button:IsPressed()==true end
     for i,card in ipairs(p.cards or {}) do p.down['card'..i]=card.button:IsPressed()==true end
    end
    if released(p.mainButton,'mainClick') and p.mainButton:IsHovered() then
     tab:TabItemClickEvent(p.item,1,1)
     if tab.CurrentIndex~=4 then
      tab.CurrentIndex=4; main.Switcher:SetActiveWidgetIndex(4)
      s.widget:OnMainTabChanged(4); uiSound(p,9)
     end
    end
    if p.lastMainVisual~=tab.CurrentIndex then
     extrasTabVisual(p); p.lastMainVisual=tab.CurrentIndex
    end
    local selected=tab.CurrentIndex==4 and not s.customPresetsOpen
    rgbHighlight(p,selected or p.mainButton:IsHovered())
    if not selected then
     if p.open then restoreHeader(p); s.widget:OnMainTabChanged(tab.CurrentIndex); p.item:SetItemState(1); p.open=false; s.customEarsOpen=nil; s.customExtrasOpen=nil end
     if tab.CurrentIndex<4 then p.previousMain=tab.CurrentIndex end
     return
    end
    s.customExtrasOpen=true; s.customEarsOpen=true -- Existing creator bridge suppresses native edits here.
    local manager=s.controller.RODUIManagerRef
    if not p.open then
     p.open=true; p.layoutFrames=0; p.field:SetInputEnable(false); extrasTabVisual(p); rgbHighlight(p,true)
     for _,item in ipairs(oldItems) do item:SetItemState(1) end
     for _,kind in ipairs(BASELINE_KINDS) do p.down[kind]=manager:IsInputPressed(kind)==true end
     render(p)
    end
    if p.layoutFrames and p.layoutFrames<15 then
     p.layoutFrames=p.layoutFrames+1
     if p.layoutFrames==15 then
      local layoutOK,layoutError=pcall(function()
       local library=StaticFindObject('/Script/UMG.Default__SlateBlueprintLibrary')
       local frame=library:GetLocalSize(main.Switcher:GetCachedGeometry())
       local canvas=library:GetLocalSize(p.canvas:GetCachedGeometry())
       local body=library:GetLocalSize(p.body:GetCachedGeometry())
       log(string.format('Extras layout: frame %.0fx%.0f; canvas %.0fx%.0f; body %.0fx%.0f',frame.X,frame.Y,canvas.X,canvas.Y,body.X,body.Y))
      end)
      if not layoutOK then log('Extras layout measurement unavailable: '..tostring(layoutError)) end
     end
    end
    -- Native hidden template callbacks can rewrite the subtitle after entry.
    -- Keep only our two native header text blocks in sync with the active page.
    if (valid(p.subText) and p.subText:GetVisibility()==1) or
       (valid(p.mainText) and textValue(p.mainText:GetText())~='Extras') or
       (valid(p.subText) and textValue(p.subText:GetText())~=p.pages[p.page].title) then
     headers(p,'Extras',p.pages[p.page].title)
    end
    local actions={}
    for _,kind in ipairs(ACTION_KINDS) do actions[kind]=edge(kind,manager:IsInputPressed(kind)==true) end
    if actions[2] then
     uiSound(p,2)
     tab.CurrentIndex=p.previousMain or 0; main.Switcher:SetActiveWidgetIndex(tab.CurrentIndex); s.widget:OnMainTabChanged(tab.CurrentIndex); return
    end
    for i,sub in ipairs(p.subtabs) do if released(sub.button,'sub'..i) and i~=p.page then p.page=i; render(p); uiSound(p,9) end end
    local pageMove=actions[9] and 1 or (actions[6] and -1 or 0)
    if pageMove~=0 and #p.pages>1 then p.page=((p.page-1+pageMove)%#p.pages)+1; render(p); uiSound(p,pageMove>0 and 9 or 6) end
    local previousFocus=p.focus
    if #p.cards>0 then
    if actions[15] or actions[19] then p.focus=math.min(#p.cards,p.focus+1) end
    if actions[16] or actions[20] then p.focus=math.max(1,p.focus-1) end
    if actions[14] or actions[18] then p.focus=math.min(#p.cards,p.focus+5) end
    if actions[13] or actions[17] then p.focus=math.max(1,p.focus-5) end
    end
    local clicked=nil
    for i,card in ipairs(p.cards) do if released(card.button,'card'..i) then p.focus=i; clicked=i end end
    if p.focus~=previousFocus and not clicked then
     local kind=actions[15] and 15 or actions[19] and 19 or actions[16] and 16 or actions[20] and 20 or
      actions[14] and 14 or actions[18] and 18 or actions[13] and 13 or 17
     uiSound(p,kind)
    end
    if p.lastFocus~=p.focus then
     for i,card in ipairs(p.cards) do tintOutline(card.outline,i==p.focus and gold or gray) end
     p.lastFocus=p.focus
    end
    if #p.cards>0 and (clicked or actions[1]) then apply(p,clicked or p.focus) end
   end)
   if not good then log('Extras stopped: '..tostring(problem)); M.detach(s); return end
   if s.extrasMenu==p then ExecuteInGameThreadWithDelay(33,poll) end
  end
  ExecuteInGameThreadWithDelay(33,poll)
  log('Extras main category registered with '..#p.pages..' page(s); native Head remains unchanged')
 end)
 if not ok then M.detach(s); error(err) end
end
return M
