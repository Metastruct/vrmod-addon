-- Face and eye tracking (SRanipal) with a fake runtime: it has to reach the other players.
local H = require("harness")
local test, ok, eq, near, V = H.test, H.ok, H.eq, H.near, H.V

test("face and eye tracking: seen by the player and by others, gone after exit", function(t)
	local w = t:world()
	local a, b = H.players(w, "alice", "bob")
	local lip = { jaw_open = 0.5 }
	local function eye() return { gaze_direction = V(0, 0, 1), eye_openness = 1, eye_wide = 0 } end
	local left, right = eye(), eye()
	a.env.VRMOD_SRanipalInit = function() return 0, 0 end
	a.env.VRMOD_SRanipalGetLipData = function() return lip end
	a.env.VRMOD_SRanipalGetEyeData = function() return left, right end
	local json = a.env.util.JSONToTable
	a.env.util.JSONToTable = function(s, ...) if s == "[]" then return { { flex = 2, tab = 1, key = "jaw_open", mul = 1, add = 0 }, { flex = 3, tab = 2, key = "eye_openness", mul = 0.5, add = 0.25 } } end return json(s, ...) end
	H.startVR(a, H.stance(), { vrmod_use_sranipal = 1 }) H.settle(w, 120)
	for _, r in ipairs { a, b } do
		local ply = r:ent(a.ed)
		local setup = ok(ply.vrmod_flexsetup, r.name .. ": no face setup")
		eq(setup.eye, true) eq(setup.lip, true) eq(#setup.flexes, 2)
		near(setup.weights[1], 0.5, 0.001, r.name .. " mouth") near(setup.weights[2], 0.75, 0.001, r.name .. " eye")
		ok(H.W.D[ply].eyeTarget, r.name .. ": no eye target")
	end
	lip.jaw_open = 0.9 w:step(20)
	near(b:ent(a.ed).vrmod_flexsetup.weights[1], 0.9, 0.001, "change seen by others")
	local offered
	for _, v in ipairs(a.env.g_VR.menuItems) do offered = offered or v.name == "Flexbinder" end
	ok(offered, "no Flexbinder in the menu")
	H.stopVR(a)
	for _, r in ipairs { a, b } do eq(r:ent(a.ed).vrmod_flexsetup, nil, r.name .. " after exit") end
end)
