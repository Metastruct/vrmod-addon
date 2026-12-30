local H = require("harness")
local test, ok, eq, near, far, V, A = H.test, H.ok, H.eq, H.near, H.far, H.V, H.A
local MODELS = { "models/player/group01/male_01.mdl", "models/player/kleiner.mdl" }

for _, model in ipairs(MODELS) do
	test("standard IK: hands, head and arm lengths, " .. model:match("[^/]*$"), function(t)
		local w = t:world()
		local a = w:connect("alice", { model = model }) local b = w:connect("bob", { pos = V(100, 0, 0) }) w:step(150)
		H.startVR(a, H.stance(false, 25)) H.settle(w, 120)
		a.env.vrmod.state.session.showHead = true w:step(2) -- not hidden from its owner
		for _, r in ipairs { a, b } do
			local v, p = r.env.vrmod, r:ent(a.ed)
			local lp, la = v.GetLeftHandPose(p)
			local rp, ra = v.GetRightHandPose(p)
			local blp, bla = H.bone(r, a.ed, "lhand") local brp, bra = H.bone(r, a.ed, "rhand")
			near(blp, lp, 0.3, r.name .. " left hand") near(brp, rp, 0.3, r.name .. " right hand")
			near(bla, la, 0.2, "left hand angle") near(bra, ra + A(0, 0, 180), 0.2, "right hand angle")
			local _, headAng = H.bone(r, a.ed, "head")
			near(headAng, select(2, H.G.LocalToWorld(V(), A(-80, 0, 90), V(), v.GetHMDAng(p))), 0.2, r.name .. " head angle")
			near((H.bone(r, a.ed, "lforearm") - blp):Length(), 11.5, 0.05, "forearm length")
			near((H.bone(r, a.ed, "lforearm") - H.bone(r, a.ed, "L_UpperArm")):Length(), 11.7, 0.05, "upper arm length")
		end
		near(H.bone(a, a.ed, "lhand"), H.bone(b, a.ed, "lhand"), 0.3, "owner and viewer agree")
	end)
end

test("standard IK: crouching lowers the body and bends the legs", function(t)
	local w = t:world()
	local a, b = H.players(w, "alice", "bob")
	H.startVR(a) H.settle(w)
	local up, _ = H.bone(b, a.ed, "pelvis")
	local p = H.stance() p.hmd.pos.z = 40 / H.SCALE H.pose(a, p) H.settle(w)
	local down = H.bone(b, a.ed, "pelvis")
	ok(up.z - down.z > 8, "pelvis dropped by " .. (up.z - down.z))
	local thigh, calf = select(2, H.bone(b, a.ed, "L_Thigh")), select(2, H.bone(b, a.ed, "L_Calf"))
	far(thigh, calf, 40, "knee stays straight")
end)

test("fingers follow the curl values", function(t)
	local w = t:world()
	local a, b = H.players(w, "alice", "bob")
	H.startVR(a) H.settle(w)
	local function rel(r)
		local hp, ha = H.bone(r, a.ed, "lhand") local fp, fa = H.bone(r, a.ed, "lfinger")
		return select(2, H.G.WorldToLocal(fp, fa, hp, ha))
	end
	a.vr.input.skeleton_lefthand.fingerCurls = { 0, 0, 0, 0, 0 } H.settle(w) local open = rel(b) near(open, rel(a), 0.5)
	a.vr.input.skeleton_lefthand.fingerCurls = { 1, 1, 1, 1, 1 } H.settle(w) local closed = rel(b) near(closed, rel(a), 0.5)
	far(open, closed, 40, "finger did not move")
end)

test("nonsense finger values for a moment don't turn the fingers off", function(t)
	local w = t:world()
	local a = H.players(w, "alice")
	local function bend(c)
		for i = 1, 5 do a.vr.input.skeleton_lefthand.fingerCurls[i] = c end w:step(20)
		local hp, ha = H.bone(a, a.ed, "lhand") local fp, fa = H.bone(a, a.ed, "lfinger")
		return select(2, H.G.WorldToLocal(fp, fa, hp, ha))
	end
	local curls = a.vr.input.skeleton_lefthand.fingerCurls
	curls[1] = 5 curls[3] = 0.75 H.startVR(a) H.settle(w)
	far(bend(0), bend(1), 40, "off after a moment of nonsense")
end)

test("fingers stay straight without finger tracking, and come back with it", function(t)
	local w = t:world()
	local a = H.players(w, "alice")
	local curls = a.vr.input.skeleton_lefthand.fingerCurls
	local function finger()
		local hp, ha = H.bone(a, a.ed, "lhand") local fp, fa = H.bone(a, a.ed, "lfinger")
		return select(2, H.G.WorldToLocal(fp, fa, hp, ha))
	end
	curls[3] = 0.75 H.startVR(a) H.settle(w)
	for i = 1, 60 do w:step(20) end
	curls[2] = 0 w:step(20) local open = finger() curls[2] = 1 w:step(20) near(open, finger(), 0.5)
	curls[3] = 0.5 w:step(40)
	curls[2] = 0 w:step(20) open = finger() curls[2] = 1 w:step(20) far(open, finger(), 40, "fingers didn't come back")
end)

test("vrmod_stop and vrmod_exit both leave VR", function(t)
	local w = t:world()
	local a = H.players(w, "alice")
	for _, command in ipairs { "vrmod_stop", "vrmod_exit" } do
		H.startVR(a) H.settle(w) ok(a.vr.running, "not in VR")
		a.env.RunConsoleCommand(command) w:step(5) ok(not a.vr.running, command .. " doesn't leave VR")
	end
end)

test("render position is restored and non-VR players are untouched", function(t)
	local w = t:world()
	local a, b, c = H.players(w, "alice", "bob", "carol")
	local seen = {}
	b.env.hook.Add("PostDrawTranslucentRenderables", "t", function() for _, p in ipairs(b.env.player.GetAll()) do seen[p] = p:GetPos() end end)
	H.startVR(a, H.stance(false, 70)) H.settle(w)
	near(seen[b:ent(a.ed)], a.ed.pos, 1e-6, "VR player") near(seen[b:ent(c.ed)], c.ed.pos, 1e-6)
	local plain = H.plainBones(w, c.ed)
	near(H.bone(b, c.ed, "lhand"), plain["ValveBiped.Bip01_L_Hand"]:GetTranslation(), 1e-6, "non-VR player's hand")
	eq(b.env.hook.Run("CalcMainActivity", b:ent(c.ed), V()), nil) eq(b.env.hook.Run("CalcMainActivity", b:ent(a.ed), V()), b.env.ACT_HL2MP_IDLE)
	eq(b.env.hook.Run("CalcMainActivity", b:ent(a.ed), V(200, 0, 0)), b.env.ACT_HL2MP_RUN)
	eq(b.env.hook.Run("DoAnimationEvent", b:ent(a.ed), b.env.PLAYERANIMEVENT_ATTACK_PRIMARY), b.env.ACT_INVALID)
	eq(b.env.hook.Run("DoAnimationEvent", b:ent(c.ed), b.env.PLAYERANIMEVENT_ATTACK_PRIMARY), nil)
end)

test("own head is hidden only in the VR eyes", function(t)
	local w = t:world()
	local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local head = a:ent(a.ed):LookupBone("ValveBiped.Bip01_Head1")
	near(a:ent(a.ed):GetManipulateBoneScale(head), V(), 0, "head scale in VR")
	H.stopVR(a)
	near(a:ent(a.ed):GetManipulateBoneScale(head), V(1, 1, 1), 0, "head scale after exit")
end)

for _, model in ipairs { "models/player/no_calf.mdl", "models/player/no_clavicle.mdl" } do
test("incompatible model: no Lua error, no VR body, " .. model:match("[^/]*$"), function(t)
	local w = t:world()
	local a = w:connect("alice", { model = model }) local b = w:connect("bob") w:step(150)
	H.startVR(a) H.settle(w)
	near(H.bone(b, a.ed, "lhand"), H.plainBones(w, a.ed)["ValveBiped.Bip01_L_Hand"]:GetTranslation(), 1e-6)
	eq(b.env.vrmod.IsPlayerInVR(b:ent(a.ed)), true) near(b.env.vrmod.GetHMDPos(b:ent(a.ed)), (H.devicePos(a, "hmd")), 0.1)
	H.stopVR(a)
end)
end

test("floating hands: the hand model follows the hands and is removed", function(t)
	local w = t:world()
	local a, b = H.players(w, "alice", "bob")
	H.startVR(a, H.stance(false, 20), { vrmod_floatinghands = 1 }) H.settle(w)
	local hands
	for e, m in pairs(a.csEnts) do if m == "models/player/vr_hands.mdl" then hands = e end end
	ok(hands, "no hand model") hands:SetupBones()
	for _, s in ipairs { "Left", "Right" } do
		local p = hands:GetBonePosition(hands:LookupBone("ValveBiped.Bip01_" .. s:sub(1, 1) .. "_Hand"))
		near(p, (a.env.vrmod["Get" .. s .. "HandPos"]()), 0.01, s)
	end
	eq(b.env.vrmod.IsPlayerInVR(b:ent(a.ed)), true) H.stopVR(a) eq(hands:IsValid(), false, "hand model left after exit")
end)

------------------------------------------------------------------ full body tracking
local function fbt(t, model)
	local w = t:world()
	local a = w:connect("alice", { model = model }) local b = w:connect("bob", { pos = V(100, 0, 0) }) w:step(150)
	H.startVR(a, H.stance(true, 20)) H.settle(w, 120)
	H.calibrate(a) H.settle(w)
	return w, a, b
end
-- a calibrated body stands exactly where the calibration model stood
local function expected(w, a)
	local hmd, ang = H.devicePos(a, "hmd")
	local fake = { pos = V(hmd.x, hmd.y, a.ed.pos.z), ang = A(0, ang.yaw, 0), model = a.ed.model }
	return H.plainBones(w, fake)
end

for _, model in ipairs(MODELS) do
	test("full body: calibrated stance matches the reference pose, " .. model:match("[^/]*$"), function(t)
		local w, a, b = fbt(t, model)
		a.env.vrmod.state.session.showHead = true w:step(2) -- not hidden from its owner
		local want = expected(w, a)
		for _, r in ipairs { a, b } do
			for _, n in ipairs { "pelvis", "lfoot", "rfoot" } do
				local full = "ValveBiped.Bip01_" .. ({ pelvis = "Pelvis", lfoot = "L_Foot", rfoot = "R_Foot" })[n]
				local p, q = H.bone(r, a.ed, n)
				near(p, want[full]:GetTranslation(), 0.8, r.name .. " " .. n) near(q, want[full]:GetAngles(), 1, r.name .. " " .. n .. " angle")
			end
			near(H.bone(r, a.ed, "head"), want["ValveBiped.Bip01_Head1"]:GetTranslation(), 2, r.name .. " head")
			near(H.bone(r, a.ed, "lhand"), (a.env.vrmod.GetLeftHandPos()), 1, r.name .. " left hand") near(H.bone(r, a.ed, "rhand"), (a.env.vrmod.GetRightHandPos()), 1, r.name .. " right hand")
		end
	end)
end

test("full body: pelvis and feet follow the trackers", function(t)
	local w, a, b = fbt(t)
	local p0, f0 = H.bone(b, a.ed, "pelvis"), H.bone(b, a.ed, "lfoot")
	local s = H.stance(true, 20)
	s.pose_waist.pos = s.pose_waist.pos + H.u(3, 2, -6) s.hmd.pos = s.hmd.pos + H.u(0, 0, -6) s.pose_leftfoot.pos = s.pose_leftfoot.pos + H.u(4, 0, 9)
	H.pose(a, s) H.settle(w)
	near(H.bone(b, a.ed, "pelvis") - p0, V(3, 2, -6), 0.3, "pelvis movement") near(H.bone(b, a.ed, "lfoot") - f0, V(4, 0, 9), 0.5, "left foot movement")
	near(H.bone(a, a.ed, "lfoot"), H.bone(b, a.ed, "lfoot"), 0.3, "owner and viewer agree")
	near((H.bone(b, a.ed, "lcalf") - H.bone(b, a.ed, "lfoot")):Length(), 16.5, 0.05, "calf length")
end)

test("full body: toggled off while walking and on again", function(t)
	local w, a, b = fbt(t)
	local s = H.stance(true, 20) s.pose_leftfoot.pos = s.pose_leftfoot.pos + H.u(6, 0, 12) H.pose(a, s) H.settle(w)
	local lifted = H.bone(b, a.ed, "lfoot")
	H.press(a, "boolean_walk", true) H.settle(w)
	local walking = H.bone(b, a.ed, "lfoot") ok(lifted.z - walking.z > 8, "foot still tracked while walking")
	near(H.bone(b, a.ed, "rhand"), (a.env.vrmod.GetRightHandPos()), 0.3, "standard IK while walking")
	for i = 1, 3 do H.press(a, "boolean_walk", false) H.settle(w) if i < 3 then H.press(a, "boolean_walk", true) H.settle(w) end end
	for _, r in ipairs { a, b } do near(H.bone(r, a.ed, "lfoot"), lifted, 0.3, r.name .. " foot tracked again") eq(H.callbackCount(r, a.ed), 1, r.name .. " bone callbacks") end
end)

test("full body: recalibration and exit clean up", function(t)
	local w, a, b = fbt(t)
	H.calibrate(a) H.settle(w)
	eq(H.callbackCount(b, a.ed), 1, "callbacks after recalibrating")
	H.stopVR(a) w:step(20)
	for _, r in ipairs { a, b } do
		eq(H.callbackCount(r, a.ed), 0, r.name .. " bone callbacks after exit")
		near(H.bone(b, a.ed, "lfoot"), H.plainBones(w, a.ed)["ValveBiped.Bip01_L_Foot"]:GetTranslation(), 1e-6)
	end
	H.press(a, "boolean_walk", true) w:step(5) eq(w.sent.vrmod_fbt_toggle, nil, "toggle sent after exit")
end)

test("full body: vehicle entry and exit switch systems", function(t)
	local w, a, b = fbt(t)
	local before = H.bone(b, a.ed, "lfoot")
	local veh = w:addEdict { class = "prop_vehicle_prisoner_pod", vehicle = true, model = "models/nova/airboat_seat.mdl", pos = V(), ang = A(0, 0, 0) }
	w:enterVehicle(a.ed, veh) H.settle(w)
	near(H.bone(b, a.ed, "rhand"), (a.env.vrmod.GetRightHandPos()), 0.3, "seated: standard IK")
	w:leaveVehicle(a.ed) H.settle(w)
	eq(H.callbackCount(b, a.ed), 1)
	-- the VR origin moved with the seat, so compare with the tracker instead of the old position
	near(H.bone(b, a.ed, "lfoot") - H.devicePos(a, "pose_leftfoot"), H.bone(a, a.ed, "lfoot") - H.devicePos(a, "pose_leftfoot"), 0.3)
end)

test("full body and standard VR players side by side", function(t)
	local w = t:world()
	local a, b, c = H.players(w, "alice", "bob", "carol")
	H.startVR(a, H.stance(true, 20)) H.startVR(b, H.stance(false, 60)) H.settle(w, 120)
	H.calibrate(a) H.settle(w)
	near(H.bone(c, a.ed, "lhand"), (a.env.vrmod.GetLeftHandPos()), 1) near(H.bone(c, b.ed, "lhand"), (b.env.vrmod.GetLeftHandPos()), 0.3)
	H.stopVR(b) H.settle(w)
	near(H.bone(c, a.ed, "lhand"), (a.env.vrmod.GetLeftHandPos()), 1, "tracked player after the other left")
	eq(H.callbackCount(c, a.ed), 1) eq(H.callbackCount(c, b.ed), 0)
end)

test("the VR body follows a model that is changed on the clients only, and one from the server", { baseline = "new: the model is watched" }, function(t)
	local w = t:world()
	local a, b = w:connect("alice", { model = "models/player/kleiner.mdl" }), w:connect("bob", { pos = V(100, 0, 0) }) w:step(150)
	local other = "models/player/group01/male_01.mdl" -- has other bone numbers
	local function hands(text) for _, r in ipairs { a, b } do near(H.bone(r, a.ed, "rhand"), (H.handPos(a, "right")), 0.5, text .. " " .. r.name) near(H.bone(r, a.ed, "lhand"), (H.handPos(a, "left")), 0.5, text .. " left " .. r.name) end end
	H.startVR(a) H.settle(w) hands("before")
	for _, r in ipairs { a, b } do r:ent(a.ed).vrmod_pm, r:ent(a.ed).vrmod_pm_before = "models/player/kleiner.mdl", "models/player/kleiner.mdl" end
	for _, r in ipairs { a, b } do r:ent(a.ed):SetModel(other) end H.settle(w) hands("worn on the clients")
	eq(a.env.vrmod.state.session.GetPlayerModel(a:ent(a.ed)), other)
	for _, r in ipairs { a, b } do r:ent(a.ed):SetModel("models/player/no_calf.mdl") end H.settle(w) -- not supported: no body and no error
	for _, r in ipairs { a, b } do r:ent(a.ed):SetModel("models/player/kleiner.mdl") end H.settle(w) hands("taken off")
	H.stopVR(a)
end)

test("full body: follows a model that is changed on the clients only, and keeps the calibration", { baseline = "new: the model is watched" }, function(t)
	local w, a, b = fbt(t, "models/player/kleiner.mdl")
	local function wear(model) for _, r in ipairs { a, b } do r:ent(a.ed):SetModel(model) end H.settle(w) end
	local function check(text)
		for _, r in ipairs { a, b } do
			eq(r.env.vrmod.state.Cache("fbt")[r:ent(a.ed)].active, true, text .. " " .. r.name)
			near(H.bone(r, a.ed, "lhand"), (a.env.vrmod.GetLeftHandPos()), 1, text .. " left hand " .. r.name) near(H.bone(r, a.ed, "rhand"), (a.env.vrmod.GetRightHandPos()), 1, text .. " right hand " .. r.name)
			near((H.bone(r, a.ed, "lcalf") - H.bone(r, a.ed, "lfoot")):Length(), 16.5, 0.05, text .. " calf length " .. r.name)
		end
	end
	for _, r in ipairs { a, b } do r:ent(a.ed).vrmod_pm, r:ent(a.ed).vrmod_pm_before = "models/player/kleiner.mdl", "models/player/kleiner.mdl" end
	check("before") wear("models/player/group01/male_01.mdl") check("worn")
	wear("models/player/no_calf.mdl") eq(a.env.vrmod.state.Cache("fbt")[a:ent(a.ed)].active, nil, "unsupported model")
	wear("models/player/kleiner.mdl") check("taken off")
	H.stopVR(a)
end)

for _, full in ipairs { false, true } do
test("the VR body follows a model of the clients that was already worn when the server sent its own, " .. (full and "full body" or "standard"), { baseline = "new: the model is watched" }, function(t)
	local w, a, b
	if full then w, a, b = fbt(t, "models/player/kleiner.mdl")
	else w = t:world() a, b = w:connect("alice", { model = "models/player/kleiner.mdl" }), w:connect("bob", { pos = V(100, 0, 0) }) w:step(150) H.startVR(a) H.settle(w) end
	local other = "models/player/group01/male_01.mdl"
	for _, r in ipairs { a, b } do -- GetModel() is no help here, only the bones tell which one is worn
		local e = r:ent(a.ed) e:SetModel(other) e.vrmod_pm, e.vrmod_pm_before = "models/player/kleiner.mdl", other
	end
	H.settle(w)
	for _, r in ipairs { a, b } do
		eq(r.env.vrmod.state.session.GetPlayerModel(r:ent(a.ed)), other, r.name)
		eq(r.env.vrmod.state.Cache(full and "fbt" or "character")[r:ent(a.ed)].modelName, other, r.name)
		near(H.bone(r, a.ed, "lhand"), (a.env.vrmod.GetLeftHandPos()), 1, "left hand " .. r.name) near(H.bone(r, a.ed, "rhand"), (a.env.vrmod.GetRightHandPos()), 1, "right hand " .. r.name)
	end
	H.stopVR(a)
end)
end

for _, full in ipairs { false, true } do
test("own head: bones attached to it are hidden too, " .. (full and "full body" or "standard"), { baseline = "new: only the head bone was hidden" }, function(t)
	local w, a, b
	if full then w, a, b = fbt(t, "models/player/ears.mdl")
	else w = t:world() a, b = w:connect("alice", { model = "models/player/ears.mdl" }), w:connect("bob", { pos = V(100, 0, 0) }) w:step(150) H.startVR(a) H.settle(w) end
	local me, session = a:ent(a.ed), a.env.vrmod.state.session
	local seen = { eyes = 0, others = 0 }
	a.env.hook.Add("PostPlayerDraw", "a_test", function(ply) -- the drawn bones, whatever the other hooks of this event do
		if ply ~= me then return end
		local ep = a.env.EyePos()
		local eyes = ep == session.eyePosLeft or ep == session.eyePosRight
		seen[eyes and "eyes" or "others"] = seen[eyes and "eyes" or "others"] + 1
		local neck = H.bone(a, a.ed, "Neck1")
		for _, n in ipairs { "Head1", "Ear", "EarTip" } do
			local d = (H.bone(a, a.ed, n) - neck):Length()
			if eyes then near(d, 0, 1e-6, n .. " in the eyes") else ok(d > 3, n .. " is hidden outside of the eyes") end
		end
	end)
	w:step(10)
	ok(seen.eyes > 0, "never drawn in the eyes")
	local ear, head = me:LookupBone("ValveBiped.Bip01_Ear"), me:LookupBone("ValveBiped.Bip01_Head1")
	near((me:GetBoneMatrix(ear):GetTranslation() - me:GetBoneMatrix(head):GetTranslation()):Length(), V(0, 5, 7):Length(), 0.01, "the bones are back after drawing")
	near((H.bone(b, a.ed, "Ear") - H.bone(b, a.ed, "head")):Length(), V(0, 5, 7):Length(), 0.01, "ear for others")
	a.env.hook.Remove("PostPlayerDraw", "a_test") H.stopVR(a)
	near(me:GetManipulateBoneScale(head), V(1, 1, 1), 0, "head scale after exit")
end)
end
