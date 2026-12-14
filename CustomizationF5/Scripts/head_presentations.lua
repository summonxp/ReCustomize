-- Render-copy lifecycle only. Native customization and saved AvatarData are untouched.
local M={};local H=require('UEHelpers');local started=false;local logger=print
local function valid(o) local ok,v=pcall(function() return o and o:IsValid() end);return ok and v==true end
local function unwrap(o)
 local ok,v=pcall(function() return o:get() end);return ok and v or o
end
local function same(a,b)
 a,b=unwrap(a),unwrap(b)
 return valid(a) and valid(b) and a:GetFullName()==b:GetFullName()
end
local tickets={}
local selectedMenu,selectedSlot,previewJob
local scanPending=false
local function cinematic(actor,source)
 source=unwrap(source)
 if not valid(actor) or not same(source,H.GetPlayer()) then return end
 local key=actor:GetFullName();local existing=tickets[key]
 if existing and existing.pending then existing.again=true;return end
 local task={pending=true};tickets[key]=task
 for _,delay in ipairs({100,400,1000}) do ExecuteInGameThreadWithDelay(delay,function()
  if tickets[key]~=task then return end
  if delay==1000 then tickets[key]=nil end
  if not valid(actor) or not same(source,H.GetPlayer()) or not same(actor.OriginalAvatar,source) then return end
  local heads=require('elf_head_options')
  local enabled=heads.current_choice()==2
  local ok,result=pcall(function()
   return heads.present(heads.presentationHead(actor),source.PlayerState.AvatarData.Gender,enabled,source.Mesh)
  end)
  if ok and result and enabled and not task.reported then
   task.reported=true;logger('Player cinematic head and skin materials synchronized')
  elseif not ok and enabled and delay==1000 then
   logger('Cinematic head repair: '..tostring(result))
  end
  if delay==1000 and task.again then ExecuteInGameThreadWithDelay(0,function() cinematic(actor,source) end) end
 end) end
end
function M.refreshPlayer()
 if not started then return end
 local player=H.GetPlayer();if not valid(player) then return end
 -- One scan after a character-load/scene event, never an idle scan.
 for _,actor in ipairs(FindAllOf('RODCinematicCharacter') or {}) do
  pcall(function() if valid(actor) and same(actor.OriginalAvatar,player) then cinematic(actor,player) end end)
 end
end
local function requestScan()
 if scanPending then return end
 scanPending=true
 ExecuteInGameThreadWithDelay(100,function()
  scanPending=false
  M.refreshPlayer()
 end)
end
local function currentPreview()
 if valid(selectedMenu) then return unwrap(selectedMenu.OutGameCharacters) end
end
local function preview(actor)
 local slot=selectedSlot
 if slot==nil or not valid(selectedMenu) then return end
 if actor and not same(actor,currentPreview()) then return end
 if previewJob then return end
 local task={}
 previewJob=task
 for _,delay in ipairs({100,500,1200}) do ExecuteInGameThreadWithDelay(delay,function()
  if previewJob~=task then return end
  if delay==1200 then previewJob=nil end
  -- The menu can replace its actor asynchronously after the slot receives focus.
  local displayed=currentPreview()
  if not valid(displayed) then return end
  local ok,err=pcall(function()
   local hero,previewGender
   local resources=displayed.ResourceManager
   if valid(resources) then
    if not resources:HasLoadCompleted() then return end
    local data=resources.AvatarData
    hero=data.HeroName
    if type(hero)~='string' then hero=hero:ToString() end
    previewGender=data.Gender
    if hero=='' or (previewGender~=0 and previewGender~=1) then return end
   end
   local choice,gender,profile=require('extras_store').readSlot(slot,hero,previewGender)
   local heads=require('elf_head_options')
   local head=heads.presentationHead(displayed)
   if choice==nil then
    heads.present(head,nil,false)
    if not task.reported then task.reported=true;logger('No Extras preview record for slot '..slot..'; load and save this character once') end
    return
   end
   local ready=heads.present(head,gender,choice==2,nil,profile)
   if ready and not task.reported then task.reported=true;logger('Character-select Extras synchronized for slot '..slot..': ears='..choice) end
  end)
  if not ok and delay==1200 then logger('Character-select head repair: '..tostring(err)) end
 end) end
end
local function selectSlot(menu,slot)
 if type(slot)~='number' or slot%1~=0 or slot<0 or slot>=128 then return end
 if slot~=selectedSlot or not same(menu,selectedMenu) then
  selectedSlot=slot;selectedMenu=menu;previewJob=nil
 end
 preview()
end
function M.start(log)
 logger=log or print;if started then return end;started=true
 local function hook(event,fn,scriptEvent)
  local ok,err=pcall(function()
   local path=event:sub(1,1)=='/' and event or '/Script/ROD.'..event
   local function notify(ctx,...)
    local done,problem=pcall(fn,ctx:get(),...)
    if not done then logger('Head copy notification '..event..': '..tostring(problem)) end
   end
   if scriptEvent then RegisterHook(path,notify) else RegisterHook(path,function() end,notify) end
  end)
  logger((ok and 'Head copy hook ready: ' or 'Head copy hook unavailable: ')..event..(ok and '' or ' '..tostring(err)))
 end
 for _,event in ipairs({'CopyAvatar','CopyCharacter'}) do
  hook('RODCinematicCharacter:'..event,function(actor,source) cinematic(actor,source:get()) end)
 end
 hook('RODCinematicCharacter:NotifyChangeMesh',function(actor) cinematic(actor,actor.OriginalAvatar) end)
 for _,event in ipairs({'LoadCompleted','OnDoneBakeMorphs'}) do
  hook('FlowNode_SpawnCinematicCharacter:'..event,function()
   requestScan()
  end)
 end
 -- The native character-copy helpers can bypass reflected hooks. Cinematic
 -- mode is a separate controller notification; follow it with bounded scans.
 for _,event in ipairs({'/Script/Engine.PlayerController:SetCinematicMode','/Script/Engine.PlayerController:ClientSetCinematicMode'}) do
  hook(event,function(controller)
   if not same(controller,H.GetPlayerController()) then return end
   for _,delay in ipairs({100,700,1800}) do ExecuteInGameThreadWithDelay(delay,requestScan) end
  end)
 end
 -- Shared sequence paths cover pooled/rebound actors independently of spawn.
 for _,event in ipairs({
  'FlowNode_RODPlayLevelSequence:LoadSequenceCompleted',
  'FlowNode_RODPlayLevelSequence:StartPlaySequence',
  'RODAT_PlayCinematicSequence:PlayCinematicSequence',
  'RODLevelSequenceActor:BindActor',
  'RODLevelSequenceActor:OnPrePlay',
  'RODLevelSequenceActor:OnPlay',
  'RODLevelSequenceActor:OnChangeCameraCut'
 }) do hook(event,function() requestScan() end) end
 -- Native completion notifications from the live source affect its render copies.
 for _,event in ipairs({'PostCreateCharaterMeshes','AvataDataLoadingCompleted'}) do
  hook('RODAvatarCharacter:'..event,function(source)
   if same(source,H.GetPlayer()) then requestScan() end
  end)
 end
 hook('RODAvatarResourceManager:SettingRootSkeletalMeshComponentAsset',function(_,parameter)
  local mesh=unwrap(parameter);if not valid(mesh) then return end
  local owner=mesh:GetOwner()
  if same(owner,H.GetPlayer()) then requestScan();return end
  if same(owner,currentPreview()) then preview(owner);return end
  local ok,source=pcall(function() return unwrap(owner.OriginalAvatar) end)
  if ok and same(source,H.GetPlayer()) then cinematic(owner,source) end
 end)
 hook('RODSaveDataSelectMenuWidgetBase:SetSelectDataCurrent',function(menu,index)
  selectSlot(menu,index:get())
 end,true)
 hook('RODSaveDataSelectMenuWidgetBase:SetMenuItemWidgetsDelegate',function(menu)
  if not same(menu,selectedMenu) then selectedMenu=menu;selectedSlot=nil;previewJob=nil end
  for _,delay in ipairs({100,500,1200}) do ExecuteInGameThreadWithDelay(delay,function()
   if selectedSlot~=nil or not same(selectedMenu,menu) then return end
   local entries=menu.MenuItemWidgets
   for i=1,math.min(#entries,128) do
    local item=unwrap(entries[i])
    if valid(item) and item:GetItemState()==2 then selectSlot(menu,item:GetItemIndex());return end
   end
  end) end
 end)
 -- The native focus delegate also fires when a derived menu overrides the
 -- script event. Match the actual menu entry before reading its saved slot.
 hook('RODSaveDataSelectMenuWidgetBase:FocusDataList',function(menu,parameter)
  local item=unwrap(parameter)
  local entries=menu.MenuItemWidgets
  for i=1,math.min(#entries,128) do
   if same(entries[i],item) then selectSlot(menu,item:GetItemIndex());return end
  end
 end)
 for _,event in ipairs({'LoadCompleted','SettingMesh','SettingBodyMesh'}) do
  hook('RODOutGameCharacterBase:'..event,function(actor)
   preview(actor)
  end)
 end
 for _,event in ipairs({'LoadingCompleted','InitializeCompleted','BakeCompleted','OnDoneBakeMorphs'}) do
  hook('RODOutGameCharacter:'..event,function(actor) preview(actor) end)
 end
 -- Construction notifications do not depend on the native helper calling
 -- ProcessEvent. Wait for OriginalAvatar and head setup, then repair by identity.
 local notified,problem=pcall(function()
  assert(type(NotifyOnNewObject)=='function','Object construction notification unavailable')
  NotifyOnNewObject('/Script/ROD.RODCinematicCharacter',function(actor)
   for _,delay in ipairs({250,750,1500,3000,6000}) do
    ExecuteInGameThreadWithDelay(delay,function()
     if not valid(actor) then return end
     local ok,err=pcall(function()
      local source=unwrap(actor.OriginalAvatar)
      if same(source,H.GetPlayer()) then cinematic(actor,source) end
     end)
     if not ok then logger('Cinematic construction repair: '..tostring(err)) end
    end)
   end
  end)
 end)
 logger(notified and 'Cinematic construction notification ready' or 'Cinematic construction notification unavailable: '..tostring(problem))
 logger('Extras render-copy support ready')
end
return M
