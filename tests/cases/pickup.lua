local H = require("harness")
local test, ok, eq, near, far, V, A = H.test, H.ok, H.eq, H.near, H.far, H.V, H.A

local function setup(t, ...)
	local w = t:world()
	local list = { H.players(w, "alice", "bob", ...) }
	H.startVR(list[1], H.stance(false, 0)) H.settle(w)
	return w, unpack(list)
end
local function atHand(w, c, name) return w:prop((H.handPos(c, name))) end
local function held(w, ed) -- does the physics controller still move it?
	local n = ed.shadow or 0
	w:step(3)
	return (ed.shadow or 0) > n
end

test("pickup and drop: server physics, viewers, hooks, restore", function(t)
	local w, a, b = setup(t)
	local prop = atHand(w, a, "right") prop.collisionGroup = 3
	local ev = {}
	for _, r in ipairs { w.sv, a, b } do for _, n in ipairs { "VRMod_Pickup", "VRMod_Drop" } do
		r.env.hook.Add(n, "zz_t", function(p, e) ev[#ev + 1] = r.name .. n:sub(6) eq(p, r:ent(a.ed)) eq(e, r:ent(prop)) end)
	end end
	H.press(a, "boolean_right_pickup", true) w:step(5)
	ok(held(w, prop), "server does not hold the prop") eq(prop.pickedUp, nil) eq(a.ed.pickedUp, 1, "map logic pickup")
	local offset = H.G.WorldToLocal(prop.pos, prop.ang, w.sv.env.vrmod.GetRightHandPose(w.sv:ent(a.ed)))
	H.pose(a, H.stance(false, 40, { rz = 58 })) H.settle(w)
	near((H.G.WorldToLocal(prop.pos, prop.ang, w.sv.env.vrmod.GetRightHandPose(w.sv:ent(a.ed)))), offset, 0.1, "prop moves with the hand")
	for _, r in ipairs { a, b } do near(H.W.D[r:ent(prop)].drawnPos, prop.pos, 0.3, r.name .. " draws it in the hand") end
	H.press(a, "boolean_right_pickup", false) w:step(5)
	eq(held(w, prop), false, "still held after drop") eq(prop.collisionGroup, 3, "collision group")
	for _, r in ipairs { a, b } do eq(r:ent(prop).RenderOverride, nil, r.name .. " RenderOverride") end
	table.sort(ev)
	eq(table.concat(ev, " "), "alice_Drop alice_Pickup bob_Drop bob_Pickup server_Drop server_Pickup")
	eq(#w.sv.env.ents.FindByClass("vrmod_pickup"), 0, "motion controllers left")
	H.press(a, "boolean_right_pickup", true) w:step(5) eq(held(w, prop), true, "picked up again")
	H.press(a, "boolean_right_pickup", false) w:step(70) prop.pos = V(0, 0, 500)
	H.press(a, "boolean_right_pickup", true) w:step(5) eq(held(w, prop), false, "out of reach")
end)

test("pickup: rejected without VR, too heavy, not moveable, or refused by a hook", function(t)
	local w, a = setup(t)
	local p1 = atHand(w, a, "right") p1.phys.mass = 50
	H.press(a, "boolean_right_pickup", true) eq(held(w, p1), false, "heavy") H.press(a, "boolean_right_pickup", false)
	w:step(70) p1.phys.mass = 5 p1.phys.moveable = false
	H.press(a, "boolean_right_pickup", true) eq(held(w, p1), false, "frozen") H.press(a, "boolean_right_pickup", false)
	w:step(70) p1.phys.moveable = true
	w.sv.env.hook.Add("VRMod_Pickup", "aa_t", function() return false end)
	H.press(a, "boolean_right_pickup", true) eq(held(w, p1), false, "refused") H.press(a, "boolean_right_pickup", false)
	w.sv.env.hook.Remove("VRMod_Pickup", "aa_t") w:step(70)
	H.press(a, "boolean_right_pickup", true) eq(held(w, p1), true, "allowed")
end)

test("pickup: one prop in each hand", function(t)
	local w, a = setup(t)
	local l, r = atHand(w, a, "left"), atHand(w, a, "right")
	H.press(a, "boolean_left_pickup", true) H.press(a, "boolean_right_pickup", true) w:step(3)
	ok(held(w, l)) ok(held(w, r))
	H.press(a, "boolean_left_pickup", false) w:step(3)
	eq(held(w, l), false) ok(held(w, r), "right hand lost its prop") near(r.pos, (w.sv.env.vrmod.GetRightHandPos(w.sv:ent(a.ed))), 1)
	-- again, now dropping the hand that picked up last
	w:step(70) l.pos = H.handPos(a, "left") H.press(a, "boolean_left_pickup", true) w:step(3) ok(held(w, l), "left hand, second time")
	H.press(a, "boolean_left_pickup", false) w:step(3) eq(held(w, l), false, "left prop after its drop") ok(held(w, r), "the left hand's drop released the right prop")
	H.press(a, "boolean_right_pickup", false) w:step(3) eq(held(w, r), false)
end)

test("pickup: moving a prop from hand to hand and to another player", function(t)
	local w, a, b = setup(t)
	b.ed.pos = V(24, 0, 0) H.startVR(b, H.stance(false, 180)) H.settle(w)
	local pa, pb = H.stance(), H.stance(false, 180)
	H.pose(a, pa) H.pose(b, pb) H.settle(w, 150)
	local prop = atHand(w, a, "right")
	H.press(a, "boolean_right_pickup", true) w:step(5) ok(held(w, prop))
	-- bring bob's left hand to the prop
	pb.pose_lefthand.pos = pb.pose_lefthand.pos + (prop.pos - H.handPos(b, "left")) / H.SCALE H.settle(w)
	H.press(b, "boolean_left_pickup", true) w:step(5) ok(held(w, prop))
	pb.pose_lefthand.pos = pb.pose_lefthand.pos + H.u(0, 0, 10) H.settle(w)
	near(prop.pos, (w.sv.env.vrmod.GetLeftHandPos(w.sv:ent(b.ed))), 1.5, "prop follows the new owner")
	near(H.W.D[a:ent(prop)].drawnPos, prop.pos, 0.4, "drawn in the new owner's hand")
	H.press(a, "boolean_right_pickup", false) w:step(3) ok(held(w, prop), "the old owner's release must not drop it")
	H.press(b, "boolean_left_pickup", false) w:step(3) eq(held(w, prop), false)
end)

for _, how in ipairs { "exit", "disconnect", "death" } do
	test("pickup: held prop is dropped on " .. how, function(t)
		local w, a, b = setup(t)
		local prop = atHand(w, a, "right") prop.collisionGroup = 3
		H.press(a, "boolean_right_pickup", true) w:step(5) ok(held(w, prop))
		if how == "exit" then H.stopVR(a) elseif how == "death" then w:kill(a.ed) else w:disconnect(a.ed) end
		w:step(5)
		eq(held(w, prop), false) eq(prop.collisionGroup, 3) eq(b:ent(prop).RenderOverride, nil)
		eq(#w.sv.env.ents.FindByClass("vrmod_pickup"), 0)
	end)
end

local new = { baseline = "new: reach and the hint" }

-- relative to the point in the palm; props are 16 units wide
local function palm(a) return (a.env.LocalToWorld(V(3, 1.5, 0), A(), H.handPos(a, "right"), a.env.vrmod.GetRightHandAng())) end

test("pickup: objects near the palm, the nearest first, within the reach of the player", new, function(t)
	local w, a = setup(t)
	local pos = palm(a)
	local far, close = w:prop(pos + V(0, 0, -15)), w:prop(pos + V(0, 0, -11))
	local function try() H.press(a, "boolean_right_pickup", true) w:step(5) local f, c = held(w, far), held(w, close) H.press(a, "boolean_right_pickup", false) w:step(5) far.pos, close.pos = pos + V(0, 0, -15), pos + V(0, 0, -11) w:step(70) return f, c end
	local f, c = try() eq(c, true, "close") eq(f, false, "only one, the nearest")
	a.env.RunConsoleCommand("vrmod_pickup_reach", "0") w:step(3) f, c = try() eq(c, false, "exact") eq(f, false)
	a.env.RunConsoleCommand("vrmod_pickup_reach", "500") w:step(3) far.pos, close.pos = pos + V(0, 0, -40), pos + V(0, 0, -41) H.press(a, "boolean_right_pickup", true) w:step(5) eq(held(w, far), false, "the server limits it") H.press(a, "boolean_right_pickup", false)
	a.env.RunConsoleCommand("vrmod_pickup_reach", "6") w:step(70) far.pos, close.pos = pos + V(0, 0, -200), pos + V(0, 0, -11)
	w.sv.env.util.TraceLine = function() return { Hit = true, StartSolid = false, Fraction = 0.5 } end H.press(a, "boolean_right_pickup", true) w:step(5) eq(held(w, close), false, "not through walls")
end)

test("pickup: a hand that gets to something is told once", new, function(t)
	local w, a = setup(t)
	local hints = {}
	a.env.hook.Add("VRMod_GrabFeedback", "t", function(left, kind, ent) if kind == "reach" then hints[#hints + 1] = { left, ent } end end)
	w:step(40) eq(#hints, 0)
	local pos = palm(a) local prop = w:prop(pos + V(0, 0, -11))
	w:step(40) eq(#hints, 1) eq(hints[1][1], false, "right hand") eq(hints[1][2], a:ent(prop)) w:step(80) eq(#hints, 1, "not again")
	H.press(a, "boolean_right_pickup", true) w:step(40) H.press(a, "boolean_right_pickup", false) prop.pos = pos + V(0, 0, -11) w:step(40) eq(#hints, 1, "not after letting go")
	prop.pos = pos + V(0, 0, -100) w:step(100) prop.pos = pos + V(0, 0, -11) w:step(40) eq(#hints, 2, "back again")
	a.env.RunConsoleCommand("vrmod_pickup_hint", "0") prop.pos = pos + V(0, 0, -100) w:step(100) prop.pos = pos + V(0, 0, -11) w:step(40) eq(#hints, 2, "turned off")
end)

test("pickup: a relaxed grip holds on until the fingers open", new, function(t)
	local w, a = setup(t)
	local prop = atHand(w, a, "right") local curls = a.vr.input.skeleton_righthand.fingerCurls
	local function close(c) for i = 3, 5 do curls[i] = c end end
	close(1) H.press(a, "boolean_right_pickup", true) w:step(5) ok(held(w, prop))
	H.press(a, "boolean_right_pickup", false) w:step(5) ok(held(w, prop), "only relaxed")
	H.press(a, "boolean_right_pickup", true) w:step(5) H.press(a, "boolean_right_pickup", false) w:step(5) ok(held(w, prop), "squeezed again")
	close(0.3) w:step(5) eq(held(w, prop), false, "opened") eq(a.env.vrmod.state.session.heldEntityRight, nil)
	w:step(70) prop.pos = H.handPos(a, "right") close(1) H.press(a, "boolean_right_pickup", true) w:step(5) ok(held(w, prop))
	a.env.RunConsoleCommand("vrmod_pickup_hold", "0") w:step(2) H.press(a, "boolean_right_pickup", false) w:step(5) eq(held(w, prop), false, "turned off")
	a.env.RunConsoleCommand("vrmod_pickup_hold", "1") w:step(70) prop.pos = V(0, 0, 900) H.press(a, "boolean_right_pickup", true) w:step(5) H.press(a, "boolean_right_pickup", false) prop.pos = H.handPos(a, "right") w:step(5) eq(held(w, prop), false, "nothing was held")
end)
