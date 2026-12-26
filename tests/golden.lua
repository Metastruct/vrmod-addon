-- Golden comparison: the same seeded input is played on two addon trees and every number
-- that a player or addon could see is compared. Used through run.lua --reference.
-- If the numbers differ, the comparison is repeated with INTENDED applied to the reference
-- in memory, so a deliberate behaviour change is named instead of hidden by a tolerance.
local H = require("harness")
local G, V, A = H.G, H.V, H.A
local M = { scenarios = {} }
local TOL = 1e-6

-- The original truncates the body yaw twice (client and relay) and sends negative yaw wrongly.
local INTENDED = {
	why = "body yaw is normalised and rounded before it is sent",
	["vrmod/vrmod_network.lua"] = { "net.WriteUInt(frame.characterYaw*0.35,7)", "net.WriteUInt(math.floor(tmp*0.35+0.5),7)" },
}

local function recorder()
	local r = { keys = {}, vals = {} }
	function r.add(key, v)
		r.keys[#r.keys + 1] = key
		r.vals[#r.vals + 1] = v == nil and "nil" or v
	end
	return r
end

local function sample(w, r, tag)
	for _, c in ipairs(w.realms) do
		if not c.closed then
			local v = c.env.vrmod
			for _, e in ipairs(c.env.player.GetAll()) do
				local ed = H.W.D[e].ed
				local k = tag .. " " .. c.name .. " sees " .. ed.name .. " "
				r.add(k .. "inVR", v.IsPlayerInVR(e))
				for _, n in ipairs { "HMD", "LeftHand", "RightHand" } do
					local p, a = v["Get" .. n .. "Pose"](e)
					r.add(k .. n .. "Pos", V(p)) r.add(k .. n .. "Ang", A(a))
				end
				if c ~= w.sv then
					local d = H.W.D[e]
					for i = 0, d.drawn and #d.drawn or -1 do r.add(k .. "bone " .. e:GetBoneName(i), d.drawn[i]) end
					r.add(k .. "drawnPos", d.drawnPos and V(d.drawnPos)) r.add(k .. "pos", e:GetPos())
					r.add(k .. "act", (c.env.hook.Run("CalcMainActivity", e, V(100, 0, 0))))
				end
				if c == w.sv then r.add(k .. "viewOffset", e:GetViewOffset()) r.add(k .. "currentViewOffset", e:GetCurrentViewOffset()) end
			end
			for _, e in ipairs(c.env.ents.FindByClass("prop_physics")) do
				local d = H.W.D[e]
				r.add(tag .. " " .. c.name .. " prop", d.drawnPos and V(d.drawnPos) or V(d.ed.pos)) r.add(tag .. " " .. c.name .. " prop ang", d.drawnAng and A(d.drawnAng) or A(d.ed.ang))
			end
			if c.vr then local o, oa = v.GetOrigin() r.add(tag .. " " .. c.name .. " origin", V(o)) r.add(tag .. " " .. c.name .. " origin ang", A(oa)) end
		end
	end
end

local function scenario(name, fn) M.scenarios[#M.scenarios + 1] = { name = name, fn = fn } end

local function moving(w, r, tag, n) for i = 1, n do w:step(5) sample(w, r, tag .. i) end end

scenario("three-point tracking, weapons and pickups", function(t, r)
	local w = t:world()
	local a, b, c = H.players(w, "alice", "bob", "carol")
	H.startVR(a, H.motion(false, 70, 0)) H.startVR(c, H.motion(false, 110, 1.7), { vrmod_althead = 1 })
	moving(w, r, "move", 40)
	H.pose(a, H.stance(false, 70)) H.settle(w)
	w:prop(H.handPos(a, "right"))
	H.press(a, "boolean_right_pickup", true) H.pose(a, H.motion(false, 70, 0.4)) moving(w, r, "hold", 20)
	H.press(a, "boolean_right_pickup", false) moving(w, r, "drop", 4)
	local p = w.sv:ent(a.ed) p:Give("weapon_pistol") p:SelectWeapon("weapon_pistol") moving(w, r, "weapon", 10)
	p:SelectWeapon("weapon_vrmod_empty") moving(w, r, "empty", 6)
	w:kill(c.ed) moving(w, r, "dead", 4) w:spawn(c.ed) moving(w, r, "respawn", 12)
	H.stopVR(a) moving(w, r, "exit", 4)
end)

scenario("six-point full body, toggled, seated and side by side with standard IK", function(t, r)
	local w = t:world()
	local a = w:connect("alice") local b, c = w:connect("bob", { pos = V(100, 0, 0) }), w:connect("carol", { pos = V(200, 0, 0), model = "models/player/kleiner.mdl" }) w:step(150)
	H.startVR(a, H.stance(true, 60)) H.startVR(c, H.motion(true, 90, 2)) H.settle(w, 120)
	H.calibrate(a) H.pose(a, H.motion(true, 60, 0.3)) moving(w, r, "fbt", 40)
	H.press(a, "boolean_walk", true) moving(w, r, "walk", 12) H.press(a, "boolean_walk", false) moving(w, r, "fbt again", 12)
	local veh = w:addEdict { class = "prop_vehicle_prisoner_pod", vehicle = true, model = "models/nova/airboat_seat.mdl", pos = V(5, 5, 0), ang = A(0, 45, 0) }
	a.ed.pos = V(5, 5, 0) w:enterVehicle(a.ed, veh) moving(w, r, "seated", 12) w:leaveVehicle(a.ed) moving(w, r, "left seat", 12)
	H.stopVR(a) moving(w, r, "exit", 4)
end)

local function play(s, path, patches)
	local t = H.context(path, patches)
	local r = recorder()
	s.fn(t, r)
	t:noErrors("on " .. path)
	local wire = {}
	for _, w in ipairs(t.worlds) do for k in pairs(w.wire) do wire[k] = true end end
	return r, wire
end

local function difference(a, b)
	if type(a) ~= type(b) then return math.huge end
	if type(a) == "number" then return a ~= a and b ~= b and 0 or math.abs(a - b) end
	if G.isvector(a) then return math.max(difference(a.x, b.x), difference(a.y, b.y), difference(a.z, b.z)) end
	if G.isangle(a) then a, b = G.matrix(nil, a), G.matrix(nil, b) end -- the same rotation can have different angles
	if G.ismatrix(a) then local d = 0 for i = 1, 12 do d = math.max(d, difference(a[i], b[i])) end return d end
	return a == b and 0 or math.huge
end

local function differ(r1, r2)
	if #r1.keys ~= #r2.keys then return ("%d samples in the reference, %d here"):format(#r1.keys, #r2.keys) end
	local worst, bad, lines = 0, 0, {}
	local function show(v) return G.ismatrix(v) and H.say(v:GetTranslation()) .. " " .. H.say(v:GetAngles()) or H.say(v) end
	for i, k in ipairs(r1.keys) do
		if r2.keys[i] ~= k then return "sample order differs at " .. k end
		local d = difference(r1.vals[i], r2.vals[i])
		if d ~= d then d = math.huge end
		if d > worst then worst = d end
		if d > TOL then
			bad = bad + 1
			if bad <= 8 then lines[#lines + 1] = ("%s: reference %s, here %s"):format(k, show(r1.vals[i]), show(r2.vals[i])) end
		end
	end
	if bad > 0 then return ("%d of %d samples differ (worst %g)\n%s"):format(bad, #r1.keys, worst, table.concat(lines, "\n")) end
	return nil, worst
end

function M.compare(s, reference, path)
	local ok, r1, wire1 = pcall(play, s, reference)
	if not ok then return false, "reference: " .. tostring(r1) end
	local ok2, r2, wire2 = pcall(play, s, path)
	if not ok2 then return false, tostring(r2) end
	local err, worst = differ(r1, r2)
	local notes = {}
	if err then
		local ok3, r3 = pcall(play, s, reference, INTENDED)
		if not ok3 then return false, err end
		local err2, worst2 = differ(r3, r2)
		if err2 then
			-- The original converts every bone to angles and back, which loses the roll of bones that point almost
			-- straight up or down. Without that loss both have to be equal.
			local limit = G.gimbalLimit
			G.gimbalLimit = 1e-9
			local ok4, r4 = pcall(play, s, reference, INTENDED)
			local ok5, r5 = pcall(play, s, path)
			G.gimbalLimit = limit
			if not (ok4 and ok5) then return false, err2 end
			local err3, worst3 = differ(r4, r5)
			if err3 then return false, "with the intended change applied to the reference: " .. err2 .. "\nand without gimbal lock: " .. err3 end
			worst2 = worst3
			notes[2] = "equal once angles keep their precision near straight up and down: " .. err2:match("^[^\n]+")
		end
		worst = worst2
		notes[1] = "equal once this intended change is applied to the reference: " .. INTENDED.why
	end
	table.insert(notes, 1, ("%d samples equal, largest difference %.2g"):format(#r1.keys, worst))
	-- message layouts may change on purpose, so this is information, not a failure
	for k in pairs(wire1) do if not wire2[k] then notes[#notes + 1] = "wire format only in the reference: " .. k end end
	for k in pairs(wire2) do if not wire1[k] then notes[#notes + 1] = "wire format only here: " .. k end end
	return true, nil, table.concat(notes, "\n")
end
return M
