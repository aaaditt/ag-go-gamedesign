--!strict
-- Tidepool Tumble: the Old Lantern-Jaw, a fish the size of a harbour. Its lamp hangs in the
-- whirlpool, its jaws stand open at the bottom, and the road runs down its throat, between
-- its ribs, out of its blowhole and along its tail.

local Shapes = require(script.Parent.Parent:WaitForChild("SceneryShapes"))
local glow, bar, bend, crystal, shine = Shapes.glow, Shapes.bar, Shapes.bend, Shapes.crystal, Shapes.shine

local rgb = Color3.fromRGB
local v3 = Vector3.new

local BONE = rgb(232, 220, 200)
local OLD_BONE = rgb(196, 178, 170)
local FLESH = rgb(176, 70, 116)
local SOCKET = rgb(44, 34, 62)
local WATER = rgb(70, 186, 196)
local DEEP = rgb(58, 112, 176)
local FOAM = rgb(226, 246, 244)
local LURE = rgb(255, 214, 120)
local PINK = rgb(255, 120, 186)
local CORAL = rgb(236, 96, 128)
local GLASS = Enum.Material.Glass
local LIME = Enum.Material.Limestone

return function(ctx)
	local kit = ctx.kit
	local decor, blob = kit.decor, kit.ellipsoid

	local function sheet(size: Vector3, cf: CFrame, color: Color3, clear: number)
		local p = decor(ctx.folder, size, cf, color, GLASS)
		p.Transparency = clear
		p.CastShadow = false
		return p
	end

	-- a glass breaker curling over the half pipe from the outside of the bend
	local CURL = { v3(-54, -46, 0), v3(-62, 4, 0), v3(-56, 46, 0), v3(-34, 76, 0), v3(0, 88, 0), v3(26, 78, 0) }
	for i = 0, 8 do
		local base = ctx.at("wave", 40 + i * 40)
		local swell = 0.55 + 0.45 * math.sin(math.pi * (i + 1) / 10) -- rises, then falls away
		local last = math.max(3, math.floor(1 + 5 * swell))
		for k = 1, math.min(last, #CURL - 1) do
			local a, b = CURL[k], CURL[k + 1]
			local mid, along = (a + b) / 2, b - a
			local lean = math.atan2(along.Y, along.X)
			sheet(v3(along.Magnitude + 3, 5 - k * 0.6, 51), base * CFrame.new(mid) * CFrame.Angles(0, 0, lean), k % 2 == 0 and WATER or DEEP, 0.3)
		end
		local crest = CURL[math.min(last, #CURL - 1) + 1]
		for k = -1, 1 do
			decor(ctx.folder, Vector3.one * (13 - math.abs(k) * 3), base * CFrame.new(crest + v3(0, 5, k * 15)), FOAM, Enum.Material.SmoothPlastic, kit.BALL)
		end
	end
	ctx.flush()

	-- the great jelly the wall ride goes round
	local eye = ctx.level("jelly", 200) * CFrame.new(-131, 6, 0)
	local bell = blob(ctx.folder, v3(128, 96, 128), eye * CFrame.new(0, 34, 0), rgb(206, 104, 170), Enum.Material.SmoothPlastic)
	bell.Transparency = 0.4
	blob(ctx.folder, v3(66, 48, 66), eye * CFrame.new(0, 38, 0), PINK, Enum.Material.Neon)
	decor(ctx.folder, v3(8, 134, 134), eye * CFrame.new(0, 22, 0) * kit.UP, rgb(255, 176, 214), Enum.Material.SmoothPlastic, kit.CYL)
	for i = 1, 10 do
		local spin = eye * CFrame.Angles(0, i * math.pi / 5, 0)
		bend(ctx.folder, spin, { v3(56, 20, 0), v3(48, -24, 8), v3(58, -62, -6), v3(46, -104, 4) }, 5, 2, i % 2 == 0 and PINK or rgb(160, 132, 255), Enum.Material.Neon)
		blob(ctx.folder, v3(12, 8, 12), spin * CFrame.new(40, 70, 0), rgb(255, 226, 240), Enum.Material.SmoothPlastic)
	end
	local small: { BasePart } = {}
	for i = 1, 6 do
		local spot = eye * CFrame.Angles(0, i * math.pi / 3, 0) * CFrame.new(70, 96 + (i % 2) * 14, 0)
		table.insert(small, blob(ctx.folder, v3(18, 14, 18), spot, WATER, Enum.Material.SmoothPlastic))
		table.insert(small, blob(ctx.folder, v3(9, 8, 9), spot, rgb(110, 255, 226), Enum.Material.Neon))
		table.insert(small, bar(ctx.folder, spot, v3(0, -4, 0), v3(0, -24, 0), 1.6, rgb(110, 255, 226), Enum.Material.Neon))
	end
	local hub = decor(ctx.folder, v3(4, 4, 4), eye * CFrame.new(0, 96, 0), PINK, Enum.Material.SmoothPlastic)
	kit.spinner(ctx.folder, hub, small, Vector3.yAxis, 0.25)
	ctx.flush()

	-- a coral tree on the island between the long way and the short
	local isle = ctx.level("reef", 315) * CFrame.new(-66, 0, 0)
	bar(ctx.folder, isle, v3(0, -120, 0), v3(0, 58, 0), 20, CORAL, Enum.Material.Sand)
	for i = 1, 6 do
		local spin = isle * CFrame.Angles(0, i * math.pi / 3, 0)
		local up = 26 + (i % 3) * 9
		bend(ctx.folder, spin, { v3(0, up, 0), v3(20, up + 14, 0), v3(27, up + 46, 0) }, 9, 6, i % 2 == 0 and CORAL or rgb(255, 138, 92), Enum.Material.Sand)
		glow(ctx.folder, Vector3.one * 8, spin * CFrame.new(27, up + 50, 0), LURE, kit.BALL)
	end
	ctx.flush()

	-- the whirlpool's eye: spinning water round the fish's own lamp
	local eyeLow = ctx.level("jaws", -70) * CFrame.new(-74, 0, 0)
	for ring = 0, 4 do
		local wide, y = 17 + ring * 5, -10 + ring * 44
		local arms: { BasePart } = {}
		for i = 1, 8 do
			local spin = eyeLow * CFrame.new(0, y, 0) * CFrame.Angles(0, i * math.pi / 4 + ring * 0.4, 0)
			table.insert(arms, sheet(v3(4, 34, wide * 0.72), spin * CFrame.new(wide, 0, 0) * CFrame.Angles(0.5, 0, -0.12), i % 2 == 0 and WATER or DEEP, 0.35))
			if i % 2 == 0 then
				table.insert(arms, decor(ctx.folder, Vector3.one * 5, spin * CFrame.new(wide + 1, 17, 0), FOAM, Enum.Material.SmoothPlastic, kit.BALL))
			end
		end
		local core = decor(ctx.folder, v3(2, 2, 2), eyeLow * CFrame.new(0, y, 0), DEEP, Enum.Material.SmoothPlastic)
		kit.spinner(ctx.folder, core, arms, Vector3.yAxis, 1.6 - ring * 0.2)
	end
	local lure = glow(ctx.folder, Vector3.one * 46, eyeLow * CFrame.new(0, 236, 0), LURE, kit.BALL)
	shine(lure, LURE, 60)
	bar(ctx.folder, eyeLow, v3(0, -46, 0), v3(0, 216, 0), 6, FLESH, Enum.Material.Sand)
	ctx.flush()

	-- the skull looks up out of the deep, and the road dives in over its tongue
	local head = ctx.at("jaws", 100)
	bend(ctx.folder, head, { v3(0, 78, -70), v3(-40, 60, -96), v3(-80, -20, -60), (head:Inverse() * eyeLow) * v3(0, -46, 0) }, 9, 6, FLESH, Enum.Material.Sand) -- the stalk its lamp hangs on
	blob(ctx.folder, v3(128, 58, 130), head * CFrame.new(0, 64, -34), BONE, LIME)
	blob(ctx.folder, v3(70, 40, 60), head * CFrame.new(0, 78, 14), BONE, LIME) -- the brow
	blob(ctx.folder, v3(116, 30, 100), head * CFrame.new(0, -30, 6), OLD_BONE, LIME) -- the lower jaw, under the road
	for side = -1, 1, 2 do
		blob(ctx.folder, v3(42, 84, 86), head * CFrame.new(side * 62, 18, -40), OLD_BONE, LIME)
		decor(ctx.folder, Vector3.one * 34, head * CFrame.new(side * 42, 66, 22), SOCKET, Enum.Material.SmoothPlastic, kit.BALL)
		glow(ctx.folder, Vector3.one * 20, head * CFrame.new(side * 44, 67, 32), PINK, kit.BALL)
		for i = 0, 4 do -- the lower teeth stand beside the road
			bend(ctx.folder, head, { v3(side * 43, -18, 40 - i * 14), v3(side * 46, 8, 42 - i * 14), v3(side * 41, 26 - i * 2, 42 - i * 14) }, 8, 4, BONE, LIME)
		end
	end
	for i = -3, 3 do -- the upper ones hang well over it
		bend(ctx.folder, head, { v3(i * 14, 54, 18), v3(i * 14.5, 42, 24), v3(i * 14, 30 + math.abs(i), 22) }, 9, 4, BONE, LIME)
	end
	ctx.flush()

	-- rings of the gullet all the way down
	local HOOP = { v3(-40, -14, 0), v3(-52, 12, 0), v3(-42, 42, 0), v3(0, 58, 0), v3(42, 42, 0), v3(52, 12, 0), v3(40, -14, 0) }
	for i = 0, 3 do
		local base = ctx.at("jaws", 178 + i * 44)
		bend(ctx.folder, base, HOOP, 13, 13, FLESH, Enum.Material.Sand)
		bend(ctx.folder, base * CFrame.new(0, 0, 8), HOOP, 3, 3, PINK, Enum.Material.Neon)
	end
	ctx.flush()

	-- ribs round the pipe, which has windows to see them through
	local AXIS, RIB = 34, 58
	local spine: Vector3? = nil
	for i = 0, 10 do
		local base = ctx.at("ribs", 40 + i * 49)
		local ends = math.abs(i - 5) / 5
		local size = RIB + 26 * ends ^ 4 -- the pipe flares at both ends
		for side = -1, 1, 2 do
			local points = {}
			for k = 0, ends > 0.7 and 3 or 4 do
				local a = math.rad(k * 34)
				table.insert(points, v3(side * math.sin(a) * size, AXIS + math.cos(a) * size, k * k * -1.5))
			end
			bend(ctx.folder, base, points, 10, 5, BONE, LIME)
		end
		local top = base * v3(0, AXIS + size + 3, 0)
		blob(ctx.folder, v3(20, 16, 24), CFrame.new(top) * base.Rotation, OLD_BONE, LIME)
		if spine then
			bar(ctx.folder, CFrame.new(), spine, top, 9, OLD_BONE, LIME)
		end
		spine = top
		ctx.pause()
	end
	ctx.flush()
	local chest = ctx.level("ribs", 285) * CFrame.new(-112, 30, 0) -- inside the bend
	local heart = blob(ctx.folder, v3(66, 84, 60), chest * CFrame.Angles(0, 0, 0.3), FLESH, Enum.Material.SmoothPlastic)
	heart.Transparency = 0.35
	shine(blob(ctx.folder, v3(38, 50, 34), chest * CFrame.Angles(0, 0, 0.3), PINK, Enum.Material.Neon), PINK, 60)
	bend(ctx.folder, chest, { v3(8, 34, 0), v3(16, 66, 0), v3(44, 84, 0) }, 12, 9, FLESH, Enum.Material.Sand)
	bend(ctx.folder, chest, { v3(-10, 32, 6), v3(-22, 62, 10), v3(-50, 66, 30) }, 10, 7, FLESH, Enum.Material.Sand)
	ctx.flush()

	-- the spout that throws you out
	for i = 0, 4 do
		for side = -1, 1, 2 do
			local base = ctx.level("blowhole", 6 + i * 11)
			local tall = 50 + i * 16
			bend(ctx.folder, base, { v3(side * 44, -60, 0), v3(side * 46, tall * 0.5, 0), v3(side * 62, tall, -8), v3(side * 88, tall * 0.8, -12) }, 11, 6, i % 2 == 0 and WATER or FOAM, GLASS)
			decor(ctx.folder, Vector3.one * 14, base * CFrame.new(side * 62, tall + 4, -8), FOAM, Enum.Material.SmoothPlastic, kit.BALL)
		end
	end
	ctx.flush()

	-- the tail: its backbone is bolted under the road and rolls over with it
	for i = 0, 12 do
		local base = ctx.at("tail", 6 + i * 33)
		local wide = 34 - i * 1.4
		blob(ctx.folder, v3(wide, 18, 26), base * CFrame.new(0, -15, 0), BONE, LIME)
		for side = -1, 1, 2 do
			bend(ctx.folder, base, { v3(side * wide * 0.4, -15, 0), v3(side * (wide + 6), -20, 6), v3(side * (wide + 22), -34, 16) }, 6, 3, OLD_BONE, LIME)
		end
	end
	ctx.flush()
	-- and its flukes stand up either side of the way out
	local fluke = ctx.level("tail", 456)
	for side = -1, 1, 2 do
		for i = 0, 5 do
			local out, high = 56 + i * 15, 118 - i * 13
			bend(ctx.folder, fluke, { v3(side * 44, -66, 0), v3(side * (46 + i * 5), 4 + i * 2, -i * 4), v3(side * out, high, -i * 9) }, 9, 5, i % 2 == 0 and BONE or OLD_BONE, LIME)
			glow(ctx.folder, Vector3.one * 7, fluke * CFrame.new(side * out, high + 3, -i * 9), PINK, kit.BALL)
		end
	end
	crystal(ctx.folder, fluke * CFrame.new(-150, -110, -40), 210, 34, rgb(96, 206, 208), rgb(110, 255, 226))
	crystal(ctx.folder, fluke * CFrame.new(156, -110, -10), 180, 30, rgb(206, 104, 170), PINK)
	ctx.flush()
end
