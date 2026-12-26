local H = require("harness")
local test, ok, eq, near, far, V, A = H.test, H.ok, H.eq, H.near, H.far, H.V, H.A

local function checkPoses(w, viewer, c, ptol, atol)
	local v, l, s = viewer.env.vrmod, c.env.vrmod, w.sv.env.vrmod
	local pv, ps = viewer:ent(c.ed), w.sv:ent(c.ed)
	for _, n in ipairs { "HMD", "LeftHand", "RightHand" } do
		local pos, ang = l["Get" .. n .. "Pose"]()
		near(l["Get" .. n .. "Pos"](), pos, 0) near(l["Get" .. n .. "Ang"](), ang, 0)
		for _, x in ipairs { { v, pv, "viewer " }, { s, ps, "server " } } do
			local p, a = x[1]["Get" .. n .. "Pose"](x[2])
			near(p, pos, ptol, x[3] .. n .. " pos") near(a, ang, atol, x[3] .. n .. " ang")
			near(x[1]["Get" .. n .. "Pos"](x[2]), p, 0) near(x[1]["Get" .. n .. "Ang"](x[2]), a, 0)
		end
	end
end

for _, six in ipairs { false, true } do
	test("network round trip, " .. (six and "6-point" or "3-point"), function(t)
		local w = t:world()
		local a, b = H.players(w, "alice", "bob")
		a.ed.pos = V(300, -200, 16)
		H.startVR(a, H.stance(six, 30)) H.settle(w)
		near(a.env.vrmod.GetHMDPos(), (H.devicePos(a, "hmd")), 1e-6)
		near(a.env.vrmod.GetHMDAng(), select(2, H.devicePos(a, "hmd")), 1e-6)
		checkPoses(w, b, a, 0.1, 0.1)
	end)
end

-- everything rises at a constant 20 units/s; only z is used, so locomotion cannot affect it
for _, six in ipairs { false, true } do
	test("interpolation: smooth, in order and delayed by about vrmod_net_delay, " .. (six and "6-point" or "3-point"), function(t)
		local w = t:world()
		local a, b = H.players(w, "alice", "bob")
		local t0 = w.time
		H.startVR(a, function(now)
			local p = H.stance(six)
			for _, d in pairs(p) do d.pos.z = d.pos.z + (now - t0) * 20 / H.SCALE end
			return p
		end)
		w:step(40)
		local function heights(c)
			local f = c.env.g_VR.net[a.ed.steamid].lerpedFrame
			local z = { hmd = c.env.vrmod.GetHMDPos(c:ent(a.ed)).z, left = c.env.vrmod.GetLeftHandPos(c:ent(a.ed)).z, right = c.env.vrmod.GetRightHandPos(c:ent(a.ed)).z }
			if six then z.waist, z.leftfoot, z.rightfoot = f.waistPos.z, f.leftfootPos.z, f.rightfootPos.z else eq(f.waistPos, nil) end
			return z
		end
		local last
		for i = 1, 100 do
			w:step(1, 0.015)
			local mine, theirs = heights(a), heights(b)
			for k, z in pairs(theirs) do
				local lag = (mine[k] - z) / 20
				ok(lag > 0.02 and lag < 0.21, k .. " lag of " .. lag .. " s")
				if last then ok(z >= last[k] - 0.05, k .. " went backwards") ok(z - last[k] < 1.5, k .. " jumped by " .. (z - last[k])) end
			end
			last = theirs
		end
	end)
end

test("interpolation resumes after packet loss", function(t)
	local w = t:world()
	local a, b = H.players(w, "alice", "bob")
	H.startVR(a) H.settle(w)
	local deliver = b.deliver
	b.deliver = function(m) if m.name ~= "vrutil_net_tick" then deliver(m) end end
	H.pose(a, H.stance(false, 50)) w:step(60)
	b.deliver = deliver
	H.settle(w)
	near(b.env.vrmod.GetHMDAng(b:ent(a.ed)), a.env.vrmod.GetHMDAng(), 0.1)
end)

test("three VR players do not mix", function(t)
	local w = t:world()
	local a, b, c, d = H.players(w, "alice", "bob", "carol", "dave")
	H.startVR(a, H.stance(false, 10)) H.startVR(b, H.stance(false, 80, { lz = 55 })) H.startVR(c, H.stance(true, 150)) H.settle(w)
	for _, viewer in ipairs { a, b, c, d } do for _, x in ipairs { a, b, c } do if viewer ~= x then checkPoses(w, viewer, x, 0.1, 0.1) end end end
	H.stopVR(b)
	eq(d.env.vrmod.IsPlayerInVR(d:ent(b.ed)), false) eq(d.env.vrmod.IsPlayerInVR(d:ent(a.ed)), true) eq(d.env.vrmod.IsPlayerInVR(d:ent(c.ed)), true)
	H.pose(a, H.stance(false, 40)) H.settle(w) checkPoses(w, d, a, 0.1, 0.1)
end)

test("getters without VR return zero values", function(t)
	local w = t:world()
	local a, b = H.players(w, "alice", "bob")
	for _, r in ipairs { w.sv, a } do
		for _, n in ipairs { "HMD", "LeftHand", "RightHand" } do
			local p = r:ent(b.ed)
			near(r.env.vrmod["Get" .. n .. "Pos"](p), V(), 0) near(r.env.vrmod["Get" .. n .. "Ang"](p), A(), 0)
			local x, y = r.env.vrmod["Get" .. n .. "Pose"](p) near(x, V(), 0) near(y, A(), 0)
		end
	end
	for _, n in ipairs { "HMDVelocity", "LeftHandVelocity", "RightHandVelocity" } do near(a.env.vrmod["Get" .. n](), V(), 0) end
end)

test("velocity getters, input and hand overrides", function(t)
	local w = t:world()
	local a = H.players(w, "alice")
	local p = H.stance()
	p.hmd.vel, p.pose_lefthand.vel, p.pose_righthand.vel = V(1, 0, 0), V(0, 1, 0), V(0, 0, 1)
	H.startVR(a, p)
	local v = a.env.vrmod
	near(v.GetHMDVelocity(), V(1, 0, 0) * H.SCALE, 1e-6) near(v.GetLeftHandVelocity(), V(0, 1, 0) * H.SCALE, 1e-6) near(v.GetRightHandVelocity(), V(0, 0, 1) * H.SCALE, 1e-6)
	H.press(a, "boolean_test") eq(v.GetInput("boolean_test"), true)
	a.env.hook.Add("VRMod_PreRender", "t", function() v.SetLeftHandPose(v.GetHMDPos() + V(15, 8, -20), A(1, 2, 3)) end)
	w:step(2)
	near(v.GetLeftHandPos(), v.GetHMDPos() + V(15, 8, -20), 1e-6)
	near(H.bone(a, a.ed, "lhand"), v.GetLeftHandPos(), 0.3, "own left hand follows the override")
end)
