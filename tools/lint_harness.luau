-- Just enough of Roblox's Vector3 and CFrame to run TrackShape.lua as it is. tracklint.py
-- puts this in front of the real modules and reads the JSON it prints.
local V, C = {}, {}
local Vector3, CFrame = {}, {}
local function v3(x, y, z) return setmetatable({ X = x, Y = y, Z = z }, V) end
Vector3.new = function(x, y, z) return v3(x or 0, y or 0, z or 0) end
V.__add = function(a, b) return v3(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V.__sub = function(a, b) return v3(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V.__unm = function(a) return v3(-a.X, -a.Y, -a.Z) end
V.__mul = function(a, b)
	if type(a) == "number" then return v3(a * b.X, a * b.Y, a * b.Z) end
	if type(b) == "number" then return v3(a.X * b, a.Y * b, a.Z * b) end
	return v3(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
V.__div = function(a, b) return v3(a.X / b, a.Y / b, a.Z / b) end
V.__index = function(a, k)
	if k == "Magnitude" then return math.sqrt(a.X * a.X + a.Y * a.Y + a.Z * a.Z) end
	if k == "Unit" then return a / math.max(a.Magnitude, 1e-12) end
	return V[k]
end
function V.Dot(a, b) return a.X * b.X + a.Y * b.Y + a.Z * b.Z end
function V.Cross(a, b) return v3(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X) end
function V.Lerp(a, b, t) return a + (b - a) * t end
Vector3.zero, Vector3.one = v3(0, 0, 0), v3(1, 1, 1)
Vector3.xAxis, Vector3.yAxis, Vector3.zAxis = v3(1, 0, 0), v3(0, 1, 0), v3(0, 0, 1)
local function cf(p, r, u, b) return setmetatable({ Position = p, RightVector = r, UpVector = u, back = b }, C) end
local X, Y, Z = Vector3.xAxis, Vector3.yAxis, Vector3.zAxis
CFrame.new = function(a, b, c)
	if a == nil then return cf(Vector3.zero, X, Y, Z) end
	if type(a) == "number" then return cf(v3(a, b, c), X, Y, Z) end
	return cf(a, X, Y, Z)
end
local function rot(self, v) return self.RightVector * v.X + self.UpVector * v.Y + self.back * v.Z end
C.__mul = function(a, b)
	if getmetatable(b) == V then return a.Position + rot(a, b) end
	return cf(a.Position + rot(a, b.Position), rot(a, b.RightVector), rot(a, b.UpVector), rot(a, b.back))
end
C.__add = function(a, v) return cf(a.Position + v, a.RightVector, a.UpVector, a.back) end
C.__sub = function(a, v) return cf(a.Position - v, a.RightVector, a.UpVector, a.back) end
C.__index = function(a, k)
	if k == "LookVector" then return -a.back end
	return C[k]
end
function C.PointToObjectSpace(a, p)
	local d = p - a.Position
	return v3(d:Dot(a.RightVector), d:Dot(a.UpVector), d:Dot(a.back))
end
CFrame.Angles = function(rx, ry, rz)
	local function ax(c, s) return cf(Vector3.zero, X, v3(0, c, s), v3(0, -s, c)) end
	local function ay(c, s) return cf(Vector3.zero, v3(c, 0, -s), Y, v3(s, 0, c)) end
	local function az(c, s) return cf(Vector3.zero, v3(c, s, 0), v3(-s, c, 0), Z) end
	return ax(math.cos(rx), math.sin(rx)) * ay(math.cos(ry), math.sin(ry)) * az(math.cos(rz), math.sin(rz))
end
CFrame.lookAt = function(from, to, up)
	local b = (from - to).Unit
	local r = (up or Y):Cross(b).Unit
	return cf(from, r, b:Cross(r), b)
end
CFrame.identity = CFrame.new()

local modules, cache = {}, {}
local function node(path)
	return setmetatable({}, { __index = function(_, k)
		if k == "Parent" then return node((path:gsub("/?[^/]*$", ""))) end
		if k == "WaitForChild" then return function(_, name) return node(path == "" and name or path .. "/" .. name) end end
		if k == "path" then return path end
		return nil
	end })
end
local function load_(n)
	local path = n.path
	if cache[path] == nil then
		assert(modules[path], "no module " .. path)
		cache[path] = modules[path](node(path), load_)
	end
	return cache[path]
end
