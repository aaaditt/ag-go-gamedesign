"""test_shop — runs MonetizationService with a pretend Roblox around it.

Real money goes through that script, and Studio can't make a save fail or Roblox forget to
answer. Here both happen on purpose, on a clock that jumps, so it takes a second.

Checked: a receipt is only answered with "granted" after the grant was saved, a repeated
receipt counts once, a failed question about a pass is asked again, a free trial brings
nothing that is kept, and with every id at 0 Roblox is never asked anything.

Run:  python tools/test_shop.py        (needs bin/luau.exe)
"""
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

PRELUDE = r"""
local clock, sleeping = 0, {}
local task = {}
local function resume(co, ...)
	local ok, err = coroutine.resume(co, ...)
	if not ok then error(debug.traceback(co, tostring(err)), 0) end
end
function task.spawn(f, ...) resume(coroutine.create(f), ...) end
function task.wait(n) table.insert(sleeping, { at = clock + (n or 0), co = coroutine.running() }); return coroutine.yield() end
local function pass(seconds) -- lets time go by
	local stop = clock + seconds
	while true do
		local best
		for i, s in sleeping do if s.at <= stop and (not best or s.at < sleeping[best].at) then best = i end end
		if not best then break end
		local s = table.remove(sleeping, best)
		clock = s.at
		resume(s.co)
	end
	clock = stop
end
local function signal()
	local s = { fns = {} }
	function s:Connect(f) table.insert(s.fns, f) end
	function s.fire(...) for _, f in s.fns do task.spawn(f, ...) end end
	return s
end
local function bindable()
	local b = { Event = signal(), log = {} }
	function b:Fire(...) table.insert(b.log, { ... }); b.Event.fire(...) end
	return b
end
local warnings = {}
local function warn(...) table.insert(warnings, table.concat({ ... }, " ")) end
local Instance = { new = bindable }
local Enum = { ProductPurchaseDecision = { PurchaseGranted = "GRANTED", NotProcessedYet = "LATER" } }
local function person(id)
	local p = { UserId = id, Name = "P" .. id, Parent = {}, attrs = {} }
	function p:SetAttribute(k, v) p.attrs[k] = v end
	return p
end

local function world(products, gamepasses, productCoins, here)
	clock, sleeping, warnings = 0, {}, {}
	local w = { calls = 0, saves = {}, save = function() return true end, owned = function() return { Owned = false } end, vip = function() return false end }
	local market = { PromptGamePassPurchaseFinished = signal() }
	function market:GetPassOwnershipAsync(p, id) w.calls += 1; return w.owned(p, id) end
	function market:UserOwnsGamePassAsync(id, pass_) w.calls += 1; return w.vip(id, pass_) end
	local players = { PlayerAdded = signal(), list = here or {} }
	function players:GetPlayers() return players.list end
	function players:GetPlayerByUserId(id) for _, p in players.list do if p.UserId == id then return p end end return nil end
	local grant = {}
	function grant:Invoke(player, what, receipt)
		table.insert(w.saves, { player = player, what = what, receipt = receipt, at = clock })
		return w.save(#w.saves)
	end
	w.milestones, w.players, w.market = bindable(), players, market
	local inStorage = { GrantPurchase = grant, MilestoneBus = w.milestones }
	local storage = { WaitForChild = function(_, name) return inStorage[name] end }
	local folder = { WaitForChild = function(_, name) return name end }
	local services = { MarketplaceService = market, Players = players, ServerStorage = storage, ReplicatedStorage = { WaitForChild = function() return folder end } }
	local game = { GetService = function(_, name) return services[name] end }
	local modules = { GameConfig = { products = products, gamepasses = gamepasses, productCoins = productCoins or {} }, Shop = SHOP }
	w.start = function() SERVICE(game, function(name) return modules[name] end) end
	w.receipt = function(product, id, who)
		local out = {}
		task.spawn(function()
			out.answer = market.ProcessReceipt({ PlayerId = who or 1, ProductId = product, PurchaseId = id })
			out.at = clock
		end)
		return out
	end
	return w
end
local NONE = { pouch = 0, crate = 0, cart = 0, vault = 0 }
local NO_PASS = { starterPack = 0, vipDoubleCoins = 0 }
local count = 0
local function check(what, ok) count += 1; if not ok then error("FAILED: " .. what, 0) end end
"""

TESTS = r"""
do -- every id 0
	local p = person(1)
	local w = world(NONE, NO_PASS, nil, { p })
	w.start()
	w.market.PromptGamePassPurchaseFinished.fire(p, 0, true)
	local r = w.receipt(0, "a")
	pass(500)
	check("ids 0: Roblox is not asked", w.calls == 0 and #w.saves == 0)
	check("ids 0: an unknown product stays open", r.answer == "LATER")
end
do -- the ordinary case, and the same receipt again
	local w = world({ pouch = 11, crate = 12, cart = 0, vault = 0 }, NO_PASS, { [99] = 1000 }, { person(1) })
	w.start()
	local a, b, c = w.receipt(11, "a"), w.receipt(11, "a"), w.receipt(99, "c")
	check("granted", a.answer == "GRANTED" and w.saves[1].what == 2500 and w.saves[1].receipt == "a")
	check("again: granted, counted once", b.answer == "GRANTED" and #w.milestones.log == 2)
	check("productCoins still works", c.answer == "GRANTED" and w.saves[3].what == 1000)
	check("not here", w.receipt(11, "d", 7).answer == "LATER" and #w.saves == 3)
end
do -- the save fails twice, and an error counts as a failure
	local w = world({ pouch = 11, crate = 0, cart = 0, vault = 0 }, NO_PASS, nil, { person(1) })
	w.save = function(n) if n == 1 then error("store down") end return n >= 3 end
	w.start()
	local r = w.receipt(11, "a")
	check("no answer before it is saved", r.answer == nil and #w.milestones.log == 0)
	pass(100)
	check("granted once saved", r.answer == "GRANTED" and r.at == 20 and #w.milestones.log == 1)
	check("always the same receipt", w.saves[1].receipt == "a" and w.saves[3].receipt == "a")
end
do -- it never saves; or they leave meanwhile
	local p = person(1)
	local w = world({ pouch = 11, crate = 0, cart = 0, vault = 0 }, NO_PASS, nil, { p })
	w.save = function() return false end
	w.start()
	local r = w.receipt(11, "a")
	pass(100)
	check("never saved: stays open", r.answer == "LATER" and #w.milestones.log == 0)
	local q = w.receipt(11, "b")
	p.Parent = nil
	pass(100)
	check("left: stays open", q.answer == "LATER")
end
do -- one id pasted twice
	local w = world({ pouch = 11, crate = 11, cart = 0, vault = 0 }, NO_PASS, nil, { person(1) })
	w.start()
	check("an id used twice is reported", #warnings == 1)
end
do -- starter pack: Roblox fails three times, then the save does
	local p = person(1)
	local w = world(NONE, { starterPack = 21, vipDoubleCoins = 0 }, nil, { p })
	w.owned = function() if w.calls <= 3 then error("no answer") end return { Owned = true, Active = true } end
	w.save = function(n) return n >= 3 end
	w.start()
	pass(13)
	check("not yet", p.attrs.HasStarterPack == nil)
	pass(300)
	local s = w.saves[1]
	check("asked until answered", p.attrs.HasStarterPack == true and w.calls == 4)
	check("given until saved", #w.saves == 3 and s.what.finish == "copper" and s.what.paint == "copperline" and s.what.once == "starter" and s.receipt == "pass_starter")
	check("joining is not a purchase", #w.milestones.log == 0)
end
do -- a free trial of the starter pack
	local p = person(1)
	local w = world(NONE, { starterPack = 21, vipDoubleCoins = 0 }, nil, { p })
	w.owned = function() return { Owned = false, Active = true } end
	w.start()
	w.market.PromptGamePassPurchaseFinished.fire(p, 21, true)
	pass(500)
	check("a trial gives nothing", #w.saves == 0 and p.attrs.HasStarterPack == nil)
end
do -- VIP bought in the game; Roblox goes on saying no for 20 seconds
	local p = person(1)
	local w = world(NONE, { starterPack = 0, vipDoubleCoins = 22 }, nil, { p })
	w.vip = function() return clock >= 20 end
	w.start()
	w.market.PromptGamePassPurchaseFinished.fire(p, 22, false)
	w.market.PromptGamePassPurchaseFinished.fire(p, 5, true)
	pass(1)
	check("cancelled, or another pass", w.calls == 1)
	w.market.PromptGamePassPurchaseFinished.fire(p, 22, true)
	pass(100)
	check("VIP arrives", p.attrs.VIPDoubleCoins == true and #w.saves == 0 and #w.milestones.log == 1)
end
do -- both checks on joining, for somebody who comes later
	local w = world(NONE, { starterPack = 21, vipDoubleCoins = 22 }, nil, {})
	w.owned, w.vip = function() return { Owned = true } end, function() return true end
	w.start()
	local p = person(2)
	w.players.PlayerAdded.fire(p)
	check("both", p.attrs.HasStarterPack and p.attrs.VIPDoubleCoins and #w.saves == 1)
end
print(count .. " checks passed")
"""


def wrapped(path: str) -> str:
    text = (ROOT / path).read_text(encoding="utf-8").replace("--!strict", "", 1)
    return text.replace("export type", "type")


def main() -> int:
    exe = ROOT / "bin" / "luau.exe"
    if not exe.exists():
        print("bin/luau.exe is missing: nothing was checked")
        return 2
    shop = "local SHOP = (function()\n" + wrapped("src/shared/Shop.lua") + "\nend)()\nlocal SERVICE\n"
    service = wrapped("src/server/MonetizationService.server.lua").replace("Shop.Item", "any")
    body = PRELUDE + "SERVICE = function(game, require)\n" + service + "\nend\n" + TESTS
    with tempfile.TemporaryDirectory() as folder:
        script = Path(folder) / "shop_test.luau"
        script.write_text(shop + body, encoding="utf-8")
        run = subprocess.run([str(exe), str(script)], capture_output=True, text=True, encoding="utf-8")
    print((run.stdout + run.stderr).strip())
    return 0 if run.returncode == 0 and "checks passed" in run.stdout else 1


if __name__ == "__main__":
    sys.exit(main())
