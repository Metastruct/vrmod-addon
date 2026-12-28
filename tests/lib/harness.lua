-- Test registration, assertions and scenario helpers.
local W = require("world")
local G = require("gmath")
local skeleton = require("skeleton")
local V, A = G.Vector, G.Angle
local D = W.D

local H = { tests = {}, W = W, G = G, V = V, A = A, SCALE = 38.7 }

-- opt.baseline = "why it fails on the original code"
-- opt.optional = true: an existing bug outside the entity-state change; never fails the new tree
function H.test(name, opt, fn)
	if type(opt) == "function" then opt, fn = {}, opt end
	H.tests[#H.tests + 1] = { name = name, opt = opt, fn = fn }
end

local function say(v)
	if G.isvector(v) then return ("(%.3f %.3f %.3f)"):format(v.x, v.y, v.z) end
	if G.isangle(v) then return ("<%.3f %.3f %.3f>"):format(v.pitch, v.yaw, v.roll) end
	return tostring(v)
end
H.say = say
function H.ok(v, msg) if not v then error("assertion failed: " .. (msg or "expected a true value"), 2) end return v end
function H.eq(a, b, msg) if a ~= b then error((msg or "values differ") .. ": got " .. say(a) .. ", expected " .. say(b), 2) end end
function H.near(a, b, tol, msg)
	if a == nil or b == nil then error((msg or "value") .. " is nil", 2) end
	local d
	if G.isvector(a) then d = a:Distance(b) elseif G.isangle(a) then d, tol = G.angleBetween(a, b), math.max(tol, 1e-4) else d = math.abs(a - b) end
	if not (d <= tol) then error(("%s: got %s, expected %s within %g (off by %.4f)"):format(msg or "values differ", say(a), say(b), tol, d), 2) end
end
function H.far(a, b, tol, msg)
	local d = G.isvector(a) and a:Distance(b) or G.isangle(a) and G.angleBetween(a, b) or math.abs(a - b)
	if d < tol then error(("%s: %s and %s are only %.4f apart"):format(msg or "values too close", say(a), say(b), d), 2) end
end

local Ctx = {}
Ctx.__index = Ctx
function H.context(path, patches) return setmetatable({ path = path, patches = patches, worlds = {} }, Ctx) end
function Ctx:world(opt)
	opt = opt or {}
	opt.verbose, opt.trace, opt.reverseHooks, opt.patches = H.verbose, H.trace, H.reverseHooks, self.patches
	local w = W.new(self.path, opt)
	self.worlds[#self.worlds + 1] = w
	return w
end
function Ctx:noErrors(what)
	for _, w in ipairs(self.worlds) do
		local e = w.errors[1]
		if e then error(("%d Lua error(s)%s; first in %s, %s: %s"):format(#w.errors, what and " " .. what or "", e.realm, e.where, e.err), 0) end
		if w.netWarnings[1] then error("net: " .. w.netWarnings[1], 0) end
	end
end

------------------------------------------------------------------ tracking input
-- World-unit poses relative to the VR origin. u() converts to the metres the module returns.
local function u(x, y, z) return V(x, y, z) / H.SCALE end
H.u = u

-- standing still, facing `yaw`, consistent with the mock skeleton
function H.stance(six, yaw, o)
	o = o or {}
	yaw = yaw or 0
	local function at(x, y, z, a)
		local p, q = G.LocalToWorld(V(x, y, z), a or A(), V(), A(0, yaw, 0))
		return { pos = p / H.SCALE, ang = q, vel = V(), angvel = A() }
	end
	local t = {
		hmd = at(0, 0, 66, o.hmdAng),
		pose_lefthand = at(12, 9, o.lz or 45, A(10, 5, 20)),
		pose_righthand = at(12, -9, o.rz or 45, A(15, -5, -25)),
	}
	if six then
		t.pose_waist = at(4, 0, 40, A(10, 35, 5))
		t.pose_leftfoot = at(2, 4, 5, A(-15, 10, 80))
		t.pose_rightfoot = at(2, -4, 5, A(-10, 20, 95))
	end
	return t
end
-- smooth repeatable motion
function H.motion(six, yaw, phase)
	return function(t)
		t = t * 2 + phase
		local s, c = math.sin(t), math.cos(t * 0.7)
		local p = H.stance(six, yaw + 20 * s, { hmdAng = A(12 * c, 0, 6 * s) })
		p.hmd.pos = p.hmd.pos + u(1.5 * s, c, -4 - 4 * c)
		p.pose_lefthand.pos = p.pose_lefthand.pos + u(3 * c, 2 * s, 9 * s)
		p.pose_righthand.pos = p.pose_righthand.pos + u(2 * s, 3 * c, 10 * c)
		p.pose_lefthand.ang = p.pose_lefthand.ang + A(10 * c, 0, 25 * s)
		if six then
			p.pose_waist.pos = p.pose_waist.pos + u(s, 1.5 * c, -3 + 2 * s)
			p.pose_waist.ang = p.pose_waist.ang + A(4 * c, 0, 3 * s)
			p.pose_leftfoot.pos = p.pose_leftfoot.pos + u(3 * s, 0, 3 + 3 * c)
		end
		return p
	end
end
-- poses: a table (held) or a function of time
function H.pose(c, poses)
	c.onFrame = function()
		if c.vr then c.vr.poses = type(poses) == "function" and poses(c.world.time) or poses end
	end
	c.onFrame()
end

function H.settle(w, n) w:step(n or 45) end -- longer than the interpolation delay
function H.join(w, name, opt) -- connected, loaded and asked for the VR player list
	local c, ed = w:connect(name, opt)
	return c, ed
end
function H.players(w, ...)
	local out = {}
	for i, n in ipairs { ... } do out[i] = w:connect(n, { pos = V(100 * (i - 1), 0, 0) }) end
	w:step(150)
	return unpack(out)
end
function H.startVR(c, poses, convars)
	c:cvar("vrmod_heightmenu", 0)
	for k, v in pairs(convars or {}) do c:cvar(k, v) end
	H.pose(c, poses or H.stance())
	c.env.RunConsoleCommand("vrmod_start")
	c.world:step(30)
	H.ok(c.vr and c.vr.running, c.name .. " did not start VR: " .. tostring(c.lastPrint))
end
function H.stopVR(c) c.env.RunConsoleCommand("vrmod_exit") c.world:step(5) end
-- like the module: these are in both action sets, the table has the state of the driving one, only the changes are right
local inBothSets = { boolean_spawnmenu = true, boolean_mute = true, boolean_left_pickup = true, boolean_right_pickup = true }
function H.press(c, action, down)
	if not c.vr then return end
	c.vr.changed = { [action] = down ~= false }
	c.vr.input[action] = down ~= false and not inBothSets[action]
	c.world:step(1)
	c.vr.changed = {}
end
-- where the module poses put a device in this client's world, from public API only
function H.devicePos(c, name)
	local o, oa = c.env.vrmod.GetOrigin()
	local p = c.vr.poses[name]
	return G.LocalToWorld(p.pos * H.SCALE, p.ang, o, oa)
end
-- the hand as the addon sees it: the device pose plus the vrmod_controlleroffset_* convars
function H.handPos(c, side) return (c.env.vrmod[side == "left" and "GetLeftHandPos" or "GetRightHandPos"]()) end
local boneShort = { pelvis = "Pelvis", head = "Head1", lhand = "L_Hand", rhand = "R_Hand", lfoot = "L_Foot", rfoot = "R_Foot", lcalf = "L_Calf", lforearm = "L_Forearm", lfinger = "L_Finger1", rfinger = "R_Finger1" }
-- bone as it was when the viewer's realm last drew this player
function H.bone(c, ed, name)
	local d = D[c:ent(ed)]
	H.ok(d.drawn, "player was never drawn in " .. c.name)
	local i = skeleton.models[d.model or ed.model].index["ValveBiped.Bip01_" .. (boneShort[name] or name)]
	local m = d.drawn[i]
	return m:GetTranslation(), m:GetAngles()
end
function H.plainBones(w, ed) -- the reference pose at the player's position
	local out = {}
	local base = G.matrix(ed.pos, A(0, ed.ang.yaw, 0))
	for i, b in ipairs(skeleton.models[ed.model].bones) do out[b.name] = G.mul(base, b.abs) out[i - 1] = out[b.name] end
	return out
end
function H.callbackCount(c, ed)
	local n = 0
	for _ in pairs(c:ent(ed):GetCallbacks("BuildBonePositions")) do n = n + 1 end
	return n
end

-- full-body calibration through the quick menu item and the reload button (VRMod_OpenQuickMenu fills the menu)
function H.calibrate(c)
	local add, item = c.env.vrmod.AddInGameMenuItem
	c.env.vrmod.AddInGameMenuItem = function(name, a, b, fn, ...)
		if name == "Calibrate Full-body Tracking" then item = fn end
		return add(name, a, b, fn, ...)
	end
	-- the event only: with a real button press the pointer could also activate an item
	c:run("VRMod_OpenQuickMenu")
	c.env.vrmod.AddInGameMenuItem = add
	H.ok(item, "no calibration menu item was offered")
	c.world:call(c, "calibration menu item", item)
	c.world:step(2)
	H.press(c, "boolean_reload", true)
	c.world:step(5)
end

-- capture this client's messages so they can be replayed for bots
function H.capture(w, c, poses, extra)
	local got = {}
	local prev = w.onMessage
	w.onMessage = function(msg, r) if r == c then got[msg.name] = msg end if prev then prev(msg, r) end end
	H.pose(c, poses)
	w:step(extra or 6)
	w.onMessage = prev
	return got
end

local function hookNames(r)
	local t = {}
	for ev, h in pairs(r.env.hook.GetTable()) do for id in pairs(h) do t["hook " .. ev .. "/" .. tostring(id)] = true end end
	for id in pairs(r.timers) do if type(id) == "string" then t["timer " .. id] = true end end
	for i, e in pairs(r.ents) do
		local d = D[e]
		for name, cbs in pairs(d.callbacks or {}) do for _ in pairs(cbs) do t["callback " .. name .. " on entity " .. i] = true end end
		if d.ed.player and d.tab.RenderOverride then t["RenderOverride on player " .. i] = true end
		if d.ed.player then for b in pairs(d.manipAng or {}) do t["bone angle on player " .. i] = true end end
		if d.ed.player then for b in pairs(d.manipScale or {}) do t["bone scale on player " .. i] = true end end
	end
	for _, m in pairs(r.csEnts) do t["clientside model " .. m] = true end
	return t
end
H.snapshot = hookNames
function H.noLeak(before, r)
	local new = {}
	for k in pairs(hookNames(r)) do if not before[k] then new[#new + 1] = k end end
	table.sort(new)
	if new[1] then error(r.name .. " still has after exit: " .. table.concat(new, "; "), 2) end
end
return H
