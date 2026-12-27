if SERVER then return end

local session = vrmod.state.session


local _, convarValues = vrmod.GetConvars()
local seatedOffset, crouchOffset = Vector(), Vector()

--what is added to the tracked height, in units
function session.GetHeightOffset()
	return seatedOffset.z + crouchOffset.z
end

local function updateOffsetHook()
	seatedOffset.z = convarValues.vrmod_seated and convarValues.vrmod_seatedoffset or 0
	if seatedOffset.z == 0 and crouchOffset.z == 0 then
		hook.Remove("VRMod_Tracking","seatedmode")
		return
	end
	hook.Add("VRMod_Tracking","seatedmode",function()
		session.tracking.hmd.pos = session.tracking.hmd.pos + seatedOffset + crouchOffset
		for _,name in ipairs({"pose_lefthand", "pose_righthand"}) do
			local pose = session.tracking[name]
			if not pose.simulatedPos then --a missing controller already follows the head, see core/session.lua
				pose.pos = pose.pos + seatedOffset + crouchOffset
			end
		end
	end)
end

vrmod.AddCallbackedConvar("vrmod_seatedoffset", nil, "0", nil, nil, nil, nil, tonumber, function(val) updateOffsetHook() end)
vrmod.AddCallbackedConvar("vrmod_seated", nil, "0", nil, nil, nil, nil, tobool, function(val) updateOffsetHook() end)

hook.Add("VRMod_Menu","vrmod_n_seated",function(frame)
	frame.SettingsForm:CheckBox("Enable seated offset", "vrmod_seated")
	frame.SettingsForm:ControlHelp("Adjust from height adjustment menu")
end)

hook.Add("VRMod_Start","seatedmode",function(ply)
	if ply ~= LocalPlayer() then return end
	updateOffsetHook()
end)

local crouchTarget = 0
hook.Add("VRMod_Input","crouching",function(action, pressed)
	if action == "boolean_crouch" and pressed then
		crouchTarget = (crouchTarget == 0) and math.min(0,38-(session.tracking.hmd.pos.z-session.origin.z)) or 0 --vrmod default crouch threshold is 40
		local speed = (crouchTarget==0 and 36 or -36)*(1/LocalPlayer():GetDuckSpeed()) --eye pos difference between standing and crouched gmod player is 36 units, this distance is travelled in GetDuckSpeed seconds
		hook.Add("PreRender","vrmod_crouch",function()
			crouchOffset.z = crouchOffset.z + speed*FrameTime()
			if crouchOffset.z > 0 or crouchTarget < 0 and crouchOffset.z < crouchTarget then
				crouchOffset.z = crouchTarget
				hook.Remove("PreRender","vrmod_crouch")
				updateOffsetHook()
			end
		end)
		crouchOffset.z = crouchOffset.z + 0.01
		updateOffsetHook()
	end
end)