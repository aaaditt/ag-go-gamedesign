--!strict
-- Runs a course's own module, SetPieces/<id>, which builds what no other course has. See
-- docs/18-course-kit.md for what it may do. A broken one is reported and leaves the road alone.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Tracks = require(Shared:WaitForChild("Tracks"))
local TrackShape = require(Shared:WaitForChild("TrackShape"))
local Kit = require(script.Parent:WaitForChild("SceneryKit"))
local LodChunks = require(script.Parent:WaitForChild("LodChunks"))

export type Context = {
	folder: Folder, -- what you build goes in here; `flush` sends it off and gives a new one
	flush: () -> (), -- call after each set piece: it is shown and hidden as one thing
	pause: () -> (), -- call often in long loops
	at: (place: string, along: number?) -> CFrame, -- the road's surface there, looking down the course
	start: CFrame, -- the middle of the start pad, level; the course sets off towards -Z
	half: (place: string, along: number?) -> number, -- half the road's width there
	level: (place: string, along: number?) -> CFrame, -- the same spot, standing upright
	theme: Tracks.Theme,
	rng: Random,
	kit: typeof(Kit),
}

local FINE, BROAD = 4, 14
local SLICE = 0.004

local Runner = {}

function Runner.build(def: Tracks.TrackDef, track: Folder, shape: TrackShape.Shape)
	local module = script.Parent:WaitForChild("SetPieces"):FindFirstChild(def.id)
	if not (module and module:IsA("ModuleScript")) then
		return
	end
	task.wait() -- the road and the start come first
	local root = LodChunks.root(track, "SetPieces")
	local function find(place: string, along: number?): (CFrame, TrackShape.Step)
		local spot = shape.places[place]
		assert(spot, ("%s has no place called %s"):format(def.id, place))
		return TrackShape.surfaceFrom(shape, spot.step, along or 0)
	end
	local ctx = {
		folder = Instance.new("Folder"),
		pause = LodChunks.pacer(SLICE),
		start = CFrame.new((track:WaitForChild("StartPad") :: BasePart).Position),
		theme = def.theme,
		rng = Random.new(def.world * 10 + def.order),
		kit = Kit,
	} :: any
	function ctx.at(place: string, along: number?): CFrame
		return (find(place, along))
	end
	function ctx.half(place: string, along: number?): number
		local _, step = find(place, along)
		return step.half
	end
	function ctx.level(place: string, along: number?): CFrame
		local cf = find(place, along)
		local look = cf.LookVector * Vector3.new(1, 0, 1)
		return CFrame.lookAlong(cf.Position, look.Magnitude > 0.01 and look.Unit or Vector3.zAxis)
	end
	function ctx.flush()
		local loose = ctx.folder
		ctx.folder = Instance.new("Folder")
		if not root:GetAttribute("Leaving") then
			LodChunks.split(root, loose, FINE, BROAD)
		end
		task.wait()
	end
	local ok, why = pcall(function()
		(require(module) :: any)(ctx :: Context)
		ctx.flush()
	end)
	if not ok then
		warn(("[SetPieces] %s: %s"):format(def.id, tostring(why)))
	end
end

return Runner
