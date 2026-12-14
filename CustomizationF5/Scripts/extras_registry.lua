-- Extras page definitions. Reserved pages can be filled by trusted addons.
local M={}; local pages={}
local function validate(page)
 assert(type(page)=='table' and type(page.id)=='string' and page.id:match('^[%w_.-]+$'),'Extras page requires a stable id')
 assert(type(page.title)=='string' and #page.title>0,'Extras title required')
 if page.kind=='info' then
  assert(type(page.description)=='string','Information page description required')
  page.choices=page.choices or {}
 else
  assert(type(page.choices)=='table' and #page.choices>0,'Extras choices required')
  assert(type(page.current)=='function' and type(page.apply)=='function','Extras current/apply callbacks required')
 end
 for _,choice in ipairs(page.choices) do assert(type(choice.label)=='string','Choice label required') end
end
function M.register(page)
 validate(page); assert(not pages[page.id],'Duplicate Extras id: '..page.id); pages[page.id]=page
end
function M.fill(id,page)
 local reserved=assert(pages[id],'Unknown Extras category: '..tostring(id))
 assert(reserved.reserved,'Extras category already has a provider: '..id)
 local candidate={}; for key,value in pairs(page) do candidate[key]=value end
 candidate.id=id; candidate.title=candidate.title or reserved.title
 candidate.icon=candidate.icon or reserved.icon; candidate.order=candidate.order or reserved.order
 candidate.reserved=nil; validate(candidate); pages[id]=candidate
end
function M.unregister(id) pages[id]=nil end
function M.list()
 local out={}; for _,page in pairs(pages) do out[#out+1]=page end
 table.sort(out,function(a,b)
  local lastA,lastB=a.id=='recustomize.add_category',b.id=='recustomize.add_category'
  if lastA~=lastB then return not lastA end
  local x,y=a.order or 100,b.order or 100; if x~=y then return x<y end; return a.id<b.id end)
 return out
end
return M
