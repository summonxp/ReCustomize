-- Portable preset files contain cosmetic values only. Imported files are data, never Lua.
local M={version=1}
local schema=require('appearance_schema')
local parts={'HeadGearID','HeadID','MoleID','FrecklesID'}
local function quote(s)
    return '"'..s:gsub('\\','\\\\'):gsub('"','\\"'):gsub('\n','\\n'):gsub('\r','\\r'):gsub('\t','\\t')..'"'
end
function M.filename(name)
    assert(type(name)=='string','Enter a preset name')
    name=name:match('^%s*(.-)%s*$')
    assert(#name>0 and #name<=80,'Use a name between 1 and 80 bytes')
    assert(not name:find('[%c<>:"/\\|?*]') and not name:match('[ .]$'),'Name contains unsupported filename characters')
    assert(name:sub(1,1)~='.','Name cannot start with a period')
    local stem=name:match('^[^.]+'):upper()
    assert(not ({CON=true,PRN=true,AUX=true,NUL=true})[stem] and not stem:match('^COM[1-9]$') and not stem:match('^LPT[1-9]$'),'Choose a different preset name')
    return name..'.json',name
end
local function fields(value,name)
    local out={format='CustomizationF5',version=1,name=name,Gender=value.Gender,Voice=value.Voice}
    for _,key in ipairs(parts) do out['parts.'..key]=value.parts[key] end
    for _,f in ipairs(schema) do
        if f.kind=='color' then for _,c in ipairs({'R','G','B','A'}) do out['appearance.'..f.name..'.'..c]=value.appearance[f.name][c] end
        else out['appearance.'..f.name]=value.appearance[f.name] end
    end
    return out
end
function M.encode(value,name)
    local _,clean=M.filename(name)
    local flat=fields(value,clean); local keys={}; for key in pairs(flat) do keys[#keys+1]=key end; table.sort(keys)
    local lines={}
    for _,key in ipairs(keys) do
        local v=flat[key]; local typ=type(v)
        assert(typ=='string' or typ=='boolean' or (typ=='number' and v==v and math.abs(v)<1000000),'Invalid preset field '..key)
        lines[#lines+1]='  '..quote(key)..': '..(typ=='string' and quote(v) or tostring(v))
    end
    return '{\n'..table.concat(lines,',\n')..'\n}\n'
end
function M.decode(text)
    assert(type(text)=='string' and #text<=65536,'Preset exceeds file size limit')
    local i=1
    local function skip() local _,e=text:find('^%s*',i); i=(e or i-1)+1 end
    local function stringValue()
        assert(text:sub(i,i)=='"','Expected JSON string'); i=i+1; local out={}
        while i<=#text do
            local c=text:sub(i,i); i=i+1
            if c=='"' then return table.concat(out) end
            if c=='\\' then local x=text:sub(i,i); i=i+1; c=({['"']='"',['\\']='\\',['/']='/',n='\n',r='\r',t='\t'})[x]; assert(c,'Unsupported JSON escape') end
            assert(c:byte()>=32 or c=='\n' or c=='\r' or c=='\t','Invalid JSON string'); out[#out+1]=c
        end
        error('Unterminated JSON string')
    end
    skip(); assert(text:sub(i,i)=='{','Expected JSON object'); i=i+1
    local flat={}
    while true do
        skip(); if text:sub(i,i)=='}' then i=i+1; break end
        local key=stringValue(); assert(flat[key]==nil,'Duplicate JSON field'); skip(); assert(text:sub(i,i)==':','Expected colon'); i=i+1; skip()
        local v
        if text:sub(i,i)=='"' then v=stringValue()
        else local token=text:match('^([^,%s}]+)',i); assert(token,'Missing value'); i=i+#token
            if token=='true' then v=true elseif token=='false' then v=false else v=tonumber(token); assert(v and v==v and math.abs(v)<1000000,'Invalid numeric value') end
        end
        flat[key]=v; skip(); local c=text:sub(i,i); assert(c==',' or c=='}','Expected comma or closing brace'); if c==',' then i=i+1 else i=i+1; break end
    end
    skip(); assert(i>#text,'Trailing JSON data')
    assert(flat.format=='CustomizationF5' and flat.version==1,'Unsupported preset format')
    M.filename(flat.name); assert(type(flat.Voice)=='string' and #flat.Voice<128,'Invalid voice'); assert(flat.Gender==0 or flat.Gender==1,'Invalid gender')
    local value={Gender=flat.Gender,Voice=flat.Voice,parts={},appearance={}}
    for _,key in ipairs(parts) do local v=flat['parts.'..key]; assert(type(v)=='number' and v%1==0,'Invalid part'); value.parts[key]=v end
    for _,f in ipairs(schema) do
        if f.kind=='color' then value.appearance[f.name]={}; for _,c in ipairs({'R','G','B','A'}) do local v=flat['appearance.'..f.name..'.'..c]; assert(type(v)=='number','Missing color'); value.appearance[f.name][c]=v end
        else local v=flat['appearance.'..f.name]; assert(type(v)==(f.kind=='bool' and 'boolean' or 'number'),'Missing appearance field'); if f.kind=='int' then assert(v%1==0,'Invalid appearance index') end; value.appearance[f.name]=v end
    end
    local allowed=fields(value,flat.name); for key in pairs(flat) do assert(allowed[key]~=nil,'Unknown preset field '..key) end
    return value,flat.name
end
function M.load(folder,name)
    local file=M.filename(name)
    local f=assert(io.open(folder..'/'..file,'rb'),'Preset file unavailable')
    local data=f:read(65537); f:close()
    assert(data and #data<=65536,'Preset exceeds file size limit')
    return M.decode(data)
end
function M.validateAssets(value,assets)
    for field,map in pairs({HeadGearID='HeadGearPartsDataAsMap',HeadID='JawPartsDataAsMap',MoleID='MolePartsDataAsMap',FrecklesID='FrecklesPartsDataAsMap'}) do
        local id=value.parts[field]; assert(id==-1 or assets[map]:Contains(id),'Preset uses unavailable '..field)
    end
    for field,map in pairs({Eyebrows='EyebrowPartsDataAsMap',Eyeline='EyelinePartsDataAsMap',Pupil='PupilPartsDataAsMap',Nose='NosePartsDataAsMap'}) do
        local id=value.appearance[field]; assert(id==-1 or assets[map]:Contains(id),'Preset uses unavailable '..field)
    end
end
-- UE4SS supplies directory metadata; imported files are always parsed as data.
function M.list(folder,directories)
    local function normalize(path) return path:gsub('\\','/'):gsub('/+$',''):lower() end
    local wanted=normalize(folder)
    local function find(node,depth)
        if type(node)~='table' or depth>32 then return nil end
        local path=type(node.__absolute_path)=='string' and normalize(node.__absolute_path) or nil
        if path==wanted then return node end
        if path and wanted:sub(1,#path+1)~=path..'/' then return nil end
        for key,child in pairs(node) do
            if type(key)~='string' or key:sub(1,2)~='__' then
                local found=find(child,depth+1); if found then return found end
            end
        end
    end
    local directory=find(directories,0)
    assert(directory,'Preset folder not found in game directory listing')
    local entries,errors={},{}
    for _,file in pairs(directory.__files or {}) do
        local filename=type(file)=='table' and file.__name or nil
        if type(filename)=='string' and filename:sub(-5)=='.json' then
            local stem=filename:sub(1,-6)
            local ok,value,name=pcall(M.load,folder,stem)
            if ok then entries[#entries+1]={file=stem,name=name,value=value}
            else errors[#errors+1]=filename..': '..tostring(value) end
        end
    end
    table.sort(entries,function(a,b) return a.file:lower()<b.file:lower() end)
    return entries,errors
end
function M.save(folder,name,value,overwrite)
    local file,clean=M.filename(name); local path=folder..'/'..file
    local existing=io.open(path,'rb'); if existing then existing:close(); if not overwrite then return false,'exists' end end
    local encoded=M.encode(value,clean); M.decode(encoded)
    local tmp=path..'.tmp'; local f=assert(io.open(tmp,'wb')); assert(f:write(encoded)); assert(f:close())
    local old=path..'.previous'
    -- A stale backup from an interrupted save would make the rename fail on Windows.
    if overwrite and existing then os.remove(old); assert(os.rename(path,old)) end
    local ok,err=os.rename(tmp,path)
    if not ok then if overwrite and existing then os.rename(old,path) end; error(err) end
    if overwrite and existing then os.remove(old) end
    return true,path
end
return M
