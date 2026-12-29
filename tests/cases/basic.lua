local H = require("harness")
local test, ok, eq, near, far, V, A = H.test, H.ok, H.eq, H.near, H.far, H.V, H.A
local tr = require("translate").translate

test("translator: operators, continue, strings and comments", function()
	local function run(src) return assert(loadstring(tr(src)))() end
	eq(run [[ local a,b = 1,2 return a != b && !false || false ]], true)
	eq(run [[ return "a != b && !c || d // e /* f */" ]], "a != b && !c || d // e /* f */")
	eq(run "return [==[ // && continue ]] ]==] // tail && !", " // && continue ]] ")
	eq(run "/* a\nb && */ return 1 -- && !\n", 1)
	eq(run "--[[ continue && ]] return 'it\\'s // ok'", "it's // ok")
	eq(run [[ local n=0 for i=1,10 do if i%2==0 then continue end local x=i n=n+x end return n ]], 25)
	eq(run [[ local n=0 for i=1,3 do for j=1,3 do if j==2 then continue end if i==2 then continue end n=n+1 end end return n ]], 4)
	eq(run [[ for i=1,3 do if i<2 then continue end return i end ]], 2)
	eq(run [[ local i,n=0,0 while i<5 do i=i+1 if i==3 then continue end n=n+i end return n ]], 12)
	eq(run [[ local n=0 for _,v in ipairs{1,2} do local f=function() for k=1,2 do if k==1 then continue end n=n+v end end f() end return n ]], 3)
	local _, lines = tr("a=1 /* x\n\n*/ b=2\n// c\nd=3"):gsub("\n", "")
	eq(lines, 4, "line count")
end)

test("mock maths: transforms are consistent", function()
	local G = H.G
	near(A(0, 90, 0):Forward(), V(0, 1, 0), 1e-9) near(A(0, 0, 0):Right(), V(0, -1, 0), 1e-9) near(A(-90, 0, 0):Forward(), V(0, 0, 1), 1e-9)
	local p, a = V(3, -7, 12), A(20, 130, -40)
	local lp, la = G.WorldToLocal(p, a, V(5, 6, 7), A(-33, 71, 15))
	local wp, wa = G.LocalToWorld(lp, la, V(5, 6, 7), A(-33, 71, 15))
	near(wp, p, 1e-9) near(wa, a, 1e-5)
	local r = A(10, 20, 30) r:RotateAroundAxis(r:Up(), 90)
	near(r:Forward(), -A(10, 20, 30):Right(), 1e-9)
	near(G.LerpAngle(0.5, A(0, 170, 0), A(0, -170, 0)), A(0, 180, 0), 1e-5)
	near(V(1, 1, 0):Angle().yaw, 45, 1e-9)
end)

test("load: both realms without errors, only files sent to clients", function(t)
	local w = t:world()
	local c = w:connect("alice")
	w:step(5)
	ok(c.env.vrmod.GetHMDPos and w.sv.env.vrmod.GetHMDPos, "API missing")
	eq(w.sv.env.vrmod.GetVersion(), c.env.vrmod.GetVersion())
	eq(c.env.vrmod.IsPlayerInVR(), false) eq(w.sv.env.vrmod.IsPlayerInVR(w.sv:ent(c.ed)), false)
end)

test("load: client without the binary module", function(t)
	local w = t:world { noModule = true }
	local c = w:connect("alice")
	w:step(150)
	local err, address = c.env.vrmod.GetStartupError()
	ok(string.find(err, "github.com/Metastruct/vrmod", 1, true), "the message doesn't say where the module is")
	eq(address, "https://github.com/Metastruct/vrmod")
	ok(not string.find(err, "64-bit", 1, true), "this is the 64-bit game already")
	c.env.jit = setmetatable({ arch = "x86" }, { __index = jit })
	ok(string.find(c.env.vrmod.GetStartupError(), "64-bit", 1, true), "the 32-bit game needs a hint")
	c.env.jit = jit
	c.env.RunConsoleCommand("vrmod") w:step(20) --the window with the message
	c.env.RunConsoleCommand("vrmod_start") w:step(20)
	eq(c.env.vrmod.IsPlayerInVR(), false)
end)

test("join and exit: state, hooks and hook arguments in every realm", function(t)
	local w = t:world()
	local a, b = H.players(w, "alice", "bob")
	local log = {}
	for _, r in ipairs { w.sv, a, b } do
		log[r] = {}
		r.env.hook.Add("VRMod_Start", "t", function(ply) table.insert(log[r], { "start", ply }) end)
		r.env.hook.Add("VRMod_Exit", "t", function(ply, id) table.insert(log[r], { "exit", ply, id }) end)
	end
	local sp = w.sv:ent(a.ed)
	H.startVR(a)
	eq(w.sv.env.vrmod.IsPlayerInVR(sp), true) eq(a.env.vrmod.IsPlayerInVR(), true)
	eq(b.env.vrmod.IsPlayerInVR(b:ent(a.ed)), true) eq(b.env.vrmod.IsPlayerInVR(), false)
	eq(w.sv.env.vrmod.IsPlayerInVR(w.sv:ent(b.ed)), false)
	eq(sp:GetActiveWeapon():GetClass(), "weapon_vrmod_empty") eq(a.env.vrmod.UsingEmptyHands(), true)
	eq(w.sv.env.hook.Run("AllowPlayerPickup", sp), false)
	H.stopVR(a)
	for _, r in ipairs { w.sv, a, b } do
		eq(#log[r], 2, r.name .. " hook count") eq(log[r][1][1], "start") eq(log[r][1][2], r:ent(a.ed)) eq(log[r][2][1], "exit") eq(log[r][2][2], r:ent(a.ed))
		if r ~= w.sv then eq(log[r][2][3], a.ed.steamid, "exit steamid") end
	end
	eq(w.sv.env.vrmod.IsPlayerInVR(sp), false) eq(a.env.vrmod.IsPlayerInVR(), false) eq(b.env.vrmod.IsPlayerInVR(b:ent(a.ed)), false)
	eq(w.sv.env.hook.Run("AllowPlayerPickup", sp), nil) eq(sp:HasWeapon("weapon_vrmod_empty"), false)
	near(sp:GetViewOffset(), V(0, 0, 64), 1e-6)
	near(b.env.vrmod.GetHMDPos(b:ent(a.ed)), V(), 0) near(w.sv.env.vrmod.GetHMDPos(sp), V(), 0)
	H.startVR(a) eq(b.env.vrmod.IsPlayerInVR(b:ent(a.ed)), true, "second start")
	near(w.sv.env.vrmod.GetHMDPos(sp).z, 66, 0.1)
end)

test("empty hands: those of another addon are used, never a second pair, and they are not taken away", function(t)
	local w = t:world() local a = H.players(w, "alice") local sp, env = w.sv:ent(a.ed), w.sv.env
	local function mark() for _, r in ipairs { w.sv, a } do r:ent(a.ed):GetWeapon("none").EmptyHands = true end end
	local function own() return sp:HasWeapon("weapon_vrmod_empty") end
	sp:Give("weapon_pistol") sp:Give("none") mark() sp:SelectWeapon("weapon_pistol")
	H.startVR(a) H.settle(w) local s = a.env.vrmod.state.session
	eq(own(), false) eq(sp:GetActiveWeapon():GetClass(), "none") eq(a.env.vrmod.UsingEmptyHands(), true) eq(env.vrmod.UsingEmptyHands(sp), true) eq(s.viewModel, nil, "its model is not shown")
	sp:SelectWeapon("weapon_pistol") H.settle(w) ok(s.viewModel ~= nil) eq(a.env.vrmod.UsingEmptyHands(), false)
	eq(a.env.vrmod.GetEmptyHands():GetClass(), "none")
	do local pistol = sp:GetWeapon("weapon_pistol") pistol.VRHandsOnly = true sp:SelectWeapon("none") H.settle(w) sp:SelectWeapon("weapon_pistol") H.settle(w)
		eq(s.viewModel, nil, "only the hands") eq(a.env.vrmod.UsingEmptyHands(), false) pistol.VRHandsOnly = nil end
	-- the fingers are free with them, a weapon holds them
	local function bend(curl)
		for i = 1, 5 do a.vr.input.skeleton_righthand.fingerCurls[i] = curl end H.settle(w)
		local hp, ha = H.bone(a, a.ed, "rhand") local fp, fa = H.bone(a, a.ed, "rfinger")
		return ({ a.env.WorldToLocal(fp, fa, hp, ha) })[2]
	end
	sp:SelectWeapon("none") H.settle(w) local open, closed = bend(0), bend(1) far(open, closed, 40, "fingers don't move")
	sp:StripWeapon("none") sp:Give("weapon_vrmod_empty") sp:SelectWeapon("weapon_vrmod_empty") near(bend(0), open, 0.5, "as with the own hands") near(bend(1), closed, 0.5) sp:StripWeapon("weapon_vrmod_empty")
	sp:Give("none") mark() sp:SelectWeapon("weapon_pistol") H.settle(w)
	H.stopVR(a) H.settle(w) eq(sp:HasWeapon("none"), true, "stays after vr") eq(own(), false)
	-- in the hand already when vr starts
	sp:SelectWeapon("none") H.startVR(a) H.settle(w) eq(s.viewModel, nil) eq(own(), false)
	-- they go and the own ones come, and the other way around
	sp:StripWeapon("none") w:kill(a.ed) w:spawn(a.ed) H.settle(w) eq(own(), true, "own hands without others") sp:SelectWeapon("weapon_vrmod_empty")
	local other = sp:Give("none") mark() env.hook.Run("WeaponEquip", other, sp) w:step(5) eq(own(), false, "only one pair") eq(sp:GetActiveWeapon():GetClass(), "none")
	-- not marked: a weapon like any other. The hook decides over the mark
	env.hook.Add("VRMod_IsEmptyHands", "t", function(weapon) if weapon:GetClass() == "none" then return false end end)
	eq(env.vrmod.IsEmptyHands(other), false) env.hook.Remove("VRMod_IsEmptyHands", "t") eq(env.vrmod.IsEmptyHands(other), true) other.EmptyHands = nil eq(env.vrmod.IsEmptyHands(other), false)
end)

test("death and respawn: VR stops for viewers and resumes", function(t)
	local w = t:world()
	local a, b = H.players(w, "alice", "bob")
	H.startVR(a) H.settle(w)
	w:kill(a.ed) w:step(20)
	eq(b.env.vrmod.IsPlayerInVR(b:ent(a.ed)), false, "viewer, dead") eq(w.sv.env.vrmod.IsPlayerInVR(w.sv:ent(a.ed)), true, "server, dead")
	w:spawn(a.ed) H.settle(w)
	eq(b.env.vrmod.IsPlayerInVR(b:ent(a.ed)), true) eq(a.env.vrmod.IsPlayerInVR(), true)
	near(b.env.vrmod.GetHMDPos(b:ent(a.ed)), (H.devicePos(a, "hmd")), 0.15)
	near(H.bone(b, a.ed, "rhand"), (a.env.vrmod.GetRightHandPos()), 0.3, "right hand after respawn")
	eq(w.sv:ent(a.ed):HasWeapon("weapon_vrmod_empty"), true)
	w:kill(a.ed) H.stopVR(a) w:spawn(a.ed) w:step(20)
	eq(b.env.vrmod.IsPlayerInVR(b:ent(a.ed)), false, "exit while dead") eq(w.sv.env.vrmod.IsPlayerInVR(w.sv:ent(a.ed)), false)
end)

for _, first in ipairs { false, true } do
	test("disconnect: " .. (first and "entity gone before" or "entity gone after") .. " the exit message", function(t)
		local w = t:world()
		local a, b = H.players(w, "alice", "bob")
		local before = H.snapshot(b)
		H.startVR(a) H.settle(w)
		local id, exits = a.ed.steamid, {}
		b.env.hook.Add("VRMod_Exit", "t", function(p, s) exits[#exits + 1] = s or false end)
		w:disconnect(a.ed, first) w:step(10)
		b.env.hook.Remove("VRMod_Exit", "t")
		eq(#exits, 1, "exit hooks on the viewer") eq(exits[1], id)
		H.noLeak(before, b)
		-- a different player in the same slot, and the same SteamID in a new entity, are not in VR
		local c = w:connect("carol") eq(c.ed.index, a.ed.index, "slot reuse") w:step(150)
		eq(w.sv.env.vrmod.IsPlayerInVR(w.sv:ent(c.ed)), false) eq(b.env.vrmod.IsPlayerInVR(b:ent(c.ed)), false)
		local a2 = w:connect("alice", { steamid = id }) w:step(150)
		eq(w.sv.env.vrmod.IsPlayerInVR(w.sv:ent(a2.ed)), false) eq(b.env.vrmod.IsPlayerInVR(b:ent(a2.ed)), false)
		H.startVR(a2) H.settle(w)
		near(b.env.vrmod.GetHMDPos(b:ent(a2.ed)), (H.devicePos(a2, "hmd")), 0.15, "reconnected player")
	end)
end

test("late joiner sees players already in VR", function(t)
	local w = t:world()
	local a = H.players(w, "alice")
	H.startVR(a, nil, { vrmod_althead = 1 })
	local b = w:connect("bob", { pos = V(200, 0, 0) })
	w:step(60)
	eq(b.env.vrmod.IsPlayerInVR(b:ent(a.ed)), false, "before the request")
	w:step(150)
	eq(b.env.vrmod.IsPlayerInVR(b:ent(a.ed)), true)
	near(b.env.vrmod.GetHMDPos(b:ent(a.ed)), (H.devicePos(a, "hmd")), 0.15)
	near(H.bone(b, a.ed, "rhand"), (a.env.vrmod.GetRightHandPos()), 0.3)
end)

test("a player who is still loading gets the join only once, after asking for it", function(t)
	local w = t:world()
	local a = H.players(w, "alice")
	local b = w:connect("bob", { pos = V(200, 0, 0) }) w:step(5)
	local starts = 0
	b.env.hook.Add("VRMod_Start", "t", function() starts = starts + 1 end)
	H.startVR(a)
	eq(starts, 0, "joins before the request") eq(b.env.vrmod.IsPlayerInVR(b:ent(a.ed)), false)
	w:step(200) eq(starts, 1, "joins after the request") eq(b.env.vrmod.IsPlayerInVR(b:ent(a.ed)), true)
end)

test("single player", function(t)
	local w = t:world { singleplayer = true }
	local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	eq(a.env.vrmod.IsPlayerInVR(), true) near(w.sv.env.vrmod.GetHMDPos(w.sv:ent(a.ed)), (H.devicePos(a, "hmd")), 0.15)
	H.stopVR(a)
	eq(a.env.vrmod.IsPlayerInVR(), false) eq(w.sv.env.vrmod.IsPlayerInVR(w.sv:ent(a.ed)), false)
end)

test("no state left behind after exit (client, viewer, server)", function(t)
	local w = t:world()
	local a, b = H.players(w, "alice", "bob")
	-- the first cycle may install one-time hooks; the second must add nothing
	H.startVR(a) H.stopVR(a) w:step(20)
	local sa, sb, ss = H.snapshot(a), H.snapshot(b), H.snapshot(w.sv)
	H.startVR(a, H.motion(false, 40, 0)) H.settle(w, 100) H.stopVR(a) w:step(20)
	H.noLeak(sa, a) H.noLeak(sb, b) H.noLeak(ss, w.sv)
	near(b:ent(a.ed):GetPos(), a.ed.pos, 1e-6, "viewer's copy of the player position")
end)

test("first start and exit leaves nothing behind", function(t)
	local w = t:world()
	local a, b = H.players(w, "alice", "bob")
	local sa, sb = H.snapshot(a), H.snapshot(b)
	H.startVR(a) H.settle(w) H.stopVR(a) w:step(20)
	H.noLeak(sa, a) H.noLeak(sb, b)
end)

test("vehicles: enter, drive and leave", function(t)
	local w = t:world()
	local a, b = H.players(w, "alice", "bob")
	H.startVR(a) H.settle(w)
	local events = {}
	for _, n in ipairs { "VRMod_EnterVehicle", "VRMod_ExitVehicle" } do a.env.hook.Add(n, "t", function() events[#events + 1] = n end) end
	local veh = w:addEdict { class = "prop_vehicle_prisoner_pod", vehicle = true, model = "models/nova/airboat_seat.mdl", pos = V(0, 0, 10), ang = A(0, 90, 0) }
	a.ed.pos = V(0, 0, 10)
	w:enterVehicle(a.ed, veh) H.settle(w)
	near(b.env.vrmod.GetHMDPos(b:ent(a.ed)), (a.env.vrmod.GetHMDPos()), 0.15, "viewer in vehicle")
	near(w.sv.env.vrmod.GetLeftHandPos(w.sv:ent(a.ed)), (a.env.vrmod.GetLeftHandPos()), 0.15, "server in vehicle")
	near(H.bone(b, a.ed, "rhand"), (a.env.vrmod.GetRightHandPos()), 0.3, "seated right hand")
	w:leaveVehicle(a.ed) H.settle(w)
	eq(table.concat(events, " "), "VRMod_EnterVehicle VRMod_ExitVehicle")
	near(b.env.vrmod.GetHMDPos(b:ent(a.ed)), (a.env.vrmod.GetHMDPos()), 0.15, "viewer on foot")
end)

test("weapon switch: view model drives the right hand", function(t)
	local w = t:world()
	local a, b = H.players(w, "alice", "bob")
	H.startVR(a) H.settle(w)
	local ply = w.sv:ent(a.ed)
	ply:Give("weapon_pistol") ply:SelectWeapon("weapon_pistol") H.settle(w)
	eq(a.env.vrmod.UsingEmptyHands(), false)
	near(a.env.vrmod.GetRightHandPos(), H.devicePos(a, "pose_righthand"), 12, "right hand stays at the controller")
	ply:SelectWeapon("weapon_vrmod_empty") H.settle(w)
	eq(a.env.vrmod.UsingEmptyHands(), true)
end)
