if SERVER then return end

--The microphone is a switch in vr, like in VRChat: one press turns it on, the next one off.
--
--	vrmod.IsMicrophoneOn()
--	vrmod.SetMicrophone(on)
--	hook VRMod_Microphone(on)	after it changed

local session = vrmod.state.session

local on = false
local message, messageUntil = nil, 0
local iconOn, iconOff = Material("icon32/unmuted.png"), Material("icon32/muted.png")

local function Changed(new, text)
	message, messageUntil = text, RealTime() + 2
	if on == new then return end
	on = new
	hook.Run("VRMod_Microphone", on)
end

function vrmod.IsMicrophoneOn()
	return on
end

function vrmod.SetMicrophone(enable)
	enable = tobool(enable)
	if enable and permissions and permissions.IsGranted and not permissions.IsGranted("voicerecord") then
		--the game now asks on the desktop, which can not be answered in vr
		permissions.EnableVoiceChat(true)
		surface.PlaySound("buttons/button10.wav")
		Changed(false, "Allow the microphone on the desktop first")
		return
	end
	if permissions and permissions.EnableVoiceChat then
		permissions.EnableVoiceChat(enable)
	else
		LocalPlayer():ConCommand(enable and "+voicerecord" or "-voicerecord")
	end
	surface.PlaySound(enable and "buttons/button17.wav" or "buttons/button18.wav")
	Changed(enable, enable and "Microphone on" or "Microphone off")
end

--the icon at the lower left of the view: while the microphone is on, and shortly after every change
hook.Add("PostDrawTranslucentRenderables","vrmod_microphone",function(depth, sky)
	if depth or sky or not session.active then return end
	local showMessage = RealTime() < messageUntil
	if not on and not showMessage then return end
	local hmd = session.tracking.hmd
	if not hmd then return end
	local pos, ang = LocalToWorld(Vector(20,8,-7), Angle(0,-90,90), hmd.pos, hmd.ang)
	cam.IgnoreZ(true)
	cam.Start3D2D(pos, ang, 0.03)
		surface.SetDrawColor(255,255,255,showMessage and 255 or 120)
		surface.SetMaterial(on and iconOn or iconOff)
		surface.DrawTexturedRect(0,0,32,32)
		if showMessage then
			draw.SimpleTextOutlined(message, "vrmod_Trebuchet24", 40, 16, Color(255,255,255), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER, 1, Color(0,0,0))
		end
	cam.End3D2D()
	cam.IgnoreZ(false)
end)

hook.Add("VRMod_Exit","vrmod_microphone",function(ply)
	if ply == LocalPlayer() and not session.active and on then
		vrmod.SetMicrophone(false)
	end
end)
