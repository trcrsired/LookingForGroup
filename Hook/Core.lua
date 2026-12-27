local LookingForGroup = LibStub("AceAddon-3.0"):GetAddon("LookingForGroup")
local Hook = LookingForGroup:NewModule("Hook","AceHook-3.0")

local getActivityIDsInTable = LookingForGroup.getActivityIDsInTable

-- Blizzard's 12.x ObjectiveTracker only adds the green quest eye button when
-- QuestUtil.CanCreateQuestGroup(questID) returns true (which is driven by
-- C_LFGList.CanCreateQuestGroup). LookingForGroup supports more quests, so add
-- Blizzard's own QuestObjectiveFindGroupButton after the tracker lays out a
-- block when that API says no. We must not replace QuestUtil.CanCreateQuestGroup
-- itself: writing to the shared QuestUtil table taints the world-map refresh
-- path and blocks protected map pin updates.
local objective_tracker_hooked = setmetatable({}, { __mode = "k" })
local objective_tracker_installer
local objective_tracker_scan_pending = {}

local function lfg_wants_quest_group_button(questID)
	if not questID then
		return false
	end
	local profile = LookingForGroup.db and LookingForGroup.db.profile
	if profile and profile.auto_no_info_quest and C_TaskQuest
		and not C_TaskQuest.GetQuestInfoByQuestID(questID) then
		return false
	end
	return true
end

local function lfg_add_quest_group_button(module, block, questID)
	if not module or not block or not lfg_wants_quest_group_button(questID) then
		return
	end
	local settings = module.findGroupButtonSettings
	if not settings or type(module.GetRightEdgeFrame) ~= "function" then
		return
	end
	local used = module.usedRightEdgeFrames
	local key = tostring(settings) .. questID
	local existing = used and used[key]
	if existing and block.addedRegions and block.addedRegions[existing] ~= nil then
		return
	end

	-- This runs after Blizzard's UpdateSingle/SetUpQuestBlock has already
	-- populated the block, so block:AddRightEdgeFrame's AdjustRightEdgeOffset
	-- assertion (which requires no lastRegion yet) cannot be used. Acquire /
	-- anchor the pooled frame through the same fields manually instead.
	local frame = module:GetRightEdgeFrame(settings, questID)
	frame:ClearAllPoints()
	local spacing = module.rightEdgeFrameSpacing or 0
	if block.rightEdgeFrame then
		frame:SetPoint("RIGHT", block.rightEdgeFrame, "LEFT", -spacing, 0)
	else
		frame:SetPoint("TOPRIGHT", block, settings.offsetX, settings.offsetY)
		block.rightEdgeOffset = block.rightEdgeOffset + settings.offsetX
	end
	if frame.SetUp then
		frame:SetUp(questID)
	end
	block.rightEdgeFrame = frame
	block.rightEdgeOffset = block.rightEdgeOffset - frame:GetWidth() - spacing
	if block.OnAddedRegion then
		block:OnAddedRegion(frame, true)
	end
	-- Shift already-created header/objective text left for the new button.
	if block.HeaderText then
		block.HeaderText:SetPoint("RIGHT", block.rightEdgeOffset, 0)
	end
	if block.ForEachUsedLine then
		block:ForEachUsedLine(function(line)
			line:SetPoint("RIGHT", block.rightEdgeOffset, 0)
		end)
	end
end

local function lfg_refresh_quest_eyes()
	for _, module in ipairs({
		QuestObjectiveTracker,
		CampaignQuestObjectiveTracker,
		BonusObjectiveTracker,
		WorldQuestObjectiveTracker,
	}) do
		if module and type(module.EnumerateActiveBlocks) == "function" then
			module:EnumerateActiveBlocks(function(block)
				if block and block.id then
					lfg_add_quest_group_button(module, block, block.id)
				end
			end)
		end
	end
end

local function lfg_schedule_quest_eye_scan(delay)
	delay = delay or 0
	if objective_tracker_scan_pending[delay] then
		return
	end
	objective_tracker_scan_pending[delay] = true
	C_Timer.After(delay, function()
		objective_tracker_scan_pending[delay] = nil
		lfg_refresh_quest_eyes()
	end)
end

local function lfg_hook_tracker_target(target, method, block_getter)
	if not target or type(target[method]) ~= "function" then
		return
	end
	local hooked = objective_tracker_hooked[target]
	if not hooked then
		hooked = {}
		objective_tracker_hooked[target] = hooked
	end
	if hooked[method] then
		return
	end
	hooked[method] = true
	hooksecurefunc(target, method, function(module, arg)
		local block, questID = block_getter(module, arg)
		if block and questID then
			lfg_add_quest_group_button(module, block, questID)
		end
		lfg_schedule_quest_eye_scan(0)
	end)
end

local function quest_block_getter(module, quest)
	local questID = quest and quest.GetID and quest:GetID()
	if not questID then
		return
	end
	return module:GetExistingBlock(questID), questID
end

local function bonus_block_getter(module, block)
	return block, block and block.id
end

local function install_objective_tracker_hooks()
	for _, mixin in ipairs({ QuestObjectiveTrackerMixin, CampaignQuestObjectiveTrackerMixin }) do
		lfg_hook_tracker_target(mixin, "UpdateSingle", quest_block_getter)
	end
	for _, mixin in ipairs({ BonusObjectiveTrackerMixin, WorldQuestObjectiveTrackerMixin }) do
		lfg_hook_tracker_target(mixin, "SetUpQuestBlock", bonus_block_getter)
	end

	-- XML frames copy mixin methods onto the frame when Blizzard's addon
	-- loads, which usually happens before user addons. Hook the live frame
	-- instances too so the post-hooks actually intercept layout.
	for _, frame in ipairs({
		QuestObjectiveTracker,
		CampaignQuestObjectiveTracker,
	}) do
		lfg_hook_tracker_target(frame, "UpdateSingle", quest_block_getter)
	end
	for _, frame in ipairs({
		BonusObjectiveTracker,
		WorldQuestObjectiveTracker,
	}) do
		lfg_hook_tracker_target(frame, "SetUpQuestBlock", bonus_block_getter)
	end
end

local function start_objective_tracker_installer()
	if objective_tracker_installer then
		return
	end
	local f = CreateFrame("Frame")
	objective_tracker_installer = f
	for _, event in ipairs({
		"ADDON_LOADED",
		"PLAYER_LOGIN",
		"PLAYER_ENTERING_WORLD",
		"QUEST_LOG_UPDATE",
		"QUEST_WATCH_LIST_CHANGED",
		"QUEST_ACCEPTED",
		"QUEST_REMOVED",
		"QUEST_TURNED_IN",
		"SUPER_TRACKING_CHANGED",
	}) do
		f:RegisterEvent(event)
	end
	f:SetScript("OnEvent", function(self, event, arg1)
		if event == "ADDON_LOADED" and arg1 ~= "Blizzard_ObjectiveTracker" then
			return
		end
		if event == "ADDON_LOADED" or event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
			install_objective_tracker_hooks()
		end
		-- ObjectiveTracker and VoiceOver both update on these events; run after
		-- their frame layout / button cleanup completes.
		lfg_schedule_quest_eye_scan(0)
		lfg_schedule_quest_eye_scan(0.75)
	end)
	install_objective_tracker_hooks()
	lfg_schedule_quest_eye_scan(0)
end

function Hook:OnInitialize()
	if WOW_PROJECT_ID == 1 or LE_EXPANSION_LEVEL_CURRENT >= 6 then
	if QuestObjectiveSetupBlockButton_FindGroup then
		self:SecureHook("QuestObjectiveSetupBlockButton_FindGroup")
	end
	if QuestObjectiveReleaseBlockButton_FindGroup then
		self:SecureHook("QuestObjectiveReleaseBlockButton_FindGroup")
	end
	-- Do NOT replace QuestUtil.CanCreateQuestGroup. QuestUtil is a shared
	-- Blizzard table used while opening the world map/quest log; writing to
	-- it taints the map canvas refresh path and blocks protected pin methods
	-- such as SetPassThroughButtons. Let Blizzard add its built-in eye button
	-- and rely on the LFGListUtil_FindQuestGroup hook below to route clicks to
	-- LookingForGroup_Q.

	if LFGListUtil_FindQuestGroup then
		self:RawHook("LFGListUtil_FindQuestGroup",true)
	end
	start_objective_tracker_installer()
	local disable_pve_frame = LookingForGroup.disable_pve_frame
	if disable_pve_frame == nop then
		if QueueStatusDropDown_AddLFGListButtons then
			self:RawHook("QueueStatusDropDown_AddLFGListButtons",true)
		end
		self:RawHook("QueueStatusEntry_SetUpLFGListApplication",true)
		self:RawHook("QueueStatusEntry_SetUpLFGListActiveEntry",true)
		self:RawHook("LFGListUtil_OpenBestWindow",true)
		self:RawHook("PVEFrame_ShowFrame",function()
			LookingForGroup:SendMessage("LFG_ICON_LEFT_CLICK")
		end,true)			-- lol. RawHook is correct while SecureHook is wrong here!
	else
		local EntryCreation = LFGListFrame.EntryCreation
		local original_description_ontextchanged = EntryCreation.Description.EditBox:GetScript("OnTextChanged")
		-- 12.1 replaced the free-text voice chat editbox with a voice-mode
		-- checkbox, so VoiceChat.EditBox may no longer exist.
		local voicechat_editbox = EntryCreation.VoiceChat and EntryCreation.VoiceChat.EditBox
		local original_voicechat_oneditfocuslost = voicechat_editbox and voicechat_editbox:GetScript("OnEditFocusLost")
		LFGListFrame.EntryCreation:HookScript("OnShow",function(EntryCreation)
			local name,description,voicechat = EntryCreation.Name,EntryCreation.Description,EntryCreation.VoiceChat
			name:SetScript("OnTextChanged",InputBoxInstructions_OnTextChanged)
			name:SetScript("OnEnterPressed",EditBox_ClearFocus)
			name:ClearAllPoints()
			name:SetPoint("TOPLEFT", EntryCreation.NameLabel,"BOTTOMLEFT",5,-5)
			name:SetParent(EntryCreation)
			description.EditBox:SetScript("OnTextChanged",original_description_ontextchanged)
			description:ClearAllPoints()
			description:SetPoint("TOPLEFT",EntryCreation.DescriptionLabel, "BOTTOMLEFT",5,-10)
			description:SetParent(EntryCreation)
			if voicechat_editbox then
				local voicechat_checkbutton = voicechat.CheckButton
				voicechat_editbox:SetScript("OnEditFocusLost",original_voicechat_oneditfocuslost)
				voicechat_editbox:ClearAllPoints()
				voicechat_editbox:SetPoint("RIGHT",voicechat,0,-3)
				voicechat_editbox:SetParent(voicechat)
				voicechat_checkbutton:ClearAllPoints()
				voicechat_checkbutton:SetPoint("LEFT",voicechat,0,0)
				voicechat_checkbutton:Show()
			end
			name:Show()
			description:Show()
			voicechat:Show()
		end)
		local SearchBox = LFGListFrame.SearchPanel.SearchBox
		local original_searchbox_oneditfocusgained = SearchBox:GetScript("OnEditFocusGained")
		local original_searchbox_oneditfocuslost = SearchBox:GetScript("OnEditFocusLost")
		local original_clearbutton_onclick = SearchBox.clearButton:GetScript("OnClick")
		LFGListFrame.SearchPanel:HookScript("OnShow",function(SearchPanel)
			local SearchBox = SearchPanel.SearchBox
			SearchBox:ClearAllPoints()
			LFGListSearchPanel_UpdateAutoComplete(SearchPanel);
			SearchBox:SetParent(SearchPanel)
			SearchBox:SetScript("OnEnterPressed",LFGListSearchPanelSearchBox_OnEnterPressed)
			SearchBox:SetScript("OnArrowPressed",LFGListSearchPanelSearchBox_OnArrowPressed)
			SearchBox:SetScript("OnTabPressed",LFGListSearchPanelSearchBox_OnTabPressed)
			SearchBox:SetScript("OnTextChanged",LFGListSearchPanelSearchBox_OnTextChanged)
			SearchBox:SetScript("OnEditFocusGained",original_searchbox_oneditfocusgained)
			SearchBox:SetScript("OnEditFocusLost",original_searchbox_oneditfocuslost)
			SearchBox:SetPoint("TOPLEFT",SearchPanel.CategoryName,"BOTTOMLEFT",4,-7)
			SearchBox.clearButton:SetScript("OnClick",original_clearbutton_onclick)
			SearchBox:Show()
		end)
	end
	end
	self.OnInitialize=nil
	self.quest_objective_pool = CreateFramePool("BUTTON", nil, "QuestObjectiveFindGroupButtonTemplate", function(framePool, frame)
		frame.questID = nil
		frame:Hide()
		frame:ClearAllPoints()
		frame:SetParent(nil)
	end);
end

function Hook:LFGListUtil_OpenBestWindow()
	LookingForGroup:SendMessage("LFG_ICON_LEFT_CLICK","LookingForGroup","requests")
end

function Hook:QueueStatusDropDown_AddLFGListButtons()
	local info = {text = UnitIsGroupLeader("player") and EDIT or VIEW,func = function()
		LookingForGroup:SendMessage("LFG_UPDATE_EDITING")
	end,notCheckable = 1}
	UIDropDownMenu_AddButton(info)
	info.text = LFG_LIST_VIEW_GROUP
	info.func = function()
		LookingForGroup:SendMessage("LFG_ICON_LEFT_CLICK","LookingForGroup","requests")
	end
	UIDropDownMenu_AddButton(info)
	if UnitIsGroupLeader("player") then
		info.text = UNLIST_MY_GROUP
		info.func = C_LFGList.RemoveListing
		UIDropDownMenu_AddButton(info)
	end
end

function Hook:QueueStatusEntry_SetUpLFGListApplication(entry,resultID)
	local searchResultInfo = C_LFGList.GetSearchResultInfo(resultID)
	local concat_tb = {}
	local member_counts = C_LFGList.GetSearchResultMemberCounts(resultID)

	local activityIDs = getActivityIDsInTable(searchResultInfo)
	for i=1,#activityIDs do
		if i~=1 then
			concat_tb[#concat_tb+1] = "\n"
		end
		concat_tb[#concat_tb+1] = C_LFGList.GetActivityInfoTable(activityIDs[i]).fullName
	end
	concat_tb[#concat_tb+1] = "\n|cff00ffff"
	concat_tb[#concat_tb+1] = searchResultInfo.numMembers
	concat_tb[#concat_tb+1] = "("
	concat_tb[#concat_tb+1] = member_counts.TANK
	concat_tb[#concat_tb+1] = "/"
	concat_tb[#concat_tb+1] = member_counts.HEALER
	concat_tb[#concat_tb+1] = "/"
	concat_tb[#concat_tb+1] = member_counts.DAMAGER + member_counts.NOROLE
	concat_tb[#concat_tb+1] = ")|r"
	local partyGUID = searchResultInfo.partyGUID
	if partyGUID then
		concat_tb[#concat_tb+1] = "\n|cff8080cc"
		concat_tb[#concat_tb+1] = partyGUID
		concat_tb[#concat_tb+1] ="|r"
	end
	QueueStatusEntry_SetMinimalDisplay(entry,searchResultInfo.name,QUEUED_STATUS_SIGNED_UP or QUEUE_STATUS_SIGNED_UP,table.concat(concat_tb))
end

function Hook:QueueStatusEntry_SetUpLFGListActiveEntry(entry)
	local activeEntryInfo = C_LFGList.GetActiveEntryInfo();

	local concat_tb = {}

	local activityIDs = getActivityIDsInTable(activeEntryInfo)
	for i=1,#activityIDs do
		local activityName = C_LFGList.GetActivityInfoTable(activityIDs[i]).fullName
		if activityName then
			concat_tb[#concat_tb+1] = "|cff8080cc"
			concat_tb[#concat_tb+1] = activityName
			concat_tb[#concat_tb+1] ="|r\n"	
		end
	end
	local partyGUID = activeEntryInfo.partyGUID
	if partyGUID then
		concat_tb[#concat_tb+1] = "|cff8080cc"
		concat_tb[#concat_tb+1] = partyGUID
		concat_tb[#concat_tb+1] ="|r\n"
	end
	local numApplicants,numActiveApplicants = C_LFGList.GetNumApplicants()
	concat_tb[#concat_tb+1] = LFG_LIST_PENDING_APPLICANTS:format(numActiveApplicants)
	local member_count_tb = GetGroupMemberCounts()
	local tank = member_count_tb.TANK
	local healer = member_count_tb.HEALER
	local damager = member_count_tb.DAMAGER+member_count_tb.NOROLE
	local total = tank+healer+damager
	concat_tb[#concat_tb+1]="\n|cffffffff"
	concat_tb[#concat_tb+1]=total
	concat_tb[#concat_tb+1]="("
	concat_tb[#concat_tb+1]=tank
	concat_tb[#concat_tb+1]="/"
	concat_tb[#concat_tb+1]=healer
	concat_tb[#concat_tb+1]="/"
	concat_tb[#concat_tb+1]=damager
	concat_tb[#concat_tb+1]=")|r"
	local questID, voiceChat, iLevel, comment, privateGroup,autoAccept = activeEntryInfo.questID,activeEntryInfo.voiceChat,activeEntryInfo.requiredItemLevel,activeEntryInfo.comment,activeEntryInfo.privateGroup,activeEntryInfo.autoAccept
	if questID then
		concat_tb[#concat_tb+1]="\n"
		concat_tb[#concat_tb+1]=questID
	end
	if voiceChat:len() ~= 0 then
		concat_tb[#concat_tb+1]="\n"
		concat_tb[#concat_tb+1]=LFG_LIST_VOICE_CHAT
		concat_tb[#concat_tb+1]=" |cff00ff00"
		concat_tb[#concat_tb+1]=voiceChat
		concat_tb[#concat_tb+1]="|r"
	end
	if iLevel ~= 0 then
		concat_tb[#concat_tb+1]="\n"
		concat_tb[#concat_tb+1]=ITEM_LEVEL_ABBR
		concat_tb[#concat_tb+1]=" |cffff00ff"
		concat_tb[#concat_tb+1]=iLevel
		concat_tb[#concat_tb+1]="|r"
	end
	local requiredPvpRating = activeEntryInfo.requiredPvpRating
	if requiredPvpRating then
		concat_tb[#concat_tb+1]="\n"
		concat_tb[#concat_tb+1]=GUILD_PVP_STATUS
		concat_tb[#concat_tb+1]=" |cffff00ff"
		concat_tb[#concat_tb+1]=requiredPvpRating
		concat_tb[#concat_tb+1]="|r"
	end
	local requiredDungeonScore = activeEntryInfo.requiredDungeonScore
	if requiredDungeonScore then
		concat_tb[#concat_tb+1]="\n"
		concat_tb[#concat_tb+1]=DUNGEON_SCORE
		concat_tb[#concat_tb+1]=" |cffff00ff"
		concat_tb[#concat_tb+1]=requiredDungeonScore
		concat_tb[#concat_tb+1]="|r"
	end
	local requiredHonorLevel = activeEntryInfo.requiredHonorLevel
	if requiredHonorLevel ~= 0 then
		concat_tb[#concat_tb+1]="\n"
		concat_tb[#concat_tb+1]=LFG_LIST_HONOR_LEVEL_INSTR_SHORT
		concat_tb[#concat_tb+1]=" |cffff00ff"
		concat_tb[#concat_tb+1]=requiredHonorLevel
		concat_tb[#concat_tb+1]="|r"
	end
	if comment:len() ~= 0  then
		concat_tb[#concat_tb+1]="\n\n|cff8080cc"
		concat_tb[#concat_tb+1]=comment
		concat_tb[#concat_tb+1]="|r"
	end
	local isCrossFactionListing = activeEntryInfo.isCrossFactionListing
	if privateGroup or autoAccept or isCrossFactionListing then
		concat_tb[#concat_tb+1]="\n"
		if privateGroup then
			concat_tb[#concat_tb+1]="\n"
			concat_tb[#concat_tb+1]=LFG_LIST_PRIVATE
		end
		if autoAccept then
			concat_tb[#concat_tb+1]="\n"
			concat_tb[#concat_tb+1]=LFG_LIST_AUTO_ACCEPT
		end
		if isCrossFactionListing then
			concat_tb[#concat_tb+1]="\n|cff8080cc"
			concat_tb[#concat_tb+1]=COMMUNITIES_EDIT_DIALOG_CROSS_FACTION
			concat_tb[#concat_tb+1]="|r"
		end
	end
	QueueStatusEntry_SetMinimalDisplay(entry,activeEntryInfo.name,QUEUED_STATUS_LISTED or QUEUE_STATUS_LISTED,table.concat(concat_tb))
end

function Hook.quest_group_onclick(button,key,unknown)
	if not IsInInstance() and not LookingForGroup:loadevent("LookingForGroup_Q","LFG_SECURE_QUEST_ACCEPTED",button.questID,key=="RightButton") then
		LookingForGroup:Print("LookingForGroup_Q failed to load")
	end
end

function Hook:QuestObjectiveSetupBlockButton_FindGroup(block, questID)
	if block.groupFinderButton then
		block.groupFinderButton:Hide()
	end
	if LookingForGroup.db.profile.auto_no_info_quest and not C_TaskQuest.GetQuestInfoByQuestID(questID) then
		return
	end
	local lfg_button = block.lfg_button
	if lfg_button then
		if lfg_button.questID == questID then 
			return
		else
			self.quest_objective_pool:Release(lfg_button)
		end
	end
	local button = self.quest_objective_pool:Acquire();
	button:SetParent(block)
	button.questID = questID
	button:RegisterForClicks("AnyUp")
	button:SetScript("OnClick",self.quest_group_onclick)
	button:ClearAllPoints()
	LookingForGroup:SendMessage("LFG_QUEST_BUTTON",button,questID,block)
	if button:GetNumPoints() == 0 then
		button:SetPoint("TOPRIGHT", block, "TOPRIGHT",-257,0)
	end
	button:Show()
	block.lfg_button = button
end

function Hook:QuestObjectiveReleaseBlockButton_FindGroup(block)
	local lfg_button = block.lfg_button
	if lfg_button then
		self.quest_objective_pool:Release(lfg_button)
		block.lfg_button = nil
	end
end

function Hook:LFGListUtil_FindQuestGroup(questID, isFromGreenEyeButton)
	-- Match the old left-click behavior of the quest eye button: search first,
	-- then create a group if needed.
	if not LookingForGroup:loadevent("LookingForGroup_Q","LFG_SECURE_QUEST_ACCEPTED",questID,false) then
		LookingForGroup:Print("LookingForGroup_Q failed to load")
	end
end