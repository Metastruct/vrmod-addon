if CLIENT then

	local state = vrmod.state
	local session, players = state.session, state.players
	session.characterYaw = 0
	
	local convars = vrmod.GetConvars()
	local bonemath = state.bonemath
	
	session.defaultOpenHandAngles = {
		--left hand
		Angle(0,0,0), Angle(0,-40,0), Angle(0,0,0), --finger 0
		Angle(0,30,0), Angle(0,10,0), Angle(0,0,0), --finger 1
		Angle(0,30,0), Angle(0,10,0), Angle(0,0,0), --finger 2
		Angle(0,30,0), Angle(0,10,0), Angle(0,0,0), --finger 3
		Angle(0,30,0), Angle(0,10,0), Angle(0,0,0), --finger 4
		--right hand
		Angle(0,0,0), Angle(0,-40,0), Angle(0,0,0),
		Angle(0,30,0), Angle(0,10,0), Angle(0,0,0),
		Angle(0,30,0), Angle(0,10,0), Angle(0,0,0),
		Angle(0,30,0), Angle(0,10,0), Angle(0,0,0),
		Angle(0,30,0), Angle(0,10,0), Angle(0,0,0),
	}
	
	session.defaultClosedHandAngles = {
		Angle(30,0,0), Angle(0,0,0), Angle(0,30,0),
		Angle(0,-50,-10), Angle(0,-90,0), Angle(0,-70,0),
		Angle(0,-35.-8,0), Angle(0,-80,0), Angle(0,-70,0),
		Angle(0,-26.5,4.8), Angle(0,-70,0), Angle(0,-70,0),
		Angle(0,-30,12.7), Angle(0,-70,0), Angle(0,-70,0),
		--
		Angle(-30,0,0), Angle(0,0,0), Angle(0,30,0),
		Angle(0,-50,10), Angle(0,-90,0), Angle(0,-70,0),
		Angle(0,-35.8,0), Angle(0,-80,0), Angle(0,-70,0),
		Angle(0,-26.5,-4.8), Angle(0,-70,0), Angle(0,-70,0),
		Angle(0,-30,-12.7), Angle(0,-70,0), Angle(0,-70,0),
	}
	
	session.zeroHandAngles = {
		Angle(0,0,0), Angle(0,0,0), Angle(0,0,0),
		Angle(0,0,0), Angle(0,0,0), Angle(0,0,0),
		Angle(0,0,0), Angle(0,0,0), Angle(0,0,0),
		Angle(0,0,0), Angle(0,0,0), Angle(0,0,0),
		Angle(0,0,0), Angle(0,0,0), Angle(0,0,0),
		Angle(0,0,0), Angle(0,0,0), Angle(0,0,0),
		Angle(0,0,0), Angle(0,0,0), Angle(0,0,0),
		Angle(0,0,0), Angle(0,0,0), Angle(0,0,0),
		Angle(0,0,0), Angle(0,0,0), Angle(0,0,0),
		Angle(0,0,0), Angle(0,0,0), Angle(0,0,0),
	}
	
	session.openHandAngles = session.defaultOpenHandAngles
	session.closedHandAngles = session.defaultClosedHandAngles
	local trackedOpenHandAngles, trackedClosedHandAngles = session.defaultOpenHandAngles, session.defaultClosedHandAngles
	
	----------------------------------------------------------------------------------------------------------------------------------------------------

	local characterInfo = state.Cache("character") --stays when the player exits vr so that the model doesn't have to be processed again
	local activePlayers = state.Cache("character_active")
	local fullBodyInfo = state.Cache("fbt") --see full_body.lua
	
	local zeroVec, zeroAng = Vector(), Angle()
	local headOffsetAng = Angle(-80,0,90)
	
	local fingerKeys = {} --name of the frame field for each finger bone
	for i = 1,30 do
		fingerKeys[i] = "finger"..math.floor((i-1)/3+1)
	end
	
	local function RecursiveBoneTable2(ent, parentbone, infotab, ordertab, notfirst)
		local bones = notfirst and ent:GetChildBones(parentbone) or {parentbone}
		for k,v in pairs(bones) do
			local n = ent:GetBoneName(v)
			local boneparent = ent:GetBoneParent(v)
			local parentmat = ent:GetBoneMatrix(boneparent) --getboneposition doesnt work for all bones! but matrix seems to
			local childmat = ent:GetBoneMatrix(v)
			local parentpos, parentang = parentmat:GetTranslation(), parentmat:GetAngles()
			local childpos, childang = childmat:GetTranslation(), childmat:GetAngles()
			local relpos, relang = WorldToLocal(childpos, childang, parentpos, parentang)
			infotab[v] = {name = n, parent = boneparent, relativePos = relpos, relativeAng = relang, targetMatrix = Matrix()}
			bonemath.Prepare(infotab[v])
			ordertab[#ordertab+1] = v
		end
		for k,v in pairs(bones) do
			RecursiveBoneTable2(ent, v, infotab, ordertab, true)
		end
	end
	
	local function UpdateIK(ply, entry, charinfo)
		local boneinfo = charinfo.boneinfo
		local bones = charinfo.bones
		local frame = entry.lerpedFrame
		local inVehicle = ply:InVehicle()
		local plyAng = inVehicle and ply:GetVehicle():GetAngles() or Angle(0,frame.characterYaw,0)
		if inVehicle then
			_,plyAng = LocalToWorld(zeroVec,Angle(0,90,0),zeroVec, plyAng)
		end
		--alt head
		if entry.characterAltHead then
			local tmp1, tmp2 = WorldToLocal(zeroVec,frame.hmdAng,zeroVec,Angle(0,frame.characterYaw,0))
			ply:ManipulateBoneAngles( bones.b_head, Angle(-tmp2.roll,-tmp2.pitch,tmp2.yaw) )
		end
		--****************** CROUCHING ******************
		if not inVehicle then
			local headHeight = frame.hmdPos.z + (frame.hmdAng:Forward()*-3).z
			local cutAmount = math.Clamp(charinfo.preRenderPos.z+charinfo.characterEyeHeight - headHeight,0,40)
			--spine
			local spineTargetLen = charinfo.spineLen - cutAmount*0.5
			local a1 = math.acos(spineTargetLen/charinfo.spineLen)
			charinfo.horizontalCrouchOffset = math.sin(a1) * charinfo.spineLen
			ply:ManipulateBoneAngles(bones.b_spine, Angle(0,math.deg(a1),0))
			--legs
			charinfo.verticalCrouchOffset = cutAmount*0.5
			local legTargetLen = charinfo.upperLegLen+charinfo.lowerLegLen - charinfo.verticalCrouchOffset*0.8 --actually cut slightly less or it looks like the legs float with the player anim
			local a1 = math.deg(math.acos( (charinfo.upperLegLen*charinfo.upperLegLen + legTargetLen*legTargetLen - charinfo.lowerLegLen*charinfo.lowerLegLen) / (2*charinfo.upperLegLen*legTargetLen) ))
			local a23 = 180 - a1 - math.deg(math.acos( (charinfo.lowerLegLen*charinfo.lowerLegLen + legTargetLen*legTargetLen - charinfo.upperLegLen*charinfo.upperLegLen) / (2*charinfo.lowerLegLen*legTargetLen) ))
			if a1 ~= a1 or a23 ~= a23 then
				a1 = 0
				a23 = 180
			end
			ply:ManipulateBoneAngles( bones.b_leftCalf, Angle(0,-(a23-180),0) )
			ply:ManipulateBoneAngles( bones.b_leftThigh, Angle(0,-a1,0) )
			ply:ManipulateBoneAngles( bones.b_rightCalf, Angle(0,-(a23-180),0) )
			ply:ManipulateBoneAngles( bones.b_rightThigh, Angle(0,-a1,0) )
			ply:ManipulateBoneAngles( bones.b_leftFoot, Angle(0,(-a1),0) )
			ply:ManipulateBoneAngles( bones.b_rightFoot, Angle(0,(-a1),0) )
		else
			ply:ManipulateBoneAngles( bones.b_spine, Angle(0,0,0))
			ply:ManipulateBoneAngles( bones.b_leftCalf, Angle(0,0,0) )
			ply:ManipulateBoneAngles( bones.b_leftThigh, Angle(0,0,0) )
			ply:ManipulateBoneAngles( bones.b_rightCalf, Angle(0,0,0) )
			ply:ManipulateBoneAngles( bones.b_rightThigh, Angle(0,0,0) )
			ply:ManipulateBoneAngles( bones.b_leftFoot, Angle(0,0,0) )
			ply:ManipulateBoneAngles( bones.b_rightFoot, Angle(0,0,0) )
		end
		--****************** LEFT ARM ******************
		local L_TargetPos = frame.lefthandPos
		local L_TargetAng = frame.lefthandAng
		local mtx = ply:GetBoneMatrix(bones.b_leftClavicle)
		local L_ClaviclePos = mtx and mtx:GetTranslation() or Vector()
		charinfo.L_ClaviclePos = L_ClaviclePos
		--Calculate LEFT clavicle target angle
		local tmp1 = L_ClaviclePos + plyAng:Right()*-charinfo.clavicleLen --neutral shoulder position
		local tmp2 = tmp1 + (L_TargetPos-tmp1)*0.15 --desired shoulder position
		local L_ClavicleTargetAng
		if not inVehicle then
			L_ClavicleTargetAng = (tmp2-L_ClaviclePos):Angle()
		else
			_,L_ClavicleTargetAng = LocalToWorld(zeroVec,WorldToLocal(tmp2-L_ClaviclePos,zeroAng,zeroVec,plyAng):Angle(),zeroVec,plyAng)
		end
		L_ClavicleTargetAng:RotateAroundAxis(L_ClavicleTargetAng:Forward(),90)
		--
		local L_UpperarmPos = L_ClaviclePos + L_ClavicleTargetAng:Forward()*charinfo.clavicleLen
		local L_TargetVec = (L_TargetPos)-L_UpperarmPos
		local L_TargetVecLen = L_TargetVec:Length()
		local L_TargetVecAng, L_TargetVecAngLocal
		if not inVehicle then
			L_TargetVecAng = L_TargetVec:Angle()
		else
			L_TargetVecAngLocal = WorldToLocal(L_TargetVec, zeroAng,zeroVec, plyAng):Angle()
			_,L_TargetVecAng = LocalToWorld(Vector(),L_TargetVecAngLocal,zeroVec,plyAng)
		end
		--Calculate LEFT upperarm target angle
		local L_UpperarmTargetAng = Angle(L_TargetVecAng.pitch,L_TargetVecAng.yaw, L_TargetVecAng.roll) --copy to avoid weirdness
		local tmp
		if not inVehicle then
			tmp = Angle(L_TargetVecAng.pitch, frame.characterYaw, -90)
		else
			_,tmp = LocalToWorld(Vector(),Angle(L_TargetVecAngLocal.pitch, 0, -90),zeroVec,plyAng)
		end
		local tpos, tang = WorldToLocal(zeroVec,tmp,zeroVec,L_TargetVecAng)
		L_UpperarmTargetAng:RotateAroundAxis(L_UpperarmTargetAng:Forward(),tang.roll)
		local a1 = math.deg(math.acos( (charinfo.upperArmLen*charinfo.upperArmLen + L_TargetVecLen*L_TargetVecLen - charinfo.lowerArmLen*charinfo.lowerArmLen) / (2*charinfo.upperArmLen*L_TargetVecLen) ))
		if a1 == a1 then
			L_UpperarmTargetAng:RotateAroundAxis(L_UpperarmTargetAng:Up(),a1)
		end
		local test
		if not inVehicle then
			test = ((L_TargetPos.z - (L_UpperarmPos.z)) + 20) *1.5
		else
			test = ( (L_TargetPos - L_UpperarmPos):Dot(plyAng:Up())  + 20) *1.5
		end
		if test < 0 then
			test = 0
		end
		L_UpperarmTargetAng:RotateAroundAxis(L_TargetVec:GetNormalized(),30 + test)
		--Calculate LEFT forearm target angle
		local L_ForearmTargetAng = Angle(L_UpperarmTargetAng.pitch,L_UpperarmTargetAng.yaw, L_UpperarmTargetAng.roll)
		local a23 = 180 - a1 - math.deg(math.acos( (charinfo.lowerArmLen*charinfo.lowerArmLen + L_TargetVecLen*L_TargetVecLen - charinfo.upperArmLen*charinfo.upperArmLen) / (2*charinfo.lowerArmLen*L_TargetVecLen) ))
		if a23 == a23 then
			L_ForearmTargetAng:RotateAroundAxis(L_ForearmTargetAng:Up(),180+a23)
		end
		--Calculate LEFT wrist and ulna angle
		local tmp = Angle(L_TargetAng.pitch, L_TargetAng.yaw, L_TargetAng.roll - 90)
		local tpos, tang = WorldToLocal(zeroVec,tmp,zeroVec,L_ForearmTargetAng)
		local L_WristTargetAng = Angle(L_ForearmTargetAng.pitch, L_ForearmTargetAng.yaw, L_ForearmTargetAng.roll)
		L_WristTargetAng:RotateAroundAxis(L_WristTargetAng:Forward(),tang.roll)
		local L_UlnaTargetAng = LerpAngle(0.5,L_ForearmTargetAng,L_WristTargetAng)
		--****************** RIGHT ARM ******************
		local R_TargetPos = frame.righthandPos
		local R_TargetAng = frame.righthandAng
		local mtx = ply:GetBoneMatrix(bones.b_rightClavicle)
		local R_ClaviclePos = mtx and mtx:GetTranslation() or Vector()
		charinfo.R_ClaviclePos = R_ClaviclePos
		--Calculate RIGHT clavicle target angle
		local tmp1 = R_ClaviclePos + plyAng:Right()*charinfo.clavicleLen
		local tmp2 = tmp1 + (R_TargetPos-tmp1)*0.15
		local R_ClavicleTargetAng
		if not inVehicle then
			R_ClavicleTargetAng = (tmp2-R_ClaviclePos):Angle()
		else
			_,R_ClavicleTargetAng = LocalToWorld(Vector(),WorldToLocal(tmp2-R_ClaviclePos,zeroAng,zeroVec,plyAng):Angle(),zeroVec,plyAng)
		end
		R_ClavicleTargetAng:RotateAroundAxis(R_ClavicleTargetAng:Forward(),90)
		--
		local R_UpperarmPos = R_ClaviclePos + R_ClavicleTargetAng:Forward()*charinfo.clavicleLen
		local R_TargetVec = (R_TargetPos)-R_UpperarmPos
		local R_TargetVecLen = R_TargetVec:Length()
		local R_TargetVecAng, R_TargetVecAngLocal
		if not inVehicle then
			R_TargetVecAng = R_TargetVec:Angle()
		else
			R_TargetVecAngLocal = WorldToLocal(R_TargetVec, zeroAng,zeroVec, plyAng):Angle()
			_,R_TargetVecAng = LocalToWorld(Vector(),R_TargetVecAngLocal,zeroVec,plyAng)
		end
		--Calculate RIGHT upperarm target angle
		local R_UpperarmTargetAng = Angle(R_TargetVecAng.pitch,R_TargetVecAng.yaw, R_TargetVecAng.roll)
		R_UpperarmTargetAng:RotateAroundAxis(R_TargetVec, 180)
		local tmp
		if not inVehicle then
			tmp = Angle(R_TargetVecAng.pitch, frame.characterYaw, 90)
		else
			_,tmp = LocalToWorld(Vector(),Angle(R_TargetVecAngLocal.pitch, 0, 90),zeroVec,plyAng)
		end
		local tpos, tang = WorldToLocal(zeroVec,tmp,zeroVec,R_TargetVecAng)
		R_UpperarmTargetAng:RotateAroundAxis(R_UpperarmTargetAng:Forward(),tang.roll)
		local a1 = math.deg(math.acos( (charinfo.upperArmLen*charinfo.upperArmLen + R_TargetVecLen*R_TargetVecLen - charinfo.lowerArmLen*charinfo.lowerArmLen) / (2*charinfo.upperArmLen*R_TargetVecLen) ))
		if a1 == a1 then
			R_UpperarmTargetAng:RotateAroundAxis(R_UpperarmTargetAng:Up(),a1)
		end
		local test
		if not inVehicle then
			test = ((R_TargetPos.z - (R_UpperarmPos.z)) + 20) *1.5
		else
			test = ( (R_TargetPos - R_UpperarmPos):Dot(plyAng:Up())  + 20) *1.5
		end
		if test < 0 then
			test = 0
		end
		R_UpperarmTargetAng:RotateAroundAxis(R_TargetVec:GetNormalized(),-(30 + test))
		--Calculate RIGHT forearm target angle
		local R_ForearmTargetAng = Angle(R_UpperarmTargetAng.pitch,R_UpperarmTargetAng.yaw, R_UpperarmTargetAng.roll)
		local a23 = 180 - a1 - math.deg(math.acos( (charinfo.lowerArmLen*charinfo.lowerArmLen + R_TargetVecLen*R_TargetVecLen - charinfo.upperArmLen*charinfo.upperArmLen) / (2*charinfo.lowerArmLen*R_TargetVecLen) ))
		if a23 == a23 then
			R_ForearmTargetAng:RotateAroundAxis(R_ForearmTargetAng:Up(),180+a23)
		end
		--Calculate RIGHT wrist and ulna angle
		local tmp = Angle(R_TargetAng.pitch, R_TargetAng.yaw, R_TargetAng.roll - 90)
		local tpos, tang = WorldToLocal(zeroVec,tmp,zeroVec,R_ForearmTargetAng)
		local R_WristTargetAng = Angle(R_ForearmTargetAng.pitch, R_ForearmTargetAng.yaw, R_ForearmTargetAng.roll)
		R_WristTargetAng:RotateAroundAxis(R_WristTargetAng:Forward(),tang.roll)
		local R_UlnaTargetAng = LerpAngle(0.5,R_ForearmTargetAng,R_WristTargetAng)
		--set absolute override angles for the relevant bones
		boneinfo[bones.b_leftClavicle].overrideAng = L_ClavicleTargetAng
		boneinfo[bones.b_leftUpperarm].overrideAng = L_UpperarmTargetAng
		boneinfo[bones.b_leftHand].overrideAng = L_TargetAng
		boneinfo[bones.b_rightClavicle].overrideAng = R_ClavicleTargetAng
		boneinfo[bones.b_rightUpperarm].overrideAng = R_UpperarmTargetAng
		boneinfo[bones.b_rightHand].overrideAng = R_TargetAng + Angle(0,0,180)
		if bones.b_leftWrist and boneinfo[bones.b_leftWrist] and bones.b_leftUlna and boneinfo[bones.b_leftUlna] then
			boneinfo[bones.b_leftForearm].overrideAng = L_ForearmTargetAng
			boneinfo[bones.b_leftWrist].overrideAng = L_WristTargetAng
			boneinfo[bones.b_leftUlna].overrideAng = L_UlnaTargetAng
			boneinfo[bones.b_rightForearm].overrideAng = R_ForearmTargetAng
			boneinfo[bones.b_rightWrist].overrideAng = R_WristTargetAng
			boneinfo[bones.b_rightUlna].overrideAng = R_UlnaTargetAng
		else
			boneinfo[bones.b_leftForearm].overrideAng = L_UlnaTargetAng
			boneinfo[bones.b_rightForearm].overrideAng = R_UlnaTargetAng
		end
		--set finger offset angles
		local fingers, openHandAngles, closedHandAngles = bones.fingers, session.openHandAngles, session.closedHandAngles
		for k = 1,30 do
			local info = boneinfo[fingers[k]]
			if not info then continue end
			bonemath.SetFinger(info, frame[fingerKeys[k]], openHandAngles[k], closedHandAngles[k])
		end
		--calculate target matrices
		local boneorder = charinfo.boneorder
		for i = 1,#boneorder do
			local bone = boneorder[i]
			local info = boneinfo[bone]
			if bone == bones.b_leftClavicle then
				bonemath.SetPos(info, L_ClaviclePos)
			elseif bone == bones.b_rightClavicle then
				bonemath.SetPos(info, R_ClaviclePos)
			else
				bonemath.Place(info, boneinfo[info.parent])
			end
			if info.overrideAng ~= nil then
				bonemath.SetAng(info, info.overrideAng)
			end
			bonemath.Write(info)
		end
	end
	
	
	
	--Some controllers have no finger tracking and report nonsense, always the same. Their fingers stay straight.
	--Controllers that have it can report nonsense too for a moment after starting, so wait before giving up on
	--them, and take the fingers back as soon as there is a good value.
	local function FingersValid(skeleton)
		local curls = skeleton and skeleton.fingerCurls
		if not curls then return false end
		for k,v in pairs(curls) do
			if not (v >= -0.01 and v <= 1.01) or (k==3 and v == 0.75) then return false end --"not" because of nan
		end
		return true
	end
	
	local function SetFingersStraight(straight)
		session.defaultOpenHandAngles = straight and session.zeroHandAngles or trackedOpenHandAngles
		session.defaultClosedHandAngles = straight and session.zeroHandAngles or trackedClosedHandAngles
		session.openHandAngles = session.defaultOpenHandAngles
		session.closedHandAngles = session.defaultClosedHandAngles
		local held = session.currentvmi and session.currentvmi.closedHandAngles --the weapon holds the right hand's fingers
		if session.usingWorldModels then held = session.zeroHandAngles end
		if held and not straight then
			vrmod.SetRightHandOpenFingerAngles(held)
			vrmod.SetRightHandClosedFingerAngles(held)
		end
	end
	
	local function ValidateFingerTracking()
		local bad, straight = 0, false
		timer.Create("vrutil_timer_validatefingertracking",0.1,0,function()
			local left, right = session.tracking.pose_lefthand, session.tracking.pose_righthand
			if not left or not right or left.simulatedPos ~= nil or right.simulatedPos ~= nil then return end
			if FingersValid(session.input.skeleton_lefthand) and FingersValid(session.input.skeleton_righthand) then
				timer.Remove("vrutil_timer_validatefingertracking")
				if straight then SetFingersStraight(false) end
				return
			end
			bad = bad + 1
			if bad == 30 then
				straight = true
				SetFingersStraight(true)
			end
		end)
	end
	
	local function CharacterInit(ply)
		local pmname = session.GetPlayerModel(ply)
		if characterInfo[ply] and characterInfo[ply].modelName == pmname then
			return
		end
		
		if ply == LocalPlayer() then
			ValidateFingerTracking()
		end
		
		local charinfo = {
			preRenderPos = Vector(0,0,0),
			renderPos = Vector(0,0,0),
			characterHeadToHmdDist = 0,
			characterEyeHeight = 0,
			bones = {},
			boneinfo = {},
			boneorder = {},
			verticalCrouchOffset = 0,
			horizontalCrouchOffset = 0,
		}
		characterInfo[ply] = charinfo
		
		ply:SetLOD(0)
		
		local cm = ClientsideModel(pmname)
		cm:SetPos(LocalPlayer():GetPos())
		cm:SetAngles(Angle(0,0,0))
		cm:SetupBones()
		
		local boneNames = {
			b_leftClavicle = "ValveBiped.Bip01_L_Clavicle",
			b_leftUpperarm = "ValveBiped.Bip01_L_UpperArm",
			b_leftForearm = "ValveBiped.Bip01_L_Forearm",
			b_leftHand = "ValveBiped.Bip01_L_Hand",
			b_leftWrist = "ValveBiped.Bip01_L_Wrist",
			b_leftUlna = "ValveBiped.Bip01_L_Ulna",
			b_leftCalf = "ValveBiped.Bip01_L_Calf",
			b_leftThigh = "ValveBiped.Bip01_L_Thigh",
			b_leftFoot = "ValveBiped.Bip01_L_Foot",
			b_rightClavicle = "ValveBiped.Bip01_R_Clavicle",
			b_rightUpperarm = "ValveBiped.Bip01_R_UpperArm",
			b_rightForearm = "ValveBiped.Bip01_R_Forearm",
			b_rightHand = "ValveBiped.Bip01_R_Hand",
			b_rightWrist = "ValveBiped.Bip01_R_Wrist",
			b_rightUlna = "ValveBiped.Bip01_R_Ulna",
			b_rightCalf = "ValveBiped.Bip01_R_Calf",
			b_rightThigh = "ValveBiped.Bip01_R_Thigh",
			b_rightFoot = "ValveBiped.Bip01_R_Foot",
			b_head = "ValveBiped.Bip01_Head1",
			b_spine = "ValveBiped.Bip01_Spine",
		}
		charinfo.bones = {
			fingers = {
				cm:LookupBone("ValveBiped.Bip01_L_Finger0") or -1,
				cm:LookupBone("ValveBiped.Bip01_L_Finger01") or -1,
				cm:LookupBone("ValveBiped.Bip01_L_Finger02") or -1,
				cm:LookupBone("ValveBiped.Bip01_L_Finger1") or -1,
				cm:LookupBone("ValveBiped.Bip01_L_Finger11") or -1,
				cm:LookupBone("ValveBiped.Bip01_L_Finger12") or -1,
				cm:LookupBone("ValveBiped.Bip01_L_Finger2") or -1,
				cm:LookupBone("ValveBiped.Bip01_L_Finger21") or -1,
				cm:LookupBone("ValveBiped.Bip01_L_Finger22") or -1,
				cm:LookupBone("ValveBiped.Bip01_L_Finger3") or -1,
				cm:LookupBone("ValveBiped.Bip01_L_Finger31") or -1,
				cm:LookupBone("ValveBiped.Bip01_L_Finger32") or -1,
				cm:LookupBone("ValveBiped.Bip01_L_Finger4") or -1,
				cm:LookupBone("ValveBiped.Bip01_L_Finger41") or -1,
				cm:LookupBone("ValveBiped.Bip01_L_Finger42") or -1,
				cm:LookupBone("ValveBiped.Bip01_R_Finger0") or -1,
				cm:LookupBone("ValveBiped.Bip01_R_Finger01") or -1,
				cm:LookupBone("ValveBiped.Bip01_R_Finger02") or -1,
				cm:LookupBone("ValveBiped.Bip01_R_Finger1") or -1,
				cm:LookupBone("ValveBiped.Bip01_R_Finger11") or -1,
				cm:LookupBone("ValveBiped.Bip01_R_Finger12") or -1,
				cm:LookupBone("ValveBiped.Bip01_R_Finger2") or -1,
				cm:LookupBone("ValveBiped.Bip01_R_Finger21") or -1,
				cm:LookupBone("ValveBiped.Bip01_R_Finger22") or -1,
				cm:LookupBone("ValveBiped.Bip01_R_Finger3") or -1,
				cm:LookupBone("ValveBiped.Bip01_R_Finger31") or -1,
				cm:LookupBone("ValveBiped.Bip01_R_Finger32") or -1,
				cm:LookupBone("ValveBiped.Bip01_R_Finger4") or -1,
				cm:LookupBone("ValveBiped.Bip01_R_Finger41") or -1,
				cm:LookupBone("ValveBiped.Bip01_R_Finger42") or -1,
			}
		}
		
		if ply == LocalPlayer() then
			session.errorText = ""
		end
		
		for k,v in pairs(boneNames) do
			local bone = cm:LookupBone(v) or -1
			charinfo.bones[k] = bone
			if bone == -1 and not string.find(k,"Wrist") and not string.find(k,"Ulna") then
				if ply == LocalPlayer() then
					session.errorText = "Incompatible player model. Missing bone "..v
				end
				cm:Remove()
				print("VRMod: CharacterInit failed for "..ply:SteamID())
				return false
			end
		end
		
		RecursiveBoneTable2(cm, cm:LookupBone("ValveBiped.Bip01_L_Clavicle"), charinfo.boneinfo, charinfo.boneorder)
		RecursiveBoneTable2(cm, cm:LookupBone("ValveBiped.Bip01_R_Clavicle"), charinfo.boneinfo, charinfo.boneorder)
		
		charinfo.modelName = pmname
		charinfo.boneCount = cm:GetBoneCount()
		
		local claviclePos = cm:GetBonePosition(charinfo.bones.b_leftClavicle)
		local upperPos = cm:GetBonePosition(charinfo.bones.b_leftUpperarm)
		local lowerPos = cm:GetBonePosition(charinfo.bones.b_leftForearm)
		local handPos = cm:GetBonePosition(charinfo.bones.b_leftHand)
		local thighPos = cm:GetBonePosition(charinfo.bones.b_leftThigh)
		local calfPos = cm:GetBonePosition(charinfo.bones.b_leftCalf)
		local footPos = cm:GetBonePosition(charinfo.bones.b_leftFoot)
		local headPos = cm:GetBonePosition(charinfo.bones.b_head)
		local spinePos = cm:GetBonePosition(charinfo.bones.b_spine)
		
		charinfo.clavicleLen = claviclePos:Distance(upperPos)
		charinfo.upperArmLen = upperPos:Distance(lowerPos)
		charinfo.lowerArmLen = lowerPos:Distance(handPos)
		charinfo.upperLegLen = thighPos:Distance(calfPos)
		charinfo.lowerLegLen = calfPos:Distance(footPos)
		--spineLen is set after eye height
		
		--
		local eyes = cm:GetAttachment(cm:LookupAttachment("eyes"))
		if eyes then 
			eyes.Pos = eyes.Pos - cm:GetPos() 
		end
		--if eyes and eyes.Pos.z > 10 then --assume eye pos is valid if its above ground
		--	charinfo.characterEyeHeight = eyes.Pos.z
		--	charinfo.characterHeadToHmdDist = eyes.Pos.x * 2
		--else --otherwise set some ballparks
		--	headPos = headPos - cm:GetPos()
		--	charinfo.characterEyeHeight = headPos.z
		--	charinfo.characterHeadToHmdDist = 7
		--end
		charinfo.characterEyeHeight = 66.8
		charinfo.characterHeadToHmdDist = 6.3
		
		charinfo.spineLen = (cm:GetPos().z + charinfo.characterEyeHeight) - spinePos.z
		
		cm:Remove()
		
	end
	
	------------------------------------------------------------------------
	
	local function BoneCallbackFunc( ply, numbones )
		local entry = activePlayers[ply] and players[ply]
		local frame = entry and entry.lerpedFrame
		if not frame or (ply:InVehicle() and ply:GetVehicle():GetClass() ~= "prop_vehicle_prisoner_pod") then return end
		local charinfo = characterInfo[ply]
		if ply:GetBoneCount() ~= charinfo.boneCount then return end --the model has just changed, see playermodel.lua
		local bones = charinfo.bones
		--runs for every bone setup, so the angles are only calculated when the pose has changed
		local handAng, hmdAng = frame.righthandAng, frame.hmdAng
		if not rawequal(charinfo.handAng, handAng) or not rawequal(charinfo.hmdAng, hmdAng) or charinfo.poseFrame ~= FrameNumber() then
			charinfo.handAng, charinfo.hmdAng, charinfo.poseFrame = handAng, hmdAng, FrameNumber()
			charinfo.handTargetAng = handAng + Angle(0,0,180)
			local _
			_,charinfo.headTargetAng = LocalToWorld(zeroVec,headOffsetAng,zeroVec,hmdAng)
		end
		if ply:GetBoneMatrix(bones.b_rightHand) then
			ply:SetBonePosition(bones.b_rightHand, frame.righthandPos, charinfo.handTargetAng)
		end
		if not entry.characterAltHead then
			local targetAng = charinfo.headTargetAng
			local mtx = ply:GetBoneMatrix(bones.b_head)
			if mtx then
				mtx:SetAngles(targetAng)
				ply:SetBoneMatrix(bones.b_head,mtx)
			end
		end
	end
	
	-------------------------------------------------------------
	local handYaw = 0
	local up = Vector(0,0,1)
	local function PreRenderFunc()
		if convars.vrmod_oldcharacteryaw:GetBool() then
			local unused, relativeAng = WorldToLocal(zeroVec,Angle(0,session.tracking.hmd.ang.yaw,0),zeroVec,Angle(0,session.characterYaw,0))
			if  relativeAng.yaw > 45 then
				session.characterYaw = session.characterYaw + relativeAng.yaw - 45
			elseif relativeAng.yaw < -45 then
				session.characterYaw = session.characterYaw + relativeAng.yaw + 45
			end
			if session.input.boolean_walk or session.input.boolean_turnleft or session.input.boolean_turnright then
				session.characterYaw = session.tracking.hmd.ang.yaw
			end
		else
			local leftPos, rightPos, hmdPos, hmdAng = session.tracking.pose_lefthand.pos, session.tracking.pose_righthand.pos, session.tracking.hmd.pos, session.tracking.hmd.ang
			if WorldToLocal(leftPos,zeroAng,hmdPos,hmdAng).y > WorldToLocal(rightPos,zeroAng,hmdPos,hmdAng).y then --update handYaw if hands are not crossed
				handYaw = Vector(rightPos.x-leftPos.x, rightPos.y-leftPos.y,0):Angle().yaw + 90
			end
			local forwardAng = up:Cross(session.tracking.hmd.ang:Right()):Angle()
			local _,tmp = WorldToLocal(zeroVec,Angle(0,handYaw,0),zeroVec,forwardAng)
			local targetYaw = forwardAng.yaw + math.Clamp( tmp.yaw, -45, 45)
			local _,tmp = WorldToLocal(zeroVec,Angle(0,targetYaw,0),zeroVec,Angle(0,session.characterYaw,0))
			local diff = tmp.yaw
			session.characterYaw = math.NormalizeAngle(session.characterYaw + diff*8*RealFrameTime())
		end
	end
	-------------------------------------------------------------
	local function UpdateRenderPos(charinfo, frame)
		local yawAng = Angle(0,frame.characterYaw,0)
		local renderPos = frame.hmdPos + up:Cross(frame.hmdAng:Right())*-charinfo.characterHeadToHmdDist + yawAng:Forward()*-charinfo.horizontalCrouchOffset*0.8
		renderPos.z = charinfo.preRenderPos.z - charinfo.verticalCrouchOffset
		charinfo.renderPos, charinfo.renderAng = renderPos, yawAng
	end
	
	local function PrePlayerDrawFunc( ply )
		if not activePlayers[ply] then return end
		local entry, charinfo = players[ply], characterInfo[ply]
		local frame = entry and entry.lerpedFrame
		if not frame then return end
		
		--hide head in first person
		local frameNumber = FrameNumber()
		local posed = charinfo.frameNumber == frameNumber --already done for this frame
		local hideHead = ply == LocalPlayer() and session.UpdateOwnHead(ply, charinfo.bones.b_head)
		
		local inVehicle = ply:InVehicle()
		local plyPos = ply:GetPos()
		charinfo.preRenderPos = plyPos
		if not inVehicle then
			if not posed then
				UpdateRenderPos(charinfo, frame)
			end
			ply:SetPos(charinfo.renderPos)
			ply:SetRenderAngles(charinfo.renderAng)
		end
		
		--A player gets drawn several times per frame (depth passes, both eyes, mirrors...) and the engine can set the bones
		--up again for each of those, so this has to be repeated. Only the pose itself is calculated once per frame.
		ply:SetupBones()
		if ply:GetBoneCount() ~= charinfo.boneCount then return end --the model has just changed, see playermodel.lua
			
		--update ik once per frame per player
		if not posed then
			UpdateIK(ply, entry, charinfo)
			charinfo.frameNumber = frameNumber
			if not inVehicle then
				UpdateRenderPos(charinfo, frame) --the crouch offsets have changed, the other draws of this frame use them
			end
		end
		if hideHead then
			session.HideOwnHead(ply, charinfo.bones.b_head)
		end
		--
		if inVehicle and ply:GetVehicle():GetClass() ~= "prop_vehicle_prisoner_pod" then return end
		--manipulate arms
		local boneorder, boneinfo = charinfo.boneorder, charinfo.boneinfo
		for i = 1,#boneorder do
			local bone = boneorder[i]
			if ply:GetBoneMatrix(bone) then --prevent unwritable bone errors (usually happens when someone opens pac editor while in vr and pac stuff in general)
				ply:SetBoneMatrix(bone, boneinfo[bone].targetMatrix)
			end
		end
	end
	-------------------------------------------------------------
	local function PostPlayerDrawFunc( ply )
		if not activePlayers[ply] then return end
		local entry = players[ply]
		if not entry or not entry.lerpedFrame or ply:InVehicle() then return end
		ply:SetPos(characterInfo[ply].preRenderPos)
	end
	
	-------------------------------------------------------------
	local function CalcMainActivityFunc( ply, vel )
		if not activePlayers[ply] or ply:InVehicle() then return end
			
		local act = ACT_HL2MP_IDLE
			
		if ply.m_bJumping then
			act = ACT_HL2MP_JUMP_PASSIVE
			if (CurTime() - ply.m_flJumpStartTime) > 0.2 and ply:OnGround() then
				ply.m_bJumping = false
			end
		else
			local len2d = vel:Length2DSqr()
			if len2d > 22500 then act = ACT_HL2MP_RUN elseif len2d > 0.25 then act = ACT_HL2MP_WALK end
		end
			
		return act, -1
	end
	
	-------------------------------------------------------------
	
	local function DoAnimationEventFunc( ply, evt, data )
		if not activePlayers[ply] or ply:InVehicle() then return end
		if evt ~= PLAYERANIMEVENT_JUMP then
			return ACT_INVALID
		end
	end
	
	-------------------------------------------------------------

	--both of these accept a player or a steamid
	
	function session.StartCharacterSystem(ply)
		if isstring(ply) then
			ply = state.FindPlayer(ply)
		end
		if not IsValid(ply) or not state.Lookup(ply) then return end
		if fullBodyInfo[ply] and fullBodyInfo[ply].active then return end --only one of the two systems can control the bones
		session.StopCharacterSystem(ply) --in case it's already running
		if CharacterInit(ply) == false then return end
		characterInfo[ply].boneCallback = ply:AddCallback("BuildBonePositions",BoneCallbackFunc)
		if ply == LocalPlayer() then
			hook.Add("VRMod_PreRender","vrutil_hook_calcplyrenderpos",PreRenderFunc)
		end
		hook.Add("PrePlayerDraw","vrutil_hook_preplayerdraw", PrePlayerDrawFunc)
		hook.Add("PostPlayerDraw","vrutil_hook_postplayerdraw",PostPlayerDrawFunc)
		hook.Add( "CalcMainActivity" , "vrutil_hook_calcmainactivity" , CalcMainActivityFunc)
		hook.Add( "DoAnimationEvent" , "vrutil_hook_doanimationevent" , DoAnimationEventFunc )
		activePlayers[ply] = true
	end
	
	function session.StopCharacterSystem(ply)
		if isstring(ply) then
			ply = state.FindPlayer(ply)
		end
		if not ply or not activePlayers[ply] then return end
		activePlayers[ply] = nil
		local charinfo = characterInfo[ply]
		if charinfo and IsValid(ply) then
			for k,v in pairs(charinfo.bones) do
				if not isnumber(v) then continue end
				ply:ManipulateBoneAngles( v, Angle(0,0,0))
			end
			if charinfo.boneCallback then
				ply:RemoveCallback("BuildBonePositions",charinfo.boneCallback)
				charinfo.boneCallback = nil
			end
			if ply == LocalPlayer() then
				hook.Remove( "VRMod_PreRender", "vrutil_hook_calcplyrenderpos")
				ply:ManipulateBoneScale(charinfo.bones.b_head, Vector(1,1,1))
			end
		end
		if next(activePlayers) == nil then
			hook.Remove("PrePlayerDraw","vrutil_hook_preplayerdraw")
			hook.Remove("PostPlayerDraw","vrutil_hook_postplayerdraw")
			hook.Remove( "UpdateAnimation" , "vrutil_hook_updateanimation")
			hook.Remove( "CalcMainActivity" , "vrutil_hook_calcmainactivity")
			hook.Remove( "DoAnimationEvent" , "vrutil_hook_doanimationevent")
		end
	end
	
	hook.Add("VRMod_PlayerRebound","vrmod_character",function(ply, oldPly)
		if not activePlayers[ply] then return end
		local charinfo = characterInfo[ply]
		if rawequal(ply, oldPly) and charinfo.boneCallback and ply:GetCallbacks("BuildBonePositions")[charinfo.boneCallback] then return end
		charinfo.boneCallback = ply:AddCallback("BuildBonePositions",BoneCallbackFunc)
		ply:SetLOD(0)
	end)
	
	hook.Add("VRMod_Start","vrmod_characterstart",function(ply)
		session.StartCharacterSystem(ply)
	end)

	hook.Add("VRMod_Exit","vrmod_characterstop",function(ply, steamid, known)
		if known == nil then --the hook was run by something else
			known = ply or steamid
		end
		session.StopCharacterSystem(known)
	end)

	
end




