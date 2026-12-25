--!strict
-- Builds the toppers (Extras): a small thing on a bracket at the right side of the rig, across
-- from the block. Each one stays inside a box 2.7 wide and deep and 3.2 high over its tray
-- (tools/test_toppers.py checks that, and that every rig leaves the box free), and has at most
-- 12 pieces with the bracket. The road ahead is towards -Z; what is worth seeing looks back.

local Extras = require(script.Parent:WaitForChild("Extras"))
local RigKit = require(script.Parent:WaitForChild("RigKit"))

local M = Enum.Material
local CYL = Enum.PartType.Cylinder
local BALL = Enum.PartType.Ball
local ALONG_Z, UPRIGHT = RigKit.ALONG_Z, RigKit.UPRIGHT
local INK, STEEL, BRASS, CREAM = RigKit.INK, RigKit.STEEL, RigKit.BRASS, RigKit.CREAM
local WOOD, GLOW, EMBER, TAIL = RigKit.WOOD, RigKit.GLOW, RigKit.EMBER, RigKit.TAIL
local v, at, rot = RigKit.v, RigKit.at, RigKit.rot

type Kit = RigKit.Kit

-- dresses up a mover's own piece
local function dress(hub: Part, size: Vector3, color: Color3, material: Enum.Material, egg: boolean?)
	hub.Size, hub.Color, hub.Material = size, color, material
	if egg then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = hub
	end
end

local YELLOW = Color3.fromRGB(255, 208, 58)
local ENAMEL = Color3.fromRGB(46, 160, 168)
local RED = Color3.fromRGB(222, 66, 54)
local GOLD, DEEP_GOLD = Color3.fromRGB(255, 206, 76), Color3.fromRGB(206, 142, 40)

local BUILD: { [string]: (k: Kit) -> () } = {
	duck = function(k)
		k.mover("bob", at(0, 0.72, 0.15), function(body)
			dress(body, v(1.8, 1.35, 2.1), YELLOW, M.SmoothPlastic, true)
			k.add(v(1.2, 1.2, 1.2), at(0, 1, -0.4), YELLOW, M.SmoothPlastic, BALL)
			k.add(v(0.7, 0.28, 0.7), at(0, 0.92, -1.02), Color3.fromRGB(255, 128, 40), M.SmoothPlastic, "Egg")
			k.fine(v(1.16, 0.24, 0.24), at(0, 1.18, -0.62), INK, M.SmoothPlastic, CYL) -- both eyes
			k.fine(v(2, 0.7, 1.15), at(0, 0.08, 0.2) * rot(12, 0, 0), Color3.fromRGB(255, 184, 40), M.SmoothPlastic, "Egg") -- wings
			k.fine(v(0.6, 0.35, 0.8), at(0, 0.4, 0.8) * rot(38, 0, 0), YELLOW, M.SmoothPlastic, "Egg")
		end)
	end,
	teapot = function(k)
		k.mover("bob", at(0, 0.85, 0), function(body)
			dress(body, v(1.8, 1.6, 1.8), ENAMEL, M.SmoothPlastic, true)
			k.fine(v(0.24, 1.84, 1.84), UPRIGHT, CREAM, M.SmoothPlastic, CYL)
			k.add(v(0.3, 1, 1), at(0, 0.78, 0) * UPRIGHT, BRASS, M.Metal, CYL)
			k.fine(v(0.36, 0.36, 0.36), at(0, 1.08, 0), CREAM, M.SmoothPlastic, BALL)
			k.bar(v(0, -0.15, -0.6), v(0, 0.75, -1.12), 0.32, ENAMEL, M.SmoothPlastic) -- spout
			k.fineBar(v(0, 0.5, 0.6), v(0, 0.42, 1.18), 0.2, BRASS)
			k.bar(v(0, 0.5, 1.1), v(0, -0.45, 0.85), 0.2, BRASS)
		end)
		k.puff(v(0, 1.8, -1.2), "steam")
	end,
	propeller = function(k)
		k.bar(v(0, 0, 0), v(0, 1.4, 0), 0.26, BRASS)
		k.add(v(0.75, 0.75, 1.7), at(0, 1.55, -0.1), RED, M.SmoothPlastic, "Egg")
		k.fine(v(1.1, 0.12, 0.6), at(0, 1.6, -0.6), CREAM, M.SmoothPlastic) -- a little tail plane
		k.mover("spinZ", at(0, 1.55, 0.85), function(boss)
			dress(boss, v(0.4, 0.4, 0.4), BRASS, M.Metal, true)
			k.add(v(2.5, 0.42, 0.12), CFrame.new(), CREAM, M.SmoothPlastic)
			k.add(v(0.42, 2.5, 0.12), CFrame.new(), RED, M.SmoothPlastic)
		end)
	end,
	vane = function(k)
		k.bar(v(0, 0, 0), v(0, 1.35, 0), 0.2, INK)
		k.fine(v(1.7, 0.13, 0.13), at(0, 0.8, 0), BRASS, M.Metal)
		k.fine(v(0.13, 0.13, 1.7), at(0, 0.8, 0), BRASS, M.Metal)
		k.mover("sway", at(0, 1.4, 0), function(arrow)
			dress(arrow, v(0.16, 0.16, 2.2), BRASS, M.Metal)
			k.add(v(0.14, 0.5, 0.5), at(0, 0, -0.95) * rot(45, 0, 0), RED, M.Metal)
			k.add(v(0.14, 0.6, 0.5), at(0, 0, 0.98), BRASS, M.Metal)
			k.add(v(0.5, 0.75, 1), at(0, 0.5, 0), GOLD, M.Metal, "Egg") -- the bird
			k.add(v(0.45, 0.6, 0.45), at(0, 1, -0.42), GOLD, M.Metal, "Egg")
			k.fine(v(0.3, 1, 0.5), at(0, 0.88, 0.5) * rot(28, 0, 0), RED, M.Metal, "Egg")
			k.fine(v(0.14, 0.32, 0.42), at(0, 1.32, -0.4), RED, M.Metal, "Egg")
		end)
	end,
	firefly = function(k)
		k.add(v(1.9, 1.7, 1.7), at(0, 1.05, 0) * UPRIGHT, Color3.fromRGB(190, 236, 240), M.Glass, CYL).Transparency = 0.62
		k.add(v(0.32, 1.4, 1.4), at(0, 2.12, 0) * UPRIGHT, BRASS, M.Metal, CYL)
		k.fine(v(1.5, 0.6, 1.5), at(0, 0.25, 0), Color3.fromRGB(86, 158, 72), M.Fabric, "Egg")
		k.fineBar(v(-0.2, 0.3, 0.1), v(0.35, 1.5, -0.1), 0.13, WOOD, M.Wood)
		k.mover("spinY", at(0, 1.15, 0), function(middle)
			middle.Transparency = 1
			local light = Color3.fromRGB(214, 255, 96)
			k.add(v(0.44, 0.44, 0.44), at(0.5, 0.3, 0), light, M.Neon, BALL)
			k.add(v(0.36, 0.36, 0.36), at(-0.46, -0.25, 0.1), light, M.Neon, BALL)
		end)
	end,
	pocketcuckoo = function(k)
		k.add(v(1.6, 1.5, 1.2), at(0, 0.8, -0.2), WOOD, M.WoodPlanks)
		k.add(v(1.13, 1.13, 1.18), at(0, 1.55, -0.2) * rot(0, 0, 45), WOOD, M.WoodPlanks)
		for _, s in { -1, 1 } do
			k.add(v(1.55, 0.2, 1.6), at(s * 0.52, 1.92, -0.15) * rot(0, 0, s * -45), RED, M.WoodPlanks)
		end
		k.add(v(0.16, 1.05, 1.05), at(0, 0.72, 0.42) * ALONG_Z, CREAM, M.SmoothPlastic, CYL)
		k.fine(v(0.12, 0.42, 0.1), at(0, 0.88, 0.52), INK)
		k.fine(v(0.34, 0.12, 0.1), at(0.12, 0.72, 0.52), INK)
		k.mover("peek", at(0, 1.62, 0.14), function(bird) -- through the wall and back
			dress(bird, v(0.5, 0.5, 0.75), YELLOW, M.SmoothPlastic, true)
			k.fine(v(0.24, 0.2, 0.36), at(0, 0, 0.42), TAIL, M.SmoothPlastic, "Egg")
		end)
	end,
	crane = function(k)
		k.add(v(1.5, 0.45, 1.5), at(0, 0.22, 0), INK, M.Metal)
		k.add(v(0.45, 1.4, 0.45), at(0, 1.1, 0), YELLOW, M.Metal)
		k.mover("sway", at(0, 1.95, 0), function(cab)
			dress(cab, v(0.8, 0.65, 0.85), YELLOW, M.Metal)
			k.bar(v(0, 0.2, -0.3), v(0, 0.75, 1.1), 0.24, YELLOW)
			k.add(v(0.6, 0.55, 0.5), at(0, 0, -0.7), INK, M.Metal)
			k.add(v(0.08, 1.1, 0.08), at(0, 0.2, 1.05), STEEL, M.Metal)
			k.add(v(0.5, 0.5, 0.5), at(0, -0.6, 1.02), WOOD, M.WoodPlanks)
			k.fine(v(0.84, 0.26, 0.5), at(0, 0.08, 0.05), GLOW, M.Neon) -- its window
			k.fine(v(0.26, 0.26, 0.26), at(0, 0.8, 1.1), TAIL, M.Neon, BALL)
		end)
	end,
	mirrorball = function(k)
		k.bar(v(0, 0, 0), v(0, 0.6, 0), 0.32, BRASS)
		k.mover("spinY", at(0, 1.6, 0), function(ball)
			dress(ball, v(1.28, 1.28, 1.28), Color3.fromRGB(226, 232, 244), M.Metal)
			ball.Reflectance = 0.35
			local tints = { Color3.fromRGB(255, 160, 214), Color3.fromRGB(140, 214, 255), Color3.fromRGB(255, 226, 130) }
			for i, tint in tints do -- blocks turned every way make its faces
				local face = k.add(v(1.28, 1.28, 1.28), rot(i * 30, i * 40 + 15, i * 25), tint, M.Metal)
				face.Reflectance = 0.35
			end
			k.fine(v(1.3, 0.3, 1.3), rot(20, 60, 0), Color3.new(1, 1, 1), M.Neon)
			k.fine(v(0.3, 0.44, 0.44), at(0, 1, 0) * UPRIGHT, BRASS, M.Metal, CYL)
		end)
	end,
	rocket = function(k)
		k.add(v(0.3, 1.5, 1.5), at(0, 0.15, 0) * UPRIGHT, INK, M.Metal, CYL)
		k.mover("bob", at(0, 1.62, 0), function(body)
			dress(body, v(1.1, 2.3, 1.1), CREAM, M.SmoothPlastic, true)
			k.add(v(0.78, 0.9, 0.78), at(0, 0.8, 0), RED, M.SmoothPlastic, "Egg")
			k.add(v(1.9, 0.75, 0.14), at(0, -0.72, 0), RED, M.SmoothPlastic)
			k.add(v(0.14, 0.75, 1.9), at(0, -0.72, 0), RED, M.SmoothPlastic)
			k.fine(v(0.22, 1.14, 1.14), at(0, -0.2, 0) * UPRIGHT, BRASS, M.Metal, CYL)
			k.fine(v(0.5, 0.5, 0.25), at(0, 0.24, 0.5), Color3.fromRGB(110, 220, 255), M.Neon, "Egg")
			k.add(v(0.6, 0.9, 0.6), at(0, -0.95, 0), EMBER, M.Neon, "Egg")
		end)
		k.puff(v(0, 0.3, 0.6), "smoke")
	end,
	-- a stout little inventor with a miner's lamp, holding up a spanner. He looks back at you
	foreman = function(k)
		k.mover("sway", at(0, 0.95, 0) * rot(0, 180, 0), function(coat)
			dress(coat, v(1.35, 1.5, 1.15), GOLD, M.Metal, true)
			k.add(v(1.1, 0.42, 1.3), at(0, -0.74, -0.08), DEEP_GOLD, M.Metal, "Egg") -- boots
			k.add(v(0.95, 0.95, 0.95), at(0, 0.88, 0), GOLD, M.Metal, BALL)
			k.add(v(0.85, 0.95, 0.5), at(0, 0.5, -0.4) * rot(-12, 0, 0), CREAM, M.SmoothPlastic, "Egg") -- beard
			k.add(v(1.2, 0.75, 1.3), at(0, 1.28, -0.05), DEEP_GOLD, M.Metal, "Egg") -- helmet
			k.add(v(0.3, 0.36, 0.36), at(0, 1.36, -0.66) * ALONG_Z, GLOW, M.Neon, CYL)
			k.fine(v(0.62, 0.2, 0.2), at(0, 0.98, -0.42), INK, M.SmoothPlastic, CYL) -- goggles
			k.bar(v(0.5, 0.1, -0.1), v(0.85, 1.35, -0.1), 0.24, GOLD)
			k.add(v(0.5, 0.42, 0.2), at(0.9, 1.55, -0.1) * rot(0, 0, -20), STEEL, M.Metal)
		end)
	end,
}

local TopperModel = {}

function TopperModel.exists(id: string?): boolean
	local e = id and Extras.byId[id]
	return e ~= nil and (e :: Extras.Extra).kind == "topper" and BUILD[id :: string] ~= nil
end

-- `foot`: where the bracket meets the rig, measured from the tray. Left out, there is no bracket.
function TopperModel.build(k: Kit, id: string, foot: Vector3?)
	if not TopperModel.exists(id) then
		return
	end
	if foot then
		k.bar(foot, v(0, -0.15, 0), 0.3, k.trim)
		k.add(v(0.2, 1.7, 1.7), at(0, -0.1, 0) * UPRIGHT, WOOD, M.WoodPlanks, CYL)
	end
	BUILD[id](k)
end

return TopperModel
