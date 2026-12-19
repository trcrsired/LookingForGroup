local AceAddon = LibStub("AceAddon-3.0")
local LookingForGroup = AceAddon:GetAddon("LookingForGroup")
local tooltip = LookingForGroup.tooltip

local LDB = LibStub("LibDataBroker-1.1"):NewDataObject(LFG_TITLE:gsub(" ",""),{
	type = "data source",
	icon = WOW_PROJECT_MAINLINE == WOW_PROJECT_ID and 134149 or 341547,
})

function LDB:OnClick(button)
	if button == "RightButton" then
		if IsControlKeyDown() or IsShiftKeyDown()  then
			LookingForGroup:SendMessage("LFG_ICON_RIGHT_CLICK", 0)
		else
			LookingForGroup.SendCRScanWho()
			LookingForGroup:SendMessage("LFG_ICON_RIGHT_CLICK")
		end
	elseif button == "LeftButton" then
		LookingForGroup:SendMessage("LFG_ICON_LEFT_CLICK")
	else
		LookingForGroup:SendMessage("LFG_ICON_MIDDLE_CLICK")
	end
end

function LDB:OnEnter()
	tooltip:SetOwner(self)
	tooltip:ClearLines()
	tooltip:AddLine("LookingForGroup")
	local LookingForGroup_Options = AceAddon:GetAddon("LookingForGroup_Options",true)
	if LookingForGroup_Options and LookingForGroup_Options.Background_Timer then
		tooltip:AddLine("|cff8080cc"..SEARCHING.."|r")
		local bg_rs = LookingForGroup_Options.Background_Result
		if bg_rs then
			tooltip:AddLine(table.concat{"|cffff00ff",KBASE_SEARCH_RESULTS,"(",bg_rs,")|r"})
		end
	end
	local auto_is_running = LookingForGroup.auto_is_running
	if auto_is_running then
		tooltip:AddDoubleLine("AUTO",auto_is_running)
	end
	tooltip:Show()
end

function LDB:OnLeave()
	tooltip:Hide()
end

LookingForGroup.LDB = LDB
