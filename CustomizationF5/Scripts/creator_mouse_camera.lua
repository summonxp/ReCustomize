-- Collect mouse input only while the live creator owns the inspection camera.
local M={}
local H=require('UEHelpers')
local keys=require('input_keys')
local layout,system

local function finite(value)
    return type(value)=='number' and value==value and math.abs(value)<1000000
end
local function frameNumber()
    if not system then system=StaticFindObject('/Script/Engine.Default__KismetSystemLibrary') end
    return system:GetFrameCount()
end

function M.isHeld(s)
    return s.cameraUiPress==true or s.cameraUiDrag~=nil or s.controller:IsInputKeyDown(keys.key('RightMouseButton'))==true
end

function M.reset(s)
    s.cameraMouseHeld=false
    s.cameraMouseLast=nil
    s.pendingMouseWheel=nil
    s.cameraUiWheel=nil
    s.cameraUiDrag=nil
    s.cameraUiPress=nil
    s.cameraRelativeFrame=nil
    s.cameraWheelSample=nil
end

-- A creator widget can handle the initial press before PlayerInput sees it.
-- A Slate move carries the actual held-button mask. Consume each move once,
-- without latching a synthetic press that could survive Alt-Tab or a modal.
function M.attach(s,log)
    local library=StaticFindObject('/Script/Engine.Default__KismetInputLibrary')
    local owner=s.widget:GetAddress()
    s.cameraPointerHooks={}
    local function observe(method,read)
        local ok,problem=pcall(function()
            local found,name=pcall(function() return s.widget[method]:GetFullName() end)
            local path=(found and name:match('^Function (.+)$')) or '/Script/UMG.UserWidget:'..method
            local reported=false
            local function callback(context,_,parameter)
                if s.closing or s.nativeHidden or s.customPresetsOpen or not s.camera or
                   (package.loaded.preset_prompt and package.loaded.preset_prompt.state) then return end
                local handled,err=pcall(function()
                    if context:get():GetAddress()~=owner then return end
                    local event=parameter:get()
                    if type(event)=='userdata' then read(event) end
                end)
                if not handled and not reported then
                    reported=true
                    log(method..' input unavailable: '..tostring(err))
                end
            end
            -- These events are Blueprint events. UE4SS takes the first callback
            -- for script functions. The reply and native input handling stay intact.
            local pre,post=RegisterHook(path,callback)
            table.insert(s.cameraPointerHooks,{path,pre,post})
        end)
        if not ok then log(method..' observer unavailable: '..tostring(problem)) end
    end
    observe('OnPreviewMouseButtonDown',function(event)
        if library:PointerEvent_IsMouseButtonDown(event,keys.key('RightMouseButton')) then s.cameraUiPress=true end
    end)
    observe('OnMouseMove',function(event)
        if not library:PointerEvent_IsMouseButtonDown(event,keys.key('RightMouseButton')) then
            s.cameraUiPress=nil
            return
        end
        local delta=library:PointerEvent_GetCursorDelta(event)
        if not finite(delta.X) or not finite(delta.Y) or math.abs(delta.X)>=250 or math.abs(delta.Y)>=250 then return end
        if delta.X==0 and delta.Y==0 then return end
        local drag=s.cameraUiDrag or {X=0,Y=0}
        drag.X=drag.X+delta.X
        drag.Y=drag.Y+delta.Y
        s.cameraUiDrag=drag
        s.traceUiDrag=(s.traceUiDrag or 0)+1
    end)
    observe('OnMouseWheel',function(event)
        local delta=library:PointerEvent_GetWheelDelta(event)
        if finite(delta) and delta~=0 then
            s.cameraUiWheel=(s.cameraUiWheel or 0)+delta
            s.traceUiWheel=(s.traceUiWheel or 0)+1
        end
    end)
end

function M.detach(s)
    for _,hook in ipairs(s.cameraPointerHooks or {}) do
        local ok,err=pcall(UnregisterHook,table.unpack(hook))
        if not ok and s.cameraLog then s.cameraLog('Mouse observer cleanup: '..tostring(err)) end
    end
    s.cameraPointerHooks=nil
    M.reset(s)
end

local function wheelDelta(s)
    local ui,native=s.cameraUiWheel,s.pendingMouseWheel
    s.pendingMouseWheel=nil
    s.cameraUiWheel=nil
    local delta=0
    if not ui and not native then
        delta=s.controller:GetInputAnalogKeyState(keys.key('MouseWheelAxis'))
        if finite(delta) and delta~=0 then
            s.traceWheelAxis=(s.traceWheelAxis or 0)+1
        elseif s.controller:WasInputKeyJustPressed(keys.key('MouseScrollUp')) then
            delta=1
            s.traceWheelKey=(s.traceWheelKey or 0)+1
        elseif s.controller:WasInputKeyJustPressed(keys.key('MouseScrollDown')) then
            delta=-1
            s.traceWheelKey=(s.traceWheelKey or 0)+1
        else
            return 0
        end
    end
    -- A single notch can arrive through PlayerInput, Slate and ROD in either
    -- order. Count the greatest observed travel in each direction per frame.
    local frame=frameNumber()
    local sample=s.cameraWheelSample
    if not sample or sample.frame~=frame then
        sample={frame=frame,uiUp=0,uiDown=0,nativeUp=0,nativeDown=0,axisUp=0,axisDown=0,applied=0}
        s.cameraWheelSample=sample
    end
    if ui then
        sample.uiUp=sample.uiUp+math.max(0,ui)
        sample.uiDown=sample.uiDown+math.max(0,-ui)
    end
    if native then
        sample.nativeUp=sample.nativeUp+math.max(0,native)
        sample.nativeDown=sample.nativeDown+math.max(0,-native)
    end
    if finite(delta) then
        sample.axisUp=math.max(sample.axisUp,delta)
        sample.axisDown=math.max(sample.axisDown,-delta)
    end
    local total=math.max(sample.uiUp,sample.nativeUp,sample.axisUp)-math.max(sample.uiDown,sample.nativeDown,sample.axisDown)
    total=math.max(-6,math.min(6,total))
    local change=total-sample.applied
    sample.applied=total
    return change
end

local function dragDelta(s)
    if not layout then layout=StaticFindObject('/Script/UMG.Default__WidgetLayoutLibrary') end
    local position=layout:GetMousePositionOnViewport(H.GetWorld())
    local last=s.cameraMouseLast
    local dx,dy=0,0
    if position and finite(position.X) and finite(position.Y) and position.X>=0 and position.Y>=0 then
        s.cameraMouseLast={X=position.X,Y=position.Y}
        if last then dx,dy=position.X-last.X,position.Y-last.Y end
        if math.abs(dx)>=250 or math.abs(dy)>=250 then return 0,0 end
    else
        s.cameraMouseLast=nil
    end
    -- During viewport capture the visible cursor can stay in one place. Use
    -- Unreal's relative axes then, including movement on the initial press.
    if dx==0 and dy==0 then
        local frame=frameNumber()
        if s.cameraRelativeFrame==frame then return 0,0 end
        s.cameraRelativeFrame=frame
        dx=s.controller:GetInputAnalogKeyState(keys.key('MouseX'))
        dy=s.controller:GetInputAnalogKeyState(keys.key('MouseY'))
        if not finite(dx) or not finite(dy) or math.abs(dx)>=250 or math.abs(dy)>=250 then return 0,0 end
        dy=-dy
    else s.cameraRelativeFrame=frameNumber() end
    return dx,dy
end

function M.poll(s,camera)
    if s.closing or s.nativeHidden or s.customPresetsOpen or
       (package.loaded.preset_prompt and package.loaded.preset_prompt.state) then
        M.reset(s)
        return
    end
    if s.mouseCameraRevision~=s.deviceInputRevision then
        s.mouseCameraRevision=s.deviceInputRevision
        s.cameraMouseLast=nil
    end
    local wheel=wheelDelta(s)
    local changed=false
    if wheel~=0 then
        local zoom=math.max(.35,math.min(2,(s.cameraZoom or 1)*.9^wheel))
        changed=zoom~=s.cameraZoom
        s.cameraZoom=zoom
    end
    s.cameraMouseHeld=M.isHeld(s)
    s.cameraUiPress=nil
    if s.cameraMouseHeld then
        local dx,dy
        if s.cameraUiDrag then
            dx,dy=s.cameraUiDrag.X,s.cameraUiDrag.Y
            s.cameraUiDrag=nil
            s.cameraMouseLast=nil
            s.cameraRelativeFrame=frameNumber()
        else
            dx,dy=dragDelta(s)
        end
        if dx~=0 or dy~=0 then
            s.cameraOrbit=((s.cameraOrbit or 0)+dx*.30)%360
            s.cameraElevation=math.max(-25,math.min(35,(s.cameraElevation or 0)-dy*.22))
            changed=true
            s.traceDragMoves=(s.traceDragMoves or 0)+1
        end
    else
        s.cameraMouseLast=nil
        s.cameraRelativeFrame=nil
    end
    if changed then
        camera.update(s,s.widget,true)
        if not s.mouseCameraReceived and s.cameraLog then
            s.mouseCameraReceived=true
            s.cameraLog('Inspection mouse camera input received')
        end
    end
end
return M
