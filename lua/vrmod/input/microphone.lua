if SERVER then return end

--The microphone is a switch in vr, like in VRChat: one press turns it on, the next one off.
--
--	vrmod.IsMicrophoneOn()
--	vrmod.SetMicrophone(on)
--	hook VRMod_Microphone(on)	after it changed
--
--The player has to allow the microphone once per server. The game asks for that in the main menu, which can not be
--answered in vr and blocks the controls. So the first press only says so, and two fast presses open the question.
--
--	vrmod_microphone_confirm 0				opens it at the first press
--	hook VRMod_MicrophoneNotAllowed()	return true to do something else

local session = vrmod.state.session

local _, convarValues = vrmod.AddCallbackedConvar("vrmod_microphone_confirm", "microphoneConfirm", "1", nil, nil, nil, nil, tobool)

local on = false
local message, messageUntil = nil, 0
local noticeTime, doubleTime = 6, 0.5
local noticeUntil, lastRequest = 0, nil
local iconOn, iconOff = Material("icon32/unmuted.png"), Material("icon32/muted.png")

local function Changed(new, text, time)
	message, messageUntil = text, RealTime() + (time or 2)
	if on == new then return end
	on = new
	hook.Run("VRMod_Microphone", on)
end

function vrmod.IsMicrophoneOn()
	return on
end

--the notice that two fast presses open the question
function session.IsMicrophoneNoticeOpen()
	return RealTime() < noticeUntil
end

function session.CloseMicrophoneNotice()
	if not session.IsMicrophoneNoticeOpen() then return end
	noticeUntil, lastRequest, messageUntil = 0, nil, 0
end

--Opens the question of the game. If the answer is yes the game turns the microphone on by itself, so follow that.
function session.AskForMicrophone()
	noticeUntil, lastRequest = 0, nil
	timer.Remove("vrmod_voice") --the desktop menu waits for the same answer, to turn it off again
	permissions.EnableVoiceChat(true)
	Changed(false, "Answer the question on the desktop", 10)
	local opened, closed = false, 0 --closed: for how many checks there was no main menu
	timer.Create("vrmod_microphone_question", 0.25, 0, function()
		if permissions.IsGranted("voicerecord") then
			timer.Remove("vrmod_microphone_question")
			if session.active then
				vrmod.SetMicrophone(closed <= 12) --allowed for something else, much later: off
			else
				permissions.EnableVoiceChat(false)
			end
			return
		end
		if gui.IsGameUIVisible() then
			opened, closed = true, 0
			return
		end
		closed = closed + 1
		if closed == 4 and not opened and session.active then --the game remembers a no until it is restarted
			Changed(false, "The game did not ask, the microphone\nwas probably refused on this server before", 6)
		end
		--the question can still be there when the main menu is opened again, so keep looking while in vr
		if closed > 12 and not session.active then
			timer.Remove("vrmod_microphone_question")
		end
	end)
end

local function NotAllowed()
	surface.PlaySound("buttons/button10.wav")
	if hook.Run("VRMod_MicrophoneNotAllowed") == true then return end
	local now = RealTime()
	if not convarValues.microphoneConfirm or session.IsMicrophoneNoticeOpen() and lastRequest and now - lastRequest < doubleTime then
		session.AskForMicrophone()
		return
	end
	lastRequest = session.IsMicrophoneNoticeOpen() and now or nil --the press that opened the notice does not count
	noticeUntil = now + noticeTime
	Changed(false, "The microphone is not allowed on this server yet\nPress twice quickly to allow it on the desktop", noticeTime)
end

function vrmod.SetMicrophone(enable)
	enable = tobool(enable)
	if enable and permissions and permissions.IsGranted and not permissions.IsGranted("voicerecord") then
		NotAllowed()
		return
	end
	noticeUntil, lastRequest = 0, nil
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
			for i,line in ipairs(string.Explode("\n", message)) do
				draw.SimpleTextOutlined(line, "vrmod_Trebuchet24", 40, 16 + (i-1)*26, Color(255,255,255), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER, 1, Color(0,0,0))
			end
		end
	cam.End3D2D()
	cam.IgnoreZ(false)
end)

hook.Add("VRMod_Exit","vrmod_microphone",function(ply)
	if ply == LocalPlayer() and not session.active and on then
		vrmod.SetMicrophone(false)
	end
end)
