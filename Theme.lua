local _, NS = ...

-- Dual Theme Palettes matching AltTab (Blizzard Classic & Modern Dark)
NS.Themes = {
	modern = {
		BG_MAIN       = { 0.067, 0.075, 0.094, 0.96 },
		BG_HEADER     = { 0.082, 0.094, 0.118, 0.98 },
		BG_SUBHEADER  = { 0.055, 0.063, 0.080, 0.95 },
		BG_CARD       = { 0.098, 0.110, 0.137, 0.94 },
		BG_ROW_ALT    = { 0.082, 0.094, 0.118, 0.65 },
		BG_ROW_HOVER  = { 0.137, 0.165, 0.208, 0.85 },

		BORDER        = { 0.173, 0.196, 0.243, 0.92 },
		BORDER_SUBTLE = { 0.125, 0.145, 0.184, 0.70 },

		ACCENT        = { 0.000, 0.851, 0.608, 1.00 },
		ACCENT_SOFT   = { 0.000, 0.851, 0.608, 0.18 },
		ACCENT_HEX    = "00d99b",

		TEXT_PRIMARY  = { 0.941, 0.953, 0.973, 1.00 },
		TEXT_MUTED    = { 0.620, 0.667, 0.745, 1.00 },
		TEXT_DIM      = { 0.430, 0.475, 0.545, 1.00 },

		GOLD          = { 1.000, 0.843, 0.250, 1.00 },
		SUCCESS       = { 0.200, 0.839, 0.541, 1.00 },
		WARNING       = { 0.961, 0.733, 0.255, 1.00 },
		DANGER        = { 0.922, 0.310, 0.310, 1.00 },

		COASTAL       = { 0.310, 0.760, 0.980, 1.00 },
		COASTAL_BG    = { 0.100, 0.310, 0.470, 0.45 },
		INLAND        = { 0.290, 0.860, 0.620, 1.00 },
		INLAND_BG     = { 0.100, 0.350, 0.250, 0.45 },
		POOL          = { 0.780, 0.580, 0.980, 1.00 },

		FONT          = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",
	},
	blizzard = {
		BG_MAIN       = { 0.095, 0.085, 0.075, 0.95 },
		BG_HEADER     = { 0.135, 0.115, 0.094, 0.97 },
		BG_SUBHEADER  = { 0.072, 0.064, 0.055, 0.95 },
		BG_CARD       = { 0.080, 0.072, 0.062, 0.92 },
		BG_ROW_ALT    = { 0.135, 0.118, 0.098, 0.60 },
		BG_ROW_HOVER  = { 0.280, 0.215, 0.110, 0.65 },

		BORDER        = { 0.480, 0.390, 0.230, 0.92 },
		BORDER_SUBTLE = { 0.300, 0.245, 0.155, 0.75 },

		ACCENT        = { 1.000, 0.820, 0.000, 1.00 },
		ACCENT_SOFT   = { 0.460, 0.090, 0.070, 0.72 },
		ACCENT_HEX    = "ffd100",

		TEXT_PRIMARY  = { 1.000, 0.960, 0.860, 1.00 },
		TEXT_MUTED    = { 0.780, 0.720, 0.580, 1.00 },
		TEXT_DIM      = { 0.550, 0.500, 0.410, 1.00 },

		GOLD          = { 1.000, 0.820, 0.000, 1.00 },
		SUCCESS       = { 0.240, 0.860, 0.520, 1.00 },
		WARNING       = { 0.980, 0.750, 0.240, 1.00 },
		DANGER        = { 0.940, 0.330, 0.310, 1.00 },

		COASTAL       = { 0.360, 0.780, 0.980, 1.00 },
		COASTAL_BG    = { 0.110, 0.300, 0.450, 0.52 },
		INLAND        = { 0.340, 0.870, 0.600, 1.00 },
		INLAND_BG     = { 0.110, 0.340, 0.230, 0.52 },
		POOL          = { 0.800, 0.600, 0.980, 1.00 },

		FONT          = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",
	},
}

local Theme = {}
NS.Theme = Theme
NS.ActiveThemeKey = "blizzard"

function NS:ApplyTheme(key)
	local src = NS.Themes[key] or NS.Themes.blizzard
	NS.ActiveThemeKey = NS.Themes[key] and key or "blizzard"
	for k, v in pairs(src) do
		Theme[k] = v
	end
end

NS:ApplyTheme("blizzard")

local WHITE_TEX = "Interface\\Buttons\\WHITE8x8"

function NS:ApplySolidBG(frame, color, layer, sublevel)
	local tex = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sublevel or 0)
	tex:SetAllPoints(frame)
	tex:SetTexture(WHITE_TEX)
	tex:SetVertexColor(color[1], color[2], color[3], color[4] or 1)
	return tex
end

function NS:ApplyBorder(frame, color, thickness)
	color = color or Theme.BORDER
	thickness = thickness or 1
	local borders = {}

	local top = frame:CreateTexture(nil, "BORDER")
	top:SetTexture(WHITE_TEX)
	top:SetVertexColor(color[1], color[2], color[3], color[4] or 1)
	top:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
	top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
	top:SetHeight(thickness)

	local bottom = frame:CreateTexture(nil, "BORDER")
	bottom:SetTexture(WHITE_TEX)
	bottom:SetVertexColor(color[1], color[2], color[3], color[4] or 1)
	bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
	bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
	bottom:SetHeight(thickness)

	local left = frame:CreateTexture(nil, "BORDER")
	left:SetTexture(WHITE_TEX)
	left:SetVertexColor(color[1], color[2], color[3], color[4] or 1)
	left:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
	left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
	left:SetWidth(thickness)

	local right = frame:CreateTexture(nil, "BORDER")
	right:SetTexture(WHITE_TEX)
	right:SetVertexColor(color[1], color[2], color[3], color[4] or 1)
	right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
	right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
	right:SetWidth(thickness)

	borders.edges = { top, bottom, left, right }
	function borders:SetColor(c)
		for i = 1, 4 do
			borders.edges[i]:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
		end
	end

	return borders
end

function NS:CreateText(parent, size, color, justifyH)
	local fs = parent:CreateFontString(nil, "OVERLAY")
	fs:SetFont(Theme.FONT, size or 12, "")
	local c = color or Theme.TEXT_PRIMARY
	fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
	if justifyH then fs:SetJustifyH(justifyH) end
	fs:SetWordWrap(false)
	return fs
end

function NS:CreatePillButton(parent, text, width, height, onClick)
	local btn = CreateFrame("Button", nil, parent)
	btn:SetSize(width or 70, height or 20)
	btn.bg = NS:ApplySolidBG(btn, Theme.BG_CARD)
	btn.border = NS:ApplyBorder(btn, Theme.BORDER_SUBTLE)
	btn.label = NS:CreateText(btn, 10, Theme.TEXT_MUTED, "CENTER")
	btn.label:SetPoint("CENTER", 0, 0)
	btn.label:SetText(text or "")

	function btn:SetActive(active)
		self.isActive = active
		if active then
			self.bg:SetVertexColor(Theme.ACCENT_SOFT[1], Theme.ACCENT_SOFT[2], Theme.ACCENT_SOFT[3], Theme.ACCENT_SOFT[4])
			self.border:SetColor(Theme.ACCENT)
			self.label:SetTextColor(Theme.TEXT_PRIMARY[1], Theme.TEXT_PRIMARY[2], Theme.TEXT_PRIMARY[3], 1)
		else
			self.bg:SetVertexColor(Theme.BG_CARD[1], Theme.BG_CARD[2], Theme.BG_CARD[3], Theme.BG_CARD[4])
			self.border:SetColor(Theme.BORDER_SUBTLE)
			self.label:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3], 1)
		end
	end

	btn:SetScript("OnEnter", function(self)
		if not self.isActive then
			self.bg:SetVertexColor(Theme.BG_ROW_HOVER[1], Theme.BG_ROW_HOVER[2], Theme.BG_ROW_HOVER[3], Theme.BG_ROW_HOVER[4])
			self.label:SetTextColor(Theme.TEXT_PRIMARY[1], Theme.TEXT_PRIMARY[2], Theme.TEXT_PRIMARY[3], 1)
		end
		if self.tooltipText then
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:AddLine(self.tooltipText, 1, 0.82, 0, true)
			if self.tooltipSub then
				GameTooltip:AddLine(self.tooltipSub, 0.8, 0.8, 0.8, true)
			end
			GameTooltip:Show()
		end
	end)
	btn:SetScript("OnLeave", function(self)
		self:SetActive(self.isActive)
		if self.tooltipText then
			GameTooltip:Hide()
		end
	end)
	if onClick then
		btn:SetScript("OnClick", onClick)
	end
	return btn
end

function NS:CreateScrollContainer(parent)
	local container = CreateFrame("Frame", nil, parent)
	local scroll = CreateFrame("ScrollFrame", nil, container)
	scroll:SetPoint("TOPLEFT", container, "TOPLEFT", 0, 0)
	scroll:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -8, 0)
	scroll:EnableMouseWheel(true)

	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(1, 1)
	scroll:SetScrollChild(content)

	local vTrack = CreateFrame("Frame", nil, container)
	vTrack:SetPoint("TOPRIGHT", container, "TOPRIGHT", -1, -2)
	vTrack:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -1, 2)
	vTrack:SetWidth(5)
	NS:ApplySolidBG(vTrack, { 0.04, 0.04, 0.05, 0.80 })

	local vThumb = CreateFrame("Button", nil, vTrack)
	vThumb:SetWidth(5)
	vThumb:SetHeight(32)
	vThumb:SetPoint("TOP", vTrack, "TOP", 0, 0)
	vThumb.tex = NS:ApplySolidBG(vThumb, Theme.BORDER)

	local function UpdateThumb()
		local scrollH = math.max(1, scroll:GetHeight())
		local maxV = math.max(0, content:GetHeight() - scrollH)
		local curV = math.max(0, math.min(maxV, scroll:GetVerticalScroll()))
		scroll:SetVerticalScroll(curV)
		if maxV <= 1 then
			vTrack:Hide()
		else
			vTrack:Show()
			local trackH = math.max(1, vTrack:GetHeight())
			local thumbH = math.max(20, math.floor(trackH * (scrollH / math.max(1, content:GetHeight()))))
			vThumb:SetHeight(thumbH)
			local offset = math.floor((trackH - thumbH) * (curV / maxV))
			vThumb:ClearAllPoints()
			vThumb:SetPoint("TOP", vTrack, "TOP", 0, -offset)
		end
	end

	vThumb:SetScript("OnMouseDown", function(self)
		local _, startY = GetCursorPosition()
		local scale = self:GetEffectiveScale()
		local startScroll = scroll:GetVerticalScroll()
		self:SetScript("OnUpdate", function()
			local _, curY = GetCursorPosition()
			local dy = (startY - curY) / scale
			local trackH = math.max(1, vTrack:GetHeight() - vThumb:GetHeight())
			local maxV = math.max(0, content:GetHeight() - scroll:GetHeight())
			scroll:SetVerticalScroll(math.max(0, math.min(maxV, startScroll + (dy / trackH) * maxV)))
			UpdateThumb()
		end)
	end)
	vThumb:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil) end)

	scroll:SetScript("OnMouseWheel", function(self, delta)
		local maxV = math.max(0, content:GetHeight() - self:GetHeight())
		local curV = self:GetVerticalScroll()
		self:SetVerticalScroll(math.max(0, math.min(maxV, curV - delta * 32)))
		UpdateThumb()
	end)

	scroll:SetScript("OnSizeChanged", function(self, w)
		content:SetWidth(math.max(1, w))
		UpdateThumb()
	end)

	container.scroll = scroll
	container.content = content
	function container:UpdateScroll(contentHeight)
		content:SetWidth(math.max(1, scroll:GetWidth()))
		content:SetHeight(math.max(1, contentHeight or 1))
		UpdateThumb()
	end
	function container:ResetScroll()
		scroll:SetVerticalScroll(0)
		UpdateThumb()
	end

	return container
end
