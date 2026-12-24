--!strict
-- Chimney Stack: the chimneys. Three are hollow, with the road down the middle; the others
-- stand where it winds round them.

local M = Enum.Material
local rgb = Color3.fromRGB
local BRICK, DARK, CREAM = rgb(184, 84, 60), rgb(140, 62, 52), rgb(242, 222, 180)
local INK, BRASS, FIRE = rgb(52, 62, 92), rgb(222, 170, 72), rgb(255, 150, 60)
local TEAL, SMOKE = rgb(52, 178, 176), rgb(214, 190, 180)

return function(ctx: any)
	local kit = ctx.kit
	local decor, CYL, UP = kit.decor, kit.CYL, kit.UP

	local function drum(at: CFrame, from: number, to: number, wide: number, color: Color3, material: Enum.Material): Part
		return decor(ctx.folder, Vector3.new(to - from, wide, wide), at * CFrame.new(0, (from + to) / 2, 0) * UP, color, material, CYL)
	end

	-- A hollow chimney about a plunge. `out` is how far ahead of the lip its middle stands,
	-- `top` how far under the lip it opens and `foot` how high the way out is. The front is
	-- open there.
	local function flue(place: string, length: number, out: number, r: number, sides: number, top: number, foot: number, accent: Color3)
		local lip = ctx.level(place, 0)
		local fall = lip.Position.Y - ctx.level(place, length).Position.Y
		local wide = 2 * (r + 8) * math.tan(math.pi / sides) + 0.5
		local low = -fall - 110
		local function ring(from: number, to: number, reach: number, thick: number, color: Color3, material: Enum.Material, over: number)
			for k = 1, sides do
				local a = 2 * math.pi * k / sides -- k = sides looks straight ahead
				local bottom = from
				if math.cos(a) * r > 0 and math.abs(math.sin(a)) * r < 42 + wide / 2 then
					bottom = math.max(from, -fall + foot)
				end
				if to - bottom > 1 then
					local at = lip * CFrame.new(0, (bottom + to) / 2, -out) * CFrame.Angles(0, -a, 0)
					decor(ctx.folder, Vector3.new(wide + over, to - bottom, thick), at * CFrame.new(0, 0, -reach - thick / 2), color, material)
				end
			end
		end
		local bands = math.max(math.round((-top - low) / 75), 3)
		local each = (-top - low) / bands
		for b = 1, bands do
			ring(low + (b - 1) * each, low + b * each, r, 8, b % 2 == 0 and BRICK or DARK, M.Brick, 0)
		end
		ring(-top - 16, -top - 4, r + 8, 5, CREAM, M.Sandstone, 3)
		ring(-top - 34, -top - 30, r + 8, 3, accent, M.SmoothPlastic, 2)
		-- glowing vents inside: they are what tells you how fast you fall
		for level = 1, math.floor((fall - top - foot) / 34) do
			for k = 1, 6 do
				local a = math.rad(k * 60 + level * 30)
				if math.cos(a) < 0.3 then
					decor(ctx.folder, Vector3.new(15, 5, 2), lip * CFrame.new(0, -top - level * 34, -out) * CFrame.Angles(0, -a, 0) * CFrame.new(0, 0, 2 - r * math.cos(math.pi / sides)), FIRE, M.Neon)
				end
			end
		end
		-- an arch over the way out
		local mouth = lip * CFrame.new(0, -fall, -out - r - 9)
		decor(ctx.folder, Vector3.new(104, 9, 9), mouth * CFrame.new(0, foot + 5, 0), CREAM, M.Sandstone)
		for _, side in { -1, 1 } do
			decor(ctx.folder, Vector3.new(10, foot + 90, 9), mouth * CFrame.new(side * 47, foot / 2 - 45, 0), CREAM, M.Sandstone)
		end
		ctx.flush()
	end

	-- a chimney to go round: solid, thinner as it rises, crowned
	local function stack(at: CFrame, from: number, to: number, wide: number, turning: boolean)
		local count = math.ceil((to - from) / 34)
		local each = (to - from) / count
		for i = 1, count do
			local w = wide * (1 - 0.34 * (i - 1) / count)
			drum(at, from + (i - 1) * each, from + i * each, w, i % 2 == 0 and BRICK or DARK, M.Brick)
			drum(at, from + i * each - 3, from + i * each, w + 3, CREAM, M.Sandstone)
			for k = 0, 1 do
				decor(ctx.folder, Vector3.new(w + 1, 11, 5), at * CFrame.new(0, from + (i - 0.5) * each, 0) * CFrame.Angles(0, i * 0.5 + k * math.pi / 2, 0), FIRE, M.Neon)
			end
		end
		local rim = drum(at, to, to + 8, wide * 0.92, INK, M.Metal)
		kit.smoke(rim, SMOKE, 9)
		if turning then -- a cowl that turns with the draught
			local hub = drum(at, to + 8, to + 30, wide * 0.3, BRASS, M.Metal)
			local vanes: { Part } = {}
			for k = 1, 6 do
				table.insert(vanes, decor(ctx.folder, Vector3.new(2, 18, wide * 0.36), at * CFrame.new(0, to + 20, 0) * CFrame.Angles(0, k * math.pi / 3, 0) * CFrame.new(0, 0, wide * 0.26) * CFrame.Angles(0, 0.5, 0), k % 2 == 0 and TEAL or CREAM, M.Metal))
			end
			kit.spinner(ctx.folder, hub, vanes, Vector3.xAxis, 1.5)
		end
	end

	flue("flue1", 350, 104, 76, 12, 38, 44, TEAL)

	-- the one you ride the wall of
	stack(ctx.level("hug", 0) * CFrame.new(-120, 0, -10), -130, 74, 76, true)
	ctx.flush()

	-- the one the road climbs: straight ahead as you go over
	stack(ctx.level("climb", 70) * CFrame.new(0, 0, -178), -120, 214, 64, false)
	ctx.flush()

	-- chimney pots in the bend of the gantry, all sizes
	local pots = ctx.level("gantry", 285)
	for i, p in { { 58, -14, 11 }, { 70, 8, 15 }, { 52, 18, 8 }, { -58, -34, 18 }, { -66, 0, 24 }, { -58, 36, 15 }, { -92, -22, 14 }, { -96, 20, 19 } } do
		local at = pots * CFrame.new(p[1], 0, p[2])
		local tall = 8 + p[3] * 1.4
		drum(at, -115, tall, p[3], i % 2 == 0 and BRICK or DARK, M.Brick)
		drum(at, tall, tall + 4, p[3] * 1.35, i % 3 == 0 and TEAL or CREAM, M.SmoothPlastic)
		drum(at, tall + 4, tall + 5, p[3] * 0.8, FIRE, M.Neon)
	end
	ctx.flush()

	flue("flue2", 400, 110, 84, 12, 40, 62, FIRE)
	-- iron bands where the gun comes through the wall
	for _, side in { -1, 1 } do
		local at = ctx.level("breech", 20) * CFrame.new(side * 54, 0, 0)
		decor(ctx.folder, Vector3.new(12, 130, 40), at * CFrame.new(0, -46, 0), DARK, M.Brick)
		decor(ctx.folder, Vector3.new(14, 6, 44), at * CFrame.new(0, 20, 0), BRASS, M.Metal)
		decor(ctx.folder, Vector3.new(4, 12, 12), at * CFrame.new(side * 7, 6, 0), BRASS, M.Metal, CYL)
	end
	ctx.flush()

	-- the one you wind down round
	stack(ctx.level("helix", 0) * CFrame.new(90, 0, 0), -230, 130, 84, true)
	ctx.flush()

	-- furnace doors along the yard, the last quiet stretch
	for i = 0, 2 do
		for _, side in { -1, 1 } do
			local along = 50 + i * 95
			local at = ctx.level("yard", along) * CFrame.new(side * (ctx.half("yard", along) + 22), 0, 0)
			decor(ctx.folder, Vector3.new(24, 130, 40), at * CFrame.new(0, -40, 0), BRICK, M.Brick)
			decor(ctx.folder, Vector3.new(27, 5, 44), at * CFrame.new(0, 26, 0), CREAM, M.Sandstone)
			decor(ctx.folder, Vector3.new(2, 15, 17), at * CFrame.new(side * -12, 9, 0), FIRE, M.Neon)
			decor(ctx.folder, Vector3.new(3, 3, 24), at * CFrame.new(side * -12.5, 18, 0), INK, M.Metal)
			for _, z in { -11, 11 } do
				drum(at * CFrame.new(0, 0, z), 28, 50 - i * 4, 11, DARK, M.Brick)
				drum(at * CFrame.new(0, 0, z), 50 - i * 4, 53 - i * 4, 14, i % 2 == 0 and TEAL or CREAM, M.SmoothPlastic)
			end
		end
	end
	ctx.flush()

	flue("flue3", 455, 108, 98, 16, 40, 56, TEAL)
end
