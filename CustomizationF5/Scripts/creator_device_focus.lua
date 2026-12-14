-- Device-change notifications are leaf-only. All engine work is deferred to poll.
local M={}
local active=nil; local installed=false
local function valid(o) local ok,v=pcall(function() return o and o:IsValid() end); return ok and v==true end
local function value(v) if type(v)=='boolean' or type(v)=='number' then return v end; return v:get() end
function M.attach(s,log)
 active={session=s,log=log}
 if installed then return end
 RegisterHook('/Script/ROD.RODUIManager:InputDeviceChanged',function() end,function(_,gamepad,inputType)
  local p=active; if not p or p.session.closing then return end
  local ok=pcall(function()
   -- Never retain callback parameters or call into Unreal from this callback.
   local nextGamepad=value(gamepad)==true; p.inputType=value(inputType)
   if p.gamepad~=nextGamepad then p.gamepad=nextGamepad; p.pending=true; p.reason='device change' end
  end)
  if not ok then p.failed=true end
 end)
 installed=true
end
function M.detach(s) if active and active.session==s then active=nil end end
function M.poll(s)
 local p=active
 if not p or p.session~=s then return false end
 if s.closing or s.nativeHidden or s.customPresetsOpen or
    (package.loaded.preset_prompt and package.loaded.preset_prompt.state) then return false end
 if not valid(s.widget) or not valid(s.controller) then return false end
 p.focusTicks=(p.focusTicks or 0)+1
 if not p.pending and p.focusTicks<8 then return false end
 p.focusTicks=0
 local manager=s.controller.RODUIManagerRef
 local current=manager:GetCurrentMenuWidget()
 if not valid(current) or current:GetFullName()~=s.widget:GetFullName() then return false end
 local camera=require('creator_camera')
 local target=camera.focusTarget(s)
 local atRoot=#s.widget.OperableChildWidgets==0
 -- Read this press now. The independent focus timer can run before the next camera tick.
 if s.camera and (require('creator_mouse_camera').isHeld(s) or
    s.controller:IsInputKeyDown(require('input_keys').key('LeftMouseButton'))) then
  return false
 end
 -- Some native C++ edit paths bypass the input-mode notification. A valid
 -- creator mode makes this a read-only check.
 camera.recoverInput(s,target)
 local deviceChanged=p.pending
 if not p.pending then
  -- Root focus or any native edit descendant is valid. Text entry and
  -- other menus are excluded above, so this never steals their focus.
  local focused=target:HasAnyUserFocus() or target:HasUserFocusedDescendants(s.controller)
  if not focused and target~=s.widget then
   focused=s.widget:HasAnyUserFocus() or s.widget:HasUserFocusedDescendants(s.controller)
  end
  local tabsBlocked=atRoot and not s.widget.MainSwitchingTab.TabWidget:IsInputEnable()
  if focused and not tabsBlocked then return false end
  p.pending=true; p.reason=tabsBlocked and 'lost tab input' or 'window focus loss'
 end
 p.pending=false; p.focusTicks=0
 require('input_trace').event('device-focus restore: '..tostring(p.reason or 'input change'))
 if not s.camera then camera.restoreInput(s,target,false,'creator focus') end
 target:SetUserFocus(s.controller)
 if not p.gamepad then target:SetKeyboardFocus() end
 if atRoot and not s.widget.MainSwitchingTab.TabWidget:IsInputEnable() then
  s.widget.MainSwitchingTab.TabWidget:SetInputEnable(true)
 end
 if deviceChanged then
  if not p.gamepad then s.pendingStick=nil; s.cameraStickX=0; s.cameraStickY=0 end
  s.deviceInputRevision=(s.deviceInputRevision or 0)+1
 end
 p.log('Creator '..(p.gamepad and 'controller' or 'keyboard/mouse')..' focus restored after '..(p.reason or 'input change'))
 return true
end
return M
