--[[

	Whether somebody has the SteamVR menu open in front of the game. SteamVR keeps the buttons to itself meanwhile, so
	it is much like being away.

	vrmod.IsPlayerInOverlay(ply)			client and server. Only the last state counts: it is sent at most once a second,
											but always arrives in the end
	hook VRMod_OverlayChanged(ply, open)	client: the local player, at once. Server: every player

--]]

local interval = 1 --seconds between two changes over the network
local key = "vrmod_in_overlay"

function vrmod.IsPlayerInOverlay(ply)
	return IsValid(ply) and ply:GetNWBool(key, false)
end

--calls send(value) at most once in the interval, the last value always gets through
local function Limiter(send)
	local sent, wanted, nextTime = false, false, 0
	local limiter = {}
	function limiter.Set(value)
		wanted = value
	end
	function limiter.Update(now)
		if wanted == sent or now < nextTime then return end
		sent, nextTime = wanted, now + interval
		send(sent)
	end
	return limiter
end

if SERVER then
	util.AddNetworkString("vrmod_overlay")
	local limiters = {}

	net.Receive("vrmod_overlay", function(len, ply)
		local open = net.ReadBool()
		if not limiters[ply] then
			if not open then return end
			limiters[ply] = Limiter(function(value)
				ply:SetNWBool(key, value)
				hook.Run("VRMod_OverlayChanged", ply, value)
			end)
		end
		limiters[ply].Set(open)
		limiters[ply].Update(RealTime())
	end)

	hook.Add("Think", "vrmod_overlay", function()
		if not next(limiters) then return end
		for ply,limiter in pairs(limiters) do
			if IsValid(ply) then
				limiter.Update(RealTime())
			else
				limiters[ply] = nil
			end
		end
	end)

	return
end

local session = vrmod.state.session

--Walking and flying go on the way they did when the menu was opened, until it is closed. The head still steers.
local _, settings = vrmod.AddCallbackedConvar("vrmod_overlay_move", nil, "1", nil, nil, nil, nil, tobool)

local open, heldStick = false, nil
local limiter = Limiter(function(value)
	net.Start("vrmod_overlay")
	net.WriteBool(value)
	net.SendToServer()
end)

--the walking stick, or how it was held when the SteamVR menu was opened
function session.GetWalkStick()
	return heldStick or session.input.vector2_walkdirection
end

--of the local player, without the delay of the network
function session.IsOverlayOpen()
	return open
end

local function SetOpen(value)
	if value == open then return end
	open = value
	--SteamVR keeps the sticks to itself while its menu is open. It takes them a moment after the menu is there, so this
	--is still how the stick was pushed when the menu was opened
	local stick = session.input and session.input.vector2_walkdirection
	heldStick = open and settings.vrmod_overlay_move and stick and not session.IsPhysgunRotating() and Vector(stick.x, stick.y, 0) or nil
	limiter.Set(open)
	hook.Run("VRMod_OverlayChanged", LocalPlayer(), open)
end

hook.Add("Think", "vrmod_overlay", function()
	local now = RealTime()
	if session.active then
		if VRMOD_IsDashboardVisible then
			SetOpen(VRMOD_IsDashboardVisible())
		elseif VRMOD_ShouldApplicationPause then --older modules
			SetOpen(VRMOD_ShouldApplicationPause())
		end
	else
		SetOpen(false)
	end
	limiter.Update(now)
end)
