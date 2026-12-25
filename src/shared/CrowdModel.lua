--!strict
-- The people (and sheep, and pots) who watch the races: a small cast for each world, at
-- most five pieces each. A figure is a flat list of pieces with a ROLE; `pose` works out
-- where every piece goes, so a whole crowd can be moved with one BulkMoveTo.
--
-- A figure stands on y = 0, looks along -Z and is about five studs tall.

local M = Enum.Material
local BALL, CYL = Enum.PartType.Ball, Enum.PartType.Cylinder

local CrowdModel = {}

export type Pose = {
	yaw: number, -- which way it faces, from where its seat faces
	lean: number, -- > 0 leans back
	roll: number,
	headYaw: number,
	headPitch: number,
	hop: number, -- studs off the ground
	left: number, -- arms, in radians: 0 hangs down, pi points straight up
	right: number,
	hat: number, -- studs above the head
	hatSpin: number,
}
-- `role` is body, head, hat (rides on the head), left, right (arms) or flag (in the right hand)
type Piece = { role: string, size: Vector3, at: CFrame, color: any, material: Enum.Material, shape: any }
type Kind = {
	neck: Vector3, -- the head turns about this
	shoulder: Vector3, -- mirrored
	reach: number, -- how long the arms are
	pieces: { Piece },
}
export type Figure = {
	kind: string,
	parts: { BasePart },
	roles: { string },
	offsets: { CFrame },
	neck: CFrame,
	left: CFrame,
	right: CFrame,
	hasHat: boolean,
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end
local function v(x: number, y: number, z: number): Vector3
	return Vector3.new(x, y, z)
end
local function piece(role: string, size: Vector3, at: Vector3, color: any, material: Enum.Material, shape: any, turn: CFrame?): Piece
	return { role = role, size = size, at = CFrame.new(at) * (turn or CFrame.identity), color = color, material = material, shape = shape }
end
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- cylinders lie along X

-- an arm hangs from its shoulder; the piece's middle is half way down
local function arm(role: string, long: number, thick: number, color: any, material: Enum.Material): Piece
	return piece(role, v(thick, long, thick), v(0, -long / 2, 0), color, material, "Egg")
end

-- Smooth, not Fabric: that weave comes out at about half the brightness, and a stand of it
-- was a row of dark balls.
-- colour lists are picked from per figure, so a stand isn't a row of twins
local COATS = { rgb(206, 92, 66), rgb(38, 142, 136), rgb(236, 190, 92), rgb(96, 120, 176), rgb(140, 84, 132), rgb(108, 148, 88) }
local SKINS = { rgb(244, 204, 170), rgb(222, 170, 130), rgb(176, 122, 84), rgb(122, 80, 54) }
local WOOLS = { rgb(246, 240, 226), rgb(246, 240, 226), rgb(232, 218, 196), rgb(96, 84, 84) }
local CLAYS = { rgb(204, 98, 62), rgb(226, 142, 92), rgb(166, 84, 60), rgb(72, 128, 132) }
local SCARVES = { rgb(255, 142, 74), rgb(190, 60, 62), rgb(96, 136, 214), rgb(255, 206, 120) }
local SHELLS = { rgb(236, 118, 158), rgb(255, 128, 92), rgb(120, 100, 214), rgb(64, 176, 168) }
local INK = rgb(38, 44, 60)
local BRASS = rgb(222, 170, 72)
local SNOW = rgb(240, 246, 252)
local FLAGS = { rgb(240, 98, 72), rgb(38, 142, 136), rgb(250, 238, 212), rgb(236, 190, 92) }

local function folk(extra: Piece): Kind
	return {
		neck = v(0, 3.1, 0),
		shoulder = v(1, 2.75, 0),
		reach = 2.1,
		pieces = {
			piece("body", v(2.3, 3.4, 2), v(0, 1.7, 0), COATS, M.SmoothPlastic, "Egg"),
			piece("head", v(1.75, 1.75, 1.75), v(0, 0.75, 0), SKINS, M.SmoothPlastic, BALL),
			extra,
			arm("left", 2.1, 0.62, COATS, M.SmoothPlastic),
			arm("right", 2.1, 0.62, COATS, M.SmoothPlastic),
		},
	}
end

local KINDS: { [string]: Kind } = {
	-- fairground folk in straw hats, which they throw
	fairgoer = folk(piece("hat", v(0.7, 2.7, 2.7), v(0, 1.5, 0), rgb(232, 200, 126), M.SmoothPlastic, CYL, UPRIGHT)),
	-- a tinkerer with goggles as wide as their face
	inventor = folk(piece("head", v(1.7, 0.62, 0.5), v(0, 0.9, -0.72), INK, M.SmoothPlastic, nil)),
	woolly = folk(piece("hat", v(1.95, 1.35, 1.95), v(0, 1.4, 0.05), SCARVES, M.SmoothPlastic, "Egg")),
	-- a sheep on its hind legs
	sheep = {
		neck = v(0, 2.7, -0.7),
		shoulder = v(0.95, 2.2, -0.6),
		reach = 1.4,
		pieces = {
			piece("body", v(3.2, 3.2, 3), v(0, 1.7, 0.1), WOOLS, M.SmoothPlastic, "Egg"),
			piece("head", v(1.35, 1.8, 1.6), v(0, 0.5, -0.4), rgb(62, 54, 58), M.SmoothPlastic, "Egg"),
			piece("head", v(3, 0.5, 0.7), v(0, 0.85, -0.1), rgb(84, 74, 78), M.SmoothPlastic, "Egg"), -- ears
			arm("left", 1.5, 0.6, rgb(62, 54, 58), M.SmoothPlastic),
			arm("right", 1.5, 0.6, rgb(62, 54, 58), M.SmoothPlastic),
		},
	},
	-- a storage jar with a kiln-lit look in its eyes and a lid it can lose
	jar = {
		neck = v(0, 2.9, 0),
		shoulder = v(1.35, 2.5, 0),
		reach = 1.6,
		pieces = {
			piece("body", v(3.1, 3.7, 3.1), v(0, 1.75, 0), CLAYS, M.Brick, "Egg"),
			piece("head", v(1.7, 0.42, 0.4), v(0, -0.55, -1.32), rgb(255, 176, 90), M.Neon, nil),
			piece("hat", v(0.75, 2.2, 2.2), v(0, 0.75, 0), CLAYS, M.ClayRoofTiles, CYL, UPRIGHT),
			arm("left", 1.6, 0.6, CLAYS, M.Brick),
			arm("right", 1.6, 0.6, CLAYS, M.Brick),
		},
	},
	-- tall clay folk, thrown on a wheel
	clayfolk = {
		neck = v(0, 3.2, 0),
		shoulder = v(0.95, 2.8, 0),
		reach = 2,
		pieces = {
			piece("body", v(3.3, 1.9, 1.9), v(0, 1.65, 0), CLAYS, M.Sandstone, CYL, UPRIGHT),
			piece("head", v(1.9, 1.6, 1.7), v(0, 0.7, 0), CLAYS, M.Sandstone, "Egg"),
			piece("head", v(1.1, 0.34, 0.3), v(0, 0.8, -0.78), INK, M.SmoothPlastic, nil),
			arm("left", 2, 0.55, CLAYS, M.Sandstone),
			arm("right", 2, 0.55, CLAYS, M.Sandstone),
		},
	},
	snowfolk = {
		neck = v(0, 2.7, 0),
		shoulder = v(1.15, 2.3, 0),
		reach = 2.1,
		pieces = {
			piece("body", v(2.9, 2.9, 2.9), v(0, 1.4, 0), SNOW, M.Snow, BALL),
			piece("head", v(1.9, 1.9, 1.9), v(0, 0.75, 0), SNOW, M.Snow, BALL),
			piece("head", v(0.4, 0.4, 1.4), v(0, 0.75, -1.3), rgb(255, 142, 74), M.SmoothPlastic, "Egg"),
			arm("left", 2.1, 0.26, rgb(104, 70, 44), M.Wood),
			arm("right", 2.1, 0.26, rgb(104, 70, 44), M.Wood),
		},
	},
	-- a paper lantern that came to watch
	lampling = {
		neck = v(0, 3, 0),
		shoulder = v(1, 2.3, 0),
		reach = 1.6,
		pieces = {
			piece("body", v(2, 2.7, 2), v(0, 1.75, 0), { rgb(255, 186, 104), rgb(255, 160, 92) }, M.Neon, "Egg"),
			piece("hat", v(0.5, 2, 2), v(0, 0.2, 0), rgb(50, 62, 102), M.Metal, CYL, UPRIGHT),
			piece("body", v(1.3, 0.4, 0.3), v(0, 2.1, -0.92), INK, M.SmoothPlastic, nil),
			arm("left", 1.6, 0.34, rgb(50, 62, 102), M.Metal),
			arm("right", 1.6, 0.34, rgb(50, 62, 102), M.Metal),
		},
	},
	-- wide, low and mostly claws
	crab = {
		neck = v(0, 2, -0.6),
		shoulder = v(1.75, 1.7, -0.5),
		reach = 1.9,
		pieces = {
			piece("body", v(4, 2.2, 2.8), v(0, 1.25, 0), SHELLS, M.SmoothPlastic, "Egg"),
			piece("head", v(0.75, 0.75, 0.75), v(-0.6, 0.65, -0.2), rgb(250, 246, 236), M.SmoothPlastic, BALL),
			piece("head", v(0.75, 0.75, 0.75), v(0.6, 0.65, -0.2), rgb(250, 246, 236), M.SmoothPlastic, BALL),
			arm("left", 2, 1.25, SHELLS, M.SmoothPlastic),
			arm("right", 2, 1.25, SHELLS, M.SmoothPlastic),
		},
	},
	-- a diver who never takes the brass helmet off
	diver = {
		neck = v(0, 2.9, 0),
		shoulder = v(1.05, 2.6, 0),
		reach = 2,
		pieces = {
			piece("body", v(2.4, 3.2, 2.1), v(0, 1.6, 0), COATS, M.Rubber, "Egg"),
			piece("head", v(2.2, 2.2, 2.2), v(0, 0.85, 0), BRASS, M.Metal, BALL),
			piece("head", v(1.2, 1.2, 0.6), v(0, 0.9, -0.95), rgb(120, 240, 214), M.Neon, "Egg"),
			arm("left", 2, 0.66, COATS, M.Rubber),
			arm("right", 2, 0.66, COATS, M.Rubber),
		},
	},
}

-- who turns up in each world; the common ones are listed twice
local CAST: { [string]: { string } } = {
	vale = { "fairgoer", "fairgoer", "inventor", "sheep", "sheep" },
	kiln = { "clayfolk", "clayfolk", "jar", "jar", "inventor" },
	lantern = { "snowfolk", "snowfolk", "woolly", "woolly", "lampling" },
	reef = { "crab", "crab", "diver", "diver", "fairgoer" },
}

function CrowdModel.pick(world: string, rng: Random): string
	local list = CAST[world] or CAST.vale
	return list[rng:NextInteger(1, #list)]
end

local function make(size: Vector3, color: Color3, material: Enum.Material, shape: any): BasePart
	local p = Instance.new("Part")
	p.Name = "Spectator"
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	if shape == "Egg" then -- a ball mesh can stretch; PartType.Ball cannot
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
	elseif shape then
		p.Shape = shape
	end
	p.Size = size
	p.Color = color
	p.Material = material
	return p
end

-- `flag`: the left arm stays behind the back and the right hand gets a flag instead
function CrowdModel.build(name: string, rng: Random, flag: boolean): Figure
	local kind = KINDS[name] or KINDS.fairgoer
	local scale = rng:NextNumber(0.88, 1.18)
	local figure: Figure = {
		kind = name,
		parts = {},
		roles = {},
		offsets = {},
		neck = CFrame.new(kind.neck * scale),
		left = CFrame.new(kind.shoulder * v(-1, 1, 1) * scale),
		right = CFrame.new(kind.shoulder * scale),
		hasHat = false,
	}
	local chosen: { [any]: Color3 } = {} -- both arms and the coat share one pick from a list
	local function put(p: Piece)
		local color = p.color
		if type(color) == "table" then
			local list = color
			color = chosen[list] or list[rng:NextInteger(1, #list)]
			chosen[list] = color
		end
		table.insert(figure.parts, make(p.size * scale, color, p.material, p.shape))
		table.insert(figure.roles, p.role)
		table.insert(figure.offsets, CFrame.new(p.at.Position * scale) * p.at.Rotation)
		figure.hasHat = figure.hasHat or p.role == "hat"
	end
	for _, p in kind.pieces do
		if flag and p.role == "left" then
			-- a cloth on the hand itself: no pole, but it reads as a flag from the road
			put(piece("flag", v(0.16, 1.9, 2.7), v(0, -kind.reach - 0.5, 1.2), FLAGS, M.SmoothPlastic, nil))
		else
			put(p)
		end
	end
	return figure
end

-- adds this figure's pieces and their places to the lists for BulkMoveTo
function CrowdModel.pose(figure: Figure, seat: CFrame, p: Pose, parts: { BasePart }, places: { CFrame })
	local body = seat * CFrame.new(0, p.hop, 0) * CFrame.Angles(p.lean, p.yaw, p.roll)
	local head = body * figure.neck * CFrame.Angles(p.headPitch, p.headYaw, 0)
	local left = body * figure.left * CFrame.Angles(0, 0, -p.left)
	local right = body * figure.right * CFrame.Angles(0, 0, p.right)
	local n = #parts
	for i, part in figure.parts do
		local role = figure.roles[i]
		local on = body
		if role == "head" then
			on = head
		elseif role == "hat" then
			on = head
			if p.hat > 0 then
				on = head * CFrame.new(0, p.hat, 0) * CFrame.Angles(p.hatSpin, 0, p.hatSpin * 0.6)
			end
		elseif role == "left" then
			on = left
		elseif role == "right" or role == "flag" then
			on = right
		end
		parts[n + i] = part
		places[n + i] = on * figure.offsets[i]
	end
end

return CrowdModel
