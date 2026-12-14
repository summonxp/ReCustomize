-- Opt-in input/capture trace for the inspection camera. Toggle: Ctrl+Shift+F9.
-- Purpose: find out what actually happens around a failed right-click drag before
-- adding any more recovery logic. When off, nothing here runs except a boolean test.
-- When on, lines are written to the UE4SS log ONLY when the observed state changes
-- (plus one line per input-mode call), so a drag does not flood the log.
--
-- How to read it: press Ctrl+Shift+F9 once the editor is open, reproduce the failed
-- right-click, press Ctrl+Shift+F9 again, and send the "[trace]" lines.
--   rmb      physical right button as the game's PlayerInput sees it
--   held     the same value as the camera loop last used it
--   focusAny/focusDesc/mouseCap   Slate focus and mouse capture of the creator widget
--   check    native edit requested a viewport mode check
--   capMode  4 while the inspection viewport captures a right-button gesture
--   drag     orbit updates applied since the previous log line
--   whHook/whAxis/whKey   wheel input by source: native notify hook, axis fallback, key fallback
local M={enabled=false}
local keys=require('input_keys')
local t0=os.clock()
local last=nil
local function stamp() return string.format('%8.3f',os.clock()-t0) end
local function out(text) print('[CustomizationF5][trace] '..text..'\n') end

function M.toggle(s)
    M.enabled=not M.enabled
    last=nil
    if s then s.traceDragMoves=0 end
    out(stamp()..(M.enabled and ' trace ON' or ' trace OFF'))
end

-- Plain strings only, so this is safe to call from leaf-only native hooks.
function M.event(what)
    if M.enabled then out(stamp()..' EVENT '..tostring(what)) end
end

local function probe(fn)
    local ok,v=pcall(fn)
    if not ok then return 'n/a' end
    return tostring(v)
end

function M.sample(s)
    if not M.enabled or not s or not s.controller then return end
    local c,w=s.controller,s.widget
    local rmb=probe(function() return c:IsInputKeyDown(keys.key('RightMouseButton'))==true end)
    local lmb=probe(function() return c:IsInputKeyDown(keys.key('LeftMouseButton'))==true end)
    local state=table.concat({
        'rmb='..rmb,'lmb='..lmb,'held='..tostring(s.cameraMouseHeld),
        'cursor='..probe(function() return c.bShowMouseCursor end),
        'focusAny='..probe(function() return w:HasAnyUserFocus() end),
        'focusDesc='..probe(function() return w:HasUserFocusedDescendants(c) end),
        'mouseCap='..probe(function() return w:HasMouseCapture() end),
        'check='..tostring(s.cameraInputCheck==true),
        'capMode='..probe(function() return StaticFindObject('/Script/Engine.Default__GameplayStatics'):GetViewportMouseCaptureMode(c) end),
        'uiDrag='..tostring(s.traceUiDrag or 0),
        'uiWheel='..tostring(s.traceUiWheel or 0),
        'whHook='..tostring(s.traceWheelHook or 0),
        'whAxis='..tostring(s.traceWheelAxis or 0),
        'whKey='..tostring(s.traceWheelKey or 0),
    },' ')
    if state==last then return end
    last=state
    out(stamp()..' '..state..' drag='..tostring(s.traceDragMoves or 0))
    s.traceDragMoves=0
end
return M
