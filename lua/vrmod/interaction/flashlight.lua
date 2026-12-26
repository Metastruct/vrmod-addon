
if CLIENT then

	local session = vrmod.state.session

	local convars, convarValues = vrmod.AddCallbackedConvar("vrmod_flashlight_attachment", nil, "0", nil, nil, 0, 2, function(val) return math.floor(tonumber(val) or 0) end)
	
	local attachments = {
		"pose_righthand",
		"pose_lefthand",
		"hmd",
	}

	local flashlight = nil

	--ply:FlashlightIsOn() is always false in vr
	function session.IsFlashlightOn()
		return flashlight ~= nil
	end

	net.Receive("vrmod_flashlight",function()
		local enabled = net.ReadBool()
		if not flashlight and enabled then
			surface.PlaySound("items/flashlight1.wav")
			flashlight = ProjectedTexture()
			flashlight:SetTexture( "effects/flashlight001" )
			flashlight:SetFOV(GetConVar("r_flashlightfov"):GetFloat())
			flashlight:SetFarZ(GetConVar("r_flashlightfar"):GetFloat())
			hook.Add("VRMod_PreRender","flashlight",function()
				if not session.threePoints then return end
				local pos = session.tracking[attachments[convarValues.vrmod_flashlight_attachment+1]].pos
				local ang = session.tracking[attachments[convarValues.vrmod_flashlight_attachment+1]].ang
				if convarValues.vrmod_flashlight_attachment == 0 and session.viewModelMuzzle then
					pos = session.viewModelMuzzle.Pos
					if not (session.currentvmi and session.currentvmi.wrongMuzzleAng) then
						ang = session.viewModelMuzzle.Ang
					end
				end
				flashlight:SetPos(pos + ang:Forward()*10)
				flashlight:SetAngles(ang)
				flashlight:Update()
			end)
		elseif flashlight then
			surface.PlaySound("items/flashlight1.wav")
			hook.Remove("VRMod_PreRender","flashlight")
			flashlight:Remove()
			flashlight = nil
		end
	end)
	
	hook.Add("VRMod_Exit","flashlight",function(ply, steamid)
		if ply == LocalPlayer() and flashlight then
			hook.Remove("VRMod_PreRender","flashlight")
			flashlight:Remove()
			flashlight = nil
		end
	end)

elseif SERVER then
	local players = vrmod.state.players

	util.AddNetworkString("vrmod_flashlight")

	local skip = false
	hook.Add("PlayerSwitchFlashlight","vrmod_flashlight",function(ply, enabled)
		if skip then return end
		if players[ply] then
			skip = true
			local res = hook.Run("PlayerSwitchFlashlight",ply,enabled)
			skip = false
			if res == false then return end
			net.Start("vrmod_flashlight")
			net.WriteBool(ply.m_bFlashlight ~= false and enabled)
			net.Send(ply)
			if enabled then
				return false --don't turn on the default flashlight cus we're using a custom one for vr
			end
		end
	end)

end