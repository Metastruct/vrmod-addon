local H = require("harness")
local test, ok, eq, near, far, V, A = H.test, H.ok, H.eq, H.near, H.far, H.V, H.A

-- Bots cannot send net messages, so messages captured from a real client are replayed in
-- their name. That is how a server-side "fake VR player" test script would act.
-- According to the GMod wiki a bot's SteamID() is "BOT" on the server and "NULL" on clients;
-- both possibilities for the client are tested.
local function bots(t, id)
	local w = t:world { clientBotSteamID = id }
	local a, b = H.players(w, "alice", "viewer")
	local _, b1 = w:connect("bot1", { bot = true, pos = V(50, 50, 0) }) local _, b2 = w:connect("bot2", { bot = true, pos = V(-50, 50, 0) })
	local join = {} w.onMessage = function(m, r) if r == a then join[m.name] = m end end
	H.startVR(a) w.onMessage = nil
	local m1 = H.capture(w, a, H.stance(false, 10)) local m2 = H.capture(w, a, H.stance(false, 100, { rz = 60 }))
	w:replay(join.vrutil_net_join, b1) w:replay(join.vrutil_net_join, b2) w:pump()
	local function play(n) for _ = 1, n do
		if not b1.removed then w:replay(m1.vrutil_net_tick, b1) end
		if not b2.removed then w:replay(m2.vrutil_net_tick, b2) end
		w:step(1)
	end end
	play(60)
	return w, a, b, b1, b2, play
end
local why = "all state is keyed by SteamID, so the second bot's join is ignored and both share one record"
for _, id in ipairs { "BOT", "NULL" } do
	local suffix = ' (clients see "' .. id .. '")'
	test("two bots with one SteamID have separate poses" .. suffix, { baseline = why }, function(t)
		local w, a, b, b1, b2 = bots(t, id)
		for _, r in ipairs { w.sv, b } do
			local p1, p2 = r:ent(b1), r:ent(b2)
			eq(r.env.vrmod.IsPlayerInVR(p1), true) eq(r.env.vrmod.IsPlayerInVR(p2), true)
			far(r.env.vrmod.GetHMDAng(p1), r.env.vrmod.GetHMDAng(p2), 80, r.name .. " head angles")
			near(r.env.vrmod.GetHMDPos(p1).x, 50, 20) near(r.env.vrmod.GetHMDPos(p2).x, -50, 20)
		end
		near(H.bone(b, b1, "rhand"), (b.env.vrmod.GetRightHandPos(b:ent(b1))), 0.3) near(H.bone(b, b2, "rhand"), (b.env.vrmod.GetRightHandPos(b:ent(b2))), 0.3)
	end)
	test("one of two bots leaves, the other stays in VR" .. suffix, { baseline = why }, function(t)
		local w, a, b, b1, b2, play = bots(t, id)
		w:disconnect(b1) play(20)
		eq(w.sv.env.vrmod.IsPlayerInVR(w.sv:ent(b2)), true, "second bot on the server")
		eq(b.env.vrmod.IsPlayerInVR(b:ent(b2)), true, "second bot on the viewer")
		w:disconnect(b2) w:step(420) -- clients may clean up late
		local n = 0 for k in pairs(b.env.g_VR.net) do if k ~= a.ed.steamid then n = n + 1 end end eq(n, 0, "records left in g_VR.net")
	end)
	test("a bot exits VR but stays connected" .. suffix, { baseline = why }, function(t)
		local w, a, b, b1, b2, play = bots(t, id)
		w:replay({ name = "vrutil_net_exit", items = {}, bits = 0 }, b1) w:pump() play(20)
		for _, r in ipairs { w.sv, b } do
			eq(r.env.vrmod.IsPlayerInVR(r:ent(b1)), false, r.name .. ": the bot that left") eq(r.env.vrmod.IsPlayerInVR(r:ent(b2)), true, r.name .. ": the other bot")
		end
	end)
end

test("full update: a recreated VR player keeps its poses and hands", function(t)
	local w = t:world()
	local a, b = H.players(w, "alice", "bob")
	H.startVR(a, H.stance(false, 30)) H.settle(w)
	local old = b:ent(a.ed)
	local new = w:fullUpdate(b, a.ed) ok(new ~= old and not old:IsValid()) H.settle(w)
	eq(b.env.vrmod.IsPlayerInVR(new), true) near(b.env.vrmod.GetHMDPos(new), (a.env.vrmod.GetHMDPos()), 0.1)
	near(H.bone(b, a.ed, "lhand"), (b.env.vrmod.GetLeftHandPos(new)), 0.3) near(H.bone(b, a.ed, "rhand"), (b.env.vrmod.GetRightHandPos(new)), 0.3)
	H.pose(a, H.stance(false, 90)) H.settle(w)
	near(b.env.vrmod.GetHMDAng(new), a.env.vrmod.GetHMDAng(), 0.1, "new frames are received")
	H.stopVR(a) eq(b.env.vrmod.IsPlayerInVR(new), false) eq(H.callbackCount(b, a.ed), 0)
end)

test("full update: head orientation of a recreated VR player", { baseline = "the BuildBonePositions callback was on the old entity and is never added to the new one" }, function(t)
	local w = t:world()
	local a, b, c = H.players(w, "alice", "bob", "carol")
	H.startVR(a, H.stance(false, 30, { hmdAng = A(35, 0, 20) })) H.settle(w)
	w:fullUpdate(b, a.ed) H.settle(w)
	near(select(2, H.bone(b, a.ed, "head")), select(2, H.bone(c, a.ed, "head")), 0.2, "head angle, recreated against not recreated")
	eq(H.callbackCount(b, a.ed), 1)
end)

test("full update: full body tracking of a recreated player", { baseline = "the full body callback was on the old entity, so the body falls back to the plain animation" }, function(t)
	local w = t:world()
	local a, b, c = H.players(w, "alice", "bob", "carol")
	H.startVR(a, H.stance(true, 20)) H.settle(w, 120) H.calibrate(a)
	local s = H.stance(true, 20) s.pose_leftfoot.pos = s.pose_leftfoot.pos + H.u(5, 0, 10) H.pose(a, s) H.settle(w)
	w:fullUpdate(b, a.ed) H.settle(w)
	for _, n in ipairs { "pelvis", "head", "lfoot", "rfoot", "lhand", "rhand" } do near(H.bone(b, a.ed, n), (H.bone(c, a.ed, n)), 0.2, n) end
	eq(H.callbackCount(b, a.ed), 1)
end)

test("full update of a non-VR player who then starts VR", function(t)
	local w = t:world()
	local a, b = H.players(w, "alice", "bob")
	w:fullUpdate(b, a.ed) w:fullUpdate(a, b.ed)
	H.startVR(a) H.settle(w) near(b.env.vrmod.GetHMDPos(b:ent(a.ed)), (a.env.vrmod.GetHMDPos()), 0.1)
	near(H.bone(b, a.ed, "lhand"), (b.env.vrmod.GetLeftHandPos(b:ent(a.ed))), 0.3)
end)

test("full update of the local player while in VR", { baseline = "vrmod.lua and vrmod_locomotion.lua keep the old LocalPlayer() object, which is now NULL" }, function(t)
	local w = t:world()
	local a, b = H.players(w, "alice", "bob")
	H.startVR(a) H.settle(w)
	w:fullUpdate(a, a.ed) H.settle(w)
	near(H.bone(a, a.ed, "lhand"), (a.env.vrmod.GetLeftHandPos()), 0.3) near(b.env.vrmod.GetHMDPos(b:ent(a.ed)), (a.env.vrmod.GetHMDPos()), 0.1)
end)
