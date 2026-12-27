
local state = vrmod.state
local session, players = state.session, state.players

scripted_ents.Register({Type = "anim", Base = "vrmod_pickup"}, "vrmod_pickup")

if CLIENT then

	--both are read by the server
	CreateClientConVar("vrmod_pickup_reach", "6", true, true, "How far from the palm an object can be picked up, in units", 0, 20)
	CreateClientConVar("vrmod_pickup_hint", "1", true, true, "Vibrate when a hand gets to something that can be picked up")
	
	net.Receive("vrmod_pickup_hint",function()
		local bLeftHand, ent = net.ReadBool(), net.ReadEntity()
		if IsValid(ent) and session.active then
			vrmod.GrabFeedback(bLeftHand, "reach", ent)
		end
	end)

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
	
	--Holding something doesn't need force: it stays in the hand when the grip is only relaxed, until the fingers open.
	local holdSetting = CreateClientConVar("vrmod_pickup_hold", "1", true, false, "Hold objects until the hand opens, not only while the grip is squeezed")
	local closedCurl = 0.75
	local waiting = {} --left or right: the grip was let go, but the hand is still closed
	
	local function isHandClosed(bLeftHand)
		local skeleton = session.input[bLeftHand and "skeleton_lefthand" or "skeleton_righthand"]
		local curls = skeleton and skeleton.fingerCurls
		return curls ~= nil and curls[5] ~= nil and (curls[3]+curls[4]+curls[5])/3 > closedCurl
	end
	
	--the button of the hand, see input/actions.lua
	function session.PickupButton(bLeftHand, pressed)
		local held = IsValid(session[bLeftHand and "heldEntityLeft" or "heldEntityRight"])
		if pressed then
			local again = waiting[bLeftHand] and held
			waiting[bLeftHand] = nil
			if not again then
				vrmod.Pickup(bLeftHand, false)
			end
		elseif held and holdSetting:GetBool() and isHandClosed(bLeftHand) then
			waiting[bLeftHand] = true
		else
			vrmod.Pickup(bLeftHand, true)
		end
	end
	
	hook.Add("VRMod_PreRender","vrmod_pickup_hold",function()
		for bLeftHand in pairs(waiting) do
			if not isHandClosed(bLeftHand) or not IsValid(session[bLeftHand and "heldEntityLeft" or "heldEntityRight"]) then
				waiting[bLeftHand] = nil
				vrmod.Pickup(bLeftHand, true)
			end
		end
	end)
	
	hook.Add("VRMod_Exit","vrmod_pickup_hold",function(ply)
		if ply == LocalPlayer() then
			waiting = {}
		end
	end)
	
	net.Receive("vrmod_pickup",function(len)
		local ply = net.ReadEntity()
		local ent = net.ReadEntity()
		local bDrop = net.ReadBool()
		if bDrop then
			--print("client received drop")
			if IsValid(ent) and ent.RenderOverride == ent.VRPickupRenderOverride then
				ent.RenderOverride = nil
			end
			if ply == LocalPlayer() then --the server can drop it too
				for _,field in ipairs({"heldEntityLeft", "heldEntityRight"}) do
					if session[field] == ent then
						session[field] = nil
					end
				end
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
			for _,field in ipairs({"heldEntityLeft", "heldEntityRight"}) do --another hand or player had it
				if session[field] == ent then
					session[field] = nil
				end
			end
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
	util.AddNetworkString("vrmod_pickup_hint")
	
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
	
	--what the hand can pick up, the nearest first. Objects around the palm have the distance 0
	local function findItems(ply, pickupPoint)
		local found, maxDistance = {}, math.Clamp(ply:GetInfoNum("vrmod_pickup_reach", 6), 0, 20)
		local entities = ents.FindInSphere(pickupPoint,100)
		for k = 1,#entities do local v = entities[k]
			if not IsValid(v) or not IsValid(v:GetPhysicsObject()) or not v:GetPhysicsObject():IsMoveable() or v:GetPhysicsObject():GetMass() > 35 or v:GetPhysicsObject():HasGameFlag(FVPHYSICS_MULTIOBJECT_ENTITY) or ( v.CPPICanPickup ~= nil and not v:CPPICanPickup(ply) ) then continue end
			local point, mins, maxs = WorldToLocal(pickupPoint, Angle(), v:GetPos(), v:GetAngles()), v:OBBMins(), v:OBBMaxs()
			local nearest = Vector(math.Clamp(point.x, mins.x, maxs.x), math.Clamp(point.y, mins.y, maxs.y), math.Clamp(point.z, mins.z, maxs.z))
			local distance = nearest:Distance(point)
			if distance > maxDistance then continue end
			if distance > 0 then
				--not through walls
				local tr = util.TraceLine({start = pickupPoint, endpos = LocalToWorld(nearest, Angle(), v:GetPos(), v:GetAngles()), mask = MASK_SOLID_BRUSHONLY})
				if tr.Hit and not tr.StartSolid then continue end
			end
			found[#found+1] = {ent = v, distance = distance, center = ((mins + maxs) * 0.5):Distance(point)}
		end
		table.sort(found, function(a, b)
			if a.distance ~= b.distance then return a.distance < b.distance end
			return a.center < b.center
		end)
		return found
	end
	
	local function getPickupPoint(bLeftHand, handPos, handAng)
		return (LocalToWorld(Vector(3, bLeftHand and -1.5 or 1.5,0), Angle(), handPos, handAng))
	end
	
	--Tells a player when a hand gets to something it can pick up. Only the server knows what that is.
	local hintInterval, forgetTime, nextHint = 0.1, 0.4, 0
	hook.Add("Tick","vrmod_pickup_hint",function()
		if CurTime() < nextHint then return end
		nextHint = CurTime() + hintInterval
		for ply,entry in pairs(players) do
			local frame = entry.latestFrame
			if not frame or not IsValid(ply) or not ply:Alive() or ply:InVehicle() or ply:GetInfoNum("vrmod_pickup_hint", 1) == 0 then continue end
			entry.pickupHints = entry.pickupHints or {}
			for hand = 1,2 do
				local left = hand == 1
				local hint = entry.pickupHints[hand]
				local held = entry.heldItems and entry.heldItems[hand]
				local ent
				if held then
					ent = held.ent
				else
					local handPos, handAng = LocalToWorld(left and frame.lefthandPos or frame.righthandPos, left and frame.lefthandAng or frame.righthandAng, ply:GetPos(), Angle())
					local item = findItems(ply, getPickupPoint(left, handPos, handAng))[1]
					ent = item and item.ent
				end
				if ent then
					if not held and (not hint or hint.ent ~= ent) then
						net.Start("vrmod_pickup_hint")
							net.WriteBool(left)
							net.WriteEntity(ent)
						net.Send(ply)
					end
					entry.pickupHints[hand] = {ent = ent, time = CurTime()}
				elseif hint and CurTime()-hint.time > forgetTime then --a hand that shakes at the edge doesn't vibrate all the time
					entry.pickupHints[hand] = nil
				end
			end
		end
	end)
	
	local function pickup(ply, bLeftHand, handPos, handAng)
		local pickupPoint = getPickupPoint(bLeftHand, handPos, handAng)
		local items = findItems(ply, pickupPoint)
		for k = 1,#items do local v = items[k].ent
			if hook.Call("VRMod_Pickup", nil, ply, v) == false then continue end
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
			return --one hand holds one object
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