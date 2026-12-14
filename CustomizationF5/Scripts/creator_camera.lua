-- Temporary, player-relative inspection camera. Does not move the character.
local M={}
local keys=require('input_keys')
local trace=require('input_trace')
local mouse=require('creator_mouse_camera')
-- EMouseCaptureMode::CaptureDuringRightMouseDown in the game's UE 5.3 build.
local orbitCapture=4
local function viewport()
    return StaticFindObject('/Script/Engine.Default__GameplayStatics')
end
local profiles={
    full={distance=288,height=0.51,fov=65},
    hair={distance=130,height=0.85,fov=36},
    face={distance=145,height=0.825,fov=40,sideOffset=0.08},
    eyes={distance=65,height=0.88,fov=30},
    jaw={distance=80,height=0.80,fov=32}
}
local function valid(v)
    local ok,r=pcall(function() return v:IsValid() end); return ok and r
end
function M.profile(main,sub)
    if main==2 then
        if sub==0 then return 'hair' end
        if sub==1 or sub==2 or sub==3 then return 'eyes' end
        if sub==5 then return 'jaw' end
        return 'face'
    end
    return main==3 and 'face' or 'full'
end
function M.frame(location,yaw,halfHeight,profile,orbit,elevation,zoom)
    local p=assert(profiles[profile]); local angle=math.rad(yaw+(orbit or 0))
    local fx,fy=math.cos(angle),math.sin(angle)
    local h=halfHeight*2
    local z=location.Z-halfHeight+h*p.height
    local distance=p.distance*(h/180)*(zoom or 1)
    local tilt=math.rad(elevation or 0)
    local radial=distance*math.cos(tilt)
    local camera={X=location.X+fx*radial,Y=location.Y+fy*radial,Z=z+distance*math.sin(tilt)}
    -- Face framing leaves a small gap from the UI; regular framing keeps its larger offset.
    local sideOffset=p.sideOffset or 0.25
    local target={X=location.X-fy*distance*sideOffset,Y=location.Y+fx*distance*sideOffset,Z=z}
    local dx,dy,dz=target.X-camera.X,target.Y-camera.Y,target.Z-camera.Z
    local rotation={Pitch=math.deg(math.atan(dz,math.sqrt(dx*dx+dy*dy))),
        Yaw=math.deg(math.atan(dy,dx)),Roll=0}
    return camera,rotation,p.fov
end
local function indexes(widget,s)
    local main,sub=s.cameraMain or 0,s.cameraSub or 0
    local function read(fn,fallback,max)
        local ok,v=pcall(fn)
        -- Missing reflected fields can return TrivialObject instead of throwing.
        if ok and type(v)=='number' and v%1==0 and v>=0 and v<=max then return v end
        return type(fallback)=='number' and fallback or 0
    end
    main=read(function() return widget.MainSwitchingTab.TabWidget.CurrentIndex end,main,3)
    sub=read(function() return widget.MainSwitchingTab.TabFields[main+1].TabWidget.CurrentIndex end,sub,6)
    return main,sub
end
function M.restoreInput(s,target,flush,reason)
    local lib=StaticFindObject('/Script/UMG.Default__WidgetBlueprintLibrary')
    -- UI first, then controller mouse input; never unlock the gameplay pawn.
    if valid(s.camera) and s.moveLocked and s.lookLocked and s.pawnInputDisabled and
       not s.customPresetsOpen and not (package.loaded.preset_prompt and package.loaded.preset_prompt.state) then
        s.settingCameraInput=true
        local ok,problem=pcall(function()
            lib:SetInputMode_GameAndUIEx(s.controller,target,0,false,flush==true)
            viewport():SetViewportMouseCaptureMode(s.controller,orbitCapture)
        end)
        s.settingCameraInput=nil
        if not ok then error(problem) end
        s.cameraSharedInput=true
        trace.event('restoreInput GameAndUI reason='..tostring(reason)..' flush='..tostring(flush==true))
    else
        lib:SetInputMode_UIOnlyEx(s.controller,target,0,flush==true)
        s.cameraSharedInput=nil
        trace.event('restoreInput UIOnly reason='..tostring(reason)..' flush='..tostring(flush==true))
    end
end
function M.requestInputRecovery(s,reason)
    if not s or not s.ready or s.closing or s.nativeHidden or not s.camera or s.customPresetsOpen then return end
    if package.loaded.preset_prompt and package.loaded.preset_prompt.state then return end
    -- One check after the native handler returns. An edit commonly leaves the mode intact.
    if not s.cameraInputCheck then trace.event('check viewport after '..tostring(reason)) end
    s.cameraInputCheck=true
end
function M.recoverInput(s,target)
    if not s.camera or (not target and not s.cameraInputCheck) then return end
    if s.closing or s.nativeHidden or s.customPresetsOpen or
       (package.loaded.preset_prompt and package.loaded.preset_prompt.state) then
        s.cameraInputCheck=nil;return
    end
    if mouse.isHeld(s) or s.controller:IsInputKeyDown(keys.key('LeftMouseButton')) then return end
    s.cameraInputCheck=nil
    if viewport():GetViewportMouseCaptureMode(s.controller)==orbitCapture then return end
    local active=s.controller.RODUIManagerRef:GetCurrentMenuWidget()
    if not valid(active) or active:GetFullName()~=s.widget:GetFullName() then return end
    M.restoreInput(s,target or M.focusTarget(s),false,'native viewport mode changed')
end
function M.focusTarget(s)
    local children=s.widget.OperableChildWidgets
    for i=math.min(#children,16),1,-1 do
        local child=children[i]
        if not valid(child) then
            local ok,value=pcall(function() return child:get() end)
            if ok then child=value end
        end
        if valid(child) then return child end
    end
    return s.widget
end
function M.start(s,pawn,world,log)
    if s.camera then return end
    local cls=StaticFindObject('/Script/Engine.CameraActor')
    assert(valid(cls),'Camera actor class unavailable')
    local cam=world:SpawnActor(cls,{},{}); assert(valid(cam),'Inspection camera spawn failed')
    s.camera=cam; s.cameraPawn=pawn; s.cameraOrbit=0; s.cameraElevation=0; s.cameraLog=log
    s.cameraStickX=0; s.cameraStickY=0; s.cameraZoom=1
    s.cameraManualProfile='full'; s.cameraViewIndex=1
    cam.CameraComponent.bConstrainAspectRatio=false
    M.update(s,s.widget,true)
    s.controller:SetViewTargetWithBlend(cam,0.25,0,1,false)
    M.restoreInput(s,s.widget,false,'camera start')
    mouse.attach(s,log)
    log('Inspection camera active; RMB drag or right stick orbits; mouse wheel zooms; Alt/R3 switches views')
end
function M.update(s,widget,force)
    if not valid(s.camera) or not valid(s.cameraPawn) then return end
    -- A manual view (always set by start/switchView) wins, so tab indexes are only read
    -- on the fallback path instead of on every orbit update.
    local main,sub
    local profile=s.cameraManualProfile
    if not profile then main,sub=indexes(widget,s); profile=M.profile(main,sub) end
    local pawn=s.cameraPawn
    local location=pawn:K2_GetActorLocation()
    local yaw=pawn:K2_GetActorRotation().Yaw
    local halfHeight=90
    pcall(function() halfHeight=pawn.CapsuleComponent:GetScaledCapsuleHalfHeight() end)
    assert(halfHeight>1 and halfHeight<1000,'Invalid player camera scale')
    local key=table.concat({profile,tostring(s.cameraOrbit),tostring(s.cameraElevation),tostring(s.cameraZoom),tostring(location.X),tostring(location.Y),tostring(location.Z),tostring(yaw),tostring(halfHeight)},':')
    if not force and key==s.cameraFrameKey then return end
    local position,rotation,fov=M.frame(location,yaw,halfHeight,profile,s.cameraOrbit,s.cameraElevation,s.cameraZoom)
    s.camera:K2_SetActorLocationAndRotation(position,rotation,false,{},true)
    s.camera.CameraComponent:SetFieldOfView(fov)
    s.cameraFrameKey=key
    if profile~=s.cameraProfile then s.cameraLog('Camera framing='..profile..' main='..tostring(main)..' sub='..tostring(sub)) end
    s.cameraProfile=profile
end
function M.switchView(s)
    if not s or not valid(s.camera) then return end
    if s.cameraToggleBusy then return end
    s.cameraToggleBusy=true
    ExecuteInGameThreadWithDelay(180,function() s.cameraToggleBusy=false end)
    local views={'full','face'}
    s.cameraViewIndex=((s.cameraViewIndex or 1)%#views)+1
    s.cameraManualProfile=views[s.cameraViewIndex]
    s.cameraZoom=1
    M.update(s,s.widget,true)
end
function M.pollControls(s)
    -- Run after the UI callback, in the existing game-thread camera loop.
    local pending=s.pendingStick
    s.pendingStick=nil
    if pending then
        M.nativeAnalog(s,pending)
        s.cameraStickIdleTicks=0
    else
        s.cameraStickIdleTicks=(s.cameraStickIdleTicks or 0)+1
        if s.cameraStickIdleTicks>=8 then s.cameraStickX=0; s.cameraStickY=0 end
    end
    if s.pendingStickError then
        s.pendingStickError=false; s.cameraLog('Invalid UI stick notification discarded')
    end
    M.recoverInput(s)
    -- Button-only polling avoids UMG key-event marshalling; axes remain UI-only.
    local manager=s.controller.RODUIManagerRef
    local down=false
    if valid(manager) then down=manager:IsInputPressed(10)==true end -- Virtual_Right3
    if not down then down=s.controller:IsInputKeyDown(keys.key('Gamepad_RightThumbstick'))==true end
    if down and not s.cameraStickClickDown then
        s.cameraLog('Editor right-stick-click action received')
        M.switchView(s)
    end
    s.cameraStickClickDown=down
    M.look(s,s.cameraStickX or 0,s.cameraStickY or 0,0.016)
    mouse.poll(s,M)
end
function M.look(s,x,y,dt)
    if not s or not valid(s.camera) then return end
    local function axis(v)
        if type(v)~='number' or v~=v then return 0 end
        local a=math.min(math.abs(v),1)
        if a<=0.18 then return 0 end
        return (v<0 and -1 or 1)*(a-0.18)/0.82
    end
    x,y=axis(x),axis(y)
    if x==0 and y==0 then return end
    dt=math.min(math.max(dt or 0.016,0),0.05)
    s.cameraOrbit=((s.cameraOrbit or 0)+x*95*dt)%360
    s.cameraElevation=math.max(-25,math.min(35,(s.cameraElevation or 0)+y*65*dt))
    M.update(s,s.widget,true)
end
local function setAxis(s,axis,value)
    assert(type(value)=='number' and value==value,'Invalid UI stick value')
    local field=axis=='X' and 'cameraStickX' or 'cameraStickY'
    s[field]=math.max(-1,math.min(1,value))
end
function M.nativeAnalog(s,value)
    setAxis(s,'X',value.X); setAxis(s,'Y',value.Y)
    if not s.cameraNativeStickLogged then
        s.cameraNativeStickLogged=true; s.cameraLog('Editor native UI right-stick notifications active')
    end
end
function M.rotate(s,degrees)
    if not s or not valid(s.camera) then return end
    s.cameraOrbit=((s.cameraOrbit or 0)+degrees)%360
    M.update(s,s.widget,true)
end
function M.stop(s)
    if not s or not s.camera then return end
    local cam=s.camera
    if valid(s.controller) and valid(cam) then
        local current=s.controller:GetViewTarget()
        if valid(current) and current:GetFullName()==cam:GetFullName() then
            local target=valid(s.originalViewTarget) and s.originalViewTarget or s.cameraPawn
            if valid(target) then s.controller:SetViewTargetWithBlend(target,0,0,1,false) end
        end
    end
    if valid(cam) then cam:K2_DestroyActor() end
    s.camera=nil
    s.cameraSharedInput=nil;s.cameraInputCheck=nil
    mouse.detach(s)
    s.cameraStickX=0; s.cameraStickY=0; s.cameraStickClickDown=false; s.pendingStick=nil
end
return M

