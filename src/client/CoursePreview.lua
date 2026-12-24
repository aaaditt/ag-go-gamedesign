--!strict
-- What a menu shows of a course: a line drawing of its real road, and badges for its wild
-- shapes. Each course is worked out once, a bit per frame, and then remembered.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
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
type Want = { id: string, aspect: number, done: (CourseSketch.Drawing) -> () }
local wants: { Want } = {}
local working = false

local function rest()
	RunService.Heartbeat:Wait()
end
local function work()
	while #wants > 0 do
		local want = table.remove(wants) :: Want -- the newest is what they look at now
		local key = ("%s %.2f"):format(want.id, want.aspect)
		if not drawings[key] then
			local ok, problem = pcall(function()
				if not outlines[want.id] then
					rest()
					outlines[want.id] = CourseSketch.outline(Tracks.byId[want.id].route.segments)
				end
				drawings[key] = CourseSketch.draw(outlines[want.id], want.aspect, rest)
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
export type Sketch = { show: (id: string) -> () }

-- a drawing `w` by `h` pixels; `line` is how thick the road is
function Preview.sketch(parent: Instance, x: number, y: number, w: number, h: number, line: number): Sketch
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
			table.insert(wants, { id = id, aspect = aspect, done = function(drawing)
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

-- ============ the badges ============
-- fills `row` with one chip per wild shape, in the order you meet them
function Preview.badges(row: Frame, id: string)
	K.clear(row)
	for i, badge in CourseSketch.badges(Tracks.byId[id].route.segments) do
		local look = LOOKS[badge.kind]
		local chip = K.frame(row, UDim2.fromOffset(0, 32), UDim2.new(), look.color, 8)
		chip.AutomaticSize = Enum.AutomaticSize.X
		chip.LayoutOrder = i
		K.new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, chip)
		K.text(chip, badge.count > 1 and ("%d %s"):format(badge.count, look.many or look.word) or look.word, 21, { Size = UDim2.new(0, 0, 1, -2), AutomaticSize = Enum.AutomaticSize.X, FontFace = K.DISPLAY, TextColor3 = look.ink or K.CREAM })
	end
end

return Preview
