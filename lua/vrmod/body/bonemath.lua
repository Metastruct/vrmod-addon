if SERVER then return end

--[[

	Bone chain math on plain numbers.

	LocalToWorld, Vector, Angle etc. create a new object for every result, and luajit can't compile the calls. That
	adds up with 50 bones per player, so the parts that run for every bone use numbers in tables instead. This was
	measured to be 4 to 9 times faster and creates no garbage. Local functions like these get inlined by luajit, no
	need to write them out by hand. For anything that runs a few times per frame the normal functions are fine.

	A bone info table (see character.lua and full_body.lua) needs relativePos, relativeAng and targetMatrix.

	Prepare(info)			call once, reads relativePos and relativeAng
	Place(info, parent)		calculates the world transform from the one of the parent and the offset angles
	SetOffset(info, p, y, r)	offset angles as numbers, added to relativeAng (fingers, spine)
	SetPos(info, pos)		overrides the position with a Vector
	SetAng(info, ang)		overrides the rotation with an Angle
	Write(info)				copies the world transform to targetMatrix

	info.world = { 3x3 rotation row by row, x, y, z }

--]]

local bonemath = {}
vrmod.state.bonemath = bonemath

local sin, cos, rad = math.sin, math.cos, math.pi/180

local function AngleToMatrix(p, y, r)
	p, y, r = p*rad, y*rad, r*rad
	local sp, cp, sy, cy, sr, cr = sin(p), cos(p), sin(y), cos(y), sin(r), cos(r)
	return	cp*cy,	sr*sp*cy-cr*sy,	cr*sp*cy+sr*sy,
			cp*sy,	sr*sp*sy+cr*cy,	cr*sp*sy-sr*cy,
			-sp,	sr*cp,			cr*cp
end

function bonemath.Prepare(info)
	local pos, ang = info.relativePos, info.relativeAng
	info.world = {1,0,0, 0,1,0, 0,0,1, 0,0,0}
	info.relX, info.relY, info.relZ = pos.x, pos.y, pos.z
	info.relPitch, info.relYaw, info.relRoll = ang.pitch, ang.yaw, ang.roll
	info.offPitch, info.offYaw, info.offRoll = 0, 0, 0
end

function bonemath.SetOffset(info, pitch, yaw, roll)
	info.offPitch, info.offYaw, info.offRoll = pitch, yaw, roll
end

function bonemath.SetPos(info, pos)
	local world = info.world
	world[10], world[11], world[12] = pos.x, pos.y, pos.z
end

function bonemath.SetAng(info, ang)
	local world = info.world
	world[1], world[2], world[3], world[4], world[5], world[6], world[7], world[8], world[9] = AngleToMatrix(ang.pitch, ang.yaw, ang.roll)
end

function bonemath.Place(info, parent)
	local w, p = info.world, parent.world
	local p1, p2, p3, p4, p5, p6, p7, p8, p9 = p[1], p[2], p[3], p[4], p[5], p[6], p[7], p[8], p[9]
	local x, y, z = info.relX, info.relY, info.relZ
	w[10], w[11], w[12] = p1*x + p2*y + p3*z + p[10], p4*x + p5*y + p6*z + p[11], p7*x + p8*y + p9*z + p[12]
	local r1, r2, r3, r4, r5, r6, r7, r8, r9 = AngleToMatrix(info.relPitch + info.offPitch, info.relYaw + info.offYaw, info.relRoll + info.offRoll)
	w[1], w[2], w[3] = p1*r1 + p2*r4 + p3*r7, p1*r2 + p2*r5 + p3*r8, p1*r3 + p2*r6 + p3*r9
	w[4], w[5], w[6] = p4*r1 + p5*r4 + p6*r7, p4*r2 + p5*r5 + p6*r8, p4*r3 + p5*r6 + p6*r9
	w[7], w[8], w[9] = p7*r1 + p8*r4 + p9*r7, p7*r2 + p8*r5 + p9*r8, p7*r3 + p8*r6 + p9*r9
end

function bonemath.Write(info)
	local w = info.world
	info.targetMatrix:SetUnpacked(w[1], w[2], w[3], w[10], w[4], w[5], w[6], w[11], w[7], w[8], w[9], w[12], 0, 0, 0, 1)
end

--offset angles of a finger bone between the open and the closed pose, only calculated when something changed
function bonemath.SetFinger(info, fraction, open, closed)
	--compared by value, other addons may change the angles in place
	local op, oy, oroll = open:Unpack()
	local cp, cy, croll = closed:Unpack()
	if info.fingerFraction == fraction and info.openPitch == op and info.openYaw == oy and info.openRoll == oroll
		and info.closedPitch == cp and info.closedYaw == cy and info.closedRoll == croll then return end
	info.fingerFraction = fraction
	info.openPitch, info.openYaw, info.openRoll = op, oy, oroll
	info.closedPitch, info.closedYaw, info.closedRoll = cp, cy, croll
	local ang = LerpAngle(fraction, open, closed)
	info.offPitch, info.offYaw, info.offRoll = ang.pitch, ang.yaw, ang.roll
end
