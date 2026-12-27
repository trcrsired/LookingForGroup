-- CurseForge release build trigger
local LookingForGroup = LibStub("AceAddon-3.0"):NewAddon("LookingForGroup","AceEvent-3.0","AceConsole-3.0")

-- Never write to Blizzard's shared GameTooltip: on 12.x that taints its fields
-- for the rest of the session, which breaks unrelated secure UI that calls
-- GameTooltip:GetOwner() (including action bar button updates). Use our own
-- tooltip frame for all LookingForGroup tooltips instead.
local LookingForGroupTooltip
do
	local ok, frame = pcall(CreateFrame, "GameTooltip", "LookingForGroupTooltip", UIParent, "GameTooltipTemplate")
	if ok and frame then
		frame:Hide()
		LookingForGroupTooltip = frame
	else
		LookingForGroupTooltip = GameTooltip
	end
end
LookingForGroup.tooltip = LookingForGroupTooltip

local C_AddOns = C_AddOns
if C_AddOns == nil then
LookingForGroup.C_AddOns =
{
LoadAddOn = LoadAddOn,
GetNumAddOns = GetNumAddOns,
GetAddOnMetadata = GetAddOnMetadata,
IsAddOnLoaded = IsAddOnLoaded,
GetAddOnInfo = GetAddOnInfo,
GetAddOnDependencies = GetAddOnDependencies
}
else
LookingForGroup.C_AddOns = C_AddOns
end

local LFG_C_AddOns = LookingForGroup.C_AddOns
local GetAddOnMetadata = LFG_C_AddOns.GetAddOnMetadata
local GetAddOnInfo = LFG_C_AddOns.GetAddOnInfo
local GetNumAddOns = LFG_C_AddOns.GetNumAddOns
local IsAddOnLoaded = LFG_C_AddOns.IsAddOnLoaded
local LoadAddOn = LFG_C_AddOns.LoadAddOn

function LookingForGroup:OnInitialize()
	self.db = LibStub("AceDB-3.0"):New("LookingForGroupDB",{profile = ((GetCurrentRegion()==5 and {spam_filter_maxlength=120,spam_filter_digits=2,spam_filter_hyperlinks=2}) or {spam_filter_maxlength=80,hardware = true})},true)
	self:RegisterChatCommand("LookingForGroup", "ChatCommand")
	self:RegisterChatCommand("LFG", "ChatCommand")
	self:RegisterChatCommand(LFG_TITLE:gsub(" ",""), "ChatCommand")
	if LFGListFrame then
		if WOW_PROJECT_ID == WOW_PROJECT_MAINLINE or 4 < LE_EXPANSION_LEVEL_CURRENT then
			LookingForGroup.lfgsystemactivate = true
		end
	end
	local disable_pve_frame
	for i = 1, GetNumAddOns() do
		if GetAddOnMetadata(i, "X-LFG-DISABLE-PVEFRAME") then
			local name, title, notes, loadable, reason, security, newVersion = GetAddOnInfo(i)
			if loadable or reason == "DEMAND_LOADED" then
				disable_pve_frame = true
				break
			end
		end
	end
	local portal = GetCVar("portal")
	local isprivateserver
	if portal == "127.0.0.1" then
		isprivateserver = true
	end
	local region = GetCurrentRegion()
	if isprivateserver then
		region = GetRealmName()
		LookingForGroup.privateservername = region
	end
	for i = 1, GetNumAddOns() do
		local metadata = GetAddOnMetadata(i, "X-LFG-REGION")
		if metadata and (metadata == "0" or region == tonumber(metadata)) then
			LoadAddOn(i)
		end
	end
	local event_zero
	for j=1,2 do
		local xevent,xmessage
		if j==1 then
			xevent = "X-LFG-EVENT"
			xmessage = "X-LFG-MESSAGE"
		elseif disable_pve_frame then
			xevent = "X-LFG-DISABLE-PVEFRAME-EVENT"
			xmessage = "X-LFG-DISABLE-PVEFRAME-MESSAGE"
		else
			xevent = "X-LFG-PVEFRAME-EVENT"
			xmessage = "X-LFG-PVEFRAME-MESSAGE"
		end
		for i = 1, GetNumAddOns() do
			local events = GetAddOnMetadata(i, xevent)
			if events then
				if events == "0" then
					event_zero = true
				else
					for event in gmatch(events, "([^,]+)") do
						self:RegisterEvent(event,"loadevent",i)
					end
				end
			end
			local messages = GetAddOnMetadata(i,xmessage)
			if messages then
				for message in gmatch(messages, "([^,]+)") do
					self:RegisterMessage(message,"loadevent",i)
				end
			end
		end
	end
	if event_zero then
		self:LOADING_SCREEN_DISABLED()
	else
		LookingForGroup.LOADING_SCREEN_DISABLED = nil
	end
	if disable_pve_frame then
		LookingForGroup.disable_pve_frame = nop
		LookingForGroup.enable_pve_frame = nop
	end
	self.OnInitialize = nil
end

function LookingForGroup:ChatCommand(input)
	self:SendMessage("LFG_ChatCommand",input)
end

function LookingForGroup:OnEnable()
	self.load_time = GetTime()
	self.OnInitialize = nil
	self.OnEnable = nil
end

function LookingForGroup.resume(current,...)
	local current_status = coroutine.status(current)
	if current_status =="suspended" then
		local status, msg = coroutine.resume(current,...)
		if not status then
			LookingForGroup:Print(msg)
		end
		return status,msg
	end
	return current_status
end

-- C_FriendList.SendWho is hardware-event restricted in 12.x. Call this
-- directly from OnClick before dispatching LFG messages, lazy-loading the CR
-- addon or entering the scan coroutine.
function LookingForGroup.SendCRScanWho()
	local _, instanceType = GetInstanceInfo()
	if instanceType ~= "none" then
		LookingForGroup.cr_scan_who_sent = nil
		return false
	end
	FriendsFrame:UnregisterEvent("WHO_LIST_UPDATE")
	C_FriendList.SetWhoToUi(0)
	C_FriendList.SendWho(table.concat{"z-\"", GetRealZoneText(), "\""})
	LookingForGroup.cr_scan_who_sent = true
	return true
end

function LookingForGroup.Search(category,filters,preferredfilters,crossfactionlisting)
	LookingForGroup:SendMessage("LFG_CORE_FINALIZER",0)
	C_LFGList.Search(category,filters,preferredfilters,C_LFGList.GetLanguageSearchFilter(),crossfactionlisting)
	local current = coroutine.running()
	local function resume(...)
		LookingForGroup.resume(current,...)
	end
	LookingForGroup:RegisterEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED",resume)
	LookingForGroup:RegisterEvent("LFG_LIST_SEARCH_FAILED",resume)
	local r = coroutine.yield()
	LookingForGroup:UnregisterEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED")
	LookingForGroup:UnregisterEvent("LFG_LIST_SEARCH_FAILED")
	if r == "LFG_LIST_SEARCH_RESULTS_RECEIVED" then
		return C_LFGList.GetSearchResults()
	end
	return 0
end

function LookingForGroup:loadevent(p,event,...)
	LookingForGroup:UnregisterEvent(event)
	LookingForGroup:UnregisterMessage(event)
	if IsAddOnLoaded(p) then
		self:SendMessage(event,...)
		return true
	end
	LoadAddOn(p)
	if IsAddOnLoaded(p) then
		local addon = GetAddOnMetadata(p,"X-LFG-EM-HOSTER") or GetAddOnInfo(p)
		local a = LibStub("AceAddon-3.0"):GetAddon(addon)
		a[event](a,event,...)
		collectgarbage("collect")
		return true
	end
end

function LookingForGroup:LOADING_SCREEN_DISABLED()
	local name,v = GetInstanceInfo()
	if v == "none" or v == "scenario" then
		for i = 1, GetNumAddOns() do
			if GetAddOnMetadata(i, "X-LFG-EVENT") == "0" then
				LoadAddOn(i)
			end
		end
		self:UnregisterEvent("LOADING_SCREEN_DISABLED")
		LookingForGroup.LOADING_SCREEN_DISABLED = nil
	else
		self:RegisterEvent("LOADING_SCREEN_DISABLED")
	end
end

function LookingForGroup.accepted(...)
	LookingForGroup.accepted = nil
	local loaded, reason = LoadAddOn("LookingForGroup_Auto")
	if not loaded then return true end
	return LookingForGroup.accepted(...)
end

function LookingForGroup.realm_filter(name)
	if not name then return true end
	local profile = LookingForGroup.db.profile
	local mode_rf = profile.mode_rf
	local flags_disable = profile.flags_disable
	if mode_rf == nil and flags_disable then
		return
	end
	local _,realm = strsplit("-",name)
	if realm == nil then return end
	if mode_rf ~= nil then
		local t
		local realm_filters = profile.realm_filters
		if realm_filters and realm_filters[realm] then
			t = true
		end
		if mode_rf == false then
			t = not t
		end
		if t then
			return true
		end
	end
	local flags_tb = profile.flags
	local flags = LookingForGroup.flags
	if not flags_disable and flags_tb and flags then
		local f3 = flags[3][realm]
		local f
		if f3 == nil then
			f = flags_tb[0]
		else
			f = flags_tb[f3]
		end
		if f then
			return true
		elseif f == false then
			return
		end
		local has_white = profile.flags_has_white
		if has_white then
			return true
		end
	end
end

function LookingForGroup.create_popup()
	LookingForGroup.create_popup = nil
	local popup = CreateFrame("Frame","LFGPopupFrame",UIParent)
	popup:Hide()
	tinsert(UISpecialFrames, popup:GetName())
	LookingForGroup.popup = popup
	popup:SetScript("OnHide",function(self)
		if self.attached_frame then
			self.attached_frame:Hide()
			self.attached_frame = nil
		end
		self.func_tb = nil
	end)
	local bgtexture = popup:CreateTexture(nil,"BACKGROUND")
	bgtexture:SetTexture(131071)
	bgtexture:SetAllPoints(popup)
	popup.bgtexture = bgtexture
	popup:SetPoint("TOP", UIParent, "TOP", 0, -135)
	popup:SetFrameStrata("TOOLTIP")
	local text = popup:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	text:SetPoint("TOP", 0, -16)
	popup.text = text
	popup.buttons = {}
end

function LookingForGroup.show_popup(text,tb,attached_frame)
	if LookingForGroup.create_popup then
		LookingForGroup.create_popup()
	end
	local popup = LookingForGroup.popup
	popup.text:SetText(text)
	if popup.attached_frame then
		popup.attached_frame:Hide()
		popup.attached_frame = nil
	end
	local height = 58 + popup.text:GetHeight()
	if attached_frame then
		popup.attached_frame = attached_frame
		attached_frame:SetParent(popup)
		attached_frame:ClearAllPoints()
		attached_frame:SetPoint("TOP",popup.text,"BOTTOM",0,-5)
		height = height + attached_frame:GetHeight() + 5
		attached_frame:Show()
	end
	popup.func_tb = tb
	local buttons = popup.buttons
	local numtb = floor(#tb / 2) + 1
	local width = max(max(30+popup.text:GetWidth(),320),200*numtb)
	popup:SetSize(width,max(70,height))
	local buttonpoint = width/(numtb+1)
	local buttonindex = 0
	for i=1,#tb,2 do
		buttonindex = buttonindex + 1
		local button = buttons[buttonindex]
		if not button then
			button = CreateFrame("Button",nil,popup)
			buttons[buttonindex] = button
		end
		button:ClearAllPoints()
		button:SetSize(130, 21)
		button:SetNormalFontObject(GameFontNormal)
		button:SetHighlightFontObject(GameFontHighlight)
		button:SetNormalTexture(130763) -- "Interface\\Buttons\\UI-DialogBox-Button-Up"
		button:GetNormalTexture():SetTexCoord(0.1, 0.9, 0.2, 0.51875)
		button:GetNormalTexture():SetVertexColor(0,0,0,0.8)
		local script = tb[i]
		button:SetScript("OnClick",function()
			popup.func_tb = nil
			-- Run the callback before hiding the popup. Hiding the clicked frame
			-- first clears the hardware-event / secure context on 12.x and makes
			-- protected LFG calls fail with ForceTaint_Strong / resume() blocked.
			script()
			if LookingForGroup.popup == popup and popup:IsShown() and popup.func_tb == nil then
				popup:Hide()
			end
		end)
		if i == 1 then
			button:SetText(tb[0] or CANCEL)
			button:SetPoint("BOTTOM",popup,"BOTTOMRIGHT",-buttonpoint,8)
		else
			button:SetText(tb[i-1])
			button:SetPoint("BOTTOM",popup,"BOTTOMLEFT",((i-1)/2)*buttonpoint,8)
		end
		button:Show()
	end
	for i=buttonindex+1,#buttons do
		buttons[i]:Hide()
	end
	popup:Show()
end

function LookingForGroup.disable_pve_frame(nochangehookstatus)
	LFGListFrame:UnregisterAllEvents()
	LFGListFrame:Hide()
	GroupFinderFrame.groupButton3:Hide()
	local LFGListPVPStub = LFGListPVPStub
	if LFGListPVPStub then
		LFGListPVPStub:Hide()
	end
	local PVPQueueFrame = PVPQueueFrame
	if PVPQueueFrame then
		PVPQueueFrame.CategoryButton3:Hide()
	end
	if not nochangehookstatus then
		local Hook = LookingForGroup:GetModule("Hook")
		if Hook ~= nil then
			if not Hook:IsHooked("QueueStatusDropDown_AddLFGListButtons") then
				Hook:RawHook("QueueStatusDropDown_AddLFGListButtons",true)
				Hook:RawHook("QueueStatusEntry_SetUpLFGListApplication",true)
				Hook:RawHook("QueueStatusEntry_SetUpLFGListActiveEntry",true)
				Hook:RawHook("LFGListUtil_OpenBestWindow",true)
			end
		end
	end
end

function LookingForGroup.enable_pve_frame(nochangehookstatus)
	LFGListFrame_OnLoad(LFGListFrame)
	LFGListFrame:Show()
	GroupFinderFrame.groupButton3:Show()
	local LFGListPVPStub = LFGListPVPStub
	if LFGListPVPStub then
		LFGListPVPStub:Show()
	end
	local PVPQueueFrame = PVPQueueFrame
	if PVPQueueFrame then
		PVPQueueFrame.CategoryButton3:Show()
	end
	if not nochangehookstatus then
		local Hook = LookingForGroup:GetModule("Hook")
		if Hook ~= nil then
			Hook:Unhook("QueueStatusDropDown_AddLFGListButtons")
			Hook:Unhook("QueueStatusEntry_SetUpLFGListApplication")
			Hook:Unhook("QueueStatusEntry_SetUpLFGListActiveEntry")
			Hook:Unhook("LFGListUtil_OpenBestWindow")
		end
	end
end

function LookingForGroup.lfglist_apis(LFGList)
	if LFGList == C_LFGList or LFGList == nil then
		LFGList = {}
	end
	for k,v in pairs(C_LFGList) do
		if LFGList[k] == nil then
			LFGList[k] = v
		end
	end
	if LFGList.Util_IsEntryEmpowered == nil then
		LFGList.Util_IsEntryEmpowered = LFGListUtil_IsEntryEmpowered
	end
	if LFGList.Util_IsAppEmpowered == nil then
		LFGList.Util_IsAppEmpowered = LFGListUtil_IsAppEmpowered
	end
	if LFGList.C_PartyInfo_InviteUnit == nil then
		LFGList.C_PartyInfo_InviteUnit = C_PartyInfo.InviteUnit
	end
	return LFGList
end

function LookingForGroup.IsLookingForGroupEnabled()
	local lfggroupenabled = C_LFGList.IsPremadeGroupFinderEnabled or C_LFGList.IsLookingForGroupEnabled
	if lfggroupenabled then
		return lfggroupenabled()
	end
	if IsRestrictedAccount() then
		return false
	end
	if GetMaxLevelForLatestExpansion == nil or UnitLevel("player") < GetMaxLevelForLatestExpansion() then
		return false
	end
	return true
end

LookingForGroup.C_LFGList =
{
CreateListing = function(createData)
	-- The positional CreateListing signature was removed in 8.0. Keep the
	-- fallback only for clients old enough to still use it.
	if LookingForGroup.db.profile.api_wod_createlisting and select(4, GetBuildInfo()) < 80000 then
		local activityIDs = createData.activityIDs
		local activityid
		if type(activityIDs) == "table" then
			activityid = activityIDs[1]
		end
		return C_LFGList.CreateListing(activityid,
		createData.requiredItemLevel or 0,
		createData.requiredHonorLevel or 0,
		createData.isAutoAccept or false,
		createData.isPrivateGroup or false,
		createData.questID or 0,
		createData.requiredDungeonScore or 0,
		createData.requiredPvpRating or 0,
		createData.playstyle,
		createData.isCrossFactionListing)
	else
		return C_LFGList.CreateListing(createData)
	end
end,
}

setmetatable(LookingForGroup.C_LFGList, { __index = C_LFGList })

function LookingForGroup.getActivityIDsInTable(tb, infos)
	if tb == nil then
		return {}
	end
	local activityIDs = tb.activityIDs or {}
	local activityID = tb.activityID
	if activityID and next(activityIDs) == nil then
		activityIDs[#activityIDs + 1] = activityID
	end
	if infos then
		if type(infos) == "table" then
			wipe(infos)
		else
			infos = {}
		end
		local C_LFGList_GetActivityInfoTable = C_LFGList.GetActivityInfoTable
		for i=1,#activityIDs do
			local activityID = activityIDs[i]
			local infoi = C_LFGList_GetActivityInfoTable(activityID)
			if infoi == nil then
				infoi = {}
			end
			if infoi.activityID == nil then
				infoi.activityID = activityID
			end
			infos[i]=infoi
		end
	end
	return activityIDs, infos
end

-- LFG entry/search-result tables now expose activityIDs as a list. Older
-- clients (and a few addon-owned tables) still use a singular activityID.
function LookingForGroup.getActivityIDFromInfo(info)
	if info == nil then
		return nil
	end
	local activityIDs = info.activityIDs
	if activityIDs and activityIDs[1] then
		return activityIDs[1]
	end
	return info.activityID
end

function LookingForGroup.hasActivityID(info, activityID)
	if info == nil or activityID == nil then
		return false
	end
	local activityIDs = info.activityIDs
	if activityIDs then
		for i = 1, #activityIDs do
			if activityIDs[i] == activityID then
				return true
			end
		end
	end
	return info.activityID == activityID
end

-- C_LFGList.GetSearchResultMemberInfo was replaced by
-- C_LFGList.GetSearchResultPlayerInfo returning a single table.
function LookingForGroup.GetSearchResultPlayerInfo(searchResultID, memberIndex)
	local getPlayerInfo = C_LFGList.GetSearchResultPlayerInfo
	if getPlayerInfo then
		return getPlayerInfo(searchResultID, memberIndex)
	end
	local getMemberInfo = C_LFGList.GetSearchResultMemberInfo
	if getMemberInfo then
		local role, class, classLocalized, spec = getMemberInfo(searchResultID, memberIndex)
		if role == nil and class == nil then
			return nil
		end
		return {
			assignedRole = role,
			classFilename = class,
			className = classLocalized,
			specName = spec,
		}
	end
end

-- Compatibility wrappers for APIs whose old global aliases now live in
-- Blizzard_Deprecated* and require loadDeprecationFallbacks.
function LookingForGroup.SendChatMessage(...)
	local sendChatMessage = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
	if sendChatMessage then
		return sendChatMessage(...)
	end
end

function LookingForGroup.SendTell(name)
	local sendTell = (ChatFrameUtil and ChatFrameUtil.SendTell) or ChatFrame_SendTell
	if sendTell then
		return sendTell(name)
	end
end

function LookingForGroup.AddIgnore(name)
	local addIgnore = (C_FriendList and C_FriendList.AddIgnore) or AddIgnore
	if addIgnore then
		return addIgnore(name)
	end
end

function LookingForGroup.AddMessageEventFilter(event, func)
	local addFilter = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
	return addFilter(event, func)
end

function LookingForGroup.GetCombatLogEventInfo()
	local getEventInfo = (C_CombatLog and C_CombatLog.GetCurrentEventInfo) or CombatLogGetCurrentEventInfo
	if getEventInfo then
		return getEventInfo()
	end
end

-- The global FrameXML helper SetDesaturation(region, desaturated) was removed
-- in 12.1.0; the region method it wrapped is still available.
function LookingForGroup.SetDesaturation(region, desaturated)
	if not region then
		return
	end
	if region.SetDesaturated then
		return region:SetDesaturated(desaturated and true or false)
	elseif SetDesaturation then
		return SetDesaturation(region, desaturated)
	end
end

-- COMBAT_LOG_EVENT and COMBAT_LOG_EVENT_UNFILTERED are restricted events as of
-- 12.0; the client dispatches ADDON_ACTION_FORBIDDEN even when the call is
-- wrapped in pcall, so never attempt the registration on 12.x. Return true
-- only when the registration was accepted so callers can fall back to polling.
function LookingForGroup.RegisterCombatLogEvent(addon, callback)
	local _, _, _, toc = GetBuildInfo()
	if toc and toc >= 120000 then
		return false
	end
	if not (addon and addon.RegisterEvent) then
		return false
	end
	local ok = pcall(addon.RegisterEvent, addon, "COMBAT_LOG_EVENT_UNFILTERED", callback)
	return ok
end

function LookingForGroup.UninviteUnit(name)
	local uninviteUnit = (C_PartyInfo and C_PartyInfo.UninviteUnit) or UninviteUnit
	if uninviteUnit then
		return uninviteUnit(name)
	end
end

-- 12.0 added a second, non-nilable general playstyle to listing creation.
-- Leaving it at None makes the server reject listings; pick a sane default
-- derived from the legacy playstyle when the caller has no explicit value.
function LookingForGroup.GetGeneralPlaystyle(playstyle)
	local enum = Enum and Enum.LFGEntryGeneralPlaystyle
	if playstyle == 3 then
		return (enum and enum.Expert) or 4
	elseif playstyle == 2 then
		return (enum and enum.FunRelaxed) or 2
	elseif playstyle == 1 then
		return (enum and enum.FunSerious) or 3
	end
	return (enum and enum.FunRelaxed) or 2
end

-- Build the table accepted by the current C_LFGList.CreateListing /
-- C_LFGList.UpdateListing APIs from any older entry-shaped table.
function LookingForGroup.getCreateListingData(info, overrides)
	info = info or {}
	local activityIDs = info.activityIDs
	if activityIDs == nil then
		local activityID = info.activityID
		activityIDs = activityID and { activityID } or {}
	end
	local data =
	{
		activityIDs = activityIDs,
		questID = info.questID,
		isAutoAccept = info.isAutoAccept or info.autoAccept,
		isCrossFactionListing = info.isCrossFactionListing or info.crossFactionListing,
		isPrivateGroup = info.isPrivateGroup or info.privateGroup,
		newPlayerFriendly = info.newPlayerFriendly,
		playstyle = info.playstyle or (Enum and Enum.LFGEntryPlaystyle and Enum.LFGEntryPlaystyle.None) or 0,
		generalPlaystyle = info.generalPlaystyle or LookingForGroup.GetGeneralPlaystyle(info.playstyle),
		requiredDungeonScore = info.requiredDungeonScore,
		requiredItemLevel = info.requiredItemLevel,
		requiredPvpRating = info.requiredPvpRating,
		voiceMode = info.voiceMode,
	}
	if overrides then
		for k, v in pairs(overrides) do
			data[k] = v
		end
	end
	return data
end


if EasyMenu then
LookingForGroup.EasyMenu = EasyMenu
else
local function EasyMenu_Initialize(frame, level, menuList)
	for index = 1, #menuList do
		local value = menuList[index]
		if value.text then value.index = index; UIDropDownMenu_AddButton(value, level) end
	end
end
	
function LookingForGroup.EasyMenu(menuList, menuFrame, anchor, x, y, displayMode, autoHideDelay)
	if displayMode=='MENU' then menuFrame.displayMode = displayMode end
	UIDropDownMenu_Initialize(menuFrame, EasyMenu_Initialize, displayMode, nil, menuList)
	ToggleDropDownMenu(1, nil, menuFrame, anchor, x, y, menuList, nil, autoHideDelay)
end
end

LookingForGroup.DropDown = CreateFrame("Frame", nil, UIParent, "UIDropDownMenuTemplate")
