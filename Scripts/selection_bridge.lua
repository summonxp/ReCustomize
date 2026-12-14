-- Read-only input metadata for the installed September 25 game build.
local M={}
local body={[3]='Chest',[4]='Arms',[5]='ForeArms',[6]='Hands',[7]='Belly',
    [8]='Butts',[9]='Hips',[10]='Thighs',[11]='Legs',[12]='Feet'}
local part={[14]='HeadGearID',[25]='HeadID',[28]='FrecklesID',[29]='MoleID'}
local face={[17]='Eyebrows',[19]='Eyeline',[21]='Pupil',[24]='Nose'}
local colors={
    [13]={'SkinColorPalletDataAsMap','bDefaultSkinColor','CustomColorFaceR','CustomColorFaceG'},
    [15]={'GeneralColorPalletDataAsMap','bDefaultHairColor','CustomColorHairR'},
    [16]={'GeneralColorPalletDataAsMap','bDefaultAccessoryColor','CustomColorHairB'},
    [18]={'GeneralColorPalletDataAsMap','bDefaultEyebrowColor','CustomColorFaceB'},
    [20]={'EyelineColorPalletDataAsMap','bDefaultEyelineColor','CustomColorEye'},
    [22]={'EyeColorPalletDataAsMap','bDefaultPupilColor','CustomColorPupilR','CustomColorPupilG'},
    [23]={'EyePointColorPalletDataAsMap','bDefaultPupilPointColor','CustomColorPupilB'},
    [26]={'LipColorPalletDataAsMap','bDefaultLipColor','CustomColorLip'},
    [27]={'GeneralColorPalletDataAsMap','bDefaultBeardColor','CustomColorBeard'}
}
local function unwrap(v)
    local ok,r=pcall(function() return v:get() end)
    return ok and r or v
end
local function color(v)
    local r={}; for _,k in ipairs({'R','G','B','A'}) do r[k]=v[k] end; return r
end
local function row(map,id)
    assert(map:Contains(id),'Unknown appearance ID '..tostring(id))
    return unwrap(map:Find(id))
end
function M.change(value,kind,id,assets)
    assert(type(id)=='number' and id==id and math.abs(id)<1000000,'Invalid selection')
    id=id<0 and math.ceil(id) or math.floor(id)
    if body[kind] then value.appearance[body[kind]]=id/100
    elseif part[kind] then value.parts[part[kind]]=id
    elseif face[kind] then value.appearance[face[kind]]=id
    elseif kind==2 then assert(id==0 or id==1,'Invalid gender'); value.Gender=id
    elseif kind==30 then
        -- An unset preset voice does not name a row; retain the current voice.
        if id~=-1 then value.Voice=row(assets.VoiceDataAsMap,id).SwitchName:ToString() end
    elseif colors[kind] then
        local c=colors[kind]
        if id==-1 then value.appearance[c[2]]=true; return end
        local r=row(assets[c[1]],id)
        value.appearance[c[2]]=false
        value.appearance[c[3]]=color(r.MainColor)
        if c[4] then value.appearance[c[4]]=color(r.SubColor) end
        if kind==13 then value.appearance.CustomColorSkin=color(r.SubColor) end
    else error('Unsupported input kind '..tostring(kind)) end
end
function M.preset(value,p,assets)
    M.change(value,2,p.BodyType,assets)
    local fields={'Chest','UpperArm','ForeArm','Hands','Belly','Butts','Hips','Thights','Legs','Feet'}
    for i,f in ipairs(fields) do M.change(value,i+2,p[f],assets) end
    for k,f in pairs({[14]='HeadGearID',[17]='EyebrowsID',[19]='EyelineID',[21]='PupilID',
        [24]='NoseID',[25]='JawID',[28]='FrecklesID',[29]='MoleID',[30]='VoiceID',
        [13]='SkinColorID',[15]='HairColorID',[16]='HairMeshColorID',[18]='EyebrowsColorID',
        [20]='EyelineColorID',[22]='EyeBaseColorID',[23]='EyePointColorID',[26]='LipColorID',[27]='BeardColorID'}) do
        M.change(value,k,p[f],assets)
    end
end
function M.install(api)
    M.api=api
    local function property(cls,n,typ,offset)
        RegisterCustomProperty({Name=n,Type=typ,BelongsToClass='/Script/ROD.'..cls,OffsetInternal=offset})
    end
    for _,cls in ipairs({'RODACPartsListViewWidget','RODACColorPalletListWidget','RODACVoiceListViewWidget'}) do
        property(cls,'F5_InputKind',PropertyTypes.ByteProperty,0x490)
    end
    property('RODAvatarCustomizeSlideBarWidget','F5_InputKind',PropertyTypes.ByteProperty,0x468)
    property('RODAvatarCustomizeTextItemWidget','F5_InputKind',PropertyTypes.ByteProperty,0x468)
    property('RODAvatarCustomizeTextItemWidget','F5_SelectedIndex',PropertyTypes.IntProperty,0x490)
    for _,cls in ipairs({'RODACPartsListViewItem','RODACColorPalletListViewItem','RODACVoiceListViewItem'}) do
        property(cls,'F5_ValueID',PropertyTypes.IntProperty,0x30)
    end
    local function hook(cls,fn,cb)
        local ok,err=pcall(function()
            RegisterHook('/Script/ROD.'..cls..':'..fn,function() end,function(ctx,...)
                local input=unwrap(ctx)
                local widget=api.active(input)
                if not widget then return end
                local args={...}
                local done,problem=pcall(function() cb(widget,input,table.unpack(args)) end)
                if not done then api.log('Input bridge stopped for '..fn..': '..tostring(problem)) end
            end)
        end)
        api.log((ok and 'Hook ready: ' or 'Hook unavailable: ')..cls..':'..fn..(ok and '' or (' '..tostring(err))))
    end
    local function change(widget,kind,id)
        local dm=FindFirstOf('RODDataManager'); assert(dm and dm:IsValid(),'Appearance data manager unavailable')
        local value=api.capture(widget)
        M.change(value,kind,id,dm:GetAvatarCustomizeData())
        api.commit(widget,value)
        api.log('Selection kind='..tostring(kind)..' value='..tostring(id))
    end
    for _,cls in ipairs({'RODACPartsListViewWidget','RODACColorPalletListWidget','RODACVoiceListViewWidget'}) do
        hook(cls,'ListFocusDelegate',function(w,input,index)
            index=unwrap(index); if index<0 then return end
            local item=unwrap(input.ItemContents[index+1])
            assert(item and item:IsValid(),'Selection row unavailable')
            change(w,input.F5_InputKind,item.F5_ValueID)
        end)
    end
    hook('RODAvatarCustomizeSlideBarWidget','OnSlideBarChangedDelegate',function(w,input,v)
        local kind,id=input.F5_InputKind,unwrap(v)
        local fields={[3]='Chest',[4]='Arms',[5]='ForeArms',[6]='Hands',[7]='Belly',[8]='Butts',[9]='Hips',[10]='Thighs',[11]='Legs',[12]='Feet'}
        if fields[kind] then
            assert(type(id)=='number' and id==id and math.abs(id)<1000000,'Invalid body slider value')
            w.LocalAvatarData.AvatarData.AppearanceData[fields[kind]]=math.floor(id)/100
        else change(w,kind,id) end
    end)
    hook('RODACLipColorPalletListWidget','ListFocusDelegate',function(w,input,index)
        index=unwrap(index); if index>=0 then change(w,26,input.ColorPalletIDs[index+1]) end
    end)
    local function queuePreset(w)
        local state=api.state()
        if state then state.pendingPresetIndex=w.SelectPresetIndex end
    end
    hook('RODAvatarCustomizeWidget','PresetListClickDownDelegate',function(w,input,button,kind)
        if unwrap(button)==1 and unwrap(kind)==1 then queuePreset(w) end
    end)
    hook('RODAvatarCustomizeWidget','PresetListButtonDownDelegate',function(w,input,button)
        if unwrap(button)==1 then queuePreset(w) end
    end)
end
-- Native C++ calls can bypass UFunction hooks. Observe reflected control state
-- as a fallback, using the actual list index instead of creator working data.
function M.pollActions(widget,state)
    if state.customPresetsOpen then state.pendingPresetIndex=nil; return end
    local manager=state.controller.RODUIManagerRef
    if not manager or not manager:IsValid() then return end
    local down=manager:IsInputPressed(1)==true -- Virtual_Accept
    if down and not state.presetAcceptDown then
        local ok,tab=pcall(function() return widget.MainSwitchingTab.TabWidget.CurrentIndex end)
        if ok and tab==0 then state.pendingPresetIndex=widget.SelectPresetIndex end
    end
    state.presetAcceptDown=down
    local voiceDown=manager:IsInputPressed(4)==true -- Virtual_Option2: Play Voice
    if voiceDown and not state.voicePreviewDown then state.voicePreviewRequested=true end
    state.voicePreviewDown=voiceDown
end
function M.previewVoice(widget,state)
    local visible=false
    for _,input in ipairs(FindAllOf('RODACVoiceListViewWidget') or {}) do
        if input:IsValid() and input:IsVisible() then visible=true; break end
    end
    if not visible then return end
    local pawn=require('UEHelpers').GetPlayer()
    assert(pawn and pawn:IsValid(),'Voice preview player unavailable')
    local head=pawn:GetHeadAkComponent()
    assert(head and head:IsValid(),'Voice preview audio unavailable')
    local voice=pawn.PlayerState.AvatarData.Voice:ToString()
    head:SetSwitch(nil,'Switch_Avatar_Voice',voice)
    local index=widget.VoicePatternIndex
    local pattern=unwrap(widget.VoicePatterns[index+1])
    assert(pattern,'Voice preview pattern unavailable')
    head:SetSwitch(nil,'Switch_AvatarCustomize_Pattern',pattern:ToString())
    local path='/Game/WwiseAudio/Events/VOFX/VOFX/Play_VOFX_AvatarCustomize.Play_VOFX_AvatarCustomize'
    local event=StaticFindObject(path)
    if (not event or not event:IsValid()) and type(LoadAsset)=='function' then event=LoadAsset(path) end
    assert(event and event:IsValid(),'Voice preview event not loaded')
    pawn:PlayVoice(event,'Play_VOFX_AvatarCustomize')
    M.api.log('Voice preview requested: '..voice)
end
function M.applyPreset(widget,state,index)
    assert(type(index)=='number' and index%1==0 and index>=0,'Invalid preset index')
    local dm=FindFirstOf('RODDataManager'); assert(dm and dm:IsValid(),'Preset manager unavailable')
    local presets=dm:GetAvatarCustomizePresetData()
    assert(presets and presets:IsValid(),'Preset data unavailable')
    assert(presets:IsValidPresetCustomizeData(index),'Preset index unavailable '..index)
    local value=M.api.capture(widget)
    M.preset(value,presets:GetPresetCustomizeData(index),dm:GetAvatarCustomizeData())
    M.api.commit(widget,value)
    state.presetObservedIndex=index
    state.inputs={} -- Rebaseline controls refreshed by the native preset action.
    M.api.log('Preset applied index='..index)
end
function M.poll(widget,state)
    if state.customPresetsOpen then state.pendingPresetIndex=nil; return end
    state.inputs=state.inputs or {}
    if state.voicePreviewRequested then
        state.voicePreviewRequested=nil
        local ok,err=pcall(function() M.previewVoice(widget,state) end)
        if not ok then M.api.log('Voice preview failed: '..tostring(err)) end
    end
    -- Native confirmation updates SelectPresetIndex; highlighting alone does not.
    local index=widget.SelectPresetIndex
    local changed=state.presetObservedIndex~=nil and type(index)=='number' and index~=state.presetObservedIndex
    if state.presetObservedIndex==nil and type(index)=='number' then state.presetObservedIndex=index end
    local pending=state.pendingPresetIndex
    state.pendingPresetIndex=nil
    if pending~=nil or changed then
        local selected=pending~=nil and pending or index
        local ok,err=pcall(function() M.applyPreset(widget,state,selected) end)
        if not ok then
            state.presetObservedIndex=index
            M.api.log('Preset application stopped: '..tostring(err))
        else return end
    end
    local function observe(input,kind,id)
        local key=input:GetFullName()
        local token=tostring(kind)..':'..tostring(id)
        local before=state.inputs[key]; state.inputs[key]=token
        if before==nil or before==token then return end
        local fields={[3]='Chest',[4]='Arms',[5]='ForeArms',[6]='Hands',[7]='Belly',[8]='Butts',[9]='Hips',[10]='Thighs',[11]='Legs',[12]='Feet'}
        if fields[kind] then
            assert(type(id)=='number' and id==id and math.abs(id)<1000000,'Invalid body slider value')
            widget.LocalAvatarData.AvatarData.AppearanceData[fields[kind]]=math.floor(id)/100
            return
        end
        local dm=FindFirstOf('RODDataManager')
        local value=M.api.capture(widget)
        M.change(value,kind,id,dm:GetAvatarCustomizeData())
        M.api.commit(widget,value)
        M.api.log('Observed control selection kind='..kind..' value='..id)
    end
    for _,cls in ipairs({'RODACPartsListViewWidget','RODACColorPalletListWidget','RODACVoiceListViewWidget','RODAvatarCustomizeSlideBarWidget','RODAvatarCustomizeTextItemWidget'}) do
        for _,input in ipairs(FindAllOf(cls) or {}) do
            local ok,err=pcall(function()
                if not input:IsValid() or not input:IsVisible() then return end
                local kind=input.F5_InputKind
                if cls=='RODAvatarCustomizeTextItemWidget' then
                    local index=input.F5_SelectedIndex
                    if kind==2 and (index==0 or index==1) then observe(input,kind,index)
                    elseif kind==25 and type(index)=='number' and index>=0 and index%1==0 then observe(input,kind,index) end
                elseif cls=='RODAvatarCustomizeSlideBarWidget' then
                    observe(input,kind,input.Slider:GetValue())
                else
                    local index=input.CurrentIndex
                    local item
                    if input.ListView and input.ListView:IsValid() then item=unwrap(input.ListView:BP_GetSelectedItem()) end
                    if not item or not item:IsValid() then
                        if index<0 then return end
                        item=unwrap(input.ItemContents[index+1])
                    end
                    if item and item:IsValid() then observe(input,kind,item.F5_ValueID) end
                end
            end)
            if not ok and not state.inputError then state.inputError=true; M.api.log('Control observation failed: '..tostring(err)) end
        end
    end
end
function M.diagnostics(log)
    for _,cls in ipairs({'RODACPartsListViewWidget','RODACColorPalletListWidget','RODAvatarCustomizeSlideBarWidget'}) do
        local all=FindAllOf(cls) or {}; log('Input instances '..cls..'='..#all)
        for _,v in ipairs(all) do
            pcall(function() log(v:GetFullName()..' visible='..tostring(v:IsVisible())..' kind='..tostring(v.F5_InputKind)..' index='..tostring(v.CurrentIndex)) end)
        end
    end
end
return M
