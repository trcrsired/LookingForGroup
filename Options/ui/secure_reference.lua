local EntryCreation = LFGListFrame.EntryCreation
local name,description = EntryCreation.Name,EntryCreation.Description
-- 12.1 replaced the free-text voice chat editbox with a voice-mode checkbox,
-- so VoiceChat.EditBox may be nil on newer clients.
local voicechat = EntryCreation.VoiceChat and EntryCreation.VoiceChat.EditBox
local voicechat_checkbutton = EntryCreation.VoiceChat and EntryCreation.VoiceChat.CheckButton
local searchpanel = LFGListFrame.SearchPanel
local searchbox = searchpanel.SearchBox
local LookingForGroup_Options = LibStub("AceAddon-3.0"):GetAddon("LookingForGroup_Options")
LookingForGroup_Options.has_voicechat_editbox = voicechat ~= nil

local methods = {
	["OnAcquire"] = function(self)
		-- height is controlled by SetLabel
		self:SetWidth(200)
		self:SetDisabled(false)
		self:SetLabel()
		local editbox = self.editbox
		if editbox == searchbox then
			editbox:SetScript("OnEnterPressed",function(self)
				local AutoCompleteFrame = searchpanel.AutoCompleteFrame
				if ( AutoCompleteFrame:IsShown() and AutoCompleteFrame.selected ) then
					self:SetText( (C_LFGList.GetActivityInfoTable(AutoCompleteFrame.selected).fullName) );
				end
				LookingForGroup_Options.find_search()
				self:ClearFocus();
			end)
			editbox:SetScript("OnArrowPressed",function(self)
				if ( key == "UP" ) then
					LFGListSearchPanel_AutoCompleteAdvance(searchpanel, -1);
				elseif ( key == "DOWN" ) then
					LFGListSearchPanel_AutoCompleteAdvance(searchpanel, 1);
				end
			end)
			editbox:SetScript("OnTabPressed",function(self)
				if ( IsShiftKeyDown() ) then
					LFGListSearchPanel_AutoCompleteAdvance(searchpanel, -1);
				else
					LFGListSearchPanel_AutoCompleteAdvance(searchpanel, 1);
				end
			end)
			editbox:SetScript("OnTextChanged",function(self)
				SearchBoxTemplate_OnTextChanged(self);
				LFGListSearchPanel_UpdateAutoComplete(searchpanel);
			end)
			editbox:SetScript("OnEditFocusGained",function(self)
				LFGListSearchPanel_UpdateAutoComplete(searchpanel)
				SearchBoxTemplate_OnEditFocusGained(self);
			end)
			editbox:SetScript("OnEditFocusLost",function(self)
				LFGListSearchPanel_UpdateAutoComplete(searchpanel);
				SearchBoxTemplate_OnEditFocusLost(self);
			end)
			editbox.clearButton:SetScript("OnClick",C_LFGList.ClearSearchTextFields)
			editbox:SetEnabled(true)
		elseif description == editbox then
			editbox.EditBox:SetEnabled(true)
		else
			editbox:SetScript("OnTextChanged",InputBoxInstructions_OnTextChanged)
			editbox:SetScript("OnEnterPressed",EditBox_ClearFocus)
			if editbox == voicechat then
				voicechat_checkbutton:Hide()
			end
			editbox:SetEnabled(true)
		end
		editbox:ClearAllPoints()
		editbox:SetParent(self.frame)
		editbox:SetPoint("BOTTOMLEFT", 6, 0)
		editbox:SetPoint("BOTTOMRIGHT")
		editbox:Show()
	end,

	["SetDisabled"] = function(self, disabled)
		self.disabled = disabled
	end,

	["SetLabel"] = function(self, text)
		if text and text ~= "" then
			self.label:SetText(text)
			self.label:Show()
			self.editbox:SetPoint("TOPLEFT",self.frame,"TOPLEFT",7,-18)
			self:SetHeight(44)
			self.alignoffset = 30
		else
			self.label:SetText("")
			self.label:Hide()
			self.editbox:SetPoint("TOPLEFT",self.frame,"TOPLEFT",7,0)
			self:SetHeight(26)
			self.alignoffset = 12
		end
		if self.numlines then
			self:SetHeight(self.numlines * 14)
			self.label:SetPoint("TOPLEFT", 0, 4)
		end
	end,

	["SetNumLines"] = function(self, value)
		if not value or value < 4 then
			value = 4
		end
		self.numlines = value
	end,

	["SetText"] = nop,

	["GetText"] = nop,
}

local function factory(Type,editbox)
	local AceGUI = LibStub("AceGUI-3.0")
	AceGUI:RegisterWidgetType(Type, function()
		local frame = CreateFrame("Frame", nil, UIParent)
		frame:Hide()
		local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		label:SetPoint("TOPLEFT", 0, -2)
		label:SetPoint("TOPRIGHT", 0, -2)
		label:SetJustifyH("LEFT")
		label:SetHeight(18)
		local widget = {
			alignoffset = 30,
			editbox     = editbox,
			label       = label,
			frame       = frame,
			type        = Type
		}
		for method, func in pairs(methods) do
			widget[method] = func
		end

		return AceGUI:RegisterAsWidget(widget)
	end, 1)
end

if voicechat then
	voicechat:SetScript("OnEditFocusLost",nil)
end

description.EditBox:SetScript("OnTextChanged",function(self)
	if self.cursorOffset == nil then
		self.cursorOffset = 0
	end
	InputScrollFrame_OnTextChanged(self)
end)

factory("LFG_SECURE_NAME_EDITBOX_REFERENCE",name)
factory("LFG_SECURE_DESCRIPTION_EDITBOX_REFERENCE",description)
if voicechat then
	factory("LFG_SECURE_VOICE_CHAT_EDITBOX_REFERENCE",voicechat)
end
factory("LFG_SECURE_SEARCH_BOX_REFERENCE",searchbox)

-- AceConfigDialog runs execute callbacks inside xpcall (safecall). In 12.x
-- that drops the hardware-event context, so protected LFG calls made from an
-- execute option are blocked. This button widget calls the option's
-- directClick field straight from the button's OnClick script instead.
do
	local AceGUI = LibStub("AceGUI-3.0")
	local Type, Version = "LFGDirectButton", 1
	if (AceGUI:GetWidgetVersion(Type) or 0) < Version then
		local function Button_OnClick(frame, ...)
			AceGUI:ClearFocus()
			PlaySound(852)
			local obj = frame.obj
			local user = obj:GetUserDataTable()
			local option = user and user.option
			local directClick = option and option.directClick
			if directClick then
				directClick(option, ...)
			else
				obj:Fire("OnClick", ...)
			end
		end

		local function Control_OnEnter(frame)
			frame.obj:Fire("OnEnter")
		end

		local function Control_OnLeave(frame)
			frame.obj:Fire("OnLeave")
		end

		local methods = {
			["OnAcquire"] = function(self)
				self:SetHeight(24)
				self:SetWidth(200)
				self:SetDisabled(false)
				self:SetAutoWidth(false)
				self:SetText()
			end,

			["SetText"] = function(self, text)
				self.text:SetText(text)
				if self.autoWidth then
					self:SetWidth(self.text:GetStringWidth() + 30)
				end
			end,

			["SetAutoWidth"] = function(self, autoWidth)
				self.autoWidth = autoWidth
				if self.autoWidth then
					self:SetWidth(self.text:GetStringWidth() + 30)
				end
			end,

			["SetDisabled"] = function(self, disabled)
				self.disabled = disabled
				if disabled then
					self.frame:Disable()
				else
					self.frame:Enable()
				end
			end,
		}

		local function Constructor()
			local frame = CreateFrame("Button", nil, UIParent, "UIPanelButtonTemplate")
			frame:Hide()
			frame:EnableMouse(true)
			frame:SetScript("OnClick", Button_OnClick)
			frame:SetScript("OnEnter", Control_OnEnter)
			frame:SetScript("OnLeave", Control_OnLeave)
			local text = frame:GetFontString()
			text:ClearAllPoints()
			text:SetPoint("TOPLEFT", 15, -1)
			text:SetPoint("BOTTOMRIGHT", -15, 1)
			text:SetJustifyV("MIDDLE")
			local widget = {
				text = text,
				frame = frame,
				type = Type,
			}
			for method, func in pairs(methods) do
				widget[method] = func
			end
			return AceGUI:RegisterAsWidget(widget)
		end

		AceGUI:RegisterWidgetType(Type, Constructor, Version)
	end
end
