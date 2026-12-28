-- Vector / Angle / VMatrix with Source engine conventions (doubles, not floats).
local M = {}
local sqrt, sin, cos, atan2, abs = math.sqrt, math.sin, math.cos, math.atan2, math.abs
local rad, deg = math.pi / 180, 180 / math.pi
local type, rawget, rawset, setmetatable, getmetatable = type, rawget, rawset, setmetatable, getmetatable

local V, A, X = {}, {}, {}
M.VectorMeta, M.AngleMeta, M.MatrixMeta = V, A, X
V.MetaName, A.MetaName, X.MetaName = "Vector", "Angle", "VMatrix"

local function vec(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
local function ang(p, y, r) return setmetatable({ pitch = p, yaw = y, roll = r }, A) end
local function isv(v) return getmetatable(v) == V end
local function isa(v) return getmetatable(v) == A end
M.isvector, M.isangle = isv, isa
M.ismatrix = function(v) return getmetatable(v) == X end

function M.Vector(x, y, z)
	if isv(x) then return vec(x.x, x.y, x.z) end
	return vec(x or 0, y or 0, z or 0)
end
function M.Angle(p, y, r)
	if isa(p) then return ang(p.pitch, p.yaw, p.roll) end
	return ang(p or 0, y or 0, r or 0)
end
local function needv(v, n) if not isv(v) then error("bad argument #" .. n .. " (Vector expected, got " .. type(v) .. ")", 3) end end
local function needa(v, n) if not isa(v) then error("bad argument #" .. n .. " (Angle expected, got " .. type(v) .. ")", 3) end end

local vAlias = { [1] = "x", [2] = "y", [3] = "z" }
local aAlias = { [1] = "pitch", [2] = "yaw", [3] = "roll", p = "pitch", y = "yaw", r = "roll", x = "pitch", z = "roll" }
V.__index = function(t, k) local f = vAlias[k] if f then return rawget(t, f) end return V[k] end
V.__newindex = function(t, k, v) rawset(t, vAlias[k] or error("bad Vector key " .. tostring(k), 2), v) end
A.__index = function(t, k) local f = aAlias[k] if f then return rawget(t, f) end return A[k] end
A.__newindex = function(t, k, v) rawset(t, aAlias[k] or error("bad Angle key " .. tostring(k), 2), v) end

V.__add = function(a, b) needv(a, 1) needv(b, 2) return vec(a.x + b.x, a.y + b.y, a.z + b.z) end
V.__sub = function(a, b) needv(a, 1) needv(b, 2) return vec(a.x - b.x, a.y - b.y, a.z - b.z) end
V.__mul = function(a, b)
	if type(a) == "number" then return vec(a * b.x, a * b.y, a * b.z) end
	if type(b) == "number" then return vec(a.x * b, a.y * b, a.z * b) end
	needv(b, 2) return vec(a.x * b.x, a.y * b.y, a.z * b.z)
end
V.__div = function(a, b) return vec(a.x / b, a.y / b, a.z / b) end
V.__unm = function(a) return vec(-a.x, -a.y, -a.z) end
V.__eq = function(a, b) return a.x == b.x and a.y == b.y and a.z == b.z end
V.__tostring = function(a) return ("%f %f %f"):format(a.x, a.y, a.z) end
function V:Dot(b) return self.x * b.x + self.y * b.y + self.z * b.z end
V.DotProduct = V.Dot
function V:Cross(b) return vec(self.y * b.z - self.z * b.y, self.z * b.x - self.x * b.z, self.x * b.y - self.y * b.x) end
function V:LengthSqr() return self:Dot(self) end
function V:Length() return sqrt(self:Dot(self)) end
function V:Length2DSqr() return self.x * self.x + self.y * self.y end
function V:Length2D() return sqrt(self:Length2DSqr()) end
function V:Distance(b) needv(b, 1) return (self - b):Length() end
function V:DistToSqr(b) needv(b, 1) return (self - b):LengthSqr() end
function V:GetNormalized() local l = self:Length() if l == 0 then return vec(0, 0, 0) end return self / l end
V.GetNormal = V.GetNormalized
function V:Normalize() self:Set(self:GetNormalized()) end
function V:Set(b) self.x, self.y, self.z = b.x, b.y, b.z end
function V:SetUnpacked(x, y, z) self.x, self.y, self.z = x, y, z end
function V:Unpack() return self.x, self.y, self.z end
function V:Zero() self.x, self.y, self.z = 0, 0, 0 end
function V:IsZero() return self.x == 0 and self.y == 0 and self.z == 0 end
function V:Add(b) self.x, self.y, self.z = self.x + b.x, self.y + b.y, self.z + b.z end
function V:Sub(b) self.x, self.y, self.z = self.x - b.x, self.y - b.y, self.z - b.z end
function V:Mul(n) self.x, self.y, self.z = self.x * n, self.y * n, self.z * n end
function V:Div(n) self:Mul(1 / n) end
function V:IsEqualTol(b, t) return abs(self.x - b.x) <= t and abs(self.y - b.y) <= t and abs(self.z - b.z) <= t end
function V:WithinAABox(mn, mx)
	return self.x >= mn.x and self.x <= mx.x and self.y >= mn.y and self.y <= mx.y and self.z >= mn.z and self.z <= mx.z
end
function V:Angle() -- VectorAngles: pitch and yaw in 0..360
	if self.x == 0 and self.y == 0 then return ang(self.z > 0 and 270 or 90, 0, 0) end
	local yaw = atan2(self.y, self.x) * deg
	local pitch = atan2(-self.z, self:Length2D()) * deg
	return ang(pitch < 0 and pitch + 360 or pitch, yaw < 0 and yaw + 360 or yaw, 0)
end

A.__add = function(a, b) needa(a, 1) needa(b, 2) return ang(a.pitch + b.pitch, a.yaw + b.yaw, a.roll + b.roll) end
A.__sub = function(a, b) needa(a, 1) needa(b, 2) return ang(a.pitch - b.pitch, a.yaw - b.yaw, a.roll - b.roll) end
A.__mul = function(a, n) if type(a) == "number" then a, n = n, a end return ang(a.pitch * n, a.yaw * n, a.roll * n) end
A.__div = function(a, n) return a * (1 / n) end
A.__unm = function(a) return ang(-a.pitch, -a.yaw, -a.roll) end
A.__eq = function(a, b) return a.pitch == b.pitch and a.yaw == b.yaw and a.roll == b.roll end
A.__tostring = function(a) return ("%.3f %.3f %.3f"):format(a.pitch, a.yaw, a.roll) end

-- 3x4 matrix as a flat array, row major; columns are forward, left, up, origin
local function fromPosAng(p, a)
	local sp, cp = sin(a.pitch * rad), cos(a.pitch * rad)
	local sy, cy = sin(a.yaw * rad), cos(a.yaw * rad)
	local sr, cr = sin(a.roll * rad), cos(a.roll * rad)
	return cp * cy, sr * sp * cy - cr * sy, cr * sp * cy + sr * sy, p and p.x or 0,
		cp * sy, sr * sp * sy + cr * cy, cr * sp * sy - sr * cy, p and p.y or 0,
		-sp, sr * cp, cr * cp, p and p.z or 0
end
M.gimbalLimit = 0.001 -- like Source: closer to straight up or down than this, the roll is dropped
local function anglesOf(m11, m12, m21, m22, m31, m32, m33)
	local xy = sqrt(m11 * m11 + m21 * m21)
	if xy > M.gimbalLimit then
		return ang(atan2(-m31, xy) * deg, atan2(m21, m11) * deg, atan2(m32, m33) * deg)
	end
	return ang(atan2(-m31, xy) * deg, atan2(-m12, m22) * deg, 0)
end

function A:Forward() local a, _, _, _, b, _, _, _, c = fromPosAng(nil, self) return vec(a, b, c) end
function V:AngleEx(up) -- forward is self, up as near as possible to the given one
	local f = self:GetNormalized() local l = up:Cross(f):GetNormalized() local u = f:Cross(l)
	return anglesOf(f.x, l.x, f.y, l.y, f.z, l.z, u.z)
end
function A:Right() local _, a, _, _, _, b, _, _, _, c = fromPosAng(nil, self) return vec(-a, -b, -c) end
function A:Up() local _, _, a, _, _, _, b, _, _, _, c = fromPosAng(nil, self) return vec(a, b, c) end
function A:Set(b) self.pitch, self.yaw, self.roll = b.pitch, b.yaw, b.roll end
function A:SetUnpacked(p, y, r) self.pitch, self.yaw, self.roll = p, y, r end
function A:Unpack() return self.pitch, self.yaw, self.roll end
function A:Zero() self:SetUnpacked(0, 0, 0) end
function A:IsZero() return self.pitch == 0 and self.yaw == 0 and self.roll == 0 end
local function norm(a) return (a + 180) % 360 - 180 end
M.NormalizeAngle = norm
function A:Normalize() self:SetUnpacked(norm(self.pitch), norm(self.yaw), norm(self.roll)) end

function X:Unpacked() return self end
local function mat(...) return setmetatable({ ... }, X) end
local function identity() return mat(1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0) end
local function mul(a, b)
	return setmetatable({
		a[1] * b[1] + a[2] * b[5] + a[3] * b[9], a[1] * b[2] + a[2] * b[6] + a[3] * b[10], a[1] * b[3] + a[2] * b[7] + a[3] * b[11], a[1] * b[4] + a[2] * b[8] + a[3] * b[12] + a[4],
		a[5] * b[1] + a[6] * b[5] + a[7] * b[9], a[5] * b[2] + a[6] * b[6] + a[7] * b[10], a[5] * b[3] + a[6] * b[7] + a[7] * b[11], a[5] * b[4] + a[6] * b[8] + a[7] * b[12] + a[8],
		a[9] * b[1] + a[10] * b[5] + a[11] * b[9], a[9] * b[2] + a[10] * b[6] + a[11] * b[10], a[9] * b[3] + a[10] * b[7] + a[11] * b[11], a[9] * b[4] + a[10] * b[8] + a[11] * b[12] + a[12],
	}, X)
end
M.mul = mul
function M.matrix(p, a) return mat(fromPosAng(p, a)) end
function M.Matrix(o)
	if getmetatable(o) == X then local r = {} for i = 1, 12 do r[i] = o[i] end return setmetatable(r, X) end
	return identity()
end
X.__index = X
X.__mul = function(a, b)
	if isv(b) then
		return vec(a[1] * b.x + a[2] * b.y + a[3] * b.z + a[4], a[5] * b.x + a[6] * b.y + a[7] * b.z + a[8],
			a[9] * b.x + a[10] * b.y + a[11] * b.z + a[12])
	end
	return mul(a, b)
end
X.__eq = function(a, b) for i = 1, 12 do if a[i] ~= b[i] then return false end end return true end
local function assign(s, r) for i = 1, 12 do s[i] = r[i] end end
function X:Set(o) assign(self, o) end
function X:Identity() assign(self, identity()) end
function X:Translate(v) needv(v, 1) assign(self, mul(self, mat(1, 0, 0, v.x, 0, 1, 0, v.y, 0, 0, 1, v.z))) end
function X:Rotate(a) needa(a, 1) assign(self, mul(self, M.matrix(nil, a))) end
function X:Scale(v) assign(self, mul(self, mat(v.x, 0, 0, 0, 0, v.y, 0, 0, 0, 0, v.z, 0))) end
function X:SetUnpacked(...) assert(select("#", ...) == 16, "16 numbers expected") for i = 1, 16 do self[i] = select(i, ...) end end
function X:GetTranslation() return vec(self[4], self[8], self[12]) end
function X:SetTranslation(v) self[4], self[8], self[12] = v.x, v.y, v.z end
function X:GetAngles() return anglesOf(self[1], self[2], self[5], self[6], self[9], self[10], self[11]) end
function X:SetAngles(a) local t = self:GetTranslation() assign(self, M.matrix(t, a)) end
function X:GetForward() return vec(self[1], self[5], self[9]) end
function X:GetRight() return vec(-self[2], -self[6], -self[10]) end
function X:GetUp() return vec(self[3], self[7], self[11]) end
function X:SetForward(v) self[1], self[5], self[9] = v.x, v.y, v.z end
function X:SetRight(v) self[2], self[6], self[10] = -v.x, -v.y, -v.z end
function X:SetUp(v) self[3], self[7], self[11] = v.x, v.y, v.z end
function X:GetScale() return vec(self:GetForward():Length(), self:GetRight():Length(), self:GetUp():Length()) end
function X:SetScale(v)
	for c, k in ipairs { "x", "y", "z" } do
		local l = math.sqrt(self[c]^2 + self[c + 4]^2 + self[c + 8]^2)
		for r = 0, 8, 4 do self[c + r] = l > 0 and self[c + r] / l * v[k] or 0 end
	end
end
function X:GetInverseTR()
	local a = self
	local t = self:GetTranslation()
	return mat(a[1], a[5], a[9], -t:Dot(self:GetForward()), a[2], a[6], a[10], t:Dot(self:GetRight()),
		a[3], a[7], a[11], -t:Dot(self:GetUp()))
end

function A:RotateAroundAxis(axis, degrees) -- axis is normalised here (see mock limits)
	needv(axis, 1)
	local n = axis:GetNormalized()
	local s, c = sin(degrees * rad), cos(degrees * rad)
	local x, y, z, t = n.x, n.y, n.z, 1 - c
	local r = mat(t * x * x + c, t * x * y - s * z, t * x * z + s * y, 0, t * x * y + s * z, t * y * y + c, t * y * z - s * x, 0,
		t * x * z - s * y, t * y * z + s * x, t * z * z + c, 0)
	self:Set(mul(r, M.matrix(nil, self)):GetAngles())
end

function M.LocalToWorld(lp, la, op, oa)
	needv(lp, 1) needa(la, 2) needv(op, 3) needa(oa, 4)
	local m = mul(mat(fromPosAng(op, oa)), mat(fromPosAng(lp, la)))
	return m:GetTranslation(), m:GetAngles()
end
function M.WorldToLocal(p, a, op, oa)
	needv(p, 1) needa(a, 2) needv(op, 3) needa(oa, 4)
	local m = mul(M.matrix(op, oa):GetInverseTR(), mat(fromPosAng(p, a)))
	return m:GetTranslation(), m:GetAngles()
end

function M.Lerp(t, a, b) if t > 1 then return b end if t < 0 then return a end return a + (b - a) * t end
function M.LerpVector(t, a, b) needv(a, 2) needv(b, 3) return a + (b - a) * t end
local function quat(a)
	local sp, cp = sin(a.pitch * rad / 2), cos(a.pitch * rad / 2)
	local sy, cy = sin(a.yaw * rad / 2), cos(a.yaw * rad / 2)
	local sr, cr = sin(a.roll * rad / 2), cos(a.roll * rad / 2)
	return sr * cp * cy - cr * sp * sy, cr * sp * cy + sr * cp * sy, cr * cp * sy - sr * sp * cy, cr * cp * cy + sr * sp * sy
end
function M.LerpAngle(t, a, b) -- quaternion slerp, like Source's Lerp<QAngle>
	needa(a, 2) needa(b, 3)
	if a == b then return ang(a.pitch, a.yaw, a.roll) end
	local x1, y1, z1, w1 = quat(a)
	local x2, y2, z2, w2 = quat(b)
	local d = x1 * x2 + y1 * y2 + z1 * z2 + w1 * w2
	if d < 0 then x2, y2, z2, w2, d = -x2, -y2, -z2, -w2, -d end
	local s1, s2 = 1 - t, t
	if d < 1 - 1e-9 then
		local o = math.acos(d)
		s1, s2 = sin((1 - t) * o) / sin(o), sin(t * o) / sin(o)
	end
	local x, y, z, w = s1 * x1 + s2 * x2, s1 * y1 + s2 * y2, s1 * z1 + s2 * z2, s1 * w1 + s2 * w2
	return anglesOf(1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * y + z * w), 1 - 2 * (x * x + z * z),
		2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y))
end

-- angle in degrees between two orientations
function M.angleBetween(a, b)
	local x1, y1, z1, w1 = quat(a)
	local x2, y2, z2, w2 = quat(b)
	return 2 * math.acos(math.min(1, abs(x1 * x2 + y1 * y2 + z1 * z2 + w1 * w2))) * deg
end
return M
