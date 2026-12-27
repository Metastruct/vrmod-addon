if SERVER then return end

--[[

	Vibration when a hand gets to something that it can pick up, grabs something or lets go.

	vrmod.GrabFeedback(leftHand, kind, ent)		kind is "reach", "grab" or "release", ent can be nil
	hook VRMod_GrabFeedback(leftHand, kind, ent)	return true to do something else instead

--]]

local _, settings = vrmod.AddCallbackedConvar("vrmod_grab_haptics", nil, "1", nil, nil, nil, nil, tobool)

local feedback = {
	reach = { duration = 0.015, frequency = 200, amplitude = 0.35 },
	grab = { duration = 0.05, frequency = 160, amplitude = 0.8 },
	release = { duration = 0.02, frequency = 100, amplitude = 0.4 },
}

function vrmod.GrabFeedback(leftHand, kind, ent)
	local f = feedback[kind]
	if not f or not vrmod.state.session.active then return end
	if hook.Run("VRMod_GrabFeedback", leftHand, kind, ent) == true then return end
	if (kind == "reach" or settings.vrmod_grab_haptics) and VRMOD_TriggerHaptic then
		VRMOD_TriggerHaptic(leftHand and "vibration_left" or "vibration_right", 0, f.duration, f.frequency, f.amplitude)
	end
end
