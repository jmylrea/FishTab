local addonName, NS = ...
_G[addonName] = NS

NS.Version = "1.0.2"
NS.Name = addonName
NS.Callbacks = {}

-- Native WoW Keybindings menu labels (used by Bindings.xml)
BINDING_HEADER_FISHTAB = "FishTab"
BINDING_NAME_FISHTAB_TOGGLE = "Toggle FishTab Ledger"

-- Session-only runtime stats (resets on reload/logout)
NS.Session = {
	catches = 0,
	pools = 0,
	getaways = 0,
	startedAt = time(),
}

-- Event dispatcher (WoW Forever 16001 safe)
local eventFrame = CreateFrame("Frame")
local listeners = {}

eventFrame:SetScript("OnEvent", function(_, event, ...)
	local list = listeners[event]
	if not list then return end
	for i = 1, #list do
		list[i](event, ...)
	end
end)

function NS:RegisterEvent(event, handler)
	if not listeners[event] then
		listeners[event] = {}
		if not C_EventUtils or C_EventUtils.IsEventValid(event) then
			eventFrame:RegisterEvent(event)
		end
	end
	table.insert(listeners[event], handler)
end

function NS:Fire(eventName, ...)
	local list = NS.Callbacks[eventName]
	if not list then return end
	for i = 1, #list do
		list[i](...)
	end
end

function NS:On(eventName, fn)
	NS.Callbacks[eventName] = NS.Callbacks[eventName] or {}
	table.insert(NS.Callbacks[eventName], fn)
end

function NS:Print(msg)
	if DEFAULT_CHAT_FRAME then
		DEFAULT_CHAT_FRAME:AddMessage("|cffffd100FishTab:|r " .. tostring(msg))
	end
end

-- WoW Forever-safe character identity helpers
function NS:GetPlayerFullName()
	local firstName, lastName = UnitName("player")
	if not firstName or firstName == "" or firstName == "Unknown" or firstName == UNKNOWN then
		return nil
	end
	if lastName and lastName ~= "" then
		return firstName .. " " .. lastName
	end
	return firstName
end

function NS:GetCurrentCharKey()
	local guid = UnitGUID and UnitGUID("player")
	if guid and guid ~= "" then
		return guid
	end
	local realm = (GetNormalizedRealmName and GetNormalizedRealmName()) or (GetRealmName and GetRealmName()) or "Realm"
	local name = NS:GetPlayerFullName() or "Player"
	return realm .. ":" .. name
end

local DEFAULT_SETTINGS = {
	theme = "blizzard",         -- "blizzard" or "modern"
	ledgerScope = "character",  -- "character" or "account"
	doubleClickCast = true,     -- double right-click world to cast Fishing (yields to conflicting addons)
	autoShowOnRod = true,       -- show HUD automatically when a fishing pole is equipped
	hideInCombat = true,        -- hide HUD during combat
	showJunk = true,            -- include Poor (grey) quality trash items in catch list & %
	lureReminder = true,        -- show reminder strip when no lure is active & skill < no-miss
	windowScale = 1.0,          -- 0.9, 1.0, or 1.1
	viewScope = "subzone",      -- "subzone" (this spot) or "zone" (entire zone)
	catchFilter = "all",        -- "all" (All), "open" (Open Water), "pool" (Schools/Pools)
	collapsed = false,          -- collapse catch list into compact skill bar
	point = nil,                -- { point, relPoint, x, y }
}

local function CopyLocationTable(src)
	if type(src) ~= "table" then return {} end
	local out = {}
	for locKey, loc in pairs(src) do
		if type(loc) == "table" then
			local c = {}
			for k, v in pairs(loc) do
				if type(v) == "table" then
					local sub = {}
					for sk, sv in pairs(v) do
						if type(sv) == "table" then
							local itemCopy = {}
							for ik, iv in pairs(sv) do itemCopy[ik] = iv end
							sub[sk] = itemCopy
						else
							sub[sk] = sv
						end
					end
					c[k] = sub
				else
					c[k] = v
				end
			end
			out[locKey] = c
		end
	end
	return out
end

function NS:EnsureAccountDB()
	if type(FishTabDB) ~= "table" then
		FishTabDB = {}
	end
	FishTabDB.version = FishTabDB.version or 1
	if type(FishTabDB.characters) ~= "table" then
		FishTabDB.characters = {}
	end
	if type(FishTabDB.zoneBounds) ~= "table" then
		FishTabDB.zoneBounds = {}
	end
	if type(FishTabDB.itemCache) ~= "table" then
		FishTabDB.itemCache = {}
	end
	if type(FishTabDB.accountDefaults) ~= "table" then
		FishTabDB.accountDefaults = {}
	end
	return FishTabDB
end

function NS:EnsureDB()
	local acct = NS:EnsureAccountDB()
	if type(FishTabCharDB) ~= "table" then
		FishTabCharDB = {}
	end
	FishTabCharDB.version = FishTabCharDB.version or 1
	if type(FishTabCharDB.settings) ~= "table" then
		FishTabCharDB.settings = {}
	end
	for k, v in pairs(DEFAULT_SETTINGS) do
		if FishTabCharDB.settings[k] == nil then
			if acct.accountDefaults[k] ~= nil and (k == "theme" or k == "ledgerScope" or k == "doubleClickCast") then
				FishTabCharDB.settings[k] = acct.accountDefaults[k]
			else
				FishTabCharDB.settings[k] = v
			end
		end
	end
	if type(FishTabCharDB.locations) ~= "table" then
		FishTabCharDB.locations = {}
	end
	if type(FishTabCharDB.zoneBounds) ~= "table" then
		FishTabCharDB.zoneBounds = {}
	end
	if type(FishTabCharDB.itemCache) ~= "table" then
		FishTabCharDB.itemCache = {}
	end
	if type(FishTabCharDB.skillUp) ~= "table" then
		FishTabCharDB.skillUp = { catches = 0, lastBase = 0 }
	end
	return FishTabCharDB
end

-- Mirror current character's per-char ledger into FishTabDB.characters[charKey] for Account-Wide aggregation
function NS:SyncCharacterToAccount()
	local charDB = NS:EnsureDB()
	local acctDB = NS:EnsureAccountDB()
	local charKey = NS:GetCurrentCharKey()
	if not charKey then return end

	local entry = acctDB.characters[charKey]
	if not entry then
		entry = {}
		acctDB.characters[charKey] = entry
	end
	entry.name = NS:GetPlayerFullName() or entry.name or "Character"
	entry.realm = (GetRealmName and GetRealmName()) or entry.realm or ""
	entry.updatedAt = time()

	-- If character had history in FishTabCharDB (from v1.0 before FishTabDB existed), or updated catches, keep synced
	local hasCharLocs = next(charDB.locations) ~= nil
	if hasCharLocs or not entry.locations then
		entry.locations = CopyLocationTable(charDB.locations)
	elseif entry.locations and not hasCharLocs then
		-- Restore from account snapshot if per-char table was empty
		charDB.locations = CopyLocationTable(entry.locations)
	end

	for k, v in pairs(charDB.zoneBounds) do
		if not acctDB.zoneBounds[k] then
			acctDB.zoneBounds[k] = v
		end
	end
	for k, v in pairs(charDB.itemCache) do
		if not acctDB.itemCache[k] then
			acctDB.itemCache[k] = v
		end
	end
end

function NS:GetRecordedCharacterCount()
	local acctDB = NS:EnsureAccountDB()
	local count = 0
	for _, entry in pairs(acctDB.characters) do
		if entry and entry.locations and next(entry.locations) ~= nil then
			count = count + 1
		end
	end
	return math.max(1, count)
end

function NS:GetSettings()
	local db = NS:EnsureDB()
	return db.settings
end

function NS:IsAccountScope()
	return NS:GetSettings().ledgerScope == "account"
end

NS:RegisterEvent("ADDON_LOADED", function(_, loadedName)
	if loadedName ~= addonName then return end
	local db = NS:EnsureDB()
	NS:EnsureAccountDB()
	if NS.SanitizeSavedLedger then
		NS:SanitizeSavedLedger()
	end
	NS:SyncCharacterToAccount()
	if NS.ApplyTheme then
		NS:ApplyTheme(db.settings.theme)
	end
	NS:Fire("DB_READY")
end)

NS:RegisterEvent("PLAYER_LOGOUT", function()
	NS:SyncCharacterToAccount()
end)

-- Slash commands: /fishtab or /ft
local pendingClearKey = nil

SLASH_FISHTAB1 = "/fishtab"
SLASH_FISHTAB2 = "/ft"
SlashCmdList["FISHTAB"] = function(raw)
	local msg = (raw or ""):gsub("^%s+", ""):gsub("%s+$", "")
	local cmd, rawRest = msg:match("^(%S+)%s*(.*)$")
	cmd = (cmd or ""):lower()
	local rest = (rawRest or ""):lower()

	if cmd == "" or cmd == "toggle" or cmd == "show" then
		if NS.ToggleManualWindow then
			NS:ToggleManualWindow()
		end
	elseif cmd == "settings" or cmd == "config" or cmd == "options" then
		if NS.OpenSettingsView then
			NS:OpenSettingsView()
		end
	elseif cmd == "theme" then
		local s = NS:GetSettings()
		s.theme = (s.theme == "blizzard") and "modern" or "blizzard"
		NS:EnsureAccountDB().accountDefaults.theme = s.theme
		NS:ApplyTheme(s.theme)
		if NS.RebuildUI then
			NS:RebuildUI()
		end
		NS:Print("Theme switched to |cffffd100" .. s.theme .. "|r.")
	elseif cmd == "scope" or cmd == "account" then
		local s = NS:GetSettings()
		s.ledgerScope = (s.ledgerScope == "account") and "character" or "account"
		NS:EnsureAccountDB().accountDefaults.ledgerScope = s.ledgerScope
		NS:Print("Ledger scope set to |cffffd100" .. (s.ledgerScope == "account" and "Account-Wide" or "Character") .. "|r.")
		NS:Fire("LEDGER_UPDATED")
	elseif cmd == "auto" then
		local s = NS:GetSettings()
		s.autoShowOnRod = not s.autoShowOnRod
		NS:Print("Auto-show on fishing rod equipped: " .. (s.autoShowOnRod and "|cff33d68aEnabled|r" or "|cffeb4f4fDisabled|r"))
		if NS.UpdateVisibility then
			NS:UpdateVisibility()
		end
	elseif cmd == "cast" or cmd == "easycast" or cmd == "doubleclick" then
		local s = NS:GetSettings()
		s.doubleClickCast = not s.doubleClickCast
		NS:EnsureAccountDB().accountDefaults.doubleClickCast = s.doubleClickCast
		if not s.doubleClickCast and NS.ClearEasyCastOverride then
			NS:ClearEasyCastOverride()
		end
		local conflict = NS.GetConflictingCastAddon and NS:GetConflictingCastAddon()
		if s.doubleClickCast and conflict then
			NS:Print("Double right-click cast enabled, but yielding to |cffffd100" .. conflict .. "|r.")
		else
			NS:Print("Double right-click casting: " .. (s.doubleClickCast and "|cff33d68aEnabled|r" or "|cffeb4f4fDisabled|r"))
		end
		if NS.RefreshUI then
			NS:RefreshUI()
		end
	elseif cmd == "reset" or cmd == "resetpos" then
		local s = NS:GetSettings()
		s.point = nil
		if NS.ResetWindowPosition then
			NS:ResetWindowPosition()
		end
		NS:Print("Window position reset.")
	elseif cmd == "remove" then
		if not rawRest or rawRest == "" then
			NS:Print("Usage: |cffffd100/ft remove <item name>|r")
			return
		end
		if NS.RemoveItemFromLedger then
			local removedCount, spotCount = NS:RemoveItemFromLedger(rawRest)
			if removedCount > 0 then
				NS:Print(string.format("Removed %d |cffffd100%s|r across %d %s.", removedCount, rawRest, spotCount, spotCount == 1 and "location" or "locations"))
				NS:Fire("LEDGER_UPDATED")
			else
				NS:Print("No recorded entries matching |cffffd100" .. rawRest .. "|r were found.")
			end
		end
	elseif cmd == "clear" then
		local key, label = nil, nil
		if NS.GetActiveViewLocationKey then
			key, label = NS:GetActiveViewLocationKey()
		end
		if not key then
			NS:Print("No active location selected to clear.")
			return
		end
		local activeLocs = NS.GetActiveLocations and NS:GetActiveLocations() or NS:EnsureDB().locations
		if not activeLocs[key] then
			NS:Print("No recorded catches for " .. (label or key) .. ".")
			return
		end
		if rest == "confirm" and pendingClearKey == key then
			if NS.ClearLocationKey then
				NS:ClearLocationKey(key)
			end
			pendingClearKey = nil
			NS:Print("Cleared catch history for |cffffd100" .. (label or key) .. "|r.")
			NS:Fire("LEDGER_UPDATED")
		else
			pendingClearKey = key
			local scopeNote = NS:IsAccountScope() and " (across Account-Wide ledger)" or " (for this character)"
			NS:Print("Type |cffffd100/ft clear confirm|r to delete catches for |cffffd100" .. (label or key) .. "|r" .. scopeNote .. ".")
		end
	else
		NS:Print("Commands:")
		NS:Print("  |cffffd100/ft|r — Toggle ledger window (works with or without rod)")
		NS:Print("  |cffffd100/ft settings|r — Open FishTab settings")
		NS:Print("  |cffffd100/ft cast|r — Toggle double right-click fishing cast")
		NS:Print("  |cffffd100/ft scope|r — Switch between Character & Account-Wide ledger")
		NS:Print("  |cffffd100/ft theme|r — Switch between Blizzard Classic & Modern Dark theme")
		NS:Print("  |cffffd100/ft resetpos|r — Reset window position")
		NS:Print("  |cffffd100/ft remove <name>|r — Remove a specific item from your ledger")
		NS:Print("  |cffffd100/ft clear|r — Clear catch history for currently viewed spot")
	end
end
