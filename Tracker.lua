local _, NS = ...

local INVSLOT_MAINHAND = 16
local FISHING_SKILL_ID = 356
local WEAPON_CLASS_ID = (Enum and Enum.ItemClass and Enum.ItemClass.Weapon) or 2
local FISHINGPOLE_SUBCLASS_ID = (Enum and Enum.ItemWeaponSubclass and Enum.ItemWeaponSubclass.Fishingpole) or 20
local QUEST_CLASS_ID = (Enum and Enum.ItemClass and Enum.ItemClass.Questitem) or 12

-- Classic & event quest-only fish (including tradeable quest turn-ins like Spotted Sunfish that may lack classID 12)
local KNOWN_QUEST_FISH_IDS = {
	[1467]  = true, -- Spotted Sunfish ("Selling Fish" in Redridge)
	[6717]  = true, -- Gaffer Jack
	[6718]  = true, -- Electropeller
	[7306]  = true, -- Oil Covered Fish
	[16967] = true, -- Feralas Ahi
	[16968] = true, -- Sar'theris Striker
	[16969] = true, -- Savage Coast Blue Sailfin
	[16970] = true, -- Misty Reed Mahi Mahi
	[19803] = true, -- Brownell's Blue Striped Racer
	[19805] = true, -- Dezian Queenfish
	[19806] = true, -- Keefer's Angelfish
	[19807] = true, -- Speckled Tastyfish
	[19975] = true, -- Zulian Mudskunk
}

local KNOWN_QUEST_FISH_NAMES = {
	["spotted sunfish"] = true,
	["gaffer jack"] = true,
	["electropeller"] = true,
	["oil covered fish"] = true,
	["feralas ahi"] = true,
	["sar'theris striker"] = true,
	["savage coast blue sailfin"] = true,
	["misty reed mahi mahi"] = true,
	["brownell's blue striped racer"] = true,
	["dezian queenfish"] = true,
	["keefer's angelfish"] = true,
	["speckled tastyfish"] = true,
	["zulian mudskunk"] = true,
}

local lootRecordedForWindow = false
local lastPoolHoverName = nil
local lastPoolHoverTime = 0
local activeCastPoolName = nil

local isSecret = issecretvalue or function() return false end

-- WoW Forever (16001) C_Item-safe wrappers (global GetItemInfo does not exist in 16001)
local function SafeGetItemInfo(item)
	if not item then return nil end
	if C_Item and C_Item.GetItemInfo then
		return C_Item.GetItemInfo(item)
	elseif type(GetItemInfo) == "function" then
		return GetItemInfo(item)
	end
	return nil
end

local function SafeGetItemInfoInstant(item)
	if not item then return nil end
	if C_Item and C_Item.GetItemInfoInstant then
		return C_Item.GetItemInfoInstant(item)
	elseif type(GetItemInfoInstant) == "function" then
		return GetItemInfoInstant(item)
	end
	return nil
end

local function SafeGetItemName(itemID, fallbackLink)
	if itemID and C_Item and C_Item.GetItemNameByID then
		local n = C_Item.GetItemNameByID(itemID)
		if n and not isSecret(n) and n ~= "" then return n end
	end
	local n = SafeGetItemInfo(fallbackLink or itemID)
	if n and not isSecret(n) and n ~= "" then return n end
	return nil
end

local function SafeGetItemIcon(itemID, fallbackLink)
	if (itemID or fallbackLink) and C_Item and C_Item.GetItemIconByID then
		local ic = C_Item.GetItemIconByID(itemID or fallbackLink)
		if ic then return ic end
	end
	local _, _, _, _, ic = SafeGetItemInfoInstant(itemID or fallbackLink)
	return ic
end

-- Tooltip line reader using native 16001 C_TooltipInfo first, with hidden GameTooltip fallback
local scanTooltip = nil
local function GetScanTooltip()
	if scanTooltip == false then return nil end
	if not scanTooltip then
		local ok, tt = pcall(CreateFrame, "GameTooltip", "FishTabScanTooltip", nil, "GameTooltipTemplate")
		if ok and tt then
			tt:SetOwner(WorldFrame, "ANCHOR_NONE")
			scanTooltip = tt
		else
			scanTooltip = false
			return nil
		end
	end
	return scanTooltip
end

local function ReadTooltipLines(kind, arg1, arg2)
	local lines = {}
	if C_TooltipInfo then
		local ok, data
		if kind == "inventory" and C_TooltipInfo.GetInventoryItem then
			ok, data = pcall(C_TooltipInfo.GetInventoryItem, arg1, arg2)
		elseif kind == "bag" and C_TooltipInfo.GetBagItem then
			ok, data = pcall(C_TooltipInfo.GetBagItem, arg1, arg2)
		elseif kind == "loot" and C_TooltipInfo.GetLootItem then
			ok, data = pcall(C_TooltipInfo.GetLootItem, arg1)
		elseif kind == "hyperlink" and arg1 and C_TooltipInfo.GetHyperlink then
			ok, data = pcall(C_TooltipInfo.GetHyperlink, arg1)
		elseif kind == "itemID" and arg1 and C_TooltipInfo.GetItemByID then
			ok, data = pcall(C_TooltipInfo.GetItemByID, arg1)
		end
		if ok and data and type(data.lines) == "table" then
			for i = 1, #data.lines do
				local txt = data.lines[i] and data.lines[i].leftText
				if txt and not isSecret(txt) and type(txt) == "string" and txt ~= "" then
					table.insert(lines, txt)
				end
			end
			return lines
		end
	end

	local tt = GetScanTooltip()
	if tt then
		tt:ClearLines()
		if kind == "inventory" and tt.SetInventoryItem then
			pcall(tt.SetInventoryItem, tt, arg1, arg2)
		elseif kind == "bag" and tt.SetBagItem then
			pcall(tt.SetBagItem, tt, arg1, arg2)
		elseif kind == "loot" and tt.SetLootSlot then
			pcall(tt.SetLootSlot, tt, arg1)
		elseif (kind == "hyperlink" or kind == "itemID") and arg1 and tt.SetHyperlink then
			local link = (kind == "itemID") and ("item:" .. tostring(arg1)) or arg1
			pcall(tt.SetHyperlink, tt, link)
		end
		for i = 1, tt:NumLines() do
			local fs = _G["FishTabScanTooltipTextLeft" .. i]
			local txt = fs and fs:GetText()
			if txt and not isSecret(txt) and type(txt) == "string" and txt ~= "" then
				table.insert(lines, txt)
			end
		end
	end
	return lines
end

-- Detect if any fishing pole (standard or custom WoW Forever item) is equipped in Main Hand
function NS:IsFishingRodEquipped()
	local itemID = GetInventoryItemID("player", INVSLOT_MAINHAND)
	if not itemID then return false, nil end

	local _, _, itemSubType, _, _, classID, subclassID = SafeGetItemInfoInstant(itemID)
	if classID == WEAPON_CLASS_ID and subclassID == FISHINGPOLE_SUBCLASS_ID then
		return true, itemID
	end
	if type(itemSubType) == "string" and itemSubType:lower():find("fishing") then
		return true, itemID
	end

	local link = GetInventoryItemLink("player", INVSLOT_MAINHAND)
	if link then
		local _, _, _, _, _, _, subType2, _, _, _, _, classID2, subclassID2 = SafeGetItemInfo(link)
		if classID2 == WEAPON_CLASS_ID and subclassID2 == FISHINGPOLE_SUBCLASS_ID then
			return true, itemID
		end
		if type(subType2) == "string" and subType2:lower():find("fishing") then
			return true, itemID
		end
	end

	return false, nil
end

local function IsFishingSkillName(name, skillID)
	if skillID and not isSecret(skillID) and skillID == FISHING_SKILL_ID then return true end
	if not name or isSecret(name) or type(name) ~= "string" or name == "" then return false end
	if PROFESSIONS_FISHING and name == PROFESSIONS_FISHING then return true end
	return name:lower():find("fishing") ~= nil
end

-- Fallback scan of main-hand tooltip if temporary enchant is active but skillModifier reported 0
local function ScanMainHandFishingBonus()
	local lines = ReadTooltipLines("inventory", "player", INVSLOT_MAINHAND)
	local total = 0
	for i = 2, #lines do
		local text = lines[i]
		local b1 = text:match("Fishing%s*%+(%d+)")
		local b2 = not b1 and text:match("%+(%d+)%s*Fishing")
		local val = tonumber(b1 or b2)
		if val then
			total = total + val
		end
	end
	return total
end

-- Returns: { learned = bool, base = number, bonus = number, total = number, maxRank = number }
function NS:GetFishingSkill()
	local learned = false
	local base, bonus, maxRank = 0, 0, 0

	-- 1. Check GetProfessions() (WoW Forever 16001 supports this)
	if type(GetProfessions) == "function" and type(GetProfessionInfo) == "function" then
		local p1, p2, s3, s4, s5, s6 = GetProfessions()
		local slots = { s4, s3, s5, s6, p1, p2 }
		for i = 1, 6 do
			local idx = slots[i]
			if idx then
				local name, _, rank, maxR, _, _, skillLine, modifier = GetProfessionInfo(idx)
				if IsFishingSkillName(name, skillLine) then
					learned = true
					base = rank or 0
					maxRank = maxR or 0
					bonus = modifier or 0
					break
				end
			end
		end
	end

	-- 2. Also check C_SkillInfo / Classic skill lines (captures modifier accurately if GetProfessionInfo omitted it)
	if C_SkillInfo and C_SkillInfo.GetNumSkillLines and C_SkillInfo.GetSkillLineInfo then
		local num = C_SkillInfo.GetNumSkillLines() or 0
		for i = 1, num do
			local info = C_SkillInfo.GetSkillLineInfo(i)
			if info and not info.isHeader and IsFishingSkillName(info.name, info.skillID) then
				learned = true
				if (info.rank or 0) > 0 then base = info.rank end
				if (info.maxRank or 0) > 0 then maxRank = info.maxRank end
				if (info.modifier or 0) ~= 0 then bonus = info.modifier end
				break
			end
		end
	elseif type(GetNumSkillLines) == "function" and type(GetSkillLineInfo) == "function" then
		local num = GetNumSkillLines() or 0
		for i = 1, num do
			local name, isHeader, _, rank, _, modifier, maxR = GetSkillLineInfo(i)
			if not isHeader and IsFishingSkillName(name, nil) then
				learned = true
				if (rank or 0) > 0 then base = rank end
				if (maxR or 0) > 0 then maxRank = maxR end
				if (modifier or 0) ~= 0 then bonus = modifier end
				break
			end
		end
	end

	-- Safety net: if a rod + lure are active and client reported 0 modifier, read tooltip bonus
	if learned and bonus == 0 and NS:IsFishingRodEquipped() then
		local hasEnchant = GetWeaponEnchantInfo and GetWeaponEnchantInfo()
		if hasEnchant then
			local scanned = ScanMainHandFishingBonus()
			if scanned > 0 then
				bonus = scanned
			end
		end
	end

	return {
		learned = learned,
		base = base,
		bonus = bonus,
		total = base + bonus,
		maxRank = maxRank,
	}
end

-- Expected successful catches per skill-up by base Fishing skill (Classic / El's Extreme Anglin' brackets)
local lastSkillUpAt = 0

function NS:GetExpectedCatchesForSkillUp(baseSkill)
	baseSkill = tonumber(baseSkill) or 0
	if baseSkill < 75 then return 1 end
	if baseSkill < 145 then return 2 end
	if baseSkill < 190 then return 3 end
	if baseSkill < 225 then return 4 end
	if baseSkill < 265 then return 5 end
	if baseSkill < 300 then return 6 end
	if baseSkill < 325 then return 7 end
	if baseSkill < 350 then return 8 end
	return 9
end

function NS:SyncSkillUpProgress()
	local db = NS:EnsureDB()
	local su = db.skillUp
	local skill = NS:GetFishingSkill()
	if not skill.learned or skill.base <= 0 then return su end

	if (su.lastBase or 0) <= 0 then
		su.lastBase = skill.base
	elseif skill.base > su.lastBase then
		-- Base Fishing skill increased: reset catches counter for the next point
		su.lastBase = skill.base
		su.catches = 0
		lastSkillUpAt = GetTime()
	elseif skill.base < su.lastBase then
		-- Character unlearned/retrained Fishing
		su.lastBase = skill.base
		su.catches = 0
	end
	return su
end

function NS:RecordSkillUpCatch()
	local db = NS:EnsureDB()
	local su = NS:SyncSkillUpProgress()
	local skill = NS:GetFishingSkill()
	if not skill.learned or skill.base <= 0 then return end
	if skill.maxRank > 0 and skill.base >= skill.maxRank then return end
	-- Guard against event-order jitter if SKILL_LINES_CHANGED fired milliseconds before LOOT_READY
	if (GetTime() - lastSkillUpAt) <= 1.5 then return end

	su.catches = (su.catches or 0) + 1
	su.lastBase = skill.base
end

function NS:GetSkillUpProgress()
	local su = NS:SyncSkillUpProgress()
	local skill = NS:GetFishingSkill()
	local base = skill.base or 0
	local maxRank = skill.maxRank or 0
	local expected = NS:GetExpectedCatchesForSkillUp(base)
	local capped = skill.learned and maxRank > 0 and base >= maxRank
	local maxed = capped and maxRank >= 300
	return {
		learned = skill.learned,
		base = base,
		maxRank = maxRank,
		catches = su.catches or 0,
		expected = expected,
		chancePct = math.floor((100 / expected) + 0.5),
		capped = capped,
		maxed = maxed,
	}
end

-- Returns active lure info on equipped fishing rod: hasLure, remainingSeconds
function NS:GetLureInfo()
	if not NS:IsFishingRodEquipped() or type(GetWeaponEnchantInfo) ~= "function" then
		return false, 0
	end
	local hasMainHandEnchant, mainHandExpiration = GetWeaponEnchantInfo()
	if not hasMainHandEnchant or not mainHandExpiration or mainHandExpiration <= 0 then
		return false, 0
	end
	return true, math.max(0, math.floor(mainHandExpiration / 1000))
end

-- WoW Forever Legacy Talent scanner for "Luremaster" (bonus catches while a lure is active)
local cachedLMNode = nil -- { configID = number, nodeID = number, name = string, maxRank = number }
local liveLuremaster = nil

local function IsLuremasterName(name)
	if not name or isSecret(name) or type(name) ~= "string" or name == "" then return false end
	local lower = name:lower()
	return lower:find("luremaster", 1, true) ~= nil or lower:find("lure master", 1, true) ~= nil
end

function NS:ScanLuremasterTalent()
	local db = NS:EnsureDB()
	local prevRank = (liveLuremaster and liveLuremaster.rank)
		or (type(db.luremaster) == "table" and db.luremaster.rank)
		or 0

	-- Fast O(1) refresh if we already discovered the Luremaster nodeID this session
	if cachedLMNode and C_Traits and C_Traits.GetNodeInfo then
		local ok, nodeInfo = pcall(C_Traits.GetNodeInfo, cachedLMNode.configID, cachedLMNode.nodeID)
		if ok and nodeInfo then
			local rank = nodeInfo.currentRank or nodeInfo.ranksPurchased or 0
			local maxRank = nodeInfo.maxRanks or cachedLMNode.maxRank or 1
			local desc = nil
			local entryID = (nodeInfo.activeEntry and nodeInfo.activeEntry.entryID) or (nodeInfo.entryIDs and nodeInfo.entryIDs[1])
			if entryID and C_Traits.GetTraitDescription then
				local okD, d = pcall(C_Traits.GetTraitDescription, entryID, math.max(1, rank))
				if okD and d and not isSecret(d) and d ~= "" then desc = d end
			end
			liveLuremaster = {
				rank = rank,
				maxRank = maxRank,
				name = cachedLMNode.name or "Luremaster",
				desc = desc,
			}
			db.luremaster = liveLuremaster
			if rank ~= prevRank then
				NS:Fire("SKILL_UPDATED")
			end
			return liveLuremaster
		end
	end

	-- Full scan of C_Traits Generic configs (WoW Forever Legacy Talent trees)
	local scannedAnyNodes = false
	if C_Traits and C_Traits.GetConfigsByType and Enum and Enum.TraitConfigType and Enum.TraitConfigType.Generic then
		local ok, configs = pcall(C_Traits.GetConfigsByType, Enum.TraitConfigType.Generic)
		if ok and configs then
			for _, configID in ipairs(configs) do
				local cfgInfo = C_Traits.GetConfigInfo and C_Traits.GetConfigInfo(configID)
				if cfgInfo and cfgInfo.treeIDs then
					for _, treeID in ipairs(cfgInfo.treeIDs) do
						local treeNodes = C_Traits.GetTreeNodes and C_Traits.GetTreeNodes(treeID)
						if treeNodes and #treeNodes > 0 then
							scannedAnyNodes = true
							for _, nodeID in ipairs(treeNodes) do
								local nodeInfo = C_Traits.GetNodeInfo and C_Traits.GetNodeInfo(configID, nodeID)
								if nodeInfo then
									local entryID = (nodeInfo.activeEntry and nodeInfo.activeEntry.entryID) or (nodeInfo.entryIDs and nodeInfo.entryIDs[1])
									local entryInfo = entryID and C_Traits.GetEntryInfo and C_Traits.GetEntryInfo(configID, entryID)
									local defInfo = entryInfo and entryInfo.definitionID and C_Traits.GetDefinitionInfo and C_Traits.GetDefinitionInfo(entryInfo.definitionID)
									local spellID = defInfo and defInfo.spellID
									local name = (defInfo and defInfo.overrideName)
										or (spellID and C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID))

									if IsLuremasterName(name) then
										local rank = nodeInfo.currentRank or nodeInfo.ranksPurchased or 0
										local maxRank = nodeInfo.maxRanks or 1
										local desc = nil
										if entryID and C_Traits.GetTraitDescription then
											local okD, d = pcall(C_Traits.GetTraitDescription, entryID, math.max(1, rank))
											if okD and d and not isSecret(d) and d ~= "" then desc = d end
										end
										if not desc or desc == "" then
											desc = (defInfo and defInfo.overrideDescription)
												or (spellID and C_Spell and C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(spellID))
										end

										cachedLMNode = {
											configID = configID,
											nodeID = nodeID,
											name = name,
											maxRank = maxRank,
										}
										liveLuremaster = {
											rank = rank,
											maxRank = maxRank,
											name = name,
											desc = desc,
										}
										db.luremaster = liveLuremaster
										if rank ~= prevRank then
											NS:Fire("SKILL_UPDATED")
										end
										return liveLuremaster
									end
								end
							end
						end
					end
				end
			end
		end
	end

	-- If Legacy trees loaded cleanly and Luremaster wasn't present/invested, record 0
	if scannedAnyNodes then
		liveLuremaster = { rank = 0, maxRank = 1, name = "Luremaster" }
		db.luremaster = liveLuremaster
		if prevRank ~= 0 then
			NS:Fire("SKILL_UPDATED")
		end
	end

	return liveLuremaster or db.luremaster or { rank = 0, maxRank = 1, name = "Luremaster" }
end

function NS:GetLuremasterInfo()
	if liveLuremaster then
		return liveLuremaster
	end
	local db = NS:EnsureDB()
	if type(db.luremaster) == "table" then
		return db.luremaster
	end
	return NS:ScanLuremasterTalent()
end

-- Known Classic & Forever fishing lures: bonus, required fishing skill, relative cost tier
local KNOWN_LURES = {
	[6529]  = { bonus = 25,  reqSkill = 1,   costRank = 1, name = "Shiny Bauble" },
	[6530]  = { bonus = 50,  reqSkill = 50,  costRank = 2, name = "Nightcrawlers" },
	[6811]  = { bonus = 50,  reqSkill = 50,  costRank = 3, name = "Aquadynamic Fish Lens" },
	[6532]  = { bonus = 75,  reqSkill = 100, costRank = 4, name = "Bright Baubles" },
	[7307]  = { bonus = 75,  reqSkill = 100, costRank = 5, name = "Flesh Eating Worm" },
	[6533]  = { bonus = 100, reqSkill = 100, costRank = 6, name = "Aquadynamic Fish Attractor" },
	[34861] = { bonus = 100, reqSkill = 100, costRank = 7, name = "Sharpened Fish Hook" },
	[46006] = { bonus = 100, reqSkill = 100, costRank = 8, name = "Glow Worm" },
}

-- Per-session cache for detecting custom WoW Forever lures via tooltip text
local customLureCache = {}

local function DetectLureDefinition(itemID, bagID, slot)
	if not itemID then return nil end
	if KNOWN_LURES[itemID] then
		return KNOWN_LURES[itemID]
	end
	if customLureCache[itemID] ~= nil then
		return customLureCache[itemID] or nil
	end

	-- Only scan consumables / trade goods / misc items once per unique itemID
	local _, _, _, _, _, classID = SafeGetItemInfoInstant(itemID)
	if classID and classID ~= 0 and classID ~= 7 and classID ~= 15 then
		customLureCache[itemID] = false
		return nil
	end

	local lines = (bagID and slot) and ReadTooltipLines("bag", bagID, slot) or ReadTooltipLines("itemID", itemID)
	if #lines <= 1 then
		-- Item tooltip not cached yet; retry on a future scan
		return nil
	end

	local foundBonus = nil
	local reqSkill = 1
	for i = 2, #lines do
		local lower = lines[i]:lower()
		local reqMatch = lower:match("requires fishing %((%d+)%)")
		if reqMatch then
			reqSkill = tonumber(reqMatch) or 1
		end
		if lower:find("fishing pole", 1, true) then
			local b = lower:match("fishing[^%d]*(%d+)")
			if b then
				foundBonus = tonumber(b)
			end
		end
	end

	if foundBonus and foundBonus > 0 then
		local def = {
			bonus = foundBonus,
			reqSkill = reqSkill,
			costRank = 50 + foundBonus,
		}
		customLureCache[itemID] = def
		return def
	end

	customLureCache[itemID] = false
	return nil
end

-- Scan player bags (0..4) for lures and sort most appropriate first (cheapest usable lure to reach No-Miss)
function NS:GetAvailableBagLures(currentSkillTotal, targetNoMiss)
	currentSkillTotal = currentSkillTotal or 0
	local deficit = (targetNoMiss and targetNoMiss > currentSkillTotal) and (targetNoMiss - currentSkillTotal) or 1

	local getNumSlots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
	local getSlotInfo = C_Container and C_Container.GetContainerItemInfo
	if not getNumSlots then return {} end

	local maxBag = NUM_BAG_SLOTS or 4
	local byID = {}

	for bagID = 0, maxBag do
		local numSlots = getNumSlots(bagID) or 0
		for slot = 1, numSlots do
			local itemID, count, icon, link
			if getSlotInfo then
				local info = getSlotInfo(bagID, slot)
				if info and info.itemID then
					itemID = info.itemID
					count = info.stackCount or 1
					icon = info.iconFileID
					link = info.hyperlink
				end
			elseif type(GetContainerItemInfo) == "function" then
				local tex, cnt, _, _, _, _, lnk, _, _, id = GetContainerItemInfo(bagID, slot)
				itemID = id or (type(lnk) == "string" and tonumber(lnk:match("item:(%d+)")))
				count = cnt or 1
				icon = tex
				link = lnk
			end

			if itemID then
				local def = DetectLureDefinition(itemID, bagID, slot)
				if def then
					local entry = byID[itemID]
					if not entry then
						local name, itemLink, _, _, _, _, _, _, _, itemIcon = SafeGetItemInfo(link or itemID)
						name = name or SafeGetItemName(itemID, link)
						itemIcon = icon or itemIcon or SafeGetItemIcon(itemID, link)
						entry = {
							id = itemID,
							name = name or def.name or ("Lure +" .. def.bonus),
							link = link or itemLink,
							icon = itemIcon or "Interface\\Icons\\INV_Misc_Food_26",
							count = 0,
							bonus = def.bonus,
							reqSkill = def.reqSkill or 1,
							costRank = def.costRank or 10,
						}
						byID[itemID] = entry
					end
					entry.count = entry.count + count
					if link and not entry.link then entry.link = link end
					if icon and not entry.icon then entry.icon = icon end
				end
			end
		end
	end

	local list = {}
	for _, entry in pairs(byID) do
		entry.usable = currentSkillTotal >= (entry.reqSkill or 1)
		entry.reachesTarget = entry.bonus >= deficit
		table.insert(list, entry)
	end

	table.sort(list, function(a, b)
		-- 1. Usable lures always before lures whose Fishing requirement isn't met
		if a.usable ~= b.usable then
			return a.usable
		end
		if a.usable then
			-- 2. Lures that reach No-Miss come before partial lures
			if a.reachesTarget ~= b.reachesTarget then
				return a.reachesTarget
			end
			if a.reachesTarget then
				-- 3a. Among lures that reach No-Miss: smallest sufficient bonus first, then cheapest tier
				if a.bonus ~= b.bonus then
					return a.bonus < b.bonus
				end
				if a.costRank ~= b.costRank then
					return a.costRank < b.costRank
				end
			else
				-- 3b. If no lure reaches No-Miss: highest bonus first to get as close as possible
				if a.bonus ~= b.bonus then
					return a.bonus > b.bonus
				end
				if a.costRank ~= b.costRank then
					return a.costRank < b.costRank
				end
			end
		else
			if a.reqSkill ~= b.reqSkill then
				return a.reqSkill < b.reqSkill
			end
		end
		return (a.id or 0) < (b.id or 0)
	end)

	return list
end

-- Current player map coordinates (used to disambiguate unnamed coastal vs unnamed inland beaches/rivers)
function NS:GetPlayerCoords()
	if not C_Map or not C_Map.GetBestMapForUnit or not C_Map.GetPlayerMapPosition then
		return nil, nil, nil
	end
	local mapID = C_Map.GetBestMapForUnit("player")
	if not mapID then return nil, nil, nil end
	local pos = C_Map.GetPlayerMapPosition(mapID, "player")
	if not pos then return mapID, nil, nil end
	local x, y = pos:GetXY()
	return mapID, x, y
end

function NS:GetRawPlayerLocation()
	local zone = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or ""
	if zone == "" then zone = "Unknown" end
	local subZone = (GetSubZoneText and GetSubZoneText()) or ""
	subZone = subZone:gsub("^%s+", ""):gsub("%s+$", "")
	return zone, subZone
end

-- Resolve location key for current position (handles unnamed wilderness subzones gracefully)
function NS:ResolveCurrentLocationKey(forceHabitat)
	local activeLocs = NS.GetActiveLocations and NS:GetActiveLocations() or NS:EnsureDB().locations
	local zone, subZone = NS:GetRawPlayerLocation()
	local mapID, x, y = NS:GetPlayerCoords()

	if subZone ~= "" then
		return zone .. "::" .. subZone, zone, subZone, mapID, x, y
	end

	-- SubZone is empty (""): check if we already know habitat (from catch or landlocked zone)
	local impliedType = forceHabitat or NS:ClassifyWaterType(zone, "", nil)
	if impliedType == "coastal" then
		return zone .. "::__coastal__", zone, "(Unnamed Coast)", mapID, x, y
	elseif impliedType == "inland" then
		return zone .. "::__inland__", zone, "(Unnamed Inland)", mapID, x, y
	end

	-- Check if the player is standing near a previously fished unnamed coastal or inland spot in this zone
	if x and y then
		local bestKey, bestSub, bestDistSq = nil, nil, 0.0036 -- within ~6% map units
		for _, cand in ipairs({
			{ key = zone .. "::__coastal__", sub = "(Unnamed Coast)" },
			{ key = zone .. "::__inland__",  sub = "(Unnamed Inland)" },
			{ key = zone .. "::__open__",    sub = "(Open Zone)" },
		}) do
			local rec = activeLocs[cand.key]
			if rec and rec.lastX and rec.lastY and (not mapID or not rec.mapID or rec.mapID == mapID) then
				local dx = x - rec.lastX
				local dy = y - rec.lastY
				local d2 = dx * dx + dy * dy
				if d2 < bestDistSq then
					bestDistSq = d2
					bestKey = cand.key
					bestSub = cand.sub
				end
			end
		end
		if bestKey then
			return bestKey, zone, bestSub, mapID, x, y
		end
	end

	-- Fallback only when map coordinates are unavailable (e.g., inside an instance)
	if not x or not y then
		for _, cand in ipairs({
			{ key = zone .. "::__open__",    sub = "(Open Zone)" },
			{ key = zone .. "::__coastal__", sub = "(Unnamed Coast)" },
			{ key = zone .. "::__inland__",  sub = "(Unnamed Inland)" },
		}) do
			if activeLocs[cand.key] then
				return cand.key, zone, cand.sub, mapID, x, y
			end
		end
	end

	return zone .. "::__open__", zone, "(Open Zone)", mapID, x, y
end

-- Watch GameTooltip for Fishing Pools / Schools hovered shortly before casting
local POOL_PATTERNS = {
	"school",
	"swarm",
	"floating wreckage",
	"floating debris",
	"oil spill",
	"elemental water",
	"patch of",
}

local function CheckTooltipForFishingPool()
	if not NS:IsFishingRodEquipped() then return end
	if not GameTooltip or not GameTooltip:IsShown() then return end
	if UnitExists and UnitExists("mouseover") then return end
	if GameTooltip.GetUnit and GameTooltip:GetUnit() then return end
	local line1 = GameTooltipTextLeft1 and GameTooltipTextLeft1:GetText()
	if not line1 or isSecret(line1) or type(line1) ~= "string" or line1 == "" then return end
	local clean = line1:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	local lower = clean:lower()
	if lower:find("bobber") or lower:find("lure") then return end

	for i = 1, #POOL_PATTERNS do
		if lower:find(POOL_PATTERNS[i], 1, true) then
			lastPoolHoverName = clean
			lastPoolHoverTime = GetTime()
			return
		end
	end
end

if GameTooltip and GameTooltip.HookScript then
	GameTooltip:HookScript("OnShow", CheckTooltipForFishingPool)
	GameTooltip:HookScript("OnUpdate", function(self, elapsed)
		self._ftPoolElapsed = (self._ftPoolElapsed or 0) + (elapsed or 0)
		if self._ftPoolElapsed >= 0.25 then
			self._ftPoolElapsed = 0
			CheckTooltipForFishingPool()
		end
	end)
end

-- Track when a Fishing channel begins to snapshot whether a Pool was recently targeted
NS:RegisterEvent("UNIT_SPELLCAST_CHANNEL_START", function(_, unit)
	if not unit or isSecret(unit) or unit ~= "player" then return end
	lootRecordedForWindow = false
	local now = GetTime()
	if lastPoolHoverName and (now - lastPoolHoverTime) <= 18 then
		activeCastPoolName = lastPoolHoverName
	else
		activeCastPoolName = nil
	end
end)

local function ParseItemIDFromLink(link)
	if type(link) ~= "string" then return nil end
	local id = link:match("item:(%d+)")
	return id and tonumber(id) or nil
end

local function EnsureLocationRecord(key, zone, subZone, mapID, x, y)
	local db = NS:EnsureDB()
	local loc = db.locations[key]
	if not loc then
		loc = {
			key = key,
			zone = zone,
			subZone = subZone,
			mapID = mapID,
			totalAll = 0,
			totalOpen = 0,
			totalPool = 0,
			getaways = 0,
			openItems = {},
			poolItems = {},
			allItems = {},
			pools = {},
		}
		db.locations[key] = loc
	end
	loc.zone = zone
	loc.subZone = subZone
	if mapID then loc.mapID = mapID end
	if x and y then
		loc.lastX = x
		loc.lastY = y
	end
	loc.allItems = loc.allItems or {}
	loc.openItems = loc.openItems or {}
	loc.poolItems = loc.poolItems or {}
	loc.pools = loc.pools or {}
	return loc
end

local function AddItemCount(bucket, itemKey, itemID, name, icon, quality, link, quantity)
	local entry = bucket[itemKey]
	if not entry then
		entry = {
			id = itemID,
			name = name,
			icon = icon,
			quality = quality or 1,
			link = link,
			count = 0,
		}
		bucket[itemKey] = entry
	else
		if itemID and not entry.id then entry.id = itemID end
		if name and name ~= "" then entry.name = name end
		if icon then entry.icon = icon end
		if quality then entry.quality = quality end
		if link then entry.link = link end
	end
	entry.count = (entry.count or 0) + quantity
end

function NS:IsExcludedQuestItem(itemID, name, link)
	if itemID and KNOWN_QUEST_FISH_IDS[itemID] then
		return true
	end
	if type(name) == "string" and KNOWN_QUEST_FISH_NAMES[name:lower()] then
		return true
	end

	if itemID or link then
		local _, itemType, _, _, _, classID = SafeGetItemInfoInstant(itemID or link)
		if classID == QUEST_CLASS_ID then
			return true
		end
		if type(itemType) == "string" and itemType:lower() == "quest" then
			return true
		end

		local _, _, _, _, _, itemType2, _, _, _, _, _, classID2 = SafeGetItemInfo(link or itemID)
		if classID2 == QUEST_CLASS_ID then
			return true
		end
		if type(itemType2) == "string" and itemType2:lower() == "quest" then
			return true
		end
	end

	return false
end

local function IsQuestLootItem(slot, itemID, name, link, isQuestItem, questID)
	-- 1. Direct loot-slot quest flags from GetLootSlotInfo
	if isQuestItem or (questID and questID > 0) then
		return true
	end

	-- 2. Known quest fish + item class check (Enum.ItemClass.Questitem == 12)
	if NS:IsExcludedQuestItem(itemID, name, link) then
		return true
	end

	-- 3. Tooltip check for "Quest Item" / "This Item Begins a Quest"
	local lines = slot and ReadTooltipLines("loot", slot) or (link and ReadTooltipLines("hyperlink", link)) or {}
	local bindQuest = ITEM_BIND_QUEST or "Quest Item"
	local startsQuest = ITEM_STARTS_QUEST or "This Item Begins a Quest"
	for i = 2, math.min(6, #lines) do
		local text = lines[i]
		if text == bindQuest or text == startsQuest or text:find(bindQuest, 1, true) or text:find(startsQuest, 1, true) then
			return true
		end
	end

	return false
end

local function RecalculateLocationTotals(loc)
	local totalAll, totalOpen, totalPool = 0, 0, 0
	for _, it in pairs(loc.allItems or {}) do
		totalAll = totalAll + (it.count or 0)
	end
	for _, it in pairs(loc.openItems or {}) do
		totalOpen = totalOpen + (it.count or 0)
	end
	for _, it in pairs(loc.poolItems or {}) do
		totalPool = totalPool + (it.count or 0)
	end
	loc.totalAll = totalAll
	loc.totalOpen = totalOpen
	loc.totalPool = totalPool
end

local function SanitizeLocationsTable(locations)
	if type(locations) ~= "table" then return end
	for locKey, loc in pairs(locations) do
		local changed = false
		for _, bucket in ipairs({ loc.allItems, loc.openItems, loc.poolItems }) do
			if type(bucket) == "table" then
				for itemKey, item in pairs(bucket) do
					if NS:IsExcludedQuestItem(item.id, item.name, item.link) then
						bucket[itemKey] = nil
						changed = true
					end
				end
			end
		end
		if changed then
			RecalculateLocationTotals(loc)
			if (loc.totalAll or 0) <= 0 and (loc.getaways or 0) <= 0 then
				locations[locKey] = nil
			end
		end
	end
end

-- Automatically scrub quest items (such as Spotted Sunfish recorded prior to filtering) on load/reload
function NS:SanitizeSavedLedger()
	local db = NS:EnsureDB()
	SanitizeLocationsTable(db.locations)

	local acct = NS:EnsureAccountDB()
	for _, entry in pairs(acct.characters) do
		if entry and entry.locations then
			SanitizeLocationsTable(entry.locations)
		end
	end

	for _, cache in ipairs({ db.itemCache, acct.itemCache }) do
		if type(cache) == "table" then
			for id, info in pairs(cache) do
				if NS:IsExcludedQuestItem(tonumber(id), info and info.name, info and info.link) then
					cache[id] = nil
				end
			end
		end
	end
end

-- Return active locations map for current setting ("character" vs merged "account")
function NS:GetActiveLocations()
	local charDB = NS:EnsureDB()
	if not NS:IsAccountScope() then
		return charDB.locations
	end

	local acctDB = NS:EnsureAccountDB()
	local curKey = NS:GetCurrentCharKey()
	local merged = {}

	local function MergeLocMap(locMap)
		if type(locMap) ~= "table" then return end
		for locKey, src in pairs(locMap) do
			local dst = merged[locKey]
			if not dst then
				dst = {
					key = locKey,
					zone = src.zone,
					subZone = src.subZone,
					mapID = src.mapID,
					lastX = src.lastX,
					lastY = src.lastY,
					lastFished = src.lastFished or 0,
					waterType = src.waterType,
					waterSource = src.waterSource,
					totalAll = 0,
					totalOpen = 0,
					totalPool = 0,
					getaways = 0,
					charCount = 0,
					allItems = {},
					openItems = {},
					poolItems = {},
					pools = {},
				}
				merged[locKey] = dst
			end
			dst.charCount = (dst.charCount or 0) + 1
			if (src.lastFished or 0) >= (dst.lastFished or 0) then
				dst.lastFished = src.lastFished or dst.lastFished
				if src.lastX and src.lastY then
					dst.lastX = src.lastX
					dst.lastY = src.lastY
				end
			end
			if src.waterSource == "fish" or (not dst.waterType and src.waterType) then
				dst.waterType = src.waterType
				dst.waterSource = src.waterSource
			end

			dst.totalAll = dst.totalAll + (src.totalAll or 0)
			dst.totalOpen = dst.totalOpen + (src.totalOpen or 0)
			dst.totalPool = dst.totalPool + (src.totalPool or 0)
			dst.getaways = dst.getaways + (src.getaways or 0)

			for k, it in pairs(src.allItems or {}) do
				AddItemCount(dst.allItems, k, it.id, it.name, it.icon, it.quality, it.link, it.count or 0)
			end
			for k, it in pairs(src.openItems or {}) do
				AddItemCount(dst.openItems, k, it.id, it.name, it.icon, it.quality, it.link, it.count or 0)
			end
			for k, it in pairs(src.poolItems or {}) do
				AddItemCount(dst.poolItems, k, it.id, it.name, it.icon, it.quality, it.link, it.count or 0)
			end
			for pName, pCount in pairs(src.pools or {}) do
				dst.pools[pName] = (dst.pools[pName] or 0) + pCount
			end
		end
	end

	MergeLocMap(charDB.locations)
	for charKey, entry in pairs(acctDB.characters) do
		if charKey ~= curKey and entry and entry.locations then
			MergeLocMap(entry.locations)
		end
	end
	return merged
end

function NS:ClearLocationKey(key)
	if not key then return end
	local charDB = NS:EnsureDB()
	local acctDB = NS:EnsureAccountDB()
	local curKey = NS:GetCurrentCharKey()

	charDB.locations[key] = nil
	if curKey and acctDB.characters[curKey] and acctDB.characters[curKey].locations then
		acctDB.characters[curKey].locations[key] = nil
	end
	if NS:IsAccountScope() then
		for _, entry in pairs(acctDB.characters) do
			if entry and entry.locations then
				entry.locations[key] = nil
			end
		end
	end
end

-- Manual removal helper (/ft remove <item name or item link>)
function NS:RemoveItemFromLedger(query)
	if type(query) ~= "string" then return 0, 0 end
	local clean = query:gsub("^%s+", ""):gsub("%s+$", "")
	if clean == "" then return 0, 0 end

	local targetID = ParseItemIDFromLink(clean)
	local bracketName = clean:match("%[(.-)%]")
	local targetLower = (bracketName or clean):lower()

	local charDB = NS:EnsureDB()
	local acctDB = NS:EnsureAccountDB()
	local curKey = NS:GetCurrentCharKey()
	local removedCount = 0
	local touchedSpots = {}

	local function ScrubMap(locations, countTowardTotal)
		if type(locations) ~= "table" then return end
		for locKey, loc in pairs(locations) do
			local locRemoved = 0
			for bIdx, bucket in ipairs({ loc.allItems, loc.openItems, loc.poolItems }) do
				if type(bucket) == "table" then
					for itemKey, item in pairs(bucket) do
						local match = (targetID and item.id == targetID)
							or (type(item.name) == "string" and item.name:lower() == targetLower)
						if match then
							if bIdx == 1 then
								locRemoved = locRemoved + (item.count or 0)
							end
							bucket[itemKey] = nil
						end
					end
				end
			end
			if locRemoved > 0 then
				if countTowardTotal then
					removedCount = removedCount + locRemoved
					touchedSpots[locKey] = true
				end
				RecalculateLocationTotals(loc)
				if (loc.totalAll or 0) <= 0 and (loc.getaways or 0) <= 0 then
					locations[locKey] = nil
				end
			end
		end
	end

	ScrubMap(charDB.locations, true)
	if curKey and acctDB.characters[curKey] and acctDB.characters[curKey].locations then
		ScrubMap(acctDB.characters[curKey].locations, false)
	end
	if NS:IsAccountScope() then
		for charKey, entry in pairs(acctDB.characters) do
			if charKey ~= curKey and entry and entry.locations then
				ScrubMap(entry.locations, true)
			end
		end
	end

	local spotCount = 0
	for _ in pairs(touchedSpots) do spotCount = spotCount + 1 end
	return removedCount, spotCount
end

local function RecordFishingLoot()
	if lootRecordedForWindow then return end
	if type(IsFishingLoot) ~= "function" or not IsFishingLoot() then return end

	local numItems = (GetNumLootItems and GetNumLootItems()) or 0
	if numItems <= 0 then return end

	local collected = {}
	local detectedHabitat = nil
	local sawLoadedItemSlot = false

	for slot = 1, numItems do
		local slotType = GetLootSlotType and GetLootSlotType(slot)
		local isItemSlot = (not slotType) or (not Enum or not Enum.LootSlotType) or (slotType == Enum.LootSlotType.Item)
		local icon, name, quantity, currencyID, quality, _, isQuestItem, questID = GetLootSlotInfo(slot)
		local link = GetLootSlotLink and GetLootSlotLink(slot)

		if isItemSlot and not currencyID and name and name ~= "" and (link or icon) then
			sawLoadedItemSlot = true
			local itemID = ParseItemIDFromLink(link)
			if not IsQuestLootItem(slot, itemID, name, link, isQuestItem, questID) then
				local qty = (quantity and quantity > 0) and quantity or 1
				table.insert(collected, {
					id = itemID,
					name = name,
					icon = icon,
					quality = quality or 1,
					link = link,
					qty = qty,
				})
				if not detectedHabitat and itemID then
					detectedHabitat = NS:GetFishHabitatByID(itemID)
				end
			end
		end
	end

	if not sawLoadedItemSlot then return end
	lootRecordedForWindow = true

	-- Every successful fishing reel-in counts toward skill-ups (even junk or quest fish; never getaways)
	NS:RecordSkillUpCatch()

	if #collected == 0 then
		NS:Fire("SKILL_UPDATED")
		return
	end

	local db = NS:EnsureDB()
	local key, zone, subZone, mapID, x, y = NS:ResolveCurrentLocationKey(detectedHabitat)

	-- If an unnamed "(Open Zone)" record existed at this spot before habitat was confirmed, merge/migrate it cleanly
	local rawZone, rawSub = NS:GetRawPlayerLocation()
	if rawSub == "" and detectedHabitat then
		local genericKey = rawZone .. "::__open__"
		local gen = (genericKey ~= key) and db.locations[genericKey] or nil
		if gen then
			local sameSpot = true
			if x and y and gen.lastX and gen.lastY then
				local dx, dy = x - gen.lastX, y - gen.lastY
				sameSpot = (dx * dx + dy * dy) < 0.0036
			end
			if sameSpot then
				if not db.locations[key] then
					db.locations[key] = gen
					gen.key = key
					gen.subZone = subZone
				else
					local dst = EnsureLocationRecord(key, zone, subZone, mapID, x, y)
					dst.totalAll = (dst.totalAll or 0) + (gen.totalAll or 0)
					dst.totalOpen = (dst.totalOpen or 0) + (gen.totalOpen or 0)
					dst.totalPool = (dst.totalPool or 0) + (gen.totalPool or 0)
					dst.getaways = (dst.getaways or 0) + (gen.getaways or 0)
					for k, it in pairs(gen.allItems or {}) do
						AddItemCount(dst.allItems, k, it.id, it.name, it.icon, it.quality, it.link, it.count or 0)
					end
					for k, it in pairs(gen.openItems or {}) do
						AddItemCount(dst.openItems, k, it.id, it.name, it.icon, it.quality, it.link, it.count or 0)
					end
					for k, it in pairs(gen.poolItems or {}) do
						AddItemCount(dst.poolItems, k, it.id, it.name, it.icon, it.quality, it.link, it.count or 0)
					end
				end
				db.locations[genericKey] = nil
			end
		end
	end

	local loc = EnsureLocationRecord(key, zone, subZone, mapID, x, y)
	loc.lastFished = time()

	local isPoolCatch = (activeCastPoolName ~= nil)
	if isPoolCatch then
		loc.pools[activeCastPoolName] = (loc.pools[activeCastPoolName] or 0) + 1
		NS.Session.pools = (NS.Session.pools or 0) + 1
	end

	for i = 1, #collected do
		local c = collected[i]
		local itemKey = c.id and ("id:" .. c.id) or ("name:" .. c.name)
		AddItemCount(loc.allItems, itemKey, c.id, c.name, c.icon, c.quality, c.link, c.qty)
		if isPoolCatch then
			AddItemCount(loc.poolItems, itemKey, c.id, c.name, c.icon, c.quality, c.link, c.qty)
			loc.totalPool = (loc.totalPool or 0) + c.qty
		else
			AddItemCount(loc.openItems, itemKey, c.id, c.name, c.icon, c.quality, c.link, c.qty)
			loc.totalOpen = (loc.totalOpen or 0) + c.qty
		end
		loc.totalAll = (loc.totalAll or 0) + c.qty
		NS.Session.catches = (NS.Session.catches or 0) + c.qty

		if c.id then
			local info = {
				name = c.name,
				icon = c.icon,
				quality = c.quality,
				link = c.link,
			}
			db.itemCache[c.id] = info
			NS:EnsureAccountDB().itemCache[c.id] = info
		end
	end

	-- Persist confirmed water type on the location record
	if detectedHabitat then
		loc.waterType = detectedHabitat
		loc.waterSource = "fish"
	elseif not loc.waterType then
		local wt, ws = NS:ClassifyWaterType(zone, subZone, loc)
		if wt then
			loc.waterType = wt
			loc.waterSource = ws
		end
	end

	-- Sync updated catch ledger into account-wide character snapshot
	NS:SyncCharacterToAccount()

	-- Record skill observation for dynamic min-skill bounds in custom zones
	local skill = NS:GetFishingSkill()
	if skill.learned and skill.total > 0 then
		NS:RecordSkillObservation(rawZone, rawSub, skill.total, "catch")
	end

	activeCastPoolName = nil
	lastPoolHoverName = nil
	NS:Fire("LEDGER_UPDATED", key)
end

NS:RegisterEvent("LOOT_READY", RecordFishingLoot)
NS:RegisterEvent("LOOT_OPENED", RecordFishingLoot)
NS:RegisterEvent("LOOT_CLOSED", function()
	lootRecordedForWindow = false
end)

-- Watch fishing error messages ("Your fish got away!" / "Your skill is not high enough")
NS:RegisterEvent("UI_ERROR_MESSAGE", function(_, _, message)
	if not message or isSecret(message) or type(message) ~= "string" or message == "" then return end
	if not NS:IsFishingRodEquipped() then return end

	local isGetaway = (ERR_FISH_ESCAPED and message == ERR_FISH_ESCAPED) or message:lower():find("fish got away", 1, true)
	local isLowSkill = (ERR_SKILL_NOT_HIGH_ENOUGH and message == ERR_SKILL_NOT_HIGH_ENOUGH)
		or message:lower():find("skill is not high enough", 1, true)

	if not isGetaway and not isLowSkill then return end

	local rawZone, rawSub = NS:GetRawPlayerLocation()
	local skill = NS:GetFishingSkill()

	if isGetaway then
		NS.Session.getaways = (NS.Session.getaways or 0) + 1
		local key, zone, subZone, mapID, x, y = NS:ResolveCurrentLocationKey()
		local loc = EnsureLocationRecord(key, zone, subZone, mapID, x, y)
		loc.getaways = (loc.getaways or 0) + 1
		if skill.learned and skill.total > 0 then
			NS:RecordSkillObservation(rawZone, rawSub, skill.total, "getaway")
		end
		NS:SyncCharacterToAccount()
		NS:Fire("LEDGER_UPDATED", key)
	elseif isLowSkill then
		if skill.learned and skill.total > 0 then
			NS:RecordSkillObservation(rawZone, rawSub, skill.total, "low_skill")
		end
		NS:Fire("SKILL_UPDATED")
	end
end)

-- Refresh item metadata asynchronously when uncached item info arrives
NS:RegisterEvent("GET_ITEM_INFO_RECEIVED", function(_, itemID, success)
	if not success or not itemID or isSecret(itemID) or not FishTabCharDB or not FishTabCharDB.itemCache then return end
	local cached = FishTabCharDB.itemCache[itemID]
	if cached and (not cached.link or not cached.icon) then
		local name, link, quality, _, _, _, _, _, _, icon = SafeGetItemInfo(itemID)
		if name then cached.name = name end
		if link then cached.link = link end
		if quality then cached.quality = quality end
		if icon then cached.icon = icon end
	end
end)

-- Equipment, zone, combat, talent, and skill change hooks
NS:RegisterEvent("PLAYER_ENTERING_WORLD", function()
	NS:ScanLuremasterTalent()
	NS:Fire("EQUIPMENT_UPDATED")
	NS:Fire("LOCATION_UPDATED")
	NS:Fire("SKILL_UPDATED")
	if C_Timer and C_Timer.After then
		C_Timer.After(1.0, function() NS:ScanLuremasterTalent() end)
		C_Timer.After(4.0, function() NS:ScanLuremasterTalent() end)
	end
end)

local function OnLegacyTalentsChanged()
	if C_Timer and C_Timer.After then
		C_Timer.After(0.2, function() NS:ScanLuremasterTalent() end)
	else
		NS:ScanLuremasterTalent()
	end
end

NS:RegisterEvent("TRAIT_CONFIG_UPDATED", OnLegacyTalentsChanged)
NS:RegisterEvent("TRAIT_NODE_CHANGED", OnLegacyTalentsChanged)
NS:RegisterEvent("TRAIT_TREE_CURRENCY_INFO_UPDATED", OnLegacyTalentsChanged)
NS:RegisterEvent("PLAYER_TALENT_UPDATE", OnLegacyTalentsChanged)
NS:RegisterEvent("CHARACTER_POINTS_CHANGED", OnLegacyTalentsChanged)
NS:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED", OnLegacyTalentsChanged)

NS:RegisterEvent("PLAYER_EQUIPMENT_CHANGED", function(_, slot)
	if not slot or slot == INVSLOT_MAINHAND then
		NS:Fire("EQUIPMENT_UPDATED")
		NS:Fire("SKILL_UPDATED")
	else
		-- Hat/boots/gloves with +Fishing bonus may also have changed
		NS:Fire("SKILL_UPDATED")
	end
end)

NS:RegisterEvent("UNIT_INVENTORY_CHANGED", function(_, unit)
	if not unit or isSecret(unit) or unit ~= "player" then return end
	NS:Fire("SKILL_UPDATED")
end)

NS:RegisterEvent("BAG_UPDATE_DELAYED", function()
	NS:Fire("BAGS_UPDATED")
end)

NS:RegisterEvent("SKILL_LINES_CHANGED", function()
	NS:SyncSkillUpProgress()
	NS:Fire("SKILL_UPDATED")
end)

NS:RegisterEvent("CHAT_MSG_SKILL", function()
	NS:SyncSkillUpProgress()
	NS:Fire("SKILL_UPDATED")
end)

NS:RegisterEvent("ZONE_CHANGED", function()
	NS:Fire("LOCATION_UPDATED")
end)

NS:RegisterEvent("ZONE_CHANGED_INDOORS", function()
	NS:Fire("LOCATION_UPDATED")
end)

NS:RegisterEvent("ZONE_CHANGED_NEW_AREA", function()
	NS:Fire("LOCATION_UPDATED")
end)

NS:RegisterEvent("PLAYER_REGEN_DISABLED", function()
	if NS.ClearEasyCastOverride then
		NS:ClearEasyCastOverride()
	end
	NS:Fire("COMBAT_CHANGED", true)
end)

NS:RegisterEvent("PLAYER_REGEN_ENABLED", function()
	if NS.FlushEasyCastPostCombat then
		NS:FlushEasyCastPostCombat()
	end
	NS:Fire("COMBAT_CHANGED", false)
end)

-- ============================================================================
-- Conflict-Safe Double Right-Click Casting ("Easy Cast")
-- ============================================================================
local CONFLICTING_CAST_ADDONS = {
	"BetterFishing",
	"FishingBuddy",
	"FishingBuddy_Classic",
	"Angleur",
	"FishingAce",
	"GoFish",
	"ClassicFishing",
	"EasyFishing",
	"AutoFish",
}

local CONFLICTING_CAST_GLOBALS = {
	"BetterFishing",
	"FishingBuddy",
	"Angleur",
	"FishingAce",
}

function NS:GetConflictingCastAddon()
	-- 1. Check EllesmereUI (ForeverEssentials Fishing module) live setting
	if type(EllesmereUIDB) == "table"
		and type(EllesmereUIDB.fishing) == "table"
		and EllesmereUIDB.fishing.doubleClick == true
	then
		return "EllesmereUI"
	end

	-- 2. Check BetterFishing (yield unless user explicitly turned its double-click off)
	local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
	if type(isLoaded) == "function" then
		local okBF, bfLoaded = pcall(isLoaded, "BetterFishing")
		if okBF and bfLoaded then
			if not (type(BetterFishingDB) == "table" and BetterFishingDB.doubleClickEnabled == false) then
				return "BetterFishing"
			end
		end

		for i = 1, #CONFLICTING_CAST_ADDONS do
			local name = CONFLICTING_CAST_ADDONS[i]
			if name ~= "BetterFishing" then
				local ok, loaded = pcall(isLoaded, name)
				if ok and loaded then
					return name
				end
			end
		end
	end

	for i = 1, #CONFLICTING_CAST_GLOBALS do
		local gName = CONFLICTING_CAST_GLOBALS[i]
		if gName ~= "BetterFishing" and _G[gName] ~= nil then
			return gName
		end
	end
	return nil
end

-- Safety net to guarantee right-click mouselook never stays stuck if a release misses easyCastBtn
local mouselookGuard = CreateFrame("Frame")
mouselookGuard:SetScript("OnEvent", function(self)
	if IsMouseButtonDown and IsMouseButtonDown("RightButton") then return end
	self:UnregisterEvent("GLOBAL_MOUSE_UP")
	if IsMouselooking and IsMouselooking() then
		MouselookStop()
	end
end)

local DOUBLE_CLICK_DELAY = 0.4 -- max seconds between 1st and 2nd right-click
local DISARM_DELAY = 1.0       -- fallback timeout if release never reaches button

local clickOwner = CreateFrame("Frame")
local easyCastBtn = CreateFrame("Button", "FishTabEasyCastButton", UIParent, "SecureActionButtonTemplate")
easyCastBtn:RegisterForClicks("AnyUp", "AnyDown")
easyCastBtn:SetAttribute("useOnKeyDown", false)
easyCastBtn:SetAttribute("type", "spell")
easyCastBtn:Hide()

local easyCastArmed = false
local pendingEasyCastClear = false
local lastRightClick = 0
local armedAt = 0

local function ResolveFishingSpellName()
	if C_Spell and C_Spell.GetSpellName then
		local sp = C_Spell.GetSpellName(7620)
		if sp and not isSecret(sp) and sp ~= "" then
			return sp
		end
	end
	return PROFESSIONS_FISHING or "Fishing"
end

function NS:ClearEasyCastOverride()
	mouselookGuard:UnregisterEvent("GLOBAL_MOUSE_UP")
	if not easyCastArmed then return end
	if InCombatLockdown and InCombatLockdown() then
		pendingEasyCastClear = true
		return
	end
	ClearOverrideBindings(clickOwner)
	easyCastArmed = false
	pendingEasyCastClear = false
end

function NS:FlushEasyCastPostCombat()
	if pendingEasyCastClear and not (InCombatLockdown and InCombatLockdown()) then
		pendingEasyCastClear = false
		easyCastArmed = false
		ClearOverrideBindings(clickOwner)
	end
end

local function DisarmLate()
	if easyCastArmed and (GetTime() - armedAt) >= (DISARM_DELAY - 0.05) then
		NS:ClearEasyCastOverride()
	end
end

easyCastBtn:SetScript("PostClick", function(_, _, down)
	if not down then
		NS:ClearEasyCastOverride()
		if IsMouselooking and IsMouselooking() and not (IsMouseButtonDown and IsMouseButtonDown("RightButton")) then
			MouselookStop()
		end
	end
end)

local function CanDoubleClickCast()
	if InCombatLockdown and InCombatLockdown() then return false end
	if not NS:IsFishingRodEquipped() then return false end
	if UnitChannelInfo and UnitChannelInfo("player") then return false end
	if UnitExists and UnitExists("mouseover") then return false end
	if LootFrame and LootFrame:IsShown() then return false end
	if GetNumLootItems and (GetNumLootItems() or 0) > 0 then return false end
	if IsMounted and IsMounted() then return false end
	if UnitOnTaxi and UnitOnTaxi("player") then return false end
	if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return false end
	if GetCursorInfo and GetCursorInfo() then return false end
	if SpellIsTargeting and SpellIsTargeting() then return false end

	-- Don't cast if hovering a Fishing Bobber
	if GameTooltip and GameTooltip:IsShown() then
		local line1 = GameTooltipTextLeft1 and GameTooltipTextLeft1:GetText()
		if line1 and not isSecret(line1) and type(line1) == "string" and line1:lower():find("bobber", 1, true) then
			return false
		end
	end

	local skill = NS:GetFishingSkill()
	if not skill.learned then return false end

	-- Respect any active BUTTON2 override placed by another unlisted addon
	if type(GetBindingAction) == "function" then
		local curAct = GetBindingAction("BUTTON2", true)
		if curAct and curAct ~= "" and curAct ~= "TURNORACTION" and not curAct:find("FishTabEasyCastButton", 1, true) then
			return false
		end
	end

	return true
end

-- Exact EllesmereUI pattern: ONLY hook OnMouseDown; never touch BUTTON2 on Click #1.
-- Single right-clicks, camera drags, quest objects, signboards, NPCs, and bobbers stay 100% untouched.
if WorldFrame and WorldFrame.HookScript then
	pcall(WorldFrame.HookScript, WorldFrame, "OnMouseDown", function(_, button)
		if button ~= "RightButton" then return end
		local s = NS:GetSettings()
		if s.doubleClickCast == false then return end
		if NS:GetConflictingCastAddon() ~= nil then return end

		if (IsShiftKeyDown and IsShiftKeyDown())
			or (IsControlKeyDown and IsControlKeyDown())
			or (IsAltKeyDown and IsAltKeyDown())
		then
			lastRightClick = 0
			return
		end

		local now = GetTime()
		local isDouble = (now - lastRightClick) < DOUBLE_CLICK_DELAY
		lastRightClick = isDouble and 0 or now
		if not isDouble then return end

		if not CanDoubleClickCast() then return end

		easyCastBtn:SetAttribute("useOnKeyDown", false)
		easyCastBtn:SetAttribute("spell", ResolveFishingSpellName())
		SetOverrideBindingClick(clickOwner, true, "BUTTON2", "FishTabEasyCastButton")
		easyCastArmed = true
		armedAt = now
		mouselookGuard:RegisterEvent("GLOBAL_MOUSE_UP")
		if C_Timer and C_Timer.After then
			C_Timer.After(DISARM_DELAY, DisarmLate)
		end
	end)
end

NS:On("EQUIPMENT_UPDATED", function()
	if not NS:IsFishingRodEquipped() and easyCastArmed then
		NS:ClearEasyCastOverride()
	end
end)

NS:RegisterEvent("LOOT_OPENED", function()
	if easyCastArmed then
		NS:ClearEasyCastOverride()
	end
end)

-- Aggregate all subzones within a Zone for "Whole Zone" view mode
function NS:BuildZoneAggregate(targetZone)
	local activeLocs = NS:GetActiveLocations()
	local agg = {
		isZoneAggregate = true,
		zone = targetZone,
		subZone = "All Recorded Spots",
		spotCount = 0,
		hasCoastal = false,
		hasInland = false,
		totalAll = 0,
		totalOpen = 0,
		totalPool = 0,
		getaways = 0,
		allItems = {},
		openItems = {},
		poolItems = {},
		subZones = {},
	}

	local function MergeBucket(dst, src)
		if not src then return end
		for k, item in pairs(src) do
			AddItemCount(dst, k, item.id, item.name, item.icon, item.quality, item.link, item.count or 0)
		end
	end

	for _, loc in pairs(activeLocs) do
		if loc.zone == targetZone and (loc.totalAll or 0) > 0 then
			agg.spotCount = agg.spotCount + 1
			table.insert(agg.subZones, loc.subZone or targetZone)
			local wt = NS:ClassifyWaterType(loc.zone, loc.subZone, loc)
			if wt == "coastal" then agg.hasCoastal = true end
			if wt == "inland" then agg.hasInland = true end

			agg.totalAll = agg.totalAll + (loc.totalAll or 0)
			agg.totalOpen = agg.totalOpen + (loc.totalOpen or 0)
			agg.totalPool = agg.totalPool + (loc.totalPool or 0)
			agg.getaways = agg.getaways + (loc.getaways or 0)

			MergeBucket(agg.allItems, loc.allItems)
			MergeBucket(agg.openItems, loc.openItems)
			MergeBucket(agg.poolItems, loc.poolItems)
		end
	end

	table.sort(agg.subZones)
	return agg
end

-- List all recorded locations sorted by zone -> subZone (for optional browsing via dropdown)
function NS:GetSortedRecordedLocations()
	local activeLocs = NS:GetActiveLocations()
	local list = {}
	for key, loc in pairs(activeLocs) do
		if (loc.totalAll or 0) > 0 then
			table.insert(list, {
				key = key,
				zone = loc.zone or "Unknown",
				subZone = loc.subZone or "",
				totalAll = loc.totalAll or 0,
				waterType = NS:ClassifyWaterType(loc.zone, loc.subZone, loc),
				lastFished = loc.lastFished or 0,
			})
		end
	end
	table.sort(list, function(a, b)
		if a.zone ~= b.zone then return a.zone < b.zone end
		return (a.subZone or "") < (b.subZone or "")
	end)
	return list
end
