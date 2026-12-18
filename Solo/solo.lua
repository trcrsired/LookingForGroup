local LookingForGroup = LibStub("AceAddon-3.0"):GetAddon("LookingForGroup")
local LookingForGroup_Options = LibStub("AceAddon-3.0"):GetAddon("LookingForGroup_Options")
local L = LibStub("AceLocale-3.0"):GetLocale("LookingForGroup")
local ABANDON_TUTORIAL_AREA = rawget(L, "Abandon Tutorial Area") or "Abandon Tutorial Area"

local function solo_list_group(instance_leave)
	-- SetEntryTitle and CreateListing are both hardware-event gated. A single
	-- click only authorizes one protected call, so set the title on this click
	-- and let the popup's confirm click run CreateListing as a fresh activation.
	local name = LFGListFrame and LFGListFrame.EntryCreation and LFGListFrame.EntryCreation.Name
	if name and name:GetText() == "" then
		C_LFGList.SetEntryTitle(16,0)
		LookingForGroup.show_popup(SOLO, {nop, LIST_GROUP, function()
			solo_list_group(instance_leave)
		end})
		return true
	end
	local result = C_LFGList.CreateListing(
	{
		activityIDs = {457},
		requiredItemLevel = GetAverageItemLevel() - 10,
		isPrivateGroup = true,
		playstyle = (Enum.LFGEntryPlaystyle and Enum.LFGEntryPlaystyle.None) or 0,
		generalPlaystyle = (Enum.LFGEntryGeneralPlaystyle and Enum.LFGEntryGeneralPlaystyle.FunRelaxed) or 2,
	})
	if result == false then
		if LFGListFrame.EntryCreation.Name:GetText() == "" then
			LookingForGroup_Options.expected(LFG_LIST_MUST_HAVE_NAME)
			LibStub("AceConfigDialog-3.0"):SelectGroup("LookingForGroup","find","s","s")
		else
			LookingForGroup_Options.expected(FAILED)
		end
		return false
	end
	coroutine.wrap(LookingForGroup_Options.req_main)(1)
	if instance_leave then
		C_Timer.After(1,function()
			C_PartyInfo.LeaveParty()
		end)
	else
		if LookingForGroup_Options.db.profile.solo_convert_to_raid then
			C_Timer.After(1,C_PartyInfo.ConvertToRaid)
		end
	end
	return true
end

function LookingForGroup_Options.solo_list_group(instance_leave)
	return solo_list_group(instance_leave)
end

local function solo_prompt(instance_leave)
	solo_list_group(instance_leave)
end

LookingForGroup_Options:push("solo",
{
	name = SOLO,
	type = "group",
	args =
	{
		start_a_group =
		{
			name = START_A_GROUP,
			type = "execute",
			dialogControl = "LFGDirectButton",
			arg = function()
				if not IsInGroup() then
					solo_prompt(false)
				end
			end,
			func = function()
				if not IsInGroup() then
					solo_prompt(false)
				end
			end,
			order = 1
		},
		instance_leave =
		{
			name = INSTANCE_LEAVE,
			type = "execute",
			dialogControl = "LFGDirectButton",
			arg = function()
				if C_LFGList.HasActiveEntryInfo() and LFGListUtil_IsEntryEmpowered() then
					local info = C_LFGList.GetActiveEntryInfo()
					if LookingForGroup.hasActivityID(info,457) and info.privateGroup then
						C_PartyInfo.LeaveParty()
					end
				elseif IsInInstance() and not IsInGroup() then
					solo_prompt(true)
				end
			end,
			func = function()
				if C_LFGList.HasActiveEntryInfo() and LFGListUtil_IsEntryEmpowered() then
					local info = C_LFGList.GetActiveEntryInfo()
					if LookingForGroup.hasActivityID(info,457) and info.privateGroup then
						C_PartyInfo.LeaveParty()
					end
				elseif IsInInstance() and not IsInGroup() then
					solo_prompt(true)
				end
			end,
			order = 2,
		},
		leave_adventure_journal =
		{
			name = ABANDON_TUTORIAL_AREA,
			desc = "C_Tutorial.AbandonTutorialArea()",
			type = "execute",
			func = function()
				C_Tutorial.AbandonTutorialArea()
			end,
			order = 3,
			confirm = true
		},
		cvtr =
		{
			name = CONVERT_TO_RAID,
			type = "toggle",
			get = function()
				return LookingForGroup_Options.db.profile.solo_convert_to_raid
			end,
			set = function(info,val)
				LookingForGroup_Options.db.profile.solo_convert_to_raid = val or nil
			end,
			order = 4,
		},
	}
})
