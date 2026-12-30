--!strict
-- The interface kit: one look for every screen. An inventors' fair: enamel signs with
-- brass edges and rivets, paper tickets, blueprint walls. Brass means value, coral is
-- the one thing to press. Everything is drawn from plain UI objects, no images.
-- How a thing is built, from the back: soft shadow, body, light on its top edge and shade on
-- its bottom one, brass rim, rivets. Things for sale lie in a `well`, a lit display case.
-- Panels are authored in pixels for a 1280x720 screen and scaled to fit; a phone shows
-- them at about 0.57, so text below 21 px is hard to read there.

local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Bus = require(script.Parent:WaitForChild("ClientBus"))

local K = {}

K.INK = Color3.fromRGB(24, 32, 52)
K.INK2 = Color3.fromRGB(38, 50, 78)
K.INK3 = Color3.fromRGB(58, 74, 110)
K.CREAM = Color3.fromRGB(255, 244, 220)
K.SAND = Color3.fromRGB(196, 190, 184)
K.BRASS = Color3.fromRGB(246, 188, 72)
K.CORAL = Color3.fromRGB(242, 92, 66)
K.TEAL = Color3.fromRGB(38, 160, 150)
K.GOOD = Color3.fromRGB(110, 214, 140)
K.BAD = Color3.fromRGB(255, 128, 112)
-- for paper: the bright greens and reds above vanish on cream
K.PAPER = Color3.fromRGB(252, 238, 208)
K.PAPER_INK = Color3.fromRGB(94, 82, 78)
K.GOOD_INK = Color3.fromRGB(24, 118, 72)
K.BAD_INK = Color3.fromRGB(184, 52, 38)
K.BLUEPRINT = Color3.fromRGB(34, 78, 124)
K.GROOVE = Color3.fromRGB(12, 16, 28) -- what is cut into a dark plate: bars, slots, price tags

-- The enamel of a display case, plainest first. It goes by the price, or by how rare the
-- thing is to earn; it is never left to luck and the words on the card never call it that.
export type Tier = { rim: Color3, body: Color3, light: Color3 }
K.TIERS = {
	{ rim = Color3.fromRGB(158, 174, 200), body = Color3.fromRGB(52, 68, 102), light = Color3.fromRGB(150, 180, 226) }, -- steel
	{ rim = Color3.fromRGB(92, 206, 188), body = Color3.fromRGB(22, 88, 92), light = Color3.fromRGB(110, 226, 206) }, -- verdigris
	{ rim = Color3.fromRGB(184, 144, 238), body = Color3.fromRGB(72, 52, 122), light = Color3.fromRGB(190, 156, 246) }, -- violet
	{ rim = Color3.fromRGB(250, 196, 84), body = Color3.fromRGB(128, 76, 30), light = Color3.fromRGB(255, 212, 122) }, -- gold
} :: { Tier }
function K.tierOf(coins: number): Tier
	return K.TIERS[coins < 1500 and 1 or coins < 4000 and 2 or coins < 9000 and 3 or 4]
end

K.DISPLAY = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)
K.BODY = Font.new("rbxasset://fonts/families/Nunito.json", Enum.FontWeight.SemiBold)
K.BODY_BOLD = Font.new("rbxasset://fonts/families/Nunito.json", Enum.FontWeight.ExtraBold)

type Props = { [string]: any }

function K.new(class: string, props: Props, parent: Instance?): any
	local inst = Instance.new(class)
	if inst:IsA("GuiObject") then
		inst.BorderSizePixel = 0
	end
	for k, val in props do
		(inst :: any)[k] = val
	end
	inst.Parent = parent
	return inst
end

function K.corner(target: GuiObject, px: number)
	K.new("UICorner", { CornerRadius = UDim.new(0, px) }, target)
end

local setUp = false
local function setUpOnce() -- needs a player, so it waits for the first screen
	if setUp then
		return
	end
	setUp = true
	-- what a gamepad has selected, in every screen
	local ring = K.new("Frame", { Name = "SelectionRing", Size = UDim2.new(1, 14, 1, 14), Position = UDim2.fromOffset(-7, -7), BackgroundTransparency = 1 }, nil)
	K.corner(ring, 14)
	K.new("UIStroke", { Color = K.CREAM, Thickness = 5 }, ring)
	local playerGui = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	playerGui.SelectionImageObject = ring
	UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.ButtonB then
			K.back()
		end
	end)
end

function K.screen(name: string, order: number?): ScreenGui
	setUpOnce()
	return K.new("ScreenGui", {
		Name = name,
		ResetOnSpawn = false,
		DisplayOrder = order or 0,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui"))
end

-- One UIScale per object. "Rest" is the size it returns to after a pop.
local function scaleOf(target: GuiObject): UIScale
	return target:FindFirstChildOfClass("UIScale") or K.new("UIScale", {}, target)
end
local function rescale(target: GuiObject, to: number)
	local scale = scaleOf(target)
	scale:SetAttribute("Rest", to)
	scale.Scale = to
end

-- keeps a pixel-authored panel the same share of any screen
function K.fit(target: GuiObject)
	local function update()
		local cam = workspace.CurrentCamera
		if cam then
			local vp = cam.ViewportSize
			rescale(target, math.clamp(math.min(vp.X / 1280, vp.Y / 720), 0.42, 1.6))
		end
	end
	update()
	local cam = workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(update)
	end
end

-- the same for a big menu: fills the space Roblox's top bar and phone notches leave free
function K.fitIn(target: GuiObject, w: number, h: number)
	local gui = target:FindFirstAncestorOfClass("ScreenGui") :: ScreenGui
	local function update()
		local room = gui.AbsoluteSize
		if room.X > 0 and room.Y > 0 then
			rescale(target, math.clamp(math.min(room.X / w, room.Y / h), 0.3, 1.8))
		end
	end
	update()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(update)
end

function K.frame(parent: Instance, size: UDim2, pos: UDim2, color: Color3?, radius: number?): Frame
	local f = K.new("Frame", { Size = size, Position = pos, BackgroundColor3 = color or K.INK, BackgroundTransparency = color and 0 or 1 }, parent)
	if radius then
		K.corner(f, radius)
	end
	return f
end

function K.text(parent: Instance, text: string, size: number, props: Props?): TextLabel
	local t = K.new("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = K.BODY,
		Text = text,
		TextSize = size,
		TextColor3 = K.CREAM,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
	}, nil)
	for k, val in props or {} do
		(t :: any)[k] = val
	end
	t.Parent = parent
	return t
end

-- ============ surfaces ============
function K.shade(target: Instance, top: Color3, bottom: Color3, rotation: number?): UIGradient
	return K.new("UIGradient", { Color = ColorSequence.new(top, bottom), Rotation = rotation or 90 }, target)
end

-- UIShadow and the round gradients are recent. Where a client hasn't got them, the thing they
-- would have lit is simply left as it is.
local shadows = true
local function shadow(target: GuiObject, props: Props): any
	if not shadows then
		return nil
	end
	local ok, made = pcall(K.new, "UIShadow", props, nil)
	if not ok then
		shadows = false
		return nil
	end
	made.Parent = target
	return made
end
-- the soft shade under something that stands `height` pixels proud of what is behind it
function K.shadow(target: GuiObject, height: number, spread: number?): any
	return shadow(target, { Color = Color3.fromRGB(6, 8, 18), Transparency = 0.5, BlurRadius = UDim.new(0, height * 2), Offset = UDim2.fromOffset(0, height), Spread = UDim2.fromOffset(spread or 0, spread or 0) })
end
-- light round something that is chosen or ready. Its `Enabled` turns it on and off
function K.glow(target: GuiObject, color: Color3, size: number?): any
	return shadow(target, { Color = color, Transparency = 0.25, BlurRadius = UDim.new(0, size or 18), Spread = UDim2.fromOffset(4, 4) })
end

-- a lamp behind something: bright in the middle, gone at the edges
function K.light(parent: Instance, color: Color3, strength: number, size: UDim2?, pos: UDim2?, radius: number?): Frame
	local f = K.frame(parent, size or UDim2.fromScale(1, 1), pos or UDim2.new(), color, radius)
	f.Name = "Light"
	local fade = K.new("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1 - strength), NumberSequenceKeypoint.new(0.5, 1 - strength * 0.5), NumberSequenceKeypoint.new(1, 1) }),
	}, f)
	pcall(function() -- without it the light simply falls from above
		fade.Type = (Enum :: any).GradientType.Elliptical
	end)
	return f
end

-- a pattern made of one repeated gradient; nil where gradients can't repeat
local function pattern(parent: Instance, color: Color3, strength: number, count: number, kind: string, radius: number?): Frame?
	local f = K.frame(parent, UDim2.fromScale(1, 1), UDim2.new(), color, radius)
	f.Name = "Pattern"
	local ok = pcall(function()
		local g = K.new("UIGradient", {
			Rotation = 45,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1 - strength),
				NumberSequenceKeypoint.new(0.46, 1 - strength),
				NumberSequenceKeypoint.new(0.5, 1),
				NumberSequenceKeypoint.new(0.96, 1),
				NumberSequenceKeypoint.new(1, 1 - strength),
			}),
		}, f)
		g.Type = (Enum :: any).GradientType[kind]
		g.TileMode = (Enum :: any).GradientTileMode.Repeat
		g.Scale = 1 / count
	end)
	if not ok then
		f:Destroy()
		return nil
	end
	return f
end
-- slanting stripes, for painted bands
function K.stripes(parent: Instance, color: Color3, strength: number, count: number, radius: number?): Frame?
	return pattern(parent, color, strength, count, "Linear", radius)
end
-- sunbeams behind a prize. Turning its gradient turns them
function K.rays(parent: Instance, color: Color3, strength: number, radius: number?): Frame?
	return pattern(parent, color, strength, 12, "Conical", radius)
end

-- A thin line just inside the edge, lit from above: what makes a plate look thick. `inset` is
-- how far in, `radius` that of the line itself.
function K.bevel(target: GuiObject, inset: number, radius: number, strength: number?): Frame
	local f = K.frame(target, UDim2.new(1, -2 * inset, 1, -2 * inset), UDim2.fromOffset(inset, inset), nil, radius)
	f.Name = "Bevel"
	local line = K.new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 2, Transparency = 1 - (strength or 0.4) }, f)
	K.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(10, 14, 30)), Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.75), NumberSequenceKeypoint.new(1, 0) }) }, line)
	return f
end

local METAL = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 230, 164)),
	ColorSequenceKeypoint.new(0.35, Color3.fromRGB(222, 158, 62)),
	ColorSequenceKeypoint.new(0.6, Color3.fromRGB(134, 86, 34)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(246, 198, 104)),
})
-- a polished brass rim
function K.edge(target: GuiObject, thickness: number?): UIStroke
	local stroke = K.new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = thickness or 4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, target)
	K.new("UIGradient", { Color = METAL, Rotation = 65 }, stroke)
	return stroke
end

-- the same in another metal
function K.rim(target: GuiObject, color: Color3, thickness: number): UIStroke
	local stroke = K.new("UIStroke", { Color = color, Thickness = thickness, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, target)
	K.new("UIGradient", { Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)), ColorSequenceKeypoint.new(0.55, Color3.fromRGB(140, 136, 156)), ColorSequenceKeypoint.new(1, Color3.fromRGB(226, 222, 236)) }), Rotation = 65 }, stroke)
	return stroke
end

-- a plain shape by its centre, in pixels: what the icons and pictures are made of
function K.shape(parent: Instance, x: number, y: number, w: number, h: number, color: Color3, radius: number?, rotation: number?): Frame
	local f = K.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = color, Rotation = rotation or 0 }, parent)
	if radius then
		K.corner(f, radius)
	end
	return f
end

function K.rivet(parent: Instance, pos: UDim2)
	local r = K.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = pos, Size = UDim2.fromOffset(9, 9), BackgroundColor3 = Color3.new(1, 1, 1) }, parent)
	K.corner(r, 5)
	K.shade(r, Color3.fromRGB(255, 232, 170), Color3.fromRGB(140, 90, 36), 60)
end

local BRASS_LIGHT, BRASS_DARK = Color3.fromRGB(255, 224, 150), Color3.fromRGB(160, 106, 44)
-- the big riveted plate behind a menu
function K.panel(parent: Instance, size: UDim2, pos: UDim2, color: Color3?): Frame
	local f = K.frame(parent, size, pos, color or K.INK, 12)
	f.Active = true
	K.shade(f, Color3.new(1, 1, 1), Color3.fromRGB(176, 182, 206))
	K.shadow(f, 8, 5)
	K.edge(f, 4)
	-- a plate of any size gets a second line and brass corners; a small one has no room
	local big = size.Y.Offset >= 150 and size.X.Offset >= 240
	if big then
		K.bevel(f, 6, 8, 0.3)
	end
	for _, x in { 0, 1 } do
		for _, y in { 0, 1 } do
			if big then
				local corner = K.new("Frame", { Name = "Corner", AnchorPoint = Vector2.new(x, y), Position = UDim2.fromScale(x, y), Size = UDim2.fromOffset(25, 25), BackgroundColor3 = Color3.new(1, 1, 1) }, f)
				K.corner(corner, 11)
				K.shade(corner, BRASS_LIGHT, BRASS_DARK, 65)
			end
			local at = UDim2.new(x, 13 - 26 * x, y, 13 - 26 * y)
			if big then -- its hole, or brass on brass would not show
				K.corner(K.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = at, Size = UDim2.fromOffset(12, 12), BackgroundColor3 = Color3.fromRGB(104, 64, 24) }, f), 6)
			end
			K.rivet(f, at)
		end
	end
	return f
end

-- an enamel name plate
function K.sign(parent: Instance, text: string, size: UDim2, pos: UDim2, color: Color3, textSize: number?): (Frame, TextLabel)
	local f = K.frame(parent, size, pos, color, 8)
	K.shade(f, Color3.new(1, 1, 1), Color3.fromRGB(186, 186, 200))
	K.shadow(f, 4)
	K.edge(f, 3)
	K.bevel(f, 4, 5, 0.45)
	K.rivet(f, UDim2.new(0, 13, 0.5, 0))
	K.rivet(f, UDim2.new(1, -13, 0.5, 0))
	local t = K.text(f, text, textSize or 32, { Size = UDim2.new(1, -44, 1, -2), Position = UDim2.fromOffset(22, 0), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
	return f, t
end

-- a paper ticket. `behind` is the colour around it: the punched notches are drawn in it
function K.ticket(parent: Instance, size: UDim2, pos: UDim2, behind: Color3?): Frame
	local f = K.frame(parent, size, pos, K.PAPER, 6)
	K.shade(f, Color3.new(1, 1, 1), Color3.fromRGB(232, 218, 200))
	if size.Y.Offset >= 60 then -- the printed frame every real ticket has
		K.new("UIStroke", { Color = Color3.fromRGB(196, 160, 104), Thickness = 1.5, Transparency = 0.45 }, K.frame(f, UDim2.new(1, -10, 1, -10), UDim2.fromOffset(5, 5), nil, 4))
	end
	if behind then
		for x = 0, 1 do
			local notch = K.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(x, 0.5), Size = UDim2.fromOffset(20, 20), BackgroundColor3 = behind }, f)
			K.corner(notch, 10)
		end
	else
		K.shadow(f, 4)
	end
	return f
end

-- ============ pieces of a card ============
-- a lit display case, for the picture of a thing
function K.well(parent: Instance, size: UDim2, pos: UDim2, tier: Tier, radius: number?): Frame
	local r = radius or 7
	local f = K.frame(parent, size, pos, tier.body:Lerp(K.GROOVE, 0.55), r)
	f.Name = "Well"
	K.light(f, tier.light, 0.72, nil, nil, r)
	K.new("UIStroke", { Color = K.GROOVE, Thickness = 2, Transparency = 0.25 }, f)
	return f
end

-- a groove with a bar in it. Set the bar's Size to fromScale(share, 1)
function K.track(parent: Instance, size: UDim2, pos: UDim2, color: Color3, groove: Color3?): (Frame, Frame)
	local r = math.max(math.floor(size.Y.Offset / 2), 1)
	local track = K.frame(parent, size, pos, groove or K.GROOVE, r)
	K.new("UIStroke", { Color = groove and groove:Lerp(K.INK, 0.35) or K.INK3, Thickness = 1.5, Transparency = 0.2 }, track)
	local fill = K.frame(track, UDim2.fromScale(0, 1), UDim2.new(), color, r)
	-- the light along the top of a glass tube
	K.new("UIGradient", { Rotation = 90, Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)), ColorSequenceKeypoint.new(0.45, Color3.fromRGB(236, 236, 240)), ColorSequenceKeypoint.new(1, Color3.fromRGB(158, 154, 172)) }) }, fill)
	return track, fill
end

-- a round enamel badge with a drawing on it; `pos` is its middle
function K.medal(parent: Instance, icon: string, px: number, pos: UDim2, color: Color3, ink: Color3?): Frame
	local disc = K.new("Frame", { Name = "Medal", AnchorPoint = Vector2.new(0.5, 0.5), Position = pos, Size = UDim2.fromOffset(px, px), BackgroundColor3 = color }, parent) :: Frame
	K.corner(disc, math.ceil(px / 2))
	K.shade(disc, Color3.new(1, 1, 1), Color3.fromRGB(176, 176, 194))
	K.edge(disc, math.max(math.floor(px / 14), 2))
	local inside = math.floor(px * 0.58)
	K.icon(disc, icon, inside, UDim2.fromOffset((px - inside) / 2, (px - inside) / 2), ink or K.CREAM, color)
	return disc
end

-- The heading of a part of a screen, 34 high: a badge, the words, and a brass line that runs
-- out to `width`. Leave the line out (nil) where something stands beside the words.
function K.heading(parent: Instance, icon: string, text: string, x: number, y: number, color: Color3, width: number?): TextLabel
	K.medal(parent, icon, 34, UDim2.fromOffset(x + 17, y + 17), color)
	local t = K.text(parent, text, 26, { Position = UDim2.fromOffset(x + 44, y), Size = UDim2.fromOffset(0, 34), AutomaticSize = Enum.AutomaticSize.X, FontFace = K.DISPLAY, TextColor3 = K.BRASS })
	if width then
		local line = K.frame(parent, UDim2.fromOffset(width, 3), UDim2.fromOffset(x, y + 38), K.BRASS, 2)
		K.new("UIGradient", { Transparency = NumberSequence.new(0.2, 1) }, line)
	end
	return t
end

-- A tag with a few words and perhaps an icon, both in its middle: a price, or what has become
-- of the thing. The same looks mean the same on every screen.
export type Look = "price" | "short" | "yours" | "worn" | "locked" | "plain"
export type Tag = { frame: Frame, set: (look: Look, words: string, icon: string?) -> () }
local LOOKS: { [string]: { body: Color3, words: Color3, rim: Color3 } } = {
	price = { body = K.BRASS, words = K.INK, rim = Color3.fromRGB(255, 226, 150) }, -- within reach
	short = { body = K.GROOVE, words = Color3.fromRGB(240, 206, 140), rim = Color3.fromRGB(150, 112, 56) }, -- not yet
	yours = { body = K.TEAL:Lerp(K.INK, 0.25), words = K.CREAM, rim = Color3.fromRGB(104, 208, 194) },
	worn = { body = K.CREAM, words = K.GOOD_INK, rim = K.GOOD },
	locked = { body = K.GROOVE, words = K.SAND, rim = K.INK3 },
	plain = { body = K.INK, words = K.CREAM, rim = K.INK3 },
}
function K.tag(parent: Instance, size: UDim2, pos: UDim2, textSize: number): Tag
	local f = K.frame(parent, size, pos, K.INK, math.floor(size.Y.Offset / 2))
	f.Name = "Tag"
	K.shade(f, Color3.new(1, 1, 1), Color3.fromRGB(206, 202, 212))
	local rim = K.new("UIStroke", { Thickness = 2 }, f)
	local row = K.frame(f, UDim2.new(1, 0, 1, -1), UDim2.new())
	local list = K.list(row, 6, Enum.FillDirection.Horizontal)
	list.HorizontalAlignment, list.VerticalAlignment = Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center
	local label = K.text(row, "", textSize, { LayoutOrder = 2, Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X, FontFace = K.DISPLAY })
	local drawn: Frame? = nil
	local as = ""
	local function set(look: Look, words: string, icon: string?)
		local l = LOOKS[look]
		f.BackgroundColor3, rim.Color, label.TextColor3, label.Text = l.body, l.rim, l.words, words
		local key = icon and icon .. look or ""
		if key ~= as then
			as = key
			if drawn then
				drawn:Destroy()
				drawn = nil
			end
			if icon then
				local px = math.floor(size.Y.Offset * (icon == "coin" and 0.72 or 0.6))
				local made = K.icon(row, icon, px, UDim2.new(), l.words, l.body)
				made.LayoutOrder = 1
				drawn = made
			end
		end
	end
	return { frame = f, set = set }
end

-- what is in the wallet: a slot with a coin and the number. Give the number to K.count
function K.purse(parent: Instance, size: UDim2, pos: UDim2): (Frame, Frame, TextLabel)
	local h = size.Y.Offset
	local f = K.frame(parent, size, pos, K.GROOVE, math.floor(h / 2))
	K.shade(f, Color3.fromRGB(190, 190, 206), Color3.new(1, 1, 1))
	K.shadow(f, 3)
	K.edge(f, 3)
	local coin = K.icon(f, "coin", h - 12, UDim2.fromOffset(6, 6))
	local t = K.text(f, "", 28, { Position = UDim2.fromOffset(h + 6, 0), Size = UDim2.new(1, -h - 20, 1, -2), FontFace = K.DISPLAY, TextColor3 = K.BRASS })
	return f, coin, t
end

-- great dim cogs behind a menu that has no plate of its own; `w` by `h` is the menu
function K.works(parent: Instance, w: number, h: number)
	for _, cog in { { 40, h - 40, 420, 12 }, { w - 60, 60, 340, 30 }, { w - 330, h + 30, 220, 5 } } do
		local x, y, px, turn = cog[1], cog[2], cog[3], cog[4]
		local g = K.icon(parent, "gear", px, UDim2.fromOffset(x - px / 2, y - px / 2), Color3.fromRGB(28, 36, 60), Color3.fromRGB(20, 26, 44))
		g.Rotation = turn
		g.ZIndex = 0
	end
end

-- a line of stitches or perforations, `length` pixels long
function K.dashes(parent: Instance, x: number, y: number, length: number, vertical: boolean, color: Color3)
	for at = 5, length - 5, 14 do
		K.shape(parent, vertical and x or x + at, vertical and y + at or y, vertical and 3 or 8, vertical and 8 or 3, color, 2)
	end
end

-- squared paper, `w` by `h` pixels
function K.blueprint(parent: Instance, w: number, h: number)
	local line = Color3.fromRGB(150, 200, 240)
	for x = 30, w - 1, 30 do
		K.shape(parent, x, h / 2, 1, h, line).BackgroundTransparency = x % 120 == 0 and 0.65 or 0.86
	end
	for y = 30, h - 1, 30 do
		K.shape(parent, w / 2, y, w, 1, line).BackgroundTransparency = y % 120 == 0 and 0.65 or 0.86
	end
end

-- a cloth ribbon for news
function K.ribbon(parent: Instance, text: string, size: UDim2, pos: UDim2, textSize: number): (Frame, TextLabel)
	local f = K.frame(parent, size, pos, K.CORAL, 3)
	K.shade(f, Color3.new(1, 1, 1), Color3.fromRGB(222, 206, 206))
	K.new("UIStroke", { Color = K.CREAM, Thickness = 2 }, f)
	K.shadow(f, 3)
	for y = 0, 1 do -- its hem
		K.frame(f, UDim2.new(1, 0, 0, 1), UDim2.new(0, 0, y, 3 - 7 * y), K.CREAM).BackgroundTransparency = 0.6
	end
	local t = K.text(f, text, textSize, { Size = UDim2.new(1, -12, 1, 0), Position = UDim2.fromOffset(6, 0), FontFace = K.DISPLAY, TextXAlignment = Enum.TextXAlignment.Center })
	return f, t
end

-- level lamps: n lit out of `of`
function K.pips(parent: Instance, n: number, of: number, px: number, pos: UDim2, off: Color3?): Frame
	local row = K.frame(parent, UDim2.fromOffset(of * (px + 4) - 4, px), pos)
	for i = 1, of do
		local dot = K.shape(row, (i - 1) * (px + 4) + px / 2, px / 2, px, px, i <= n and K.BRASS or off or K.INK, px)
		K.new("UIStroke", { Color = Color3.fromRGB(134, 86, 34), Thickness = 1.5 }, dot)
	end
	return row
end

-- ============ icons ============
type Bit = (x: number, y: number, w: number, h: number, color: Color3?, round: number?, rotation: number?) -> Frame
local ICONS: { [string]: (Bit, Color3, Frame) -> () } = {
	coin = function(b)
		b(0.5, 0.54, 0.92, 0.92, Color3.fromRGB(150, 98, 36), 1)
		b(0.5, 0.47, 0.88, 0.88, K.BRASS, 1)
		b(0.5, 0.47, 0.62, 0.62, Color3.fromRGB(222, 156, 52), 1)
		b(0.5, 0.47, 0.2, 0.2, Color3.fromRGB(255, 226, 150), 0, 45)
	end,
	lock = function(b, c)
		local hoop = b(0.5, 0.36, 0.44, 0.5, c, 1)
		hoop.BackgroundTransparency = 1
		K.new("UIStroke", { Color = c, Thickness = 3 }, hoop)
		b(0.5, 0.68, 0.76, 0.52, c, 0.12)
		b(0.5, 0.68, 0.14, 0.24, K.INK, 0.07)
	end,
	tick = function(b, c)
		b(0.29, 0.62, 0.42, 0.17, c, 0.08, 45)
		b(0.6, 0.5, 0.72, 0.17, c, 0.08, -52)
	end,
	gear = function(b, c)
		for i = 0, 3 do
			b(0.5, 0.5, 0.94, 0.2, c, 0.04, i * 45)
		end
		b(0.5, 0.5, 0.68, 0.68, c, 1)
		b(0.5, 0.5, 0.28, 0.28, K.INK, 1)
	end,
	map = function(b, c)
		for i = 0, 2 do
			b(0.2 + i * 0.3, i == 1 and 0.55 or 0.47, 0.29, 0.76, i == 1 and c:Lerp(K.INK, 0.22) or c, 0.02)
		end
		b(0.28, 0.66, 0.14, 0.14, K.CORAL, 1)
		b(0.5, 0.55, 0.12, 0.05, K.INK, 0.02, -30)
		b(0.74, 0.36, 0.17, 0.17, K.CORAL, 1)
	end,
	wrench = function(b, c)
		b(0.44, 0.58, 0.8, 0.2, c, 0.1, -45)
		b(0.72, 0.28, 0.48, 0.48, c, 1)
		b(0.84, 0.16, 0.34, 0.18, K.INK, 0.03, -45)
	end,
	bolt = function(b, c)
		b(0.44, 0.33, 0.22, 0.58, c, 0.03, 28)
		b(0.5, 0.52, 0.52, 0.16, c, 0.03, 8)
		b(0.56, 0.7, 0.2, 0.54, c, 0.03, 28)
	end,
	people = function(b, c)
		b(0.7, 0.32, 0.28, 0.28, c:Lerp(K.INK, 0.3), 1)
		b(0.7, 0.72, 0.44, 0.44, c:Lerp(K.INK, 0.3), 0.2)
		b(0.36, 0.3, 0.34, 0.34, c, 1)
		b(0.36, 0.74, 0.54, 0.48, c, 0.22)
	end,
	flag = function(b, c)
		b(0.2, 0.52, 0.1, 0.92, c, 0.05)
		for x = 0, 2 do
			for y = 0, 1 do
				b(0.36 + x * 0.22, 0.2 + y * 0.22, 0.22, 0.22, (x + y) % 2 == 0 and c or K.INK)
			end
		end
	end,
	exit = function(b, c)
		b(0.3, 0.5, 0.44, 0.9, c, 0.05)
		b(0.4, 0.52, 0.09, 0.09, K.INK, 1)
		b(0.76, 0.5, 0.34, 0.12, c, 0.04)
		b(0.84, 0.42, 0.25, 0.11, c, 0.04, 45)
		b(0.84, 0.58, 0.25, 0.11, c, 0.04, -45)
	end,
	list = function(b, c)
		b(0.5, 0.52, 0.74, 0.9, c, 0.06)
		b(0.5, 0.1, 0.34, 0.16, K.BRASS, 0.04)
		for i = 0, 2 do
			b(0.5, 0.36 + i * 0.2, 0.5, 0.08, K.INK, 0.02)
		end
	end,
	gift = function(b, c)
		b(0.5, 0.66, 0.78, 0.54, c, 0.06)
		b(0.5, 0.38, 0.92, 0.2, c:Lerp(Color3.new(1, 1, 1), 0.25), 0.05)
		b(0.5, 0.6, 0.16, 0.66, K.CORAL)
		b(0.37, 0.19, 0.3, 0.15, K.CORAL, 0.07, 32)
		b(0.63, 0.19, 0.3, 0.15, K.CORAL, 0.07, -32)
	end,
	cart = function(b, c)
		b(0.14, 0.2, 0.26, 0.11, c, 0.05)
		b(0.27, 0.42, 0.11, 0.52, c, 0.05, -14)
		b(0.6, 0.42, 0.66, 0.36, c, 0.05)
		b(0.6, 0.42, 0.06, 0.36, K.INK)
		b(0.58, 0.68, 0.6, 0.1, c, 0.04)
		b(0.4, 0.86, 0.2, 0.2, c, 1)
		b(0.78, 0.86, 0.2, 0.2, c, 1)
	end,
	mask = function(b, c)
		b(0.5, 0.46, 0.94, 0.46, c, 0.22)
		b(0.3, 0.64, 0.4, 0.26, c, 0.13)
		b(0.7, 0.64, 0.4, 0.26, c, 0.13)
		b(0.29, 0.47, 0.25, 0.2, K.INK, 0.1, 12)
		b(0.71, 0.47, 0.25, 0.2, K.INK, 0.1, -12)
	end,
	calendar = function(b, c)
		b(0.5, 0.56, 0.86, 0.78, c, 0.08)
		b(0.5, 0.26, 0.86, 0.2, K.CORAL, 0.06)
		b(0.28, 0.14, 0.1, 0.22, c, 0.05)
		b(0.72, 0.14, 0.1, 0.22, c, 0.05)
		for i = 0, 5 do
			b(0.28 + i % 3 * 0.22, 0.54 + i // 3 * 0.22, 0.13, 0.13, K.INK, 0.03)
		end
	end,
	-- one per part slot
	frame = function(b, c)
		b(0.5, 0.48, 0.94, 0.3, c, 0.08)
		b(0.36, 0.3, 0.12, 0.26, c, 0.03, -12)
		b(0.24, 0.7, 0.3, 0.3, c, 1)
		b(0.76, 0.7, 0.3, 0.3, c, 1)
		b(0.24, 0.7, 0.12, 0.12, K.INK, 1)
		b(0.76, 0.7, 0.12, 0.12, K.INK, 1)
	end,
	engine = function(b, c)
		b(0.46, 0.62, 0.8, 0.46, c, 0.2)
		b(0.28, 0.27, 0.16, 0.34, c, 0.02)
		b(0.28, 0.12, 0.28, 0.1, c, 0.03)
		b(0.6, 0.62, 0.24, 0.24, K.INK, 1)
		b(0.92, 0.62, 0.12, 0.26, c, 0.03)
	end,
	wheels = function(b, c)
		b(0.5, 0.5, 0.94, 0.94, c, 1)
		b(0.5, 0.5, 0.62, 0.62, K.INK, 1)
		for i = 0, 2 do
			b(0.5, 0.5, 0.66, 0.08, c, 0, i * 60)
		end
		b(0.5, 0.5, 0.24, 0.24, c, 1)
	end,
	nose = function(b, c)
		b(0.68, 0.5, 0.5, 0.62, c, 0.05)
		b(0.42, 0.5, 0.44, 0.44, c, 0.04, 45)
		b(0.76, 0.5, 0.08, 0.62, K.INK)
	end,
	wing = function(b, c)
		b(0.5, 0.26, 0.96, 0.16, c, 0.07)
		b(0.5, 0.58, 0.8, 0.14, c, 0.06)
		b(0.26, 0.56, 0.08, 0.66, c)
		b(0.74, 0.56, 0.08, 0.66, c)
	end,
	block = function(b, c)
		b(0.5, 0.36, 0.92, 0.28, c, 0.05)
		b(0.5, 0.58, 0.4, 0.3, c)
		b(0.5, 0.8, 0.7, 0.2, c, 0.04)
	end,
	paint = function(b, c)
		b(0.5, 0.62, 0.68, 0.62, c, 0.08)
		b(0.5, 0.34, 0.78, 0.14, c:Lerp(K.INK, 0.25), 0.06)
		b(0.62, 0.52, 0.14, 0.42, K.CORAL, 0.07)
		b(0.5, 0.38, 0.5, 0.1, K.CORAL, 0.04)
	end,
}
-- a small drawing, `px` square
-- `hole` is what shows through its cut-outs, for a drawing that is ink itself
function K.icon(parent: Instance, name: string, px: number, pos: UDim2, color: Color3?, hole: Color3?): Frame
	local holder = K.new("Frame", { Name = "Icon", Size = UDim2.fromOffset(px, px), Position = pos, BackgroundTransparency = 1 }, parent) :: Frame
	local c = color or K.CREAM
	local line = hole and Color3.new(c.R, c.G, c.B + 0.001) or c -- told apart from the ink of the cut-outs
	ICONS[name](function(x, y, w, h, tint, round, rotation)
		local radius = round and round > 0 and round * px * (round == 1 and 0.5 or 1) or nil
		return K.shape(holder, x * px, y * px, w * px, h * px, tint == K.INK and hole or tint or c, radius, rotation)
	end, line, holder)
	return holder
end

-- ============ buttons ============
local LIT = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
	ColorSequenceKeypoint.new(0.5, Color3.new(1, 1, 1)),
	ColorSequenceKeypoint.new(0.501, Color3.new()),
	ColorSequenceKeypoint.new(1, Color3.new()),
})
local function edges(height: number): NumberSequence
	-- a tall card is no thicker than a tall button
	local lip = height > 100 and 10 / height or 0.12
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.42), -- a bright edge
		NumberSequenceKeypoint.new(lip / 3, 0.5),
		NumberSequenceKeypoint.new(lip / 3 + 0.001, 0.78), -- the gloss, gone by the middle
		NumberSequenceKeypoint.new(0.46, 0.97),
		NumberSequenceKeypoint.new(0.5, 1),
		NumberSequenceKeypoint.new(1 - lip, 0.84), -- and shade towards the lip
		NumberSequenceKeypoint.new(1 - lip + 0.001, 0.58),
		NumberSequenceKeypoint.new(1, 0.5),
	})
end
-- Makes any button look like a raised enamel key: light on the top edge, a dark lip below.
-- Pressing swaps the two, so the key sinks. Leaves the button's own colour alone.
function K.dress(b: TextButton, radius: number)
	b.AutoButtonColor = false
	local depth = K.frame(b, UDim2.fromScale(1, 1), UDim2.new(), Color3.new(1, 1, 1), radius)
	depth.Name = "Depth"
	depth.ZIndex = 0 -- under whatever is on the button, so that a picture keeps its colours
	local light = K.new("UIGradient", { Color = LIT, Transparency = edges(b.Size.Y.Offset), Rotation = 90 }, depth) :: UIGradient
	local glow = K.frame(b, UDim2.fromScale(1, 1), UDim2.new(), Color3.new(1, 1, 1), radius)
	glow.Name = "Glow"
	glow.BackgroundTransparency = 1
	local selected = false
	local function show()
		local state = b.GuiState
		local down = state == Enum.GuiState.Press
		light.Rotation = down and 270 or 90
		if down then -- at once, and dark: a press has to show under a thumb too
			glow.BackgroundColor3 = Color3.new()
			glow.BackgroundTransparency = 0.72
		end
		K.tween(glow, down and 0.05 or 0.16, {
			BackgroundColor3 = down and Color3.new() or Color3.new(1, 1, 1),
			BackgroundTransparency = down and 0.72 or (selected or state == Enum.GuiState.Hover) and 0.84 or 1,
		})
	end
	b:GetPropertyChangedSignal("GuiState"):Connect(show)
	b.SelectionGained:Connect(function()
		selected = true
		show()
	end)
	b.SelectionLost:Connect(function()
		selected = false
		show()
	end)
end

function K.button(parent: Instance, text: string, size: UDim2, pos: UDim2, color: Color3, onClick: () -> ()): TextButton
	local b = K.new("TextButton", {
		Size = size,
		Position = pos,
		BackgroundColor3 = color,
		FontFace = K.DISPLAY,
		Text = text,
		TextSize = 22,
		TextColor3 = K.CREAM,
	}, parent) :: TextButton
	K.corner(b, 8)
	K.dress(b, 8)
	K.new("UIStroke", { Color = K.GROOVE, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
	K.shadow(b, 3)
	b.Activated:Connect(function()
		Bus.fire("uiClick")
		onClick()
	end)
	return b
end

-- icon on the left, words beside it
function K.iconButton(parent: Instance, icon: string, text: string, size: UDim2, pos: UDim2, color: Color3, onClick: () -> ()): (TextButton, TextLabel)
	local b = K.button(parent, "", size, pos, color, onClick)
	local holder = K.icon(b, icon, 30, UDim2.new(0, 14, 0.5, -1))
	holder.AnchorPoint = Vector2.new(0, 0.5)
	K.wiggleOn(b, holder)
	local t = K.text(b, text, 24, { Position = UDim2.fromOffset(56, 0), Size = UDim2.new(1, -62, 1, -4), FontFace = K.DISPLAY })
	return b, t
end

-- a quick shake of the head; for a small drawing
function K.wiggle(icon: GuiObject)
	icon.Rotation = -14
	TweenService:Create(icon, TweenInfo.new(0.7, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out), { Rotation = 0 }):Play()
end

-- `icon` wiggles whenever `b` is pointed at or selected
function K.wiggleOn(b: GuiButton, icon: GuiObject)
	b:GetPropertyChangedSignal("GuiState"):Connect(function()
		if b.GuiState == Enum.GuiState.Hover then
			K.wiggle(icon)
		end
	end)
	b.SelectionGained:Connect(function()
		K.wiggle(icon)
	end)
end

-- "tap here and you will receive something": a dot on a button's corner, and for nothing
-- else. Brass, because coral is the one thing to press. Hidden until you show it.
function K.dot(parent: GuiObject): Frame
	local dot = K.new("Frame", { Name = "Dot", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -8, 0, 8), Size = UDim2.fromOffset(20, 20), BackgroundColor3 = K.BRASS, Visible = false, ZIndex = 5 }, parent) :: Frame
	K.corner(dot, 10)
	K.new("UIStroke", { Color = K.CREAM, Thickness = 3 }, dot)
	return dot
end

function K.list(parent: Instance, pad: number, dir: Enum.FillDirection?): UIListLayout
	return K.new("UIListLayout", {
		Padding = UDim.new(0, pad),
		FillDirection = dir or Enum.FillDirection.Vertical,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, parent)
end

function K.clear(parent: Instance)
	for _, c in parent:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

function K.pop(target: GuiObject)
	local s = target:FindFirstChildOfClass("UIScale")
	if not s then
		return
	end
	local rest = (s:GetAttribute("Rest") :: number?) or s.Scale
	s:SetAttribute("Rest", rest) -- a second pop can start before the first one ends
	s.Scale = rest * 0.92
	TweenService:Create(s, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = rest }):Play()
end

-- overshoots and settles; for things that arrive
function K.spring(target: Instance, seconds: number, goal: Props)
	TweenService:Create(target, TweenInfo.new(seconds, Enum.EasingStyle.Back, Enum.EasingDirection.Out), goal):Play()
end
-- draws back first, then goes; for things that leave
function K.leave(target: Instance, seconds: number, goal: Props)
	TweenService:Create(target, TweenInfo.new(seconds, Enum.EasingStyle.Back, Enum.EasingDirection.In), goal):Play()
end

-- where something belongs, remembered so that it can be moved about and brought back
local homes: { [GuiObject]: UDim2 } = setmetatable({}, { __mode = "k" }) :: any
local function homeOf(target: GuiObject): UDim2
	local home = homes[target] or target.Position
	homes[target] = home
	return home
end

-- "no": a short sideways shudder. Only for things that otherwise stay where they are.
local shudders: { [GuiObject]: number } = setmetatable({}, { __mode = "k" }) :: any
function K.shake(target: GuiObject)
	local home = homeOf(target)
	local mine = (shudders[target] or 0) + 1
	shudders[target] = mine
	task.spawn(function()
		for _, x in { 9, -8, 6, -4, 2, 0 } do
			if shudders[target] ~= mine then
				return
			end
			K.tween(target, 0.045, { Position = home + UDim2.fromOffset(x, 0) })
			task.wait(0.045)
		end
	end)
end

-- Coins hop out of one place on the screen and drop into another. Both are absolute
-- positions (AbsolutePosition). `landed` runs for each coin.
function K.coins(gui: ScreenGui, from: Vector2, to: Vector2, count: number, landed: (() -> ())?)
	local a, b = from - gui.AbsolutePosition, to - gui.AbsolutePosition
	for i = 1, count do
		local coin = K.icon(gui, "coin", 28, UDim2.fromOffset(a.X, a.Y))
		coin.AnchorPoint = Vector2.new(0.5, 0.5)
		coin.ZIndex = 60
		local turn = (i / count + math.random() * 0.1) * 2 * math.pi
		local out = a + Vector2.new(math.cos(turn), math.sin(turn)) * math.random(26, 64)
		K.tween(coin, 0.24, { Position = UDim2.fromOffset(out.X, out.Y) })
		task.delay(0.24 + i * 0.05, function()
			TweenService:Create(coin, TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.fromOffset(b.X, b.Y) }):Play()
			task.wait(0.42)
			coin:Destroy()
			if landed then
				landed()
			end
		end)
	end
end

function K.tween(target: Instance, seconds: number, goal: Props)
	TweenService:Create(target, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal):Play()
end

-- runs a number up (or down) to its new value; the first value just appears
local counts: { [TextLabel]: { shown: number, goal: number } } = setmetatable({}, { __mode = "k" }) :: any
function K.count(label: TextLabel, to: number, words: ((number) -> string)?)
	local say = words or K.comma
	local run = counts[label]
	if not run then
		counts[label] = { shown = to, goal = to }
		label.Text = say(to)
		return
	elseif run.goal == to then
		label.Text = say(math.round(run.shown))
		return
	end
	local mine = { shown = run.shown, goal = to }
	counts[label] = mine
	local from, start = run.shown, os.clock()
	task.spawn(function()
		repeat
			RunService.RenderStepped:Wait()
			local t = math.min((os.clock() - start) / 0.6, 1)
			mine.shown = from + (to - from) * (1 - (1 - t) ^ 3)
			if counts[label] == mine then
				label.Text = say(math.round(mine.shown))
			end
		until t >= 1 or counts[label] ~= mine or not label.Parent
	end)
end

-- a handful of brass and paper scraps, thrown from a point
function K.burst(parent: Instance, pos: UDim2, pieces: number?)
	local colors = { K.BRASS, K.CORAL, K.CREAM, K.TEAL }
	for i = 1, pieces or 16 do
		local bit = K.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = pos, Size = UDim2.fromOffset(math.random(7, 14), math.random(5, 9)), BackgroundColor3 = colors[i % 4 + 1], Rotation = math.random(0, 180), ZIndex = 50 }, parent)
		local a, far = math.random() * 2 * math.pi, math.random(70, 190)
		K.tween(bit, 0.7, { Position = pos + UDim2.fromOffset(math.cos(a) * far, math.sin(a) * far * 0.7 + 30), Rotation = math.random(-360, 360), BackgroundTransparency = 1 })
		task.delay(0.75, bit.Destroy, bit)
	end
end

-- ============ menus: one open at a time ============
type Menu = { shade: GuiObject, panel: GuiObject, dim: number, onClose: (() -> ())? }
local menu: Menu? = nil

function K.select(target: GuiObject?)
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = target
	end
end

local AWAY = UDim2.fromScale(0, 1) -- the shade is at least the screen's size, so this is off it

-- fades the backdrop in while the panel rises from below and settles; a gamepad starts
-- on `first`
function K.open(shade: GuiObject, panel: GuiObject, first: GuiObject?, onClose: (() -> ())?)
	if menu and menu.shade == shade then
		return
	end
	K.close()
	local dim = (shade:GetAttribute("Dim") :: number?) or shade.BackgroundTransparency
	shade:SetAttribute("Dim", dim)
	menu = { shade = shade, panel = panel, dim = dim, onClose = onClose }
	shade.Visible = true
	shade.BackgroundTransparency = 1
	K.tween(shade, 0.18, { BackgroundTransparency = dim })
	local home = homeOf(panel)
	panel.Position = home + AWAY
	TweenService:Create(panel, TweenInfo.new(0.32, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Position = home }):Play()
	local s = scaleOf(panel)
	local rest = (s:GetAttribute("Rest") :: number?) or s.Scale
	s:SetAttribute("Rest", rest)
	s.Scale = rest * 0.94
	K.spring(s, 0.42, { Scale = rest })
	K.select(first)
end

-- closes the open menu, or only `which` if that is the one open
function K.close(which: GuiObject?)
	local m = menu
	if not m or (which and m.shade ~= which) then
		return
	end
	menu = nil
	local selected = GuiService.SelectedObject
	if selected and selected:IsDescendantOf(m.shade) then
		GuiService.SelectedObject = nil
	end
	if m.onClose then
		m.onClose()
	end
	K.leave(m.panel, 0.22, { Position = homeOf(m.panel) + AWAY })
	K.tween(m.shade, 0.22, { BackgroundTransparency = 1 })
	task.delay(0.22, function()
		if not menu or menu.shade ~= m.shade then
			m.shade.Visible = false
		end
	end)
end

function K.menuOpen(): boolean
	return menu ~= nil
end

function K.isOpen(shade: GuiObject): boolean
	return menu ~= nil and menu.shade == shade
end

-- gamepad B: out of the menu, or out of the buttons and back to walking
function K.back()
	if menu then
		K.close()
	else
		GuiService.SelectedObject = nil
	end
end

function K.stars(n: number, of: number): string
	return string.rep("★", n) .. string.rep("☆", math.max(of - n, 0))
end

function K.comma(n: number): string
	local s = tostring(math.floor(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end

function K.json(attr: any): { [string]: any }
	if type(attr) ~= "string" then
		return {}
	end
	local ok, t = pcall(function()
		return game:GetService("HttpService"):JSONDecode(attr)
	end)
	return (ok and type(t) == "table") and t or {}
end

return K
