local session, players = vrmod.state.session, vrmod.state.players

if SERVER then return end


local convars, convarValues = vrmod.AddCallbackedConvar("vrmod_controlleroriented", "controllerOriented", "0", nil, nil, nil, nil, tobool)
--0: noclip flies where the head looks, 1: where the left hand points, 2: where the weapon points, like in older versions
vrmod.AddCallbackedConvar("vrmod_noclip_direction", "noclipDirection", "0", nil, nil, 0, 2, tonumber)
vrmod.AddCallbackedConvar("vrmod_smoothturn", "smoothTurn", "0", nil, nil, nil, nil, tobool)
vrmod.AddCallbackedConvar("vrmod_smoothturnrate", "smoothTurnRate", "180", nil, nil, nil, nil, tonumber)
vrmod.AddCallbackedConvar("vrmod_crouchthreshold", "crouchThreshold", "40", nil, nil, nil, nil, tonumber)

--off: the stick only walks and running needs the sprint button (or auto sprint), like in older versions
vrmod.AddCallbackedConvar("vrmod_analogwalk", "analogWalk", "1", nil, nil, nil, nil, tobool)

--The speed for how far the stick is pushed, 0 to 1: slowly at first, walking speed at a bit more than half, then up to
--running. Worn sticks don't rest at exactly 0 and don't reach 1 any more, so both ends have some room.
local stickRest, stickFull, walkUntil = 0.12, 0.92, 0.6
local running = false --this file moves the player, not the locomotion of another addon

--true if the stick alone goes up to running
function vrmod.IsSpeedFromStick()
	return running and convarValues.analogWalk
end

local function StickAmount(stick)
	return math.Clamp((math.sqrt(stick.x*stick.x + stick.y*stick.y)-stickRest)/(stickFull-stickRest), 0, 1)
end

local function StickSpeed(ply, t, sprint, slow)
	local walk = ply:GetWalkSpeed()
	local run = math.max(ply:GetRunSpeed(), walk)
	if slow then return math.min(ply:GetSlowWalkSpeed(), walk)*t end
	if sprint then return run*t end
	if t < walkUntil then return walk*(t/walkUntil)^1.5 end
	return walk + (run-walk)*(t-walkUntil)/(1-walkUntil)
end

local zeroVec, zeroAng = Vector(), Angle()

--Noclip moves relative to the view angles, and those have to stay on the weapon. The forward, side and up movement
--that add up to vec for these view angles.
local function NoclipMove(vec, viewAngles)
	local yaw = Angle(0, viewAngles.yaw, 0)
	local pitch = math.rad(viewAngles.pitch)
	local forward = vec:Dot(yaw:Forward())/math.max(math.cos(pitch), 0.05) --straight up or down there is no forward
	return forward, vec:Dot(yaw:Right()), vec.z + math.sin(pitch)*forward
end
local upVec = Vector(0,0,1)

--The gamemode runs after the hooks of CreateMove, and some gamemodes set the movement in noclip again from the keys of
--the keyboard (sandbox_modded with cl_noclip_legacy 1). So in vr the movement is set once more after it.
local noclipForward, noclipSide, noclipUp
local wrapped, wrapper, original

local function UnwrapGamemode()
	if wrapped and rawget(wrapped, "CreateMove") == wrapper then
		wrapped.CreateMove = original
	end
	wrapped, wrapper, original = nil, nil, nil
end

local function WrapGamemode()
	UnwrapGamemode()
	local gm = GAMEMODE
	if not gm or not gm.CreateMove then return end
	local inner = gm.CreateMove
	wrapped, original = gm, rawget(gm, "CreateMove")
	wrapper = function(self, cmd, ...)
		local result = inner(self, cmd, ...)
		if noclipForward then
			cmd:SetForwardMove(noclipForward)
			cmd:SetSideMove(noclipSide)
			cmd:SetUpMove(noclipUp)
		end
		return result
	end
	gm.CreateMove = wrapper
end

local function start()
	running = true
	local followVec = zeroVec
	local originVehicleLocalPos, originVehicleLocalAng = zeroVec, zeroAng
	
	vrmod.AddInGameMenuItem("Reset Vehicle View", 3, 1, function()
		originVehicleLocalPos = nil
	end)
	
	hook.Add("PreRender","vrmod_locomotion",function()
		if not session.threePoints then return end
		local ply = LocalPlayer() --not cached, a full update can recreate the entity
		if ply:InVehicle() then
			local v = ply:GetVehicle()
			local attachment = v:GetAttachment(v:LookupAttachment("vehicle_driver_eyes"))
			if not originVehicleLocalPos then
				local originHmdRelV, originHmdRelA = WorldToLocal(session.origin, session.originAngle, session.tracking.hmd.pos, Angle(0,session.tracking.hmd.ang.yaw,0)) --where the origin is relative to the hmd				
				session.origin, session.originAngle = LocalToWorld(originHmdRelV + Vector(7,0,2), originHmdRelA, attachment.Pos, attachment.Ang) --where the origin would be if the attachment was the hmd
				originVehicleLocalPos, originVehicleLocalAng = WorldToLocal( session.origin, session.originAngle, attachment.Pos, attachment.Ang ) --new origin relative to the attachment
			end
			session.origin, session.originAngle = LocalToWorld( originVehicleLocalPos, originVehicleLocalAng, attachment.Pos, attachment.Ang )
			return
		end
		if originVehicleLocalPos then
			originVehicleLocalPos = nil
			session.originAngle = Angle(0, session.originAngle.yaw, 0)
		end
		local plyPos = ply:GetPos()
		local stick = session.input.vector2_smoothturn
		local scrolling = session.IsMenuGrabbed() or (session.menuFocus or session.GetPhysgunTarget()) and math.abs(stick.y) > math.abs(stick.x)
		local turnAmount = scrolling and 0 or convarValues.smoothTurn and -stick.x * convarValues.smoothTurnRate * RealFrameTime() or session.changedInputs.boolean_turnright and -30 or session.changedInputs.boolean_turnleft and 30 or 0
		if turnAmount ~= 0 then
			session.origin = LocalToWorld( session.origin-plyPos, zeroAng, plyPos, Angle(0,turnAmount,0) )
			session.originAngle.yaw = session.originAngle.yaw + turnAmount
		end
		--make the player follow the hmd
		local plyTargetPos = session.tracking.hmd.pos + upVec:Cross(session.tracking.hmd.ang:Right())*-10
		followVec = (ply:GetMoveType() == MOVETYPE_NOCLIP) and zeroVec or Vector( (plyTargetPos.x - plyPos.x) * 8 , (plyPos.y - plyTargetPos.y) * -8,0)
		--teleport view if further than 64 units from target
		if followVec:LengthSqr() > 262144 then 
			local prevOrigin = session.origin
			session.origin = session.origin + (plyPos-plyTargetPos)
			session.origin.z = plyPos.z
			followVec = zeroVec
			return
		end
		local groundEnt = ply:GetGroundEntity()
		local groundVel = IsValid(groundEnt) and groundEnt:GetVelocity() or zeroVec
		originVelocity = ply:GetVelocity() - followVec + groundVel
		originVelocity.z = 0
		if originVelocity:Length() < 15 then
			originVelocity = zeroVec
		end
		session.origin = session.origin + originVelocity*FrameTime()
		session.origin.z = plyPos.z
	end)
	
	hook.Add("CreateMove","vrmod_locomotion",function(cmd)
		noclipForward = nil
		if not session.threePoints then return end
		local ply = LocalPlayer()
		--vehicle behaviour
		if ply:InVehicle() then
			cmd:SetForwardMove(session.menuFocus and 0 or (session.input.vector1_forward-session.input.vector1_reverse)*400) --the triggers click in menus
			cmd:SetSideMove(session.input.vector2_steer.x*400)
			local _,relativeAng = WorldToLocal(Vector(0,0,0),session.tracking.hmd.ang,Vector(0,0,0),ply:GetVehicle():GetAngles())
			cmd:SetViewAngles(relativeAng) --turret aiming
			cmd:SetButtons( bit.bor(cmd:GetButtons(), session.input.boolean_turbo and IN_SPEED or 0, session.input.boolean_handbrake and IN_JUMP or 0) )
			return
		end
		local moveType = ply:GetMoveType()
		local crouching = session.tracking.hmd.pos.z < session.origin.z + convarValues.crouchThreshold
		cmd:SetButtons( bit.bor(cmd:GetButtons(), session.input.boolean_jump and IN_JUMP + IN_DUCK or 0,  session.input.boolean_sprint and IN_SPEED or 0, moveType == MOVETYPE_LADDER and IN_FORWARD or 0, crouching and IN_DUCK or 0 ) )
		--set view angles to viewmodel muzzle angles for engine weapon support, note: movement is relative to view angles
		local viewAngles = session.currentvmi and session.currentvmi.wrongMuzzleAng and session.tracking.pose_righthand.ang or session.viewModelMuzzle and session.viewModelMuzzle.Ang or session.tracking.hmd.ang
		viewAngles = viewAngles:Forward():Angle()
		cmd:SetViewAngles(viewAngles)
		local stick = session.IsPhysgunRotating() and zeroVec or session.input.vector2_walkdirection
		--noclip behaviour
		if moveType == MOVETYPE_NOCLIP then
			originVelocity = ply:GetVelocity()
			--the game takes the walking or running speed as full speed here, and flies faster than that
			local speed, x, y
			local distance = math.sqrt(stick.x*stick.x + stick.y*stick.y)
			if convarValues.analogWalk then
				speed = StickSpeed(ply, StickAmount(stick), session.input.boolean_sprint, session.input.boolean_slowwalk)
				x, y = distance > 0 and stick.x/distance or 0, distance > 0 and stick.y/distance or 0
				if speed > ply:GetWalkSpeed() then
					cmd:SetButtons(bit.bor(cmd:GetButtons(), IN_SPEED))
				end
			else
				speed = ply:GetMaxSpeed()
				x, y = math.abs(stick.x) > 0.5 and stick.x or 0, math.abs(stick.y) > 0.5 and stick.y or 0
			end
			local direction = convarValues.noclipDirection
			local ang = direction == 1 and session.tracking.pose_lefthand.ang or direction == 2 and viewAngles or session.tracking.hmd.ang
			ang = Angle(ang.pitch, ang.yaw, 0)
			local forward, side, up = NoclipMove((ang:Forward()*y + ang:Right()*x)*speed, viewAngles)
			cmd:SetForwardMove(forward)
			cmd:SetSideMove(side)
			cmd:SetUpMove(up)
			noclipForward, noclipSide, noclipUp = forward, side, up
			return
		end
		--
		local stickMove
		if convarValues.analogWalk then
			local distance = math.sqrt(stick.x*stick.x + stick.y*stick.y)
			local speed = StickSpeed(ply, StickAmount(stick), session.input.boolean_sprint, session.input.boolean_slowwalk)
			stickMove = distance > 0 and Vector(stick.y, -stick.x, 0)*(speed/distance) or zeroVec
			--the game only allows more than walking speed with this button
			if speed > ply:GetWalkSpeed() and not crouching then
				cmd:SetButtons(bit.bor(cmd:GetButtons(), IN_SPEED))
			end
		else
			stickMove = Vector(stick.y*math.abs(stick.y), -stick.x*math.abs(stick.x), 0)*ply:GetMaxSpeed()*0.9
			if session.input.boolean_slowwalk then
				cmd:SetButtons(bit.bor(cmd:GetButtons(), IN_WALK))
			end
		end
		local joystickVec = LocalToWorld(stickMove, Angle(0,0,0), Vector(0,0,0), Angle(0, convarValues.controllerOriented and session.tracking.pose_lefthand.ang.yaw or session.tracking.hmd.ang.yaw, 0))
		--
		local walkDirViewAngRelative = WorldToLocal(followVec + joystickVec, zeroAng, zeroVec, Angle(0,viewAngles.yaw,0))
		cmd:SetForwardMove( walkDirViewAngRelative.x )
		cmd:SetSideMove( -walkDirViewAngRelative.y )
	end)
	
	WrapGamemode()
	
	--
	concommand.Add("vrmod_debuglocomotion", function( ply, cmd, args )
		hook[args[1] == "1" and "Add" or "Remove"]("PostDrawTranslucentRenderables","vrmod_playspaceviz",function(depth, sky)
			if depth or sky then return end
			render.SetColorMaterial()
			render.DrawWireframeBox( LocalPlayer():GetPos(), zeroAng, Vector(1,1,0)*-16, Vector(1,1,4.5)*16, Color( 255, 0, 0 ))
			render.DrawWireframeBox( session.origin, session.originAngle, Vector(-200,-200,0.1), Vector(200,200,200), Color( 255, 255, 255 ), true )
			for i = 1,4 do
				render.DrawWireframeBox( session.origin, session.originAngle, Vector(-200,-300 + i*100,0.1), Vector(200,-250 + i*100,0.1), Color( 255, 255, 255 ), true )
				render.DrawWireframeBox( session.origin, session.originAngle, Vector(-300 + i*100,-200,0.1), Vector(-250 + i*100,200,0.1), Color( 255, 255, 255 ), true )
			end
		end)
	end)
	--]]
	
end

local function stop()
	running = false
	hook.Remove("CreateMove","vrmod_locomotion")
	UnwrapGamemode()
	hook.Remove("PreRender","vrmod_locomotion")
	--
	vrmod.RemoveInGameMenuItem("Reset Vehicle View")
end

local function options( panel )
	
	local tmp = vgui.Create("DCheckBoxLabel")
	panel:Add(tmp)
	tmp:Dock( TOP )
	tmp:DockMargin( 5, 0, 0, 5 )
	tmp:SetDark(true)
	tmp:SetText("Controller oriented locomotion")
	tmp:SetChecked(convarValues.controllerOriented)
	function tmp:OnChange(val)
		convars.vrmod_controlleroriented:SetBool(val)
	end
			
	local tmp = vgui.Create("DCheckBoxLabel")
	panel:Add(tmp)
	tmp:Dock( TOP )
	tmp:DockMargin( 5, 0, 0, 0 )
	tmp:SetDark(true)
	tmp:SetText("Smooth turning")
	tmp:SetChecked(convarValues.smoothTurn)
	function tmp:OnChange(val)
		convars.vrmod_smoothturn:SetBool(val)
	end
			
	local tmp = vgui.Create("DNumSlider")
	panel:Add(tmp)
	tmp:Dock( TOP )
	tmp:DockMargin( 5, 0, 0, 5 )
	tmp:SetMin(1)
	tmp:SetMax(360)
	tmp:SetDecimals(0)
	tmp:SetValue(convarValues.smoothTurnRate)
	tmp:SetDark(true)
	tmp:SetText("Smooth turn rate")
	function tmp:OnValueChanged(val)
		convars.vrmod_smoothturnrate:SetInt(val)
	end

end

timer.Simple(0,function()
	vrmod.AddLocomotionOption("default", start, stop, options)
	vrmod.AddInGameMenuItem("Toggle Noclip", 2, 1, function()
		LocalPlayer():ConCommand("noclip")
	end)
end)



