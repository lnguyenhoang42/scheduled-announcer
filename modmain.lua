local cfg = {
	sa_announce_boss_respawn = GetModConfigData("sa_announce_boss_respawn"),
	sa_announce_boss_spawn   = GetModConfigData("sa_announce_boss_spawn"),
	sa_announce_full_moon    = GetModConfigData("sa_announce_full_moon"),
	sa_announce_rift         = GetModConfigData("sa_announce_rift"),
	sa_announce_kill         = GetModConfigData("sa_announce_kill"),
	sa_kill_limit            = GetModConfigData("sa_kill_limit"),
	sa_announce_seasonal     = GetModConfigData("sa_announce_seasonal"),
	sa_announce_hound        = GetModConfigData("sa_announce_hound"),
	sa_near_player_radius    = GetModConfigData("sa_near_player_radius"),
	sa_when_rain_end         = GetModConfigData("sa_when_rain_end"),
	sa_announce_nightmare    = GetModConfigData("sa_announce_nightmare"),
}

local function announce(msg)
	if GLOBAL.TheNet and GLOBAL.TheNet.Announce then
		GLOBAL.TheNet:Announce(msg)
	end
end

local function get_day()
	if GLOBAL.TheWorld and GLOBAL.TheWorld.state then
		return GLOBAL.TheWorld.state.cycles + 1
	end
	return 0
end

-- Returns the day number when `seconds` from now will land
local function get_day_in_seconds(seconds)
	local TheWorld = GLOBAL.TheWorld
	if not TheWorld or not TheWorld.state then
		return get_day()
	end
	local DAY = (GLOBAL.TUNING and GLOBAL.TUNING.TOTAL_DAY_TIME) or 480
	local current_time = TheWorld.state.time or 0
	local total = current_time * DAY + seconds
	local days_ahead = math.floor(total / DAY)
	return get_day() + days_ahead
end

local function is_near_player(inst, radius)
	if not GLOBAL.TheSim or not inst or not inst:IsValid() then return false end
	local r = radius or cfg.sa_near_player_radius or 50
	local player = GLOBAL.GetClosestInstWithTag("player", inst, r)
	return player ~= nil
end

local function get_season_length(season)
	local T = GLOBAL.TUNING
	if not T then return nil end
	if season == "autumn" then return T.AUTUMN_LENGTH or 20 end
	if season == "winter" then return T.WINTER_LENGTH or 15 end
	if season == "summer" then return T.SUMMER_LENGTH or 15 end
	if season == "spring" then return T.SPRING_LENGTH or 20 end
	return nil
end

-- Marks entities reconstructed from a save so post-init announcements can skip them.
local function mark_loaded_entities(inst)
	if inst._sa_onload_wrapped then return end
	inst._sa_onload_wrapped = true
	local old_onload = inst.OnLoad
	inst.OnLoad = function(self, data, newents)
		self._sa_loaded_from_save = true
		if old_onload then
			return old_onload(self, data, newents)
		end
	end
end

-- ============================================================
-- TIME FORMATTING (in-game units)
-- ============================================================
local function formatTime(totalSeconds)
	local hours = math.floor(totalSeconds / 3600)
	local mins  = math.floor((totalSeconds % 3600) / 60)
	local secs  = math.floor(totalSeconds % 60)
	local parts = {}
	if hours > 0 then table.insert(parts, hours .. "h") end
	if mins > 0 then table.insert(parts, mins .. "m") end
	if secs > 0 or #parts == 0 then table.insert(parts, secs .. "s") end
	return table.concat(parts, " ")
end

local curSysNumber = 1
local function logSystemLoaded(sysName)
	print(string.format("[%d] [SA] %s has been loaded!", curSysNumber, sysName))
	curSysNumber = curSysNumber + 1
end

-- ============================================================
-- SEASONAL BOSS FORMULAS
-- ============================================================
local function bearger_spawn_range()
	local len = get_season_length("autumn") or 20
	local base = 0.25 * len
	local variance = 0.0625 * len
	return math.floor(base - variance), math.ceil(base + variance)
end

local function deerclops_attack_delay()
	local len = get_season_length("winter") or 15
	local T = GLOBAL.TUNING
	local attacks = (T and T.DEERCLOPS_ATTACKS_PER_SEASON) or 4
	if attacks <= 0 then
		return nil
	end
	return (len - 1) / (attacks + 1)
end

local function deerclops_first_spawn_day(season_start_day)
	local delay = deerclops_attack_delay()
	if not delay then
		return nil
	end
	return math.floor(season_start_day + delay)
end

local function deerclops_respawn_days()
	local delay = deerclops_attack_delay()
	return delay and (delay * 6) or 0
end

-- ============================================================
-- BOSS DEFINITIONS
-- ============================================================
local BOSSES = {
	{ prefab = "dragonfly",           name = "Dragonfly",           respawn = 20 },
	{ prefab = "bearger",             name = "Bearger",             respawn = 0, seasonal = "autumn" },
	{ prefab = "deerclops",           name = "Deerclops",           respawn = 0, seasonal = "winter" },
	{ prefab = "antlion",             name = "Antlion",             respawn = 0, seasonal = "summer" },
	{ prefab = "beequeen",            name = "Bee Queen",           respawn = 20 },
	{ prefab = "malbatross",          name = "Malbatross",          respawn_min = 5, respawn_max = 15 },
	{ prefab = "daywalker",           name = "Nightmare Werepig",   respawn = 10, respawns_as = "Scrappy Werepig" },
	{ prefab = "daywalker2",          name = "Scrappy Werepig",     respawn = 10, respawns_as = "Nightmare Werepig" },
	{ prefab = "minotaur",            name = "Ancient Guardian",    respawn = 0 },
	{ prefab = "stalker_atrium",      name = "Ancient Fuelweaver",  respawn = 20 },
	{ prefab = "alterguardian_phase1", name = "Celestial Champion", respawn = 0 },
	{ prefab = "celestialrevenant",   name = "Celestial Revenant",  respawn = 0 },
	{ prefab = "wagboss_robot",       name = "W.A.R.B.O.T.",        respawn = 0 },
	{ prefab = "alterguardian_phase4_lunarrift", name = "Celestial Scion", respawn = 0 },
	{ prefab = "charlie_boss",        name = "Shrouded Queen",      respawn = 0 },
	{ prefab = "klaus",               name = "Klaus",               respawn = 0 },
	{ prefab = "mutateddeerclops",    name = "Crystal Deerclops",   respawn = 0 },
	{ prefab = "mutatedbearger",      name = "Armored Bearger",     respawn = 0 },
	{ prefab = "mutatedwarg",         name = "Possessed Varg",      respawn = 0 },
	{ prefab = "shadow_knight",       name = "Shadow Knight",       respawn = 0 },
	{ prefab = "shadow_bishop",       name = "Shadow Bishop",       respawn = 0 },
	{ prefab = "shadow_rook",         name = "Shadow Rook",         respawn = 0 },
	{ prefab = "spiderqueen",         name = "Spider Queen",        respawn = 0, near_player_only = true },
	{ prefab = "lordfruitfly",        name = "Lord of the Fruit Flies", respawn = 20 },
	{ prefab = "rocky_boss",          name = "Rock Master",         respawn_min = 10, respawn_max = 20 },
	{ prefab = "rocky_boss_shadow",   name = "Blighted Rock Master", respawn = 0 },
	{ prefab = "leif",                name = "Treeguard",           respawn = 0, near_player_only = true },
	{ prefab = "stalker_npc",         name = "Ancient Fuelweaver (NPC)", respawn = 0 },
	{ prefab = "stalker",             name = "Reanimated Skeleton (Caves)", respawn = 0 },
	{ prefab = "stalker_forest",      name = "Reanimated Skeleton (Forest)", respawn = 0 },
	{ prefab = "toadstool",           name = "Toadstool",           respawn = 20 },
	{ prefab = "toadstool_dark",      name = "Misery Toadstool",    respawn = 20 },
	{ prefab = "warg",                name = "Varg",                respawn = 0 },
	{ prefab = "worm_boss",           name = "Great Depths Worm",   respawn = 0 },
	{ prefab = "bat_boss",            name = "Hound Batilisk",      respawn = 0 },
	{ prefab = "crabking",            name = "Crab King",           respawn = 20 },
	{ prefab = "shrouden",            name = "Umbral Abomination",  respawn = 0 },
}

local BOSSES_BY_PREFAB = {}
local SAVE_ORDER = {}
local DEFEAT_ON_REMOVE = {
	daywalker = true,
	daywalker2 = true,
}
for _, b in ipairs(BOSSES) do
	BOSSES_BY_PREFAB[b.prefab] = b
	table.insert(SAVE_ORDER, b.prefab)
end
table.sort(SAVE_ORDER)

-- ============================================================
-- KILL COUNT PERSISTENCE
-- ============================================================
local save_key = "scheduled_announcer_kills"
local kill_counts = {}
for _, b in ipairs(BOSSES) do
	kill_counts[b.prefab] = 0
end

local kills_loaded = false
local kills_dirty_before_load = false
local save_in_flight = false
local save_dirty = false

local function save_kills()
	if not GLOBAL.TheSim or save_in_flight then
		if save_in_flight then save_dirty = true end
		return
	end
	local buf = {}
	for _, prefab in ipairs(SAVE_ORDER) do
		local count = kill_counts[prefab] or 0
		if count > 0 then
			table.insert(buf, prefab .. "=" .. count)
		end
	end
	save_in_flight = true
	save_dirty = false
	GLOBAL.TheSim:SetPersistentString(save_key, table.concat(buf, "\n"), false, function()
		save_in_flight = false
		if save_dirty then
			save_kills()
		end
	end)
end

local function load_kills()
	if not GLOBAL.TheSim then
		kills_loaded = true
		return
	end
	GLOBAL.TheSim:GetPersistentString(save_key, function(load_success, data)
		if load_success and type(data) == "string" and data ~= "" then
			for line in data:gmatch("[^\n]+") do
				local prefab, count = line:match("^(%S+)=(%d+)$")
				if prefab and count and BOSSES_BY_PREFAB[prefab] then
					kill_counts[prefab] = (kill_counts[prefab] or 0) + (GLOBAL.tonumber(count) or 0)
				end
			end
		end
		kills_loaded = true
		if kills_dirty_before_load then
			kills_dirty_before_load = false
			save_kills()
		end
	end)
end

local function record_kill(prefab)
	local count = (kill_counts[prefab] or 0) + 1
	kill_counts[prefab] = count
	if kills_loaded then
		save_kills()
	else
		kills_dirty_before_load = true
	end
	return count
end

-- ============================================================
-- SHARED: announce defeat + respawn prediction
-- ============================================================
local function announce_defeat(boss)
	local day = get_day()

	-- Keep counting even when kill announcements are disabled or capped.
	local count = record_kill(boss.prefab)
	if cfg.sa_announce_kill then
		local limit = cfg.sa_kill_limit or 0
		if limit == 0 or count <= limit then
			local times = count == 1 and "1 time" or (count .. " times")
			announce(boss.name .. " has been defeated! (" .. times .. ")")
		end
	end

	if cfg.sa_announce_boss_respawn then
		local who = boss.respawns_as or boss.name

		if boss.seasonal == "winter" and boss.prefab == "deerclops" then
			local days = deerclops_respawn_days()
			if days > 0 then
				local DAY = (GLOBAL.TUNING and GLOBAL.TUNING.TOTAL_DAY_TIME) or 480
				local respawn_day = get_day_in_seconds(days * DAY)
				announce(who .. " will respawn in " .. math.floor(days + 0.5) .. " winter days (day " .. respawn_day .. ")")
			end
		elseif boss.seasonal == "summer" and boss.prefab == "antlion" then
			announce(who .. " will respawn next summer")
		elseif boss.seasonal == "autumn" and boss.prefab == "bearger" then
			announce(who .. " will respawn next autumn")
		elseif boss.respawn_min and boss.respawn_max then
			announce(who .. " will spawn between day " .. (day + boss.respawn_min) .. " and " .. (day + boss.respawn_max))
		elseif boss.respawn and boss.respawn > 0 then
			announce(who .. " will spawn on day " .. (day + boss.respawn))
		end
	end
end

-- ============================================================
-- 1. BOSS DEATH + 2. BOSS SPAWN
-- ============================================================
local function setup_boss_hooks()
	for _, b in ipairs(BOSSES) do
		AddPrefabPostInit(b.prefab, function(inst)
			-- Spawn announcement: skip entities loaded from a save and wait one tick
			-- so spawners have placed the entity before the distance check.
			if cfg.sa_announce_boss_spawn then
				mark_loaded_entities(inst)
				inst:DoTaskInTime(0, function()
					if inst._sa_loaded_from_save or not inst:IsValid() then return end
					if b.near_player_only and not is_near_player(inst) then return end
					announce(b.name .. " has spawned!")
				end)
			end

			if DEFEAT_ON_REMOVE[b.prefab] then
				inst:ListenForEvent("onremove", function()
					announce_defeat(b)
				end)
			else
				inst:ListenForEvent("death", function()
					if b.near_player_only and not is_near_player(inst) then return end
					announce_defeat(b)
				end)
			end
		end)
	end
	logSystemLoaded("Boss hooks")
end

-- ============================================================
-- 3. FULL MOON / LUNAR STORM
-- ============================================================
local function setup_moon(inst)
	if not cfg.sa_announce_full_moon then return end
	local moonstorm_active = false

	inst:ListenForEvent("ms_stormchanged", function(_, data)
		if type(data) ~= "table" then return end
		if data.stormtype == "moonstorm" then
			moonstorm_active = data.setting
			if data.setting then
				announce("Lunar storm is happening!")
			end
		end
	end)

	local function announce_phase(msg)
		inst:DoTaskInTime(1, function()
			if moonstorm_active or not inst:IsValid() then return end
			announce(msg)
		end)
	end

	local function on_moon_phase(_, phase)
		if moonstorm_active then return end
		if phase == "new" then
			announce_phase("Today is new moon!")
		elseif phase == "full" then
			announce_phase("Today is full moon!")
		end
	end

	inst:WatchWorldState("moonphase", on_moon_phase)
	logSystemLoaded("Moon detector")
end

-- ============================================================
-- 4. RIFTS
-- ============================================================
local RIFT_PORTALS = {
	lunarrift_portal = {
		label = "Lunar rift",
		open_msg = "Lunar rift is open!",
		close_msg = "Lunar rift has closed!",
		-- DST's lunar portal has no scheduled close timer.
		close_timer = nil,
	},
	shadowrift_portal = {
		label = "Shadow rift",
		open_msg = "Shadow rift is open!",
		close_msg = "Shadow rift has closed!",
		close_timer = "close",
	},
}

local function setup_rift_portal(prefab, info)
	AddPrefabPostInit(prefab, function(inst)
		if not cfg.sa_announce_rift then return end

		mark_loaded_entities(inst)
		inst:ListenForEvent("onremove", function()
			announce(info.close_msg)
		end)

		inst:DoTaskInTime(0, function()
			if inst._sa_loaded_from_save or not inst:IsValid() then return end
			announce(info.open_msg)

			if info.close_timer then
				inst:DoTaskInTime(5, function()
					if not inst:IsValid() then return end
					local timer = inst.components.timer
					if timer and timer.GetTimeLeft then
						local t = timer:GetTimeLeft(info.close_timer)
						if type(t) == "number" and t > 0 then
							local end_day = get_day_in_seconds(t)
							announce(string.format("%s will close on day %d (%s)", info.label, end_day, formatTime(t)))
						end
					end
				end)
			end
		end)
	end)
end

local function setup_rifts(inst)
	if not cfg.sa_announce_rift then return end

	local function announce_unlock(label, enabled_method, active_method)
		inst:DoTaskInTime(0, function()
			if not inst:IsValid() then return end
			local rs = inst.components.riftspawner
			if not rs then return end
			if rs[enabled_method] and not rs[enabled_method](rs) then return end
			if rs[active_method] and rs[active_method](rs) then return end

			local timer = inst.components.worldsettingstimer
			local t = timer and timer.GetTimeLeft and timer:GetTimeLeft("rift_spawn_timer")
			if type(t) == "number" and t > 0 then
				announce(string.format("%s will open on day %d (%s)", label, get_day_in_seconds(t), formatTime(t)))
			end
		end)
	end

	inst:ListenForEvent("lunarrift_opened", function()
		announce_unlock("Lunar rift", "GetLunarRiftsEnabled", "IsLunarPortalActive")
	end)
	inst:ListenForEvent("shadowrift_opened", function()
		announce_unlock("Shadow rift", "GetShadowRiftsEnabled", "IsShadowPortalActive")
	end)
	logSystemLoaded("Rift detector")
end

for prefab, info in pairs(RIFT_PORTALS) do
	setup_rift_portal(prefab, info)
end

-- ============================================================
-- 5. SEASONAL BOSS SPAWN
-- ============================================================
local function setup_seasonal(inst)
	if not cfg.sa_announce_seasonal then return end
	if inst:HasTag("cave") then return end

	local last_announced_season = inst.state and inst.state.season or nil

	local function on_season(_, season)
		if season == last_announced_season then return end
		last_announced_season = season

		local day = get_day()

		if season == "autumn" then
			local min, max = bearger_spawn_range()
			announce("Bearger will spawn between day " .. (day + min) .. " and " .. (day + max))

		elseif season == "winter" then
			local spawn_day = deerclops_first_spawn_day(day)
			if spawn_day then
				announce("Deerclops will spawn on day " .. spawn_day)
			end

		elseif season == "summer" then
			announce("Antlion will spawn on the first dry day of summer!")
		end
	end

	inst:WatchWorldState("season", on_season)
	logSystemLoaded("Season boss detector")
end

-- ============================================================
-- 6. HOUND ATTACK
-- ============================================================
local function setup_hound(inst)
	if not cfg.sa_announce_hound then return end
	local enemyName = inst:HasTag("cave") and "Worm" or "Hound"
	local hound_announced = false

	local function check_hound()
		if not inst:IsValid() then return end
		local hounded = inst.components.hounded
		if not hounded or not hounded.GetTimeToAttack then return end

		local t = hounded:GetTimeToAttack()
		if type(t) ~= "number" then return end

		local DAY = (GLOBAL.TUNING and GLOBAL.TUNING.TOTAL_DAY_TIME) or 480

		if t > 0 and t <= DAY then
			if not hound_announced then
				local tod = inst.state and inst.state.time or 0
				local time_left_today = (1 - tod) * DAY

				if t <= time_left_today then
					announce(string.format("%s attack is coming today! (%s)", enemyName, formatTime(t)))
				else
					announce(string.format("%s attack is coming tomorrow! (%s)", enemyName, formatTime(t)))
				end
				hound_announced = true
			end
		else
			hound_announced = false
		end
	end

	check_hound()
	inst:DoPeriodicTask(30, check_hound)
	logSystemLoaded("Hound predictor")
end

-- ============================================================
-- 7. RAIN / SNOW / LUNAR HAIL
-- ============================================================
local function setup_weather(inst)
	if not cfg.sa_when_rain_end then return end
	local is_cave = inst:HasTag("cave")
	local state_var = is_cave and "isacidraining" or "israining"

	local MOISTURE_RATES = {
		MIN = { autumn = 0.25, winter = 0.25, spring = 3, summer = 0.1 },
		MAX = { autumn = 1.0,  winter = 1.0,  spring = 3.75, summer = 0.5 },
	}

	local function get_label()
		if is_cave then return "Acid rain" end
		return inst.state.issnowing and "Snow" or "Rain"
	end

	local function get_remaining()
		local weather_net = is_cave
			and inst.net.components.caveweather
			or inst.net.components.weather
		if not weather_net or not weather_net.GetDebugString then return 0 end

		local dbgstr = weather_net:GetDebugString()
		if not dbgstr then return 0 end

		local _, _, moisture_s, floor_s, ceil_s, _, preciprate_s, peak_s =
			string.find(dbgstr, ".*moisture:%s?(%d+%.%d+)%s?%((%d+%.%d+)/(%d+%.%d+)%) %+ (%-?%d+%.%d+).*preciprate:%s?%((%d+%.%d+) of (%d+%.%d+)%).*")

		if not moisture_s then return 0 end

		local moisture = GLOBAL.tonumber(moisture_s)
		local floor    = GLOBAL.tonumber(floor_s)
		local ceil     = GLOBAL.tonumber(ceil_s)
		local rate     = GLOBAL.tonumber(preciprate_s)
		local peak     = GLOBAL.tonumber(peak_s)
		if not moisture or not floor or not ceil or not rate or not peak then return 0 end
		if ceil <= floor then return 0 end

		local total = 0
		local FRAME = GLOBAL.FRAMES or (1 / 30)
		local iterations = 0

		while moisture > floor and iterations < 100000 do
			if rate > 0 then
				local p = math.max(0, math.min(1, (moisture - floor) / (ceil - floor)))
				local r = 0.1 + 0.9 * math.sin(p * math.pi)
				rate = math.min(r, peak)
				moisture = math.max(moisture - rate * FRAME * 10, 0)
				total = total + FRAME
				iterations = iterations + 1
			else
				break
			end
		end

		return total
	end

	local function get_until_start()
		local state = inst.state
		local moisture = is_cave and state.cavemoisture or state.moisture
		local moistureceil = is_cave and state.cavemoistureceil or state.moistureceil
		if not moisture or not moistureceil then return 0 end

		local season = state.season
		local seasonprogress = state.seasonprogress
		local elapseddaysinseason = state.elapseddaysinseason
		local remainingdaysinseason = state.remainingdaysinseason

		if not remainingdaysinseason or remainingdaysinseason <= 0 then return 0 end
		if seasonprogress >= 1 then return 0 end
		if not MOISTURE_RATES.MIN[season] then return 0 end

		local totaldaysinseason = remainingdaysinseason / (1 - seasonprogress)
		local _totaldaysinseason = elapseddaysinseason + remainingdaysinseason
		local DAY = (GLOBAL.TUNING and GLOBAL.TUNING.TOTAL_DAY_TIME) or 480
		local remainingsecondsinday = DAY - (state.time * DAY)
		local totalseconds = 0

		while elapseddaysinseason < _totaldaysinseason do
			local moisturerate

			if season == "winter" and elapseddaysinseason == 2 then
				moisturerate = 50
			else
				local p = 1 - math.sin(math.pi * seasonprogress)
				moisturerate = MOISTURE_RATES.MIN[season] + p * (MOISTURE_RATES.MAX[season] - MOISTURE_RATES.MIN[season])
			end

			local _moisture = moisture + (moisturerate * remainingsecondsinday)

			if _moisture >= moistureceil then
				totalseconds = totalseconds + ((moistureceil - moisture) / moisturerate)
				break
			else
				moisture = _moisture
				totalseconds = totalseconds + remainingsecondsinday
				remainingsecondsinday = DAY
				elapseddaysinseason = elapseddaysinseason + 1
				remainingdaysinseason = remainingdaysinseason - 1
				seasonprogress = 1 - (remainingdaysinseason / totaldaysinseason)
			end
		end

		return totalseconds
	end

	local function on_rain_change(_, val)
		if val then
			inst:DoTaskInTime(5, function()
				if not inst:IsValid() then return end
				local secs = get_remaining()
				if secs > 0 then
					local lbl = get_label()
					local end_day = get_day_in_seconds(secs)
					announce(string.format("%s will end on day %d (%s)", lbl, end_day, formatTime(secs)))
				end
			end)
		else
			if is_cave then return end
			local secs = get_until_start()
			if secs > 0 then
				local start_day = get_day_in_seconds(secs)
				announce(string.format("Rain will start on day %d (%s)", start_day, formatTime(secs)))
			end
		end
	end

	inst:DoTaskInTime(5, function()
		if not inst:IsValid() then return end
		on_rain_change(nil, inst.state[state_var])
	end)
	inst:WatchWorldState(state_var, on_rain_change)
	logSystemLoaded(is_cave and "Acid rain predictor" or "Rain predictor")

	-- Lunar Hail and snow (surface only)
	if not is_cave then
		local lunar_hail_active = inst.state.islunarhailing == true

		local function on_lunar_hail(_, val)
			val = val == true
			if val == lunar_hail_active then return end
			lunar_hail_active = val

			if val then
				inst:DoTaskInTime(5, function()
					if not inst:IsValid() or not inst.state.islunarhailing then return end
					local level = inst.state.lunarhaillevel or 0
					local secs = level * (GLOBAL.TUNING.LUNARHAIL_EVENT_TIME / 100)
					if secs > 0 then
						announce(string.format("Lunar hail will end in %s", formatTime(secs)))
					end
				end)
			else
				announce("Lunar hail has stopped")
			end
		end

		local function on_snow_change(_, val)
			if inst.state.israining then
				inst:DoTaskInTime(5, function()
					if not inst:IsValid() then return end
					local secs = get_remaining()
					if secs > 0 then
						local lbl = val and "Snow" or "Rain"
						local end_day = get_day_in_seconds(secs)
						announce(string.format("%s will end on day %d (%s)", lbl, end_day, formatTime(secs)))
					end
				end)
			end
		end

		inst:WatchWorldState("islunarhailing", on_lunar_hail)
		logSystemLoaded("Lunar hail predictor")

		inst:DoTaskInTime(5, function()
			if not inst:IsValid() then return end
			on_snow_change(nil, inst.state.issnowing)
		end)
		inst:WatchWorldState("issnowing", on_snow_change)
		logSystemLoaded("Snowing predictor")
	end
end

-- ============================================================
-- 8. CAVE NIGHTMARE CYCLE
-- ============================================================
local function setup_nightmare(inst)
	if not cfg.sa_announce_nightmare then return end
	if not inst:HasTag("cave") then return end

	local last_phase = "none"

	local function on_phase_change(_, phase)
		if phase == "none" or phase == last_phase then return end
		last_phase = phase

		local state = inst.state
		local t = state.nightmaretime
		if type(t) ~= "number" or t <= 0 then return end

		local day = get_day_in_seconds(t)

		if phase == "warn" then
			announce(string.format("Nightmare is coming! Ends on day %d (%s)", day, formatTime(t)))
		elseif phase == "wild" then
			announce(string.format("Nightmare phase active! Ends on day %d (%s)", day, formatTime(t)))
		elseif phase == "dawn" then
			announce(string.format("Nightmare is ending! Calm on day %d (%s)", day, formatTime(t)))
		elseif phase == "calm" then
			announce(string.format("Calm phase! Lasts until day %d (%s)", day, formatTime(t)))
		end
	end

	on_phase_change(nil, inst.state.nightmarephase)
	inst:WatchWorldState("nightmarephase", on_phase_change)
	logSystemLoaded("Nightmare cycle predictor")
end

-- ============================================================
-- WORLD INITIALIZATION
-- ============================================================
setup_boss_hooks()

AddPrefabPostInit("world", function(inst)
	load_kills()
	logSystemLoaded("Kills save")

	setup_moon(inst)
	setup_rifts(inst)
	setup_seasonal(inst)
	setup_hound(inst)
	setup_weather(inst)
	setup_nightmare(inst)
end)
