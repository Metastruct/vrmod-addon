-- Regression tests for the review of the entity-state change. A test without `baseline`
-- describes something the original addon also did, so it has to pass on both trees.
local H = require("harness")
local test, ok, eq, near, far, V, A = H.test, H.ok, H.eq, H.near, H.far, H.V, H.A

------------------------------------------------------------------ players that share a SteamID
local shared = "both bots share one record, and the exit message only has a SteamID"
for _, id in ipairs { "BOT", "NULL" } do for _, first in ipairs { 1, 2 } do for _, entityFirst in ipairs { true, false } do
	test(('bot %d of 2 disconnects, entity %s the message (clients see "%s")'):format(first, entityFirst and "before" or "after", id), { baseline = shared }, function(t)
		local w = t:world { clientBotSteamID = id }
		local a, b = H.players(w, "alice", "viewer")
		local bots = {}
		for i = 1, 2 do bots[i] = select(2, w:connect("bot" .. i, { bot = true, pos = V(i * 50, 50, 0) })) end
		local join = {} w.onMessage = function(m, r) if r == a then join[m.name] = m end end
		H.startVR(a) w.onMessage = nil
		local tick = H.capture(w, a, H.stance()).vrutil_net_tick
		for i = 1, 2 do w:replay(join.vrutil_net_join, bots[i]) end w:pump()
		local function play(n) for _ = 1, n do for _, x in ipairs(bots) do if not x.removed then w:replay(tick, x) end end w:step(1) end end
		play(60)
		local exits = {} b.env.hook.Add("VRMod_Exit", "t", function(ply) exits[#exits + 1] = ply end)
		local gone, stays = bots[first], bots[3 - first]
		local goneEnt = b:ent(gone)
		w:disconnect(gone, entityFirst) play(500) -- longer than the late clean-up on clients
		eq(#exits, 1, "exit hooks") if entityFirst then eq(exits[1], false, "player in the exit hook") else eq(exits[1], goneEnt, "player in the exit hook") end
		eq(w.sv.env.vrmod.IsPlayerInVR(w.sv:ent(stays)), true, "server") eq(b.env.vrmod.IsPlayerInVR(b:ent(stays)), true, "viewer")
		near(H.bone(b, stays, "lhand"), (b.env.vrmod.GetLeftHandPos(b:ent(stays))), 0.3, "hand of the other bot") eq(H.callbackCount(b, stays), 1)
		w:disconnect(stays, entityFirst) w:step(500) H.stopVR(a)
		eq(next(b.env.g_VR.net), nil, "g_VR.net") eq((b.env.hook.GetTable().PreRender or {}).vrutil_hook_netlerp, nil, "lerp hook after everyone left")
		eq((b.env.hook.GetTable().PrePlayerDraw or {}).vrutil_hook_preplayerdraw, nil, "draw hook after everyone left")
	end)
end end end

test("a bot that dies and then disconnects does not affect the other bot", { baseline = shared }, function(t)
	local w = t:world()
	local a, b = H.players(w, "alice", "viewer")
	local _, b1 = w:connect("bot1", { bot = true }) local _, b2 = w:connect("bot2", { bot = true })
	local join = {} w.onMessage = function(m, r) if r == a then join[m.name] = m end end
	H.startVR(a) w.onMessage = nil
	w:replay(join.vrutil_net_join, b1) w:replay(join.vrutil_net_join, b2) w:step(10)
	w:kill(b2) w:step(5) w:disconnect(b2) w:step(5)
	eq(b.env.vrmod.IsPlayerInVR(b:ent(b1)), true)
end)

------------------------------------------------------------------ entity recreated or not there yet
for _, prop in ipairs { true, false } do
	test("full update without a NetworkEntityCreated match, " .. (prop and "holding a prop" or "empty hands"), { baseline = "the bone callback was on the old entity" }, function(t)
		local w = t:world()
		local a, b = H.players(w, "alice", "bob")
		H.startVR(a) H.settle(w)
		if prop then w:prop((H.handPos(a, "right"))) H.press(a, "boolean_right_pickup", true) w:step(5) end
		w:removeFrom(b, a.ed, true) b:create(a.ed) w:step(100)
		eq(b.env.vrmod.IsPlayerInVR(b:ent(a.ed)), true) eq(H.callbackCount(b, a.ed), 1, "bone callbacks")
	end)
end

test("join before the entity exists: shown with full body once it does, not after leaving", { baseline = "the join is dropped" }, function(t)
	local w = t:world()
	local a, b, c = H.players(w, "alice", "bob", "carol")
	H.startVR(a, H.stance(true, 20)) H.settle(w, 120) H.calibrate(a)
	local s = H.stance(true, 20) s.pose_leftfoot.pos = s.pose_leftfoot.pos + H.u(5, 0, 12) H.pose(a, s) H.settle(w)
	local function appear() local e = b:create(a.ed) b:run("OnEntityCreated", e) b:run("NetworkEntityCreated", e) w:step(150) return e end
	w:kill(a.ed) w:removeFrom(b, a.ed) w:step(400) w:spawn(a.ed) w:step(20)
	eq(b.env.vrmod.IsPlayerInVR(appear()), true) near(H.bone(b, a.ed, "lfoot"), (H.bone(c, a.ed, "lfoot")), 0.5, "left foot")
	H.stopVR(a) w:step(400)
	w:removeFrom(b, a.ed) w:step(400) H.startVR(a, H.stance()) H.stopVR(a)
	eq(b.env.vrmod.IsPlayerInVR(appear()), false, "left again before the entity existed")
end)

------------------------------------------------------------------ full body tracking
local function fbt(t, opt)
	local w = t:world()
	local a = w:connect("alice", opt) local b = w:connect("bob", { pos = V(100, 0, 0) }) w:step(150)
	H.startVR(a, H.stance(true, 20)) H.settle(w, 120) H.calibrate(a)
	local s = H.stance(true, 20) s.pose_leftfoot.pos = s.pose_leftfoot.pos + H.u(6, 0, 12) H.pose(a, s) H.settle(w)
	return w, a, b
end
local BONES = { "pelvis", "head", "lfoot", "rfoot", "lhand", "rhand", "L_Clavicle", "L_UpperArm", "lforearm" }
local function bones(r, ed) local q = {} for _, n in ipairs(BONES) do q[n] = (H.bone(r, ed, n)) end return q end
local function same(r, ed, want, what) for _, n in ipairs(BONES) do near(H.bone(r, ed, n), want[n], 0.05, r.name .. " " .. n .. " " .. what) end end

test("full body: respawn without a death first", { baseline = "the standard system is started on top of full body tracking" }, function(t)
	local w, a, b = fbt(t)
	local pa, pb = bones(a, a.ed), bones(b, a.ed)
	w:spawn(a.ed) H.settle(w)
	for _, r in ipairs { a, b } do eq(H.callbackCount(r, a.ed), 1, "callbacks") end
	same(a, a.ed, pa, "after spawn") same(b, a.ed, pb, "after spawn")
	b.env.g_VR.StartCharacterSystem(b:ent(a.ed)) H.settle(w) eq(H.callbackCount(b, a.ed), 1, "callbacks after StartCharacterSystem")
	H.stopVR(a) for _, r in ipairs { a, b } do eq(H.callbackCount(r, a.ed), 0, "callbacks after exit") end
end)

test("full body: resumes after death, and the walk button still works", { baseline = "nothing starts full body tracking again after a respawn" }, function(t)
	local w, a, b = fbt(t)
	local pa, pb = bones(a, a.ed), bones(b, a.ed)
	for i = 1, 2 do
		w:kill(a.ed) w:step(20) eq(H.callbackCount(b, a.ed), 0, "callbacks while dead")
		w:spawn(a.ed) H.settle(w) same(a, a.ed, pa, "after respawn " .. i) same(b, a.ed, pb, "after respawn " .. i)
	end
	H.press(a, "boolean_walk", true) H.settle(w) ok(pb.lfoot.z - H.bone(b, a.ed, "lfoot").z > 8, "foot still tracked while walking")
	H.press(a, "boolean_walk", false) H.settle(w) same(b, a.ed, pb, "after walking")
	-- a new session needs a new calibration, as before
	H.stopVR(a) H.startVR(a, H.stance(true, 20)) H.settle(w)
	near(H.bone(b, a.ed, "rhand"), (a.env.vrmod.GetRightHandPos()), 0.3) local n = w.sent.vrmod_fbt_toggle
	H.press(a, "boolean_walk", true) H.press(a, "boolean_walk", false) eq(w.sent.vrmod_fbt_toggle, n, "toggles sent in the new session")
end)

test("full body: resumes after dying in a vehicle", { baseline = "nothing starts full body tracking again after a respawn" }, function(t)
	local w, a, b = fbt(t)
	local veh = w:addEdict { class = "prop_vehicle_prisoner_pod", vehicle = true, model = "models/nova/airboat_seat.mdl", pos = V(), ang = A() }
	w:enterVehicle(a.ed, veh) H.settle(w) w:kill(a.ed) w:leaveVehicle(a.ed) w:step(20) w:spawn(a.ed) H.settle(w)
	near(H.bone(b, a.ed, "lfoot") - H.devicePos(a, "pose_leftfoot"), H.bone(a, a.ed, "lfoot") - H.devicePos(a, "pose_leftfoot"), 0.3)
	near(H.bone(b, a.ed, "lfoot"), (H.devicePos(a, "pose_leftfoot")), 6, "foot is tracked")
end)

test("full body: respawn with a model that does not support it", { baseline = "the old callback stays and there is no fallback" }, function(t)
	local w, a, b = fbt(t)
	a.ed.model = "models/player/no_calf.mdl" w:spawn(a.ed) H.settle(w)
	eq(H.callbackCount(b, a.ed), 0, "callbacks") near(H.bone(b, a.ed, "pelvis"), H.plainBones(w, a.ed)["ValveBiped.Bip01_Pelvis"]:GetTranslation(), 1e-6)
end)

test("full body: late joiner while it is toggled off, and then on", function(t)
	local w, a = fbt(t)
	H.press(a, "boolean_walk", true)
	local c = w:connect("carol", { pos = V(200, 0, 0) }) w:step(200)
	near(H.bone(c, a.ed, "rhand"), (a.env.vrmod.GetRightHandPos()), 0.3, "standard IK") eq(H.callbackCount(c, a.ed), 1)
	near(H.bone(c, a.ed, "lfoot"), (H.bone(a, a.ed, "lfoot")), 0.5)
	H.press(a, "boolean_walk", false) H.settle(w)
	near(H.bone(c, a.ed, "lfoot"), (H.bone(a, a.ed, "lfoot")), 0.5, "tracked foot") eq(H.callbackCount(c, a.ed), 1)
end)

test("full body: turned off while a viewer is requesting the calibration", { baseline = "a late joiner does not see full body tracking in the first place" }, function(t)
	local w, a = fbt(t)
	local c = w:connect("carol", { pos = V(200, 0, 0) })
	local asked
	w.onMessage = function(m, r) if r == c and m.name == "vrmod_fbt_cal" and not asked then asked = true
		w.onMessage = nil w:replay({ name = "vrmod_fbt_toggle", items = { { "Bool", false } }, bits = 1 }, a.ed) end end
	w:step(200) ok(asked, "no request")
	near(H.bone(c, a.ed, "lfoot"), (H.bone(a, a.ed, "lfoot")), 0.5) near(H.bone(c, a.ed, "rhand"), (a.env.vrmod.GetRightHandPos()), 0.3)
end)

test("full body: body stays with the player when the trackers disappear", { baseline = "Lua errors in the bone callback" }, function(t)
	local w, a, b = fbt(t)
	local trk = a.env.g_VR.tracking trk.pose_waist, trk.pose_leftfoot, trk.pose_rightfoot = nil, nil, nil
	a.env.g_VR.sixPoints = false H.pose(a, H.stance(false, 20)) H.settle(w)
	a.ed.pos = a.ed.pos + V(50, 0, 0) H.settle(w)
	for _, r in ipairs { a, b } do near(H.bone(r, a.ed, "pelvis"), a.ed.pos + V(0, 0, 38), 0.1, r.name .. " pelvis") end
	H.pose(a, H.stance(true, 20)) H.settle(w) near(H.bone(b, a.ed, "lfoot"), (H.bone(a, a.ed, "lfoot")), 0.3) far(H.bone(b, a.ed, "pelvis"), a.ed.pos + V(0, 0, 38), 1, "tracked again")
end)

test("full body: a toggle without calibration data keeps the standard IK", { baseline = "the standard system is stopped before the calibration is requested" }, function(t)
	local w = t:world()
	local a, b = H.players(w, "alice", "bob")
	H.startVR(a, H.stance(true, 20)) H.settle(w)
	a.env.net.Start("vrmod_fbt_toggle") a.env.net.WriteBool(true) a.env.net.SendToServer() H.settle(w)
	for _, r in ipairs { a, b } do near(H.bone(r, a.ed, "lhand"), (a.env.vrmod.GetLeftHandPos()), 0.3, r.name) eq(H.callbackCount(r, a.ed), 1) end
end)

test("full body: calibration started twice, or interrupted by death", { baseline = "the first calibration model and the hooks stay" }, function(t)
	local w = t:world()
	local a = H.players(w, "alice")
	H.startVR(a, H.stance(true)) H.settle(w)
	local add, item = a.env.vrmod.AddInGameMenuItem
	a.env.vrmod.AddInGameMenuItem = function(n, x, y, fn) if n:find("Calibrate") then item = fn end end
	a:run("VRMod_OpenQuickMenu") a.env.vrmod.AddInGameMenuItem = add
	local before = H.snapshot(a)
	w:call(a, "item", item) w:call(a, "item", item)
	local n = 0 for _ in pairs(a.csEnts) do n = n + 1 end eq(n, 1, "clientside models")
	w:kill(a.ed) w:step(5) H.noLeak(before, a) w:spawn(a.ed) H.settle(w) near(H.bone(a, a.ed, "lhand"), (a.env.vrmod.GetLeftHandPos()), 0.3)
end)

------------------------------------------------------------------ whole entries changed through g_VR
local function frame(p)
	local f = { ts = 0, characterYaw = 0, hmdPos = p + V(0, 0, 66), hmdAng = A(), lefthandPos = p + V(12, 9, 45), lefthandAng = A(), righthandPos = p + V(12, -9, 45), righthandAng = A() }
	for i = 1, 10 do f["finger" .. i] = 0 end
	return f
end
for _, how in ipairs { "StartCharacterSystem", "VRMod_Start" } do
	test("legacy: entry added through g_VR.net, then " .. how, function(t)
		local w = t:world()
		local a, b = H.players(w, "alice", "bob")
		local g, ply = b.env.g_VR, b:ent(a.ed)
		g.net[a.ed.steamid] = { characterAltHead = false, dontHideBullets = false, frames = {}, latestFrameIndex = 0, buffering = true, debugState = "", debugTickCount = 0, lerpedFrame = frame(a.ed.pos) }
		if how == "VRMod_Start" then b:run("VRMod_Start", ply) else g.StartCharacterSystem(ply) end
		eq(H.callbackCount(b, a.ed), 1) w:step(150) near(H.bone(b, a.ed, "lhand"), a.ed.pos + V(12, 9, 45), 0.3)
	end)
end

test("legacy: entries added or removed through g_VR show up in the api right away", function(t)
	local w = t:world { globals = { ArcticVR = {} } }
	local a, b = H.players(w, "alice", "bob")
	local id = a.ed.steamid
	local s, g, c = w.sv.env, w.sv.env.g_VR, b.env
	g[id] = { characterAltHead = false, dontHideBullets = false, latestFrame = frame(V()) }
	eq(s.vrmod.IsPlayerInVR(w.sv:ent(a.ed)), true, "server, added") near(s.vrmod.GetHMDPos(w.sv:ent(a.ed)), V(0, 0, 66), 0.01)
	w.sv:run("VRMod_Start", w.sv:ent(a.ed)) ok(g[id].heldItems, "ArcVR heldItems")
	g[id] = nil eq(s.vrmod.IsPlayerInVR(w.sv:ent(a.ed)), false, "server, removed")
	c.g_VR.net[id] = { lerpedFrame = frame(V()) }
	near(c.vrmod.GetHMDPos(b:ent(a.ed)), V(0, 0, 66), 0.01) eq(c.vrmod.IsPlayerInVR(b:ent(a.ed)), true, "client, added")
	c.g_VR.net[id] = { lerpedFrame = frame(V(5, 0, 0)) } near(c.vrmod.GetHMDPos(b:ent(a.ed)), V(5, 0, 66), 0.01, "replaced")
	eq(c.vrmod.IsPlayerInVR(), false) c.g_VR.net = {} eq(c.vrmod.IsPlayerInVR(b:ent(a.ed)), false, "client, table replaced")
end)

test("legacy: a lerpedFrame table assigned by an addon is not written to", function(t)
	local w = t:world()
	local a, b = H.players(w, "alice", "bob")
	H.startVR(a) H.settle(w)
	for _, r in ipairs { a, b } do
		local mine = frame(V(500, 500, 0))
		r.env.g_VR.net[a.ed.steamid].lerpedFrame = mine w:step(3)
		near(mine.hmdPos, V(500, 500, 66), 0, r.name) near(r.env.vrmod.GetHMDPos(r:ent(a.ed)), (a.env.vrmod.GetHMDPos()), 0.1)
	end
end)

test("legacy: one entry table under two SteamIDs does no lasting damage", function(t)
	local w = t:world()
	local a, b, c = H.players(w, "alice", "bob", "carol")
	H.startVR(a) H.settle(w)
	local net = c.env.g_VR.net
	net[b.ed.steamid] = net[a.ed.steamid] w:step(100) eq(c.env.vrmod.IsPlayerInVR(c:ent(b.ed)), true)
	net[b.ed.steamid] = nil w:step(100)
	near(c.env.vrmod.GetHMDPos(c:ent(a.ed)), (a.env.vrmod.GetHMDPos()), 0.1) eq(c.env.vrmod.IsPlayerInVR(c:ent(b.ed)), false)
	H.stopVR(a) eq(c.env.vrmod.IsPlayerInVR(c:ent(a.ed)), false) eq(next(net), nil)
end)

test("full body: calibration help is on the left, faces the player and goes away", { baseline = "there is no help panel" }, function(t)
	local w = t:world()
	local a = H.players(w, "alice")
	a.env.RunConsoleCommand("vrmod_hand_notices", "0") H.startVR(a, H.stance(true, 20)) H.settle(w, 120)
	local env, item, shown = a.env, nil, nil
	env.cam.Start3D2D = function(pos, ang) shown = { pos = pos, ang = ang } end
	local function drawn() shown = nil env.hook.Run("PostDrawTranslucentRenderables", false, false) return shown end
	local add = env.vrmod.AddInGameMenuItem
	env.vrmod.AddInGameMenuItem = function(n, x, y, fn) if n:find("Calibrate") then item = fn end end
	env.hook.Run("VRMod_OpenQuickMenu") env.vrmod.AddInGameMenuItem = add
	eq(drawn(), nil, "before calibration")
	w:call(a, "calibrate", item)
	local hmd = env.g_VR.tracking.hmd
	local p = ok(drawn(), "shown during calibration")
	local yaw = env.Angle(0, hmd.ang.yaw, 0)
	local offset = p.pos - hmd.pos
	ok(offset:Dot(yaw:Right()) < -30, "left of the player") ok(offset:Dot(yaw:Forward()) > 0, "not behind the player")
	ok(p.ang:Up():Dot(offset) < 0, "faces the player")
	local pos = hmd.pos
	hmd.pos = pos + env.Vector(100, 0, 0) eq(drawn(), nil, "moved away")
	hmd.pos = pos eq(drawn(), nil, "stays away")
	w:call(a, "calibrate again", item) ok(drawn(), "a new calibration shows it again")
	H.stopVR(a) eq(drawn(), nil, "after leaving VR")
end)

test("rendering: the headset keeps its picture when the window loses focus", { baseline = "nothing is rendered without focus" }, function(t)
	local w = t:world()
	local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local env, views = a.env, 0
	env.render.RenderView = function() views = views + 1 end
	local focused, message = false, nil
	env.system.HasFocus = function() return focused end
	env.draw.SimpleText = function(text) message = text end
	for _, linux in ipairs { true, false } do
		env.system.IsLinux = function() return linux end
		views, message = 0, nil w:step(3)
		ok(views > 0, linux and "linux" or "other systems")
		eq(message, not linux and "Click here to use the keyboard and mouse in the game" or nil, "message on the desktop")
	end
	focused, message = true, nil w:step(3) eq(message, nil, "gone with the focus")
end)

test("steamvr: vrmod is an application of its own", { baseline = "it was steam.app.4000" }, function(t)
	local w = t:world()
	local a = H.players(w, "alice")
	local env, calls = a.env, {}
	local SetActionManifest = env.VRMOD_SetActionManifest
	env.VRMOD_SetActionManifest = function(...) calls[#calls + 1] = "actions" return SetActionManifest(...) end
	env.VRMOD_SetApplicationKey = function(path, key) calls[#calls + 1] = key eq(path, "vrmod/vrmod_app.json") return true end
	local function start() calls = {} H.startVR(a) H.stopVR(a) return table.concat(calls, " ") end
	eq(start(), "metastruct.vrmod actions", "before the actions")
	env.hook.Add("VRMod_AppIdentity", "test", function(app) app.key = "my.app" return app end)
	eq(start(), "my.app actions", "replaced by the hook")
	env.hook.Add("VRMod_AppIdentity", "test", function() return false end)
	eq(start(), "actions", "refused by the hook")
	env.hook.Remove("VRMod_AppIdentity", "test")
	env.GetConVar("vrmod_own_app"):SetInt(0) eq(start(), "actions", "turned off")
	env.GetConVar("vrmod_own_app"):SetInt(1) env.VRMOD_SetApplicationKey = nil eq(start(), "actions", "older module")
end)

test("help speech: plays while looked at, pauses when looking away", { baseline = "there is no help speech" }, function(t)
	local w = t:world()
	local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local env, hmd = a.env, a.env.g_VR.tracking.hmd
	local speech = env.vrmod.CreateHelpSpeech("fbt_calibration", hmd.pos + env.Vector(50, 0, 0))
	local c = ok(a.lastChannel, "a sound was requested") eq(c.source, "sound/vrmod/help/fbt_calibration.ogg")
	local function look(yaw) hmd.ang = env.Angle(0, yaw, 0) env.hook.Run("VRMod_PreRender") return c.state end
	eq(look(90), 0, "not looked at yet") eq(look(0), 1, "looked at") eq(look(42), 1, "still near") eq(look(90), 2, "looked away") eq(look(42), 2, "not back yet") eq(look(0), 1, "looked back")
	c.state = 0 look(0) eq(look(0), 0, "does not repeat after the end")
	speech:Remove() ok(c.stopped, "stopped") speech:Remove()
	eq(env.hook.GetTable().VRMod_PreRender["vrmod_help_speech_fbt_calibration"], nil)
end)

test("full body: calibration ends with both triggers, tells success from failure and doesn't fire", { baseline = "only reload ends it, silently" }, function(t)
	local w = t:world()
	local a = H.players(w, "alice")
	H.startVR(a, H.stance(true, 20)) H.settle(w, 120)
	local env, item, sounds = a.env, nil, {}
	env.surface.PlaySound = function(s) sounds[#sounds + 1] = s end
	local add = env.vrmod.AddInGameMenuItem
	env.vrmod.AddInGameMenuItem = function(n, x, y, fn) if n:find("Calibrate") then item = fn end end
	env.hook.Run("VRMod_OpenQuickMenu") env.vrmod.AddInGameMenuItem = add
	local function attacks() local c = 0 for _, v in ipairs(a.ed.concmds or {}) do if v == "+attack" then c = c + 1 end end return c end
	local function sent() return w.sent.vrmod_fbt_cal or 0 end
	local n = sent()
	local function both() H.press(a, "boolean_left_primaryfire", true) H.press(a, "boolean_primaryfire", true) end
	local function release() H.press(a, "boolean_left_primaryfire", false) H.press(a, "boolean_primaryfire", false) end
	w:call(a, "calibrate", item) w:step(2)
	H.press(a, "boolean_primaryfire", true) eq(#sounds, 0, "one trigger does nothing") release()
	local bad = H.stance(true, 20) bad.pose_waist.pos = bad.pose_waist.pos + H.u(0, 0, 60) H.pose(a, bad) w:step(3)
	both() eq(sounds[1], "buttons/button10.wav") eq(sent(), n, "nothing sent on failure") release()
	H.pose(a, H.stance(true, 20)) w:step(3)
	both() eq(sounds[2], "garrysmod/content_downloaded.wav") eq(sent() > n, true, "sent") eq(attacks(), 0, "attacks") release()
	w:step(200) H.press(a, "boolean_primaryfire", true) eq(attacks(), 1, "fires normally afterwards")
end)

test("floating hands: full body tracking shows the body instead, and the hands return afterwards", { baseline = "the body stays hidden" }, function(t)
	local w = t:world()
	local a = H.players(w, "alice")
	H.startVR(a, H.stance(true, 20), { vrmod_floatinghands = 1 }) H.settle(w, 120)
	local env, hands, draws = a.env, nil, 0
	for e, m in pairs(a.csEnts) do if m == "models/player/vr_hands.mdl" then hands = e end end
	-- what the player sees: the body is only drawn without a RenderOverride
	local function body() local ply = env.LocalPlayer() draws = 0
		local id = ply:AddCallback("BuildBonePositions", function() draws = draws + 1 end)
		env.EyePos = function() return env.g_VR.eyePosLeft end env.hook.Run("PostDrawTranslucentRenderables", false, false)
		ply:RemoveCallback("BuildBonePositions", id) return draws > 0 end
	eq(body(), false, "floating hands hide the body") eq(hands:GetNoDraw(), false)
	H.calibrate(a) H.settle(w) eq(body(), true, "body after calibration") eq(hands:GetNoDraw(), true, "hands hidden")
	H.press(a, "boolean_walk", true) H.settle(w) eq(body(), false, "walking") eq(hands:GetNoDraw(), false)
	H.press(a, "boolean_walk", false) H.settle(w) eq(body(), true, "standing again")
	w:kill(a.ed) w:step(20) w:spawn(a.ed) H.settle(w) eq(body(), true, "body after respawn")
	hands = nil for e, m in pairs(a.csEnts) do if m == "models/player/vr_hands.mdl" and e:IsValid() then hands = e end end
	ok(not hands or hands:GetNoDraw(), "hands stay hidden after respawn")
	H.stopVR(a) eq(env.LocalPlayer().RenderOverride, nil)
end)

test("fps limits: lifted in vr by the module, set back after it", { baseline = "only fps_max_nofocus, on linux" }, function(t)
	local w = t:world() local a = H.players(w, "alice")
	local env, now = a.env, { fps_max = 150, fps_max_nofocus = 20 }
	env.VRMOD_SetFpsLimit = function(n) local old = now.fps_max now.fps_max = n return old end
	env.VRMOD_SetUnfocusedFpsLimit = function(n) local old = now.fps_max_nofocus now.fps_max_nofocus = n return old end
	local function is(x, y, what) eq(now.fps_max, x, what) eq(now.fps_max_nofocus, y, what) end
	local function saved() return env.file.Read("vrmod/vrmod_fps_limits.txt", "DATA") end
	H.startVR(a) H.settle(w) env.RunConsoleCommand("vrmod_fps_unfocused", "0") w:step(2) is(150, 20, "nothing is touched by default") eq(saved(), nil)
	env.RunConsoleCommand("vrmod_fps_unfocused", "1") w:step(2) is(150, 0, "only without focus") ok(saved(), "kept for a crash")
	env.RunConsoleCommand("vrmod_fps_limit", "120") w:step(2) is(150, 0, "not used yet")
	env.RunConsoleCommand("vrmod_fps_custom", "1") w:step(2) is(120, 120, "changed in vr")
	env.RunConsoleCommand("vrmod_fps_custom", "0") w:step(2) is(150, 0, "switched off") env.RunConsoleCommand("vrmod_fps_custom", "1") w:step(2)
	H.stopVR(a) is(150, 20, "after vr") eq(saved(), nil)
	H.startVR(a) H.settle(w) is(120, 120) env.hook.Run("ShutDown") is(150, 20, "leaving the server") ok(saved(), "stays, the game has saved its settings before this")
end)
