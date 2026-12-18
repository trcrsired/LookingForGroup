local LookingForGroup = LibStub("AceAddon-3.0"):GetAddon("LookingForGroup")
local LookingForGroup_Options = LibStub("AceAddon-3.0"):GetAddon("LookingForGroup_Options")

function LookingForGroup_Options.listing(activity,playstyle,s,filters,back_list,LFGList,...)
	local quest_id = s.quest_id
	local expected = s.expected or LookingForGroup_Options.expected
	local LFGList = LookingForGroup.lfglist_apis(LFGList)
	if quest_id then
		if not activity then
			activity = LFGList.GetActivityIDForQuestID(quest_id) or 16
		end
	else
		if not activity then
			local L = LibStub("AceLocale-3.0"):GetLocale("LookingForGroup")
			expected(format(L.must_select_xxx,LFG_LIST_ACTIVITY,START_A_GROUP))
			LibStub("AceConfigDialog-3.0"):SelectGroup("LookingForGroup","find")
			return
		end
	end
	local listing
	local entryinfo
	if LFGList.HasActiveEntryInfo() then
		entryinfo = LFGList.GetActiveEntryInfo()
		local actv = LookingForGroup.getActivityIDFromInfo(entryinfo)
		activity = actv
		listing = LFGList.UpdateListing
		if quest_id == nil and LFGListFrame.EntryCreation.Name:GetText()=="" then
			expected(LFG_LIST_MUST_HAVE_NAME)
			return
		end
		LookingForGroup_Options:SendMessage("LFG_LIST_OR_UPDATE",activity,entryinfo)
	else
		listing = LFGList.CreateListing
		if quest_id == nil and LFGListFrame.EntryCreation.Name:GetText()=="" then
			expected(LFG_LIST_MUST_HAVE_NAME)
			return
		end
	end
	local listingresult = false
	if LookingForGroup.db.profile.api_wod_createlisting and select(4, GetBuildInfo()) < 80000 then
		listingresult = listing(activity,s.minimum_item_level or 0,s.minimum_honor_level or 0,s.auto_accept or false,s.private or false,quest_id,
	s.minimum_dungeon_score or 0,s.minimum_pvp_score or 0,playstyle,not s.notcrossfactiongroup)
	else
		local activitytb
		if type(activity) == "table" then
			activitytb = activity
		else
			activitytb = {activity}
		end
		local listingdata =
		{
			activityIDs = activitytb,
			questID = quest_id,
			isAutoAccept = s.auto_accept,
			isCrossFactionListing = not s.notcrossfactiongroup or nil,
			isPrivateGroup = s.private,
			playstyle = playstyle or (Enum and Enum.LFGEntryPlaystyle and Enum.LFGEntryPlaystyle.None) or 0,
			requiredDungeonScore = s.minimum_dungeon_score,
			requiredItemLevel = s.minimum_item_level,
			requiredPvpRating = s.minimum_pvp_score,
		}
		if listing == LFGList.UpdateListing then
			listingdata = LookingForGroup.getCreateListingData(entryinfo, listingdata)
		else
			listingdata.generalPlaystyle = LookingForGroup.GetGeneralPlaystyle(playstyle)
		end
		if not listingdata.generalPlaystyle then
			listingdata.generalPlaystyle = LookingForGroup.GetGeneralPlaystyle(listingdata.playstyle)
		end
		listingresult = listing(listingdata)
	end
	if listingresult then
		if not active then
			coroutine.wrap(LookingForGroup_Options.req_main)(s.auto_accept,filters,back_list,provider,...)
		end
		return true
	else
		expected(FAILED)
	end
end
