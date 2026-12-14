-- Optional second head, independent of native appearance IDs and save data.
local M={}
local H=require('UEHelpers')
local REQUIRED_BONES=require('player_head_bones')
local ASSETS={
    [0]={package='/Game/Mods/EOACustomHeads/UserCreases01/SK_ElfUserCreases_Male',name='SK_ElfUserCreases_Male'},
    [1]={package='/Game/Mods/EOACustomHeads/UserCreases01/SK_ElfUserCreases_Female',name='SK_ElfUserCreases_Female'}
}
local NATIVE_HEADS={
    ['HJ001']={slots={'T_CHR_FACE','T_CHR_FACE_S001'},skin={1,2}},
    ['HJ002']={slots={'T_CHR_FACE','T_CHR_FACE_S001'},skin={1,2}},
    ['HJ003']={slots={'T_CHR_FACE','T_CHR_FACE_S001'},skin={1,2}},
    ['HJ004']={slots={'T_CHR_FACE','T_CHR_FACE_S001'},skin={1,2}},
    ['HJ005']={slots={'T_CHR_FACE','T_CHR_HJ005'},skin={1,2}},
    ['HJ006']={slots={'T_CHR_FACE','T_CHR_HJ001'},skin={1,2}},
    ['HJ007']={slots={'T_CHR_FACE','T_CHR_HJ001','T_CHR_S007'},skin={1,2}},
    ['HJ008']={slots={'T_CHR_FACE','T_CHR_HJ001'},skin={1,2}},
    ['HJ009']={slots={'T_CHR_FACE','T_CHR_HJ001'},skin={1,2}},
    ['HJ010']={slots={'T_CHR_FACE','T_CHR_HJ001'},skin={1,2}},
    ['HJ011']={slots={'T_CHR_FACE','T_CHR_HJ001'},skin={1,2}},
    ['HJ012']={slots={'T_CHR_FACE','T_CHR_HJ001'},skin={1,2}},
    ['HJ013']={slots={'T_CHR_FACE','T_CHR_HJ001'},skin={1,2}},
    ['HJ014']={slots={'T_CHR_FACE','T_CHR_HJ001'},skin={1,2}},
    ['HJ015']={slots={'T_CHR_FACE','T_CHR_HJ001','T_CHR_S007'},skin={1,2}},
    ['HJ016']={slots={'T_CHR_FACE','T_CHR_HJ016'},skin={1,2}},
    ['HJ017']={slots={'T_CHR_FACE','T_CHR_HJ001'},skin={1,2}},
    ['HJ018']={slots={'T_CHR_FACE','T_CHR_HJ001'},skin={1,2}},
    ['HJ019']={slots={'T_CHR_FACE','T_CHR_HJ001'},skin={1,2}},
    ['HJ020']={slots={'T_CHR_FACE','T_CHR_HJ001'},skin={1,2}},
    ['HJ021']={slots={'T_CHR_FACE','T_CHR_HJ001'},skin={1,2}},
    ['HJ022']={slots={'T_CHR_FACE','T_CHR_FACE_HJ022_shadow'},skin={1,2}},
    ['HJ023']={slots={'T_CHR_FACE','T_CHR_HJ001'},skin={1,2}},
    ['HJ024']={slots={'T_CHR_FACE','T_CHR_HJ016'},skin={1,2}},
    ['HJ025']={slots={'T_CHR_FACE','T_CHR_HJ001'},skin={1,2}},
    ['HJ026']={slots={'T_CHR_FACE','T_CHR_HJ026'},skin={1,2}},
    ['HJ027']={slots={'T_CHR_FACE','T_CHR_FACE_HJ027'},skin={1,2}},
    ['HJ028']={slots={'T_CHR_FACE','T_CHR_HJ028_Beard','T_CHR_FACE_HJ028'},skin={1,3}},
    ['HJ029']={slots={'T_CHR_FACE','T_CHR_HJ029_beard'},skin={1,1}},
    ['HJ030']={slots={'T_CHR_FACE','T_CHR_HJ030'},skin={1,2}},
    ['HJ031']={slots={'T_CHR_FACE','T_CHR_HJ001'},skin={1,2}},
    ['HJ032']={slots={'T_CHR_FACE','T_CHR_HJ001'},skin={1,2}},
    ['HJ033']={slots={'T_CHR_FACE','T_CHR_HJ033_Beard','T_CHR_HJ001'},skin={1,3}},
    ['HJ034']={slots={'T_CHR_FACE','T_CHR_HJ034_Beard','T_CHR_HJ001'},skin={1,3}},
    ['HJ035']={slots={'T_CHR_FACE','T_CHR_HJ001'},skin={1,2}},
    ['HJ036']={slots={'T_CHR_FACE','T_CHR_HJ036_beard','T_CHR_HJ001'},skin={1,3}},
    ['HJ037']={slots={'T_CHR_FACE','T_CHR_HJ037_Beard','T_CHR_HJ001'},skin={1,3}},
    ['HJ038']={slots={'T_CHR_HJ038'},skin={1,1}},
}
local choice,ticket,state=1,0,nil
local cached={}
local function valid(o)
    local ok,v=pcall(function() return o and o:IsValid() end)
    return ok and v==true
end
local function fullname(o) return valid(o) and o:GetFullName() or '<none>' end
local function nativeSpec(mesh)
    local id=fullname(mesh):match('^SkeletalMesh /Game/ROD/CHR/Humans/Heads/[Jj][Aa][Ww]/SK_CHR_(HJ%d%d%d)%.SK_CHR_HJ%d%d%d$')
    return id and NATIVE_HEADS[id],id
end
local function text(value)
    if type(value)=='string' then return value end
    local ok,s=pcall(function() return value:ToString() end)
    return ok and s or ''
end
local function slotNames(slot)
    local result={}
    for _,field in ipairs({'MaterialSlotName','ImportedMaterialSlotName'}) do
        local ok,value=pcall(function() return slot[field] end)
        local label=ok and text(value) or ''
        if label~='' and label~='None' then result[#result+1]=label end
    end
    return result
end
local function describe(mesh)
    local labels={}
    for i=1,#mesh.Materials do labels[#labels+1]=i..'='..table.concat(slotNames(mesh.Materials[i]),'/') end
    return fullname(mesh)..' slots='..#mesh.Materials..' ['..table.concat(labels,', ')..']'
end
-- The title screen can bake a native head into a transient mesh. It keeps
-- that face's material slot names, including face-specific shadow and beard slots.
local function bakedSpec(mesh)
    if not fullname(mesh):match('^SkeletalMesh /Engine/Transient%.BakedCharacterMesh') then return end
    local slots=mesh.Materials
    local roles={}
    for i=1,#slots do
        for _,label in ipairs(slotNames(slots[i])) do roles[label]=true end
    end
    for id,spec in pairs(NATIVE_HEADS) do
        if #slots==#spec.slots then
            local matches=true
            for _,role in ipairs(spec.slots) do if not roles[role] then matches=false;break end end
            if matches then return spec,id end
        end
    end
end
local function materialMapping(original,mesh,spec,id)
    assert(#mesh.Materials==3,'Custom player head must have three slots: '..describe(mesh))
    if not spec then spec,id=nativeSpec(original) end
    assert(spec,'Unsupported native player head: '..fullname(original))
    assert(#original.Materials==#spec.slots,'Native material layout changed: '..describe(original))
    local actual={}
    for i=1,#original.Materials do
        for _,label in ipairs(slotNames(original.Materials[i])) do
            if actual[label] and actual[label]~=i then actual[label]=false
            elseif actual[label]==nil then actual[label]=i end
        end
    end
    local nativeIndices={}
    for i,label in ipairs(spec.slots) do
        nativeIndices[i]=assert(actual[label],'Native skin role missing for '..id..': '..label..' | '..describe(original))
    end
    local roles={T_CHR_FACE=nativeIndices[spec.skin[1]],T_CHR_FACE_S001=nativeIndices[spec.skin[2]]}
    roles.T_ELF_EAR_CREASE=roles.T_CHR_FACE
    local mapping={}
    for i=1,#mesh.Materials do
        for _,label in ipairs(slotNames(mesh.Materials[i])) do if roles[label] then mapping[i]=roles[label];break end end
        assert(mapping[i],'Unrecognized custom skin role: '..describe(mesh))
    end
    return mapping
end
local function isCustom(o)
    local name=fullname(o)
    for _,asset in pairs(ASSETS) do
        if name=='SkeletalMesh '..asset.package..'.'..asset.name then return true end
    end
    return false
end
local function loadCustom(gender)
    local asset=assert(ASSETS[gender],'Unsupported character gender')
    local mesh=cached[gender]
    local expected='SkeletalMesh '..asset.package..'.'..asset.name
    if valid(mesh) and fullname(mesh)==expected then return mesh end
    mesh=StaticFindObject(asset.package..'.'..asset.name)
    if not valid(mesh) then
        local helpers=StaticFindObject('/Script/AssetRegistry.Default__AssetRegistryHelpers')
        assert(valid(helpers),'AssetRegistryHelpers unavailable')
        mesh=helpers:GetAsset({PackageName=H.FindOrAddFName(asset.package),AssetName=H.FindOrAddFName(asset.name)})
    end
    assert(valid(mesh) and fullname(mesh)==expected,'Elf head pak not loaded (pakchunk1660); '..asset.name..' returned '..fullname(mesh))
    cached[gender]=mesh
    return mesh
end
local function player()
    local pawn=H.GetPlayer()
    assert(valid(pawn) and pawn:HasAuthority(),'Load a local character first')
    local ps=pawn.PlayerState
    assert(valid(ps) and ASSETS[ps.AvatarData.Gender],'Unsupported character gender')
    assert(valid(pawn.Mesh),'Head component unavailable')
    return pawn,pawn.Mesh,ps.AvatarData.Gender
end
local function verifyBoneContract(head)
    assert(head:GetNumBones()>=#REQUIRED_BONES,'Head component has fewer than the native player bones')
    for _,bone in ipairs(REQUIRED_BONES) do
        assert(head:GetBoneIndex(FName(bone))>=0,'Head bone contract failed: '..bone)
    end
end
local function verifyNativeMetadata(original,mesh,gender)
    local spec,id=nativeSpec(original)
    assert(spec,'Unsupported native player head: '..fullname(original))
    local prefix='AnimBlueprintGeneratedClass /Game/ROD/CHR/Humans/Heads/ABP/PPABP_CHR_'
    local function graph(headId) return prefix..headId..'.PPABP_CHR_'..headId..'_C' end
    assert(fullname(original.PostProcessAnimBlueprint)==graph(id),'Native facial graph does not match '..id..': '..fullname(original.PostProcessAnimBlueprint))
    local customId=gender==0 and 'HJ001' or 'HJ002'
    local asset=assert(ASSETS[gender],'Unsupported character gender')
    assert(fullname(mesh)=='SkeletalMesh '..asset.package..'.'..asset.name,'Unexpected elf mesh')
    -- Each custom face keeps the facial graph authored for its own geometry.
    assert(fullname(mesh.PostProcessAnimBlueprint)==graph(customId),'Elf facial graph mismatch: '..fullname(mesh.PostProcessAnimBlueprint))
    local expected=original.PhysicsAsset
    if valid(expected) then
        assert(valid(mesh.PhysicsAsset) and fullname(mesh.PhysicsAsset)==fullname(expected),'Native head metadata mismatch: PhysicsAsset')
    end
end
local function capture(head,original,mapping)
    local s={head=head,original=original,materials={},morphs={}}
    for i=1,#original.Materials do
        local material=head:GetMaterial(i-1)
        assert(valid(material),'Current skin material '..i..' unavailable')
        s.materials[i]=material
    end
    for _,key in ipairs({'BS_Anger1','BS_Anger2','BS_Pain'}) do s.morphs[key]=head:GetMorphTarget(FName(key)) end
    s.elfMaterials={}
    for i,index in ipairs(mapping) do s.elfMaterials[i]=s.materials[index] end
    return s
end
local CREASE_PARAMETERS={'CustomColorFace','CustomColorFaceR','CustomColorFaceG','CustomColorR','CustomColorG','CustomColorB','CustomColor'}
local function updateCrease(s)
    local mesh=s.head:GetSkeletalMeshAsset()
    local faceIndex,creaseIndex
    for i=1,#mesh.Materials do
        for _,label in ipairs(slotNames(mesh.Materials[i])) do
            if label=='T_CHR_FACE' then faceIndex=i end
            if label=='T_ELF_EAR_CREASE' then creaseIndex=i end
        end
    end
    assert(faceIndex and creaseIndex and faceIndex~=creaseIndex,'Distinct face/ear-shading slots required')
    local source=s.elfMaterials[faceIndex]
    if not valid(s.crease) then
        local parent=source.Parent
        assert(valid(parent),'Native skin material parent unavailable')
        s.crease=s.head:CreateDynamicMaterialInstance(creaseIndex-1,parent,FName('ElfEarCrease'))
        assert(valid(s.crease) and fullname(s.crease)~=fullname(source),'Separate ear crease material unavailable')
        s.crease:K2_CopyMaterialInstanceParameters(source,false)
        print('[CustomizationF5] Created native skin crease instance; tint factor 0.65\n')
    end
    for _,parameter in ipairs(CREASE_PARAMETERS) do
        local c=source:K2_GetVectorParameterValue(FName(parameter))
        s.crease:SetVectorParameterValue(FName(parameter),{R=c.R*.65,G=c.G*.65,B=c.B*.65,A=c.A})
    end
    s.head:SetMaterial(creaseIndex-1,s.crease)
end
local function restore()
    local s=state
    if not s then return end
    if valid(s.head) and isCustom(s.head:GetSkeletalMeshAsset()) then
        assert(valid(s.original),'Original head expired; a native appearance refresh or restart restores it')
        s.head:SetSkeletalMeshAsset(s.original)
        for i,material in ipairs(s.materials) do if valid(material) then s.head:SetMaterial(i-1,material) end end
        for key,value in pairs(s.morphs) do s.head:SetMorphTarget(FName(key),value,false) end
    end
    state=nil
end
local function apply()
    local pawn,head,gender=player()
    local resources=pawn.ResourceManager
    if valid(resources) and not resources:HasLoadCompleted() then return false end
    local original=head:GetSkeletalMeshAsset()
    assert(valid(original),'Native head is still loading')
    if isCustom(original) then
        assert(state and state.gender==gender,'Character changed; choose Human and retry after native appearance finishes loading')
        updateCrease(state)
        return true
    end
    verifyBoneContract(head)
    local mesh=loadCustom(gender)
    verifyNativeMetadata(original,mesh,gender)
    local mapping=materialMapping(original,mesh)
    if valid(original.Skeleton) then
        assert(valid(mesh.Skeleton) and fullname(original.Skeleton)==fullname(mesh.Skeleton),'Head skeleton mismatch; refused swap')
    end
    local s=capture(head,original,mapping)
    s.gender=gender
    state=s
    local ok,err=pcall(function()
        print("[CustomizationF5] Elf251: validated native bones, metadata and material roles; applying mesh\n")
        head:SetSkeletalMeshAsset(mesh)
        verifyBoneContract(head)
        print("[CustomizationF5] Elf251: mesh assigned, native bone contract confirmed\n")
        for i,material in ipairs(s.elfMaterials) do head:SetMaterial(i-1,material) end
        updateCrease(s)
        for key,value in pairs(s.morphs) do head:SetMorphTarget(FName(key),value,false) end
        assert(isCustom(head:GetSkeletalMeshAsset()),'Elf mesh did not apply')
    end)
    if not ok then pcall(restore); error(err) end
    return true
end
local refreshTask=nil
local watchedPlayerState=nil
local refreshLog=print
local refreshHooksInstalled=false
local function monitor(log)
    -- A bounded job after an explicit appearance/equipment change. No idle loop.
    if choice~=2 or refreshTask then return end
    -- About 4 seconds of retries (was 2): slow loads could outlast the shorter window.
    local task={generation=ticket,left=16}; refreshTask=task
    local function tick()
        if refreshTask~=task then return end
        if choice~=2 or ticket~=task.generation then refreshTask=nil; return end
        local pawn=H.GetPlayer()
        if valid(pawn) and valid(pawn.PlayerState) and state and pawn.PlayerState.AvatarData.Gender~=state.gender then
            choice=1;ticket=ticket+1;refreshTask=nil;pcall(restore)
            log('Elf option disabled after gender change; native head retained'); return
        end
        local ok,ready=pcall(apply)
        if ok and ready then refreshTask=nil; return end
        task.left=task.left-1
        if task.left>0 then ExecuteInGameThreadWithDelay(250,tick)
        else
            refreshTask=nil
            log('Elf change refresh stopped after bounded retries: '..tostring(ready))
        end
    end
    ExecuteInGameThreadWithDelay(250,tick)
end
local function installRefreshEvents(log)
    refreshLog=log
    if refreshHooksInstalled then return end
    local ok,err=pcall(function()
        RegisterHook('/Script/ROD.RODPlayerState:OnRep_AvatarData',function() end,function(ctx)
            if choice~=2 or not watchedPlayerState then return end
            local good,changed=pcall(function() return fullname(ctx:get())==watchedPlayerState end)
            if good and changed then monitor(refreshLog) end
        end)
        RegisterHook('/Script/ROD.RODEquipmentMenuProcessor:OnMeshChangeCompleted',function() end,function()
            if choice==2 then monitor(refreshLog) end
        end)
    end)
    refreshHooksInstalled=ok
    if not ok then log('Elf change notification unavailable: '..tostring(err)) end
end
function M.select(index,log)
    assert(index==1 or index==2,'Unknown custom head option')
    log=log or print
    installRefreshEvents(log)
    if index==1 then
        restore();choice=1;ticket=ticket+1;refreshTask=nil;watchedPlayerState=nil;log('Head option: Human (native)')
    else
        assert(apply(),'Avatar resources are loading; try Elf again in a moment')
        choice=2;watchedPlayerState=fullname(H.GetPlayer().PlayerState);monitor(log);log('Head option: Updated elf ears (matches current male/female character)')
    end
    local presentation=package.loaded.head_presentations
    if presentation then presentation.refreshPlayer() end
end
function M.resetProfile()
    -- A different pawn must never receive a previous character's mesh snapshot.
    state=nil;choice=1;ticket=ticket+1;refreshTask=nil;watchedPlayerState=nil
end
-- Independent render copies keep their own native material snapshot. Never
-- borrow another character's face materials or mutate the player's selection.
local presentations={}
function M.presentationHead(actor)
    local function head(component)
        local ok,ref=pcall(function() return component:get() end)
        if ok and valid(ref) then component=ref end
        if not valid(component) then return end
        local mesh=component:GetSkeletalMeshAsset()
        if valid(mesh) and (isCustom(mesh) or nativeSpec(mesh) or bakedSpec(mesh)) then return component end
    end
    -- EAvatarPartsKind::Head is 1. Eyebrows can also have a T_CHR_FACE
    -- material, so that role alone must never identify a replacement target.
    local ok,component=pcall(function()
        local candidate=head(actor:GetHeroMesh(1))
        if candidate and fullname(candidate:GetOwner())==fullname(actor) then return candidate end
    end)
    if ok and component then return component end
    for _,field in ipairs({'SkeletalMeshComponent','Mesh'}) do
        ok,component=pcall(function() return head(actor[field]) end)
        if ok and component then return component end
    end
    ok,component=pcall(function()
        local components=actor.SkeletalMeshComponents
        for i=1,math.min(#components,64) do
            local found=head(components[i])
            if found then return found end
        end
    end)
    if ok and component then return component end
    error('Native presentation head component not ready')
end
function M.present(head,gender,enabled,source,profile)
    assert(valid(head),'Presentation head unavailable')
    local key=fullname(head);local previous=presentations[key]
    local original=head:GetSkeletalMeshAsset()
    if not previous then
        for name,record in pairs(presentations) do
            if not valid(record.head) then presentations[name]=nil end
        end
    end
    if not enabled then
        if isCustom(original) then
            local native=valid(source) and source:GetSkeletalMeshAsset() or nil
            local fromPlayer=valid(native) and nativeSpec(native)~=nil
            if not fromPlayer then native=previous and previous.original end
            if valid(native) and not isCustom(native) then
                -- The extra crease override otherwise survives a mesh swap and
                -- can occupy the third slot of a later native beard or face.
                for i=#native.Materials,#original.Materials-1 do head:SetMaterial(i,nil) end
                head:SetSkeletalMeshAsset(native)
                for i=0,#native.Materials-1 do
                    local material
                    if fromPlayer then material=source:GetMaterial(i) else material=previous.materials[i+1] end
                    head:SetMaterial(i,valid(material) and material or nil)
                end
            end
        end
        presentations[key]=nil;return not isCustom(head:GetSkeletalMeshAsset())
    end
    if source~=nil then
        if not valid(source) then return false end
        local mesh=source:GetSkeletalMeshAsset()
        if not isCustom(mesh) then return false end
        -- Cinematic CopyAvatar can bake/copy the native two-slot layout. Copy
        -- the complete chosen head and all three live slots after that finishes.
        local swapped=fullname(original)~=fullname(mesh)
        local materials={}
        for i=0,#mesh.Materials-1 do
            materials[i]=source:GetMaterial(i)
            assert(valid(materials[i]),'Presentation source material missing')
        end
        if swapped then
            verifyBoneContract(head)
            if not isCustom(original) then
                previous={head=head,original=original,materials={}}
                for i=1,#original.Materials do previous.materials[i]=head:GetMaterial(i-1) end
                presentations[key]=previous
            end
            head:SetSkeletalMeshAsset(mesh)
        end
        for i=0,#mesh.Materials-1 do
            -- Preserve the cinematic's valid face/animation MID. The live dump
            -- shows slots 1 and 2 are missing, while slot 0 is already correct.
            if swapped or not valid(head:GetMaterial(i)) then head:SetMaterial(i,materials[i]) end
            assert(valid(head:GetMaterial(i)),'Cinematic material readback failed at slot '..i)
        end
        return true
    end
    if isCustom(original) then
        if previous and (previous.profile~=profile or previous.gender~=gender) then
            M.present(head,nil,false)
            return false
        end
        -- A title-screen bake can reset overrides on the mesh we already
        -- installed. Repair from this preview's own snapshot.
        if previous and previous.elfMaterials and previous.gender==gender then
            for i,v in ipairs(previous.elfMaterials) do
                if not valid(head:GetMaterial(i-1)) then
                    local role=text(original.Materials[i].MaterialSlotName)
                    head:SetMaterial(i-1,role=='T_ELF_EAR_CREASE' and previous.crease or v)
                end
            end
        end
        return previous~=nil and previous.elfMaterials~=nil
    end
    verifyBoneContract(head)
    local mesh=loadCustom(gender)
    local mapping
    if nativeSpec(original) then
        verifyNativeMetadata(original,mesh,gender)
        mapping=materialMapping(original,mesh)
    else
        local spec,id=bakedSpec(original)
        assert(spec,'Unsupported baked preview head: '..describe(original))
        mapping=materialMapping(original,mesh,spec,id)
    end
    assert(valid(original.Skeleton) and valid(mesh.Skeleton) and fullname(original.Skeleton)==fullname(mesh.Skeleton),'Preview skeleton mismatch')
    local snapshot=capture(head,original,mapping)
    snapshot.gender=gender
    snapshot.profile=profile
    presentations[key]=snapshot
    local ok,problem=pcall(function()
        head:SetSkeletalMeshAsset(mesh)
        for i,v in ipairs(snapshot.elfMaterials) do head:SetMaterial(i-1,v) end
        updateCrease(snapshot)
    end)
    if not ok then
        M.present(head,nil,false)
        error(problem)
    end
    return true
end
function M.current_choice() return choice end
function M.detach(s)
    require('ears_native_category').detach(s)
end
function M.attach(s,log)
    local bound,problem=pcall(function() require('extras_store').bind(s) end)
    if not bound then log('Extras profile unavailable: '..tostring(problem)) end
    installRefreshEvents(log)
    require('ears_native_category').attach(s,M,log)
end
return M

