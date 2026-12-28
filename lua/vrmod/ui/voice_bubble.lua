if SERVER then return end

--[[

	A speech bubble for yourself while the microphone is on: small beside the microphone icon in vr, and above your own
	head in mirrors and cameras. The game already shows one above the others. Off by default (vrmod_voicebubble).

	The game only knows how loud you are with "voice_loopback 1". Addons can't set that, so the module does it while the
	microphone is on, and sets it back after that. With older modules use the launch option +voice_loopback 1 or the
	console. It would also play your own voice to you, that is turned down here.
	Without it the one beside the icon is not shown, it would be there all the time. The one above the head stands still.

	hook VRMod_DrawVoiceBubble(ply, level, pos, ang, inView)
			return true to draw it yourself. level: 0 to 1, or nil if it is not known. inView: the one beside the icon,
			otherwise above the head. pos and ang are for cam.Start3D2D

--]]

local session = vrmod.state.session

local _, settings = vrmod.AddCallbackedConvar("vrmod_voicebubble", nil, "0", nil, nil, nil, nil, tobool)

local level, silenced = 0, false
local colBubble, colBar = Color(240,242,247,230), Color(45,125,220)

local function HasLoopback()
	local cvar = GetConVar("voice_loopback")
	return cvar and cvar:GetBool() or false
end

local function Silence(on)
	if silenced == on then return end
	silenced = on
	LocalPlayer():SetVoiceVolumeScale(on and 0 or 1)
end

local oldLoopback = nil --what it was before the module changed it
local loopbackTried = false
local function SetLoopback(on)
	if loopbackTried == on then return end
	loopbackTried = on
	if on then
		if not HasLoopback() and VRMOD_SetVoiceLoopback then
			oldLoopback = VRMOD_SetVoiceLoopback(true)
		end
	elseif oldLoopback ~= nil then
		VRMOD_SetVoiceLoopback(oldLoopback)
		oldLoopback = nil
	end
end

local function IsShown()
	return settings.vrmod_voicebubble and session.active and vrmod.IsMicrophoneOn()
end

hook.Add("VRMod_PreRender","vrmod_voice_bubble",function()
	local shown = IsShown()
	SetLoopback(shown)
	Silence(shown and HasLoopback())
	if not shown then
		level = 0
		return
	end
	local target = math.Clamp(LocalPlayer():VoiceVolume()*2, 0, 1)
	level = level + (target-level)*math.min(RealFrameTime()*(target > level and 25 or 8), 1)
end)

hook.Add("VRMod_Exit","vrmod_voice_bubble",function(ply)
	if ply == LocalPlayer() then
		SetLoopback(false)
		Silence(false)
	end
end)

local function Draw(pos, ang, scale, inView)
	local known = HasLoopback()
	if known and level < 0.02 or not known and inView then return end --not talking, or nobody knows
	if hook.Run("VRMod_DrawVoiceBubble", LocalPlayer(), known and level or nil, pos, ang, inView) == true then return end
	cam.Start3D2D(pos, ang, scale)
		draw.RoundedBox(12, -36, -44, 72, 38, colBubble)
		draw.NoTexture()
		surface.SetDrawColor(colBubble)
		surface.DrawPoly({ {x = -8, y = -6}, {x = 8, y = -6}, {x = -4, y = 6} })
		for i = -2,2 do
			local h = 6
			if known then
				h = h + 22*level*(0.55+0.45*math.sin(RealTime()*14+i*1.7))
			end
			draw.RoundedBox(3, i*12-3, -25-h/2, 6, h, colBar)
		end
	cam.End3D2D()
end

hook.Add("PostDrawTranslucentRenderables","vrmod_voice_bubble",function(depth, sky)
	if depth or sky or not IsShown() then return end
	local hmd = session.tracking.hmd
	if not hmd then return end
	if EyePos() == session.view.origin then
		local pos, ang = LocalToWorld(Vector(20,7.5,-6.8), Angle(0,-90,90), hmd.pos, hmd.ang)
		cam.IgnoreZ(true)
		Draw(pos, ang, 0.018, true)
		cam.IgnoreZ(false)
		return
	end
	local pos = hmd.pos + Vector(0,0,12)
	Draw(pos, Angle(0, (pos-EyePos()):Angle().yaw-90, 90), 0.15, false)
end)
