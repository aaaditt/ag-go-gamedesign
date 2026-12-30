--!strict
-- What a menu shows of a course: its picture, a line drawing of its real road, and badges
-- for its wild shapes. Each drawing is worked out once, a bit per frame, and then remembered.
-- Where there is no picture (yet), the drawing stands in for it.

local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CoursePictures = require(Shared:WaitForChild("CoursePictures"))
local CourseSketch = require(Shared:WaitForChild("CourseSketch"))
local Tracks = require(Shared:WaitForChild("Tracks"))
local K = require(Shared:WaitForChild("UIKit"))

local Preview = {}

local SHORTCUT = Color3.fromRGB(255, 150, 40)
local LOOKS: { [string]: { word: string, many: string?, color: Color3, ink: Color3? } } = {
	coil = { word = "COIL", many = "COILS", color = Color3.fromRGB(20, 118, 112) },
	loop = { word = "LOOP", many = "LOOPS", color = Color3.fromRGB(34, 118, 70) },
	funnel = { word = "FUNNEL", many = "FUNNELS", color = Color3.fromRGB(112, 80, 184) },
	pipe = { word = "PIPE", many = "PIPES", color = Color3.fromRGB(40, 100, 176) },
	flip = { word = "FLIP", many = "FLIPS", color = Color3.fromRGB(186, 56, 124) },
	plunge = { word = "PLUNGE", many = "PLUNGES", color = Color3.fromRGB(180, 48, 40) },
	cannon = { word = "CANNON", many = "CANNONS", color = Color3.fromRGB(128, 80, 30) },
	shortcut = { word = "SHORTCUT", many = "SHORTCUTS", color = SHORTCUT, ink = K.INK }, -- the drawing's colour
}

-- ============ working them out, one at a time ============
local outlines: { [string]: CourseSketch.Outline } = {}
local drawings: { [string]: CourseSketch.Drawing } = {}
type Want = { id: string, aspect: number, most: number?, done: (CourseSketch.Drawing) -> () }
local wants: { Want } = {}
local working = false

local function rest()
	RunService.Heartbeat:Wait()
end
local function work()
	while #wants > 0 do
		local want = table.remove(wants) :: Want -- the newest is what they look at now
		local key = ("%s %.2f %d"):format(want.id, want.aspect, want.most or 0)
		if not drawings[key] then
			local ok, problem = pcall(function()
				if not outlines[want.id] then
					rest()
					outlines[want.id] = CourseSketch.outline(Tracks.byId[want.id].route.segments)
				end
				drawings[key] = CourseSketch.draw(outlines[want.id], want.aspect, rest, want.most)
			end)
			if not ok then
				warn("[CoursePreview] " .. want.id .. ": " .. tostring(problem))
			end
		end
		if drawings[key] then
			task.spawn(want.done, drawings[key])
		end
	end
	working = false
end

-- ============ the drawing ============
export type Sketch = { frame: Frame, show: (id: string) -> () }

-- a drawing `w` by `h` pixels; `line` is how thick the road is, `most` how many pieces a
-- small one may have
function Preview.sketch(parent: Instance, x: number, y: number, w: number, h: number, line: number, most: number?): Sketch
	local aspect = w / h
	local paper = K.frame(parent, UDim2.fromOffset(w, h), UDim2.fromOffset(x, y))
	paper.Name = "Sketch"
	local pieces: { Frame } = {}
	local start = K.shape(paper, 0, 0, line * 2.6, line * 2.6, K.CREAM, line * 1.3)
	K.new("UIStroke", { Color = K.INK, Thickness = 2 }, start)
	local finish = K.shape(paper, 0, 0, line * 4.4, line * 4.4, K.CORAL, line * 2.2)
	K.new("UIStroke", { Color = K.CREAM, Thickness = 2 }, finish)
	K.icon(finish, "flag", line * 2.6, UDim2.fromOffset(line, line * 0.9))
	start.ZIndex, finish.ZIndex = 3, 3
	start.Visible, finish.Visible = false, false

	local showing: string? = nil
	local turn = 0
	local function draw(id: string, drawing: CourseSketch.Drawing, mine: number)
		local world = Tracks.WORLDS[Tracks.byId[id].world].color
		local top = world:Lerp(K.CREAM, 0.85)
		for i, l in drawing.lines do
			local piece = pieces[i]
			if not piece then
				piece = K.shape(paper, 0, 0, 0, 0, K.CREAM, line)
				pieces[i] = piece
			end
			local thick = l.kind == "short" and line + 1 or l.kind == "air" and line * 0.45 or line
			piece.Position = UDim2.fromOffset(l.x * w, l.y * w)
			piece.Size = UDim2.fromOffset(l.length * w + thick * 0.8, thick) -- so that the ends meet
			piece.Rotation = l.turn
			piece.BackgroundColor3 = l.kind == "short" and SHORTCUT or world:Lerp(top, l.high)
			piece.BackgroundTransparency = l.kind == "air" and 0.35 or 0
			piece.ZIndex = l.kind == "short" and 2 or 1
			piece.Visible = false
		end
		start.Position = UDim2.fromOffset(drawing.startX * w, drawing.startY * w)
		finish.Position = UDim2.fromOffset(drawing.finishX * w, drawing.finishY * w)
		start.Visible = true
		-- drawn from the start line to the finish, as if by a pencil
		local seconds = GuiService.ReducedMotionEnabled and 0 or 0.7
		local began, shown = os.clock(), 0
		repeat
			local share = seconds > 0 and math.min((os.clock() - began) / seconds, 1) or 1
			for i = shown + 1, math.floor(#drawing.lines * share) do
				pieces[i].Visible = true
				shown = i
			end
			if share < 1 then
				RunService.Heartbeat:Wait()
			end
		until shown >= #drawing.lines or turn ~= mine
		if turn == mine then
			finish.Visible = true
		end
	end
	return {
		frame = paper,
		show = function(id: string)
			if id == showing or not Tracks.byId[id] then
				return
			end
			showing = id
			turn += 1
			local mine = turn
			for _, piece in pieces do
				piece.Visible = false
			end
			start.Visible, finish.Visible = false, false
			table.insert(wants, { id = id, aspect = aspect, most = most, done = function(drawing)
				if turn == mine then
					draw(id, drawing, mine)
				end
			end })
			if not working then
				working = true
				task.spawn(work)
			end
		end,
	}
end

-- ============ the pictures ============
local ready: { [string]: boolean } = {} -- pictures this machine has fetched
local waiting: { [string]: { (boolean) -> () } } = {}

-- Fetches one picture without holding anything up; `done` hears whether it worked. One that
-- failed is tried again the next time somebody asks: it may only have been the connection.
local function fetch(asset: string, done: (boolean) -> ())
	if ready[asset] then
		done(true)
		return
	elseif waiting[asset] then
		table.insert(waiting[asset], done)
		return
	end
	waiting[asset] = { done }
	task.spawn(function()
		local probe = Instance.new("ImageLabel")
		probe.Image = asset
		local good = false
		pcall(function()
			ContentProvider:PreloadAsync({ probe }, function(_, status: Enum.AssetFetchStatus)
				good = status == Enum.AssetFetchStatus.Success
			end)
		end)
		probe:Destroy()
		ready[asset] = good or nil
		local tell = waiting[asset]
		waiting[asset] = nil
		for _, fn in tell do
			task.spawn(fn, good)
		end
	end)
end

-- gets these courses' pictures ahead of time, one after the other; waits until it is through
function Preview.preload(ids: { string })
	for _, id in ids do
		local asset = CoursePictures.of(id)
		if asset and not ready[asset] then
			local over = false
			fetch(asset, function()
				over = true
			end)
			while not over do
				task.wait(0.1)
			end
			task.wait(0.25)
		end
	end
end

export type Picture = {
	frame: Frame,
	show: (id: string) -> (),
	lock: (need: string?) -> (), -- dark, with a padlock and what it takes ("" for no words); nil opens it
	dim: (on: boolean) -> (), -- dark, but nothing is said about it
}
type Look = {
	radius: number?,
	foot: number?, -- pixels at the bottom that words will cover: the drawing stays above them
	line: number?,
	most: number?, -- see Preview.sketch
	words: number?, -- size of what `lock` says
	onPhoto: ((boolean) -> ())?, -- hears whether a real picture is up, or the drawing
}

-- A picture `w` by `h` pixels. Until the real one has loaded, and for good if there is none,
-- it is the course's road drawn over the colours of its world.
function Preview.picture(parent: Instance, x: number, y: number, w: number, h: number, look: Look?): Picture
	local l: Look = look or {}
	local radius, line = l.radius or 6, l.line or 4
	local free = h - (l.foot or 0)
	local box = K.frame(parent, UDim2.fromOffset(w, h), UDim2.fromOffset(x, y), Color3.new(1, 1, 1), radius)
	box.Name = "Picture"
	local glow = parent:FindFirstChild("Glow") -- on a button: pointing at it lights the picture too
	if glow and glow:IsA("GuiObject") then
		glow.ZIndex = 2
	end
	local sky = K.shade(box, K.INK2, K.INK)
	K.shape(box, w * 0.8, free * 0.34, free * 0.5, free * 0.5, K.CREAM, free * 0.25).BackgroundTransparency = 0.88 -- a sun
	local photo = K.new("ImageLabel", { Name = "Photo", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Crop, Visible = false, ZIndex = 2 }, box) :: ImageLabel
	K.corner(photo, radius)
	local veil = K.frame(box, UDim2.fromScale(1, 1), UDim2.new(), K.INK, radius)
	veil.BackgroundTransparency = 0.38
	veil.ZIndex = 3
	veil.Visible = false

	local sketch: Sketch? = nil -- made only if it is needed
	local function draw(id: string)
		local s = sketch
		if not s then
			local side = math.max(line * 2.5, 8) -- room for the flag at the end of the road
			s = Preview.sketch(box, side, side, w - side * 2, free - side * 2, line, l.most)
			sketch = s
		end
		local own = s :: Sketch
		own.frame.Visible = true
		own.show(id)
	end

	local showing: string? = nil
	local turn = 0
	local function tell(real: boolean)
		if l.onPhoto then
			l.onPhoto(real)
		end
	end
	local function put(id: string, asset: string, mine: number)
		photo.Image = asset
		photo.Visible = true
		photo.ImageTransparency = 1
		K.tween(photo, 0.25, { ImageTransparency = 0 })
		tell(true)
		task.delay(0.35, function()
			if turn ~= mine then
				return
			elseif photo.IsLoaded then
				if sketch then
					sketch.frame.Visible = false -- nobody sees it under there
				end
			else -- dropped from memory meanwhile: the drawing until it is back
				draw(id)
			end
		end)
	end

	local locked, dimmed = false, false
	local bolt: Frame? = nil
	local words: TextLabel? = nil
	local function cover()
		veil.Visible = locked or dimmed
		if bolt then
			bolt.Visible = locked
		end
		if words then
			words.Visible = locked
		end
	end
	return {
		frame = box,
		show = function(id: string)
			if id == showing or not Tracks.byId[id] then
				return
			end
			showing = id
			turn += 1
			local mine = turn
			local color = Tracks.WORLDS[Tracks.byId[id].world].color
			sky.Color = ColorSequence.new(color:Lerp(K.INK, 0.45), color:Lerp(K.INK, 0.86))
			photo.Visible = false
			local asset = CoursePictures.of(id)
			if asset and ready[asset] then
				if sketch then
					sketch.frame.Visible = false -- it still shows the last course
				end
				put(id, asset, mine)
				return
			end
			tell(false)
			draw(id)
			if asset then
				fetch(asset, function(good)
					if good and turn == mine then
						put(id, asset, mine)
					end
				end)
			end
		end,
		lock = function(need: string?)
			locked = need ~= nil
			if need and not bolt then
				local px = math.clamp(free * 0.36, 22, 54)
				local size = l.words or 21
				local middle = need == "" and free / 2 or math.max(free / 2 - size * 0.8, px / 2 + 4)
				bolt = K.icon(veil, "lock", px, UDim2.fromOffset((w - px) / 2, middle - px / 2), K.BRASS)
				words = K.text(veil, "", size, { Position = UDim2.fromOffset(4, middle + px / 2 + 2), Size = UDim2.fromOffset(w - 8, size * 1.5), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
			end
			if need and words then
				words.Text = need
			end
			cover()
		end,
		dim = function(on: boolean)
			dimmed = on
			cover()
		end,
	}
end

-- ============ the badges ============
-- fills `row` with one chip per wild shape, in the order you meet them; `most` and `px` are
-- for a small card: how many chips, and how high
function Preview.badges(row: Frame, id: string, most: number?, px: number?)
	K.clear(row)
	local high = px or 32
	for i, badge in CourseSketch.badges(Tracks.byId[id].route.segments) do
		if most and i > most then
			break
		end
		local look = LOOKS[badge.kind]
		local chip = K.frame(row, UDim2.fromOffset(0, high), UDim2.new(), look.color, high / 4)
		chip.AutomaticSize = Enum.AutomaticSize.X
		chip.LayoutOrder = i
		K.new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, chip)
		K.text(chip, badge.count > 1 and ("%d %s"):format(badge.count, look.many or look.word) or look.word, high >= 32 and 21 or math.floor(high * 0.72), { Size = UDim2.new(0, 0, 1, -2), AutomaticSize = Enum.AutomaticSize.X, FontFace = K.DISPLAY, TextColor3 = look.ink or K.CREAM })
	end
end

-- fills `row` with five lamps: how hard the course is
Preview.LEVELS = { "Easy", "Medium", "Tricky", "Hard", "Extreme" }
function Preview.level(row: Frame, id: string, px: number): string
	K.clear(row)
	local level = CourseSketch.level(Tracks.byId[id].rivalCruise)
	K.pips(row, level, 5, px, UDim2.new(), K.INK3)
	return Preview.LEVELS[level]
end

return Preview
