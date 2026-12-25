"""test_toppers - measures every topper on every rig without Roblox Studio.

It runs the game's own KartModel and TopperModel in bin/luau.exe with just enough of Roblox's
vectors and frames, and checks, on all nine frames with every part of every slot:
  * nothing reaches the box a topper stands in, however wheels, wings and flags are turned
  * every topper stays inside that box while it moves, and has at most 12 pieces
  * no piece collides, stops rays or has mass
  * from the chase camera it hides neither the driver nor the road ahead

Run:  python tools/test_toppers.py
"""
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SHARED = "DriverModel Extras KartModel KartParts MaskModel Masks RigKit Rivals Showpieces TopperModel".split()

PRELUDE = r"""
local rawtype = type
local V, C, K = {}, {}, {}
local Vector3, CFrame, Color3 = {}, {}, {}
local function vec(x, y, z) return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V) end
Vector3.new = vec
Vector3.zero, Vector3.one, Vector3.xAxis, Vector3.yAxis, Vector3.zAxis = vec(), vec(1, 1, 1), vec(1), vec(0, 1), vec(0, 0, 1)
V.__add = function(a, b) return vec(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V.__sub = function(a, b) return vec(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V.__mul = function(a, b) if rawtype(a) == "number" then return vec(a * b.X, a * b.Y, a * b.Z) end return vec(a.X * b, a.Y * b, a.Z * b) end
V.__div = function(a, b) return vec(a.X / b, a.Y / b, a.Z / b) end
local VM = {}
function VM.Dot(a, b) return a.X * b.X + a.Y * b.Y + a.Z * b.Z end
function VM.Cross(a, b) return vec(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X) end
function VM.Lerp(a, b, t) return a + (b - a) * t end
V.__index = function(s, k)
	if k == "Magnitude" then return math.sqrt(s.X ^ 2 + s.Y ^ 2 + s.Z ^ 2) elseif k == "Unit" then return s / s.Magnitude end
	return VM[k]
end
-- a frame is its place and its three axes
local function frame(p, x, y, z) return setmetatable({ Position = p, x = x, y = y, z = z }, C) end
function CFrame.new(x, y, z)
	return frame(rawtype(x) == "table" and x or vec(x, y, z), Vector3.xAxis, Vector3.yAxis, Vector3.zAxis)
end
local function turn(f, v) return f.x * v.X + f.y * v.Y + f.z * v.Z end
C.__mul = function(a, b)
	if getmetatable(b) == V then return a.Position + turn(a, b) end
	return frame(a.Position + turn(a, b.Position), turn(a, b.x), turn(a, b.y), turn(a, b.z))
end
C.__index = { Inverse = function(f)
	local x, y, z = vec(f.x.X, f.y.X, f.z.X), vec(f.x.Y, f.y.Y, f.z.Y), vec(f.x.Z, f.y.Z, f.z.Z)
	local g = frame(vec(), x, y, z)
	g.Position = turn(g, f.Position) * -1
	return g
end }
function CFrame.Angles(a, b, c)
	local sa, ca, sb, cb, sc, cc = math.sin(a), math.cos(a), math.sin(b), math.cos(b), math.sin(c), math.cos(c)
	local o = vec()
	return frame(o, vec(1), vec(0, ca, sa), vec(0, -sa, ca)) * frame(o, vec(cb, 0, -sb), vec(0, 1), vec(sb, 0, cb)) * frame(o, vec(cc, sc), vec(-sc, cc), vec(0, 0, 1))
end
function CFrame.lookAt(from, to)
	local z = (from - to).Unit
	local up = math.abs(z.Y) > 0.9999 and Vector3.xAxis or Vector3.yAxis
	local x = up:Cross(z).Unit
	return frame(from, x, z:Cross(x), z)
end
K.__index = { Lerp = function(a) return a end, ToHSV = function() return 0, 0, 0 end, ToHex = function(c) return c.name end }
local colors = 0
local function color() colors += 1; return setmetatable({ name = tostring(colors) }, K) end
Color3.new, Color3.fromRGB, Color3.fromHSV = color, color, color
local Random = { new = function() return { NextInteger = function(_, a) return a end, NextNumber = function(_, a) return a or 0.5 end } end }
local Enum = setmetatable({}, { __index = function(t, k)
	local e = setmetatable({}, { __index = function(_, n) return k .. "." .. n end })
	rawset(t, k, e)
	return e
end })
local Object = {}
Object.__index = function(s, k) return Object[k] or rawget(s, "props")[k] end
Object.__newindex = function(s, k, v) if k == "Parent" and v then table.insert(v.kids, s) end; s.props[k] = v end
function Object:SetAttribute(k, v) self.attrs[k] = v end
function Object:GetAttribute(k) return self.attrs[k] end
local Instance = { new = function(class) return setmetatable({ props = {}, attrs = {}, kids = {}, class = class }, Object) end }
local Font = { new = function() return {} end }
local UDim2 = { fromScale = function() end }
local function part(o) return o.class == "Part" or o.class == "WedgePart" end
local game = { GetService = function() return { AddTag = function() end } end }
local modules, cache = {}, {}
local function load_(name) cache[name] = cache[name] or modules[name]({ Parent = { WaitForChild = function(_, n) return n end } }, load_); return cache[name] end
"""

TESTS = r"""
local KartModel, KartParts, Extras, TopperModel, RigKit, Rivals = load_("KartModel"), load_("KartParts"), load_("Extras"), load_("TopperModel"), load_("RigKit"), load_("Rivals")
local bad, checks = 0, 0
local function check(what, ok) checks += 1; if not ok then bad += 1; if bad < 60 then print("FAIL " .. what) end end end
local WIDE, TALL = 1.35, 3.2

-- every way a mover can be turned (RigMotion)
local function poses(kind)
	local out = {}
	local A = CFrame.Angles
	if kind == "spinX" or kind == "spinY" or kind == "spinZ" then
		for i = 0, 23 do
			local a = i * math.pi / 12
			table.insert(out, A(kind == "spinX" and a or 0, kind == "spinY" and a or 0, kind == "spinZ" and a or 0))
		end
	elseif kind == "flap" then
		for _, a in { -0.6, -0.3, 0, 0.3, 0.6, 0.9, 1.2, 1.4 } do for _, b in { -0.25, 0, 0.25 } do table.insert(out, A(a, b, 0)) end end
	elseif kind == "wheel" then
		for _, b in { -0.42, 0, 0.42 } do for _, c in { -0.28, 0, 0.28 } do for i = 0, 5 do table.insert(out, A(0, b, c) * A(i * math.pi / 6, 0, 0)) end end end
	elseif kind == "sway" then
		for i = -4, 4 do for _, b in { -0.05, 0.05 } do table.insert(out, A(0, i * 0.95 / 4, 0) * A(0, 0, b)) end end
	elseif kind == "bob" then
		for _, a in { 0, 0.12 } do for _, b in { -0.1, 0, 0.1 } do table.insert(out, CFrame.new(0, a, 0) * A(0, 0, b)) end end
	elseif kind == "peek" then
		for _, a in { -0.12, 0, 0.6 } do table.insert(out, CFrame.new(0, 0, a)) end
	else
		table.insert(out, CFrame.new())
	end
	return out
end
-- calls `see` with each piece and every place it can be in
-- (`near`: leaves out what can never come close to that point)
local function pieces(model, see, near)
	local function far(p, hub)
		if not near then return false end
		local swing = hub and (p.CFrame.Position - hub.Position).Magnitude or 0
		return ((hub or p.CFrame).Position - near).Magnitude > swing + p.Size.Magnitude / 2 + 4
	end
	for _, o in model.kids do
		if o.props.Name == "Mover" then
			local hub = o.props.PrimaryPart.CFrame
			local back = hub:Inverse()
			local close = {}
			for _, p in o.kids do if part(p) and p.Transparency ~= 1 and not far(p, hub) then table.insert(close, p) end end
			for _, pose in #close > 0 and poses(o.attrs.Kind) or {} do
				local to = hub * pose * back
				for _, p in close do see(p, to * p.CFrame, o) end
			end
		elseif part(o) and o.Transparency ~= 1 and not far(o) then
			see(o, o.CFrame, nil)
		end
	end
end
-- how far a piece reaches along an axis, from its middle
local function reach(p, f, axis)
	local s = p.Size / 2
	local x, y, z = math.abs(f.x:Dot(axis)) * s.X, math.abs(f.y:Dot(axis)) * s.Y, math.abs(f.z:Dot(axis)) * s.Z
	local round = p.Shape == Enum.PartType.Ball
	for _, k in p.kids do round = round or k.class == "SpecialMesh" end
	if round then return math.sqrt(x * x + y * y + z * z) end
	if p.Shape == Enum.PartType.Cylinder then return x + math.sqrt(y * y + z * z) end
	return x + y + z
end
local box = { Size = vec(WIDE * 2, TALL, WIDE * 2), kids = {} }
local function apart(p, f, middle) -- some direction keeps the two apart
	local b = CFrame.new(middle)
	local axes = { b.x, b.y, b.z, f.x, f.y, f.z, (middle - f.Position) }
	for _, i in { b.x, b.y, b.z } do for _, j in { f.x, f.y, f.z } do table.insert(axes, i:Cross(j)) end end
	for _, a in axes do
		if a.Magnitude > 0.001 then
			a = a.Unit
			if math.abs((f.Position - middle):Dot(a)) > reach(p, f, a) + reach(box, b, a) then return true end
		end
	end
	return false
end
local function rig(change, topper, who, lite)
	local loadout = table.clone(KartParts.DEFAULT_LOADOUT)
	for k, v in change do loadout[k] = v end
	local model, root = Instance.new("Model"), Instance.new("Part")
	root.CFrame, root.Size = CFrame.new(), vec(6, 2, 9)
	root.Parent = model
	KartModel.Build(model, root, { loadout = loadout, paint = color(), topper = topper, driver = who ~= nil, who = who, detail = not lite }, false)
	return model
end

-- each topper on its own
local count = 0
for _, e in Extras.TOPPERS do
	check(e.id .. " can be built", TopperModel.exists(e.id))
	for _, lite in { false, true } do
		local model, root = Instance.new("Model"), Instance.new("Part")
		root.CFrame = CFrame.new()
		TopperModel.build(RigKit.new(model, root, false, color(), lite, 0), e.id, vec(-2.2, -1.7, 0))
		local n = 0
		local function own(o) for _, k in o.kids do
			if part(k) then
				n += 1
				check(e.id .. " is only for show", k.CanCollide == false and k.CanQuery == false and k.CanTouch == false)
			end
			own(k)
		end end
		own(model)
		check(("%s has %d pieces"):format(e.id, n), n <= (lite and 11 or 12))
		if not lite then print(("  %-14s %2d pieces"):format(e.id, n)) end
		local seen = 0
		pieces(model, function(p, f)
			seen += 1
			if seen <= 1 and n > 2 then return end -- the bracket itself
			if p.props.CFrame.Position.Y < 0 and seen <= 2 then return end
			for _, a in { "xAxis", "yAxis", "zAxis" } do
				local axis = Vector3[a]
				local far, r = f.Position:Dot(axis), reach(p, f, axis)
				local lo, hi = a == "yAxis" and -0.12 or -WIDE, a == "yAxis" and TALL or WIDE
				check(("%s leaves its box along %s: %.2f to %.2f"):format(e.id, a, far - r, far + r), far - r >= lo - 0.001 and far + r <= hi + 0.001)
			end
		end)
		count += 1
	end
end

-- where the tray is, on each frame, and who else gets there
local welded = Instance.new("Model")
do
	local root = Instance.new("Part") root.CFrame = CFrame.new() root.Parent = welded
	KartModel.Build(welded, root, { loadout = {}, paint = color(), topper = "crane" }, true)
	local function own(o) for _, k in o.kids do
		if part(k) and k ~= root then check("massless when welded", k.Massless == true and k.Anchored == false) end
		own(k)
	end end
	own(welded)
end
local TRAY = 1.7
Extras.OF_RIVAL.dunstan = nil -- here only as the broadest driver
for _, f in KartParts.bySlot.frame do
	local middle
	local with = rig({ frame = f.id }, "crane")
	pieces(with, function(p, c) if p.Size.X == 0.2 and p.Size.Y == TRAY and p.Size.Z == TRAY then middle = c.Position + vec(0, 0.1 + TALL / 2, 0) end end)
	check(f.id .. " has a tray", middle ~= nil)
	if not middle then continue end
	local function clear(model, what)
		local hit = {}
		pieces(model, function(p, c, mover)
			if not hit[p] and not apart(p, c, middle) then
				hit[p] = true
				local at = p.CFrame.Position
				check(("%s with %s: a piece at %.1f %.1f %.1f (%s) is in the way"):format(f.id, what, at.X, at.Y, at.Z, mover and mover.attrs.Kind or "still"), false)
			end
		end, middle)
		check(f.id .. what, true)
	end
	for _, slot in KartParts.SLOTS do
		for _, p in slot == "frame" and { f } or KartParts.bySlot[slot] do
			clear(rig({ frame = f.id, [slot] = p.id }), p.id)
		end
	end
	for _, who in { "dunstan", "bram", "calla" } do clear(rig({ frame = f.id }, nil, who), who .. " driving") end -- the broadest three
	-- a person in the seat, arms and all
	local seat = KartModel.seat({ frame = f.id })
	local person = { Size = vec(4.4, 6.5, 3), kids = {} }
	check(f.id .. ": the rider has room", apart(person, CFrame.new(seat + vec(0, 2.6, 0)), middle))
	-- the chase camera (CameraRig), standing and at speed
	for _, eye in { vec(0, 10.5, 22), vec(0, 8.5, 18), vec(4, 8.5, 18), vec(-4, 8.5, 18) } do
		local function hidden(to)
			for i = 0, 200 do
				local p = eye:Lerp(to, i / 200) - middle
				if math.abs(p.X) < WIDE and math.abs(p.Y) < TALL / 2 and math.abs(p.Z) < WIDE then return true end
			end
			return false
		end
		for _, x in { -1.6, 0, 1.6 } do for _, y in { 1, 3, 5.5 } do
			check(f.id .. " hides the driver", not hidden(seat + vec(x, y, 0)))
		end end
		for _, z in { -25, -40, -80, -200 } do for _, x in { -6, 0, 4 } do
			if eye.X == 0 then check(("%s hides the road %d ahead, %d across"):format(f.id, -z, x), not hidden(vec(x, -3.5, z))) end
		end end
	end
end
Extras.OF_RIVAL.dunstan = "crane"
for id, e in Extras.OF_RIVAL do check("rival " .. id, Rivals.byId[id] ~= nil and TopperModel.exists(e)) end
print(bad == 0 and ("ok: %d checks"):format(checks) or ("%d of %d checks failed"):format(bad, checks))
"""


def main() -> int:
    exe = ROOT / "bin/luau.exe"
    if not exe.exists():
        print("bin/luau.exe is missing: nothing was tested")
        return 2
    src = PRELUDE
    for name in SHARED:
        body = (ROOT / f"src/shared/{name}.lua").read_text(encoding="utf-8")
        body = re.sub(r"^export type", "type", body, flags=re.M).replace("--!strict", "")
        src += f'\nmodules["{name}"] = function(script, require)\n{body}\nend\n'
    src += TESTS
    with tempfile.TemporaryDirectory() as tmp:
        file = Path(tmp) / "run.luau"
        file.write_text(src, encoding="utf-8")
        run = subprocess.run([str(exe), "-O2", str(file)], capture_output=True, text=True, encoding="utf-8")
    print((run.stdout + run.stderr).strip())
    return 0 if run.returncode == 0 and "\nok: " in "\n" + run.stdout else 1


if __name__ == "__main__":
    sys.exit(main())
