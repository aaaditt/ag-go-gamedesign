"""test_money - tries hard to lose or double a purchase.

Runs the game's own DataService, SaveRules and MonetizationService on two pretend servers that
share one data store, for thousands of random visits. Servers crash, writes fail before or
after they arrive, Roblox misses answers and hands receipts over again, players leave in the
middle of a purchase and turn up on the other server at once.

What must hold, whatever happens:
  - when Roblox hears "granted", those coins and that receipt are already in the saved file;
  - what a saved player is worth (coins and the parts bought with them) never goes down;
  - in the end every purchase was given exactly once, the starter pack's things included;
  - after a visit that ends normally, the saved file holds everything the player had.

Run:  python tools/test_money.py [runs]
"""
import re
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from test_rewards import SHARED  # noqa: E402

WORKERS = 4


def once(text: str, old: str, new: str) -> str:
    assert text.count(old) == 1, f"the harness changed: {old!r}"
    return text.replace(old, new)


def build() -> str:
    h = (ROOT / "tools/rewards_harness.luau").read_text(encoding="utf-8")
    # threads belong to a server; those of a crashed one never run again
    h = once(h, "args = table.pack(...) })", "args = table.pack(...), srv = current })")
    h = once(h, "		resume(item.thread, table.unpack(item.args, 1, item.args.n))",
             "		if not (item.srv and item.srv.dead) then\n			current = item.srv\n			resume(item.thread, table.unpack(item.args, 1, item.args.n))\n			current = nil\n		end")
    head, body = h.split("-- ============ instances ============")
    body = once(body, "local disk, meta, boards = {}, {}, {}", "local boards = {}")
    a, b = body.index("local function dataStore(data)"), body.index('local workspace = object("Workspace")')
    body = body[:a] + STORE + body[b:]
    body = once(body, 'return "this-server"', 'return "server-" .. srv.n')
    body = once(body, "	Players = Players, ServerStorage = ServerStorage,", "	Players = Players, ServerStorage = ServerStorage, MarketplaceService = srv.market,")
    body = once(body, "local modules, cache = {}, {}", "local cache = {}")
    body = once(body, "local closing = {}", "function Object:GetPlayerByUserId(id) for _, p in here do if p.UserId == id then return p end end return nil end\nlocal closing = {}")
    files = {f"Shared/{n}": ROOT / f"src/shared/{n}.lua" for n in SHARED}
    files |= {f"Shared/Routes/{p.stem}": p for p in (ROOT / "src/shared/Routes").glob("*.lua")}
    files["Server/SaveRules"] = ROOT / "src/server/SaveRules.lua"
    files["Server/Pack"] = ROOT / "src/server/Pack.lua"
    services = {"Server/DataService": "DataService", "Server/MonetizationService": "MonetizationService"}
    out = "local current\n" + head + "local disk, meta, modules = {}, {}, {}\n" + BEFORE

    def source(path: Path) -> str:
        return re.sub(r"^export type", "type", path.read_text(encoding="utf-8"), flags=re.M).replace("--!strict", "").replace("Shop.Item", "any")

    out += "local function newServer(srv)\ncurrent = srv\n" + body
    for name, path in files.items():
        out += f'\nmodules["{name}"] = function(script, require)\n{source(path)}\nend\n'
    for name, stem in services.items():
        out += f'\nmodules["{name}"] = function(script, require)\n{source(ROOT / f"src/server/{stem}.server.lua")}\nend\n'
    return out + SERVER_END + CASES


BEFORE = r"""
local seed = SEED
local function random() seed = (seed * 48271) % 2147483647; return seed / 2147483647 end
local function chance(p) return random() < p end
local function pick(list) return list[math.floor(random() * #list) + 1] end
local math = setmetatable({ random = function() return random() end }, { __index = math })
local trouble = 0 -- how often the store fails
local onWrite -- told about every write that arrived
"""

STORE = r"""
local function dataStore(data)
	return { UpdateAsync = function(_, key, change)
		task.wait(0.05 + random() * 0.6)
		if chance(trouble / 2) then error("the request never arrived") end
		local info = meta[key] and { GetMetadata = function() return table.clone(meta[key]) end } or nil
		if chance(0.1) then change(serial(data[key], key), info) end -- a conflict: Roblox asks once more
		local new, _, metadata = change(serial(data[key], key), info)
		if new ~= nil then
			local before = data[key]
			data[key], meta[key] = serial(new, key), metadata
			if onWrite and data == disk then onWrite(key, before, data[key]) end
		end
		task.wait(0.05 + random() * 0.6)
		if chance(trouble / 2) then error("written, but the answer got lost") end
	end }
end
"""

SERVER_END = r"""
	start("Server/DataService")
	start("Server/MonetizationService")
	srv.object, srv.here, srv.players, srv.storage, srv.closing, srv.remotes = object, here, Players, ServerStorage, closing, Remotes
	srv.parts = load_(node("Shared/KartParts"))
	srv.shop = load_(node("Shared/Shop"))
	srv.rules = load_(node("Server/SaveRules"))
	current = nil
	return srv
end
"""

CASES = r"""
local checks = 0
local function must(ok, what) checks += 1; if not ok then error("FAILED (seed " .. SEED .. "): " .. what, 0) end end
local USERS = 4
local servers, made = {}, 0
local where, player, receipts, bought = {}, {}, {}, {}
local worth, packIds
local stats = { crash = 0, bought = 0, again = 0, visits = 0, lateGrant = 0, packs = 0 }

local function as(srv, f, ...) local was = current; current = srv; f(...); current = was end

local PACK = CONFIG_STARTER
local hasPack = {} -- who bought the starter pack, and when
-- Roblox may fail to answer, and goes on saying no for a while after the purchase
local function ownsPack(p)
	task.wait(random())
	if chance(trouble / 2) then error("Roblox does not answer") end
	local since = hasPack[p.UserId]
	return since ~= nil and clockNow - since > 8
end

local function open(i)
	made += 1
	local srv = { n = made, market = {} }
	local function sig() local s = { list = {} }; function s:Connect(f) table.insert(s.list, f) end; function s:fire(...) for _, f in s.list do task.spawn(f, ...) end end; return s end
	srv.market.PromptGamePassPurchaseFinished = sig()
	srv.market.GetPassOwnershipAsync = function(_, p) return { Owned = ownsPack(p) } end
	srv.market.UserOwnsGamePassAsync = function() return false end
	servers[i] = newServer(srv)
	return srv
end

local function saved(user) return disk["p_" .. user] end

-- Roblox asks about an open receipt, and believes the answer unless it gets lost
local function deliver(srv, r)
	if r.closed then return end
	as(srv, task.spawn, function()
		task.wait(random() * 2)
		if r.closed or where[r.user] ~= srv then return end
		r.asked = (r.asked or 0) + 1
		if r.asked > 1 then stats.again += 1 end
		local answer = srv.market.ProcessReceipt({ PlayerId = r.user, ProductId = r.product, PurchaseId = r.id })
		if answer == "PurchaseGranted" then
			local file = saved(r.user)
			must(file and table.find(file.receipts, r.id), "granted before it was saved: " .. r.id)
			if r.asked > 1 then stats.lateGrant += 1 end
			if not chance(0.15) then r.closed = true end
		else
			must(answer == "NotProcessedYet", "a strange answer")
		end
	end)
end

local function join(user, i)
	local srv = servers[i]
	local p = srv.object("Player", "P" .. user)
	p.UserId, p.Parent, p.DisplayName = user, srv.players, "P" .. user
	where[user], player[user] = srv, p
	table.insert(srv.here, p)
	stats.visits += 1
	as(srv, function() srv.players.PlayerAdded:fire(p) end)
	for _, r in receipts do if r.user == user then deliver(srv, r) end end
end
local function goes(user)
	local srv, p = where[user], player[user]
	where[user], player[user] = nil, nil
	table.remove(srv.here, table.find(srv.here, p))
	rawset(p, "Parent", nil)
	as(srv, function() srv.players.PlayerRemoving:fire(p) end)
end
local function crash(i)
	stats.crash += 1
	servers[i].dead = true
	for user, srv in table.clone(where) do if srv == servers[i] then where[user], player[user] = nil, nil end end
	open(i)
end
-- a normal shutdown: everybody is sent off, and the server has 30 seconds
local function shutdown(i)
	local srv = servers[i]
	for user, s in table.clone(where) do if s == srv then goes(user) end end
	for _, f in srv.closing do as(srv, task.spawn, f) end
	task.delay(30, function() srv.dead = true end)
	open(i)
end
local function buy(user)
	local srv = where[user]
	if player[user]:GetAttribute("SaveReady") ~= true then return end -- the shop does not ask
	local n = math.floor(random() * #packIds) + 1
	local r = { id = "r" .. #receipts + 1, user = user, product = packIds[n].id, coins = packIds[n].coins }
	table.insert(receipts, r)
	bought[user] = (bought[user] or 0) + r.coins
	stats.bought += 1
	deliver(srv, r)
end
local function buyPack(user)
	if hasPack[user] or player[user]:GetAttribute("SaveReady") ~= true then return end
	hasPack[user] = clockNow
	local srv, p = where[user], player[user]
	as(srv, function() srv.market.PromptGamePassPurchaseFinished:fire(p, PACK, true) end)
end
local function spend(user)
	local srv = where[user]
	as(srv, function() srv.remotes.children.BuyPart.OnServerEvent:fire(player[user], pick(srv.parts.list or srv.partList).id) end)
end

local first = open(1)
open(2)
-- every part, whatever the module calls its list
local all = {}
for id, part in first.parts.byId do table.insert(all, part) end
table.sort(all, function(a, b) return a.id < b.id end)
for _, s in servers do s.partList = all end
local free = first.rules.default().ownedParts
function worth(file)
	local sum = file.coins
	for id in file.ownedParts do if not free[id] then sum += first.parts.byId[id].cost end end
	return sum
end
packIds = {}
do
	local config = first.config
	for _, item in first.shop.COINS do table.insert(packIds, { id = CONFIG_PRODUCTS[item.id], coins = item.coins }) end
end
onWrite = function(key, before, after)
	if before and before.grants.starter then must(after.grants.starter == true, key .. " lost the starter pack") end
	if before then must(worth(after) >= worth(before), ("%s went from %d down to %d"):format(key, worth(before), worth(after))) end
end

-- somebody who never buys shows what a first visit is worth by itself
join(9, 1); advance(30); goes(9); advance(30)
local base = worth(saved(9))
must(base >= 0 and next(meta.p_9) == nil, "the quiet player")

for step = 1, 400 do
	trouble = step % 60 < 15 and 0.7 or chance(0.3) and 0.25 or 0 -- now and then the store is nearly down
	local user = math.floor(random() * USERS) + 1
	local dice = random()
	if not where[user] then
		join(user, math.floor(random() * 2) + 1)
	elseif dice < 0.4 then
		buy(user)
		if chance(0.3) then goes(user) end -- gone in the same moment
	elseif dice < 0.42 then
		buyPack(user)
		if chance(0.5) then goes(user) end
	elseif dice < 0.55 then
		spend(user)
	elseif dice < 0.85 then
		goes(user)
		if chance(0.5) then join(user, math.floor(random() * 2) + 1) end
	elseif dice < 0.92 then
		crash(math.floor(random() * 2) + 1)
	elseif dice < 0.95 then
		shutdown(math.floor(random() * 2) + 1)
	end
	for _, s in servers do s.partList = all end
	advance(chance(0.4) and random() * 1.5 or random() * 40)
end

-- calm again: everybody comes back until Roblox has nothing left to deliver
trouble = 0
for user in table.clone(where) do goes(user) end
advance(700)
for _ = 1, 12 do
	for user = 1, USERS do join(user, user % 2 + 1) end
	advance(90)
	for user = 1, USERS do goes(user) end
	advance(60)
end
for _, r in receipts do must(r.closed, "never delivered: " .. r.id) end
for user = 1, USERS do
	local file = saved(user)
	local due = base + (bought[user] or 0)
	must(worth(file) == due, ("player %d is worth %d and should be %d"):format(user, worth(file), due))
	local got = file.grants.starter == true
	must(got == (hasPack[user] ~= nil), "player " .. user .. (got and " has a pack nobody paid for" or " paid for the starter pack and never got it"))
	if got then
		stats.packs += 1
		must(file.finishesOwned.copper == true, "the pack came without its finish")
		must(first.rules.paintEarned(file, "copperline"), "the pack came without its paint")
	end
	local seen = {}
	for _, id in file.receipts do must(not seen[id], "twice in the list"); seen[id] = true end
end

-- bought, gone at once and back before Roblox knows: it still comes during that visit
do
	local user = 20
	join(user, 1); advance(20)
	buyPack(user); goes(user); advance(1)
	join(user, 2); advance(120)
	must(player[user]:GetAttribute("StarterOwned") == true, "back at once, and no starter pack in that visit")
	goes(user); advance(20)
end

-- a normal visit keeps what was earned too, even when they leave right away
for i = 1, 20 do
	local user = i % USERS + 1
	join(user, i % 2 + 1)
	advance(20)
	local srv, p = where[user], player[user]
	as(srv, function() srv.storage.children.AdminCoinsBus:Fire(p, 137) end)
	local had = p:GetAttribute("Coins")
	goes(user)
	join(user, (i + 1) % 2 + 1) -- on the other server in the same second
	advance(40)
	must(player[user]:GetAttribute("Coins") == had, "rejoined with less than before")
	goes(user)
	advance(20)
	must(saved(user).coins == had, "the save has less than the player had")
end
print(("ok: %d checks, %d purchases, %d visits, %d crashes, %d handed over again, %d packs"):format(checks, stats.bought, stats.visits, stats.crash, stats.again, stats.packs))
"""


def main() -> int:
    exe = ROOT / "bin/luau.exe"
    if not exe.exists():
        print("bin/luau.exe is missing: nothing was tested")
        return 2
    runs = int(sys.argv[1]) if len(sys.argv) > 1 else 40
    config = (ROOT / "src/shared/GameConfig.lua").read_text(encoding="utf-8")
    products = re.search(r"products = (\{[^}]*\})", config).group(1)
    starter = re.search(r"starterPack = (\d+)", config).group(1)
    source = build()
    with tempfile.TemporaryDirectory() as tmp:
        def one(seed: int) -> str:
            file = Path(tmp) / f"run{seed}.luau"
            file.write_text(f"local SEED, CONFIG_PRODUCTS, CONFIG_STARTER = {seed}, {products}, {starter}\n" + source, encoding="utf-8")
            run = subprocess.run([str(exe), str(file)], capture_output=True, text=True, encoding="utf-8")
            return (run.stdout + run.stderr).strip()

        with ThreadPoolExecutor(WORKERS) as pool:
            results = list(pool.map(one, range(1, runs + 1)))
    bad = [r for r in results if not re.search(r"^ok: ", r, re.M)]
    for r in bad[:5]:
        print(r[-1500:])
    sums = [0] * 6
    for r in results:
        found = re.search(r"^ok: (\d+) checks, (\d+) purchases, (\d+) visits, (\d+) crashes, (\d+) handed over again, (\d+) ", r, re.M)
        if found:
            sums = [a + int(b) for a, b in zip(sums, found.groups())]
    print(f"{len(results) - len(bad)} of {len(results)} runs passed: {sums[0]} checks, {sums[1]} purchases, {sums[2]} visits, {sums[3]} crashes, {sums[4]} receipts handed over again, {sums[5]} starter packs")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
