local state = vrmod.state
local session, players = state.session, state.players

local convars, convarValues = vrmod.GetConvars()
vrmod.AddCallbackedConvar("vrmod_net_tickrate", nil, tostring(math.ceil(1/engine.TickInterval())), FCVAR_REPLICATED, nil, nil, nil, tonumber, nil)

local function netReadFrame()
	local frame = {
	
		ts = net.ReadFloat(),
		
		characterYaw = net.ReadUInt(7) * 2.85714,
		
		finger1 = net.ReadUInt(7) / 100,
		finger2 = net.ReadUInt(7) / 100,
		finger3 = net.ReadUInt(7) / 100,
		finger4 = net.ReadUInt(7) / 100,
		finger5 = net.ReadUInt(7) / 100,
		finger6 = net.ReadUInt(7) / 100,
		finger7 = net.ReadUInt(7) / 100,
		finger8 = net.ReadUInt(7) / 100,
		finger9 = net.ReadUInt(7) / 100,
		finger10 = net.ReadUInt(7) / 100,
		
		hmdPos = net.ReadVector(),
		hmdAng = net.ReadAngle(),
		lefthandPos =net.ReadVector(),
		lefthandAng = net.ReadAngle(),
		righthandPos = net.ReadVector(),
		righthandAng = net.ReadAngle(),
		
	}
	
	if net.ReadBool() then
		frame.waistPos = net.ReadVector()
		frame.waistAng = net.ReadAngle()
		frame.leftfootPos = net.ReadVector()
		frame.leftfootAng = net.ReadAngle()
		frame.rightfootPos = net.ReadVector()
		frame.rightfootAng = net.ReadAngle()
	end
	
	return frame
end

local function clearTrackers(frame)
	frame.waistPos, frame.waistAng = nil, nil
	frame.leftfootPos, frame.leftfootAng = nil, nil
	frame.rightfootPos, frame.rightfootAng = nil, nil
end

local function curl(value) --sent as 7 bits, and controllers can report a bit more or less than 0 to 1, or nonsense
	return value > 0 and (value < 1 and value or 1) or 0
end

local function buildClientFrame(relative, frame) --the frame argument is an optional table to reuse

	local ply = LocalPlayer()
	local inVehicle = ply:InVehicle()
	local tracking = session.tracking
	local hmd, leftHand, rightHand = tracking.hmd, tracking.pose_lefthand, tracking.pose_righthand
	local leftCurls, rightCurls = session.input.skeleton_lefthand.fingerCurls, session.input.skeleton_righthand.fingerCurls

	frame = frame or {}
	frame.characterYaw	= inVehicle and ply:GetAngles().yaw or session.characterYaw
	frame.hmdPos		= hmd.pos
	frame.hmdAng		= hmd.ang
	frame.lefthandPos	= leftHand.pos
	frame.lefthandAng	= leftHand.ang
	frame.righthandPos	= rightHand.pos
	frame.righthandAng	= rightHand.ang
	frame.finger1		= curl(leftCurls[1])
	frame.finger2		= curl(leftCurls[2])
	frame.finger3		= curl(leftCurls[3])
	frame.finger4		= curl(leftCurls[4])
	frame.finger5		= curl(leftCurls[5])
	frame.finger6		= curl(rightCurls[1])
	frame.finger7		= curl(rightCurls[2])
	frame.finger8		= curl(rightCurls[3])
	frame.finger9		= curl(rightCurls[4])
	frame.finger10		= curl(rightCurls[5])
	
	if session.sixPoints then
		frame.waistPos		= tracking.pose_waist.pos
		frame.waistAng		= tracking.pose_waist.ang
		frame.leftfootPos	= tracking.pose_leftfoot.pos
		frame.leftfootAng	= tracking.pose_leftfoot.ang
		frame.rightfootPos	= tracking.pose_rightfoot.pos
		frame.rightfootAng	= tracking.pose_rightfoot.ang
	elseif frame.waistPos then
		clearTrackers(frame)
	end

	if relative then
		local plyPos, plyAng = ply:GetPos(), (inVehicle and ply:GetVehicle():GetAngles() or Angle())
		frame.hmdPos, frame.hmdAng = WorldToLocal(frame.hmdPos, frame.hmdAng, plyPos, plyAng)
		frame.lefthandPos, frame.lefthandAng = WorldToLocal(frame.lefthandPos, frame.lefthandAng, plyPos, plyAng)
		frame.righthandPos, frame.righthandAng = WorldToLocal(frame.righthandPos, frame.righthandAng, plyPos, plyAng)
		if session.sixPoints then
			frame.waistPos, frame.waistAng = WorldToLocal(frame.waistPos, frame.waistAng, plyPos, plyAng)
			frame.leftfootPos, frame.leftfootAng = WorldToLocal(frame.leftfootPos, frame.leftfootAng, plyPos, plyAng)
			frame.rightfootPos, frame.rightfootAng = WorldToLocal(frame.rightfootPos, frame.rightfootAng, plyPos, plyAng)
		end
	end
	
	return frame
end

local function netWriteFrame(frame)

	net.WriteFloat(SysTime())
	
	local tmp = frame.characterYaw + math.ceil(math.abs(frame.characterYaw)/360)*360 --normalize and convert characterYaw to 0-360
	tmp = tmp - math.floor(tmp/360)*360
	net.WriteUInt(math.floor(tmp*0.35+0.5),7) --crush from 0-360 to 0-126, rounded so that relaying doesn't change the value
	
	net.WriteUInt(frame.finger1*100,7)
	net.WriteUInt(frame.finger2*100,7)
	net.WriteUInt(frame.finger3*100,7)
	net.WriteUInt(frame.finger4*100,7)
	net.WriteUInt(frame.finger5*100,7)
	net.WriteUInt(frame.finger6*100,7)
	net.WriteUInt(frame.finger7*100,7)
	net.WriteUInt(frame.finger8*100,7)
	net.WriteUInt(frame.finger9*100,7)
	net.WriteUInt(frame.finger10*100,7)
	
	net.WriteVector(frame.hmdPos)
	net.WriteAngle(frame.hmdAng)
	net.WriteVector(frame.lefthandPos)
	net.WriteAngle(frame.lefthandAng)
	net.WriteVector(frame.righthandPos)
	net.WriteAngle(frame.righthandAng)
	
	net.WriteBool(frame.waistPos ~= nil)
	if frame.waistPos then
		net.WriteVector(frame.waistPos)
		net.WriteAngle(frame.waistAng)
		net.WriteVector(frame.leftfootPos)
		net.WriteAngle(frame.leftfootAng)
		net.WriteVector(frame.rightfootPos)
		net.WriteAngle(frame.rightfootAng)
	end

end

if CLIENT then

	vrmod.AddCallbackedConvar("vrmod_net_delay", nil, "0.1", nil, nil, nil, nil, tonumber, nil)
	vrmod.AddCallbackedConvar("vrmod_net_delaymax", nil, "0.2", nil, nil, nil, nil, tonumber, nil)
	vrmod.AddCallbackedConvar("vrmod_net_storedframes", nil, "15", nil, nil, nil, nil, tonumber, nil)
	
	--received frames and playback state are stored in the player entries, see state.lua
	
	local debugToggle = false
	concommand.Add( "vrmod_net_debug", function( ply, cmd, args )
		if debugToggle then
			hook.Remove("PostRender","vrutil_netdebug")
			debugToggle = false
			return
		end
		debugToggle = true
		hook.Add("PostRender","vrutil_netdebug",function()
			cam.Start2D()
			
			surface.SetFont( "ChatFont" )
			surface.SetTextColor( 255, 255, 255 )
			surface.SetTextPos( 128, 100) 
			surface.DrawText( "vrmod_net_debug" )
			
			local leftSide, rightSide = 140, 628
			local verticalSpacing = 100
			
			local iply = 0
			for k,v in state.Iterate() do
				if not v.playbackTime then
					continue
				end
				
				if SysTime()-(v.debugTpsT or 0) > 1 then
					v.debugTpsT = SysTime()
					v.debugTps = v.debugTickCount
					v.debugTickCount = 0
				end
			
				local mints, maxts = 9999999,0
				for i = 1,#v.frames do
					mints = v.frames[i].ts<mints and v.frames[i].ts or mints
					maxts = v.frames[i].ts>maxts and v.frames[i].ts or maxts
				end
			
				surface.SetDrawColor(0,0,0,200)
				surface.DrawRect(128, 128+iply*verticalSpacing, 512, 90)

				surface.SetFont( "ChatFont" )
				surface.SetTextColor( 255, 255, 255 )
				surface.SetTextPos( 140, 140 + iply*verticalSpacing ) 
				surface.DrawText( v.steamid.. " | "..v.debugState.. " | "..(v.debugTps or 0).." | "..math.floor((maxts-v.playbackTime)*1000) )
				
				surface.SetDrawColor(0,0,0,200)
				surface.DrawRect(leftSide, 160+iply*verticalSpacing, rightSide-leftSide, 20)
				local tileWidth = (rightSide-leftSide)/#v.frames
				for i = 1,#v.frames do
					tsfraction = (v.frames[i].ts - mints) / (maxts - mints)
					surface.SetDrawColor(255-tsfraction*255,0,tsfraction*255,255)
					surface.DrawRect(leftSide + tileWidth*(i-1), 160+iply*verticalSpacing, 2, 20)
					if i == v.debugPreviousFrame or i == v.debugNextFrame then
						surface.SetDrawColor(0,255,0)
						surface.DrawRect(leftSide + tileWidth*(i-1), 160+iply*verticalSpacing+(i==v.debugNextFrame and 18 or 0), 2, 2)
						if i == v.debugPreviousFrame then
							surface.DrawRect(leftSide + tileWidth*(i-1 + v.debugFraction), 159+iply*verticalSpacing, 2, 22)
						end
					end
				end
				
				surface.SetDrawColor(0,0,0,200)
				surface.DrawRect(leftSide, 185+iply*verticalSpacing, rightSide-leftSide, 20)
				for i = 1,#v.frames do
					tsfraction = (v.frames[i].ts - mints) / (maxts - mints)
					surface.SetDrawColor(255-tsfraction*255,0,tsfraction*255,255)
					
					surface.DrawRect(leftSide + tsfraction*(rightSide-leftSide-2), 185+iply*verticalSpacing, 2, 20)
				end
				surface.SetDrawColor(0,255,0,255)
				surface.DrawRect(leftSide + ((v.playbackTime - mints) / (maxts - mints))*(rightSide-leftSide-2), 185+iply*verticalSpacing, 2, 20)
				
				iply = iply + 1
			end
			
			cam.End2D()
		end)
	end )

	function VRUtilNetworkInit() --called by localplayer when they enter vr
	
		-- transmit loop
		local frame = {}
		timer.Create("vrmod_transmit", 1/convarValues.vrmod_net_tickrate, 0,function()
			if session.threePoints then
				net.Start("vrutil_net_tick",true)
				--write viewHackPos
				net.WriteVector(session.viewModelMuzzle and session.viewModelMuzzle.Pos or Vector(0,0,0))
				--write frame
				netWriteFrame(buildClientFrame(true, frame))
				net.SendToServer()
			end
		end)
		
		
		net.Start("vrutil_net_join")
		--send some stuff here that doesnt need to be in every frame
		net.WriteBool(GetConVar("vrmod_althead"):GetBool())
		net.WriteBool(GetConVar("vrmod_floatinghands"):GetBool())
		net.SendToServer()
		
	end
	
	local fingerKeys = {}
	for i = 1,10 do
		fingerKeys[i] = "finger"..i
	end
	
	local function lerpPose(output, fraction, from, to, posKey, angKey, plyPos, plyAng)
		output[posKey], output[angKey] = LocalToWorld(LerpVector(fraction, from[posKey], to[posKey]), LerpAngle(fraction, from[angKey], to[angKey]), plyPos, plyAng)
	end
	
	-- update all lerpedFrames, except for the local player (this function will be hooked to PreRender)
	local function LerpOtherVRPlayers()
		local lerpDelay = convarValues.vrmod_net_delay
		local lerpDelayMax = convarValues.vrmod_net_delaymax
		local list = state.list
		for i = 1,#list do
			local v = list[i]
			local ply, frames = v.player, v.frames
			local frameCount = #frames
			if frameCount < 2 or not IsValid(ply) then --len check discards the localplayer, ply might be invalid for a few frames before exit msg upon disconnect
				continue
			end
			local latestTime = frames[v.latestFrameIndex].ts
			if v.buffering then
				if not (v.playbackTime > latestTime - lerpDelay) then
					v.buffering = false
					v.sysTime = SysTime()
					v.debugState = "playing"
				end
			else
				--advance playhead
				local sysTime = SysTime()
				v.playbackTime = v.playbackTime + (sysTime-v.sysTime)
				v.sysTime = sysTime
				--check if we reached the end
				if v.playbackTime > latestTime then 
					v.buffering = true
					v.debugState = "buffering (reached end)"
					v.playbackTime = latestTime
				end
				--check if we're too far behind
				if (latestTime - v.playbackTime) > lerpDelayMax then
					v.buffering = true
					v.playbackTime = latestTime
					v.debugState = "buffering (catching up)"
				end
			end
			--lerp according to current playhead pos
			local playbackTime = v.playbackTime
			for nextIndex = 1,frameCount do
				local previousIndex = nextIndex-1
				if previousIndex == 0 then
					previousIndex = frameCount
				end
				local from, to = frames[previousIndex], frames[nextIndex]
				if to.ts >= playbackTime and from.ts <= playbackTime then
					local fraction = (playbackTime - from.ts) / (to.ts - from.ts)
					--
					if debugToggle then
						v.debugNextFrame = nextIndex
						v.debugPreviousFrame = previousIndex
						v.debugFraction = fraction
					end
					--
					local plyPos, plyAng = ply:GetPos(), Angle()
					local vehicleYaw
					if ply:InVehicle() then
						plyAng = ply:GetVehicle():GetAngles()
						local _, forwardAng = LocalToWorld(Vector(),Angle(0,90,0),Vector(), plyAng)
						vehicleYaw = forwardAng.yaw
					end
					--
					local lerpedFrame = v.ownFrame
					if not lerpedFrame or lerpedFrame ~= v.lerpedFrame then --don't write to a table that another addon put there
						lerpedFrame = {}
						v.ownFrame = lerpedFrame
					end
					lerpedFrame.ts = Lerp(fraction, from.ts, to.ts)
					lerpedFrame.characterYaw = vehicleYaw or LerpAngle(fraction, Angle(0,from.characterYaw,0), Angle(0,to.characterYaw,0)).yaw
					for j = 1,10 do
						local key = fingerKeys[j]
						lerpedFrame[key] = Lerp(fraction, from[key], to[key])
					end
					lerpPose(lerpedFrame, fraction, from, to, "hmdPos", "hmdAng", plyPos, plyAng)
					lerpPose(lerpedFrame, fraction, from, to, "lefthandPos", "lefthandAng", plyPos, plyAng)
					lerpPose(lerpedFrame, fraction, from, to, "righthandPos", "righthandAng", plyPos, plyAng)
					if from.waistPos or to.waistPos then
						--if only one of the frames has trackers then use that one without lerping
						local from, to = from.waistPos and from or to, to.waistPos and to or from
						lerpPose(lerpedFrame, fraction, from, to, "waistPos", "waistAng", plyPos, plyAng)
						lerpPose(lerpedFrame, fraction, from, to, "leftfootPos", "leftfootAng", plyPos, plyAng)
						lerpPose(lerpedFrame, fraction, from, to, "rightfootPos", "rightfootAng", plyPos, plyAng)
					elseif lerpedFrame.waistPos then
						clearTrackers(lerpedFrame)
					end
					v.lerpedFrame = lerpedFrame
					--
					break
				end
			end
			
		end
	end
	
	function VRUtilNetUpdateLocalPly()
		local tab = players[LocalPlayer()]
		if session.threePoints and tab then
			local frame = buildClientFrame(false, tab.ownFrame == tab.lerpedFrame and tab.ownFrame or nil)
			tab.lerpedFrame, tab.ownFrame = frame, frame
			return frame
		end
	end
	
	function VRUtilNetworkCleanup() --called by localplayer when they exit vr
		timer.Remove("vrmod_transmit")
		net.Start("vrutil_net_exit")
		net.SendToServer()
	end
	
	net.Receive("vrutil_net_tick",function(len)
		local ply = net.ReadEntity()
		local tab = players[ply]
		if not tab then return end
		tab.debugTickCount = tab.debugTickCount+1
		local frame = netReadFrame()
		if tab.latestFrameIndex == 0 then
			tab.playbackTime = frame.ts
		elseif frame.ts <= tab.frames[tab.latestFrameIndex].ts then
			return
		end
		local index = tab.latestFrameIndex + 1
		if index > convarValues.vrmod_net_storedframes then
			index = 1
		end
		tab.frames[index] = frame
		tab.latestFrameIndex = index
	end)
	
	local function net_join(ply, entry, fullBody)
		state.Sync()
		state.Create(ply, entry)
		
		hook.Add("PreRender","vrutil_hook_netlerp",LerpOtherVRPlayers)
		
		hook.Run( "VRMod_Start", ply )
		
		if fullBody then
			session.StartFullBodyTracking(ply)
		end
	end
	
	local pendingJoins = {} --userid -> join data of players whose entity doesn't exist on this client yet
	
	net.Receive("vrutil_net_join",function(len)
		local ply = net.ReadEntity()
		local entry = {
			characterAltHead = net.ReadBool(),
			dontHideBullets = net.ReadBool(),
		}
		local fullBody = net.ReadBool()
		local userid = net.ReadUInt(16)
		if IsValid(ply) then
			pendingJoins[userid] = nil
			net_join(ply, entry, fullBody)
			return
		end
		pendingJoins[userid] = {entry = entry, fullBody = fullBody}
		timer.Create("vrmod_pendingjoins",0.25,0,function()
			for k,v in pairs(pendingJoins) do
				local ply = Player(k)
				if IsValid(ply) then
					pendingJoins[k] = nil
					net_join(ply, v.entry, v.fullBody)
				end
			end
			if next(pendingJoins) == nil then
				timer.Remove("vrmod_pendingjoins")
			end
		end)
	end)
	
	local swepOriginalFovs = {}
	
	local function net_exit(steamid, userid)
		state.Sync()
		if userid then
			pendingJoins[userid] = nil
		end
		local known = state.FindPlayer(steamid, userid)
		if known then
			state.Remove(known)
		end
		local ply = IsValid(known) and known
		if #state.list == 0 then
			hook.Remove("PreRender","vrutil_hook_netlerp")
		end
		if ply == LocalPlayer() then
			for k,v in pairs(swepOriginalFovs) do
				local wep = ply:GetWeapon(k)
				if IsValid(wep) then
					wep.ViewModelFOV = v
				end
			end
			swepOriginalFovs = {}
		end
		--the last argument is for private data that is keyed by the player. It's not valid if the entity is gone, and false if the player isn't known
		hook.Run( "VRMod_Exit", ply, steamid, known )
	end
	
	net.Receive("vrutil_net_exit",function(len)
		local steamid = net.ReadString()
		local userid = net.ReadUInt(16)
		if game.SinglePlayer() then
			steamid = LocalPlayer():SteamID()
		end
		net_exit(steamid, userid ~= 0 and userid or nil)
	end)
	
	--clean up after players that disconnected. Entities that are only recreated by a full update are left alone
	hook.Add("EntityRemoved","vrmod_state",function(ent, fullUpdate)
		local steamid = state.steamids[ent]
		if not steamid or fullUpdate ~= false then return end
		timer.Simple(5,function() --the exit msg might still be on its way
			state.Sync() --moves the data if the entity was created again
			if state.steamids[ent] ~= steamid or IsValid(ent) then return end
			if players[ent] then
				net_exit(steamid, state.userids[ent])
			end
			state.Forget(ent)
		end)
	end)
	
	net.Receive("vrutil_net_switchweapon",function(len)
		local class = net.ReadString()
		local vm = net.ReadString()
		
		if class == "" or vm == "" or vm == "models/weapons/c_arms.mdl" then
			session.viewModel = nil
			session.openHandAngles = session.defaultOpenHandAngles
			session.closedHandAngles = session.defaultClosedHandAngles
			session.currentvmi = nil
			session.viewModelMuzzle = nil
			return
		end
		
		-----------------------
		
		if session.usingWorldModels then
			vrmod.SetRightHandOpenFingerAngles( session.zeroHandAngles )
			vrmod.SetRightHandClosedFingerAngles( session.zeroHandAngles )
			timer.Create("vrutil_waitforwm",0,0,function()
				if IsValid(LocalPlayer():GetActiveWeapon()) and LocalPlayer():GetActiveWeapon():GetClass() == class then
					timer.Remove("vrutil_waitforwm")
					session.viewModel = LocalPlayer():GetActiveWeapon()
				end
			end)
			return
		end
		
		-------------------------
		
		local vmi = session.viewModelInfo[class] or {}
		local model = vmi.modelOverride ~= nil and vmi.modelOverride or vm
		
		session.viewModel = LocalPlayer():GetViewModel()
		
		local wep = LocalPlayer():GetActiveWeapon()
		if wep.ViewModelFOV then
			if not swepOriginalFovs[class] then
				swepOriginalFovs[class] = wep.ViewModelFOV
			end
			wep.ViewModelFOV = GetConVar("fov_desired"):GetFloat()
		end
		
		--create offsets if they don't exist
		if vmi.offsetPos == nil or vmi.offsetAng == nil then
			vmi.offsetPos, vmi.offsetAng = Vector(0,0,0), Angle(0,0,0)
			local cm = ClientsideModel(model)
			if IsValid(cm) then
				cm:SetupBones()
				local bone = cm:LookupBone("ValveBiped.Bip01_R_Hand")
				if bone then
					local boneMat = cm:GetBoneMatrix(bone)
					local bonePos, boneAng = boneMat:GetTranslation(), boneMat:GetAngles()
					boneAng:RotateAroundAxis(boneAng:Forward(),180)
					vmi.offsetPos, vmi.offsetAng = WorldToLocal(Vector(0,0,0),Angle(0,0,0),bonePos,boneAng)
					vmi.offsetPos = vmi.offsetPos + session.viewModelInfo.autoOffsetAddPos
				end
				cm:Remove()
			end
		end
		
		--create finger poses
		vmi.closedHandAngles = vrmod.GetRightHandFingerAnglesFromModel( model )

		vrmod.SetRightHandClosedFingerAngles( vmi.closedHandAngles )
		vrmod.SetRightHandOpenFingerAngles( vmi.closedHandAngles )
		
		session.viewModelInfo[class] = vmi
		session.currentvmi = vmi
		
	end)
	
	hook.Add("CreateMove","vrutil_hook_joincreatemove",function(cmd)
		hook.Remove("CreateMove","vrutil_hook_joincreatemove")
		timer.Simple(2,function()
			net.Start("vrutil_net_requestvrplayers")
			net.SendToServer()
		end)
		timer.Simple(2,function()
			if SysTime() < 120 then
				GetConVar("vrmod_autostart"):SetBool(false)
			end
			if GetConVar("vrmod_autostart"):GetBool() then
				timer.Create("vrutil_timer_tryautostart",1,0,function()
					local pm = LocalPlayer():GetModel()
					if pm ~= nil and pm ~= "models/player.mdl" and pm ~= "" then
						VRUtilClientStart()
						timer.Remove("vrutil_timer_tryautostart")
					end
				end)
			end
		end)
	end)
	
	net.Receive("vrutil_net_entervehicle",function(len)
		hook.Call("VRMod_EnterVehicle", nil)
	end)
	
	net.Receive("vrutil_net_exitvehicle",function(len)
		hook.Call("VRMod_ExitVehicle", nil)
	end)

elseif SERVER then

	local viewOffsets = state.Cache("viewoffset")

	util.AddNetworkString("vrutil_net_join")
	util.AddNetworkString("vrutil_net_exit")
	util.AddNetworkString("vrutil_net_switchweapon")
	util.AddNetworkString("vrutil_net_tick")
	util.AddNetworkString("vrutil_net_requestvrplayers")
	util.AddNetworkString("vrutil_net_entervehicle")
	util.AddNetworkString("vrutil_net_exitvehicle")
	
	local function startJoinMessage(ply, entry)
		net.Start("vrutil_net_join")
		net.WriteEntity(ply)
		net.WriteBool(entry.characterAltHead)
		net.WriteBool(entry.dontHideBullets)
		net.WriteBool(entry.fullBody == true)
		net.WriteUInt(ply:UserID(),16) --for clients where the entity doesn't exist yet
	end
	
	local function broadcastExit(ply, entry)
		net.Start("vrutil_net_exit")
		net.WriteString(entry.steamid)
		net.WriteUInt(ply:UserID(),16) --bots share a steamid, and the entity might already be gone on the client
		net.Broadcast()
	end
	
	vrmod.NetReceiveLimited("vrutil_net_tick", convarValues.vrmod_net_tickrate + 5,1200,function(len, ply)
		--print("sv received net_tick, len: "..len)
		local entry = players[ply]
		if entry == nil then
			return
		end
		local viewHackPos = net.ReadVector()
		local frame = netReadFrame()
		entry.latestFrame = frame
		local offsets = viewOffsets[ply]
		if not offsets then
			--entry was added through g_VR, there's no view offset to change
		elseif not viewHackPos:IsZero() and util.IsInWorld(viewHackPos) then
			offsets.current = viewHackPos-ply:EyePos()+offsets.current
			ply:SetCurrentViewOffset(offsets.current)
			ply:SetViewOffset(Vector(0,0,offsets.current.z))
		else
			ply:SetCurrentViewOffset(offsets.original)
			ply:SetViewOffset(offsets.original)
		end
		--relay frame to everyone except sender
		net.Start("vrutil_net_tick",true)
		net.WriteEntity(ply)
		netWriteFrame(frame)
		net.SendOmit(ply)
	end)
	
	--gives the own hands only if the player has no others, and takes them away when others come. Returns the weapon
	local function GiveEmptyHands(ply)
		local hands = vrmod.GetEmptyHands(ply)
		if not IsValid(hands) then
			ply:Give("weapon_vrmod_empty")
			return ply:GetWeapon("weapon_vrmod_empty")
		end
		if hands:GetClass() ~= "weapon_vrmod_empty" and ply:HasWeapon("weapon_vrmod_empty") then
			if ply:GetActiveWeapon() == ply:GetWeapon("weapon_vrmod_empty") then
				ply:SelectWeapon(hands:GetClass())
			end
			ply:StripWeapon("weapon_vrmod_empty")
		end
		return hands
	end
	
	local function GiveEmptyHandsSoon(ply) --when the gamemode has given its weapons
		timer.Simple(0,function()
			if IsValid(ply) and players[ply] ~= nil and ply:Alive() then
				GiveEmptyHands(ply)
			end
		end)
	end
	
	hook.Add("WeaponEquip","vrutil_hook_weaponequip",function(weapon, ply)
		if players[ply] ~= nil and vrmod.IsEmptyHands(weapon) then
			GiveEmptyHandsSoon(ply)
		end
	end)
	
	local function SendWeapon(ply, weapon)
		net.Start("vrutil_net_switchweapon")
		net.WriteString(IsValid(weapon) and weapon:GetClass() or "")
		net.WriteString(IsValid(weapon) and not vrmod.IsEmptyHands(weapon) and not weapon.VRHandsOnly and weapon:GetWeaponViewModel() or "") --hands may have any model, it is not to be seen
		net.Send(ply)
	end
	
	vrmod.NetReceiveLimited("vrutil_net_join",5,2,function(len, ply)
		state.Sync()
		if players[ply] ~= nil then 
			return 
		end
		ply:DrawShadow(false)
		--add player entry
		local entry = state.Create(ply, {
			--store join values so we can re-send joins to players that connect later
			characterAltHead = net.ReadBool(),
			dontHideBullets = net.ReadBool(),
		})
		viewOffsets[ply] = {original = ply:GetViewOffset(), current = Vector(0,0,0)}
		
		local hands = GiveEmptyHands(ply)
		if IsValid(hands) then
			if ply:GetActiveWeapon() == hands then --nothing is switched then
				SendWeapon(ply, hands)
			else
				ply:SelectWeapon(hands:GetClass())
			end
		end
		
		--relay join message to everyone except players that aren't fully loaded in yet
		local omittedPlayers = {}
		for k,v in ipairs( player.GetAll() ) do
			if not v.hasRequestedVRPlayers then
				omittedPlayers[#omittedPlayers+1] = v
			end
		end
		startJoinMessage(ply, entry)
		net.SendOmit( omittedPlayers )
		
		hook.Run( "VRMod_Start", ply )
	end)
	
	local function net_exit(ply)
		state.Sync()
		local entry = state.Remove(ply)
		if entry ~= nil then
			local offsets = viewOffsets[ply]
			if offsets then
				ply:SetCurrentViewOffset(offsets.original)
				ply:SetViewOffset(offsets.original)
				viewOffsets[ply] = nil
			end
			ply:StripWeapon("weapon_vrmod_empty")
			
			--relay exit message to everyone
			broadcastExit(ply, entry)
			
			hook.Run( "VRMod_Exit", ply )
		end
	end
	
	vrmod.NetReceiveLimited("vrutil_net_exit",5,0,function(len, ply)
		net_exit(ply)
	end)
	
	hook.Add("PlayerDisconnected","vrutil_hook_playerdisconnected",function(ply)
		net_exit(ply)
		state.Forget(ply)
	end)
	
	vrmod.NetReceiveLimited("vrutil_net_requestvrplayers",5,0,function(len, ply)
		ply.hasRequestedVRPlayers = true
		state.Sync()
		for k,v in state.Iterate() do
			local vrPly = v.player
			if IsValid(vrPly) then
				startJoinMessage(vrPly, v)
				net.Send(ply)
			else
				print("VRMod: Invalid SteamID \""..v.steamid.."\" found in player table")
			end
		end
	end)
	
	hook.Add("PlayerDeath","vrutil_hook_playerdeath",function(ply, inflictor, attacker)
		local entry = players[ply]
		if entry ~= nil then
			broadcastExit(ply, entry)
		end
	end)
	
	hook.Add("PlayerSpawn","vrutil_hook_playerspawn",function(ply)
		local entry = players[ply]
		if entry ~= nil then
			GiveEmptyHandsSoon(ply)

			if entry.fullBody ~= nil and not entry.fullBodyOff then --resume, it could have been off because of a vehicle or the walk button
				entry.fullBody = not ply:InVehicle()
			end
			startJoinMessage(ply, entry)
			net.Broadcast()
		end
	end)
	
	hook.Add("PlayerSwitchWeapon","vrutil_hook_playerswitchweapon",function(ply, old, new)
		if players[ply] ~= nil then
			SendWeapon(ply, new)
		end
	end)
	
	hook.Add("PlayerEnteredVehicle","vrutil_hook_playerenteredvehicle",function(ply, veh)
		if players[ply] ~= nil then
			local hands = GiveEmptyHands(ply)
			if IsValid(hands) then
				ply:SelectWeapon(hands:GetClass())
				ply:SetActiveWeapon(hands)
			end
			net.Start("vrutil_net_entervehicle")
			net.Send(ply)
		end
	end)
	
	hook.Add("PlayerLeaveVehicle","vrutil_hook_playerleavevehicle",function(ply, veh)
		if players[ply] ~= nil then
			net.Start("vrutil_net_exitvehicle")
			net.Send(ply)
		end
	end)
	
end