-- Copy current replicated clothing slots into the combined equipment snapshot.
-- Plain values only; no retained reflected struct wrappers or native loader calls.
local M={}
local fields={'Category','ItemId','UniqueID','Grade','EnhancementValue','CostumeItemID','CostumeUniqueID'}
local slots={'Upper','Gloves','Lower'}
local colors={'CustomColorR','CustomColorG','CustomColorB','CustomColorA'}
function M.sync(ps,log)
 local values={}
 for _,slot in ipairs(slots) do
  local source=ps[slot..'Data']
  local value={Colors={}}
  for _,field in ipairs(fields) do
   local number=source[field]
   assert(type(number)=='number' and number==number and number%1==0,'Invalid live clothing '..slot..'.'..field)
   value[field]=number
  end
  assert(type(source.bDebugChangeEquipment)=='boolean','Invalid clothing flag')
  value.bDebugChangeEquipment=source.bDebugChangeEquipment
  local default=source.Colors.bDefaultCostumeColor
  assert(type(default)=='boolean','Invalid clothing color flag')
  value.Colors.bDefaultCostumeColor=default
  for _,field in ipairs(colors) do
   value.Colors[field]={}
   for _,channel in ipairs({'R','G','B','A'}) do
    local number=source.Colors[field][channel]
    assert(type(number)=='number' and number==number,'Invalid clothing color')
    value.Colors[field][channel]=number
   end
  end
  values[slot]=value
 end
 for _,slot in ipairs(slots) do
  local target,value=ps.EquipmentData[slot],values[slot]
  if target.ItemId~=value.ItemId or target.CostumeItemID~=value.CostumeItemID then
   log('Current clothing sync '..slot..': '..tostring(target.ItemId)..' -> '..value.ItemId..', costume '..value.CostumeItemID)
  end
  for _,field in ipairs(fields) do target[field]=value[field] end
  target.bDebugChangeEquipment=value.bDebugChangeEquipment
  target.Colors.bDefaultCostumeColor=value.Colors.bDefaultCostumeColor
  for _,field in ipairs(colors) do
   for _,channel in ipairs({'R','G','B','A'}) do target.Colors[field][channel]=value.Colors[field][channel] end
  end
 end
end
return M
