-- Bugs of the original addon that the entity-state change does not have to fix.
-- bug(): still there; reported as KNOWN (or FIXED) and never fails the new tree.
-- fixed(): fixed in the new tree, so it has to pass there.
local H = require("harness")
local ok, eq, near, far, V, A = H.ok, H.eq, H.near, H.far, H.V, H.A
local function bug(name, why, fn) H.test(name, { optional = true, baseline = why }, fn) end
local function fixed(name, why, fn) H.test(name, { baseline = why }, fn) end

fixed("bug: holding a prop in each hand when dying", "vrmod_pickup.lua:148-154 loops to the old pickupCount while drop() shrinks the list, then indexes nil", function(t)
	local w = t:world()
	local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	for _, h in ipairs { "left", "right" } do w:prop(H.handPos(a, h)) H.press(a, "boolean_" .. h .. "_pickup", true) end
	w:step(5) w:kill(a.ed) w:step(5)
end)

fixed("bug: negative character yaw on the network", "vrmod_network.lua:95-97 computes the normalised yaw in tmp but writes frame.characterYaw*0.35", function(t)
	local w = t:world()
	local a, b = H.players(w, "alice", "bob")
	H.startVR(a, H.stance(false, -100)) H.settle(w, 200)
	local mine, theirs = a.env.g_VR.net[a.ed.steamid].lerpedFrame.characterYaw, b.env.g_VR.net[a.ed.steamid].lerpedFrame.characterYaw
	near(A(0, theirs, 0), A(0, mine, 0), 3.01, "body yaw")
end)

fixed("bug: respawn without a death first (e.g. ply:Spawn())", "PlayerSpawn sends another join; StartCharacterSystem adds a second BuildBonePositions callback and loses the first id", function(t)
	local w = t:world()
	local a, b = H.players(w, "alice", "bob")
	H.startVR(a) H.settle(w)
	w:spawn(a.ed) w:spawn(a.ed) H.settle(w)
	eq(H.callbackCount(b, a.ed), 1, "bone callbacks") H.stopVR(a) eq(H.callbackCount(b, a.ed), 0, "bone callbacks after exit")
end)

fixed("bug: late joiner sees a full-body player without full body", "the server does not store the vrmod_fbt_toggle state, so it is not sent with the VR player list", function(t)
	local w = t:world()
	local a = H.players(w, "alice")
	H.startVR(a, H.stance(true, 20)) H.settle(w, 120) H.calibrate(a)
	local s = H.stance(true, 20) s.pose_leftfoot.pos = s.pose_leftfoot.pos + H.u(5, 0, 12) H.pose(a, s)
	local b = w:connect("bob", { pos = V(100, 0, 0) }) w:step(200)
	near(H.bone(b, a.ed, "lfoot"), (H.bone(a, a.ed, "lfoot")), 0.5, "left foot")
end)

fixed("bug: full-body toggle without calibration data", "vrmod_character_fbt.lua:20-23 writes nil vectors when the server has no calibration", function(t)
	local w = t:world()
	local a, b = H.players(w, "alice", "bob")
	H.startVR(a, H.stance(true)) H.settle(w)
	a.env.net.Start("vrmod_fbt_toggle") a.env.net.WriteBool(true) a.env.net.SendToServer() w:step(10)
end)

fixed("bug: trackers lost while others are watching", "vrmod_network.lua:357-359 interpolates a 6-point frame towards a 3-point one and passes nil to LerpVector; robustness only, because vrmod.lua never clears lost trackers during a session", function(t)
	local w = t:world()
	local a, b = H.players(w, "alice", "bob")
	local _, bot = w:connect("bot", { bot = true })
	local join = {} w.onMessage = function(m, r) if r == a then join[m.name] = m end end
	H.startVR(a) w.onMessage = nil
	local three = H.capture(w, a, H.stance(false)).vrutil_net_tick
	local six = H.capture(w, a, H.stance(true)).vrutil_net_tick
	w:replay(join.vrutil_net_join, bot) w:pump()
	for i = 1, 80 do w:replay(i < 40 and six or three, bot) w:step(1) end
end)

fixed("bug: leaving VR during full-body calibration", "the calibration hooks, model and RenderOverride are only removed when calibration finishes", function(t)
	local w = t:world()
	local a = H.players(w, "alice")
	H.startVR(a, H.stance(true)) H.stopVR(a) w:step(20)
	local before = H.snapshot(a)
	H.startVR(a, H.stance(true)) H.settle(w)
	local add, item = a.env.vrmod.AddInGameMenuItem
	a.env.vrmod.AddInGameMenuItem = function(n, x, y, fn) if n:find("Calibrate") then item = fn end end
	a:run("VRMod_OpenQuickMenu") a.env.vrmod.AddInGameMenuItem = add w:call(a, "item", item) w:step(5)
	H.stopVR(a) w:step(20) H.noLeak(before, a)
end)

bug("bug: tracking degrades on a server with a long uptime", "vrmod_network.lua:93 sends SysTime() as a 32-bit float; its step is 1/64 s after 1.5 days, 1/8 s after 12 days and 1/2 s after 48 days (tested here), and frames with an equal timestamp are dropped", function(t)
	local w = t:world { serverUptime = 2 ^ 22 }
	local a, b = H.players(w, "alice", "bob")
	local t0 = w.time
	H.startVR(a, function(now) local p = H.stance() p.hmd.pos.z = (20 + (now - t0) * 20) / H.SCALE return p end) w:step(40)
	local last, stalls = nil, 0
	for i = 1, 100 do w:step(1) local z = b.env.vrmod.GetHMDPos(b:ent(a.ed)).z if last and z - last < 0.05 then stalls = stalls + 1 end last = z end
	ok(stalls <= 5, stalls .. " of 100 frames did not move")
end)

fixed("bug: VR player whose entity the viewer does not have yet", "vrmod_network.lua:421 drops the join message (marked todo), so the player never appears in VR for that viewer", function(t)
	local w = t:world()
	local a, b = H.players(w, "alice", "bob")
	w:removeFrom(b, a.ed) H.startVR(a)
	local e = b:create(a.ed) b:run("OnEntityCreated", e) b:run("NetworkEntityCreated", e) H.settle(w, 200)
	eq(b.env.vrmod.IsPlayerInVR(e), true)
end)

fixed("bug: pickup of a prop the viewer does not have", "vrmod_pickup.lua:42 sets RenderOverride on a NULL entity", function(t)
	local w = t:world()
	local a, b = H.players(w, "alice", "bob")
	H.startVR(a) H.settle(w)
	local prop = w:prop(H.handPos(a, "right")) w:removeFrom(b, prop)
	H.press(a, "boolean_right_pickup", true) w:step(5)
end)

fixed("bug: one hand picks up every overlapping prop", "vrmod_pickup.lua:117-192 does not stop after the first match; one drop then releases only one of them", function(t)
	local w = t:world()
	local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local pos = H.handPos(a, "right") local p1, p2 = w:prop(pos), w:prop(pos + V(1, 0, 0))
	H.press(a, "boolean_right_pickup", true) w:step(3) H.press(a, "boolean_right_pickup", false) w:step(3)
	local n = (p1.shadow or 0) + (p2.shadow or 0) w:step(5) eq((p1.shadow or 0) + (p2.shadow or 0), n, "a prop is still held after the drop")
end)
