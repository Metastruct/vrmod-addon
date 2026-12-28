-- Reference poses with ValveBiped names and axis conventions (not real model data).
local G = require("gmath")
local V, A = G.Vector, G.Angle
local M = { models = {} }

-- basis from two axes: x along the bone, y as given, z = x cross y
local function basis(pos, x, y)
	local m = G.Matrix()
	x = x:GetNormalized()
	y = (y - x * x:Dot(y)):GetNormalized()
	m:SetForward(x) m:SetRight(-y) m:SetUp(x:Cross(y)) m:SetTranslation(pos)
	return m
end

local F, L, U = V(1, 0, 0), V(0, 1, 0), V(0, 0, 1)

local function build(opt)
	local bones, index = {}, {}
	local function add(name, parent, m)
		name = "ValveBiped.Bip01_" .. name
		if opt.skip and opt.skip[name] then return end
		local p = parent and index["ValveBiped.Bip01_" .. parent] or -1
		local i = #bones + 1
		bones[i] = { name = name, parent = p, abs = m }
		index[name] = i - 1
	end
	add("Pelvis", nil, basis(V(0, 0, 38), L, U))
	add("Spine", "Pelvis", basis(V(-1, 0, 41), U, F))
	add("Spine1", "Spine", basis(V(-1, 0, 45), U, F))
	add("Spine2", "Spine1", basis(V(-1, 0, 49), U, F))
	add("Spine4", "Spine2", basis(V(-1, 0, 57), U, F))
	add("Neck1", "Spine4", basis(V(-1, 0, 61), U, F))
	add("Head1", "Neck1", basis(V(0, 0, 65), U + F * 0.17, -F))
	if opt.ears then
		add("Ear", "Head1", basis(V(0, 5, 72), U, F))
		add("EarTip", "Ear", basis(V(0, 7, 78), U, F))
	end
	for _, s in ipairs { { "L", 1 }, { "R", -1 } } do
		local n, side = s[1], L * s[2]
		local arm = (side - U * 0.8):GetNormalized()
		local clav = V(0, 0, 59) + side * 1.5
		local shoulder = clav + (side - U * 0.1):GetNormalized() * 5.5
		local elbow = shoulder + arm * 11.7
		local hand = elbow + arm * 11.5
		add(n .. "_Clavicle", "Spine4", basis(clav, side - U * 0.1, U))
		add(n .. "_UpperArm", n .. "_Clavicle", basis(shoulder, arm, U))
		add(n .. "_Forearm", n .. "_UpperArm", basis(elbow, arm, U))
		-- the hand frame is rolled 90 degrees: y points to the thumb side
		add(n .. "_Hand", n .. "_Forearm", basis(hand, arm, F * s[2]))
		if opt.wrist then
			add(n .. "_Wrist", n .. "_Forearm", basis(hand - arm * 1, arm, U))
			add(n .. "_Ulna", n .. "_Forearm", basis(hand - arm * 5, arm, U))
		end
		for f = 0, 4 do
			local base = hand + arm * 3 + F * (1.5 - f * 0.8)
			add(n .. "_Finger" .. f, n .. "_Hand", basis(base, arm, F * s[2]))
			add(n .. "_Finger" .. f .. "1", n .. "_Finger" .. f, basis(base + arm * 1.5, arm, F * s[2]))
			add(n .. "_Finger" .. f .. "2", n .. "_Finger" .. f .. "1", basis(base + arm * 2.5, arm, F * s[2]))
		end
	end
	for _, s in ipairs { { "L", 1 }, { "R", -1 } } do
		local n, side = s[1], L * s[2]
		local hip = V(0, 0, 37) + side * 3.7
		add(n .. "_Thigh", "Pelvis", basis(hip, -U, F))
		add(n .. "_Calf", n .. "_Thigh", basis(hip - U * 17.8, -U, F))
		add(n .. "_Foot", n .. "_Calf", basis(hip - U * 34.3, F * 0.8 - U * 0.6, U))
		add(n .. "_Toe0", n .. "_Foot", basis(hip - U * 36.5 + F * 4, F, U))
	end
	for _, b in ipairs(bones) do
		local p = bones[b.parent + 1]
		b.rel = p and G.mul(p.abs:GetInverseTR(), b.abs) or b.abs
	end
	return { bones = bones, index = index }
end

M.models["models/player/group01/male_01.mdl"] = build { wrist = true }
M.models["models/player/kleiner.mdl"] = build {}
M.models["models/player/ears.mdl"] = build { ears = true }
M.models["models/player/vr_hands.mdl"] = build {}
M.models["models/weapons/c_arms.mdl"] = build {}
M.models["models/weapons/c_pistol.mdl"] = build {}
M.models["models/player/no_clavicle.mdl"] = build { skip = { ["ValveBiped.Bip01_L_Clavicle"] = true, ["ValveBiped.Bip01_R_Clavicle"] = true } }
M.models["models/player/no_calf.mdl"] = build { skip = { ["ValveBiped.Bip01_L_Calf"] = true } }
return M
