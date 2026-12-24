local _, NS = ...

-- Classic Azeroth & Dungeon base fishing skill requirements: { minSkill, noMissSkill }
-- Formula in Classic: noMiss = minSkill + 95 (starter zones use internal -70 -> 1 / 25; capitals & 10-20 use -20 -> 1 / 75)
local ZONE_SKILLS = {
	-- Starter Zones (1 min / 25 no-miss)
	["Dun Morogh"]               = { 1, 25 },
	["Durotar"]                  = { 1, 25 },
	["Elwynn Forest"]            = { 1, 25 },
	["Mulgore"]                  = { 1, 25 },
	["Teldrassil"]               = { 1, 25 },
	["Tirisfal Glades"]          = { 1, 25 },

	-- Capitals & Level 10-20 Zones (1 min / 75 no-miss)
	["Darnassus"]                = { 1, 75 },
	["Ironforge"]                = { 1, 75 },
	["Orgrimmar"]                = { 1, 75 },
	["Stormwind City"]           = { 1, 75 },
	["Thunder Bluff"]            = { 1, 75 },
	["Undercity"]                = { 1, 75 },
	["Darkshore"]                = { 1, 75 },
	["Loch Modan"]               = { 1, 75 },
	["Silverpine Forest"]        = { 1, 75 },
	["The Barrens"]              = { 1, 75 },
	["Westfall"]                 = { 1, 75 },
	["Blackfathom Deeps"]        = { 1, 75 },
	["The Deadmines"]            = { 1, 75 },
	["Wailing Caverns"]          = { 1, 75 },

	-- Tier 2 Zones (55 min / 150 no-miss)
	["Ashenvale"]                = { 55, 150 },
	["Duskwood"]                 = { 55, 150 },
	["Hillsbrad Foothills"]      = { 55, 150 },
	["Redridge Mountains"]       = { 55, 150 },
	["Stonetalon Mountains"]     = { 55, 150 },
	["Wetlands"]                 = { 55, 150 },

	-- Tier 3 Zones (130 min / 225 no-miss)
	["Alterac Mountains"]        = { 130, 225 },
	["Arathi Highlands"]         = { 130, 225 },
	["Desolace"]                 = { 130, 225 },
	["Dustwallow Marsh"]         = { 130, 225 },
	["Scarlet Monastery"]        = { 130, 225 },
	["Stranglethorn Vale"]       = { 130, 225 },
	["Swamp of Sorrows"]         = { 130, 225 },
	["Thousand Needles"]         = { 130, 225 },

	-- Tier 4 Zones (205 min / 300 no-miss)
	["Azshara"]                  = { 205, 300 },
	["Felwood"]                  = { 205, 300 },
	["Feralas"]                  = { 205, 300 },
	["Maraudon"]                 = { 205, 300 },
	["Moonglade"]                = { 205, 300 },
	["Sunken Temple"]            = { 205, 300 },
	["Tanaris"]                  = { 205, 300 },
	["The Hinterlands"]          = { 205, 300 },
	["The Temple of Atal'Hakkar"]= { 205, 300 },
	["Un'Goro Crater"]           = { 205, 300 },
	["Western Plaguelands"]      = { 205, 300 },

	-- Tier 5 Endgame Zones (330 min / 425 no-miss)
	["Burning Steppes"]          = { 330, 425 },
	["Deadwind Pass"]            = { 330, 425 },
	["Eastern Plaguelands"]      = { 330, 425 },
	["Scholomance"]              = { 330, 425 },
	["Silithus"]                 = { 330, 425 },
	["Stratholme"]               = { 330, 425 },
	["Winterspring"]             = { 330, 425 },
	["Zul'Gurub"]                = { 330, 425 },
}

-- Subzone overrides where specific waters require higher skill than the parent zone
local SUBZONE_SKILLS = {
	-- Azshara deep ocean subzones (parent Azshara coast is 205 / 300)
	["Bay of Storms"]            = { 330, 425 },
	["Hetaera's Clutch"]         = { 330, 425 },
	["Scalebeard's Cave"]        = { 330, 425 },
	-- Feralas high-tier inland lake (parent Feralas is 205 / 300)
	["Jademir Lake"]             = { 330, 425 },
	-- Stranglethorn Vale high-level southern waters (parent STV is 130 / 225)
	["Jaguero Isle"]             = { 205, 300 },
}

-- Strictly landlocked zones/instances (all water here is Inland / Freshwater)
local LANDLOCKED_ZONES = {
	["Alterac Mountains"] = true,
	["Burning Steppes"] = true,
	["Darnassus"] = true,
	["Deadwind Pass"] = true,
	["Dun Morogh"] = true,
	["Duskwood"] = true,
	["Eastern Plaguelands"] = true,
	["Elwynn Forest"] = true,
	["Felwood"] = true,
	["Ironforge"] = true,
	["Loch Modan"] = true,
	["Maraudon"] = true,
	["Moonglade"] = true,
	["Mulgore"] = true,
	["Orgrimmar"] = true,
	["Redridge Mountains"] = true,
	["Scarlet Monastery"] = true,
	["Scholomance"] = true,
	["Silithus"] = true,
	["Stonetalon Mountains"] = true,
	["Stormwind City"] = true,
	["Stratholme"] = true,
	["Sunken Temple"] = true,
	["The Temple of Atal'Hakkar"] = true,
	["Thousand Needles"] = true,
	["Thunder Bluff"] = true,
	["Un'Goro Crater"] = true,
	["Undercity"] = true,
	["Wailing Caverns"] = true,
	["Western Plaguelands"] = true,
	["Winterspring"] = true,
	["Zul'Gurub"] = true,
}

-- Strictly Saltwater / Coastal fish item IDs (excludes dual-habitat fish like Oily Blackmouth & Firefin)
local COASTAL_FISH_IDS = {
	[4603]  = true, -- Raw Spotted Yellowtail
	[6303]  = true, -- Raw Slitherskin Mackerel
	[6360]  = true, -- Steelscale Crushfish
	[6361]  = true, -- Raw Rainbow Fin Albacore
	[6362]  = true, -- Raw Rockscale Cod
	[13422] = true, -- Stonescale Eel
	[13754] = true, -- Raw Glossy Mightfish
	[13755] = true, -- Winter Squid
	[13756] = true, -- Raw Summer Bass
	[13888] = true, -- Darkclaw Lobster
	[13893] = true, -- Large Raw Mightfish
}

-- Strictly Freshwater / Inland fish item IDs
local INLAND_FISH_IDS = {
	[6289]  = true, -- Raw Longjaw Mud Snapper
	[6308]  = true, -- Raw Bristle Whisker Catfish
	[6317]  = true, -- Raw Loch Frenzy
	[6522]  = true, -- Deviate Fish
	[8365]  = true, -- Raw Mithril Head Trout
	[13758] = true, -- Raw Redgill
	[13759] = true, -- Raw Nightfin Snapper
	[13760] = true, -- Raw Sunscale Salmon
	[13889] = true, -- Raw Whitescale Salmon
	[21071] = true, -- Raw Sagefish
	[21153] = true, -- Raw Greater Sagefish
}

-- Known coastal port/beach towns whose names lack generic coastal words
local KNOWN_COASTAL_SUBZONES = {
	["auberdine"] = true,
	["booty bay"] = true,
	["feathermoon stronghold"] = true,
	["menethil harbor"] = true,
	["ratchet"] = true,
	["revantusk village"] = true,
	["rut'theran village"] = true,
	["sardor isle"] = true,
	["shadowprey village"] = true,
	["southshore"] = true,
	["steamwheedle port"] = true,
	["theramore isle"] = true,
	["yojamba isle"] = true,
}

local COASTAL_KEYWORDS = {
	"coast", "shore", "strand", "beach", "bay", "cove", "port", "harbor",
	"anchorage", "reef", "isle", "island", "dock", "pier", "wharf", "jetty",
	"quay", "breakwater", "tides", "shallows", "sea", "ocean",
}

local INLAND_KEYWORDS = {
	"lake", "river", "oasis", "pool", "pools", "pond", "falls", "stream",
	"creek", "marsh", "fen", "bog", "wellspring", "springs", "waterspring",
	"canal", "canals", "loch", "waterhole", "basin", "brook",
}

function NS:GetFishHabitatByID(itemID)
	if not itemID then return nil end
	if COASTAL_FISH_IDS[itemID] then return "coastal" end
	if INLAND_FISH_IDS[itemID] then return "inland" end
	return nil
end

-- Determine whether a spot is "coastal", "inland", or nil (not yet determined)
-- Returns: waterType ("coastal" | "inland" | nil), source ("fish" | "zone" | "subzone" | nil)
function NS:ClassifyWaterType(zone, subZone, locRecord)
	-- 1. Confirmed by actual caught fish species in this spot (highest accuracy)
	if locRecord then
		if locRecord.waterType and locRecord.waterSource == "fish" then
			return locRecord.waterType, "fish"
		end
		for _, tbl in ipairs({ locRecord.allItems, locRecord.openItems, locRecord.poolItems }) do
			if tbl then
				for _, item in pairs(tbl) do
					local hab = NS:GetFishHabitatByID(item.id)
					if hab then
						return hab, "fish"
					end
				end
			end
		end
	end

	-- 2. Subzone name geography match
	if subZone and subZone ~= "" and subZone:sub(1, 1) ~= "(" then
		local lower = subZone:lower()
		if KNOWN_COASTAL_SUBZONES[lower] then
			return "coastal", "subzone"
		end
		local padded = " " .. lower:gsub("[^%a]+", " ") .. " "
		for i = 1, #INLAND_KEYWORDS do
			if padded:find(" " .. INLAND_KEYWORDS[i] .. " ", 1, true) then
				return "inland", "subzone"
			end
		end
		for i = 1, #COASTAL_KEYWORDS do
			if padded:find(" " .. COASTAL_KEYWORDS[i] .. " ", 1, true) then
				return "coastal", "subzone"
			end
		end
	end

	-- 3. Landlocked zone (cannot have ocean coastline)
	if zone and LANDLOCKED_ZONES[zone] then
		return "inland", "zone"
	end

	if locRecord and locRecord.waterType then
		return locRecord.waterType, locRecord.waterSource
	end
	return nil, nil
end

local function MakeBoundKey(zone, subZone)
	zone = (zone and zone ~= "") and zone or "Unknown"
	if subZone and subZone ~= "" and SUBZONE_SKILLS[subZone] then
		return zone .. "::" .. subZone
	end
	return zone .. "::" .. (subZone or "")
end

-- Record live fishing feedback for custom/unknown WoW Forever zones (or subzone anomalies)
function NS:RecordSkillObservation(zone, subZone, effectiveSkill, outcome)
	if not zone or zone == "" or not effectiveSkill or effectiveSkill <= 0 then return end
	local db = NS:EnsureDB()
	local acct = NS.EnsureAccountDB and NS:EnsureAccountDB() or nil
	local key = MakeBoundKey(zone, subZone)
	local targets = { db.zoneBounds }
	if acct and acct.zoneBounds then
		table.insert(targets, acct.zoneBounds)
	end

	for _, store in ipairs(targets) do
		local b = store[key]
		if not b then
			b = {}
			store[key] = b
		end
		if outcome == "low_skill" then
			if not b.failMax or effectiveSkill > b.failMax then
				b.failMax = effectiveSkill
			end
		elseif outcome == "getaway" then
			if not b.missMax or effectiveSkill > b.missMax then
				b.missMax = effectiveSkill
			end
			if not b.catchMin or effectiveSkill < b.catchMin then
				b.catchMin = effectiveSkill
			end
		elseif outcome == "catch" then
			if not b.catchMin or effectiveSkill < b.catchMin then
				b.catchMin = effectiveSkill
			end
		end
	end
end

-- Returns { min = number|nil, noMiss = number|nil, known = boolean, minText = string, noMissText = string }
function NS:GetLocationSkillInfo(zone, subZone)
	local base = (subZone and SUBZONE_SKILLS[subZone]) or (zone and ZONE_SKILLS[zone])
	local db = NS:EnsureDB()
	local acct = NS.EnsureAccountDB and NS:EnsureAccountDB() or nil
	local bKey = zone and MakeBoundKey(zone, subZone) or nil
	local b = bKey and ((acct and acct.zoneBounds and acct.zoneBounds[bKey]) or db.zoneBounds[bKey]) or nil

	if base then
		local minReq = base[1]
		local noMiss = base[2]
		-- Respect higher observed floor if a custom Forever subzone was tuned upward
		if b and b.failMax and (b.failMax + 1) > minReq then
			minReq = b.failMax + 1
			noMiss = math.max(noMiss, minReq + 95)
		end
		if b and b.missMax and (b.missMax + 1) > noMiss then
			noMiss = b.missMax + 1
		end
		return {
			min = minReq,
			noMiss = noMiss,
			known = true,
			minText = tostring(minReq),
			noMissText = tostring(noMiss),
		}
	end

	-- Custom / unmapped Forever zone: derive bounds from live observations if any
	if b then
		local minFloor = b.failMax and (b.failMax + 1) or nil
		local minCeil  = b.catchMin
		local missFloor = b.missMax and (b.missMax + 1) or (minFloor and (minFloor + 95) or nil)

		local minVal = minFloor or minCeil
		local minText = "?"
		if minFloor and minCeil and minFloor >= minCeil then
			minText = tostring(minFloor)
		elseif minFloor and minCeil then
			minText = minFloor .. "-" .. minCeil
		elseif minFloor then
			minText = minFloor .. "+"
		elseif minCeil then
			minText = "<=" .. minCeil
		end

		local noMissText = missFloor and (missFloor .. "+") or "?"
		return {
			min = minVal,
			noMiss = missFloor,
			known = false,
			minText = minText,
			noMissText = noMissText,
		}
	end

	return {
		min = nil,
		noMiss = nil,
		known = false,
		minText = "?",
		noMissText = "?",
	}
end
