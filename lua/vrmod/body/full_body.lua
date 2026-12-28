local state = vrmod.state
local session, players = state.session, state.players

if SERVER then
	util.AddNetworkString("vrmod_fbt_cal")
	util.AddNetworkString("vrmod_fbt_toggle")
	
	local caldata = state.Cache("fbt_calibration")
	
	net.Receive( "vrmod_fbt_cal", function( len, ply )
		local requestedPly = net.ReadBool() and net.ReadEntity() or nil
		if requestedPly and not (IsValid(requestedPly) and requestedPly:IsPlayer()) then return end
		local cd = caldata[requestedPly or ply]
		if requestedPly then
			local entry = players[requestedPly]
			if not cd or entry and entry.fullBody == false then return end --hasn't calibrated yet, or it was turned off after the request was sent
		else
			if not cd then
				cd = {}
				state.Track(ply)
				caldata[ply] = cd
			end
			for i = 0,3 do
				cd[i*2+1] = net.ReadVector()
				cd[i*2+2] = net.ReadAngle()
			end
			if players[ply] then
				players[ply].fullBody = true
				players[ply].fullBodyOff = nil
			end
		end
		net.Start( "vrmod_fbt_cal" )
		net.WriteEntity( requestedPly or ply )
		for i = 0,3 do
			net.WriteVector( cd[i*2+1] )
			net.WriteAngle( cd[i*2+2] )
		end
		if requestedPly then
			if ply.hasRequestedVRPlayers then
				net.Send(ply)
			end
		else
			local omittedPlayers = {}
			for k,v in ipairs( player.GetAll() ) do
				if not v.hasRequestedVRPlayers then
					omittedPlayers[#omittedPlayers+1] = v
				end
			end
			net.SendOmit( omittedPlayers )
		end
	end)
	
	vrmod.NetReceiveLimited( "vrmod_fbt_toggle",10,2, function( len, ply )
		local enable = net.ReadBool()
		local chosen = len > 1 and net.ReadBool() --turned off by the player and not just for walking or a vehicle
		if players[ply] and caldata[ply] then
			players[ply].fullBodyOff = not enable and chosen or nil --stays off after respawning
			players[ply].fullBody = enable --included in the join message for respawns and players that connect later
		end
		net.Start( "vrmod_fbt_toggle" )
		net.WriteEntity( ply )
		net.WriteBool( enable )
		net.Broadcast()
	end)
	
	return
end

local bonemath = state.bonemath
local characterInfo = state.Cache("fbt") --stays when the player exits vr or dies, contains the calibration

local zeroVec, zeroAng = Vector(), Angle()
local pelvisOffsetAng, headOffsetAng = Angle(0,90,90), Angle(-80,0,90)
local bendForwardAxis, bendRightAxis = Vector(1,0,0), Vector(0,-1,0)

local fingerKeys = {} --name of the frame field for each finger bone
for i = 1,30 do
	fingerKeys[i] = "finger"..math.floor((i-1)/3+1)
end


local function Init( ply )
	local info = characterInfo[ply] or {}
	characterInfo[ply] = info
	local pmname = session.GetPlayerModel(ply)
	if info.modelName == pmname then return end
	
	local tmpPlayerModel = ClientsideModel(pmname)
	tmpPlayerModel:SetupBones()
	
	local boneids = {
		leftClavicle		= tmpPlayerModel:LookupBone("ValveBiped.Bip01_L_Clavicle") or -1,
		leftUpperArm	= tmpPlayerModel:LookupBone("ValveBiped.Bip01_L_UpperArm") or -1,
		leftForearm 	= tmpPlayerModel:LookupBone("ValveBiped.Bip01_L_Forearm") or -1,
		leftHand 		= tmpPlayerModel:LookupBone("ValveBiped.Bip01_L_Hand") or -1,
		leftWrist 		= tmpPlayerModel:LookupBone("ValveBiped.Bip01_L_Wrist") or -1,
		leftUlna 		= tmpPlayerModel:LookupBone("ValveBiped.Bip01_L_Ulna") or -1,
		leftCalf		= tmpPlayerModel:LookupBone("ValveBiped.Bip01_L_Calf") or -1,
		leftThigh 		= tmpPlayerModel:LookupBone("ValveBiped.Bip01_L_Thigh") or -1,
		leftFoot 		= tmpPlayerModel:LookupBone("ValveBiped.Bip01_L_Foot") or -1,
		rightClavicle 	= tmpPlayerModel:LookupBone("ValveBiped.Bip01_R_Clavicle") or -1,
		rightUpperArm 	= tmpPlayerModel:LookupBone("ValveBiped.Bip01_R_UpperArm") or -1,
		rightForearm	= tmpPlayerModel:LookupBone("ValveBiped.Bip01_R_Forearm") or -1,
		rightHand		= tmpPlayerModel:LookupBone("ValveBiped.Bip01_R_Hand") or -1,
		rightWrist		= tmpPlayerModel:LookupBone("ValveBiped.Bip01_R_Wrist") or -1,
		rightUlna		= tmpPlayerModel:LookupBone("ValveBiped.Bip01_R_Ulna") or -1,
		rightCalf		= tmpPlayerModel:LookupBone("ValveBiped.Bip01_R_Calf") or -1,
		rightThigh		= tmpPlayerModel:LookupBone("ValveBiped.Bip01_R_Thigh") or -1,
		rightFoot		= tmpPlayerModel:LookupBone("ValveBiped.Bip01_R_Foot") or -1,
		head			= tmpPlayerModel:LookupBone("ValveBiped.Bip01_Head1") or -1,
		spine			= tmpPlayerModel:LookupBone("ValveBiped.Bip01_Spine") or -1,
		spine1		= tmpPlayerModel:LookupBone("ValveBiped.Bip01_Spine1") or -1,
		spine2		= tmpPlayerModel:LookupBone("ValveBiped.Bip01_Spine2") or -1,
		spine4		= tmpPlayerModel:LookupBone("ValveBiped.Bip01_Spine4") or -1,
		neck			= tmpPlayerModel:LookupBone("ValveBiped.Bip01_Neck1") or -1,
		pelvis		= tmpPlayerModel:LookupBone("ValveBiped.Bip01_Pelvis") or -1,
	}
	info.boneids = boneids
	
	local fingerboneids = {
		tmpPlayerModel:LookupBone("ValveBiped.Bip01_L_Finger0") or -1,
		tmpPlayerModel:LookupBone("ValveBiped.Bip01_L_Finger01") or -1,
		tmpPlayerModel:LookupBone("ValveBiped.Bip01_L_Finger02") or -1,
		tmpPlayerModel:LookupBone("ValveBiped.Bip01_L_Finger1") or -1,
		tmpPlayerModel:LookupBone("ValveBiped.Bip01_L_Finger11") or -1,
		tmpPlayerModel:LookupBone("ValveBiped.Bip01_L_Finger12") or -1,
		tmpPlayerModel:LookupBone("ValveBiped.Bip01_L_Finger2") or -1,
		tmpPlayerModel:LookupBone("ValveBiped.Bip01_L_Finger21") or -1,
		tmpPlayerModel:LookupBone("ValveBiped.Bip01_L_Finger22") or -1,
		tmpPlayerModel:LookupBone("ValveBiped.Bip01_L_Finger3") or -1,
		tmpPlayerModel:LookupBone("ValveBiped.Bip01_L_Finger31") or -1,
		tmpPlayerModel:LookupBone("ValveBiped.Bip01_L_Finger32") or -1,
		tmpPlayerModel:LookupBone("ValveBiped.Bip01_L_Finger4") or -1,
		tmpPlayerModel:LookupBone("ValveBiped.Bip01_L_Finger41") or -1,
		tmpPlayerModel:LookupBone("ValveBiped.Bip01_L_Finger42") or -1,
		tmpPlayerModel:LookupBone("ValveBiped.Bip01_R_Finger0") or -1,
		tmpPlayerModel:LookupBone("ValveBiped.Bip01_R_Finger01") or -1,
		tmpPlayerModel:LookupBone("ValveBiped.Bip01_R_Finger02") or -1,
		tmpPlayerModel:LookupBone("ValveBiped.Bip01_R_Finger1") or -1,
		tmpPlayerModel:LookupBone("ValveBiped.Bip01_R_Finger11") or -1,
		tmpPlayerModel:LookupBone("ValveBiped.Bip01_R_Finger12") or -1,
		tmpPlayerModel:LookupBone("ValveBiped.Bip01_R_Finger2") or -1,
		tmpPlayerModel:LookupBone("ValveBiped.Bip01_R_Finger21") or -1,
		tmpPlayerModel:LookupBone("ValveBiped.Bip01_R_Finger22") or -1,
		tmpPlayerModel:LookupBone("ValveBiped.Bip01_R_Finger3") or -1,
		tmpPlayerModel:LookupBone("ValveBiped.Bip01_R_Finger31") or -1,
		tmpPlayerModel:LookupBone("ValveBiped.Bip01_R_Finger32") or -1,
		tmpPlayerModel:LookupBone("ValveBiped.Bip01_R_Finger4") or -1,
		tmpPlayerModel:LookupBone("ValveBiped.Bip01_R_Finger41") or -1,
		tmpPlayerModel:LookupBone("ValveBiped.Bip01_R_Finger42") or -1,
	}
	info.fingerboneids = fingerboneids
	

	session.errorText = (ply == LocalPlayer()) and "" or session.errorText
	for k,v in pairs(boneids) do
		if v == -1 and k ~= "leftWrist" and k ~= "rightWrist" and k ~= "leftUlna" and k ~= "rightUlna" then
			session.errorText = (ply == LocalPlayer()) and "Missing bone: "..k or session.errorText
			tmpPlayerModel:Remove()
			info.modelName = nil --the calibration stays for the next model
			print("VRMod: FBT Init failed")
			return false
		end
	end

	
	info.modelName = pmname
	
	local boneinfo = {}
	info.boneinfo = boneinfo
	local boneCount = tmpPlayerModel:GetBoneCount()
	info.boneCount = boneCount
	for i = 0, boneCount-1 do
		local parent = tmpPlayerModel:GetBoneParent(i)
		local mtx = tmpPlayerModel:GetBoneMatrix(i) or Matrix()
		local mtxParent = tmpPlayerModel:GetBoneMatrix(parent) or mtx
		local relativePos, relativeAng = WorldToLocal( mtx:GetTranslation(), mtx:GetAngles(), mtxParent:GetTranslation(), mtxParent:GetAngles() )
		boneinfo[i] = {
			name = tmpPlayerModel:GetBoneName(i),
			parent = parent,
			relativePos = relativePos,
			relativeAng = relativeAng,
			offsetAng = zeroAng,
			pos = zeroVec,
			ang = zeroAng,
			targetMatrix = mtx
		}
	end
	
	info.upperLegLen	= ( tmpPlayerModel:GetBoneMatrix(boneids.leftCalf):GetTranslation() - tmpPlayerModel:GetBoneMatrix(boneids.leftThigh):GetTranslation() ):Length()
	info.lowerLegLen	= ( tmpPlayerModel:GetBoneMatrix(boneids.leftFoot):GetTranslation() - tmpPlayerModel:GetBoneMatrix(boneids.leftCalf):GetTranslation() ):Length()
	info.clavicleLen		= ( tmpPlayerModel:GetBoneMatrix(boneids.leftUpperArm):GetTranslation() - tmpPlayerModel:GetBoneMatrix(boneids.leftClavicle):GetTranslation() ):Length()
	info.upperArmLen	= ( tmpPlayerModel:GetBoneMatrix(boneids.leftForearm):GetTranslation() - tmpPlayerModel:GetBoneMatrix(boneids.leftUpperArm):GetTranslation() ):Length()
	info.lowerArmLen	= ( tmpPlayerModel:GetBoneMatrix(boneids.leftHand):GetTranslation() - tmpPlayerModel:GetBoneMatrix(boneids.leftForearm):GetTranslation() ):Length()
	
	_, info.defaultToNeutralClavicleAng = WorldToLocal(zeroVec,Angle(0,90,90),zeroVec,tmpPlayerModel:GetBoneMatrix(boneids.leftClavicle):GetAngles())
	info.defaultLeftFootAngles = tmpPlayerModel:GetBoneMatrix(boneids.leftFoot):GetAngles()
	info.defaultRightFootAngles = tmpPlayerModel:GetBoneMatrix(boneids.rightFoot):GetAngles()
	
	--todo: 3d lut or something better
	local degToBendRightAmount = {} --indices 1 to 182 represent degrees -90 to 90
	info.degToBendRightAmount = degToBendRightAmount
	local degToBendForwardAmount = {}
	info.degToBendForwardAmount = degToBendForwardAmount
	local tmp = { forward = {}, right = {} }
	local tmpboneids = {boneids.pelvis, boneids.spine, boneids.spine1, boneids.spine2, boneids.spine4, boneids.neck, boneids.head}
	for i = 1,402 do 
		local bendForwardAmount = (i>201) and (i-302)*0.4 or 0
		local bendRightAmount = (i<=201) and (i-101)*0.4 or 0
		boneinfo[boneids.spine].offsetAng = Angle( -bendForwardAmount, bendRightAmount, 0)
		boneinfo[boneids.spine1].offsetAng = Angle( bendRightAmount, bendForwardAmount, 0)
		boneinfo[boneids.spine2].offsetAng = Angle( bendRightAmount, bendForwardAmount, 0)
		boneinfo[boneids.spine4].offsetAng = Angle( bendRightAmount, bendForwardAmount, 0)
		boneinfo[boneids.neck].offsetAng = Angle( bendRightAmount, bendForwardAmount, 0)
		for j = 1,7 do
			local info = boneinfo[tmpboneids[j]]
			local parentInfo = boneinfo[info.parent] or info
			local	wpos, wang = LocalToWorld(info.relativePos, info.relativeAng + info.offsetAng, parentInfo.pos, parentInfo.ang)
			info.pos, info.ang = wpos, wang
			if j == 7 then
				if i > 201 then
					tmp.forward[#tmp.forward+1] = { bendForwardAmount, math.deg(math.atan2(wpos.z, wpos.y)) }
				else
					tmp.right[#tmp.right+1] = { bendRightAmount, math.deg(math.atan2(-wpos.x, wpos.y)) }
				end
			end
		end
	end
	for asd = 1,2 do
		local input = (asd==1) and tmp.right or tmp.forward
		local output = (asd==1) and degToBendRightAmount or degToBendForwardAmount
		for i = -90, 90 do
			for j = 1,#input do
				if i >= input[j][2] and i <= input[j+1][2] then
					local prevAmt, prevDeg, nextAmt, nextDeg = input[j][1], input[j][2], input[j+1][1], input[j+1][2]
					output[#output+1] = prevAmt + (nextAmt-prevAmt) * ( (i-prevDeg) / (nextDeg-prevDeg) )
					break
				end
			end
		end
	end
	
	--from here on only the numbers in info.world are used
	for i = 0, boneCount-1 do
		local bone = boneinfo[i]
		bonemath.Prepare(bone)
		bonemath.SetPos(bone, bone.pos)
		bonemath.SetAng(bone, bone.ang)
		bonemath.SetOffset(bone, bone.offsetAng.pitch, bone.offsetAng.yaw, bone.offsetAng.roll)
	end
	
	for _,name in ipairs({"leftThigh", "rightThigh", "leftClavicle", "rightClavicle", "leftUpperArm", "rightUpperArm"}) do
		boneinfo[boneids[name]].isTarget = true
	end
	
	tmpPlayerModel:Remove()
	--ply:SetLOD(0)
end

local function GetSpineBend( tab, val )
	local prev = tab[math.floor(val+91)]
	return prev + ( tab[math.ceil(val+91)] - prev ) * (val%1)
end

--returns true if the target matrices are up to date
local function CalculateBonePositions( ply, info )
	local frameNumber = FrameNumber()
	if info.frameNumber == frameNumber then return true end
	local entry = players[ply]
	local frame = entry and entry.lerpedFrame
	if not frame or not frame.waistPos then return end
	info.frameNumber = frameNumber
	
	--get shortcuts to inputs for the algorithm
	local pelvisTargetPos,		pelvisTargetAng			= LocalToWorld( info.waistCalibrationPos, info.waistCalibrationAng, frame.waistPos, frame.waistAng )
	local headTargetPos,		headTargetAng			= LocalToWorld( info.headCalibrationPos, info.headCalibrationAng, frame.hmdPos, frame.hmdAng )
	local leftHandTargetPos,	leftHandTargetAng		= frame.lefthandPos, frame.lefthandAng
	local rightHandTargetPos,	rightHandTargetAng		= frame.righthandPos, frame.righthandAng
	local leftFootTargetPos,	leftFootTargetAng		= LocalToWorld( info.leftFootCalibrationPos, info.leftFootCalibrationAng, frame.leftfootPos, frame.leftfootAng )
	local rightFootTargetPos,	rightFootTargetAng		= LocalToWorld( info.rightFootCalibrationPos, info.rightFootCalibrationAng, frame.rightfootPos, frame.rightfootAng )
	local upperLegLen			= info.upperLegLen
	local lowerLegLen			= info.lowerLegLen
	local clavicleLen				= info.clavicleLen
	local upperArmLen			= info.upperArmLen
	local lowerArmLen			= info.lowerArmLen
	local defaultToNeutralClavicleAng	= info.defaultToNeutralClavicleAng
	local defaultLeftFootAngles		= info.defaultLeftFootAngles
	local defaultRightFootAngles	= info.defaultRightFootAngles
	local degToBendRightAmount	= info.degToBendRightAmount
	local degToBendForwardAmount	= info.degToBendForwardAmount
	local boneinfo				= info.boneinfo
	local boneCount				= info.boneCount
	local boneids				= info.boneids
	local fingerboneids			= info.fingerboneids
	
	--override pelvis pose
	boneinfo[boneids.pelvis].overridePos, boneinfo[boneids.pelvis].overrideAng = LocalToWorld( zeroVec, pelvisOffsetAng, pelvisTargetPos, pelvisTargetAng )
		
	--add spine rotation, todo: roll
	local headVecRelative = WorldToLocal( headTargetPos, headTargetAng, pelvisTargetPos, pelvisTargetAng ):GetNormalized()
	local bendForwardAmount = GetSpineBend( degToBendForwardAmount, 90-math.deg(math.acos(headVecRelative:Dot(bendForwardAxis))) )
	local bendRightAmount = GetSpineBend( degToBendRightAmount, 90-math.deg(math.acos(headVecRelative:Dot(bendRightAxis))) )
	bonemath.SetOffset( boneinfo[boneids.spine], -bendForwardAmount, bendRightAmount, 0 )
	bonemath.SetOffset( boneinfo[boneids.spine1], bendRightAmount, bendForwardAmount, 0 )
	bonemath.SetOffset( boneinfo[boneids.spine2], bendRightAmount, bendForwardAmount, 0 )
	bonemath.SetOffset( boneinfo[boneids.spine4], bendRightAmount, bendForwardAmount, 0 )
	bonemath.SetOffset( boneinfo[boneids.neck], bendRightAmount, bendForwardAmount, 0 )
		
	--override left and right foot angles
	_,boneinfo[boneids.leftFoot].overrideAng = LocalToWorld( zeroVec, defaultLeftFootAngles, zeroVec, leftFootTargetAng )
	_,boneinfo[boneids.rightFoot].overrideAng = LocalToWorld( zeroVec, defaultRightFootAngles, zeroVec, rightFootTargetAng )
		
	--override left and right hand angles
	boneinfo[boneids.leftHand].overrideAng = leftHandTargetAng
	boneinfo[boneids.rightHand].overrideAng = rightHandTargetAng + Angle(0,0,180)
		
	--override head angles
	_,boneinfo[boneids.head].overrideAng = LocalToWorld( zeroVec, headOffsetAng, zeroVec, headTargetAng )
		
	--set finger offset angles
	local openHandAngles, closedHandAngles = session.openHandAngles, session.closedHandAngles
	for k = 1,30 do
		local info = boneinfo[fingerboneids[k]]
		if not info then continue end
		bonemath.SetFinger(info, frame[fingerKeys[k]], openHandAngles[k], closedHandAngles[k])
	end
		
	--calculate target matrices (and rest of the overrides along the way as the required base positions become known)
	local upperBodyAng
	for i = 0,boneCount-1 do
		local info = boneinfo[i]
		local parentInfo = boneinfo[info.parent] or info
		bonemath.Place(info, parentInfo)
		
		--the rest of the overrides depends on where these ended up
		local wpos, wang
		if info.isTarget then
			bonemath.Write(info)
			wpos, wang = info.targetMatrix:GetTranslation(), info.targetMatrix:GetAngles()
		end
			
		--left thigh pose is known
		if i == boneids.leftThigh then
			local targetVec = (leftFootTargetPos-wpos):GetNormalized()
			local targetVecLen = (leftFootTargetPos-wpos):Length()
			local newAng = targetVec:Angle()
			--rotation
			local mtx = Matrix()
			mtx:SetForward(targetVec)
			mtx:SetUp( targetVec:Cross(leftFootTargetAng:Right()) )
			mtx:SetRight( targetVec:Cross(mtx:GetUp()) )
			local _,targetAngRelative = WorldToLocal(zeroVec,mtx:GetAngles(),zeroVec, newAng)
			newAng:RotateAroundAxis( targetVec, targetAngRelative.roll + 90)
			--contraction
			local a1 = math.deg(math.acos( (upperLegLen*upperLegLen + targetVecLen*targetVecLen - lowerLegLen*lowerLegLen) / (2*upperLegLen*targetVecLen) ))
			if a1 == a1 then
				newAng:RotateAroundAxis(newAng:Up(),-a1)
			end
			info.overrideAng = newAng
			--calf
			local tmp = Angle(newAng.pitch, newAng.yaw, newAng.roll)
			local a23 = 180 - a1 - math.deg(math.acos( (lowerLegLen*lowerLegLen + targetVecLen*targetVecLen - upperLegLen*upperLegLen) / (2*lowerLegLen*targetVecLen) ))
			if a23 == a23 then
				tmp:RotateAroundAxis(tmp:Up(),180-a23)
			end
			boneinfo[boneids.leftCalf].overrideAng = tmp
		end
			
		--right thigh pose is known
		if i == boneids.rightThigh then
			local targetVec = (rightFootTargetPos-wpos):GetNormalized()
			local targetVecLen = (rightFootTargetPos-wpos):Length()
			local newAng = targetVec:Angle()
			--rotation
			local mtx = Matrix()
			mtx:SetForward(targetVec)
			mtx:SetUp( targetVec:Cross(rightFootTargetAng:Right()) )
			mtx:SetRight( targetVec:Cross(mtx:GetUp()) )
			local _,targetAngRelative = WorldToLocal(zeroVec,mtx:GetAngles(),zeroVec, newAng)
			newAng:RotateAroundAxis( targetVec, targetAngRelative.roll + 90)
			--contraction
			local a1 = math.deg(math.acos( (upperLegLen*upperLegLen + targetVecLen*targetVecLen - lowerLegLen*lowerLegLen) / (2*upperLegLen*targetVecLen) ))
			if a1 == a1 then
				newAng:RotateAroundAxis(newAng:Up(),-a1)
			end
			info.overrideAng = newAng
			--calf
			local tmp = Angle(newAng.pitch, newAng.yaw, newAng.roll)
			local a23 = 180 - a1 - math.deg(math.acos( (lowerLegLen*lowerLegLen + targetVecLen*targetVecLen - upperLegLen*upperLegLen) / (2*lowerLegLen*targetVecLen) ))
			if a23 == a23 then
				tmp:RotateAroundAxis(tmp:Up(),180-a23)
			end
			boneinfo[boneids.rightCalf].overrideAng = tmp
		end
			
		--left clavicle pose is known
		if i == boneids.leftClavicle then
			local _, neutralClavicleAng = LocalToWorld( zeroVec, defaultToNeutralClavicleAng, wpos, wang )
			local neutralShoulderPos = wpos + neutralClavicleAng:Forward()*clavicleLen
			local targetShoulderPos = neutralShoulderPos + (leftHandTargetPos-neutralShoulderPos)*0.15
			local targetShoulderPosRelative = WorldToLocal( targetShoulderPos, zeroAng, wpos, neutralClavicleAng )
			local _, newClavicleAng = LocalToWorld(zeroVec, targetShoulderPosRelative:Angle(), zeroVec, neutralClavicleAng)
			info.overrideAng = newClavicleAng
			if boneids.leftClavicle < boneids.rightClavicle then
				_,upperBodyAng = LocalToWorld( zeroVec, Angle(-90,0,-90), zeroVec, neutralClavicleAng)
			end
		end
			
		--right clavicle pose is known
		if i == boneids.rightClavicle then
			local _, neutralClavicleAng = LocalToWorld( zeroVec, defaultToNeutralClavicleAng, wpos, wang )
			local neutralShoulderPos = wpos + neutralClavicleAng:Forward()*clavicleLen
			local targetShoulderPos = neutralShoulderPos + (rightHandTargetPos-neutralShoulderPos)*0.15
			local targetShoulderPosRelative = WorldToLocal( targetShoulderPos, zeroAng, wpos, neutralClavicleAng )
			local _, newClavicleAng = LocalToWorld(zeroVec, targetShoulderPosRelative:Angle(), zeroVec, neutralClavicleAng)
			info.overrideAng = newClavicleAng
			if boneids.rightClavicle < boneids.leftClavicle then
				_,upperBodyAng = LocalToWorld( zeroVec, Angle(90,0,-90), zeroVec, neutralClavicleAng)
			end
		end
			
		--left upperarm pose is known
		if i == boneids.leftUpperArm then
			--upperarm
			local targetPosRelative = WorldToLocal( leftHandTargetPos, zeroAng, wpos, upperBodyAng )
			local targetPosRelativeAng = targetPosRelative:Angle()
			local _, newUpperArmAng = LocalToWorld( zeroVec, targetPosRelativeAng, zeroVec, upperBodyAng )
			--arm roll
			local _,tmp1 = LocalToWorld( zeroVec, Angle(targetPosRelativeAng.pitch,0,-90+30+math.max( (targetPosRelative.z + 20) *1.5, 0)), zeroVec, upperBodyAng )
			local _,tmp2 = WorldToLocal(zeroVec, tmp1, zeroVec, newUpperArmAng)
			newUpperArmAng:RotateAroundAxis(newUpperArmAng:Forward(), tmp2.roll)
			--contraction
			local targetVecLen = (leftHandTargetPos-wpos):Length()
			local a1 = math.deg(math.acos( (upperArmLen*upperArmLen + targetVecLen*targetVecLen - lowerArmLen*lowerArmLen) / (2*upperArmLen*targetVecLen) ))
			if a1 == a1 then
				newUpperArmAng:RotateAroundAxis(newUpperArmAng:Up(),a1)
			end
			info.overrideAng = newUpperArmAng
			--forearm
			local newForearmAng = Angle( newUpperArmAng.pitch, newUpperArmAng.yaw, newUpperArmAng.roll )
			local a23 = 180 - a1 - math.deg(math.acos( (lowerArmLen*lowerArmLen + targetVecLen*targetVecLen - upperArmLen*upperArmLen) / (2*lowerArmLen*targetVecLen) ))
			if a23 == a23 then
				newForearmAng:RotateAroundAxis(newForearmAng:Up(),180+a23)
			end
			boneinfo[boneids.leftForearm].overrideAng = newForearmAng
			--wrist
			local _,handAngRelativeToForearm = WorldToLocal( zeroVec, Angle( leftHandTargetAng.pitch, leftHandTargetAng.yaw, leftHandTargetAng.roll - 90 ), zeroVec, newForearmAng )
			local newWristAng = Angle( newForearmAng.pitch, newForearmAng.yaw, newForearmAng.roll )
			newWristAng:RotateAroundAxis( newWristAng:Forward(), handAngRelativeToForearm.roll )
			if boneids.leftWrist ~= -1 then
				boneinfo[boneids.leftWrist].overrideAng = newWristAng
			end
			--ulna
			if boneids.leftUlna ~= -1 then
				boneinfo[boneids.leftUlna].overrideAng = LerpAngle( 0.5, newForearmAng, newWristAng )
			end
		end
			
		--right upperarm pose is known
		if i == boneids.rightUpperArm then
			--upperarm
			local targetPosRelative = WorldToLocal( rightHandTargetPos, zeroAng, wpos, upperBodyAng )
			local targetPosRelativeAng = targetPosRelative:Angle()
			local _, newUpperArmAng = LocalToWorld( zeroVec, targetPosRelativeAng, zeroVec, upperBodyAng )
			--arm roll
			local _,tmp1 = LocalToWorld( zeroVec, Angle(targetPosRelativeAng.pitch,0,90-30-math.max( (targetPosRelative.z + 20) *1.5, 0)), zeroVec, upperBodyAng )
			local _,tmp2 = WorldToLocal(zeroVec, tmp1, zeroVec, newUpperArmAng)
			newUpperArmAng:RotateAroundAxis(newUpperArmAng:Forward(), 180+tmp2.roll)
			--contraction
			local targetVecLen = (rightHandTargetPos-wpos):Length()
			local a1 = math.deg(math.acos( (upperArmLen*upperArmLen + targetVecLen*targetVecLen - lowerArmLen*lowerArmLen) / (2*upperArmLen*targetVecLen) ))
			if a1 == a1 then
				newUpperArmAng:RotateAroundAxis(newUpperArmAng:Up(),a1)
			end
			info.overrideAng = newUpperArmAng
			--forearm
			local newForearmAng = Angle( newUpperArmAng.pitch, newUpperArmAng.yaw, newUpperArmAng.roll )
			local a23 = 180 - a1 - math.deg(math.acos( (lowerArmLen*lowerArmLen + targetVecLen*targetVecLen - upperArmLen*upperArmLen) / (2*lowerArmLen*targetVecLen) ))
			if a23 == a23 then
				newForearmAng:RotateAroundAxis(newForearmAng:Up(),180+a23)
			end
			boneinfo[boneids.rightForearm].overrideAng = newForearmAng
			--wrist
			local _,handAngRelativeToForearm = WorldToLocal( zeroVec, Angle( rightHandTargetAng.pitch, rightHandTargetAng.yaw, rightHandTargetAng.roll - 90 ), zeroVec, newForearmAng )
			local newWristAng = Angle( newForearmAng.pitch, newForearmAng.yaw, newForearmAng.roll )
			newWristAng:RotateAroundAxis( newWristAng:Forward(), handAngRelativeToForearm.roll )
			if boneids.rightWrist ~= -1 then
				boneinfo[boneids.rightWrist].overrideAng = newWristAng
			end
			--ulna
			if boneids.rightUlna ~= -1 then
				boneinfo[boneids.rightUlna].overrideAng = LerpAngle( 0.5, newForearmAng, newWristAng )
			end
		end

		if info.overridePos then
			bonemath.SetPos(info, info.overridePos)
		end
		if info.overrideAng then
			bonemath.SetAng(info, info.overrideAng)
		end
		bonemath.Write(info)
	end
	
	return true
end

local calibrationModel

--floating instructions to the left of the player, shown until calibration ends
surface.CreateFont( "vrmod_fbt_title", { font = "Roboto", size = 64, weight = 800, antialias = true } )
surface.CreateFont( "vrmod_fbt_text", { font = "Roboto", size = 44, weight = 500, antialias = true } )

local helpLines = {
	"1. Stand inside the T-posed model, facing the same way",
	"2. Line up your head, waist and feet with it",
	"    The white boxes are your trackers",
	"3. Hold still and pull both triggers to finish",
	"    To cancel, walk away or use the menu",
}
local helpWidth, helpHeight = 1160, 498
local errorLine --shown at the bottom of the panel after a failed attempt
local cancelDistance = 60 --units the head can move away from the model before calibration is cancelled
local helpStart, helpPos, helpAng, helpSpeech

local function HideCalibrationHelp()
	helpStart = nil
	if helpSpeech then
		helpSpeech:Remove()
		helpSpeech = nil
	end
end

local function ShowCalibrationHelp()
	HideCalibrationHelp()
	local hmd = session.tracking.hmd
	local yaw = Angle(0, hmd.ang.yaw, 0)
	helpStart = Vector(hmd.pos.x, hmd.pos.y, hmd.pos.z)
	helpPos = helpStart + yaw:Forward()*40 - yaw:Right()*40
	helpAng = Angle(0, (helpStart - helpPos):Angle().yaw + 90, 90) --faces the player
	helpSpeech = vrmod.CreateHelpSpeech("fbt_calibration", helpPos + Vector(0, 0, 17))
end

local function DrawCalibrationHelp()
	if not helpStart then return end
	cam.IgnoreZ(true) --stay readable next to walls
	cam.Start3D2D(helpPos, helpAng, 0.04)
		draw.RoundedBox(24, -helpWidth/2, -helpHeight/2, helpWidth, helpHeight, Color(0, 0, 0, 220))
		draw.SimpleText("Full-body calibration", "vrmod_fbt_title", 0, -helpHeight/2 + 24, Color(120, 200, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		for i = 1,#helpLines do
			draw.SimpleText(helpLines[i], "vrmod_fbt_text", -helpWidth/2 + 40, -helpHeight/2 + 60 + i*58, color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		end
		if errorLine then
			draw.SimpleText(errorLine, "vrmod_fbt_text", -helpWidth/2 + 40, helpHeight/2 - 74, Color(255, 110, 90), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		end
	cam.End3D2D()
	cam.IgnoreZ(false)
end

local maxTrackerDistance = 30 --units between a tracker and its bone, more than this is a tracking problem or the player is not in the model
local blockInputUntil = 0

--the triggers and reload shouldn't fire the weapon while calibrating, including the press that finishes it
hook.Add("VRMod_AllowDefaultAction","vrmod_fbt_calibration",function(action)
	if (calibrationModel or RealTime() < blockInputUntil) and (action == "boolean_primaryfire" or action == "boolean_reload") and session.input[action] then return false end
end)

local function CalibrationFailed(reason)
	errorLine = reason
	surface.PlaySound("buttons/button10.wav")
	print("VRMod: full-body calibration failed: "..reason)
end

--the body is hidden while calibrating and with floating hands, but full-body tracking shows it instead of the hands
local function HideBody() end
function session.UpdateLocalBody()
	local ply = LocalPlayer()
	if not IsValid(ply) then return end
	local tracked = characterInfo[ply] ~= nil and characterInfo[ply].active == true
	local hands = IsValid(session.hands) and session.hands
	if calibrationModel or hands and not tracked then
		ply.RenderOverride = HideBody
	else
		ply.RenderOverride = nil
	end
	if hands then
		hands:SetNoDraw(tracked)
	end
end

local function StopCalibration()
	if not calibrationModel then return end
	if IsValid(calibrationModel) then
		calibrationModel:Remove()
	end
	calibrationModel = nil
	errorLine = nil
	blockInputUntil = RealTime() + 0.5
	HideCalibrationHelp()
	session.UpdateLocalBody()
	hook.Remove("PostDrawTranslucentRenderables","fbt_test_showtrackers")
	hook.Remove("VRMod_Input","fbt_test_input")
end

local function Toggle(enable, chosen)
	net.Start("vrmod_fbt_toggle")
	net.WriteBool(enable)
	if chosen then
		net.WriteBool(true)
	end
	net.SendToServer()
end

--What the player has chosen. Walking and vehicles turn full body off for a while.
local fullBodyWanted = false
local function SetWanted(wanted)
	fullBodyWanted = wanted
	if not wanted then
		hook.Remove("VRMod_Input","fbt_walk")
		hook.Remove("VRMod_EnterVehicle","fbt_entervehicle")
		hook.Remove("VRMod_ExitVehicle","fbt_exitvehicle")
		return
	end
	hook.Add("VRMod_Input","fbt_walk",function( action, pressed )
		if action == "boolean_walk" and not LocalPlayer():InVehicle() then
			Toggle(not pressed)
		end
	end)
	hook.Add("VRMod_EnterVehicle","fbt_entervehicle",function() Toggle(false) end)
	hook.Add("VRMod_ExitVehicle","fbt_exitvehicle",function() Toggle(true) end)
end

--the trackers that SteamVR doesn't see (any more) or that have no role there, and whether there is any at all
local trackerNames = { { "pose_waist", "waist" }, { "pose_leftfoot", "left foot" }, { "pose_rightfoot", "right foot" } }
local function MissingTrackers()
	local missing = {}
	for _,v in ipairs(trackerNames) do
		local pose = session.tracking[v[1]]
		if not pose or RealTime() - (pose.movedAt or 0) > 2 then
			missing[#missing+1] = v[2]
		end
	end
	return missing, #missing < #trackerNames
end

--The roles in SteamVR are easily mixed up. Somebody who stands upright has the waist above the feet, and the left foot
--on the left, so they are told apart by that.
--session.trackerRoles[name in SteamVR] = what it is used as, or nil if they are the same
local function AssignTrackers(yaw)
	local tracking, found = session.tracking, {}
	for _,v in ipairs(trackerNames) do
		found[#found+1] = { role = v[1], pose = tracking[v[1]] }
	end
	table.sort(found, function(a, b) return a.pose.pos.z > b.pose.pos.z end)
	local waist, left, right = found[1], found[2], found[3]
	local forward = Angle(0,yaw,0)
	if waist.pose.pos.z - left.pose.pos.z < 10 then return end --a foot is up or they lie on the floor: can't tell
	if (left.pose.pos-right.pose.pos):Dot(forward:Right()) > 0 then
		left, right = right, left
	end
	local rolesBefore = session.trackerRoles
	local before = { tracking.pose_waist, tracking.pose_leftfoot, tracking.pose_rightfoot }
	local now = { [waist.role] = "pose_waist", [left.role] = "pose_leftfoot", [right.role] = "pose_rightfoot" }
	local roles, changed = {}, false
	for _,v in ipairs(trackerNames) do
		local used = session.trackerRoles and session.trackerRoles[v[1]] or v[1]
		roles[v[1]] = now[used]
		changed = changed or now[used] ~= v[1]
	end
	session.trackerRoles = changed and roles or nil
	tracking.pose_waist, tracking.pose_leftfoot, tracking.pose_rightfoot = waist.pose, left.pose, right.pose
	return function() --takes it back
		session.trackerRoles = rolesBefore
		tracking.pose_waist, tracking.pose_leftfoot, tracking.pose_rightfoot = before[1], before[2], before[3]
	end
end

local function Calibrate()
	StopCalibration() --in case the previous one wasn't finished
	local ply = LocalPlayer()
	calibrationModel = ClientsideModel(session.GetPlayerModel(ply))
	session.UpdateLocalBody()
	calibrationModel:SetPos( Vector(session.tracking.hmd.pos.x, session.tracking.hmd.pos.y, ply:GetPos().z) )
	calibrationModel:SetAngles( Angle(0, session.tracking.hmd.ang.yaw, 0) )
	ShowCalibrationHelp()
	hook.Add("PostDrawTranslucentRenderables","fbt_test_showtrackers",function(depth, sky)
		if depth or sky then return end
		if IsValid(calibrationModel) and session.tracking.hmd then
			local offset = session.tracking.hmd.pos - calibrationModel:GetPos()
			if offset:Length2D() > cancelDistance then
				StopCalibration()
				surface.PlaySound("buttons/button10.wav")
				return
			end
		end
		if not session.sixPoints then return end --the trackers are gone as soon as vr is exited, the exit hook runs later
		render.SetColorMaterial()
		render.DrawBox( session.tracking.pose_waist.pos, session.tracking.pose_waist.ang, Vector(-1,-1,-1), Vector(1,1,1) )
		render.DrawBox( session.tracking.pose_leftfoot.pos, session.tracking.pose_leftfoot.ang, Vector(-1,-1,-1), Vector(1,1,1) )
		render.DrawBox( session.tracking.pose_rightfoot.pos, session.tracking.pose_rightfoot.ang, Vector(-1,-1,-1), Vector(1,1,1) )
		DrawCalibrationHelp()
	end)
	hook.Add("VRMod_Input","fbt_test_input",function( action, pressed )
		if not pressed then return end
		local bothTriggers = (action == "boolean_primaryfire" or action == "boolean_left_primaryfire") and session.input.boolean_primaryfire and session.input.boolean_left_primaryfire
		if action == "boolean_reload" or bothTriggers then
			local ply = LocalPlayer()
			if not session.sixPoints then
				CalibrationFailed("Not all trackers are on")
				return
			end
			if Init( ply ) == false then
				CalibrationFailed("This player model is not supported")
				return
			end
			local undoRoles = AssignTrackers(calibrationModel:GetAngles().yaw)
			local boneids = characterInfo[ply].boneids
			calibrationModel:SetupBones()
			local offsets = {}
			for k,v in ipairs({ {"head", "hmd", "Head"}, {"pelvis", "pose_waist", "Waist"}, {"leftFoot", "pose_leftfoot", "Left foot"}, {"rightFoot", "pose_rightfoot", "Right foot"} }) do
				local pose = session.tracking[v[2]]
				local pos, ang = WorldToLocal( calibrationModel:GetBoneMatrix(boneids[v[1]]):GetTranslation(), calibrationModel:GetAngles(), pose.pos, pose.ang )
				if pos:Length() > maxTrackerDistance then
					if undoRoles then
						undoRoles() --the last calibration may still be in use
					end
					CalibrationFailed(v[3].." is too far from the model")
					return
				end
				offsets[k] = {pos, ang}
			end
			net.Start( "vrmod_fbt_cal" )
			net.WriteBool(false)
			for k,v in ipairs(offsets) do
				net.WriteVector( v[1] ) net.WriteAngle( v[2] )
			end
			net.SendToServer()
			StopCalibration()
			surface.PlaySound("garrysmod/content_downloaded.wav")
			SetWanted(true)
		end
	end)
end

local function Stop( ply )
	if not ply then return end
	local info = characterInfo[ply]
	if not info then return end
	info.active = nil
	if not IsValid(ply) then return end
	for k,v in pairs(ply:GetCallbacks("BuildBonePositions")) do
		ply:RemoveCallback("BuildBonePositions", k)
	end
	if ply == LocalPlayer() then
		hook.Remove("PrePlayerDraw","fbt_test_preplayerdraw")
		if info.boneids then
			ply:ManipulateBoneScale( info.boneids.head, Vector(1,1,1) )
		end
		session.UpdateLocalBody()
	end
end

local function Start( ply )
	if not players[ply] then return end
	if not characterInfo[ply] or not characterInfo[ply].headCalibrationPos then
		--the standard character system stays on until the server replies
		print("VRMod: Attempt to start FBT without calibration data, requesting...")
		net.Start( "vrmod_fbt_cal" )
		net.WriteBool(true)
		net.WriteEntity(ply)
		net.SendToServer()
		return
	end
	session.StopCharacterSystem( ply )
	Stop( ply ) --in case it's already running
	if Init( ply ) == false then
		session.StartCharacterSystem( ply )
		return
	end
	local info = characterInfo[ply]
	info.active = true
	info.frameNumber = nil
	local boneinfo, boneCount = info.boneinfo, info.boneCount
	ply:AddCallback("BuildBonePositions", function(ent, numbones)
		if ply:GetBoneCount() ~= boneCount then return end --the model has just changed, see playermodel.lua
		if not CalculateBonePositions(ply, info) then return end --no trackers
		for i = 0,boneCount-1 do
			if ply:GetBoneMatrix(i) then --prevent unwritable bone errors (happens sometimes in front of mirrors)
				ply:SetBoneMatrix(i, boneinfo[i].targetMatrix )
			end
		end
	end)
	if ply == LocalPlayer() then session.UpdateLocalBody() end
	--hide head in first person (tried doing it in buildbonepositions, right eye glitched in proximity of mirrors)
	if ply == LocalPlayer() then
		hook.Add("PrePlayerDraw","fbt_test_preplayerdraw",function( player )
			if player ~= ply then return end
			if not session.UpdateOwnHead( ply, info.boneids.head ) then return end
			ply:SetupBones()
			if ply:GetBoneCount() ~= info.boneCount then return end --the model has just changed, see playermodel.lua
			session.HideOwnHead( ply, info.boneids.head )
		end)
	end
end

session.StartFullBodyTracking = Start

--from the menu: starts it, or says what is missing
function session.CalibrateBody()
	if calibrationModel then return end
	local missing = MissingTrackers()
	if session.sixPoints and #missing == 0 then
		Calibrate()
		return
	end
	surface.PlaySound("buttons/button10.wav")
	notification.AddLegacy("SteamVR doesn't see a tracker for: "..table.concat(missing, ", ")..". Turn it on or give it that role in SteamVR", NOTIFY_ERROR, 10)
end

function session.CalibrateBodyTitle()
	local missing, any = MissingTrackers()
	if #missing == 0 then return "Calibrate body" end
	return "Calibrate body: "..(any and "no "..table.concat(missing, ", no ") or "no trackers")
end

hook.Add("VRMod_OpenQuickMenu", "fbtcal", function()
	for _,name in ipairs({"Calibrate Full-body Tracking", "Body tracker missing", "Cancel calibration", "Turn off full body", "Turn on full body"}) do
		vrmod.RemoveInGameMenuItem(name)
	end
	if calibrationModel then
		vrmod.AddInGameMenuItem("Cancel calibration", 5, 0, StopCalibration)
	elseif session.sixPoints then
		vrmod.AddInGameMenuItem("Calibrate Full-body Tracking", 5, 0, function()
			Calibrate()
		end)
	else
		local _, any = MissingTrackers()
		if any then --somebody wants to use it, but one is off
			vrmod.AddInGameMenuItem("Body tracker missing", 5, 0, session.CalibrateBody)
		end
	end
	local info = characterInfo[LocalPlayer()]
	if not info or not info.headCalibrationPos then return end
	if fullBodyWanted then
		vrmod.AddInGameMenuItem("Turn off full body", 5, 1, function()
			SetWanted(false)
			Toggle(false, true)
		end)
	elseif session.sixPoints then
		vrmod.AddInGameMenuItem("Turn on full body", 5, 1, function() --the last calibration is still known
			local tracking = session.tracking
			if session.trackerRoles and tracking.pose_waist.pos.z < math.max(tracking.pose_leftfoot.pos.z, tracking.pose_rightfoot.pos.z) then
				Calibrate() --the roles in SteamVR have been changed since then
				return
			end
			SetWanted(true)
			if not LocalPlayer():InVehicle() then
				Toggle(true)
			end
		end)
	end
end)

net.Receive( "vrmod_fbt_cal", function()
	local ply = net.ReadEntity()
	if not IsValid(ply) then return end
	state.Track(ply)
	local info = characterInfo[ply] or {}
	characterInfo[ply] = info
	info.headCalibrationPos, info.headCalibrationAng = net.ReadVector(), net.ReadAngle()
	info.waistCalibrationPos, info.waistCalibrationAng = net.ReadVector(), net.ReadAngle()
	info.leftFootCalibrationPos, info.leftFootCalibrationAng = net.ReadVector(), net.ReadAngle()
	info.rightFootCalibrationPos, info.rightFootCalibrationAng = net.ReadVector(), net.ReadAngle()
	Start( ply )
end)
	
net.Receive( "vrmod_fbt_toggle", function()
	local ply = net.ReadEntity()
	if not IsValid(ply) then return end
	if net.ReadBool() then
		Start( ply )
	else
		Stop( ply )
		session.StartCharacterSystem( ply )
	end
end)

hook.Add("VRMod_Exit","vrmod_fbtstop",function(ply, steamid, known)
	if known == nil then --the hook was run by something else
		known = ply or state.FindPlayer(steamid)
	end
	Stop( known )
	if ply ~= LocalPlayer() then return end
	StopCalibration()
	if not session.active then --this hook also runs on death, but then vr continues after respawning
		SetWanted(false)
	end
end)

hook.Add("VRMod_PlayerRebound","vrmod_fbt",function(ply)
	local info = characterInfo[ply]
	if info and info.active then
		Start( ply )
	end
end)
