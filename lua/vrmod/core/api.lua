local addonVersion = 131
local requiredModuleVersion = 20
local latestModuleVersion = 23 --21 to 23 kept the same functions

local state = vrmod.state
local session, players = state.session, state.players
local Lookup = state.Lookup

--The hands: vr needs a weapon that is no weapon. It has its own, but if the player gets such a weapon from the gamemode or
--another addon anyway, that one is used, so that there aren't two of them.
--	SWEP.EmptyHands = true			marks a weapon as empty hands
--	hook VRMod_IsEmptyHands(weapon)	return true or false to decide it yourself
--	vrmod_shared_hands 0 (server)	always the own hands
--A weapon that is used with bare hands but isn't empty hands, like fists:
--	SWEP.VRHandsOnly = true			only the player's hands are shown, not its viewmodel
local ownHands = "weapon_vrmod_empty"
local sharedHands = CreateConVar("vrmod_shared_hands", "1", FCVAR_ARCHIVE + FCVAR_REPLICATED, "Use the empty hands of the gamemode or another addon instead of a second pair")

function vrmod.IsEmptyHands( weapon )
	if not IsValid(weapon) then return false end
	if weapon:GetClass() == ownHands then return true end
	if not sharedHands:GetBool() then return false end
	local result = hook.Run("VRMod_IsEmptyHands", weapon)
	if result ~= nil then return result end
	return weapon.EmptyHands == true
end

--the weapon, or NULL. The own hands only count if there are no others
function vrmod.GetEmptyHands( ply )
	ply = ply or LocalPlayer()
	for _,weapon in ipairs(ply:GetWeapons()) do
		if weapon:GetClass() ~= ownHands and vrmod.IsEmptyHands(weapon) then return weapon end
	end
	return ply:GetWeapon(ownHands)
end

local convars, convarValues = {}, {}
function vrmod.AddCallbackedConvar(cvarName, valueName, defaultValue, flags, helptext, min, max, conversionFunc, callbackFunc)
	valueName, flags, conversionFunc = (valueName or cvarName), (flags or FCVAR_ARCHIVE), (conversionFunc or function(val) return val end)
	local cv = CreateConVar(cvarName, defaultValue, flags, helptext, min, max)
	convars[cvarName], convarValues[valueName] = cv, conversionFunc(cv:GetString())
	cvars.AddChangeCallback(cvarName, function(cv_name, val_old, val_new)
		convarValues[valueName] = conversionFunc(val_new)
		if callbackFunc then
			callbackFunc(convarValues[valueName])
		end
	end,"vrmod")
	return convars, convarValues
end

function vrmod.GetConvars()
	return convars, convarValues
end

function vrmod.GetVersion()
	return addonVersion
end


if CLIENT then

	session.viewModelInfo = session.viewModelInfo or {}
	session.locomotionOptions = session.locomotionOptions or {}
	session.menuItems = session.menuItems or {}
	
	--true if a module for this platform and architecture is in garrysmod/lua/bin
	function vrmod.IsModuleInstalled()
		if util.IsBinaryModuleInstalled then
			return util.IsBinaryModuleInstalled("vrmod")
		end
		return file.Exists("lua/bin/gmcl_vrmod_win32.dll","GAME")
	end
	
	local moduleAddress = "github.com/Metastruct/vrmod"
	
	--why vr can't start, or nil. The second value is an address if the player has to get the module there
	function vrmod.GetStartupError()
		local error, address = nil, nil
		if session.moduleVersion == 0 then
			if not vrmod.IsModuleInstalled() then
				error = "The VRMod module is not installed.\n\n"
				if jit.arch == "x86" then
					error = error.."It needs the 64-bit game: choose the beta branch x86-64 in Steam first.\n\n"
				end
				error, address = error.."Get it at\n"..moduleAddress.."\n", "https://"..moduleAddress
			else
				error = "Failed to load module\n"..(session.moduleError or "")
			end
		elseif session.moduleVersion < requiredModuleVersion then
			error, address = "The VRMod module is too old.\n\nGet the new one at\n"..moduleAddress.."\n\nInstalled: v"..session.moduleVersion.."\nRequired: v"..requiredModuleVersion, "https://"..moduleAddress
		elseif session.active then
			error = "Already running"
		elseif session.moduleVersion > latestModuleVersion then
			error = "Unknown module version\n\nInstalled: v"..session.moduleVersion.."\nRequired: v"..requiredModuleVersion.."\n\nMake sure the addon is up to date.\nAddon version: "..addonVersion
		elseif VRMOD_IsHMDPresent and not VRMOD_IsHMDPresent() then
			error = "VR headset not detected\n"
		end
		return error, address
	end
	
	function vrmod.GetModuleVersion()
		return session.moduleVersion, requiredModuleVersion, latestModuleVersion
	end
	
	function vrmod.IsPlayerInVR( ply )
		return Lookup(ply or LocalPlayer()) ~= nil
	end
	
	function vrmod.UsingEmptyHands( ply )
		return vrmod.IsEmptyHands((ply or LocalPlayer()):GetActiveWeapon())
	end
	
	function vrmod.GetHMDPos( ply )
		local t = ply and Lookup(ply) or Lookup(LocalPlayer())
		return t and t.lerpedFrame and t.lerpedFrame.hmdPos or Vector()
	end
	
	function vrmod.GetHMDAng( ply )
		local t = ply and Lookup(ply) or Lookup(LocalPlayer())
		return t and t.lerpedFrame and t.lerpedFrame.hmdAng or Angle()
	end
	
	function vrmod.GetHMDPose( ply )
		local t = ply and Lookup(ply) or Lookup(LocalPlayer())
		if t and t.lerpedFrame then
			return t.lerpedFrame.hmdPos, t.lerpedFrame.hmdAng
		end
		return Vector(), Angle()
	end
	
	function vrmod.GetHMDVelocity()
		return session.threePoints and session.tracking.hmd.vel or Vector()
	end
	
	function vrmod.GetHMDAngularVelocity()
		return session.threePoints and session.tracking.hmd.angvel or Vector()
	end
	
	function vrmod.GetHMDVelocities()
		if session.threePoints then
			return session.tracking.hmd.vel, session.tracking.hmd.angvel
		end
		return Vector(), Vector()
	end
	
	function vrmod.GetLeftHandPos( ply )
		local t = ply and Lookup(ply) or Lookup(LocalPlayer())
		return t and t.lerpedFrame and t.lerpedFrame.lefthandPos or Vector()
	end
	
	function vrmod.GetLeftHandAng( ply )
		local t = ply and Lookup(ply) or Lookup(LocalPlayer())
		return t and t.lerpedFrame and t.lerpedFrame.lefthandAng or Angle()
	end
	
	function vrmod.GetLeftHandPose( ply )
		local t = ply and Lookup(ply) or Lookup(LocalPlayer())
		if t and t.lerpedFrame then
			return t.lerpedFrame.lefthandPos, t.lerpedFrame.lefthandAng
		end
		return Vector(), Angle()
	end
	
	function vrmod.GetLeftHandVelocity()
		return session.threePoints and session.tracking.pose_lefthand.vel or Vector()
	end
	
	function vrmod.GetLeftHandAngularVelocity()
		return session.threePoints and session.tracking.pose_lefthand.angvel or Vector()
	end
	
	function vrmod.GetLeftHandVelocities()
		if session.threePoints then
			return session.tracking.pose_lefthand.vel, session.tracking.pose_lefthand.angvel
		end
		return Vector(), Vector()
	end
	
	function vrmod.GetRightHandPos( ply )
		local t = ply and Lookup(ply) or Lookup(LocalPlayer())
		return t and t.lerpedFrame and t.lerpedFrame.righthandPos or Vector()
	end
	
	function vrmod.GetRightHandAng( ply )
		local t = ply and Lookup(ply) or Lookup(LocalPlayer())
		return t and t.lerpedFrame and t.lerpedFrame.righthandAng or Angle()
	end
	
	function vrmod.GetRightHandPose( ply )
		local t = ply and Lookup(ply) or Lookup(LocalPlayer())
		if t and t.lerpedFrame then
			return t.lerpedFrame.righthandPos, t.lerpedFrame.righthandAng
		end
		return Vector(), Angle()
	end
	
	function vrmod.GetRightHandVelocity()
		return session.threePoints and session.tracking.pose_righthand.vel or Vector()
	end
	
	function vrmod.GetRightHandAngularVelocity()
		return session.threePoints and session.tracking.pose_righthand.angvel or Vector()
	end
	
	function vrmod.GetRightHandVelocities()
		if session.threePoints then
			return session.tracking.pose_righthand.vel, session.tracking.pose_righthand.angvel
		end
		return Vector(), Vector()
	end
	
	function vrmod.SetLeftHandPose( pos, ang )
		local t = players[LocalPlayer()]
		if t and t.lerpedFrame then
			t.lerpedFrame.lefthandPos, t.lerpedFrame.lefthandAng = pos, ang
		end
	end
	
	function vrmod.SetRightHandPose( pos, ang )
		local t = players[LocalPlayer()]
		if t and t.lerpedFrame then
			t.lerpedFrame.righthandPos, t.lerpedFrame.righthandAng = pos, ang
		end
	end
	
	function vrmod.GetLeftHandOpenFingerAngles()
		local r = {}
		for i = 1,15 do
			r[i] = session.openHandAngles[i]
		end
		return r
	end
	
	function vrmod.GetLeftHandClosedFingerAngles()
		local r = {}
		for i = 1,15 do
			r[i] = session.closedHandAngles[i]
		end
		return r
	end
	
	function vrmod.GetRightHandOpenFingerAngles()
		local r = {}
		for i = 1,15 do
			r[i] = session.openHandAngles[15+i]
		end
		return r
	end
	
	function vrmod.GetRightHandClosedFingerAngles()
		local r = {}
		for i = 1,15 do
			r[i] = session.closedHandAngles[15+i]
		end
		return r
	end
	
	function vrmod.SetLeftHandOpenFingerAngles( tbl )
		local t = table.Copy(session.openHandAngles)
		for i = 1,15 do
			t[i] = tbl[i]
		end
		session.openHandAngles = t
	end
	
	function vrmod.SetLeftHandClosedFingerAngles( tbl )
		local t = table.Copy(session.closedHandAngles)
		for i = 1,15 do
			t[i] = tbl[i]
		end
		session.closedHandAngles = t
	end
	
	function vrmod.SetRightHandOpenFingerAngles( tbl )
		local t = table.Copy(session.openHandAngles)
		for i = 1,15 do
			t[15+i] = tbl[i]
		end
		session.openHandAngles = t
	end
	
	function vrmod.SetRightHandClosedFingerAngles( tbl )
		local t = table.Copy(session.closedHandAngles)
		for i = 1,15 do
			t[15+i] = tbl[i]
		end
		session.closedHandAngles = t
	end
	
	function vrmod.GetDefaultLeftHandOpenFingerAngles()
		local r = {}
		for i = 1,15 do
			r[i] = session.defaultOpenHandAngles[i]
		end
		return r
	end
	
	function vrmod.GetDefaultLeftHandClosedFingerAngles()
		local r = {}
		for i = 1,15 do
			r[i] = session.defaultClosedHandAngles[i]
		end
		return r
	end
	
	function vrmod.GetDefaultRightHandOpenFingerAngles()
		local r = {}
		for i = 1,15 do
			r[i] = session.defaultOpenHandAngles[15+i]
		end
		return r
	end
	
	function vrmod.GetDefaultRightHandClosedFingerAngles()
		local r = {}
		for i = 1,15 do
			r[i] = session.defaultClosedHandAngles[15+i]
		end
		return r
	end
	
	local fingerAngleCache = {}
	local fingerAngleCachePM = ""
	
	local function GetFingerAnglesFromModel( modelName, sequenceNumber )
		sequenceNumber = sequenceNumber or 0
		local pm = convars.vrmod_floatinghands:GetBool() and "models/weapons/c_arms.mdl" or LocalPlayer():GetModel()
		if fingerAngleCachePM ~= pm then
			fingerAngleCachePM = pm
			fingerAngleCache = {}
		end
		local cache = fingerAngleCache[modelName..sequenceNumber]
		if cache then return cache end
		--
		local pmdl = ClientsideModel(pm)
		pmdl:SetupBones()
		local tmdl = ClientsideModel( modelName )
		tmdl:ResetSequence(sequenceNumber)
		tmdl:SetupBones()
		local tmp = {"0","01","02","1","11","12","2","21","22","3","31","32","4","41","42"}
		local r = {}
		for i = 1,30 do
			r[i] = Angle()
			local fingerBoneName = "ValveBiped.Bip01_"..((i<16) and "L" or "R").."_Finger"..tmp[i-(i<16 and 0 or 15)]
			local pfinger = pmdl:LookupBone(fingerBoneName) or -1
			local tfinger = tmdl:LookupBone(fingerBoneName) or -1
			if pmdl:GetBoneMatrix(pfinger) then
				local _, pmoffset = WorldToLocal(Vector(0,0,0),pmdl:GetBoneMatrix(pfinger):GetAngles(),Vector(0,0,0),pmdl:GetBoneMatrix(pmdl:GetBoneParent(pfinger)):GetAngles())
				if tfinger ~= -1 then
					local _, tmoffset = WorldToLocal(Vector(0,0,0),tmdl:GetBoneMatrix(tfinger):GetAngles(),Vector(0,0,0),tmdl:GetBoneMatrix(tmdl:GetBoneParent(tfinger)):GetAngles())
					r[i] = tmoffset-pmoffset
				end
			end
		end
		pmdl:Remove()
		tmdl:Remove()
		fingerAngleCache[modelName..sequenceNumber] = r
		return r
	end
	
	function vrmod.GetLeftHandFingerAnglesFromModel( modelName, sequenceNumber )
		local angles = GetFingerAnglesFromModel( modelName, sequenceNumber )
		local r = {}
		for i = 1,15 do
			r[i] = angles[i]
		end
		return r
	end
	
	function vrmod.GetRightHandFingerAnglesFromModel( modelName, sequenceNumber )
		local angles = GetFingerAnglesFromModel( modelName, sequenceNumber )
		local r = {}
		for i = 1,15 do
			r[i] = angles[15+i]
		end
		return r
	end
	
	local function GetRelativeBonePoseFromModel( modelName, sequenceNumber, boneName, refBoneName )
		local ent = ClientsideModel(modelName)
		ent:ResetSequence(sequenceNumber or 0)
		ent:SetupBones()
		local mtx, mtxRef = ent:GetBoneMatrix(ent:LookupBone(boneName)), ent:GetBoneMatrix(refBoneName and ent:LookupBone(refBoneName) or 0)
		local relativePos, relativeAng = WorldToLocal(mtx:GetTranslation(), mtx:GetAngles(), mtxRef:GetTranslation(), mtxRef:GetAngles())
		ent:Remove()
		return relativePos, relativeAng
	end
	
	function vrmod.GetLeftHandPoseFromModel( modelName, sequenceNumber, refBoneName )
		return GetRelativeBonePoseFromModel( modelName, sequenceNumber, "ValveBiped.Bip01_L_Hand", refBoneName)
	end
	
	function vrmod.GetRightHandPoseFromModel( modelName, sequenceNumber, refBoneName )
		return GetRelativeBonePoseFromModel( modelName, sequenceNumber, "ValveBiped.Bip01_R_Hand", refBoneName)
	end
	
	function vrmod.GetLerpedFingerAngles( fraction, from, to )
		local r = {}
		for i = 1,15 do
			r[i] = LerpAngle(fraction, from[i], to[i])
		end
		return r
	end
	
	function vrmod.GetLerpedHandPose( fraction, fromPos, fromAng, toPos, toAng )
		return LerpVector(fraction, fromPos, toPos), LerpAngle(fraction, fromAng, toAng)
	end
	
	function vrmod.GetInput( name )
		return session.input[name]
	end
	
	vrmod.MenuCreate = function() end
	vrmod.MenuClose = function() end
	vrmod.MenuExists = function() end
	vrmod.MenuRenderStart = function() end
	vrmod.MenuRenderEnd = function() end
	
	vrmod.MenuCursorPos = function() 
		return session.menuCursorX, session.menuCursorY
	end
	
	vrmod.MenuFocused = function()
		return session.menuFocus
	end

	timer.Simple(0,function()
		vrmod.MenuCreate = VRUtilMenuOpen
		vrmod.MenuClose = VRUtilMenuClose
		vrmod.MenuExists = VRUtilIsMenuOpen
		vrmod.MenuRenderStart = VRUtilMenuRenderStart
		vrmod.MenuRenderEnd = VRUtilMenuRenderEnd
	end)
	
	function vrmod.SetViewModelOffsetForWeaponClass( classname, pos, ang )
		session.viewModelInfo[classname] = session.viewModelInfo[classname] or {}
		session.viewModelInfo[classname].offsetPos = pos
		session.viewModelInfo[classname].offsetAng = ang
	end
	
	--
	vrmod.AddCallbackedConvar("vrmod_locomotion", nil, "1")
	
	function vrmod.AddLocomotionOption( name, startfunc, stopfunc, buildcpanelfunc )
		session.locomotionOptions[#session.locomotionOptions+1] = { name = name, startfunc = startfunc, stopfunc = stopfunc, buildcpanelfunc = buildcpanelfunc}
	end
	
	function vrmod.StartLocomotion()
		local selectedOption = session.locomotionOptions[convars.vrmod_locomotion:GetInt()]
		if selectedOption then
			selectedOption.startfunc()
		end
	end
	
	function vrmod.StopLocomotion()
		local selectedOption = session.locomotionOptions[convars.vrmod_locomotion:GetInt()]
		if selectedOption then
			selectedOption.stopfunc()
		end
	end
	
	hook.Add("VRMod_Menu","locomotion_selection",function(frame)
		local locomotionPanel = vgui.Create("DPanel")
		frame.SettingsForm:AddItem(locomotionPanel)
		local dlabel = vgui.Create( "DLabel", locomotionPanel )
		dlabel:SetSize(100,30)
		dlabel:SetPos(5,-3)
		dlabel:SetText( "Locomotion:" )
		dlabel:SetColor(Color(0,0,0))
		local locomotionControls = nil
		local function updateLocomotionCPanel( index )
			if IsValid(locomotionControls) then
				locomotionControls:Remove()
			end
			locomotionControls = vgui.Create("DPanel")
			locomotionControls.Paint = function() end
			session.locomotionOptions[index].buildcpanelfunc( locomotionControls )
			locomotionControls:InvalidateLayout(true)
			locomotionControls:SizeToChildren(true,true)
			locomotionPanel:Add(locomotionControls)
			locomotionControls:Dock(TOP)
			locomotionPanel:InvalidateLayout(true)
			locomotionPanel:SizeToChildren(true,true)
		end
			
		local DComboBox = vgui.Create( "DComboBox" )
		locomotionPanel:Add(DComboBox)
		DComboBox:Dock( TOP )
		DComboBox:DockMargin( 70, 0, 0, 5 )
		DComboBox:SetValue("none")
		for i = 1,#session.locomotionOptions do
			DComboBox:AddChoice( session.locomotionOptions[i].name )
		end
		DComboBox.OnSelect = function( self, index, value )
			convars.vrmod_locomotion:SetInt(index)
		end
		DComboBox.Think = function(self)
			local v = convars.vrmod_locomotion:GetInt()
			if self.ConvarVal ~= v then
				self.ConvarVal = v
				if session.locomotionOptions[v] then
					self:ChooseOptionID(v)
					updateLocomotionCPanel(v)
				end
			end
		end
	end)
	--
	
	function vrmod.GetOrigin()
		return session.origin, session.originAngle
	end
	
	function vrmod.GetOriginPos()
		return session.origin
	end
	
	function vrmod.GetOriginAng()
		return session.originAngle
	end
	
	function vrmod.SetOrigin( pos, ang )
		session.origin = pos
		session.originAngle = ang
	end
	
	function vrmod.SetOriginPos( pos )
		session.origin = pos
	end
	
	function vrmod.SetOriginAng( ang )
		session.originAngle = ang
	end
	
	function vrmod.AddInGameMenuItem( name, slot, slotpos, func )
		local index = #session.menuItems+1
		for i = 1,#session.menuItems do
			if session.menuItems[i].name == name then
				index = i
			end
		end
		session.menuItems[index] = { name = name, slot = slot, slotPos = slotpos, func = func }
	end
	
	function vrmod.RemoveInGameMenuItem( name )
		for i = 1,#session.menuItems do
			if session.menuItems[i].name == name then
				table.remove( session.menuItems, i )
				return
			end
		end
	end
	
	function vrmod.GetLeftEyePos()
		return session.eyePosLeft or Vector()
	end
	
	function vrmod.GetRightEyePos()
		return session.eyePosRight or Vector()
	end
	
	function vrmod.GetEyePos()
		return session.view and session.view.origin or Vector()
	end
	
	function vrmod.GetTrackedDeviceNames()
		return session.active and VRMOD_GetTrackedDeviceNames and VRMOD_GetTrackedDeviceNames() or {}
	end
	

elseif SERVER then

	function vrmod.NetReceiveLimited(msgName, maxCountPerSec, maxLen, callback)
		local msgCounts = setmetatable({},{__mode = "k"}) --weak keys, otherwise every player that ever connected stays in here
		net.Receive(msgName, function(len, ply)
			local t = msgCounts[ply] or {count = 0, time = 0}
			msgCounts[ply], t.count = t, t.count + 1
			if SysTime()-t.time >= 1 then
				t.count, t.time = 1, SysTime()
			end
			if t.count > maxCountPerSec or len > maxLen then
				--print("VRMod: netmsg limit exceeded by "..ply:SteamID().." | "..msgName.." | "..t.count.."/"..maxCountPerSec.." msgs/sec | "..len.."/"..maxLen.." bits")
				return
			end
			callback(len,ply)
		end)
	end

	function vrmod.IsPlayerInVR( ply )
		return Lookup(ply) ~= nil
	end
	
	function vrmod.UsingEmptyHands( ply )
		return vrmod.IsEmptyHands(ply:GetActiveWeapon())
	end
	
	local function UpdateWorldPoses( ply, playerTable )
		if not playerTable.latestFrameWorld or playerTable.latestFrameWorld.tick ~= engine.TickCount() then
			playerTable.latestFrameWorld = playerTable.latestFrameWorld or {}
			local lf = playerTable.latestFrame
			local lfw = playerTable.latestFrameWorld
			lfw.tick = engine.TickCount()
			local refPos, refAng = ply:GetPos(), (ply:InVehicle() and ply:GetVehicle():GetAngles() or Angle())
			lfw.hmdPos, lfw.hmdAng = LocalToWorld( lf.hmdPos, lf.hmdAng, refPos, refAng )
			lfw.lefthandPos, lfw.lefthandAng = LocalToWorld( lf.lefthandPos, lf.lefthandAng, refPos, refAng )
			lfw.righthandPos, lfw.righthandAng = LocalToWorld( lf.righthandPos, lf.righthandAng, refPos, refAng )
		end
	end
	
	function vrmod.GetHMDPos( ply )
		local playerTable = Lookup(ply)
		if not (playerTable and playerTable.latestFrame) then return Vector() end
		UpdateWorldPoses( ply, playerTable )
		return playerTable.latestFrameWorld.hmdPos
	end
	
	function vrmod.GetHMDAng( ply )
		local playerTable = Lookup(ply)
		if not (playerTable and playerTable.latestFrame) then return Angle() end
		UpdateWorldPoses( ply, playerTable )
		return playerTable.latestFrameWorld.hmdAng
	end
	
	function vrmod.GetHMDPose( ply )
		local playerTable = Lookup(ply)
		if not (playerTable and playerTable.latestFrame) then
			return Vector(), Angle()
		end
		UpdateWorldPoses( ply, playerTable )
		return playerTable.latestFrameWorld.hmdPos, playerTable.latestFrameWorld.hmdAng
	end
	
	function vrmod.GetLeftHandPos( ply )
		local playerTable = Lookup(ply)
		if not (playerTable and playerTable.latestFrame) then return Vector() end
		UpdateWorldPoses( ply, playerTable )
		return playerTable.latestFrameWorld.lefthandPos
	end
	
	function vrmod.GetLeftHandAng( ply )
		local playerTable = Lookup(ply)
		if not (playerTable and playerTable.latestFrame) then return Angle() end
		UpdateWorldPoses( ply, playerTable )
		return playerTable.latestFrameWorld.lefthandAng
	end
	
	function vrmod.GetLeftHandPose( ply )
		local playerTable = Lookup(ply)
		if not (playerTable and playerTable.latestFrame) then
			return Vector(), Angle()
		end
		UpdateWorldPoses( ply, playerTable )
		return playerTable.latestFrameWorld.lefthandPos, playerTable.latestFrameWorld.lefthandAng
	end
	
	function vrmod.GetRightHandPos( ply )
		local playerTable = Lookup(ply)
		if not (playerTable and playerTable.latestFrame) then return Vector() end
		UpdateWorldPoses( ply, playerTable )
		return playerTable.latestFrameWorld.righthandPos
	end
	
	function vrmod.GetRightHandAng( ply )
		local playerTable = Lookup(ply)
		if not (playerTable and playerTable.latestFrame) then return Angle() end
		UpdateWorldPoses( ply, playerTable )
		return playerTable.latestFrameWorld.righthandAng
	end
	
	function vrmod.GetRightHandPose( ply )
		local playerTable = Lookup(ply)
		if not (playerTable and playerTable.latestFrame) then
			return Vector(), Angle()
		end
		UpdateWorldPoses( ply, playerTable )
		return playerTable.latestFrameWorld.righthandPos, playerTable.latestFrameWorld.righthandAng
	end

end


local hookTranslations = {
	VRUtilEventTracking			= "VRMod_Tracking",
	VRUtilEventInput			= "VRMod_Input",
	VRUtilEventPreRender			= "VRMod_PreRender",
	VRUtilEventPreRenderRight		= "VRMod_PreRenderRight",
	VRUtilEventPostRender		= "VRMod_PostRender",
	VRUtilStart				= "VRMod_Start",
	VRUtilExit					= "VRMod_Exit",
	VRUtilEventPickup			= "VRMod_Pickup",
	VRUtilEventDrop			= "VRMod_Drop",
	VRUtilAllowDefaultAction		= "VRMod_AllowDefaultAction"
}

local hooks = hook.GetTable()
for k,v in pairs(hooks) do
	local translation = hookTranslations[k]
	if translation then
		hooks[translation] = hooks[translation] or {}
		for k2,v2 in pairs(v) do
			hooks[translation][k2] = v2
		end
		hooks[k] = nil
	end
end

local orig = hook.Add
hook.Add = function(name, ...)
	orig(hookTranslations[name] or name, ...)
end

local orig = hook.Remove
hook.Remove = function(name, ...)
	orig(hookTranslations[name] or name, ...)
end

