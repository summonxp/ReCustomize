-- CustomizationF5 v1.2.1: edit-triggered updates and current clothing synchronization.
assert(type(ExecuteInGameThreadWithDelay)=='function','CustomizationF5 requires the installed game-thread timer API')
local H = require('UEHelpers')
local schema = require('appearance_schema')
local CLASS = '/Game/ROD/Widget/AvatarCustomize/AvatarCustomize/WBP_AvatarCustomize.WBP_AvatarCustomize_C'
local parts = {'HeadGearID', 'HeadID', 'MoleID', 'FrecklesID'}
local scriptSource=debug.getinfo(1,'S').source:gsub('^@',''):gsub('\\','/')
local presetFolder=scriptSource:match('^(.*)/Scripts/main%.lua$')
assert(presetFolder,'Cannot resolve CustomizationF5 script directory')
presetFolder=presetFolder..'/presets'
local session, undo = nil, nil
local busy, serial = false, 0
local function log(s) print('[CustomizationF5] ' .. tostring(s) .. '\n') end
local function valid(o)
    if o == nil then return false end
    local ok, result = pcall(function() return o:IsValid() end)
    return ok and result == true
end
local function name(o)
    if not valid(o) then return '<none>' end
    local ok,value=pcall(function() return o:GetFullName() end)
    return ok and type(value)=='string' and value or '<none>'
end
local function creator(o)
    return valid(o) and name(o):find('WBP_AvatarCustomize_C ', 1, true) ~= nil
end
local function library()
    local rod = StaticFindObject('/Script/ROD.Default__RODWidgetBPFunctionLibrary')
    assert(valid(rod), 'Native menu library unavailable')
    return rod
end
local function current(controller)
    -- DebugOpenMenu creates a live instance whose handle lookup can be null.
    local manager = controller.RODUIManagerRef
    if valid(manager) then return manager:GetCurrentMenuWidget() end
    return nil
end
local function target()
    local controller = H.GetPlayerController()
    local pawn = H.GetPlayer()
    assert(valid(controller) and valid(pawn), 'Load into gameplay first')
    local ps = pawn.PlayerState
    assert(valid(ps), 'Player state unavailable')
    assert(pawn:HasAuthority(), 'Live test requires local authority')
    return controller, pawn, ps
end
local function checked(v, kind)
    if kind == 'bool' then assert(type(v)=='boolean', 'Invalid appearance boolean')
    else
        assert(type(v)=='number' and v==v and math.abs(v)<1000000, 'Invalid appearance number')
        if kind == 'int' then assert(v%1==0, 'Invalid appearance index') end
    end
    return v
end
local function capture(data)
    local out = {Gender=checked(data.Gender, 'int'), Voice=data.Voice:ToString(), parts={}, appearance={}}
    for _, field in ipairs(parts) do out.parts[field]=checked(data.AvatarPartsData[field], 'int') end
    for _, field in ipairs(schema) do
        local v = data.AppearanceData[field.name]
        if field.kind=='color' then
            out.appearance[field.name]={}
            for _, c in ipairs({'R','G','B','A'}) do out.appearance[field.name][c]=checked(v[c], 'float') end
        else out.appearance[field.name]=checked(v, field.kind) end
    end
    return out
end
local function write(data, value)
    data.Gender=value.Gender
    data.Voice=FName(value.Voice)
    for _, field in ipairs(parts) do data.AvatarPartsData[field]=value.parts[field] end
    for _, field in ipairs(schema) do
        if field.kind=='color' then
            for _, c in ipairs({'R','G','B','A'}) do
                data.AppearanceData[field.name][c]=value.appearance[field.name][c]
            end
        else data.AppearanceData[field.name]=value.appearance[field.name] end
    end
    -- HeroName, GrowthData, PassiveAbilitySkill and replication fields are untouched.
end
local function signature(value)
    local a={tostring(value.Gender), value.Voice}
    for _, field in ipairs(parts) do a[#a+1]=tostring(value.parts[field]) end
    for _, field in ipairs(schema) do
        local v=value.appearance[field.name]
        if field.kind=='color' then
            for _, c in ipairs({'R','G','B','A'}) do a[#a+1]=tostring(v[c]) end
        else a[#a+1]=tostring(v) end
    end
    return table.concat(a, '|')
end
local bodyFields={'Chest','Arms','ForeArms','Hands','Belly','Butts','Hips','Thighs','Legs','Feet'}
local bodyRefreshSerial=0
local bodyRefreshPending=nil
local function loadCurrentAppearance(ps)
    require('equipment_sync').sync(ps,log)
    ps:OnRep_AvatarData()
end
local function refreshBody(ps,before,value,alreadyNotified)
    local changed=before.Gender~=value.Gender
    for _,field in ipairs(bodyFields) do
        if before.appearance[field]~=value.appearance[field] then changed=true; break end
    end
    local headChanged=before.parts.HeadID~=value.parts.HeadID
    if not changed and not headChanged then return end
    local pawn=H.GetPlayer()
    if not valid(pawn) or name(pawn.PlayerState)~=name(ps) then return end
    local pawnName,psName=name(pawn),name(ps)
    -- One timer waits for four quiet ticks; slider changes reset the wait.
    if bodyRefreshPending and bodyRefreshPending.pawn==pawnName and bodyRefreshPending.ps==psName then
        bodyRefreshPending.quiet=4; bodyRefreshPending.notified=alreadyNotified
        bodyRefreshPending.invalidateBody=bodyRefreshPending.invalidateBody or changed; return
    end
    bodyRefreshSerial=bodyRefreshSerial+1
    local ticket=bodyRefreshSerial
    bodyRefreshPending={pawn=pawnName,ps=psName,quiet=4,notified=alreadyNotified,invalidateBody=changed}
    local attempts=0
    local function rebuild()
        if ticket~=bodyRefreshSerial then return end
        local live=H.GetPlayer()
        if not valid(live) or name(live)~=pawnName or name(live.PlayerState)~=psName then bodyRefreshPending=nil; return end
        local ok,err=pcall(function()
            local pending=bodyRefreshPending
            if pending.quiet>0 then
                pending.quiet=pending.quiet-1
                ExecuteInGameThreadWithDelay(100,rebuild); return
            end
            if not pending.notified then
                loadCurrentAppearance(live.PlayerState)
                pending.notified=true; attempts=0
                ExecuteInGameThreadWithDelay(100,rebuild); return
            end
            local resources=live.ResourceManager
            assert(valid(resources),'Avatar resources unavailable')
            if not resources:HasLoadCompleted() then
                attempts=attempts+1
                if attempts<20 then ExecuteInGameThreadWithDelay(100,rebuild)
                else bodyRefreshPending=nil; log('Body mesh refresh skipped: avatar resources still loading') end
                return
            end
            local world=H.GetWorld()
            local gs=world.GameState
            assert(valid(gs),'Game state unavailable for morph cache refresh')
            local hero=live.PlayerState.HeroNumber
            assert(type(hero)=='number' and hero%1==0,'Invalid local hero number')
            -- Native removal keeps SourceMesh and removes other meshes for this hero/kind.
            -- nil keeps none; only this local hero's three body slots are invalidated.
            if pending.invalidateBody then
                for _,kind in ipairs({2,3,4}) do gs:RemoveBakeMorphCache(hero,kind,nil) end
            end
            live:UpdateAvatarMesh()
            bodyRefreshPending=nil
            log('Native appearance mesh refresh requested')
        end)
        if not ok then bodyRefreshPending=nil; log('Body mesh refresh failed: '..tostring(err)) end
    end
    ExecuteInGameThreadWithDelay(100,rebuild)
end
local function nonBodyChanged(before,value)
    if before.Gender~=value.Gender or before.Voice~=value.Voice then return true end
    for _,field in ipairs(parts) do if before.parts[field]~=value.parts[field] then return true end end
    for _,field in ipairs(schema) do
        local body=false
        for _,key in ipairs(bodyFields) do if key==field.name then body=true; break end end
        if not body then
            local a,b=before.appearance[field.name],value.appearance[field.name]
            if field.kind=='color' then
                for _,c in ipairs({'R','G','B','A'}) do if a[c]~=b[c] then return true end end
            elseif a~=b then return true end
        end
    end
    return false
end
local function apply(ps, value)
    local before=capture(ps.AvatarData)
    if signature(before)==signature(value) then return end
    local otherChanged=nonBodyChanged(before,value)
    local ok, err=pcall(function()
        write(ps.AvatarData, value)
        assert(signature(capture(ps.AvatarData))==signature(value), 'Appearance readback mismatch')
        -- Body-only edits keep their latest data but defer native loading/baking.
        if otherChanged then
            loadCurrentAppearance(ps)
            if bodyRefreshPending then bodyRefreshPending.notified=true end
        end
    end)
    if not ok then
        local restored, restoreErr=pcall(function()
            write(ps.AvatarData, before)
            loadCurrentAppearance(ps)
        end)
        error(tostring(err) .. (restored and ' | prior appearance restored' or (' | rollback failed: '..tostring(restoreErr))))
    end
    if before.Voice~=value.Voice then
        local audioOK,audioErr=pcall(function()
            local pawn=H.GetPlayer()
            assert(valid(pawn) and name(pawn.PlayerState)==name(ps),'Voice player changed')
            local head=pawn:GetHeadAkComponent()
            assert(valid(head),'Head audio component unavailable')
            head:SetSwitch(nil,'Switch_Avatar_Voice',value.Voice)
            log('Live voice switch applied: '..value.Voice)
        end)
        if not audioOK then log('Live voice switch failed: '..tostring(audioErr)) end
    end
    refreshBody(ps,before,value,otherChanged)
end
local function seed(widget, value)
    write(widget.AvatarData, value)
    write(widget.LocalAvatarData.AvatarData, value)
end
local function snapshot()
    local controller=H.GetPlayerController()
    log('World='..name(H.GetWorld())..' Controller='..name(controller))
    if valid(controller) then
        local widget=current(controller)
        log('Current menu='..name(widget))
        if creator(widget) then log('Creator working appearance='..signature(capture(widget.LocalAvatarData.AvatarData))) end
        if creator(widget) then require('selection_bridge').diagnostics(log) end
    end
    local pawn=H.GetPlayer()
    if valid(pawn) and valid(pawn.PlayerState) then log('Player appearance='..signature(capture(pawn.PlayerState.AvatarData))) end
end
local function releaseInput(s,restoreGameplay)
    if not s then return end
    local heads=package.loaded.elf_head_options
    if heads then pcall(function() heads.detach(s) end) end
    local prompt=package.loaded.preset_prompt
    if prompt and prompt.state and prompt.state.owner==s then prompt.close() end
    local browser=package.loaded.preset_library
    if browser then pcall(function() browser.detach(s) end) end
    local cameraOK,cameraErr=pcall(function() require('creator_camera').stop(s) end)
    if not cameraOK then log('Inspection camera restore failed: '..tostring(cameraErr)) end
    if not s or not valid(s.controller) then return end
    local c=s.controller
    if s.jumpLocked then
        local restored,err=pcall(function()
            if valid(s.jumpPawn) and name(H.GetPlayer())==name(s.jumpPawn) then
                if s.jumpPawn.JumpMaxCount==0 then s.jumpPawn.JumpMaxCount=s.jumpMaxBefore end
                s.jumpPawn:StopJumping()
            end
        end)
        if restored then s.jumpLocked=false else log('Jump restore failed: '..tostring(err)) end
    end
    if s.pawnInputDisabled then
        local ok,err=pcall(function()
            if valid(s.inputPawn) and name(H.GetPlayer())==name(s.inputPawn) then s.inputPawn:EnableInput(c) end
        end)
        if ok then s.pawnInputDisabled=false else log('Character input restore failed: '..tostring(err)) end
    end
    -- Release only this mod's increments; preserve other systems' input locks.
    if s.moveLocked then
        local ok,err=pcall(function() c:SetIgnoreMoveInput(false) end)
        if ok then s.moveLocked=false else log('Movement unlock failed: '..tostring(err)) end
    end
    if s.lookLocked then
        local ok,err=pcall(function() c:SetIgnoreLookInput(false) end)
        if ok then s.lookLocked=false else log('Look unlock failed: '..tostring(err)) end
    end
    if s.inputOwned and restoreGameplay~=false then
        local ok,err=pcall(function()
            StaticFindObject('/Script/UMG.Default__WidgetBlueprintLibrary'):SetInputMode_GameOnly(c,true)
            if s.originalCaptureMode~=nil then
                StaticFindObject('/Script/Engine.Default__GameplayStatics'):SetViewportMouseCaptureMode(c,s.originalCaptureMode)
            end
            c.bShowMouseCursor=s.cursorBefore or false
        end)
        if ok then s.inputOwned=false else log('Gameplay input restore failed: '..tostring(err)) end
    end
end
local function watchInput(s)
    if s.cleanupTickPending then return end
    s.cleanupTickPending=true
    ExecuteInGameThreadWithDelay(200,function()
            s.cleanupTickPending=false
            if session and session~=s then return end
            if not s.ready then
                if session==s then watchInput(s) end
                return
            end
            if not s.inputOwned and not s.moveLocked and not s.lookLocked and not s.camera and not s.pawnInputDisabled and not s.jumpLocked then return end
            if not valid(s.controller) then return end
            local ok,err=pcall(function()
                local active=current(s.controller)
                if (s.saveCompleted or s.finishMessageEnded or s.finishConfirmed) and s.nativeHidden and name(active)==name(s.widget) and not s.finishCleaned then
                    s.finishCleanupTicks=(s.finishCleanupTicks or 0)+1
                    if s.finishCleanupTicks<3 then return end
                    -- Confirmation has returned through the native completion callback.
                    -- Remove only the debug-opened creator entry left behind afterward.
                    library():AbortMenu(s.controller)
                    s.finishCleaned=true
                    active=current(s.controller)
                    log('Native Finish confirmation completed; cleared leftover creator entry')
                end
                if not valid(active) then
                    s.closing=true
                    releaseInput(s)
                    if session==s then session=nil end
                    log('Creator exited; gameplay input restored by independent cleanup')
                elseif s.nativeClosed then
                    -- A save/confirmation menu can outlive the creator. Release
                    -- our counters without stealing that menu's input focus.
                    releaseInput(s,false)
                end
            end)
            if not ok and not s.cleanupError then s.cleanupError=true; log('Input cleanup check failed: '..tostring(err)) end
            if s.inputOwned or s.moveLocked or s.lookLocked or s.camera or s.pawnInputDisabled or s.jumpLocked then watchInput(s) end
    end)
end
local function cameraInput(s)
    if s.cameraTickPending then return end
    s.cameraTickPending=true
    ExecuteInGameThreadWithDelay(16,function()
            s.cameraTickPending=false
            if session~=s or s.closing or not s.camera then return end
            local ok,err=pcall(function()
                if name(current(s.controller))==name(s.widget) and not s.customPresetsOpen and
                   not (package.loaded.preset_prompt and package.loaded.preset_prompt.state) then
                    require('selection_bridge').pollActions(s.widget,s)
                    require('creator_camera').pollControls(s)
                else
                    s.pendingStick=nil
                    require('creator_mouse_camera').reset(s)
                end
                require('input_trace').sample(s) -- no-op unless Ctrl+Shift+F9 turned tracing on
            end)
            if not ok and not s.cameraStickError then s.cameraStickError=true; log('Controller camera input failed: '..tostring(err)) end
            cameraInput(s)
    end)
end
-- Attach the saved-preset browser and the Extras tab. Both attach functions
-- return immediately when already attached, so this is safe to call again
-- (for example after the native Finish confirmation is cancelled).
local function attachEditorModules(s)
    local browserOK,browserError=pcall(function() require('preset_library').attach(s,presetFolder,log) end)
    if not browserOK then log('Saved preset browser unavailable: '..tostring(browserError)) end
    local extrasOK,extrasError=pcall(function() require('elf_head_options').attach(s,log) end)
    if not extrasOK then log('Extras unavailable: '..tostring(extrasError)) end
end
local function sync(s, widget)
    local controller, pawn, ps=target()
    assert(name(controller)==s.controllerName and name(pawn)==s.pawnName and name(ps)==s.psName,
        'Player changed; live bridge stopped')
    if not s.ready then
        seed(widget, s.original)
        s.ready=true
        s.last=signature(s.original)
        s.widget=widget
        local focused,focusErr=pcall(function()
            if s.cursorBefore==nil then s.cursorBefore=controller.bShowMouseCursor end
            controller:SetIgnoreMoveInput(true); s.moveLocked=true
            controller:SetIgnoreLookInput(true); s.lookLocked=true
            pawn:DisableInput(controller); s.inputPawn=pawn; s.pawnInputDisabled=true
            -- Keep a separate jump guard and restore its prior value on exit.
            local maxJumps=pawn.JumpMaxCount
            assert(type(maxJumps)=='number' and maxJumps>=0,'Jump limit unavailable')
            s.jumpPawn=pawn; s.jumpMaxBefore=maxJumps
            pawn.JumpMaxCount=0; s.jumpLocked=true
            StaticFindObject('/Script/UMG.Default__WidgetBlueprintLibrary'):SetInputMode_UIOnlyEx(controller,widget,0,true)
            s.inputOwned=true
            controller.bShowMouseCursor=true
            widget:SetKeyboardFocus()
        end)
        pcall(function() pawn:StopJumping() end)
        pcall(function() pawn.CharacterMovement:StopMovementImmediately() end)
        log(focused and 'Editor input isolated: UI-only, pawn disabled, movement/look/jumping blocked' or ('Input isolation failed: '..tostring(focusErr)))
        log('Live bridge ready; current appearance copied into creator. F5 closes; Ctrl+Alt+F5 restores original.')
        local cameraOK,cameraErr=pcall(function() require('creator_camera').start(s,pawn,H.GetWorld(),log) end)
        if not cameraOK then
            log('Inspection camera unavailable: '..tostring(cameraErr))
            pcall(function() require('creator_camera').stop(s) end)
        end
        if s.camera then cameraInput(s) end
        attachEditorModules(s)
        return
    end
    assert(name(widget)==name(s.widget), 'Creator instance changed; reopen it')
    local value=capture(widget.LocalAvatarData.AvatarData)
    local key=signature(value)
    if key~=s.last then
        apply(ps, value)
        s.last=key
        -- Avoid synchronous console output on every slider sync.
    end
end
local function pulse(s)
    if s.syncTickPending then return end
    s.syncTickPending=true
    ExecuteInGameThreadWithDelay(200, function()
            s.syncTickPending=false
            if session~=s or s.serial~=serial or s.closing then return end
            local ok, err=pcall(function()
                assert(valid(s.controller), 'Controller expired')
                local widget=current(s.controller)
                if creator(widget) then
                    sync(s, widget)
                    if s.ready then require('selection_bridge').poll(widget,s) end
                    if s.camera then
                        local cameraOK,cameraErr=pcall(function() require('creator_camera').update(s,widget) end)
                        if not cameraOK and not s.cameraError then s.cameraError=true; log('Camera update failed: '..tostring(cameraErr)) end
                    end
                    s.missing=0
                else
                    s.missing=s.missing+1
                    if s.missing>=25 and not valid(widget) then
                        log('Creator no longer current; live bridge stopped')
                        releaseInput(s)
                        session=nil
                        return
                    end
                end
                if not s.ready then pulse(s) end
            end)
            if not ok then
                s.bridgeError=true
                log('Live bridge stopped: '..tostring(err)..'. F5 can still close the creator.')
            end
    end)
end
local function close(controller, widget)
    local s=session
    assert(creator(widget), 'Close any menu layered over the creator first')
    if s and s.ready and not s.bridgeError then
        local flushed, problem=pcall(function() sync(s, widget) end)
        if not flushed then log('Final appearance sync stopped: '..tostring(problem)) end
    end
    if s then s.closing=true end
    serial=serial+1
    log('Aborting active creator '..name(widget))
    local ok, err=pcall(function() library():AbortMenu(controller) end)
    if not ok then
        if s then s.closing=false; s.serial=serial; pulse(s) end
        error(err)
    end
    session=nil
    releaseInput(s)
    ExecuteInGameThreadWithDelay(1200, function()
            local checkedClose, problem=pcall(function()
                if not valid(controller) then return end
                if creator(current(controller)) then log('Native abort has not closed the creator; Ctrl+F5 logs diagnostics')
                else log('Creator closed; check movement and camera input') end
            end)
            if not checkedClose then log('Close inspection failed: '..tostring(problem)) end
    end)
end
local function toggle()
    local prompt=package.loaded.preset_prompt
    if prompt and prompt.state then prompt.close(); return end
    if busy then return end
    busy=true
    ExecuteInGameThreadWithDelay(0,function()
        local ok, err=pcall(function()
            local controller=H.GetPlayerController()
            assert(valid(controller), 'Local controller unavailable')
            local active=current(controller)
            if creator(active) then close(controller, active); return end
            assert(not valid(active) and not library():IsActiveMenuWidget(controller), 'Close the current menu first')
            local _, pawn, ps=target()
            local original=capture(ps.AvatarData)
            local originalViewTarget=controller:GetViewTarget()
            local originalCursor=controller.bShowMouseCursor
            local originalCaptureMode=StaticFindObject('/Script/Engine.Default__GameplayStatics'):GetViewportMouseCaptureMode(controller)
            local umg=StaticFindObject('/Script/UMG.Default__WidgetBlueprintLibrary')
            assert(valid(umg), 'Widget creation library unavailable')
            local cls=StaticFindObject(CLASS)
            if not valid(cls) then cls=LoadAsset(CLASS) end
            assert(valid(cls), 'Creator class could not be loaded')
            local widget=umg:Create(controller, cls, controller)
            assert(valid(widget), 'Creator widget creation returned null')
            widget.MenuKind=16
            seed(widget, original)
            serial=serial+1
            session={controller=controller, controllerName=name(controller), pawnName=name(pawn),
                psName=name(ps), original=original, serial=serial, missing=0,originalViewTarget=originalViewTarget,
                cursorBefore=originalCursor,originalCaptureMode=originalCaptureMode,opening=true}
            undo={psName=name(ps), pawnName=name(pawn), original=original}
            log('Opening creator v1.2.2-test.1')
            local rod=library()
            local handle=rod:DebugOpenMenu(controller, widget)
            assert(handle~=nil, 'DebugOpenMenu returned no handle')
            rod:OpenMenu(controller, handle)
            session.opening=nil
            watchInput(session)
            pulse(session)
        end)
        if not ok then
            log('Stopped: '..tostring(err))
            -- A failed open must not leave a half-created session behind; it would
            -- block the standalone preset prompt until the next successful F5.
            if session and session.opening then session.closing=true; session=nil end
        end
        busy=false
    end)
end
local function restore()
    ExecuteInGameThreadWithDelay(0,function()
        local ok, err=pcall(function()
            assert(undo, 'No appearance backup in this session')
            local controller, pawn, ps=target()
            assert(name(ps)==undo.psName and name(pawn)==undo.pawnName, 'Player changed; backup belongs to another player instance')
            local widget=current(controller)
            if creator(widget) then seed(widget, undo.original) end
            apply(ps, undo.original)
            if session then session.last=signature(undo.original) end
            log('Original appearance restored; native visual refresh requested')
        end)
        if not ok then log('Restore stopped: '..tostring(err)) end
    end)
end
-- Keep this hook leaf-only: no nested Unreal calls, timers or camera changes.
local analogOK,analogErr=pcall(function()
    RegisterHook('/Script/ROD.RODInputWidgetBase:AnalogValueChangedNotify',function() end,function(ctx,widget,kind,analog)
        local ok=pcall(function()
            local s=session
            if not s or not s.ready or s.closing or not s.camera or kind:get()~=2 then return end
            local value=analog:get()
            local x,y=value.X,value.Y
            if type(x)~='number' or type(y)~='number' or x~=x or y~=y then return end
            -- Only plain values survive the callback; never retain parameter proxies.
            s.pendingStick={X=x,Y=y}
        end)
        -- A failing native hook must not reenter the engine to report an error.
        if not ok and session then session.pendingStickError=true end
    end)
end)
if not analogOK then log('Native stick notification unavailable: '..tostring(analogErr)) end
-- Plain scalar only: consume wheel input later in the existing camera loop.
local wheelOK,wheelError=pcall(function()
    RegisterHook('/Script/ROD.RODInputWidgetBase:MouseWheelNotify',function() end,function(_,widget,delta)
        local ok=pcall(function()
            local s=session
            if not s or not s.ready or s.closing or not s.camera or s.customPresetsOpen then return end
            if package.loaded.preset_prompt and package.loaded.preset_prompt.state then return end
            local value=delta:get()
            if type(value)=='number' and value==value then
                s.traceWheelHook=(s.traceWheelHook or 0)+1
                s.pendingMouseWheel=math.max(-6,math.min(6,(s.pendingMouseWheel or 0)+value))
            end
        end)
    end)
end)
if not wheelOK then log('Mouse wheel notification unavailable: '..tostring(wheelError)) end
for _,event in ipairs({'OnCloseAnnounce','OnHiddenAnimeEnd','EndConfCompleted','OnConfCancelAnimeEnd'}) do
    local ok,err=pcall(function()
        RegisterHook('/Script/ROD.RODAvatarCustomizeWidget:'..event,function() end,function(ctx,result)
            local handled,problem=pcall(function()
            local s=session
            if not s or not s.ready then return end
            local object=ctx:get()
            if name(object)~=name(s.widget) then return end
            if event=='EndConfCompleted' then
                local status=result:get()
                -- Native close announcement excludes cancellation/error results 2/3.
                if status~=2 and status~=3 then
                    s.finishConfirmed=true; s.closing=true; s.nativeClosed=true
                    log('Native Finish confirmation returned result='..tostring(status)..'; editor loops stopped')
                end
            elseif event=='OnConfCancelAnimeEnd' then
                s.nativeHidden=nil; s.finishConfirmed=nil; s.nativeClosed=nil; s.closing=false
                s.finishMessageEnded=nil; s.finishCleanupTicks=nil
                require('creator_camera').requestInputRecovery(s,'Finish cancelled')
                pulse(s); if s.camera then cameraInput(s) end
                -- Extras and Presets detach themselves while the Finish
                -- confirmation is up; bring them back if the player cancelled.
                ExecuteInGameThreadWithDelay(150,function()
                    pcall(function()
                        if session~=s or s.closing or not s.ready or not valid(s.controller) then return end
                        if name(current(s.controller))~=name(s.widget) then return end
                        if not s.presetLibrary or not s.extrasMenu then
                            attachEditorModules(s)
                            log('Finish cancelled; Extras and Presets restored')
                        end
                    end)
                end)
            elseif event=='OnHiddenAnimeEnd' then
                -- Hiding can introduce the Finish confirmation; it is not an exit.
                s.nativeHidden=true
                s.closing=true -- Pause all editor/camera updates during native saving.
                require('creator_mouse_camera').reset(s)
                log('Creator hide animation ended; waiting for native confirmation/completion')
            else
                s.nativeClosed=true
                log('Native creator close announced; cleanup waits for the menu to leave')
            end
            end)
            if not handled then log('Native exit cleanup failed: '..tostring(problem)) end
        end)
    end)
    if not ok then log('Exit hook unavailable '..event..': '..tostring(err)) end
end
-- The Finish message belongs to the UI manager in gameplay, rather than the
-- creation-map widget's callback. Observe completion; do not close it ourselves.
for _,event in ipairs({'OnMessageWindowEnd','PlayHiddenAnimAutoSaveMarkWidget'}) do
    local ok,err=pcall(function()
        RegisterHook('/Script/ROD.RODUIManager:'..event,function() end,function(ctx,result)
            local s=session
            if not s or not s.nativeHidden or s.customPresetsOpen then return end
            local handled=pcall(function()
                if name(ctx:get())~=name(s.controller.RODUIManagerRef) then return end
                local status=result:get()
                if event=='PlayHiddenAnimAutoSaveMarkWidget' then
                    if status==true then
                        s.saveCompleted=true
                        if not s.extrasSaved and s.extrasProfileKey then
                            local saved,problem=pcall(function() require('extras_store').saveCurrent(s.extrasProfileKey) end)
                            if saved then s.extrasSaved=true else log('Extras save failed: '..tostring(problem)) end
                        end
                    end
                elseif status~=2 and status~=3 then s.finishMessageEnded=true end
                log('Native Finish '..event..' result='..tostring(status))
            end)
            if not handled then s.finishObserverError=true end
        end)
    end)
    if not ok then log('Finish completion observer unavailable: '..tostring(err)) end
end
local installed,problem=pcall(function()
    require('selection_bridge').install({log=log,state=function() return session end,
        resync=function(w)
            local s=session
            if s and s.ready and not s.closing and name(w)==name(s.widget) then
                sync(s,w)
                require('creator_camera').requestInputRecovery(s,'resync after edit')
            end
        end,
        active=function(input)
            local s=session
            if not s or not s.ready or s.closing or s.customEarsOpen or s.bridgeError or not valid(input) then return nil end
            local w=current(s.controller)
            if not creator(w) or name(w)~=name(s.widget) then return nil end
            -- These native controls are specific to avatar customization. Only
            -- accept them while our live creator is the controller's active menu.
            return w
        end,
        capture=function(w) return capture(w.LocalAvatarData.AvatarData) end,
        commit=function(w,value)
            local s=session
            local controller,pawn,ps=target()
            assert(name(controller)==s.controllerName and name(pawn)==s.pawnName and name(ps)==s.psName,'Player changed')
            -- Validate the complete candidate before touching live state.
            local before=capture(w.LocalAvatarData.AvatarData)
            local ok,err=pcall(function()
                write(w.LocalAvatarData.AvatarData,value)
                capture(w.LocalAvatarData.AvatarData)
                sync(s,w)
                require('creator_camera').requestInputRecovery(s,'selection commit')
            end)
            if not ok then write(w.LocalAvatarData.AvatarData,before); error(err) end
        end})
end)
if not installed then log('Direct input bridge unavailable: '..tostring(problem)) end
-- Native edit handlers can reset input mode without moving widget focus.
for _,event in ipairs({'SetInputMode_UIOnlyEx','SetInputMode_GameOnly'}) do
    local installed,problem=pcall(function()
        RegisterHook('/Script/UMG.WidgetBlueprintLibrary:'..event,function() end,function(_,controller)
            local s=session
            local trace=package.loaded.input_trace
            if s and trace and trace.enabled then trace.event('hook '..event..(s.settingCameraInput and ' (this mod)' or ' (native)')) end
            if not s or not s.ready or not s.camera or s.closing or s.settingCameraInput or s.customPresetsOpen then return end
            if package.loaded.preset_prompt and package.loaded.preset_prompt.state then return end
            local ok=pcall(function()
                -- Record a request only for our controller. Read the capture
                -- mode after the native operation has finished.
                if controller:get():GetAddress()==s.controller:GetAddress() then
                    require('creator_camera').requestInputRecovery(s,event)
                end
            end)
        end)
    end)
    if not installed then log('Post-edit mouse recovery hook unavailable: '..tostring(problem)) end
end
-- Input/capture trace for the inspection camera (see input_trace.lua). Off by default.
RegisterKeyBind(Key.F9,{ModifierKey.CONTROL,ModifierKey.SHIFT},function()
    ExecuteInGameThreadWithDelay(0,function()
        local ok,err=pcall(function() require('input_trace').toggle(session) end)
        if not ok then log('Input trace failed: '..tostring(err)) end
    end)
end)
RegisterKeyBind(Key.F5, toggle)
-- VK_MENU (0x12) is Alt, the creator's displayed Switch View key.
local function switchCameraView()
    ExecuteInGameThreadWithDelay(0,function()
        local s=session
        if package.loaded.preset_prompt and package.loaded.preset_prompt.state then return end
        if not s or not s.ready or s.closing or name(current(s.controller))~=name(s.widget) then return end
        local ok,err=pcall(function() require('creator_camera').switchView(s) end)
        if not ok then log('Switch View failed: '..tostring(err)) end
    end)
end
RegisterKeyBind(0x12,switchCameraView)
RegisterKeyBind(0xA4,switchCameraView) -- left Alt
RegisterKeyBind(0xA5,switchCameraView) -- right Alt
RegisterKeyBind(Key.F5, {ModifierKey.CONTROL}, function()
    ExecuteInGameThreadWithDelay(0,function()
        local ok, err=pcall(snapshot)
        if not ok then log('Snapshot failed: '..tostring(err)) end
    end)
end)
RegisterKeyBind(Key.F5, {ModifierKey.CONTROL, ModifierKey.ALT}, restore)
log('Loaded v1.2.2-test.1. F5: creator with Saved presets in Extras. Alt/R3: full body/face. Right stick or RMB drag: orbit. Mouse wheel: zoom. Ctrl+F5: diagnostics. Ctrl+Alt+F5: restore appearance. Ctrl+Shift+F9: input trace.')

RegisterKeyBind(0x46,function()
    ExecuteInGameThreadWithDelay(0,function()
        local presetPromptState=package.loaded.preset_prompt and package.loaded.preset_prompt.state
        local s=session
        if s and s.ready and not s.closing and not presetPromptState and valid(s.controller) and name(current(s.controller))==name(s.widget) then
            s.voicePreviewRequested=true
        end
    end)
end)

-- Optional standalone preset-save shortcut outside the editor.
local presetPrompt=require('preset_prompt')
presetPrompt.install()
RegisterKeyBind(0x50,{ModifierKey.CONTROL,ModifierKey.ALT},function()
    ExecuteInGameThreadWithDelay(0,function()
        local ok,err=pcall(function()
            assert(not session,'Close the creator before opening the standalone preset prompt')
            local _,_,ps=target()
            presetPrompt.open(capture(ps.AvatarData),presetFolder,log)
        end)
        if not ok then log('Preset save prompt failed: '..tostring(err)) end
    end)
end)

RegisterKeyBind(0x50,function()
    if session and session.presetLibrary and not presetPrompt.state then session.presetLibrary.toggleRequested=true end
end)



local extrasStarted,extrasError=pcall(function() require('extras_store').start(log) end)
if not extrasStarted then log('Extras load/save unavailable: '..tostring(extrasError)) end

require('head_material_diagnostics').install(log)
