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
			editbox.EditBox:SetScript("OnTextChanged",function(self)
				if self.cursorOffset == nil then
					self.cursorOffset = 0
				end
				InputScrollFrame_OnTextChanged(self)
			end)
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

-- Do not modify Blizzard's secure creation editboxes until one of our
-- widgets actually borrows them; touching them at addon load can taint the
-- Group Finder creation fields and make C_LFGList.CreateListing fail.
factory("LFG_SECURE_NAME_EDITBOX_REFERENCE",name)
factory("LFG_SECURE_DESCRIPTION_EDITBOX_REFERENCE",description)
if voicechat then
	factory("LFG_SECURE_VOICE_CHAT_EDITBOX_REFERENCE",voicechat)
end
factory("LFG_SECURE_SEARCH_BOX_REFERENCE",searchbox)

-- AceConfigDialog runs execute callbacks inside xpcall (safecall). In 12.x
-- that drops the hardware-event context, so protected LFG calls made from an
-- execute option are blocked. This button widget calls the option's arg
-- function straight from the button's OnClick script instead.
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
			local directClick = option and option.arg
			if type(directClick) == "function" then
				directClick(...)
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

-- Toggle widget variant whose check changes run option.arg(value) directly
-- from the click handler (same reason as LFGDirectButton above).
do
	local AceGUI = LibStub("AceGUI-3.0")
	local Type, Version = "LFGDirectCheckBox", 1
	if (AceGUI:GetWidgetVersion(Type) or 0) < Version then
		local function AlignImage(self)
			local img = self.image:GetTexture()
			self.text:ClearAllPoints()
			if not img then
				self.text:SetPoint("LEFT", self.checkbg, "RIGHT")
				self.text:SetPoint("RIGHT")
			else
				self.text:SetPoint("LEFT", self.image, "RIGHT", 1, 0)
				self.text:SetPoint("RIGHT")
			end
		end

		local function Control_OnEnter(frame)
			frame.obj:Fire("OnEnter")
		end

		local function Control_OnLeave(frame)
			frame.obj:Fire("OnLeave")
		end

		local function CheckBox_OnMouseDown(frame)
			local self = frame.obj
			if not self.disabled then
				if self.image:GetTexture() then
					self.text:SetPoint("LEFT", self.image,"RIGHT", 2, -1)
				else
					self.text:SetPoint("LEFT", self.checkbg, "RIGHT", 1, -1)
				end
			end
			AceGUI:ClearFocus()
		end

		local function CheckBox_OnMouseUp(frame)
			local self = frame.obj
			if not self.disabled then
				local user = self:GetUserDataTable()
				local option = user and user.option
				local direct = option and option.arg
				if type(direct) == "function" then
					local value
					if self.tristate then
						local current = self:GetValue()
						if current then
							value = nil
						elseif current == nil then
							value = false
						else
							value = true
						end
					else
						value = not self:GetValue()
					end
					self:SetValue(value)
					if value then
						PlaySound(856)
					else
						PlaySound(857)
					end
					direct(value)
					AlignImage(self)
				else
					self:ToggleChecked()
					if self.checked then
						PlaySound(856)
					else
						PlaySound(857)
					end
					self:Fire("OnValueChanged", self.checked)
					AlignImage(self)
				end
			end
		end

		local methods = {
			["OnAcquire"] = function(self)
				self:SetType()
				self:SetValue(false)
				self:SetTriState(nil)
				self:SetWidth(200)
				self:SetImage()
				self:SetDisabled(nil)
				self:SetDescription(nil)
			end,

			["OnWidthSet"] = function(self, width)
				if self.desc then
					self.desc:SetWidth(width - 30)
					if self.desc:GetText() and self.desc:GetText() ~= "" then
						self:SetHeight(28 + self.desc:GetStringHeight())
					end
				end
			end,

			["SetDisabled"] = function(self, disabled)
				self.disabled = disabled
				if disabled then
					self.frame:Disable()
					self.text:SetTextColor(0.5, 0.5, 0.5)
					self.check:SetDesaturated(true)
					if self.desc then
						self.desc:SetTextColor(0.5, 0.5, 0.5)
					end
				else
					self.frame:Enable()
					self.text:SetTextColor(1, 1, 1)
					if self.tristate and self.checked == nil then
						self.check:SetDesaturated(true)
					else
						self.check:SetDesaturated(false)
					end
					if self.desc then
						self.desc:SetTextColor(1, 1, 1)
					end
				end
			end,

			["SetValue"] = function(self, value)
				local check = self.check
				self.checked = value
				if value then
					self.check:SetDesaturated(false)
					check:Show()
				else
					if self.tristate and value == nil then
						self.check:SetDesaturated(true)
						check:Show()
					else
						self.check:SetDesaturated(false)
						check:Hide()
					end
				end
				self:SetDisabled(self.disabled)
			end,

			["GetValue"] = function(self)
				return self.checked
			end,

			["SetTriState"] = function(self, enabled)
				self.tristate = enabled
				self:SetValue(self:GetValue())
			end,

			["SetType"] = function(self, type)
				local checkbg = self.checkbg
				local check = self.check
				local highlight = self.highlight
				local size
				if type == "radio" then
					size = 16
					checkbg:SetTexture(130843)
					checkbg:SetTexCoord(0, 0.25, 0, 1)
					check:SetTexture(130843)
					check:SetTexCoord(0.25, 0.5, 0, 1)
					check:SetBlendMode("ADD")
					highlight:SetTexture(130843)
					highlight:SetTexCoord(0.5, 0.75, 0, 1)
				else
					size = 24
					checkbg:SetTexture(130755)
					checkbg:SetTexCoord(0, 1, 0, 1)
					check:SetTexture(130751)
					check:SetTexCoord(0, 1, 0, 1)
					check:SetBlendMode("BLEND")
					highlight:SetTexture(130753)
					highlight:SetTexCoord(0, 1, 0, 1)
				end
				checkbg:SetHeight(size)
				checkbg:SetWidth(size)
			end,

			["ToggleChecked"] = function(self)
				local value = self:GetValue()
				if self.tristate then
					if value then
						self:SetValue(nil)
					elseif value == nil then
						self:SetValue(false)
					else
						self:SetValue(true)
					end
				else
					self:SetValue(not self:GetValue())
				end
			end,

			["SetLabel"] = function(self, label)
				self.text:SetText(label)
			end,

			["SetDescription"] = function(self, desc)
				if desc then
					if not self.desc then
						local f = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
						f:ClearAllPoints()
						f:SetPoint("TOPLEFT", self.checkbg, "TOPRIGHT", 5, -21)
						f:SetWidth(self.frame.width - 30)
						f:SetJustifyH("LEFT")
						f:SetJustifyV("TOP")
						self.desc = f
					end
					self.desc:Show()
					self.desc:SetText(desc)
					self:SetHeight(28 + self.desc:GetStringHeight())
				else
					if self.desc then
						self.desc:SetText("")
						self.desc:Hide()
					end
					self:SetHeight(24)
				end
			end,

			["SetImage"] = function(self, path, ...)
				local image = self.image
				image:SetTexture(path)
				if image:GetTexture() then
					local n = select("#", ...)
					if n == 4 or n == 8 then
						image:SetTexCoord(...)
					else
						image:SetTexCoord(0, 1, 0, 1)
					end
				end
				AlignImage(self)
			end
		}

		local function Constructor()
			local frame = CreateFrame("Button", nil, UIParent)
			frame:Hide()
			frame:EnableMouse(true)
			frame:SetScript("OnEnter", Control_OnEnter)
			frame:SetScript("OnLeave", Control_OnLeave)
			frame:SetScript("OnMouseDown", CheckBox_OnMouseDown)
			frame:SetScript("OnClick", CheckBox_OnMouseUp)

			local checkbg = frame:CreateTexture(nil, "ARTWORK")
			checkbg:SetWidth(24)
			checkbg:SetHeight(24)
			checkbg:SetPoint("TOPLEFT")
			checkbg:SetTexture(130755)

			local check = frame:CreateTexture(nil, "OVERLAY")
			check:SetAllPoints(checkbg)
			check:SetTexture(130751)

			local text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
			text:SetJustifyH("LEFT")
			text:SetHeight(18)
			text:SetPoint("LEFT", checkbg, "RIGHT")
			text:SetPoint("RIGHT")

			local highlight = frame:CreateTexture(nil, "HIGHLIGHT")
			highlight:SetTexture(130753)
			highlight:SetBlendMode("ADD")
			highlight:SetAllPoints(checkbg)

			local image = frame:CreateTexture(nil, "OVERLAY")
			image:SetHeight(16)
			image:SetWidth(16)
			image:SetPoint("LEFT", checkbg, "RIGHT", 1, 0)

			local widget = {
				checkbg   = checkbg,
				check     = check,
				text      = text,
				highlight = highlight,
				image     = image,
				frame     = frame,
				type      = Type
			}
			for method, func in pairs(methods) do
				widget[method] = func
			end
			return AceGUI:RegisterAsWidget(widget)
		end

		AceGUI:RegisterWidgetType(Type, Constructor, Version)
	end
end
