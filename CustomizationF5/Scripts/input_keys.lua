-- Cached FKey structs. Polling loops ask about the same few keys every tick;
-- building a new FName and table for each call is avoidable per-frame work.
local M={}
local cache={}
function M.key(name)
    local k=cache[name]
    if not k then k={KeyName=FName(name)}; cache[name]=k end
    return k
end
return M
