--******************************************************************************************************************************
local session, players = vrmod.state.session, vrmod.state.players

local cv_allowtp = CreateConVar("vrmod_allow_teleport", "1", FCVAR_REPLICATED)
if SERVER then 
	util.AddNetworkString("vrmod_teleport")
	local function checkTeleport(ply,newpos)
		if not cv_allowtp:GetBool() then return end
		if not players[ply] then return end
		if hook.Run("PlayerNoClip", ply, true) == false then return end -- TODO: implement trace based locomotion checking, HL:A Style

		if ULib and ULib.ucl.query( ply, "ulx noclip" ) == false then
			return
		end
		if hook.Run("VRMod_CanTeleport", ply, newpos) == false then return end
		return true

	end
	vrmod.NetReceiveLimited("vrmod_teleport",2,200,function(len, ply)
		local newpos = net.ReadVector()
		if not checkTeleport(ply,newpos) then
			ply:EmitSound'buttons/button10.wav'
			ply:ChatPrint("Teleport location too far or not in world")
			return
		end
		ply:SetPos(newpos)
	end)
	hook.Add("VRMod_CanTeleport", "vrmod",function( ply, pos )
		if not ply:TestPVS(pos) then return false,'pvs too far' end
		if not util.IsInWorld(pos) then return false,'not in world' end
		if ply:GetPos():Distance(pos) > 2048 then return false,'distance too far' end
	end)

	return
end
local tpBeamMatrices, tpBeamEnt, tpBeamHitPos = {}, nil, nil
for i = 1,17 do tpBeamMatrices[i] = Matrix() end
hook.Add("VRMod_Input","teleport",function( action, pressed )
	if action == "boolean_chat" and not LocalPlayer():InVehicle() then
		if pressed then
			local modelpath = file.Exists("models/vrmod/tpbeam.mdl",'GAME') and "models/vrmod/tpbeam.mdl" or "models/editor/playerstart.mdl"
			tpBeamEnt = ClientsideModel(modelpath)
			tpBeamEnt:SetRenderMode(RENDERMODE_TRANSCOLOR)
			tpBeamEnt.RenderOverride = function(self)
				render.SuppressEngineLighting(true)
				self:SetupBones()
				for i = 1,17 do
					self:SetBoneMatrix(i-1, tpBeamMatrices[i])
				end
				self:DrawModel()
				render.SetColorModulation(1,1,1)
				render.SuppressEngineLighting(false)
			end
			hook.Add("VRMod_PreRender","teleport",function()
				local controllerPos, controllerDir = session.tracking.pose_lefthand.pos, session.tracking.pose_lefthand.ang:Forward()
				prevPos = controllerPos
				local hit = false
				for i=2,17 do
					local d = i-1
					local nextPos = controllerPos+controllerDir*50*d+Vector(0,0,-d*d*3)
					local v = nextPos-prevPos
					if not hit then
						local tr = util.TraceLine({start=prevPos, endpos = prevPos+v, filter = LocalPlayer()})
						hit = tr.Hit
						if hit then
							tpBeamMatrices[1] = Matrix()
							tpBeamMatrices[1]:Translate(tr.HitPos+tr.HitNormal)
							tpBeamMatrices[1]:Rotate(tr.HitNormal:Angle()+Angle(90,0,90))
							if tr.HitNormal.z < 0.7 then
								tpBeamMatrices[1]:Scale(Vector(0.5,0.5,0.5))
								tpBeamEnt:SetColor(Color(255,100,100,150))
								tpBeamHitPos = nil
							else
								tpBeamEnt:SetColor(Color(100,255,100,150))
								tpBeamHitPos = tr.HitPos
							end
							tpBeamEnt:SetPos(tr.HitPos)
						end
					end
					tpBeamMatrices[i] = Matrix()
					tpBeamMatrices[i]:Translate(prevPos+v*0.5)
					tpBeamMatrices[i]:Rotate(v:Angle()+Angle(-90,0,0))
					tpBeamMatrices[i]:Scale(Vector(0.5,0.5,v:Length()))
					prevPos = nextPos
				end
				if not hit then
					tpBeamEnt:SetColor(Color(0,0,0,0))
					tpBeamHitPos = nil
				end
			end)
		else
			if tpBeamEnt:IsValid() then tpBeamEnt:Remove() end
			hook.Remove("VRMod_PreRender","teleport")
			if tpBeamHitPos then
				net.Start("vrmod_teleport") net.WriteVector(tpBeamHitPos) net.SendToServer()
			end
		end
	end
end)

--******************************************************************************************************************************
if SERVER then return end


local convars, convarValues = vrmod.AddCallbackedConvar("vrmod_controlleroriented", "controllerOriented", "0", nil, nil, nil, nil, tobool)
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
local upVec = Vector(0,0,1)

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
		local scrolling = session.menuFocus and math.abs(stick.y) > math.abs(stick.x)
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
		--noclip behaviour
		if moveType == MOVETYPE_NOCLIP then
			cmd:SetForwardMove( math.abs(session.input.vector2_walkdirection.y) > 0.5 and session.input.vector2_walkdirection.y or 0 )
			cmd:SetSideMove( math.abs(session.input.vector2_walkdirection.x) > 0.5 and session.input.vector2_walkdirection.x or 0 )
			originVelocity = ply:GetVelocity()
			if convarValues.analogWalk and StickAmount(session.input.vector2_walkdirection) > walkUntil and bit.band(cmd:GetButtons(), IN_USE) == 0 then
				cmd:SetButtons(bit.bor(cmd:GetButtons(), IN_SPEED))
			end
			return
		end
		--
		local stick = session.input.vector2_walkdirection
		local stickMove
		if convarValues.analogWalk then
			local distance = math.sqrt(stick.x*stick.x + stick.y*stick.y)
			local speed = StickSpeed(ply, StickAmount(stick), session.input.boolean_sprint, session.input.boolean_slowwalk)
			stickMove = distance > 0 and Vector(stick.y, -stick.x, 0)*(speed/distance) or zeroVec
			--the game only allows more than walking speed with this button. With use it snaps the angles of the physgun
			if speed > ply:GetWalkSpeed() and not crouching and bit.band(cmd:GetButtons(), IN_USE) == 0 then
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
	hook.Remove("PreRender","vrmod_locomotion")
	--
	hook.Remove("VRMod_PreRender","teleport")
	if IsValid(tpBeamEnt) then tpBeamEnt:Remove() end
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



