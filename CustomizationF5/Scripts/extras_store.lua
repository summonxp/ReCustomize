-- Mod-only appearance values, associated with the native character slot/name.
local M={}
local H=require('UEHelpers')
local source=debug.getinfo(1,'S').source:gsub('^@',''):gsub('\\','/')
local folder=assert(source:match('^(.*)/Scripts/extras_store%.lua$'))
local loaded,prepared,job,log=nil,nil,nil,print
local started=false
local function profileKey(slot,hero)
    return (('slot'..slot..'\0'..hero):gsub('.',function(c) return string.format('%02x',c:byte()) end))
end
local function identity()
    local pawn=H.GetPlayer()
    assert(pawn and pawn:IsValid() and pawn:HasAuthority() and pawn.PlayerState:IsValid(),'Local player unavailable')
    local resources=pawn.ResourceManager
    assert(resources and resources:IsValid() and resources:HasLoadCompleted(),'Player loading')
    local slot=H.GetGameInstance().CurrentCharacterSlotIndex
    assert(type(slot)=='number' and slot%1==0 and slot>=0 and slot<128,'Slot unavailable')
    local hero=pawn.PlayerState.AvatarData.HeroName
    if type(hero)~='string' then hero=hero:ToString() end
    assert(type(hero)=='string' and #hero>0 and #hero<100,'Character unavailable')
    return profileKey(slot,hero),pawn:GetFullName()
end
local function path(key) return folder..'/extras-'..key..'.ini' end
local function previewMetadata(key)
    local pawn=H.GetPlayer();local gender=pawn.PlayerState.AvatarData.Gender
    assert(gender==0 or gender==1,'Preview gender unavailable')
    local slot=H.GetGameInstance().CurrentCharacterSlotIndex
    local target=folder..'/extras-slot-'..slot..'.ini'
    local tmp=target..'.tmp';local f=assert(io.open(tmp,'wb'))
    assert(f:write('profile='..key..'\ngender='..gender..'\n'));assert(f:close())
    local backup=target..'.previous';os.remove(backup)
    local old=io.open(target,'rb');if old then old:close();assert(os.rename(target,backup)) end
    local ok,err=os.rename(tmp,target);if not ok then os.rename(backup,target);error(err) end
end
function M.readSlot(slot,hero,previewGender)
    assert(type(slot)=='number' and slot%1==0 and slot>=0 and slot<128,'Invalid preview slot')
    local key,gender
    if type(hero)=='string' and #hero>0 and #hero<100 and (previewGender==0 or previewGender==1) then
        key=profileKey(slot,hero)
        gender=previewGender
    else
        local pointer=io.open(folder..'/extras-slot-'..slot..'.ini','rb');if not pointer then return nil end
        local contents=pointer:read(512);pointer:close()
        key=contents:match('^profile=([0-9a-f]+)\n');gender=tonumber(contents:match('\ngender=([01])\n'))
        if not key or #key>256 or gender==nil then return nil end
    end
    local f=io.open(path(key),'rb');if not f then return nil end
    local value=f:read(1024);f:close()
    return tonumber(value:match('\nears=([12])\n')) or 1,gender,key
end
function M.saveCurrent(expected)
    local key=identity()
    assert(not expected or expected==key,'Character changed during native saving')
    local choice=require('elf_head_options').current_choice()
    assert(choice==1 or choice==2,'Invalid ears choice')
    local target=path(key);local tmp=target..'.tmp';local backup=target..'.previous'
    local f=assert(io.open(tmp,'wb'))
    local wrote,err=f:write('version=1\nears='..choice..'\n');local closed,closeErr=f:close()
    assert(wrote,err);assert(closed,closeErr)
    os.remove(backup)
    local old=io.open(target,'rb')
    if old then old:close();assert(os.rename(target,backup)) end
    local ok,problem=os.rename(tmp,target)
    if not ok then os.rename(backup,target);error(problem) end
    previewMetadata(key)
    log('Extras saved for native character slot')
end
function M.restore()
    local key,pawn=identity();local token=key..'|'..pawn
    if loaded==token then return true end
    local f=io.open(path(key),'rb');local choice=1
    if f then local text=f:read(1024);f:close();choice=tonumber(text:match('\nears=([12])\n')) or 1 end
    local heads=require('elf_head_options')
    if prepared~=token then heads.resetProfile();prepared=token end
    if choice==2 then heads.select(2,log) end
    previewMetadata(key)
    loaded=token
    log('Extras restored for native character slot: ears='..choice)
    return true
end
function M.bind(session)
    M.restore()
    session.extrasProfileKey=identity()
end
function M.schedule()
    if job then return end
    local task={left=60};job=task
    local function tick()
        if job~=task then return end
        local ok=pcall(M.restore)
        if ok then job=nil;return end
        task.left=task.left-1
        if task.left>0 then ExecuteInGameThreadWithDelay(1000,tick)
        else job=nil;log('Extras restore paused until the next character-load event') end
    end
    ExecuteInGameThreadWithDelay(500,tick)
end
function M.start(logger)
    log=logger or print
    if started then return end
    started=true
    for _,event in ipairs({'/Script/ROD.RODAvatarCharacter:AvataDataLoadingCompleted','/Script/ROD.RODPlayerState:OnRep_AvatarData','/Script/Engine.PlayerController:ClientRestart'}) do
        local ok,err=pcall(function() RegisterHook(event,function() end,function() M.schedule() end) end)
        if not ok then log('Extras load notification unavailable: '..tostring(err)) end
    end
    require('head_presentations').start(log)
    M.schedule()
end
return M
