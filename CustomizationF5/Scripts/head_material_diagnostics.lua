-- Explicit diagnostic only; no timers, material writes or automatic scans.
local M={};local H=require('UEHelpers')
local function unwrap(v) local ok,r=pcall(function() return v:get() end);return ok and r or v end
local function valid(v) local ok,r=pcall(function() return v and v:IsValid() end);return ok and r==true end
local function name(v) v=unwrap(v);return valid(v) and v:GetFullName() or tostring(v) end
local function text(v) local ok,r=pcall(function() return v:ToString() end);return ok and r or tostring(v) end
function M.dump(log)
 log('HEAD-MATERIAL-DUMP BEGIN')
 local pawn=H.GetPlayer();log('Player='..name(pawn))
 local seen={}
 local function component(c,label)
  c=unwrap(c);if not valid(c) then log(label..' unavailable');return end
  local id=name(c);if seen[id] then return end;seen[id]=true
  local ok,err=pcall(function()
   local mesh=c:GetSkeletalMeshAsset();log(label..' component='..id..' mesh='..name(mesh))
   if not valid(mesh) then return end
   log(' skeleton='..name(mesh.Skeleton)..' slots='..#mesh.Materials)
   pcall(function() log(' ForcedLodModel='..text(c.ForcedLodModel)) end)
   for i=1,#mesh.Materials do
    local slot=mesh.Materials[i];local material=c:GetMaterial(i-1)
    log(' slot '..(i-1)..' role='..text(slot.MaterialSlotName)..' material='..name(material))
    if valid(material) then
     pcall(function() log('  parent='..name(material.Parent)) end)
     for _,parameter in ipairs({'CustomColorFaceR','CustomColorFaceG','CustomColorLip','CustomColorR'}) do
      pcall(function()
       local value=material:K2_GetVectorParameterValue(FName(parameter))
       log('  '..parameter..'='..value.R..','..value.G..','..value.B..','..value.A)
      end)
     end
    end
   end
  end)
  if not ok then log(' component inspect failed: '..tostring(err)) end
 end
 if valid(pawn) then pcall(function() component(pawn.Mesh,'PLAYER HEAD') end) end
 for _,class in ipairs({'RODCinematicCharacter','RODOutGameCharacter'}) do
  local actors=FindAllOf(class) or {};log(class..' count='..#actors)
  for i,actor in ipairs(actors) do
   if i>40 then log('actor diagnostic capped at 40');break end
   if valid(actor) then
    log('ACTOR '..name(actor))
    for _,field in ipairs({'bHero','OriginalAvatar','bHidden'}) do pcall(function() log(' '..field..'='..name(actor[field])) end) end
    for _,field in ipairs({'SkeletalMeshComponent','Mesh'}) do pcall(function() component(actor[field],field) end) end
    pcall(function()
     local components=actor.SkeletalMeshComponents
     for j=1,math.min(#components,32) do component(components[j],'COPY COMPONENT '..j) end
    end)
   end
  end
 end
 log('HEAD-MATERIAL-DUMP END')
end
function M.install(log)
 RegisterKeyBind(Key.F8,{ModifierKey.CONTROL,ModifierKey.SHIFT},function()
  ExecuteInGameThreadWithDelay(0,function()
   local ok,err=pcall(M.dump,log)
   if not ok then log('Head material dump failed: '..tostring(err)) end
  end)
 end)
 log('Head material diagnostic: Ctrl+Shift+F8 during the affected scene')
end
return M
