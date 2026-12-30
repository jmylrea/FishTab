local _, NS = ...

local FRAME_WIDTH = 304
local ROW_HEIGHT = 24
local MAX_VISIBLE_ROWS = 8
local MIN_LIST_HEIGHT = 54

local mainFrame = nil
local pickerFrame = nil
local manualOverrideOpen = false
local dismissedWhileRodEquipped = false
local inCombat = false
local browseLocationKey = nil -- nil = live player location; string = inspecting a saved location
local settingsOpen = false
local pendingCombatRefresh = false
local MAX_LURE_BUTTONS = 4
local secureLureButtons = {}

local function IsCombatLocked()
	return type(InCombatLockdown) == "function" and InCombatLockdown()
end

local FALLBACK_QUALITY_RGB = {
	[0] = { 0.62, 0.62, 0.62 }, -- Poor (grey trash)
	[1] = { 0.95, 0.95, 0.95 }, -- Common (white fish)
	[2] = { 0.12, 1.00, 0.00 }, -- Uncommon (green)
	[3] = { 0.00, 0.44, 0.87 }, -- Rare (blue)
	[4] = { 0.64, 0.21, 0.93 }, -- Epic (purple)
	[5] = { 1.00, 0.50, 0.00 }, -- Legendary
}

local function GetQualityColor(quality)
	quality = quality or 1
	if quality == 1 then
		local t = NS.Theme.TEXT_PRIMARY
		return t[1], t[2], t[3]
	end
	if ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality] then
		local c = ITEM_QUALITY_COLORS[quality]
		return c.r, c.g, c.b
	end
	local fb = FALLBACK_QUALITY_RGB[quality] or FALLBACK_QUALITY_RGB[1]
	return fb[1], fb[2], fb[3]
end

local function FormatDuration(sec)
	if not sec or sec <= 0 then return "0:00" end
	local m = math.floor(sec / 60)
	local s = sec % 60
	return string.format("%d:%02d", m, s)
end

-- Used by /ft clear to know which location record is currently displayed
function NS:GetActiveViewLocationKey()
	local activeLocs = NS:GetActiveLocations()
	if browseLocationKey and activeLocs[browseLocationKey] then
		local loc = activeLocs[browseLocationKey]
		return browseLocationKey, (loc.zone or "Unknown") .. " - " .. (loc.subZone or "")
	end
	local key, zone, subZone = NS:ResolveCurrentLocationKey()
	return key, zone .. (subZone and subZone ~= "" and (" - " .. subZone) or "")
end

local function CreateIconButton(parent, labelText, width, height, onClick, iconTexture)
	local Theme = NS.Theme
	local btn = CreateFrame("Button", nil, parent)
	btn:SetSize(width or 18, height or 18)
	btn.bg = NS:ApplySolidBG(btn, Theme.BG_CARD)
	btn.border = NS:ApplyBorder(btn, Theme.BORDER_SUBTLE)

	if iconTexture then
		local tex = btn:CreateTexture(nil, "ARTWORK")
		tex:SetSize(12, 12)
		tex:SetPoint("CENTER", 0, 0)
		tex:SetTexture(iconTexture)
		tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		btn.icon = tex
	else
		btn.label = NS:CreateText(btn, 11, Theme.TEXT_MUTED, "CENTER")
		btn.label:SetPoint("CENTER", 0, 0)
		btn.label:SetText(labelText or "")
	end

	function btn:SetActive(active)
		self.isActive = active
		if active then
			self.bg:SetVertexColor(Theme.ACCENT_SOFT[1], Theme.ACCENT_SOFT[2], Theme.ACCENT_SOFT[3], Theme.ACCENT_SOFT[4])
			self.border:SetColor(Theme.ACCENT)
			if self.label then
				self.label:SetTextColor(Theme.TEXT_PRIMARY[1], Theme.TEXT_PRIMARY[2], Theme.TEXT_PRIMARY[3], 1)
			end
		else
			self.bg:SetVertexColor(Theme.BG_CARD[1], Theme.BG_CARD[2], Theme.BG_CARD[3], Theme.BG_CARD[4])
			self.border:SetColor(Theme.BORDER_SUBTLE)
			if self.label then
				self.label:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3], 1)
			end
		end
	end

	btn:SetScript("OnEnter", function(self)
		if not self.isActive then
			self.bg:SetVertexColor(Theme.BG_ROW_HOVER[1], Theme.BG_ROW_HOVER[2], Theme.BG_ROW_HOVER[3], Theme.BG_ROW_HOVER[4])
			if self.label then
				self.label:SetTextColor(Theme.TEXT_PRIMARY[1], Theme.TEXT_PRIMARY[2], Theme.TEXT_PRIMARY[3], 1)
			end
		end
		if self.tooltipTitle then
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:AddLine(self.tooltipTitle, 1, 0.82, 0)
			if self.tooltipBody then
				GameTooltip:AddLine(self.tooltipBody, 0.85, 0.85, 0.85, true)
			end
			GameTooltip:Show()
		end
	end)
	btn:SetScript("OnLeave", function(self)
		self:SetActive(self.isActive)
		if self.tooltipTitle then
			GameTooltip:Hide()
		end
	end)
	if onClick then
		btn:SetScript("OnClick", onClick)
	end
	return btn
end

local function SaveFramePosition(frame)
	local point, _, relPoint, x, y = frame:GetPoint(1)
	if point then
		local s = NS:GetSettings()
		s.point = {
			point = point,
			relPoint = relPoint or point,
			x = math.floor((x or 0) + 0.5),
			y = math.floor((y or 0) + 0.5),
		}
	end
end

local function ApplySavedPosition(frame)
	if IsCombatLocked() then
		pendingCombatRefresh = true
		return
	end
	local s = NS:GetSettings()
	frame:SetScale(tonumber(s.windowScale) or 1.0)
	frame:ClearAllPoints()
	if type(s.point) == "table" and s.point.point then
		frame:SetPoint(s.point.point, UIParent, s.point.relPoint or s.point.point, s.point.x or 0, s.point.y or 0)
	else
		frame:SetPoint("RIGHT", UIParent, "RIGHT", -36, 40)
	end
end

function NS:ResetWindowPosition()
	if mainFrame then
		ApplySavedPosition(mainFrame)
	end
end

-- Build or toggle the flyout location picker so players can browse past fishing spots
local function ToggleLocationPicker()
	if not mainFrame or settingsOpen then return end
	local Theme = NS.Theme

	if pickerFrame and pickerFrame:IsShown() then
		pickerFrame:Hide()
		return
	end

	if not pickerFrame then
		pickerFrame = CreateFrame("Frame", "FishTabPickerFrame", mainFrame)
		pickerFrame:SetWidth(FRAME_WIDTH)
		pickerFrame:SetFrameStrata("DIALOG")
		pickerFrame:SetFrameLevel(mainFrame:GetFrameLevel() + 20)
		pickerFrame:EnableMouse(true)
		pickerFrame.bg = NS:ApplySolidBG(pickerFrame, Theme.BG_MAIN)
		pickerFrame.border = NS:ApplyBorder(pickerFrame, Theme.BORDER)

		pickerFrame.header = NS:CreateText(pickerFrame, 10, Theme.TEXT_DIM, "LEFT")
		pickerFrame.header:SetPoint("TOPLEFT", pickerFrame, "TOPLEFT", 10, -7)

		pickerFrame.scrollBox = NS:CreateScrollContainer(pickerFrame)
		pickerFrame.scrollBox:SetPoint("TOPLEFT", pickerFrame, "TOPLEFT", 4, -22)
		pickerFrame.scrollBox:SetPoint("BOTTOMRIGHT", pickerFrame, "BOTTOMRIGHT", -4, 6)
		pickerFrame.rows = {}
	end

	pickerFrame.header:SetText(NS:IsAccountScope() and "RECORDED LOCATIONS (ACCOUNT-WIDE)" or "RECORDED LOCATIONS (CHARACTER)")
	pickerFrame:ClearAllPoints()
	pickerFrame:SetPoint("TOPLEFT", mainFrame.locBanner, "BOTTOMLEFT", -6, -2)

	local locations = NS:GetSortedRecordedLocations()
	local entries = {
		{ isLive = true, label = "Live Player Location", totalAll = nil },
	}
	for i = 1, #locations do
		local loc = locations[i]
		local sub = (loc.subZone and loc.subZone ~= "") and (" - " .. loc.subZone) or ""
		table.insert(entries, {
			isLive = false,
			key = loc.key,
			label = loc.zone .. sub,
			totalAll = loc.totalAll,
			waterType = loc.waterType,
		})
	end

	local content = pickerFrame.scrollBox.content
	local rowH = 22
	for i = 1, math.max(#entries, #pickerFrame.rows) do
		local row = pickerFrame.rows[i]
		local data = entries[i]
		if data then
			if not row then
				row = CreateFrame("Button", nil, content)
				row:SetHeight(rowH)
				row.bg = NS:ApplySolidBG(row, { 0, 0, 0, 0 })
				row.nameText = NS:CreateText(row, 11, Theme.TEXT_PRIMARY, "LEFT")
				row.nameText:SetPoint("LEFT", row, "LEFT", 6, 0)
				row.nameText:SetPoint("RIGHT", row, "RIGHT", -56, 0)
				row.countText = NS:CreateText(row, 10, Theme.TEXT_MUTED, "RIGHT")
				row.countText:SetPoint("RIGHT", row, "RIGHT", -6, 0)
				pickerFrame.rows[i] = row
			end

			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(i - 1) * rowH)
			row:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -(i - 1) * rowH)

			local isSelected = (data.isLive and browseLocationKey == nil) or (not data.isLive and browseLocationKey == data.key)
			if isSelected then
				row.bg:SetVertexColor(Theme.ACCENT_SOFT[1], Theme.ACCENT_SOFT[2], Theme.ACCENT_SOFT[3], Theme.ACCENT_SOFT[4])
				row.nameText:SetTextColor(Theme.ACCENT[1], Theme.ACCENT[2], Theme.ACCENT[3], 1)
			else
				row.bg:SetVertexColor(0, 0, 0, 0)
				row.nameText:SetTextColor(Theme.TEXT_PRIMARY[1], Theme.TEXT_PRIMARY[2], Theme.TEXT_PRIMARY[3], 1)
			end

			row.nameText:SetText(data.isLive and ("> " .. data.label) or data.label)
			if data.isLive then
				row.countText:SetText("Auto")
				row.countText:SetTextColor(Theme.SUCCESS[1], Theme.SUCCESS[2], Theme.SUCCESS[3], 1)
			else
				local tag = ""
				if data.waterType == "coastal" then
					tag = "|cff59c7faC|r "
				elseif data.waterType == "inland" then
					tag = "|cff4ade9bI|r "
				end
				row.countText:SetText(tag .. tostring(data.totalAll))
				row.countText:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3], 1)
			end

			row:SetScript("OnEnter", function(self)
				if not isSelected then
					self.bg:SetVertexColor(Theme.BG_ROW_HOVER[1], Theme.BG_ROW_HOVER[2], Theme.BG_ROW_HOVER[3], Theme.BG_ROW_HOVER[4])
				end
			end)
			row:SetScript("OnLeave", function(self)
				if isSelected then
					self.bg:SetVertexColor(Theme.ACCENT_SOFT[1], Theme.ACCENT_SOFT[2], Theme.ACCENT_SOFT[3], Theme.ACCENT_SOFT[4])
				else
					self.bg:SetVertexColor(0, 0, 0, 0)
				end
			end)
			row:SetScript("OnClick", function()
				if data.isLive then
					browseLocationKey = nil
				else
					browseLocationKey = data.key
					NS:GetSettings().viewScope = "subzone"
				end
				pickerFrame:Hide()
				NS:RefreshUI()
			end)
			row:Show()
		elseif row then
			row:Hide()
		end
	end

	local visibleRows = math.min(9, #entries)
	local totalContentH = #entries * rowH
	pickerFrame:SetHeight(28 + visibleRows * rowH + 6)
	pickerFrame.scrollBox:UpdateScroll(totalContentH)
	pickerFrame:Show()
end

-- Helper to create a compact setting row inside the inline Settings Panel
local function CreateSettingsRow(parent, yOffset, title, subtitle)
	local Theme = NS.Theme
	local row = CreateFrame("Frame", nil, parent)
	row:SetPoint("TOPLEFT", parent, "TOPLEFT", 8, yOffset)
	row:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -8, yOffset)
	row:SetHeight(34)

	row.title = NS:CreateText(row, 11, Theme.TEXT_PRIMARY, "LEFT")
	row.title:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -3)
	row.title:SetText(title)

	row.sub = NS:CreateText(row, 9, Theme.TEXT_DIM, "LEFT")
	row.sub:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -2)
	row.sub:SetText(subtitle or "")

	local div = row:CreateTexture(nil, "BORDER")
	div:SetTexture("Interface\\Buttons\\WHITE8x8")
	div:SetVertexColor(Theme.BORDER_SUBTLE[1], Theme.BORDER_SUBTLE[2], Theme.BORDER_SUBTLE[3], 0.45)
	div:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
	div:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
	div:SetHeight(1)

	return row
end

local function BuildSettingsPanel(f, titleBar)
	local Theme = NS.Theme
	local panel = CreateFrame("Frame", nil, f)
	panel:SetPoint("TOPLEFT", titleBar, "BOTTOMLEFT", 6, -6)
	panel:SetPoint("TOPRIGHT", titleBar, "BOTTOMRIGHT", -6, -6)
	panel.bg = NS:ApplySolidBG(panel, Theme.BG_CARD)
	panel.border = NS:ApplyBorder(panel, Theme.BORDER_SUBTLE)
	panel:Hide()

	-- Section Header
	local hdr = NS:CreateText(panel, 10, Theme.ACCENT, "LEFT")
	hdr:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -7)
	hdr:SetText("FISHTAB SETTINGS")

	local ver = NS:CreateText(panel, 9, Theme.TEXT_DIM, "RIGHT")
	ver:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, -8)
	ver:SetText("v" .. tostring(NS.Version or "1.1.0"))

	local hdrDiv = panel:CreateTexture(nil, "BORDER")
	hdrDiv:SetTexture("Interface\\Buttons\\WHITE8x8")
	hdrDiv:SetVertexColor(Theme.BORDER_SUBTLE[1], Theme.BORDER_SUBTLE[2], Theme.BORDER_SUBTLE[3], 0.75)
	hdrDiv:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -23)
	hdrDiv:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, -23)
	hdrDiv:SetHeight(1)

	local y = -26

	-- 1. Ledger Scope: Character vs Account-Wide
	local rScope = CreateSettingsRow(panel, y, "Ledger Scope", "This character only")
	local btnAcct = NS:CreatePillButton(rScope, "Account", 58, 20, function()
		local s = NS:GetSettings()
		s.ledgerScope = "account"
		NS:EnsureAccountDB().accountDefaults.ledgerScope = "account"
		browseLocationKey = nil
		NS:RefreshUI()
	end)
	btnAcct:SetPoint("RIGHT", rScope, "RIGHT", 0, 0)
	btnAcct.tooltipText = "Account-Wide Ledger"
	btnAcct.tooltipSub = "Combines catches across all your characters on this account."

	local btnChar = NS:CreatePillButton(rScope, "Character", 64, 20, function()
		local s = NS:GetSettings()
		s.ledgerScope = "character"
		NS:EnsureAccountDB().accountDefaults.ledgerScope = "character"
		browseLocationKey = nil
		NS:RefreshUI()
	end)
	btnChar:SetPoint("RIGHT", btnAcct, "LEFT", -3, 0)
	btnChar.tooltipText = "Character Ledger"
	btnChar.tooltipSub = "Displays only fish caught by this character."
	panel.rScope = rScope
	panel.btnChar = btnChar
	panel.btnAcct = btnAcct
	y = y - 35

	-- 2. Theme: Blizzard Classic vs Modern Dark
	local rTheme = CreateSettingsRow(panel, y, "Theme", "HUD visual palette")
	local btnModern = NS:CreatePillButton(rTheme, "Modern", 58, 20, function()
		local s = NS:GetSettings()
		if s.theme == "modern" then return end
		s.theme = "modern"
		NS:EnsureAccountDB().accountDefaults.theme = "modern"
		NS:ApplyTheme("modern")
		NS:RebuildUI()
	end)
	btnModern:SetPoint("RIGHT", rTheme, "RIGHT", 0, 0)

	local btnBlizz = NS:CreatePillButton(rTheme, "Blizzard", 64, 20, function()
		local s = NS:GetSettings()
		if s.theme == "blizzard" then return end
		s.theme = "blizzard"
		NS:EnsureAccountDB().accountDefaults.theme = "blizzard"
		NS:ApplyTheme("blizzard")
		NS:RebuildUI()
	end)
	btnBlizz:SetPoint("RIGHT", btnModern, "LEFT", -3, 0)
	panel.btnBlizz = btnBlizz
	panel.btnModern = btnModern
	y = y - 35

	-- 3. Double-Click Cast
	local rCast = CreateSettingsRow(panel, y, "Double-Click Cast", "Double right-click world to cast")
	local btnCast = NS:CreatePillButton(rCast, "On", 52, 20, function()
		local s = NS:GetSettings()
		s.doubleClickCast = (s.doubleClickCast == false) and true or false
		NS:EnsureAccountDB().accountDefaults.doubleClickCast = s.doubleClickCast
		if not s.doubleClickCast and NS.ClearEasyCastOverride then
			NS:ClearEasyCastOverride()
		end
		NS:RefreshUI()
	end)
	btnCast:SetPoint("RIGHT", rCast, "RIGHT", 0, 0)
	btnCast.tooltipText = "Double Right-Click Fishing"
	btnCast.tooltipSub = "Double right-click anywhere in the world while holding a fishing pole to cast. Automatically yields if EllesmereUI Double-Click Fishing, BetterFishing, FishingBuddy, or Angleur is active."
	panel.rCast = rCast
	panel.btnCast = btnCast
	y = y - 35

	-- 4. Auto-Show on Fishing Pole
	local rAuto = CreateSettingsRow(panel, y, "Auto-Show on Pole", "Open when fishing rod equipped")
	local btnAuto = NS:CreatePillButton(rAuto, "On", 52, 20, function()
		local s = NS:GetSettings()
		s.autoShowOnRod = not s.autoShowOnRod
		if not s.autoShowOnRod and not NS:IsFishingRodEquipped() then
			manualOverrideOpen = true
		end
		NS:RefreshUI()
	end)
	btnAuto:SetPoint("RIGHT", rAuto, "RIGHT", 0, 0)
	panel.btnAuto = btnAuto
	y = y - 35

	-- 5. Hide in Combat
	local rCombat = CreateSettingsRow(panel, y, "Hide in Combat", "Hide HUD if attacked while fishing")
	local btnCombat = NS:CreatePillButton(rCombat, "On", 52, 20, function()
		local s = NS:GetSettings()
		s.hideInCombat = not s.hideInCombat
		NS:RefreshUI()
	end)
	btnCombat:SetPoint("RIGHT", rCombat, "RIGHT", 0, 0)
	panel.btnCombat = btnCombat
	y = y - 35

	-- 6. Show Grey Junk Items
	local rJunk = CreateSettingsRow(panel, y, "Show Grey Junk", "Include grey trash in list & %")
	local btnJunk = NS:CreatePillButton(rJunk, "On", 52, 20, function()
		local s = NS:GetSettings()
		s.showJunk = not s.showJunk
		NS:RefreshUI()
	end)
	btnJunk:SetPoint("RIGHT", rJunk, "RIGHT", 0, 0)
	btnJunk.tooltipText = "Grey Trash Filter"
	btnJunk.tooltipSub = "Non-destructive filter: hides Poor-quality trash (weeds, tangled line, bottles) so fish drop % isn't skewed."
	panel.btnJunk = btnJunk
	y = y - 35

	-- 7. Lure Reminder Bar
	local rLure = CreateSettingsRow(panel, y, "Lure Reminder", "Warn if below No-Miss or Luremaster")
	local btnLure = NS:CreatePillButton(rLure, "On", 52, 20, function()
		local s = NS:GetSettings()
		s.lureReminder = not s.lureReminder
		NS:RefreshUI()
	end)
	btnLure:SetPoint("RIGHT", rLure, "RIGHT", 0, 0)
	panel.btnLure = btnLure
	y = y - 35

	-- 8. Window Scale
	local rScale = CreateSettingsRow(panel, y, "Window Scale", "HUD frame size")
	local function SetWindowScale(val)
		if IsCombatLocked() then return end
		local s = NS:GetSettings()
		s.windowScale = val
		f:SetScale(val)
		NS:RefreshUI()
	end
	local btnS110 = NS:CreatePillButton(rScale, "110%", 40, 20, function() SetWindowScale(1.1) end)
	btnS110:SetPoint("RIGHT", rScale, "RIGHT", 0, 0)
	local btnS100 = NS:CreatePillButton(rScale, "100%", 42, 20, function() SetWindowScale(1.0) end)
	btnS100:SetPoint("RIGHT", btnS110, "LEFT", -3, 0)
	local btnS90 = NS:CreatePillButton(rScale, "90%", 38, 20, function() SetWindowScale(0.9) end)
	btnS90:SetPoint("RIGHT", btnS100, "LEFT", -3, 0)
	panel.btnS90 = btnS90
	panel.btnS100 = btnS100
	panel.btnS110 = btnS110
	y = y - 40

	-- Bottom Action Buttons: Reset Position & Done
	local resetPosBtn = NS:CreatePillButton(panel, "Reset Pos", 76, 20, function()
		NS:GetSettings().point = nil
		NS:ResetWindowPosition()
	end)
	resetPosBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, y)
	resetPosBtn.tooltipText = "Reset Window Position"
	resetPosBtn.tooltipSub = "Snap FishTab back to its default right-side anchor."

	local doneBtn = NS:CreatePillButton(panel, "Done", 68, 20, function()
		settingsOpen = false
		NS:RefreshUI()
	end)
	doneBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, y)
	doneBtn:SetActive(true)

	local totalPanelH = math.abs(y) + 28
	panel:SetHeight(totalPanelH)
	panel.panelHeight = totalPanelH

	f.settingsPanel = panel
	return panel
end

local function RefreshSettingsPanel()
	if not mainFrame or not mainFrame.settingsPanel then return end
	local p = mainFrame.settingsPanel
	local s = NS:GetSettings()
	local isAcct = (s.ledgerScope == "account")

	p.btnChar:SetActive(not isAcct)
	p.btnAcct:SetActive(isAcct)
	if isAcct then
		local nChars = NS:GetRecordedCharacterCount()
		p.rScope.sub:SetText("Shared across account (" .. nChars .. (nChars == 1 and " char)" or " chars)"))
	else
		p.rScope.sub:SetText("This character only")
	end

	p.btnBlizz:SetActive(s.theme == "blizzard")
	p.btnModern:SetActive(s.theme == "modern")

	local castEnabled = (s.doubleClickCast ~= false)
	local conflictAddon = NS.GetConflictingCastAddon and NS:GetConflictingCastAddon() or nil
	if castEnabled and conflictAddon then
		p.btnCast:SetActive(false)
		p.btnCast.label:SetText("Yield")
		p.rCast.sub:SetText("Yielded to " .. conflictAddon)
	else
		p.btnCast:SetActive(castEnabled)
		p.btnCast.label:SetText(castEnabled and "On" or "Off")
		p.rCast.sub:SetText("Double right-click world to cast")
	end

	p.btnAuto:SetActive(s.autoShowOnRod and true or false)
	p.btnAuto.label:SetText(s.autoShowOnRod and "On" or "Off")

	p.btnCombat:SetActive(s.hideInCombat and true or false)
	p.btnCombat.label:SetText(s.hideInCombat and "On" or "Off")

	p.btnJunk:SetActive(s.showJunk and true or false)
	p.btnJunk.label:SetText(s.showJunk and "On" or "Off")

	p.btnLure:SetActive(s.lureReminder and true or false)
	p.btnLure.label:SetText(s.lureReminder and "On" or "Off")

	local sc = tonumber(s.windowScale) or 1.0
	p.btnS90:SetActive(math.abs(sc - 0.9) < 0.02)
	p.btnS100:SetActive(math.abs(sc - 1.0) < 0.02)
	p.btnS110:SetActive(math.abs(sc - 1.1) < 0.02)
end

local function BuildMainFrame()
	local Theme = NS.Theme

	local f = CreateFrame("Frame", "FishTabFrame", UIParent)
	f:SetWidth(FRAME_WIDTH)
	f:SetHeight(240)
	f:SetFrameStrata("MEDIUM")
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(self)
		if not IsCombatLocked() then self:StartMoving() end
	end)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		SaveFramePosition(self)
	end)
	f:Hide()

	f.bg = NS:ApplySolidBG(f, Theme.BG_MAIN)
	f.border = NS:ApplyBorder(f, Theme.BORDER)

	-- 1. Top Title Bar (26px)
	local titleBar = CreateFrame("Frame", nil, f)
	titleBar:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
	titleBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
	titleBar:SetHeight(26)
	titleBar.bg = NS:ApplySolidBG(titleBar, Theme.BG_HEADER)
	titleBar:EnableMouse(true)
	titleBar:RegisterForDrag("LeftButton")
	titleBar:SetScript("OnDragStart", function()
		if not IsCombatLocked() then f:StartMoving() end
	end)
	titleBar:SetScript("OnDragStop", function()
		f:StopMovingOrSizing()
		SaveFramePosition(f)
	end)

	local titleDivider = titleBar:CreateTexture(nil, "BORDER")
	titleDivider:SetTexture("Interface\\Buttons\\WHITE8x8")
	titleDivider:SetVertexColor(Theme.BORDER_SUBTLE[1], Theme.BORDER_SUBTLE[2], Theme.BORDER_SUBTLE[3], Theme.BORDER_SUBTLE[4])
	titleDivider:SetPoint("BOTTOMLEFT", titleBar, "BOTTOMLEFT", 0, 0)
	titleDivider:SetPoint("BOTTOMRIGHT", titleBar, "BOTTOMRIGHT", 0, 0)
	titleDivider:SetHeight(1)

	local icon = titleBar:CreateTexture(nil, "ARTWORK")
	icon:SetSize(15, 15)
	icon:SetPoint("LEFT", titleBar, "LEFT", 8, 0)
	icon:SetTexture("Interface\\Icons\\Trade_Fishing")
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

	local titleText = NS:CreateText(titleBar, 12, Theme.ACCENT, "LEFT")
	titleText:SetPoint("LEFT", icon, "RIGHT", 6, 0)
	titleText:SetText("FishTab")

	-- Header Control Buttons (Right to Left: Close, Collapse, Settings Gear, Spots)
	local closeBtn = CreateIconButton(titleBar, "X", 18, 18, function()
		if IsCombatLocked() then return end
		if NS:IsFishingRodEquipped() then
			dismissedWhileRodEquipped = true
		end
		manualOverrideOpen = false
		settingsOpen = false
		if pickerFrame then pickerFrame:Hide() end
		f:Hide()
	end)
	closeBtn:SetPoint("RIGHT", titleBar, "RIGHT", -5, 0)
	closeBtn.tooltipTitle = "Hide FishTab"
	closeBtn.tooltipBody = "Type /ft or re-equip your fishing pole to show again."

	local collapseBtn = CreateIconButton(titleBar, "-", 18, 18, function()
		if settingsOpen then
			settingsOpen = false
		else
			local s = NS:GetSettings()
			s.collapsed = not s.collapsed
		end
		if pickerFrame then pickerFrame:Hide() end
		NS:RefreshUI()
	end)
	collapseBtn:SetPoint("RIGHT", closeBtn, "LEFT", -3, 0)
	collapseBtn.tooltipTitle = "Collapse / Expand Catch List"
	collapseBtn.tooltipBody = "Switch between compact skill bar and full catch ledger."
	f.collapseBtn = collapseBtn

	local settingsBtn = CreateIconButton(titleBar, nil, 18, 18, function()
		settingsOpen = not settingsOpen
		if pickerFrame then pickerFrame:Hide() end
		NS:RefreshUI()
	end, "Interface\\Icons\\INV_Misc_EngGizmos_17")
	settingsBtn:SetPoint("RIGHT", collapseBtn, "LEFT", -3, 0)
	settingsBtn.tooltipTitle = "Settings"
	settingsBtn.tooltipBody = "Configure theme, Account-Wide vs Character ledger, and display options."
	f.settingsBtn = settingsBtn

	local browseBtn = CreateIconButton(titleBar, "Spots", 40, 18, function()
		if settingsOpen then
			settingsOpen = false
			NS:RefreshUI()
		end
		ToggleLocationPicker()
	end)
	browseBtn:SetPoint("RIGHT", settingsBtn, "LEFT", -3, 0)
	browseBtn.tooltipTitle = "Browse Recorded Locations"
	browseBtn.tooltipBody = "Inspect fish caught in other zones and subzones."
	f.browseBtn = browseBtn

	-- "LIVE" return pill (only visible when browsing another location)
	local liveBtn = NS:CreatePillButton(titleBar, "Live", 36, 18, function()
		browseLocationKey = nil
		if pickerFrame then pickerFrame:Hide() end
		NS:RefreshUI()
	end)
	liveBtn:SetPoint("RIGHT", browseBtn, "LEFT", -4, 0)
	liveBtn.tooltipText = "Return to Current Location"
	liveBtn.tooltipSub = "Currently viewing a saved location from your ledger."
	liveBtn:Hide()
	f.liveBtn = liveBtn

	-- Inline Settings Panel (toggled by settingsBtn)
	BuildSettingsPanel(f, titleBar)

	-- 2. Location & Water Type Banner (42px)
	local locBanner = CreateFrame("Button", nil, f)
	locBanner:SetPoint("TOPLEFT", titleBar, "BOTTOMLEFT", 6, -6)
	locBanner:SetPoint("TOPRIGHT", titleBar, "BOTTOMRIGHT", -6, -6)
	locBanner:SetHeight(42)
	locBanner.bg = NS:ApplySolidBG(locBanner, Theme.BG_CARD)
	locBanner.border = NS:ApplyBorder(locBanner, Theme.BORDER_SUBTLE)
	locBanner:SetScript("OnClick", ToggleLocationPicker)
	locBanner:SetScript("OnEnter", function(self)
		self.bg:SetVertexColor(Theme.BG_ROW_HOVER[1], Theme.BG_ROW_HOVER[2], Theme.BG_ROW_HOVER[3], Theme.BG_ROW_HOVER[4])
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine(self.tooltipTitle or "Fishing Location", 1, 0.82, 0)
		if self.tooltipWater then
			GameTooltip:AddLine(self.tooltipWater, 0.65, 0.90, 1.0, true)
		end
		if self.tooltipScope then
			GameTooltip:AddLine(self.tooltipScope, 0.85, 0.82, 0.65, true)
		end
		GameTooltip:AddLine("Click to browse other recorded fishing locations.", 0.75, 0.75, 0.75, true)
		GameTooltip:Show()
	end)
	locBanner:SetScript("OnLeave", function(self)
		self.bg:SetVertexColor(Theme.BG_CARD[1], Theme.BG_CARD[2], Theme.BG_CARD[3], Theme.BG_CARD[4])
		GameTooltip:Hide()
	end)
	f.locBanner = locBanner

	-- Water Type Pill Badge (Top-Right inside Location Banner)
	local waterBadge = CreateFrame("Frame", nil, locBanner)
	waterBadge:SetSize(64, 16)
	waterBadge:SetPoint("TOPRIGHT", locBanner, "TOPRIGHT", -6, -5)
	waterBadge.bg = NS:ApplySolidBG(waterBadge, Theme.COASTAL_BG)
	waterBadge.border = NS:ApplyBorder(waterBadge, Theme.COASTAL)
	waterBadge.label = NS:CreateText(waterBadge, 9, Theme.COASTAL, "CENTER")
	waterBadge.label:SetPoint("CENTER", 0, 0)
	f.waterBadge = waterBadge

	local zoneText = NS:CreateText(locBanner, 12, Theme.TEXT_PRIMARY, "LEFT")
	zoneText:SetPoint("TOPLEFT", locBanner, "TOPLEFT", 8, -6)
	zoneText:SetPoint("RIGHT", waterBadge, "LEFT", -6, 0)
	f.zoneText = zoneText

	local subZoneText = NS:CreateText(locBanner, 10, Theme.TEXT_MUTED, "LEFT")
	subZoneText:SetPoint("BOTTOMLEFT", locBanner, "BOTTOMLEFT", 8, 6)
	subZoneText:SetPoint("BOTTOMRIGHT", locBanner, "BOTTOMRIGHT", -8, 6)
	f.subZoneText = subZoneText

	-- 3. Skill & Zone Requirement Strip (44px)
	local skillCard = CreateFrame("Frame", nil, f)
	skillCard:SetPoint("TOPLEFT", locBanner, "BOTTOMLEFT", 0, -5)
	skillCard:SetPoint("TOPRIGHT", locBanner, "BOTTOMRIGHT", 0, -5)
	skillCard:SetHeight(44)
	skillCard.bg = NS:ApplySolidBG(skillCard, Theme.BG_SUBHEADER)
	skillCard.border = NS:ApplyBorder(skillCard, Theme.BORDER_SUBTLE)
	skillCard:EnableMouse(true)
	skillCard:SetScript("OnEnter", function(self)
		if not self.tooltipLines then return end
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		for i = 1, #self.tooltipLines do
			local ln = self.tooltipLines[i]
			if i == 1 then
				GameTooltip:AddLine(ln.text, ln.r or 1, ln.g or 0.82, ln.b or 0)
			else
				GameTooltip:AddLine(ln.text, ln.r or 0.85, ln.g or 0.85, ln.b or 0.85, true)
			end
		end
		GameTooltip:Show()
	end)
	skillCard:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f.skillCard = skillCard

	local colW = math.floor((FRAME_WIDTH - 12) / 3)

	-- Column 1: Your Skill
	local c1Label = NS:CreateText(skillCard, 9, Theme.TEXT_DIM, "CENTER")
	c1Label:SetPoint("TOP", skillCard, "TOPLEFT", math.floor(colW * 0.5), -5)
	c1Label:SetText("YOUR SKILL")

	local c1Val = NS:CreateText(skillCard, 14, Theme.TEXT_PRIMARY, "CENTER")
	c1Val:SetPoint("TOP", c1Label, "BOTTOM", 0, -2)
	f.mySkillVal = c1Val

	local c1Sub = NS:CreateText(skillCard, 9, Theme.TEXT_MUTED, "CENTER")
	c1Sub:SetPoint("TOP", c1Val, "BOTTOM", 0, -1)
	f.mySkillSub = c1Sub

	-- Vertical dividers inside skill card
	for _, xOff in ipairs({ colW, colW * 2 }) do
		local div = skillCard:CreateTexture(nil, "BORDER")
		div:SetTexture("Interface\\Buttons\\WHITE8x8")
		div:SetVertexColor(Theme.BORDER_SUBTLE[1], Theme.BORDER_SUBTLE[2], Theme.BORDER_SUBTLE[3], 0.6)
		div:SetPoint("TOPLEFT", skillCard, "TOPLEFT", xOff, -6)
		div:SetPoint("BOTTOMLEFT", skillCard, "BOTTOMLEFT", xOff, 6)
		div:SetWidth(1)
	end

	-- Column 2: Min Level
	local c2Label = NS:CreateText(skillCard, 9, Theme.TEXT_DIM, "CENTER")
	c2Label:SetPoint("TOP", skillCard, "TOPLEFT", math.floor(colW * 1.5), -5)
	c2Label:SetText("MIN LEVEL")

	local c2Val = NS:CreateText(skillCard, 14, Theme.TEXT_PRIMARY, "CENTER")
	c2Val:SetPoint("TOP", c2Label, "BOTTOM", 0, -2)
	f.minSkillVal = c2Val

	local c2Sub = NS:CreateText(skillCard, 9, Theme.TEXT_DIM, "CENTER")
	c2Sub:SetPoint("TOP", c2Val, "BOTTOM", 0, -1)
	f.minSkillSub = c2Sub

	-- Column 3: No-Miss Level
	local c3Label = NS:CreateText(skillCard, 9, Theme.TEXT_DIM, "CENTER")
	c3Label:SetPoint("TOP", skillCard, "TOPLEFT", math.floor(colW * 2.5), -5)
	c3Label:SetText("NO MISS")

	local c3Val = NS:CreateText(skillCard, 14, Theme.TEXT_PRIMARY, "CENTER")
	c3Val:SetPoint("TOP", c3Label, "BOTTOM", 0, -2)
	f.noMissVal = c3Val

	local c3Sub = NS:CreateText(skillCard, 9, Theme.TEXT_DIM, "CENTER")
	c3Sub:SetPoint("TOP", c3Val, "BOTTOM", 0, -1)
	f.noMissSub = c3Sub

	-- 3b. Skill-Up Progress Strip (16px; shown while leveling or capped at trainer tier, hidden at 300/300)
	local skillUpBar = CreateFrame("Frame", nil, f)
	skillUpBar:SetHeight(16)
	skillUpBar.bg = NS:ApplySolidBG(skillUpBar, Theme.BG_SUBHEADER)
	skillUpBar.fill = skillUpBar:CreateTexture(nil, "BACKGROUND", nil, 1)
	skillUpBar.fill:SetTexture("Interface\\Buttons\\WHITE8x8")
	skillUpBar.fill:SetPoint("TOPLEFT", skillUpBar, "TOPLEFT", 1, -1)
	skillUpBar.fill:SetPoint("BOTTOMLEFT", skillUpBar, "BOTTOMLEFT", 1, 1)
	skillUpBar.fill:SetWidth(1)
	skillUpBar.border = NS:ApplyBorder(skillUpBar, Theme.BORDER_SUBTLE)
	skillUpBar.text = NS:CreateText(skillUpBar, 9, Theme.TEXT_MUTED, "CENTER")
	skillUpBar.text:SetPoint("CENTER", 0, 0)
	skillUpBar:EnableMouse(true)
	skillUpBar:SetScript("OnEnter", function(self)
		if not self.tooltipLines then return end
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		for i = 1, #self.tooltipLines do
			local ln = self.tooltipLines[i]
			if i == 1 then
				GameTooltip:AddLine(ln.text, ln.r or 1, ln.g or 0.82, ln.b or 0)
			else
				GameTooltip:AddLine(ln.text, ln.r or 0.85, ln.g or 0.85, ln.b or 0.85, true)
			end
		end
		GameTooltip:Show()
	end)
	skillUpBar:SetScript("OnLeave", function() GameTooltip:Hide() end)
	skillUpBar:Hide()
	f.skillUpBar = skillUpBar

	-- 4. Active Lure / Lure Reminder Strip (18px compact or 28px with clickable lure icons)
	local lureBar = CreateFrame("Frame", nil, f)
	lureBar:SetHeight(18)
	lureBar.bg = NS:ApplySolidBG(lureBar, Theme.ACCENT_SOFT)
	lureBar.border = NS:ApplyBorder(lureBar, Theme.BORDER_SUBTLE)
	lureBar.text = NS:CreateText(lureBar, 10, Theme.GOLD, "CENTER")
	lureBar.text:SetPoint("CENTER", 0, 0)
	lureBar:Hide()
	f.lureBar = lureBar

	-- Attach or create reusable pool of SecureActionButtonTemplate lure buttons
	for i = 1, MAX_LURE_BUTTONS do
		local btn = secureLureButtons[i]
		if not btn then
			btn = CreateFrame("Button", "FishTabLureButton" .. i, lureBar, "SecureActionButtonTemplate")
			btn:SetSize(22, 22)
			btn:RegisterForClicks("AnyDown", "AnyUp")
			btn:SetAttribute("type", "macro")
			btn:SetAttribute("macrotext", "")

			btn.bg = NS:ApplySolidBG(btn, { 0.05, 0.05, 0.06, 0.95 })
			btn.icon = btn:CreateTexture(nil, "ARTWORK")
			btn.icon:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
			btn.icon:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
			btn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

			btn.hover = btn:CreateTexture(nil, "HIGHLIGHT")
			btn.hover:SetAllPoints(btn.icon)
			btn.hover:SetTexture("Interface\\Buttons\\WHITE8x8")
			btn.hover:SetVertexColor(1, 1, 1, 0.18)

			btn.border = NS:ApplyBorder(btn, Theme.BORDER_SUBTLE)

			btn.bonusText = btn:CreateFontString(nil, "OVERLAY")
			btn.bonusText:SetFont(Theme.FONT, 8, "OUTLINE")
			btn.bonusText:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)

			btn.countText = btn:CreateFontString(nil, "OVERLAY")
			btn.countText:SetFont(Theme.FONT, 9, "OUTLINE")
			btn.countText:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
			btn.countText:SetTextColor(1, 1, 1, 1)

			btn:SetScript("OnEnter", function(self)
				local d = self.lureData
				if not d then return end
				GameTooltip:SetOwner(self, "ANCHOR_TOP")
				if d.link then
					GameTooltip:SetHyperlink(d.link)
				elseif d.id and GameTooltip.SetItemByID then
					GameTooltip:SetItemByID(d.id)
				elseif d.id then
					GameTooltip:SetHyperlink("item:" .. tostring(d.id))
				else
					GameTooltip:AddLine(d.name or "Fishing Lure", 1, 1, 1)
				end
				GameTooltip:AddLine(" ")
				if not d.usable then
					GameTooltip:AddLine(string.format("Requires Fishing (%d)", d.reqSkill or 1), 0.95, 0.35, 0.35)
				elseif d.luremasterOnly then
					if d.isRecommended then
						GameTooltip:AddLine(string.format("Recommended: Click to apply (+%d) for Luremaster bonus catches!", d.bonus), 0.25, 0.90, 0.55, true)
					else
						GameTooltip:AddLine(string.format("Click to apply (+%d) for Luremaster bonus catches", d.bonus), 0.65, 0.90, 0.75, true)
					end
				elseif d.isRecommended and d.reachesTarget then
					local lmNote = d.hasLuremaster and " + Luremaster!" or "!"
					GameTooltip:AddLine(string.format("Recommended: Click to apply (+%d -> %d skill, No-Miss%s)", d.bonus, (d.curSkill or 0) + d.bonus, lmNote), 0.25, 0.90, 0.55, true)
				elseif d.reachesTarget then
					local lmNote = d.hasLuremaster and " + Luremaster" or ""
					GameTooltip:AddLine(string.format("Click to apply (+%d -> %d skill, No-Miss%s)", d.bonus, (d.curSkill or 0) + d.bonus, lmNote), 0.65, 0.90, 0.75, true)
				else
					local short = (d.targetSkill or 0) - ((d.curSkill or 0) + d.bonus)
					GameTooltip:AddLine(string.format("Click to apply (+%d -> %d skill, %d short of No-Miss)", d.bonus, (d.curSkill or 0) + d.bonus, math.max(1, short)), 0.98, 0.76, 0.25, true)
				end
				GameTooltip:AddLine("In Bags: " .. tostring(d.count or 0), 0.75, 0.75, 0.75)
				GameTooltip:Show()
			end)
			btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

			secureLureButtons[i] = btn
		else
			btn:SetParent(lureBar)
			btn.bonusText:SetFont(Theme.FONT, 8, "OUTLINE")
			btn.countText:SetFont(Theme.FONT, 9, "OUTLINE")
		end
		btn:Hide()
	end

	-- 5. Body Container (hidden when collapsed)
	local body = CreateFrame("Frame", nil, f)
	f.body = body

	-- Toolbar: Scope [Spot | Zone] on left, Optional [All | Open | Pool] or catch count on right
	local toolbar = CreateFrame("Frame", nil, body)
	toolbar:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
	toolbar:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, 0)
	toolbar:SetHeight(20)
	f.toolbar = toolbar

	local spotBtn = NS:CreatePillButton(toolbar, "Spot", 44, 18, function()
		NS:GetSettings().viewScope = "subzone"
		NS:RefreshUI()
	end)
	spotBtn:SetPoint("LEFT", toolbar, "LEFT", 0, 0)
	spotBtn.tooltipText = "Current Spot (SubZone)"
	spotBtn.tooltipSub = "Show catches recorded specifically in this subzone."
	f.spotBtn = spotBtn

	local zoneBtn = NS:CreatePillButton(toolbar, "Zone", 44, 18, function()
		NS:GetSettings().viewScope = "zone"
		NS:RefreshUI()
	end)
	zoneBtn:SetPoint("LEFT", spotBtn, "RIGHT", 3, 0)
	zoneBtn.tooltipText = "Entire Zone"
	zoneBtn.tooltipSub = "Combine catches across all fished spots in this zone."
	f.zoneBtn = zoneBtn

	-- Pool filter buttons (only shown when location has pool/school catches)
	local poolBtn = NS:CreatePillButton(toolbar, "Pool", 38, 18, function()
		NS:GetSettings().catchFilter = "pool"
		NS:RefreshUI()
	end)
	poolBtn:SetPoint("RIGHT", toolbar, "RIGHT", 0, 0)
	poolBtn.tooltipText = "Pool / School Catches Only"
	f.poolBtn = poolBtn

	local openBtn = NS:CreatePillButton(toolbar, "Open", 40, 18, function()
		NS:GetSettings().catchFilter = "open"
		NS:RefreshUI()
	end)
	openBtn:SetPoint("RIGHT", poolBtn, "LEFT", -2, 0)
	openBtn.tooltipText = "Open Water Catches Only"
	f.openBtn = openBtn

	local allBtn = NS:CreatePillButton(toolbar, "All", 32, 18, function()
		NS:GetSettings().catchFilter = "all"
		NS:RefreshUI()
	end)
	allBtn:SetPoint("RIGHT", openBtn, "LEFT", -2, 0)
	allBtn.tooltipText = "All Catches (Open Water + Pools)"
	f.allBtn = allBtn

	local countSummary = NS:CreateText(toolbar, 10, Theme.TEXT_MUTED, "RIGHT")
	countSummary:SetPoint("RIGHT", toolbar, "RIGHT", -2, 0)
	f.countSummary = countSummary

	-- Catch List Card
	local listCard = CreateFrame("Frame", nil, body)
	listCard:SetPoint("TOPLEFT", toolbar, "BOTTOMLEFT", 0, -4)
	listCard:SetPoint("TOPRIGHT", toolbar, "BOTTOMRIGHT", 0, -4)
	listCard:SetHeight(120)
	listCard.bg = NS:ApplySolidBG(listCard, Theme.BG_CARD)
	listCard.border = NS:ApplyBorder(listCard, Theme.BORDER_SUBTLE)
	f.listCard = listCard

	local scrollBox = NS:CreateScrollContainer(listCard)
	scrollBox:SetPoint("TOPLEFT", listCard, "TOPLEFT", 2, -2)
	scrollBox:SetPoint("BOTTOMRIGHT", listCard, "BOTTOMRIGHT", -2, 2)
	f.scrollBox = scrollBox
	f.catchRows = {}

	local emptyText = NS:CreateText(listCard, 11, Theme.TEXT_DIM, "CENTER")
	emptyText:SetPoint("LEFT", listCard, "LEFT", 12, 0)
	emptyText:SetPoint("RIGHT", listCard, "RIGHT", -12, 0)
	emptyText:SetWordWrap(true)
	emptyText:SetText("No catches recorded here yet.\nCast your line to start logging!")
	f.emptyText = emptyText

	-- Footer Bar (18px)
	local footer = CreateFrame("Frame", nil, body)
	footer:SetPoint("TOPLEFT", listCard, "BOTTOMLEFT", 0, -4)
	footer:SetPoint("TOPRIGHT", listCard, "BOTTOMRIGHT", 0, -4)
	footer:SetHeight(16)
	f.footer = footer

	local sessionText = NS:CreateText(footer, 10, Theme.TEXT_DIM, "LEFT")
	sessionText:SetPoint("LEFT", footer, "LEFT", 2, 0)
	f.sessionText = sessionText

	local spotTotalText = NS:CreateText(footer, 10, Theme.TEXT_MUTED, "RIGHT")
	spotTotalText:SetPoint("RIGHT", footer, "RIGHT", -2, 0)
	f.spotTotalText = spotTotalText

	-- Lightweight 1-second OnUpdate ONLY while shown to keep active lure countdown ticking
	f:SetScript("OnUpdate", function(self, elapsed)
		if settingsOpen then return end
		self._lureTick = (self._lureTick or 0) + (elapsed or 0)
		if self._lureTick < 1.0 then return end
		self._lureTick = 0
		local hasLure, rem = NS:GetLureInfo()
		if hasLure ~= self._hadLure then
			NS:RefreshUI()
		elseif hasLure and self.lureBar:IsShown() then
			local lm = NS:GetLuremasterInfo()
			local lmSuffix = (lm and (lm.rank or 0) > 0) and " · Luremaster" or ""
			self.lureBar.text:SetText("Lure Active: " .. FormatDuration(rem) .. lmSuffix)
		end
	end)

	ApplySavedPosition(f)
	mainFrame = f
	return f
end

local function EnsureCatchRow(index)
	local Theme = NS.Theme
	local row = mainFrame.catchRows[index]
	if row then return row end

	local content = mainFrame.scrollBox.content
	row = CreateFrame("Button", nil, content)
	row:SetHeight(ROW_HEIGHT)

	row.zebra = NS:ApplySolidBG(row, { 0, 0, 0, 0 }, "BACKGROUND", 0)

	row.bar = row:CreateTexture(nil, "BACKGROUND", nil, 1)
	row.bar:SetTexture("Interface\\Buttons\\WHITE8x8")
	row.bar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -1)
	row.bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 1)
	row.bar:SetWidth(1)

	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(18, 18)
	row.icon:SetPoint("LEFT", row, "LEFT", 5, 0)
	row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

	row.pctText = NS:CreateText(row, 10, Theme.TEXT_MUTED, "RIGHT")
	row.pctText:SetWidth(44)
	row.pctText:SetPoint("RIGHT", row, "RIGHT", -5, 0)

	row.countText = NS:CreateText(row, 11, Theme.TEXT_PRIMARY, "RIGHT")
	row.countText:SetWidth(34)
	row.countText:SetPoint("RIGHT", row.pctText, "LEFT", -4, 0)

	row.nameText = NS:CreateText(row, 11, Theme.TEXT_PRIMARY, "LEFT")
	row.nameText:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
	row.nameText:SetPoint("RIGHT", row.countText, "LEFT", -4, 0)

	row:SetScript("OnEnter", function(self)
		self.zebra:SetVertexColor(Theme.BG_ROW_HOVER[1], Theme.BG_ROW_HOVER[2], Theme.BG_ROW_HOVER[3], Theme.BG_ROW_HOVER[4])
		if not self.itemData then return end
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		if self.itemData.link then
			GameTooltip:SetHyperlink(self.itemData.link)
		elseif self.itemData.id and GameTooltip.SetItemByID then
			GameTooltip:SetItemByID(self.itemData.id)
		elseif self.itemData.id then
			GameTooltip:SetHyperlink("item:" .. tostring(self.itemData.id))
		else
			GameTooltip:AddLine(self.itemData.name or "Unknown Item", 1, 1, 1)
		end
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", function(self)
		if self.isAlt then
			self.zebra:SetVertexColor(Theme.BG_ROW_ALT[1], Theme.BG_ROW_ALT[2], Theme.BG_ROW_ALT[3], Theme.BG_ROW_ALT[4])
		else
			self.zebra:SetVertexColor(0, 0, 0, 0)
		end
		GameTooltip:Hide()
	end)
	row:SetScript("OnClick", function(self)
		if IsModifiedClick and IsModifiedClick("CHATLINK") and self.itemData and self.itemData.link and ChatEdit_InsertLink then
			ChatEdit_InsertLink(self.itemData.link)
		end
	end)

	mainFrame.catchRows[index] = row
	return row
end

function NS:RefreshUI()
	if not mainFrame then return end
	if IsCombatLocked() then
		pendingCombatRefresh = true
		return
	end
	local Theme = NS.Theme
	local db = NS:EnsureDB()
	local acct = NS:EnsureAccountDB()
	local s = db.settings

	mainFrame.settingsBtn:SetActive(settingsOpen)

	-- Settings View Mode
	if settingsOpen then
		if pickerFrame then pickerFrame:Hide() end
		mainFrame.liveBtn:Hide()
		mainFrame.locBanner:Hide()
		mainFrame.skillCard:Hide()
		mainFrame.skillUpBar:Hide()
		mainFrame.lureBar:Hide()
		mainFrame.body:Hide()
		RefreshSettingsPanel()
		mainFrame.settingsPanel:Show()
		mainFrame:SetHeight(26 + 6 + (mainFrame.settingsPanel.panelHeight or 270) + 7)
		return
	end

	mainFrame.settingsPanel:Hide()
	mainFrame.locBanner:Show()
	mainFrame.skillCard:Show()

	local activeLocs = NS:GetActiveLocations()

	-- Resolve active location data (live player spot vs browsed historical spot)
	local locKey, zone, subZone, rawSubZone
	if browseLocationKey and activeLocs[browseLocationKey] then
		local saved = activeLocs[browseLocationKey]
		locKey = browseLocationKey
		zone = saved.zone or "Unknown"
		subZone = saved.subZone or ""
		rawSubZone = (subZone:sub(1, 1) == "(") and "" or subZone
		mainFrame.liveBtn:Show()
	else
		browseLocationKey = nil
		locKey, zone, subZone = NS:ResolveCurrentLocationKey()
		local _, rSub = NS:GetRawPlayerLocation()
		rawSubZone = rSub
		mainFrame.liveBtn:Hide()
	end

	local viewZoneMode = (s.viewScope == "zone")
	local locRecord = viewZoneMode and NS:BuildZoneAggregate(zone) or activeLocs[locKey]

	-- 1. Location & Water Type Badge
	mainFrame.zoneText:SetText(zone)
	if viewZoneMode then
		local spotCount = (locRecord and locRecord.spotCount) or 0
		mainFrame.subZoneText:SetText(spotCount > 0 and ("Whole Zone (" .. spotCount .. (spotCount == 1 and " spot)" or " spots)")) or "Whole Zone (no spots recorded)")
	else
		mainFrame.subZoneText:SetText((subZone and subZone ~= "") and subZone or zone)
	end

	local waterType, waterSource = nil, nil
	if viewZoneMode and locRecord and locRecord.hasCoastal and locRecord.hasInland then
		waterType = "mixed"
	else
		waterType, waterSource = NS:ClassifyWaterType(zone, rawSubZone ~= "" and rawSubZone or subZone, locRecord)
		if viewZoneMode and not waterType and locRecord then
			if locRecord.hasCoastal then waterType = "coastal" end
			if locRecord.hasInland then waterType = "inland" end
		end
	end

	local wb = mainFrame.waterBadge
	if waterType == "coastal" then
		wb:SetWidth(60)
		wb.bg:SetVertexColor(Theme.COASTAL_BG[1], Theme.COASTAL_BG[2], Theme.COASTAL_BG[3], Theme.COASTAL_BG[4])
		wb.border:SetColor(Theme.COASTAL)
		wb.label:SetTextColor(Theme.COASTAL[1], Theme.COASTAL[2], Theme.COASTAL[3], 1)
		wb.label:SetText("COASTAL")
		wb:Show()
		mainFrame.locBanner.tooltipWater = "Water Type: Coastal / Saltwater"
			.. (waterSource == "fish" and " (confirmed by caught species)" or " (subzone geography)")
	elseif waterType == "inland" then
		wb:SetWidth(56)
		wb.bg:SetVertexColor(Theme.INLAND_BG[1], Theme.INLAND_BG[2], Theme.INLAND_BG[3], Theme.INLAND_BG[4])
		wb.border:SetColor(Theme.INLAND)
		wb.label:SetTextColor(Theme.INLAND[1], Theme.INLAND[2], Theme.INLAND[3], 1)
		wb.label:SetText("INLAND")
		wb:Show()
		mainFrame.locBanner.tooltipWater = "Water Type: Inland / Freshwater"
			.. (waterSource == "fish" and " (confirmed by caught species)"
				or (waterSource == "zone" and " (landlocked zone)" or " (subzone geography)"))
	elseif waterType == "mixed" then
		wb:SetWidth(86)
		wb.bg:SetVertexColor(Theme.BG_SUBHEADER[1], Theme.BG_SUBHEADER[2], Theme.BG_SUBHEADER[3], 0.9)
		wb.border:SetColor(Theme.BORDER)
		wb.label:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3], 1)
		wb.label:SetText("COAST + INLAND")
		wb:Show()
		mainFrame.locBanner.tooltipWater = "Zone contains both Coastal and Inland fishing spots."
	else
		wb:Hide()
		mainFrame.locBanner.tooltipWater = "Water type will auto-classify once a coastal or freshwater fish is caught."
	end
	mainFrame.locBanner.tooltipTitle = zone .. ((subZone and subZone ~= "") and (" - " .. subZone) or "")
	if NS:IsAccountScope() then
		local cCount = (locRecord and locRecord.charCount) or 0
		mainFrame.locBanner.tooltipScope = cCount > 1
			and ("Ledger Scope: Account-Wide (fished by " .. cCount .. " characters)")
			or "Ledger Scope: Account-Wide"
	else
		mainFrame.locBanner.tooltipScope = "Ledger Scope: Character Only"
	end

	-- 2. Fishing Skill vs Zone Min & No-Miss (+ Legacy Talent: Luremaster)
	local skill = NS:GetFishingSkill()
	local req = NS:GetLocationSkillInfo(zone, rawSubZone)
	local lmInfo = NS:GetLuremasterInfo()
	local hasLuremaster = (lmInfo and (lmInfo.rank or 0) > 0) or false
	local hasLure, lureRem = NS:GetLureInfo()

	mainFrame.minSkillVal:SetText(req.minText)
	mainFrame.minSkillSub:SetText(req.known and "to cast" or "observed")

	mainFrame.noMissVal:SetText(req.noMissText)
	mainFrame.noMissSub:SetText(req.known and "100% catch" or "observed")

	local tip = {
		{ text = "Fishing Skill & Zone Thresholds", r = 1, g = 0.82, b = 0 },
	}

	if not skill.learned then
		mainFrame.mySkillVal:SetText("N/A")
		mainFrame.mySkillVal:SetTextColor(Theme.DANGER[1], Theme.DANGER[2], Theme.DANGER[3], 1)
		mainFrame.mySkillSub:SetText("Unlearned")
		table.insert(tip, { text = "Fishing profession is not trained on this character.", r = 0.95, g = 0.35, b = 0.35 })
	else
		mainFrame.mySkillVal:SetText(tostring(skill.total))
		if skill.bonus > 0 then
			mainFrame.mySkillSub:SetText(string.format("%d |cff33d68a+%d|r", skill.base, skill.bonus))
		elseif skill.bonus < 0 then
			mainFrame.mySkillSub:SetText(string.format("%d |cffeb4f4f%d|r", skill.base, skill.bonus))
		else
			mainFrame.mySkillSub:SetText(string.format("%d / %d", skill.base, skill.maxRank))
		end

		table.insert(tip, {
			text = string.format("Effective Skill: %d (Base %d/%d, Bonus +%d)", skill.total, skill.base, skill.maxRank, math.max(0, skill.bonus)),
		})

		if req.min and skill.total < req.min then
			local diff = req.min - skill.total
			mainFrame.mySkillVal:SetTextColor(Theme.DANGER[1], Theme.DANGER[2], Theme.DANGER[3], 1)
			table.insert(tip, {
				text = string.format("Too low to fish here - need +%d more skill (lure or gear).", diff),
				r = 0.95, g = 0.35, b = 0.35,
			})
		elseif req.noMiss and skill.total < req.noMiss then
			local diff = req.noMiss - skill.total
			mainFrame.mySkillVal:SetTextColor(Theme.WARNING[1], Theme.WARNING[2], Theme.WARNING[3], 1)
			table.insert(tip, {
				text = string.format("Fishable, but fish can escape - need +%d skill for 0 misses.", diff),
				r = 0.98, g = 0.76, b = 0.25,
			})
		elseif req.noMiss and skill.total >= req.noMiss then
			mainFrame.mySkillVal:SetTextColor(Theme.SUCCESS[1], Theme.SUCCESS[2], Theme.SUCCESS[3], 1)
			table.insert(tip, {
				text = "Guaranteed catch rate - no fish will get away!",
				r = 0.25, g = 0.88, b = 0.55,
			})
		else
			mainFrame.mySkillVal:SetTextColor(Theme.TEXT_PRIMARY[1], Theme.TEXT_PRIMARY[2], Theme.TEXT_PRIMARY[3], 1)
			table.insert(tip, {
				text = "Zone skill thresholds not yet mapped - FishTab learns bounds as you cast.",
				r = 0.75, g = 0.75, b = 0.75,
			})
		end
		if hasLuremaster then
			local rankStr = string.format("%d/%d", lmInfo.rank or 1, lmInfo.maxRank or 1)
			if hasLure then
				table.insert(tip, {
					text = string.format("Luremaster (%s): Active - bonus catches enabled!", rankStr),
					r = 0.25, g = 0.90, b = 0.55,
				})
			else
				table.insert(tip, {
					text = string.format("Luremaster (%s): Apply a lure to activate bonus catches!", rankStr),
					r = 0.98, g = 0.76, b = 0.25,
				})
			end
		end
	end
	mainFrame.skillCard.tooltipLines = tip

	-- 3. Active Lure Strip or Lure Reminder (with clickable bag lure buttons + Luremaster check)
	mainFrame._hadLure = hasLure
	local targetLureSkill = req.noMiss or req.min
	local belowNoMiss = (targetLureSkill ~= nil) and (skill.total < targetLureSkill)
	local luremasterOnly = (not belowNoMiss) and hasLuremaster
	local needLureWarning = (not hasLure)
		and s.lureReminder
		and NS:IsFishingRodEquipped()
		and skill.learned
		and (belowNoMiss or hasLuremaster)

	local function HideAllLureButtons()
		for i = 1, MAX_LURE_BUTTONS do
			local b = secureLureButtons[i]
			if b then
				b:SetAttribute("macrotext", "")
				b:Hide()
			end
		end
	end

	local anchorBelowSkill = mainFrame.skillCard
	local topHeight = 26 + 6 + 42 + 5 + 44 -- title + gap + locBanner + gap + skillCard = 123

	-- 2b. Skill-Up Progress Bar (only counts successful catches; auto-hides at 300/300)
	local su = NS:GetSkillUpProgress()
	if su and su.learned and not su.maxed then
		mainFrame.skillUpBar:ClearAllPoints()
		mainFrame.skillUpBar:SetPoint("TOPLEFT", anchorBelowSkill, "BOTTOMLEFT", 0, -4)
		mainFrame.skillUpBar:SetPoint("TOPRIGHT", anchorBelowSkill, "BOTTOMRIGHT", 0, -4)
		local barInnerW = FRAME_WIDTH - 14
		if su.capped then
			mainFrame.skillUpBar.fill:SetWidth(barInnerW)
			mainFrame.skillUpBar.fill:SetVertexColor(Theme.WARNING[1], Theme.WARNING[2], Theme.WARNING[3], 0.22)
			mainFrame.skillUpBar.text:SetTextColor(Theme.WARNING[1], Theme.WARNING[2], Theme.WARNING[3], 1)
			mainFrame.skillUpBar.text:SetText(string.format("Skill Capped (%d/%d) - Visit Trainer", su.base, su.maxRank))
			mainFrame.skillUpBar.tooltipLines = {
				{ text = "Fishing Skill Capped", r = 0.98, g = 0.76, b = 0.25 },
				{ text = string.format("Current base skill: %d / %d.", su.base, su.maxRank) },
				{ text = "Visit a Fishing Trainer (or complete the Artisan Fishing quest at 225) before catching more fish to gain skill.", r = 0.85, g = 0.85, b = 0.85 },
			}
		else
			local ratio = math.min(1, (su.catches or 0) / math.max(1, su.expected or 1))
			mainFrame.skillUpBar.fill:SetWidth(math.max(1, math.floor(barInnerW * ratio)))
			if su.catches >= su.expected then
				mainFrame.skillUpBar.fill:SetVertexColor(Theme.SUCCESS[1], Theme.SUCCESS[2], Theme.SUCCESS[3], 0.26)
				mainFrame.skillUpBar.text:SetTextColor(Theme.SUCCESS[1], Theme.SUCCESS[2], Theme.SUCCESS[3], 1)
			else
				mainFrame.skillUpBar.fill:SetVertexColor(Theme.ACCENT[1], Theme.ACCENT[2], Theme.ACCENT[3], 0.20)
				mainFrame.skillUpBar.text:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3], 1)
			end
			mainFrame.skillUpBar.text:SetText(string.format("Next Skill: %d / ~%d catches", su.catches, su.expected))
			mainFrame.skillUpBar.tooltipLines = {
				{ text = "Fishing Skill-Up Progress", r = 1, g = 0.82, b = 0 },
				{ text = string.format("Base Fishing: %d / %d", su.base, su.maxRank) },
				{ text = string.format("Successful catches since last skill-up: %d", su.catches) },
				{ text = string.format("Expected at this skill tier: ~%d catches (~%d%% per catch)", su.expected, su.chancePct), r = 0.65, g = 0.90, b = 0.75 },
				{ text = "Only successful catches count (getaways & canceled casts are excluded).", r = 0.70, g = 0.70, b = 0.70 },
			}
		end
		mainFrame.skillUpBar:Show()
		anchorBelowSkill = mainFrame.skillUpBar
		topHeight = topHeight + 4 + 16
	else
		mainFrame.skillUpBar:Hide()
	end

	if hasLure then
		HideAllLureButtons()
		mainFrame.lureBar:SetHeight(18)
		mainFrame.lureBar:ClearAllPoints()
		mainFrame.lureBar:SetPoint("TOPLEFT", anchorBelowSkill, "BOTTOMLEFT", 0, -4)
		mainFrame.lureBar:SetPoint("TOPRIGHT", anchorBelowSkill, "BOTTOMRIGHT", 0, -4)
		mainFrame.lureBar.bg:SetVertexColor(Theme.ACCENT_SOFT[1], Theme.ACCENT_SOFT[2], Theme.ACCENT_SOFT[3], Theme.ACCENT_SOFT[4])
		mainFrame.lureBar.text:ClearAllPoints()
		mainFrame.lureBar.text:SetPoint("CENTER", mainFrame.lureBar, "CENTER", 0, 0)
		mainFrame.lureBar.text:SetJustifyH("CENTER")
		mainFrame.lureBar.text:SetTextColor(Theme.GOLD[1], Theme.GOLD[2], Theme.GOLD[3], 1)
		local lmSuffix = hasLuremaster and " · Luremaster" or ""
		mainFrame.lureBar.text:SetText("Lure Active: " .. FormatDuration(lureRem) .. lmSuffix)
		mainFrame.lureBar:Show()
		anchorBelowSkill = mainFrame.lureBar
		topHeight = topHeight + 4 + 18
	elseif needLureWarning then
		local diff = belowNoMiss and (targetLureSkill - skill.total) or 0
		local okLures, bagLures = pcall(NS.GetAvailableBagLures, NS, skill.total, belowNoMiss and targetLureSkill or nil)
		if not okLures or type(bagLures) ~= "table" then
			bagLures = {}
		end
		local shownLures = math.min(MAX_LURE_BUTTONS, #bagLures)

		mainFrame.lureBar:ClearAllPoints()
		mainFrame.lureBar:SetPoint("TOPLEFT", anchorBelowSkill, "BOTTOMLEFT", 0, -4)
		mainFrame.lureBar:SetPoint("TOPRIGHT", anchorBelowSkill, "BOTTOMRIGHT", 0, -4)
		mainFrame.lureBar.bg:SetVertexColor(Theme.BG_CARD[1], Theme.BG_CARD[2], Theme.BG_CARD[3], 0.95)
		mainFrame.lureBar.text:SetTextColor(Theme.WARNING[1], Theme.WARNING[2], Theme.WARNING[3], 1)

		if shownLures > 0 then
			mainFrame.lureBar:SetHeight(28)
			-- Clear text anchor first and anchor strictly to lureBar (never to secureLureButtons) to avoid anchor-family cycles
			local textRightPad = -(shownLures * 25 + 8)
			mainFrame.lureBar.text:ClearAllPoints()
			mainFrame.lureBar.text:SetPoint("LEFT", mainFrame.lureBar, "LEFT", 7, 0)
			mainFrame.lureBar.text:SetPoint("RIGHT", mainFrame.lureBar, "RIGHT", textRightPad, 0)
			mainFrame.lureBar.text:SetJustifyH("LEFT")
			if luremasterOnly then
				mainFrame.lureBar.text:SetText("No Lure (Luremaster):")
			else
				mainFrame.lureBar.text:SetText(string.format("No Lure (+%d needed):", diff))
			end

			for i = 1, MAX_LURE_BUTTONS do
				local btn = secureLureButtons[i]
				local lure = (i <= shownLures) and bagLures[i] or nil
				if btn and lure then
					lure.curSkill = skill.total
					lure.targetSkill = targetLureSkill
					lure.hasLuremaster = hasLuremaster
					lure.luremasterOnly = luremasterOnly
					lure.isRecommended = (i == 1 and lure.usable)
					btn.lureData = lure

					-- Left-to-right placement inside the right side of lureBar (most appropriate lure leftmost)
					local rightOff = -4 - ((shownLures - i) * 25)
					btn:ClearAllPoints()
					btn:SetPoint("RIGHT", mainFrame.lureBar, "RIGHT", rightOff, 0)
					btn.icon:SetTexture(lure.icon or "Interface\\Icons\\INV_Misc_Food_26")
					btn.bonusText:SetText("+" .. tostring(lure.bonus))
					btn.countText:SetText((lure.count and lure.count > 1) and tostring(lure.count) or "")

					if lure.usable then
						btn:SetAttribute("macrotext", "/use item:" .. tostring(lure.id) .. "\n/use 16")
						btn.icon:SetVertexColor(1, 1, 1, 1)
						if i == 1 and (lure.reachesTarget or luremasterOnly) then
							btn.border:SetColor(Theme.SUCCESS)
							btn.bonusText:SetTextColor(Theme.SUCCESS[1], Theme.SUCCESS[2], Theme.SUCCESS[3], 1)
						elseif i == 1 then
							btn.border:SetColor(Theme.WARNING)
							btn.bonusText:SetTextColor(Theme.WARNING[1], Theme.WARNING[2], Theme.WARNING[3], 1)
						else
							btn.border:SetColor(Theme.BORDER)
							btn.bonusText:SetTextColor(Theme.TEXT_PRIMARY[1], Theme.TEXT_PRIMARY[2], Theme.TEXT_PRIMARY[3], 0.9)
						end
					else
						btn:SetAttribute("macrotext", "")
						btn.icon:SetVertexColor(0.4, 0.4, 0.4, 0.7)
						btn.border:SetColor(Theme.DANGER)
						btn.bonusText:SetTextColor(Theme.DANGER[1], Theme.DANGER[2], Theme.DANGER[3], 0.9)
					end

					btn:Show()
				elseif btn then
					btn:SetAttribute("macrotext", "")
					btn:Hide()
				end
			end

			mainFrame.lureBar:Show()
			anchorBelowSkill = mainFrame.lureBar
			topHeight = topHeight + 4 + 28
		else
			HideAllLureButtons()
			mainFrame.lureBar:SetHeight(18)
			mainFrame.lureBar.text:ClearAllPoints()
			mainFrame.lureBar.text:SetPoint("CENTER", mainFrame.lureBar, "CENTER", 0, 0)
			mainFrame.lureBar.text:SetJustifyH("CENTER")
			if luremasterOnly then
				mainFrame.lureBar.text:SetText("No Lure (Luremaster - none in bags)")
			else
				mainFrame.lureBar.text:SetText(string.format("No Lure (+%d needed - none in bags)", diff))
			end
			mainFrame.lureBar:Show()
			anchorBelowSkill = mainFrame.lureBar
			topHeight = topHeight + 4 + 18
		end
	else
		HideAllLureButtons()
		mainFrame.lureBar:Hide()
	end

	-- 4. Collapsed vs Expanded Body
	mainFrame.collapseBtn.label:SetText(s.collapsed and "+" or "-")
	if s.collapsed then
		mainFrame.body:Hide()
		mainFrame:SetHeight(topHeight + 8)
		return
	end

	mainFrame.body:ClearAllPoints()
	mainFrame.body:SetPoint("TOPLEFT", anchorBelowSkill, "BOTTOMLEFT", 0, -6)
	mainFrame.body:SetPoint("TOPRIGHT", anchorBelowSkill, "BOTTOMRIGHT", 0, -6)
	mainFrame.body:Show()

	-- Scope buttons (Spot vs Zone)
	mainFrame.spotBtn:SetActive(not viewZoneMode)
	mainFrame.zoneBtn:SetActive(viewZoneMode)

	-- Show All/Open/Pool pills only if this spot/zone has recorded Pool catches
	local hasPools = locRecord and (locRecord.totalPool or 0) > 0
	local activeFilter = hasPools and (s.catchFilter or "all") or "all"

	-- Collect & sort catch items for selected filter (respecting Show Grey Junk toggle)
	local itemsMap = nil
	if locRecord then
		if activeFilter == "open" then
			itemsMap = locRecord.openItems
		elseif activeFilter == "pool" then
			itemsMap = locRecord.poolItems
		else
			itemsMap = locRecord.allItems
		end
	end

	local sorted = {}
	local denom = 0
	local showJunk = (s.showJunk ~= false)
	if itemsMap then
		for _, item in pairs(itemsMap) do
			if (item.count or 0) > 0 then
				if item.id and (not item.icon or not item.link) then
					local c = db.itemCache[item.id] or acct.itemCache[item.id]
					if c then
						item.icon = item.icon or c.icon
						item.link = item.link or c.link
						item.quality = item.quality or c.quality
					end
				end
				local q = (item.quality ~= nil) and item.quality or 1
				if showJunk or q > 0 then
					table.insert(sorted, item)
					denom = denom + (item.count or 0)
				end
			end
		end
	end

	if hasPools then
		mainFrame.allBtn:Show()
		mainFrame.openBtn:Show()
		mainFrame.poolBtn:Show()
		mainFrame.allBtn:SetActive(activeFilter == "all")
		mainFrame.openBtn:SetActive(activeFilter == "open")
		mainFrame.poolBtn:SetActive(activeFilter == "pool")
		mainFrame.countSummary:Hide()
	else
		mainFrame.allBtn:Hide()
		mainFrame.openBtn:Hide()
		mainFrame.poolBtn:Hide()
		mainFrame.countSummary:SetText(denom > 0 and (denom .. " caught") or "")
		mainFrame.countSummary:Show()
	end

	table.sort(sorted, function(a, b)
		if (a.count or 0) ~= (b.count or 0) then
			return (a.count or 0) > (b.count or 0)
		end
		return (a.name or "") < (b.name or "")
	end)

	local numRows = #sorted
	local listInnerH
	if numRows == 0 then
		mainFrame.emptyText:Show()
		if hasPools and activeFilter == "open" then
			mainFrame.emptyText:SetText("No open-water catches recorded here.")
		elseif hasPools and activeFilter == "pool" then
			mainFrame.emptyText:SetText("No pool/school catches recorded here.")
		else
			mainFrame.emptyText:SetText("No catches recorded here yet.\nCast your line to start logging!")
		end
		for i = 1, #mainFrame.catchRows do
			mainFrame.catchRows[i]:Hide()
		end
		listInnerH = MIN_LIST_HEIGHT
		mainFrame.listCard:SetHeight(listInnerH + 4)
		mainFrame.scrollBox:UpdateScroll(1)
	else
		mainFrame.emptyText:Hide()
		local visibleCount = math.min(MAX_VISIBLE_ROWS, numRows)
		listInnerH = math.max(ROW_HEIGHT + 4, visibleCount * ROW_HEIGHT)
		mainFrame.listCard:SetHeight(listInnerH + 4)

		local maxRowBarW = FRAME_WIDTH - 24
		for i = 1, math.max(numRows, #mainFrame.catchRows) do
			local item = sorted[i]
			if item then
				local row = EnsureCatchRow(i)
				row.itemData = item
				row.isAlt = (i % 2 == 0)
				row:ClearAllPoints()
				row:SetPoint("TOPLEFT", mainFrame.scrollBox.content, "TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
				row:SetPoint("TOPRIGHT", mainFrame.scrollBox.content, "TOPRIGHT", 0, -(i - 1) * ROW_HEIGHT)

				if row.isAlt then
					row.zebra:SetVertexColor(Theme.BG_ROW_ALT[1], Theme.BG_ROW_ALT[2], Theme.BG_ROW_ALT[3], Theme.BG_ROW_ALT[4])
				else
					row.zebra:SetVertexColor(0, 0, 0, 0)
				end

				local pct = (denom > 0) and ((item.count / denom) * 100) or 0
				row.bar:SetWidth(math.max(2, math.floor(maxRowBarW * (pct / 100))))
				if activeFilter == "pool" then
					row.bar:SetVertexColor(Theme.POOL[1], Theme.POOL[2], Theme.POOL[3], 0.16)
				elseif waterType == "coastal" then
					row.bar:SetVertexColor(Theme.COASTAL[1], Theme.COASTAL[2], Theme.COASTAL[3], 0.16)
				elseif waterType == "inland" then
					row.bar:SetVertexColor(Theme.INLAND[1], Theme.INLAND[2], Theme.INLAND[3], 0.16)
				else
					row.bar:SetVertexColor(Theme.ACCENT[1], Theme.ACCENT[2], Theme.ACCENT[3], 0.14)
				end

				row.icon:SetTexture(item.icon or "Interface\\Icons\\INV_Misc_Fish_02")
				local r, g, b = GetQualityColor(item.quality)
				row.nameText:SetTextColor(r, g, b, 1)
				row.nameText:SetText(item.name or "Unknown")

				row.countText:SetText(tostring(item.count))
				row.pctText:SetText(string.format("%.1f%%", pct))
				row:Show()
			elseif mainFrame.catchRows[i] then
				mainFrame.catchRows[i]:Hide()
			end
		end

		mainFrame.scrollBox:UpdateScroll(numRows * ROW_HEIGHT)
	end

	-- 5. Footer Stats
	local scopePrefix = NS:IsAccountScope() and "Acct · " or ""
	local sessStr = scopePrefix .. "Session: " .. tostring(NS.Session.catches or 0)
	if (NS.Session.getaways or 0) > 0 then
		sessStr = sessStr .. " (" .. NS.Session.getaways .. " missed)"
	end
	mainFrame.sessionText:SetText(sessStr)

	local spotMisses = (locRecord and locRecord.getaways) or 0
	if denom > 0 then
		local speciesLabel = (numRows == 1) and "1 species" or (numRows .. " species")
		if spotMisses > 0 then
			mainFrame.spotTotalText:SetText(speciesLabel .. " · " .. spotMisses .. " missed")
		else
			mainFrame.spotTotalText:SetText(speciesLabel .. " · " .. denom .. " total")
		end
	elseif spotMisses > 0 then
		mainFrame.spotTotalText:SetText(spotMisses .. " missed here")
	else
		mainFrame.spotTotalText:SetText("")
	end

	local bodyH = 20 + 4 + (listInnerH + 4) + 4 + 16
	mainFrame.body:SetHeight(bodyH)
	mainFrame:SetHeight(topHeight + 6 + bodyH + 7)
end

function NS:UpdateVisibility()
	if IsCombatLocked() then
		pendingCombatRefresh = true
		return
	end
	if not mainFrame then
		BuildMainFrame()
	end
	local s = NS:GetSettings()
	local rodEquipped = NS:IsFishingRodEquipped()

	-- Reset temporary close dismissal once the rod is unequipped
	if not rodEquipped then
		dismissedWhileRodEquipped = false
	end

	if inCombat and s.hideInCombat then
		if pickerFrame then pickerFrame:Hide() end
		mainFrame:Hide()
		return
	end

	local shouldShow = manualOverrideOpen or (s.autoShowOnRod and rodEquipped and not dismissedWhileRodEquipped)
	if shouldShow then
		if not mainFrame:IsShown() then
			mainFrame:Show()
		end
		NS:RefreshUI()
	else
		if pickerFrame then pickerFrame:Hide() end
		mainFrame:Hide()
	end
end

function NS:ToggleManualWindow()
	if IsCombatLocked() then
		NS:Print("Cannot toggle FishTab during combat.")
		return
	end
	if not mainFrame then
		BuildMainFrame()
	end
	if mainFrame:IsShown() then
		if NS:IsFishingRodEquipped() then
			dismissedWhileRodEquipped = true
		end
		manualOverrideOpen = false
		settingsOpen = false
		if pickerFrame then pickerFrame:Hide() end
		mainFrame:Hide()
	else
		dismissedWhileRodEquipped = false
		if not NS:IsFishingRodEquipped() then
			manualOverrideOpen = true
		end
		mainFrame:Show()
		NS:RefreshUI()
	end
end

function NS:OpenSettingsView()
	if IsCombatLocked() then
		NS:Print("Cannot open FishTab settings during combat.")
		return
	end
	if not mainFrame then
		BuildMainFrame()
	end
	dismissedWhileRodEquipped = false
	if not NS:IsFishingRodEquipped() then
		manualOverrideOpen = true
	end
	settingsOpen = true
	mainFrame:Show()
	NS:RefreshUI()
end

function NS:RebuildUI()
	if IsCombatLocked() then
		pendingCombatRefresh = true
		return
	end
	local wasShown = mainFrame and mainFrame:IsShown()
	for i = 1, MAX_LURE_BUTTONS do
		if secureLureButtons[i] then
			secureLureButtons[i]:Hide()
			secureLureButtons[i]:SetParent(UIParent)
		end
	end
	if pickerFrame then
		pickerFrame:Hide()
		pickerFrame:SetParent(nil)
		pickerFrame = nil
	end
	if mainFrame then
		mainFrame:Hide()
		mainFrame:SetParent(nil)
		mainFrame = nil
	end
	BuildMainFrame()
	if wasShown then
		mainFrame:Show()
		NS:RefreshUI()
	else
		NS:UpdateVisibility()
	end
end

-- Wire callbacks from Core & Tracker
NS:On("DB_READY", function()
	if not mainFrame then
		BuildMainFrame()
	end
	NS:UpdateVisibility()
end)

NS:On("EQUIPMENT_UPDATED", function()
	-- If player equips a rod, snap back to live location tracking
	if NS:IsFishingRodEquipped() then
		browseLocationKey = nil
		manualOverrideOpen = false
	end
	NS:UpdateVisibility()
end)

NS:On("LOCATION_UPDATED", function()
	-- When moving zones/subzones with a rod equipped, follow the player's live spot automatically
	if NS:IsFishingRodEquipped() then
		browseLocationKey = nil
	end
	if mainFrame and mainFrame:IsShown() then
		NS:RefreshUI()
	end
end)

NS:On("SKILL_UPDATED", function()
	if mainFrame and mainFrame:IsShown() then
		NS:RefreshUI()
	end
end)

NS:On("BAGS_UPDATED", function()
	if mainFrame and mainFrame:IsShown() and not settingsOpen then
		NS:RefreshUI()
	end
end)

NS:On("LEDGER_UPDATED", function()
	-- Snap back to live spot when actively catching fish
	if NS:IsFishingRodEquipped() then
		browseLocationKey = nil
	end
	if mainFrame and mainFrame:IsShown() then
		NS:RefreshUI()
	end
end)

NS:On("COMBAT_CHANGED", function(enteringCombat)
	inCombat = enteringCombat and true or false
	if not inCombat and pendingCombatRefresh then
		pendingCombatRefresh = false
	end
	NS:UpdateVisibility()
end)
