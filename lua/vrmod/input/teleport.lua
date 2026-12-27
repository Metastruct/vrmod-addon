--[[

	Teleporting: hold the teleport button, aim with the left hand and let go. Everyone sees the beam.

	Who may teleport: vrmod_allow_teleport has to be 1, then these are asked:

	hook CanPlayerTeleport(ply, pos, kind)	shared. Return true or false to decide. kind is "beam" or "ladder"
	hook VRMod_CanTeleport(ply, pos, kind)	older, can only forbid (false)
											If CanPlayerTeleport doesn't decide: whoever may use noclip (hook
											PlayerNoClip and ulx). The end of a ladder is allowed then

	The server decides. A false on the client makes the beam red at once and nothing is sent.
	Too far away, out of sight or outside of the world is never possible, see limits below.

	hook VRMod_TeleportAim(ply, aiming, allowed)	shared, the player starts or stops aiming, or allowed
														has changed because the beam points somewhere else
	hook VRMod_TeleportDenied(ply, pos, reason, kind)	server. Return true to not tell the player
	hook VRMod_Teleported(ply, from, to, kind)	server, after it happened
	hook VRMod_DrawTeleport(ply, points, hitPos, hitNormal, allowed)
									client, return true to draw the beam yourself. points: the curve from the hand,
									hitPos: nil if it ends in the air

--]]
local session, players = vrmod.state.session, vrmod.state.players

local cv_allowtp = CreateConVar("vrmod_allow_teleport", "1", FCVAR_REPLICATED)

--true, false or nil if nobody has decided
local function AskHooks(ply, pos, kind)
	local new, old = hook.Run("CanPlayerTeleport", ply, pos, kind), hook.Run("VRMod_CanTeleport", ply, pos, kind)
	if new == false or old == false then return false end
	if new then return true end
end

local segments, segmentLength = 16, 50

local function CurvePoint(pos, dir, i)
	return pos + dir*segmentLength*i + Vector(0,0,-i*i*3)
end

if SERVER then
	util.AddNetworkString("vrmod_teleport")
	util.AddNetworkString("vrmod_teleport_aim")
	
	local maxDistance = 2048
	
	local function limits(ply, pos)
		if not util.IsInWorld(pos) then return "That place is outside of the world" end
		if ply:GetPos():Distance(pos) > maxDistance then return "That place is too far away" end
		if not ply:TestPVS(pos) then return "That place is out of sight" end
	end
	
	local function MayNoclip(ply)
		return hook.Run("PlayerNoClip", ply, true) ~= false and not (ULib and ULib.ucl.query(ply, "ulx noclip") == false)
	end
	
	local function permission(ply, pos, kind, mayNoclip)
		if not players[ply] or not ply:Alive() or ply:InVehicle() then return false, "You can't teleport now" end
		if kind == "beam" and not cv_allowtp:GetBool() then return false, "Teleporting is turned off on this server" end
		local decided = AskHooks(ply, pos, kind)
		if decided == nil and kind == "beam" then
			if mayNoclip == nil then
				mayNoclip = MayNoclip(ply)
			end
			decided = mayNoclip
		end
		if decided == false then return false, "You are not allowed to teleport here" end
		return true
	end
	
	--true, or false and the reason
	function vrmod.CanTeleport(ply, pos, kind)
		local reason = limits(ply, pos)
		if reason then return false, reason end
		return permission(ply, pos, kind or "beam")
	end
	
	function vrmod.Teleport(ply, pos, kind)
		kind = kind or "beam"
		local ok, reason = vrmod.CanTeleport(ply, pos, kind)
		if not ok then
			if hook.Run("VRMod_TeleportDenied", ply, pos, reason, kind) ~= true then
				ply:EmitSound("buttons/button10.wav")
				ply:ChatPrint(reason)
			end
			return false
		end
		local from = ply:GetPos()
		ply:SetPos(pos)
		hook.Run("VRMod_Teleported", ply, from, pos, kind)
		return true
	end
	
	local aiming = {}
	
	--the color of the beam: whether the player may go where the hand points. The hand is known here too
	local function CheckAim(ply, state)
		local pos, ang = vrmod.GetLeftHandPose(ply)
		local dir, from = ang:Forward(), pos
		for i = 1,segments do
			local to = CurvePoint(pos, dir, i)
			local tr = util.TraceLine({start = from, endpos = to, filter = ply})
			if tr.Hit then
				return limits(ply, tr.HitPos) == nil and permission(ply, tr.HitPos, "beam", state.mayNoclip)
			end
			from = to
		end
		return state.allowed or false
	end
	
	local function SetAiming(ply, on)
		local state, allowed = aiming[ply], false
		if not on and not state then return end
		if on then
			state = state or { mayNoclip = MayNoclip(ply) } --asked once, other addons may print something
			allowed = CheckAim(ply, state)
			if state.allowed == allowed then return end
			state.allowed = allowed
		end
		aiming[ply] = on and state or nil
		net.Start("vrmod_teleport_aim")
		net.WriteEntity(ply)
		net.WriteBool(on)
		net.WriteBool(allowed)
		net.Broadcast()
		hook.Run("VRMod_TeleportAim", ply, on, allowed)
	end
	
	--more than anyone can press, a lost message would leave the beam visible
	vrmod.NetReceiveLimited("vrmod_teleport_aim",30,1,function(len, ply)
		SetAiming(ply, net.ReadBool() and players[ply] ~= nil)
	end)
	vrmod.NetReceiveLimited("vrmod_teleport",2,200,function(len, ply)
		vrmod.Teleport(ply, net.ReadVector())
	end)
	
	local nextCheck = 0
	hook.Add("Think","vrmod_teleport",function()
		if not next(aiming) or RealTime() < nextCheck then return end
		nextCheck = RealTime() + 0.1
		for ply in pairs(aiming) do
			if IsValid(ply) then
				SetAiming(ply, true)
			else
				aiming[ply] = nil
			end
		end
	end)
	
	local function Stop(ply)
		SetAiming(ply, false)
	end
	hook.Add("VRMod_Exit","vrmod_teleport",Stop)
	hook.Add("PostPlayerDeath","vrmod_teleport",Stop)
	return
end

local colAllowed, colDenied = Color(100,255,100,150), Color(255,100,100,150)

local _, settings = vrmod.AddCallbackedConvar("vrmod_teleport_others", nil, "1", nil, nil, nil, nil, tobool)

local beams = {} --[ply] = beam
local ownAiming, ownAllowed = false, true --the answer of the server, true until it is there

local function RemoveBeam(ply)
	local beam = beams[ply]
	beams[ply] = nil
	if beam and IsValid(beam.ent) then
		beam.ent:Remove()
	end
end

local function CreateBeam(ply)
	RemoveBeam(ply)
	local beam = { points = {}, matrices = {}, visible = false }
	for i = 1,segments+1 do
		beam.matrices[i] = Matrix()
	end
	local ent = ClientsideModel(file.Exists("models/vrmod/tpbeam.mdl","GAME") and "models/vrmod/tpbeam.mdl" or "models/editor/playerstart.mdl")
	if not IsValid(ent) then return end
	beam.ent = ent
	ent:SetRenderMode(RENDERMODE_TRANSCOLOR)
	local size = segments*segmentLength*1.5
	ent:SetRenderBounds(Vector(-size,-size,-size), Vector(size,size,size)) --also visible when its end is behind you
	ent.RenderOverride = function(self)
		if not beam.visible or not IsValid(ply) then return end
		if hook.Run("VRMod_DrawTeleport", ply, beam.points, beam.hitPos, beam.hitNormal, beam.allowed) == true then return end
		if not beam.hitPos then return end
		render.SuppressEngineLighting(true)
		self:SetupBones()
		for i = 1,segments+1 do
			self:SetBoneMatrix(i-1, beam.matrices[i])
		end
		self:DrawModel()
		render.SetColorModulation(1,1,1)
		render.SuppressEngineLighting(false)
	end
	beams[ply] = beam
end

local function UpdateBeam(ply, beam, pos, dir, allowed)
	if not IsValid(beam.ent) then return end
	local points, matrices = beam.points, beam.matrices
	beam.visible, beam.hitPos, beam.hitNormal, beam.target, beam.allowed = true, nil, nil, nil, false
	points[1] = pos
	for i = 2,segments+1 do
		local d = i-1
		points[i] = CurvePoint(pos, dir, d)
		local v = points[i]-points[d]
		if not beam.hitPos then
			local tr = util.TraceLine({start = points[d], endpos = points[i], filter = ply})
			if tr.Hit then
				beam.hitPos, beam.hitNormal = tr.HitPos, tr.HitNormal
			end
		end
		matrices[i] = Matrix()
		matrices[i]:Translate(points[d]+v*0.5)
		matrices[i]:Rotate(v:Angle()+Angle(-90,0,0))
		matrices[i]:Scale(Vector(0.5,0.5,v:Length()))
	end
	beam.ent:SetPos(beam.hitPos or pos) --it is only drawn when this is in view
	if not beam.hitPos then return end
	if beam.hitNormal.z >= 0.7 and AskHooks(ply, beam.hitPos, "beam") ~= false then
		beam.target = beam.hitPos
	end
	matrices[1] = Matrix()
	matrices[1]:Translate(beam.hitPos+beam.hitNormal)
	matrices[1]:Rotate(beam.hitNormal:Angle()+Angle(90,0,90))
	beam.allowed = beam.target ~= nil and allowed
	if not beam.allowed then
		matrices[1]:Scale(Vector(0.5,0.5,0.5))
	end
	beam.ent:SetColor(beam.allowed and colAllowed or colDenied)
end

local function SendAim(on)
	net.Start("vrmod_teleport_aim")
	net.WriteBool(on)
	net.SendToServer()
end

local function StopOwn()
	RemoveBeam(LocalPlayer())
	if not ownAiming then return end
	ownAiming = false
	SendAim(false)
end

hook.Add("VRMod_Input","teleport",function(action, pressed)
	if action ~= "boolean_chat" then return end
	local ply = LocalPlayer()
	if pressed then
		if ply:InVehicle() then return end
		ownAllowed = cv_allowtp:GetBool()
		ownAiming = true
		CreateBeam(ply)
		SendAim(true)
		return
	end
	local target = beams[ply] and beams[ply].target
	StopOwn()
	if target and not ply:InVehicle() then
		net.Start("vrmod_teleport")
		net.WriteVector(target)
		net.SendToServer()
	end
end)

net.Receive("vrmod_teleport_aim",function()
	local ply, on, allowed = net.ReadEntity(), net.ReadBool(), net.ReadBool()
	if not IsValid(ply) then return end
	if ply == LocalPlayer() then
		if on then
			ownAllowed = allowed
		elseif not ply:Alive() then --not the answer to letting go, it may be aiming again
			RemoveBeam(ply)
		end
	elseif on and settings.vrmod_teleport_others then
		if not beams[ply] then
			CreateBeam(ply)
		end
		if beams[ply] then
			beams[ply].serverAllowed = allowed
		end
	else
		RemoveBeam(ply)
	end
	hook.Run("VRMod_TeleportAim", ply, on, allowed)
end)

hook.Add("VRMod_PreRender","teleport",function()
	local beam = beams[LocalPlayer()]
	local hand = session.tracking.pose_lefthand
	if beam and hand then
		UpdateBeam(LocalPlayer(), beam, hand.pos, hand.ang:Forward(), ownAllowed)
	end
end)

--the others: their hand is known, so that is enough to draw the same beam
hook.Add("PreRender","vrmod_teleport_others",function()
	for ply,beam in pairs(beams) do
		if ply == LocalPlayer() then continue end
		if not IsValid(ply) or not vrmod.IsPlayerInVR(ply) then
			RemoveBeam(ply)
			continue
		end
		local pos, ang = vrmod.GetLeftHandPose(ply)
		if ply:IsDormant() or not pos or pos:IsZero() then
			beam.visible = false
			continue
		end
		UpdateBeam(ply, beam, pos, ang:Forward(), beam.serverAllowed)
	end
end)

hook.Add("VRMod_Exit","vrmod_teleport",function(ply)
	if ply == LocalPlayer() then
		StopOwn()
	else
		RemoveBeam(ply)
	end
end)
hook.Add("VRMod_EnterVehicle","vrmod_teleport",StopOwn)
