-- bin/luau.exe tools/launch_cases.luau : the launch button, used the way people use it
local Gate = require("../src/shared/LaunchGate")
local bad = 0
-- each step is "held locked launched"; the answers are joined with spaces
local function case(name, steps, want, before)
	local g, out, steam = Gate.new(), {}, 0
	for _, s in steps do
		if s == "reset" then
			Gate.reset(g)
		else
			local said = Gate.step(g, s:sub(1, 1) == "h", s:sub(2, 2) == "l", s:sub(3, 3) == "r", steam)
			steam = said == "start" and 0 or g.charging and steam + 0.15 or steam
			if said then table.insert(out, said) end
		end
	end
	local got = table.concat(out, " ")
	if got ~= want then bad += 1 end
	print((got == want and "ok   " or "FAIL ") .. name .. (got == want and "" or (": wanted '" .. want .. "', got '" .. got .. "'")))
end
case("press and let go", { "---", "h--", "h--", "---" }, "start go")
case("held right through the countdown", { "-l-", "hl-", "hl-", "h--", "h--", "---" }, "start go")
case("mashing during the countdown, held at GO", { "hl-", "-l-", "hl-", "h--", "---" }, "start go")
case("let go before GO, pressed after", { "hl-", "-l-", "---", "h--", "---" }, "start go")
case("let go before GO, never pressed", { "hl-", "-l-", "---", "---" }, "")
case("already charging when the lock comes down", { "h--", "hl-", "hl-", "h--", "---" }, "start cancel start go")
case("charging, lock, let go under it", { "h--", "hl-", "-l-", "---", "h--", "---" }, "start cancel start go")
case("still gliding when put back at the line, let go", { "h-r", "h-r", "reset", "h--", "h--", "---" }, "start cancel")
case("then a fresh press works", { "h-r", "reset", "h--", "---", "h--", "---" }, "start cancel start go")
case("held since the loading screen, and kept held", { "h-r", "h-r", "reset", "h--", "h--", "h--", "h--", "---" }, "start go")
case("held since the loading screen, into a countdown", { "h-r", "reset", "hl-", "hl-", "h--", "---" }, "start go")
case("chat opened while charging", { "h--", "-l-", "-l-", "---" }, "start cancel")
case("rig rebuilt while charging", { "h--", "reset", "h--", "---", "h--", "---" }, "start start cancel start go")
case("nothing during a race", { "h-r", "--r", "h-r" }, "")
if bad > 0 then error(bad .. " failed") end
