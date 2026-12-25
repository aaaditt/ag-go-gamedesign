-- Just enough of Roblox to run SaveRules, DataService, AdminService and PlayClock as they are:
-- instances with attributes and events, a data store that refuses what the real one refuses, and
-- a clock the tests move by hand. test_rewards.py puts this in front of the real files.
local START = 20812 * 86400 + 3600 -- a Friday, one in the morning
local clockNow, dayShift = 1000, 0
local os = { clock = function() return clockNow end, time = function() return math.floor(START + clockNow - 1000) + dayShift * 86400 end }

local warnings = {}
local function warn(...) table.insert(warnings, table.concat({ ... }, " ")) end

-- ============ time ============
local queue, sequence = {}, 0
local function at(when, thread, ...)
	sequence += 1
	table.insert(queue, { when = when, order = sequence, thread = thread, args = table.pack(...) })
end
local function resume(thread, ...)
	local ok, why = coroutine.resume(thread, ...)
	if not ok then error("a script stopped: " .. tostring(why) .. "\n" .. debug.traceback(thread), 0) end
end
local task = {}
function task.spawn(f, ...)
	local thread = type(f) == "thread" and f or coroutine.create(f)
	resume(thread, ...)
	return thread
end
function task.delay(seconds, f, ...) at(clockNow + seconds, coroutine.create(f), ...) end
function task.defer(f, ...) task.delay(0, f, ...) end
function task.wait(seconds)
	at(clockNow + (seconds or 0.03), coroutine.running())
	return coroutine.yield() or seconds or 0.03
end
local function advance(seconds)
	local till = clockNow + seconds
	while true do
		local best
		for i, item in queue do
			if item.when <= till and (not best or item.when < queue[best].when or item.when == queue[best].when and item.order < queue[best].order) then best = i end
		end
		if not best then break end
		local item = table.remove(queue, best)
		clockNow = math.max(clockNow, item.when)
		resume(item.thread, table.unpack(item.args, 1, item.args.n))
	end
	clockNow = till
end

-- ============ values ============
-- what a data store or JSON can hold: a list without holes, or a map with string keys
local function serial(v, where)
	if type(v) ~= "table" then
		assert(v == nil or type(v) == "string" or type(v) == "boolean" or (type(v) == "number" and v == v and math.abs(v) < math.huge), "can't be saved: " .. where)
		return v
	end
	local out, list = {}, #v > 0
	for k, x in v do
		assert(type(k) == (list and "number" or "string"), "mixed keys can't be saved: " .. where .. "." .. tostring(k))
		out[k] = serial(x, where .. "." .. tostring(k))
	end
	return out
end
local function same(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then return a == b end
	for k, v in a do if not same(v, b[k]) then return false end end
	for k in b do if a[k] == nil then return false end end
	return true
end

local Color3 = { fromRGB = function(r, g, b) return { r, g, b } end }
local Vector3 = { new = function(x, y, z) return { X = x, Y = y, Z = z } end }
local Random = { new = function(seed)
	local state = seed
	return { NextInteger = function(_, low, high)
		state = (state * 1103515245 + 12345) % 2147483648
		return low + state // 65536 % (high - low + 1)
	end }
end }

-- ============ instances ============
local function signal()
	local s = { list = {} }
	function s:Connect(f) table.insert(s.list, f) end
	function s:fire(...) for _, f in table.clone(s.list) do task.spawn(f, ...) end end
	return s
end
local Object = {}
Object.__index = function(self, key)
	return Object[key] or rawget(self, "children")[key]
end
Object.__newindex = function(self, key, value)
	if key == "Parent" and value then rawset(self, "parent", value); value.children[self.Name] = self end
	rawset(self, key, value)
end
local function object(class, name)
	return setmetatable({ class = class, Name = name or class, children = {}, attributes = {}, changed = {}, sent = {},
		Event = signal(), OnServerEvent = signal(), OnClientEvent = signal() }, Object)
end
function Object:WaitForChild(name)
	return assert(self.children[name], "nothing called " .. name .. " in " .. self.Name)
end
function Object:FindFirstChild(name) return self.children[name] end
function Object:IsA(class) return class == self.class end
function Object:GetAttribute(name) return self.attributes[name] end
function Object:GetAttributeChangedSignal(name)
	self.changed[name] = self.changed[name] or signal()
	return self.changed[name]
end
function Object:SetAttribute(name, value)
	local old = self.attributes[name]
	self.attributes[name] = value
	if not same(old, value) and self.changed[name] then self.changed[name]:fire() end
end
function Object:Fire(...) table.insert(self.sent, { ... }); self.Event:fire(...) end
function Object:FireClient(player, message) table.insert(self.sent, { player, message }) end
function Object:Invoke(...) return self.OnInvoke(...) end
local Instance = { new = function(class) return object(class) end }

-- ============ data stores ============
local disk, meta, boards = {}, {}, {}
local storeFails = false
local function dataStore(data)
	return { UpdateAsync = function(_, key, change)
		task.wait(0.2)
		if storeFails then error("the store is down") end
		local info = meta[key] and { GetMetadata = function() return meta[key] end } or nil
		local new, _, metadata = change(serial(data[key], key), info)
		if new ~= nil then
			data[key], meta[key] = serial(new, key), metadata
		end
	end }
end

local workspace = object("Workspace")
local ServerStorage, Remotes, Players = object("ServerStorage"), object("Folder", "Remotes"), object("Players")
Players.PlayerAdded, Players.PlayerRemoving = signal(), signal()
local here = {}
function Object:GetPlayers() return table.clone(here) end
local closing = {}
local inStudio = false
local services = {
	Players = Players, ServerStorage = ServerStorage,
	RunService = { IsStudio = function() return inStudio end },
	HttpService = {
		GenerateGUID = function() return "this-server" end,
		JSONEncode = function(_, v) return serial(v, "json") end, -- attributes hold the table itself
		JSONDecode = function(_, v) return v end,
	},
	DataStoreService = {
		GetDataStore = function(_, name) assert(name == "WorksProfiles_v1", "the store was renamed"); return dataStore(disk) end,
		GetOrderedDataStore = function(_, name) boards[name] = boards[name] or {}; return dataStore(boards[name]) end,
	},
}
local game = { CreatorType = 1, CreatorId = 1, -- nobody in the cases is user 1
	 GetService = function(_, name) return assert(services[name], name) end, BindToClose = function(_, f) table.insert(closing, f) end }
local Enum = setmetatable({ CreatorType = { User = 1 } }, { __index = function() return setmetatable({}, { __index = function(_, k) return k end }) end })

-- ============ modules ============
local modules, cache = {}, {}
local function node(path)
	return setmetatable({}, { __index = function(_, k)
		if k == "Parent" then return node((path:gsub("/?[^/]*$", ""))) end
		if k == "WaitForChild" then return function(_, name) return node(path .. "/" .. name) end end
		return k == "path" and path or nil
	end })
end
local function load_(n)
	if cache[n.path] == nil then
		cache[n.path] = assert(modules[n.path], "no module " .. n.path)(node(n.path), load_)
	end
	return cache[n.path]
end
services.ReplicatedStorage = { WaitForChild = function(_, name) return name == "Remotes" and Remotes or node(name) end }

modules["Shared/DriverModel"] = function() return {} end
modules["Server/Bots"] = function() return { standings = function() return {} end } end
-- who is racing is what the test says
local runs, launched, finishedFns, heats = {}, {}, {}, {}
modules["Server/RaceState"] = function()
	return {
		get = function(p) return runs[p] end,
		isRacing = function(p) return runs[p] ~= nil and runs[p].racing end,
		elapsed = function(p) return clockNow - runs[p].startedAt end,
		atFinish = function(p) return runs[p].home end,
		currentHeat = function(p) return heats[p] end,
		finish = function(p) for _, f in finishedFns do f(p) end runs[p].racing = false end,
		onLaunch = function(f) table.insert(launched, f) end,
		onFinish = function(f) table.insert(finishedFns, f) end,
	}
end
local function start(path) task.spawn(function() modules[path](node(path), load_) end) end
