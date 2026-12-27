
local state = vrmod.state
local session, players = state.session, state.players

scripted_ents.Register({Type = "anim", Base = "vrmod_pickup"}, "vrmod_pickup")

if CLIENT then

	function vrmod.Pickup( bLeftHand, bDrop )
		net.Start("vrmod_pickup")
		net.WriteBool(bLeftHand)
		net.WriteBool(bDrop or false)
		local pose = bLeftHand and session.tracking.pose_lefthand or session.tracking.pose_righthand
		net.WriteVector(pose.pos)
		net.WriteAngle(pose.ang)
		if bDrop then
			net.WriteVector(pose.vel)
			net.WriteVector(pose.angvel)
			local field = bLeftHand and "heldEntityLeft" or "heldEntityRight"
			if IsValid(session[field]) then
				vrmod.GrabFeedback(bLeftHand, "release", session[field])
			end
			session[field] = nil
		end
		net.SendToServer()
	end
	
	net.Receive("vrmod_pickup",function(len)
		local ply = net.ReadEntity()
		local ent = net.ReadEntity()
		local bDrop = net.ReadBool()
		if bDrop then
			--print("client received drop")
			if IsValid(ent) and ent.RenderOverride == ent.VRPickupRenderOverride then
				ent.RenderOverride = nil
			end
			hook.Call("VRMod_Drop", nil, ply, ent)
		else
			local bLeftHand = net.ReadBool()
			local localPos = net.ReadVector()
			local localAng = net.ReadAngle()
			--
			if not IsValid(ent) or players[ply] == nil then return end
			local steamid, userid = players[ply].steamid, state.userids[ply]
			--
			ent.RenderOverride = function()
				if not IsValid(ply) then
					ply = state.FindPlayer(steamid, userid) --the player entity can get recreated by a full update
				end
				local entry = players[ply]
				local frame = entry and entry.lerpedFrame
				if not frame then return end
				local wpos, wang
				if bLeftHand then
					wpos, wang = LocalToWorld(localPos, localAng, frame.lefthandPos, frame.lefthandAng)
				else
					wpos, wang = LocalToWorld(localPos, localAng, frame.righthandPos, frame.righthandAng)
				end
				ent:SetPos(wpos)
				ent:SetAngles(wang)
				ent:SetupBones()
				ent:DrawModel()
			end
			ent.VRPickupRenderOverride = ent.RenderOverride
			if ply == LocalPlayer() then
				session[bLeftHand and "heldEntityLeft" or "heldEntityRight"]  = ent
				vrmod.GrabFeedback(bLeftHand, "grab", ent)
			end
			--]]
			hook.Call("VRMod_Pickup", nil, ply, ent)
		end
	end)
	

elseif SERVER then

	util.AddNetworkString("vrmod_pickup")
	
	local pickupController = nil
	local pickupList = {}
	local pickupCount = 0
	
	local function clearHeldItem(t)
		local entry = players[t.ply]
		if entry and entry.heldItems then
			entry.heldItems[t.left and 1 or 2] = nil
		end
	end
	
	local function drop(ply, bLeftHand, handPos, handAng, handVel, handAngVel)
		for i = 1,pickupCount do
			local t = pickupList[i]
			if not rawequal(t.ply, ply) or t.left ~= bLeftHand then continue end
			local phys = t.phys
			if IsValid(phys) then
				t.ent:SetCollisionGroup(t.collisionGroup)
				pickupController:RemoveFromMotionController(phys)
				if handPos then
					local wPos, wAng = LocalToWorld(t.localPos, t.localAng, handPos, handAng)
					phys:SetPos(wPos)
					phys:SetAngles(wAng)
					phys:SetVelocity( t.ply:GetVelocity() + handVel )
					phys:AddAngleVelocity( - phys:GetAngleVelocity() + phys:WorldToLocalVector(handAngVel))
					phys:Wake()
				end
			end
			net.Start("vrmod_pickup")
				net.WriteEntity(t.ply)
				net.WriteEntity(t.ent)
				net.WriteBool(true) --drop
			net.Broadcast()
			clearHeldItem(t)
			pickupList[i] = pickupList[pickupCount]
			pickupList[pickupCount] = nil
			pickupCount = pickupCount - 1
			if pickupCount == 0 then
				pickupController:StopMotionController()
				pickupController:Remove()
				pickupController = nil
				hook.Remove("Tick","vrmod_pickup")
				--print("removed controller")
			end
			hook.Call("VRMod_Drop", nil, t.ply, t.ent)
			return
		end
	end
	
	local function pickup(ply, bLeftHand, handPos, handAng)
		local pickupPoint = LocalToWorld(Vector(3, bLeftHand and -1.5 or 1.5,0), Angle(), handPos, handAng)
		local entities = ents.FindInSphere(pickupPoint,100)
		for k = 1,#entities do local v = entities[k]
			if not IsValid(v) or not IsValid(v:GetPhysicsObject()) or not v:GetPhysicsObject():IsMoveable() or v:GetPhysicsObject():GetMass() > 35 or v:GetPhysicsObject():HasGameFlag(FVPHYSICS_MULTIOBJECT_ENTITY) or ( v.CPPICanPickup ~= nil and not v:CPPICanPickup(ply) ) then continue end
			if not WorldToLocal(pickupPoint - v:GetPos(), Angle(), Vector(), v:GetAngles()):WithinAABox(v:OBBMins(), v:OBBMaxs()) then continue end
			if hook.Call("VRMod_Pickup", nil, ply, v) == false then return end
			local entry = players[ply]
			if not entry then return end
			--
			if pickupController == nil then
				--print("created controller")
				pickupController = ents.Create("vrmod_pickup")
				pickupController.ShadowParams = { 
					secondstoarrive = 0.0001, --1/cv_tickrate:GetInt()
					maxangular = 5000,
					maxangulardamp = 5000,
					maxspeed = 1000000,
					maxspeeddamp = 10000,
					dampfactor = 0.5,
					teleportdistance = 0,
					deltatime = 0,
				}
				function pickupController:PhysicsSimulate( phys, deltatime )
					phys:Wake()
					local t = phys:GetEntity().vrmod_pickup_info
					local entry = players[t.ply]
					local frame = entry and entry.latestFrame
					if not frame then return end
					local handPos, handAng = LocalToWorld( t.left and frame.lefthandPos or frame.righthandPos, t.left and frame.lefthandAng or frame.righthandAng, t.ply:GetPos(), Angle()) --frame is relative to ply pos when on foot
					self.ShadowParams.pos, self.ShadowParams.angle = LocalToWorld(t.localPos, t.localAng, handPos, handAng)
					--this doesn't have to be inside PhysicsSimulate, we could potentially get rid of the motion controller entirely (as a micro optimization) and do this from the tick hook, but it seems to work better from here
					phys:ComputeShadowControl(self.ShadowParams)
				end
				pickupController:StartMotionController()
				hook.Add("Tick","vrmod_pickup",function()
					--drop items that have become immovable or invalid
					for i = pickupCount,1,-1 do --drop moves the last item to the dropped index
						local t = pickupList[i]
						if not t then continue end
						if not IsValid(t.phys) or not t.phys:IsMoveable() or not players[t.ply] or not t.ply:Alive() or t.ply:InVehicle() then
							--print("dropping invalid")
							drop(t.ply, t.left)
						end
					end
				end)
			end
			--if the item is already being held we should overwrite the existing pickup instead of adding a new one
			local index = pickupCount + 1
			for k2 = 1,pickupCount do local v2 = pickupList[k2]
				if v == v2.ent then
					index = k2
					clearHeldItem(v2)
					break
				end
			end
			if index > pickupCount then --new pickup
				--print("new pickup")
				ply:PickupObject(v) --this is done to trigger map logic
				timer.Simple(0,function() ply:DropObject() end)
				pickupCount = pickupCount + 1
				pickupController:AddToMotionController(v:GetPhysicsObject())
				v:PhysWake()
			else
				--print("existing pickup")
			end
			local localPos, localAng = WorldToLocal(v:GetPos(), v:GetAngles(), handPos, handAng)
			pickupList[index] = {ent = v, phys = v:GetPhysicsObject(), left = bLeftHand, localPos = localPos, localAng = localAng, collisionGroup = (pickupList[index] and pickupList[index].collisionGroup or v:GetCollisionGroup()), steamid = entry.steamid, ply = ply}
			entry.heldItems = entry.heldItems or {}
			entry.heldItems[bLeftHand and 1 or 2] = pickupList[index]
			v.vrmod_pickup_info = pickupList[index]
			v:SetCollisionGroup(COLLISION_GROUP_PASSABLE_DOOR) --don't collide with the player
			--
			net.Start("vrmod_pickup")
				net.WriteEntity(ply)
				net.WriteEntity(v)
				net.WriteBool(bDrop)
				net.WriteBool(bLeftHand)
				net.WriteVector(localPos)
				net.WriteAngle(localAng)
			net.Broadcast()
				
		end
	end
	
	vrmod.NetReceiveLimited("vrmod_pickup",5,400,function(len, ply)
		local bLeftHand = net.ReadBool()
		local bDrop = net.ReadBool()
		if not bDrop then
			local pos = net.ReadVector()
			if not ply:TestPVS(pos) then
				return
			end
			if ply:GetPos():Distance(pos) > 512 then
				return
			end
			pickup(ply, bLeftHand, pos, net.ReadAngle())
		else
			drop(ply, bLeftHand, net.ReadVector(), net.ReadAngle(), net.ReadVector(), net.ReadVector())
		end
	end)
	
	--block the gmod default pickup for vr players
	hook.Add("AllowPlayerPickup","vrmod",function(ply)
		if players[ply] ~= nil then
			return false
		end
	end)

	hook.Add("VRMod_Pickup","vrmod",function(ply,ent)
		if not players[ply] then
			return false
		end
		
		if not ply:TestPVS(ent) then
			print(ply,"tried pickup",ent,"not in PVS")
			return
		end
		if ply:GetPos():Distance(ent:GetPos())>1024 then
			return
		end
	end)

end