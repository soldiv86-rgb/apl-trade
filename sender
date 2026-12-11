-- apl_autotrade_sender.lua  -- run on the ALT account(s)
local ROLE = "sender"

-- DEFAULTS: do not edit. Override from your loader with getgenv().TRADE_CONFIG = { ... } (see autotrade_config_example.lua)
local DEFAULTS = {
	-- Receiver is found automatically (the receiver script writes workspace/AutoTrade/receiver.txt).
	-- Optional overrides for different PCs / phones:
	TARGET_ID = nil,        -- e.g. 10857261465
	TARGET_NAME = nil,      -- e.g. "divsooo8"

	EGGS = {                -- every egg stack key the game defines is sent
		ENABLE = true,
		ONLY = nil,         -- e.g. { "sc_herox" } = only these
		EXCLUDE = {},       -- e.g. { sc_soulking = true }
		EXTRA_KEYS = {},    -- keys auto-discovery misses, e.g. { "egg", "ekey" } (check the startup log shows a count)
		KEEP = {},          -- per key amount to keep, e.g. { sc_herox = 1 }
		KEEP_DEFAULT = 0,
		MAX_PER_KEY = nil,
	},
	GEAR = {
		ENABLE = true,
		SKIP_EQUIPPED = true,   -- never send gear equipped by a character
		MIN_RARITY = 0,         -- r >= this
		MAX_RARITY = nil,       -- r <= this
		RARITIES = nil,         -- exact list of numbers, e.g. { 7 } (gear rarity names are not known: use numbers)
		SKIP_TYPES = {},        -- e.g. { eq_rd_gun = true }
		ONLY_MAPS = nil,        -- e.g. { "secret" } = only gear from the SECRET BOSS map (see autotrade_config_example.lua for all maps)
		SKIP_MAPS = nil,        -- e.g. { "twin", "void" }
		ONLY_TYPES = nil,       -- e.g. { eq_rd_gun = true, eq_rd_maw = true, eq_rd_heart = true } = send ONLY these gear types
	},
	PETS = {
		ENABLE = true,
		SKIP_EQUIPPED = true,   -- never send the pet in data.petId
		MIN_RARITY = 0,         -- Pets.Defs[k].rarity >= this
		MAX_RARITY = nil,
		RARITIES = nil,         -- exact list, numbers or "secret" (5) / "divine" (6), e.g. { "secret", "divine" }
		SKIP_KEYS = {},         -- e.g. { pet_bj_turtle = true }
	},

	MAX_ITEMS = nil,        -- cap items added per trade
	MAX_FAILS = 3,          -- rejected adds before it stops adding and readies
	ASK_EVERY = 20,         -- seconds between requests if one is ignored
	ASK_JITTER = 6,         -- random extra seconds so senders on different PCs do not collide
	COOLDOWN = 4,           -- seconds after the receiver frees up before anyone asks (trades have a ~3s cooldown)
	STAGGER = 3,            -- extra seconds per sender rank, so same-PC senders take turns         -- seconds between trade requests
	STALE = 60,             -- seconds before a silent trade state is dropped
	POLL = 1,
}

-- ============ CONFIG LOADER ============
-- getgenv().TRADE_CONFIG overrides DEFAULTS (same idea as APL_CONFIG in myscript.lua).
-- The last config is saved to workspace/AutoTrade/config_<UserId>.json, so a rejoin / autoexec run
-- that has no TRADE_CONFIG reuses it. Unknown keys (typos) print a warning.
local TRADE
do
	local HttpService = game:GetService("HttpService")
	local lp = game:GetService("Players").LocalPlayer
	local path = "AutoTrade/config_" .. tostring(lp.UserId) .. ".json"
	local SECTIONS = { EGGS = true, GEAR = true, PETS = true, ACCEPT = true }
	local SCHEMA = {
		TARGET_ID = true, TARGET_NAME = true, ALLOW_FROM = true, ACCEPT_ANY = true,
		MAX_ITEMS = true, MAX_FAILS = true, ASK_EVERY = true, ASK_JITTER = true, COOLDOWN = true, STAGGER = true, STALE = true, POLL = true,
		EGGS = { ENABLE = true, ONLY = true, EXCLUDE = true, EXTRA_KEYS = true, KEEP = true, KEEP_DEFAULT = true, MAX_PER_KEY = true },
		GEAR = { ENABLE = true, SKIP_EQUIPPED = true, MIN_RARITY = true, MAX_RARITY = true, RARITIES = true, SKIP_TYPES = true, ONLY_TYPES = true, ONLY_MAPS = true, SKIP_MAPS = true },
		PETS = { ENABLE = true, SKIP_EQUIPPED = true, MIN_RARITY = true, MAX_RARITY = true, RARITIES = true, SKIP_KEYS = true },
		ACCEPT = { eggs = true, gear = true, pets = true },
	}
	local function clone(t)
		local c = {}
		for k, v in pairs(t) do c[k] = type(v) == "table" and clone(v) or v end
		return c
	end

	local env = type(getgenv) == "function" and getgenv() or nil
	local user, source = nil, "defaults"
	if env and type(env.TRADE_CONFIG) == "table" then
		user, source = env.TRADE_CONFIG, "getgenv().TRADE_CONFIG"
		pcall(function()
			if makefolder and isfolder and not isfolder("AutoTrade") then makefolder("AutoTrade") end
			if writefile then writefile(path, HttpService:JSONEncode(user)) end
		end)
	elseif isfile and readfile then
		pcall(function()
			if isfile(path) then
				local d = HttpService:JSONDecode(readfile(path))
				if type(d) == "table" then user, source = d, "saved file " .. path end
			end
		end)
	end

	TRADE = clone(DEFAULTS)
	for k, v in pairs(user or {}) do
		if SCHEMA[k] == nil then
			warn("[TRADE] unknown config key '" .. tostring(k) .. "' (typo?)")
		elseif SECTIONS[k] and type(v) == "table" and type(TRADE[k]) == "table" then
			for k2, v2 in pairs(v) do
				if SCHEMA[k][k2] == nil then
					warn("[TRADE] unknown config key '" .. k .. "." .. tostring(k2) .. "' (typo?)")
				end
				TRADE[k][k2] = v2
			end
		else
			TRADE[k] = v
		end
	end
	print("[TRADE] config from " .. source)
end

-- ============ CORE (identical in sender and receiver) ============
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local LocalPlayer = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local DIR = "AutoTrade"

-- run id / stop
local RUN = "TRADE_RunId"
local runId = os.clock() + math.random()
LocalPlayer:SetAttribute(RUN, runId)
local conns = {}
local function alive()
	return LocalPlayer:GetAttribute(RUN) == runId
end
if getgenv then
	getgenv().TRADE_STOP = function()
		LocalPlayer:SetAttribute(RUN, 0)
		for _, c in ipairs(conns) do
			pcall(function() c:Disconnect() end)
		end
	end
end

local function log(...)
	local t = {}
	for i = 1, select("#", ...) do
		t[i] = tostring((select(i, ...)))
	end
	print("[TRADE/" .. ROLE .. "] " .. os.date("%H:%M:%S") .. " " .. table.concat(t, " "))
end
local function fail(msg)
	log("DISABLED - " .. msg)
end

if not (Remotes:FindFirstChild("Trade") and Remotes:FindFirstChild("TradeEv")) then
	return fail("Remotes.Trade / Remotes.TradeEv not found")
end
local TradeEv = Remotes.TradeEv

-- ---- game modules (sender only: needs the account data to know what it owns) ----
local UI, Pets, Defs, Equip
if ROLE == "sender" then
	local setthreadidentity_ = setthreadidentity or set_thread_identity or (syn and syn.set_thread_identity)
	if setthreadidentity_ then
		pcall(setthreadidentity_, 2)
	end
	local ok, err = pcall(function()
		UI = require(ReplicatedStorage.Client.UI)
		Pets = require(ReplicatedStorage.Shared.Pets)
		Defs = require(ReplicatedStorage.Shared.Defs)
		Equip = require(ReplicatedStorage.Shared.Equip)
	end)
	if not ok then
		return fail("cannot require game modules (executor needs setthreadidentity): " .. tostring(err))
	end
end

-- ---- helpers lifted from myscript.lua ----
local function getData() -- v72
	local ok, r = pcall(UI.Data)
	return ok and type(r) == "table" and r or nil
end
local function invoke(name, ...) -- v75
	local args = table.pack(...)
	local ok, r = pcall(function()
		return Remotes[name]:InvokeServer(table.unpack(args, 1, args.n))
	end)
	if not ok then return nil, tostring(r) end
	if type(r) ~= "table" then return nil, "bad reply" end
	if not r.ok then return nil, tostring(r.msg) end
	return r
end
local lastAt = {}
local function every(key, secs) -- v121
	local now = os.clock()
	if lastAt[key] and now - lastAt[key] < secs then return false end
	lastAt[key] = now
	return true
end
local function call(...)
	return invoke("Trade", ...)
end

-- ---- captured protocol (Remotes.Trade:InvokeServer) ----
--   ask   : ("ask", userId)                 yes  : ("yes", userId)
--   add   : ("add","egg",key,n)  ("add","gear",id)  ("add","pet",id)
--   ready : ("ready", true)
-- TradeEv: "request"{fromId,from,time}  "open"/"update"{partnerId,themReady,youReady,them,you,...}  "done"{got,gave}
-- side = { gear = {{id,r,t,l,s}}, eggs = {{k,n}}, pets = {{id,k,st,s}}, chars = {} }   (chars: add call not captured -> unsupported)

local function countItems(side)
	if type(side) ~= "table" then return 0 end
	local n = #(side.gear or {}) + #(side.pets or {})
	for _, e in ipairs(side.eggs or {}) do n += tonumber(e.n) or 1 end
	return n
end
local function hasId(list, id)
	for _, x in ipairs(list or {}) do
		if x.id == id then return true end
	end
	return false
end

-- ---- file registry (links sender <-> receiver on the same PC without hardcoded ids) ----
local fsOK = (writefile and readfile and isfile and makefolder and isfolder) and true or false
local function fsWrite(name, text)
	if not fsOK then return end
	pcall(function()
		if not isfolder(DIR) then makefolder(DIR) end
		writefile(DIR .. "/" .. name, text)
	end)
end
local function fsReadJson(name)
	if not fsOK then return nil end
	local ok, r = pcall(function()
		if isfile(DIR .. "/" .. name) then
			return HttpService:JSONDecode(readfile(DIR .. "/" .. name))
		end
	end)
	return ok and type(r) == "table" and r or nil
end

-- ---- sender: what this account would give ----
local E = TRADE.EGGS or {}
local G = TRADE.GEAR or {}
local P = TRADE.PETS or {}
local keylist = {}
local gearSet, petSet = nil, nil -- exact-rarity sets built at startup from GEAR.RARITIES / PETS.RARITIES
local mapOnly, mapSkip = nil, nil -- sets of Equip.Defs[type].map names built from GEAR.ONLY_MAPS / SKIP_MAPS
local function mapOk(t) -- gear type -> its source map ("secret", "raid", "void", ...), from Equip.Defs
	if not mapOnly and not mapSkip then return true end
	local d = Equip and type(Equip.Defs) == "table" and Equip.Defs[t]
	local m = type(d) == "table" and d.map or nil
	if mapOnly and not (m and mapOnly[m]) then return false end
	if mapSkip and m and mapSkip[m] then return false end
	return true
end

-- Rarity is a NUMBER in the game data. Only these names are confirmed from myscript.lua
-- (pets: rarity >= 5 is logged as "secret+", >= 6 as "Divine"). Anything else must be given as a number.
local PET_RARITY_NAMES = { secret = 5, divine = 6 }
local function rarityList(list, names) -- -> set | nil, badValue
	local set = {}
	for _, v in ipairs(list) do
		local n = tonumber(v) or (names and names[tostring(v):lower()])
		if not n then return nil, tostring(v) end
		set[n] = true
	end
	return set
end
local function rarityOk(C, r, set)
	r = tonumber(r) or 0
	if r < (C.MIN_RARITY or 0) then return false end
	if C.MAX_RARITY and r > C.MAX_RARITY then return false end
	if set and not set[r] then return false end
	return true
end
local function fmtCounts(counts, sample)
	local ks = {}
	for r in pairs(counts) do ks[#ks + 1] = r end
	table.sort(ks)
	local out = {}
	for _, r in ipairs(ks) do
		out[#out + 1] = ("r%d=%d%s"):format(r, counts[r], sample and sample[r] and (" (" .. sample[r] .. ")") or "")
	end
	return #out > 0 and table.concat(out, ", ") or "-"
end

local function eggCount(data, key)
	local ok, n = pcall(Pets.Eggs, data, key)
	return ok and tonumber(n) or 0
end

local function refreshKeys() -- every egg stack key the game defines (same enumeration the main script uses for "secret use")
	local set, list = {}, {}
	local function add(k)
		if type(k) == "string" and not set[k] and not (E.EXCLUDE or {})[k] then
			set[k] = true
			list[#list + 1] = k
		end
	end
	if E.ONLY then
		for _, k in ipairs(E.ONLY) do add(k) end
	else
		for _, charKey in ipairs(type(Defs.CharKeys) == "table" and Defs.CharKeys or {}) do
			local ok, s = pcall(function() return Pets.SecretStack and Pets.SecretStack(charKey) end)
			if ok and type(s) == "table" then add(s.key) end
			local L = Pets.LimitedStacks and Pets.LimitedStacks[charKey]
			if type(L) == "table" then add(L.key) end
		end
		for _, k in ipairs(E.EXTRA_KEYS or {}) do add(k) end
	end
	keylist = list
end

local function sortedIds(t)
	local ids = {}
	for id in pairs(t) do ids[#ids + 1] = id end
	table.sort(ids, function(a, b) return tostring(a) < tostring(b) end)
	return ids
end

local function equippedGear(data) -- data.equip[char][slot] = gearId
	local set = {}
	for _, slots in pairs(type(data.equip) == "table" and data.equip or {}) do
		if type(slots) == "table" then
			for _, gid in pairs(slots) do
				if gid ~= "" then set[gid] = true end
			end
		end
	end
	return set
end

local function pending(data) -- [{kind, uid, key|id, n}]
	local list = {}
	if E.ENABLE ~= false then
		for _, k in ipairs(keylist) do
			local keep = (E.KEEP or {})[k]
			if keep == nil then keep = E.KEEP_DEFAULT or 0 end
			local give = eggCount(data, k) - keep
			if E.MAX_PER_KEY then give = math.min(give, E.MAX_PER_KEY) end
			if give > 0 then list[#list + 1] = { kind = "egg", key = k, n = give, uid = "egg:" .. k } end
		end
	end
	if G.ENABLE ~= false and type(data.gear) == "table" then
		local eq = G.SKIP_EQUIPPED ~= false and equippedGear(data) or {}
		for _, id in ipairs(sortedIds(data.gear)) do
			local g = data.gear[id]
			if type(g) == "table" and not eq[id] and rarityOk(G, g.r, gearSet)
				and mapOk(g.t) and not (G.SKIP_TYPES or {})[g.t] and (not G.ONLY_TYPES or G.ONLY_TYPES[g.t]) then
				list[#list + 1] = { kind = "gear", id = id, uid = "gear:" .. tostring(id) }
			end
		end
	end
	if P.ENABLE ~= false and type(data.petBag) == "table" then
		for _, id in ipairs(sortedIds(data.petBag)) do
			local p = data.petBag[id]
			if type(p) == "table" and not (P.SKIP_EQUIPPED ~= false and id == data.petId)
				and not (P.SKIP_KEYS or {})[p.k] then
				local d = Pets.Defs and Pets.Defs[p.k]
				if rarityOk(P, d and d.rarity, petSet) then
					list[#list + 1] = { kind = "pet", id = id, uid = "pet:" .. tostring(id) }
				end
			end
		end
	end
	return list
end

local function addArgs(it)
	if it.kind == "egg" then return { "add", "egg", it.key, it.n } end
	return { "add", it.kind, it.id } -- "gear" / "pet"
end
local function isOffered(st, it)
	local you = st.you or {}
	if it.kind == "egg" then
		for _, e in ipairs(you.eggs or {}) do
			if e.k == it.key and (tonumber(e.n) or 0) >= it.n then return true end
		end
		return false
	end
	return hasId(it.kind == "gear" and you.gear or you.pets, it.id)
end

-- ---- receiver: what it agrees to receive ----
local function acceptable(side)
	if type(side) ~= "table" then return false end
	if type(side.chars) == "table" and next(side.chars) ~= nil then return false end -- chars unsupported
	local A = TRADE.ACCEPT or {}
	if A.eggs == false and next(side.eggs or {}) ~= nil then return false end
	if A.gear == false and next(side.gear or {}) ~= nil then return false end
	if A.pets == false and next(side.pets or {}) ~= nil then return false end
	return countItems(side) > 0
end

-- ---- shared trade state ----
local state, stateAt, stateVer, actedVer = nil, 0, 0, 0
local tradeGen, filledGen, filling, cdGen = 0, -1, false, -1
local acceptAt, freeSince = -1e9, os.time()
local publish = function() end -- receiver: writes AutoTrade/receiver.txt (busy flag) so senders take turns

-- ---- startup validation (no guessed values) ----
local resolveTarget = function() return nil end
local senderRank = function() return 0 end
local allowedSender = function() return false end

if ROLE == "sender" then
	local boot
	for _ = 1, 30 do
		boot = getData()
		if boot then break end
		task.wait(1)
	end
	if not boot then return fail("player data not ready") end
	if G.RARITIES then
		local bad
		gearSet, bad = rarityList(G.RARITIES, nil)
		if not gearSet then return fail("GEAR.RARITIES: '" .. bad .. "' is not a number (gear rarity names are unknown - use numbers, see the rarity line in the log)") end
	end
	if P.RARITIES then
		-- names: Defs.Rarities (Rare/Epic/Legendary/Mythic = 1-4, from the game data) + secret/divine (5/6, from myscript.lua)
		local names = {}
		for k, v in pairs(PET_RARITY_NAMES) do names[k] = v end
		for i, r in pairs(type(Defs.Rarities) == "table" and Defs.Rarities or {}) do
			if type(r) == "table" and type(r.name) == "string" and tonumber(i) then names[r.name:lower()] = tonumber(i) end
		end
		local bad
		petSet, bad = rarityList(P.RARITIES, names)
		if not petSet then return fail("PETS.RARITIES: '" .. bad .. "' is unknown - use a number, or rare/epic/legendary/mythic/secret/divine") end
	end
	do -- gear source maps (Equip.Defs[type].map), e.g. "secret" = SECRET BOSS, "raid" = RAID BOSS
		local function nameSet(list)
			local s = {}
			for _, v in ipairs(list) do s[tostring(v):lower()] = true end
			return s
		end
		if G.ONLY_MAPS then mapOnly = nameSet(G.ONLY_MAPS) end
		if G.SKIP_MAPS then mapSkip = nameSet(G.SKIP_MAPS) end
		local known = type(Equip.Maps) == "table" and Equip.Maps or nil
		if known then
			local list = {}
			for k in pairs(known) do list[#list + 1] = tostring(k) end
			table.sort(list)
			for _, set in ipairs({ mapOnly or {}, mapSkip or {} }) do
				for name in pairs(set) do
					if known[name] == nil then
						return fail("GEAR map '" .. name .. "' unknown. Known: " .. table.concat(list, ", "))
					end
				end
			end
		end
	end
	do -- what this account owns per rarity number, so you can pick numbers for the config
		local gc, pc, sample = {}, {}, {}
		for _, x in pairs(type(boot.gear) == "table" and boot.gear or {}) do
			local r = tonumber(type(x) == "table" and x.r) or 0
			gc[r] = (gc[r] or 0) + 1
		end
		for _, x in pairs(type(boot.petBag) == "table" and boot.petBag or {}) do
			local d = type(x) == "table" and Pets.Defs and Pets.Defs[x.k]
			local r = tonumber(d and d.rarity) or 0
			pc[r] = (pc[r] or 0) + 1
			sample[r] = sample[r] or tostring(d and d.name or (type(x) == "table" and x.k))
		end
		log("gear by rarity: " .. fmtCounts(gc))
		local tc, tl = {}, {}
		for _, x in pairs(type(boot.gear) == "table" and boot.gear or {}) do
			if type(x) == "table" and x.t then tc[x.t] = (tc[x.t] or 0) + 1 end
		end
		for t, n in pairs(tc) do tl[#tl + 1] = { t = t, n = n } end
		table.sort(tl, function(a, b)
			if a.n ~= b.n then return a.n > b.n end
			return a.t < b.t
		end)
		local parts = {}
		for i = 1, math.min(#tl, 20) do parts[i] = tl[i].t .. "=" .. tl[i].n end
		log("gear types: " .. (#parts > 0 and table.concat(parts, ", ") or "-"))
		log("pets by rarity: " .. fmtCounts(pc, sample))
	end
	if E.ENABLE ~= false then
		refreshKeys()
		for _, k in ipairs(keylist) do
			local ok, n = pcall(Pets.Eggs, boot, k)
			if not ok or tonumber(n) == nil then
				return fail("Pets.Eggs cannot read key '" .. k .. "'")
			end
		end
	end
	local nPets, nGear = 0, 0
	for _ in pairs(type(boot.petBag) == "table" and boot.petBag or {}) do nPets += 1 end
	for _ in pairs(type(boot.gear) == "table" and boot.gear or {}) do nGear += 1 end
	log(("egg keys %d | gear %d | pets %d | tradable now %d"):format(#keylist, nGear, nPets, #pending(boot)))

	-- position among live senders on this PC (sorted by UserId); used to stagger requests
	senderRank = function()
		if not (fsOK and listfiles and isfolder(DIR)) then return 0 end
		local ok, files = pcall(listfiles, DIR)
		if not ok or type(files) ~= "table" then return 0 end
		local ids = {}
		for _, p in ipairs(files) do
			local id = tostring(p):match("sender_(%d+)%.txt$")
			if id then
				id = tonumber(id)
				local okr, txt = pcall(readfile, p)
				local t = okr and tonumber(txt) or 0
				if id == LocalPlayer.UserId or os.time() - t < 150 then ids[#ids + 1] = id end
			end
		end
		table.sort(ids)
		for i, id in ipairs(ids) do
			if id == LocalPlayer.UserId then return i - 1 end
		end
		return 0
	end

	local nameCache
	resolveTarget = function()
		if TRADE.TARGET_ID then return TRADE.TARGET_ID end
		if TRADE.TARGET_NAME then
			if not nameCache then
				local ok, id = pcall(Players.GetUserIdFromNameAsync, Players, TRADE.TARGET_NAME)
				if ok and id then nameCache = id end
			end
			return nameCache
		end
		local r = fsReadJson("receiver.txt")
		if r and tonumber(r.id) and os.time() - (tonumber(r.t) or 0) < 120 then
			return tonumber(r.id)
		end
		return nil
	end
	if not (TRADE.TARGET_ID or TRADE.TARGET_NAME or fsOK) then
		return fail("no receiver known: set TARGET_ID/TARGET_NAME or use an executor with file functions")
	end
	task.spawn(function()
		while alive() do
			fsWrite("sender_" .. LocalPlayer.UserId .. ".txt", tostring(os.time()))
			task.wait(60)
		end
	end)
else
	-- incoming requests are blocked unless the "trades" option is on
	local Setting = Remotes:FindFirstChild("Setting")
	if Setting then Setting:FireServer("opt", { "trades", true }) end

	local allow = {}
	for _, id in ipairs(TRADE.ALLOW_FROM or {}) do allow[id] = true end
	local registry = {}
	local canScan = (fsOK and listfiles) and true or false
	if not (TRADE.ACCEPT_ANY or next(allow) or canScan) then
		return fail("no way to know senders: set ALLOW_FROM, ACCEPT_ANY, or use an executor with listfiles")
	end
	local function scan()
		if not (canScan and isfolder(DIR)) then return end
		local ok, files = pcall(listfiles, DIR)
		if not ok or type(files) ~= "table" then return end
		local new = {}
		for _, p in ipairs(files) do
			local id = tostring(p):match("sender_(%d+)%.txt$")
			if id then new[tonumber(id)] = true end
		end
		registry = new
	end
	allowedSender = function(id)
		return TRADE.ACCEPT_ANY == true or allow[id] == true or registry[id] == true
	end
	publish = function()
		fsWrite("receiver.txt", HttpService:JSONEncode({
			id = LocalPlayer.UserId, name = LocalPlayer.Name, t = os.time(),
			busy = (state ~= nil) or (os.clock() - acceptAt < 10),
			freeSince = freeSince,
		}))
	end
	task.spawn(function()
		while alive() do
			publish()
			scan()
			if Setting and every("opt", 60) then Setting:FireServer("opt", { "trades", true }) end
			task.wait(5)
		end
	end)
end

-- ---- event state ----
local seen = {}

conns[#conns + 1] = TradeEv.OnClientEvent:Connect(function(kind, data)
	if kind == "request" then
		if ROLE == "receiver" and type(data) == "table" and allowedSender(data.fromId)
			and (not state or os.clock() - stateAt > 15) and os.clock() - acceptAt >= 10 then
			acceptAt = os.clock() -- one accept in flight at a time (several senders may ask together)
			publish()
			task.spawn(function()
				local r, e = call("yes", data.fromId)
				log("accept", tostring(data.from or data.fromId), r and "ok" or e)
			end)
		end
	elseif kind == "open" or kind == "update" then
		if type(data) == "table" then
			local newTrade = kind == "open" or not state
			if newTrade then tradeGen += 1 end
			if data.countdown and cdGen ~= tradeGen then
				cdGen = tradeGen
				log(("both ready, countdown %.1fs - leaving the trade alone"):format(tonumber(data.countdown) or 0))
			end
			state, stateAt, stateVer = data, os.clock(), stateVer + 1
			if newTrade then publish() end
		end
	elseif kind == "done" then
		state, stateVer, freeSince = nil, stateVer + 1, os.time()
		publish()
		lastAt["ask"] = nil -- turn-taking (receiver busy flag + COOLDOWN + rank stagger) decides when to ask next
		log(("done: got %d, gave %d items"):format(countItems(type(data) == "table" and data.got or nil), countItems(type(data) == "table" and data.gave or nil)))
	elseif not seen[kind] then
		seen[kind] = true
		log("unhandled TradeEv '" .. tostring(kind) .. "' (send me its payload if a trade hangs after it)")
	end
end)

-- ---- sender: put everything in, then ready ----
local function fill(gen)
	filling = true
	local ok, err = pcall(function()
		local data = getData()
		if not data then return end
		local added, fails = 0, 0
		local cap = tonumber(TRADE.MAX_ITEMS)
		local maxFails = tonumber(TRADE.MAX_FAILS) or 3
		for _, it in ipairs(pending(data)) do
			if gen ~= tradeGen or not state then return end
			if cap and added >= cap then break end
			if not isOffered(state, it) then
				local r, e = call(table.unpack(addArgs(it)))
				if r then
					added += 1
				else
					fails += 1
					log("add rejected", it.uid, e)
					if fails >= maxFails then break end -- slot cap / rule: stop spamming, trade what fits
				end
				task.wait(0.3)
			end
		end
		if gen ~= tradeGen or not state or state.youReady or state.countdown then return end
		if added > 0 or countItems(state.you) > 0 then
			local r, e = call("ready", true)
			log(("added %d, ready:"):format(added), r and "ok" or e)
		end
	end)
	filling = false
	if not ok then warn("[TRADE] fill: " .. tostring(err)) end
end

-- ---- worker ----
local askGap = tonumber(TRADE.ASK_EVERY) or 20
local function step()
	if state and os.clock() - stateAt > (TRADE.STALE or 60) then
		state, freeSince = nil, os.time()
		publish()
	end

	if ROLE == "sender" then
		local target = resolveTarget()
		if state then
			if not filling and filledGen ~= tradeGen and state.partnerId == target and not state.youReady
				and not state.countdown then
				filledGen = tradeGen
				task.spawn(fill, tradeGen)
			end
			return
		end
		local data = getData()
		if not data then return end
		if every("keys", 120) and E.ENABLE ~= false then refreshKeys() end
		if not target then
			if every("notarget", 60) then log("no receiver known yet (is the receiver script running?)") end
			return
		end
		if #pending(data) == 0 then return end
		if not Players:GetPlayerByUserId(target) then
			if every("notinserver", 60) then log("receiver " .. target .. " is not in this server") end
			return
		end
		-- take turns with the other senders: wait while the receiver is busy, then rank * STAGGER seconds after it frees up
		local rc = fsReadJson("receiver.txt")
		if rc and tonumber(rc.id) == target and os.time() - (tonumber(rc.t) or 0) < 30 then
			if rc.busy then return end
			local wait_ = (tonumber(TRADE.COOLDOWN) or 4) + senderRank() * (tonumber(TRADE.STAGGER) or 3)
			if os.time() - (tonumber(rc.freeSince) or 0) < wait_ then return end
		end
		if every("ask", askGap) then
			askGap = (TRADE.ASK_EVERY or 20) + math.random() * (tonumber(TRADE.ASK_JITTER) or 6)
			local r, e = call("ask", target)
			log("ask", target, r and "ok" or e)
		end
	else
		if not state or actedVer == stateVer then return end
		actedVer = stateVer
		local st = state
		if not allowedSender(st.partnerId) or st.youReady or st.countdown then return end
		if st.themReady and acceptable(st.them) then
			local r, e = call("ready", true)
			log(("ready (receiving %d items):"):format(countItems(st.them)), r and "ok" or e)
		end
	end
end

task.spawn(function()
	while alive() do
		local ok, err = pcall(step)
		if not ok then warn("[TRADE] step: " .. tostring(err)) end
		task.wait(TRADE.POLL or 1)
	end
end)

log("armed")
