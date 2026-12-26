local H = require("harness")
local test, ok, eq, near, far, V, A = H.test, H.ok, H.eq, H.near, H.far, H.V, H.A

test("legacy: g_VR.net[steamid] and pairs on clients", function(t)
	local w = t:world()
	local a, b = H.players(w, "alice", "bob")
	eq(b.env.g_VR.net[a.ed.steamid], nil, "before VR")
	H.startVR(a, H.stance(true, 20), { vrmod_althead = 1 }) H.settle(w)
	for _, r in ipairs { a, b } do
		local g = r.env.g_VR
		local rec = ok(g.net[a.ed.steamid], r.name .. ": no record")
		ok(rawequal(rec, g.net[a.ed.steamid]), "record is not stable") eq(g.net[b.ed.steamid], nil)
		local f = ok(rec.lerpedFrame, "no lerpedFrame")
		near(f.hmdPos, (r.env.vrmod.GetHMDPos(r:ent(a.ed))), 0) near(f.lefthandAng, r.env.vrmod.GetLeftHandAng(r:ent(a.ed)), 0) near(f.righthandPos, (r.env.vrmod.GetRightHandPos(r:ent(a.ed))), 0)
		for _, k in ipairs { "waistPos", "waistAng", "leftfootPos", "rightfootAng", "characterYaw", "finger1", "finger10" } do ok(f[k] ~= nil, "lerpedFrame." .. k) end
		eq(rec.characterAltHead, true) eq(rec.dontHideBullets, false)
		local seen = {} for k, v in pairs(g.net) do seen[#seen + 1] = k ok(v.lerpedFrame) end
		eq(#seen, 1) eq(seen[1], a.ed.steamid)
		eq(r.env.table.Count(g.net), 1)
		rec.myAddonField = 5 w:step(2) eq(g.net[a.ed.steamid].myAddonField, 5, "custom field")
	end
	H.stopVR(a)
	for _, r in ipairs { a, b } do eq(r.env.g_VR.net[a.ed.steamid], nil, "after exit") eq(next(r.env.g_VR.net), nil) end
end)

test("legacy: g_VR[steamid] and pairs on the server", function(t)
	local w = t:world()
	local a, b, c = H.players(w, "alice", "bob", "carol")
	local g = w.sv.env.g_VR
	H.startVR(a) H.startVR(c, H.stance(false, 90)) H.settle(w)
	eq(g[b.ed.steamid], nil)
	for _, x in ipairs { a, c } do
		local rec = ok(g[x.ed.steamid], "no record") ok(rec.latestFrame, "no latestFrame")
		near(rec.latestFrame.hmdPos + x.ed.pos, (w.sv.env.vrmod.GetHMDPos(w.sv:ent(x.ed))), 0.001) eq(rec.characterAltHead, false)
	end
	local seen = {}
	for k, v in pairs(g) do local p = type(k) == "string" and w.sv.env.player.GetBySteamID(k) if p then seen[#seen + 1] = p:Nick() ok(v.latestFrame) end end
	table.sort(seen) eq(table.concat(seen, " "), "alice carol")
	H.stopVR(a) eq(g[a.ed.steamid], nil) ok(g[c.ed.steamid])
	w:disconnect(c.ed) eq(g[c.ed.steamid], nil)
end)

test("legacy: an addon changing lerpedFrame moves the hands", function(t)
	local w = t:world()
	local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	a.env.hook.Add("VRMod_PreRender", "t", function()
		local f = a.env.g_VR.net[a:ent(a.ed):SteamID()].lerpedFrame
		f.lefthandPos = f.hmdPos + V(14, 6, -22)
	end)
	w:step(2)
	near(a.env.vrmod.GetLeftHandPos(), a.env.vrmod.GetHMDPos() + V(14, 6, -22), 1e-6) near(H.bone(a, a.ed, "lhand"), a.env.vrmod.GetHMDPos() + V(14, 6, -22), 0.3)
end)

test("legacy: g_VR client fields used by weapon addons", function(t)
	local w = t:world()
	local a = H.players(w, "alice")
	local g = a.env.g_VR
	eq(g.active, false) eq(g.threePoints, false)
	H.startVR(a, H.stance(true)) H.settle(w)
	eq(g.active, true) eq(g.threePoints, true) eq(g.sixPoints, true)
	near(g.tracking.hmd.pos, (a.env.vrmod.GetHMDPos()), 1e-6) ok(g.tracking.pose_righthand.pos) ok(g.input) ok(g.changedInputs) ok(g.view) ok(g.eyePosLeft) near(g.origin, a.env.vrmod.GetOriginPos(), 0) near(g.scale, 38.7, 1e-6)
	eq(#g.openHandAngles, 30) eq(#g.closedHandAngles, 30)
	for _, n in ipairs { "StartCharacterSystem", "StopCharacterSystem", "MenuOpen", "MenuClose" } do eq(type(g[n]), "function", n) end
	-- Start/Stop still take a player and a SteamID
	g.StopCharacterSystem(a.ed.steamid) eq(H.callbackCount(a, a.ed), 0, "stopped by SteamID")
	g.StartCharacterSystem(a:ent(a.ed)) eq(H.callbackCount(a, a.ed), 1, "started by player") w:step(3)
	near(H.bone(a, a.ed, "lhand"), (a.env.vrmod.GetLeftHandPos()), 0.3)
	H.stopVR(a) eq(g.active, false) eq(g.threePoints, false) eq(g.sixPoints, false)
end)

test("legacy: VRUtil hook names still work", function(t)
	local w = t:world()
	local a = H.players(w, "alice")
	local n = 0
	a.env.hook.Add("VRUtilEventTracking", "t", function() n = n + 1 end) a.env.hook.Add("VRUtilStart", "t", function() n = n + 100 end)
	H.startVR(a) ok(n > 100) a.env.hook.Remove("VRUtilEventTracking", "t") local m = n w:step(3) eq(n, m)
end)

test("legacy: ArcticVR-style pickups through g_VR[steamid].heldItems", function(t)
	local w = t:world { globals = { ArcticVR = {} } }
	local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local prop = w:prop(H.handPos(a, "left")) prop.phys.moveable = true
	local rec = w.sv.env.g_VR[a.ed.steamid]
	ok(rec.heldItems, "heldItems is created on start")
	w.sv:ent(prop).originalCollisionGroup = 0
	rec.heldItems[1] = { ent = w.sv:ent(prop), left = true, localPos = V(1, 0, 0), localAng = A() }
	a.env.net.Start("vrutil_net_pickup") a.env.net.SendToServer() w:step(3)
	H.pose(a, H.stance(false, 0, { lz = 60 })) H.settle(w)
	near(prop.pos, H.G.LocalToWorld(V(1, 0, 0), A(), w.sv.env.vrmod.GetLeftHandPose(w.sv:ent(a.ed))), 0.1)
	w:kill(a.ed) w:step(3) eq(#rec.heldItems, 0, "dropped on death")
end)

test("NetReceiveLimited still limits rate and size", function(t)
	local w = t:world()
	local a = H.players(w, "alice")
	local n = 0
	w.sv.env.util.AddNetworkString("t_limited") w.sv.env.vrmod.NetReceiveLimited("t_limited", 5, 8, function() n = n + 1 end)
	for _ = 1, 9 do a.env.net.Start("t_limited") a.env.net.WriteUInt(1, 8) a.env.net.SendToServer() end w:pump() eq(n, 5)
	w:step(80) a.env.net.Start("t_limited") a.env.net.WriteUInt(1, 16) a.env.net.SendToServer() w:pump() eq(n, 5, "oversized")
end)
