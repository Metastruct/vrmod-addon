--[[

	this is a shitty temporary workaround for some addons breaking player:GetModel() on the client
	
	for example, clear a pac3 outfit that changed your player model, then change your pm normally using the default gmod player model selector
	and player:GetModel() will always return the old model no matter how many times you change pm
	
	other addons, for example outfitter, change the model only on the client. then player:GetModel() is right and the one
	from the server is not. session.GetPlayerModel(ply) finds out which one the player has.

--]]

if CLIENT then

	net.Receive("vrmod_pmchange",function()
		local ply = player.GetBySteamID(net.ReadString())
		local model = net.ReadString()
		if ply then
			ply.vrmod_pm = model
			ply.vrmod_pm_before = ply:GetModel()
			--print("model change",ply,model)
		end
	end)
	
	local state = vrmod.state
	local session, players = state.session, state.players
	local fullBodyInfo = state.Cache("fbt") --see full_body.lua
	
	local function BoneNames(ent)
		local names = {}
		for i = 0, ent:GetBoneCount()-1 do
			names[#names+1] = ent:GetBoneName(i)
		end
		return table.concat(names, "\n")
	end
	
	local skeletons = {} --model = names of its bones
	local function Skeleton(model)
		if not skeletons[model] then
			local ent = ClientsideModel(model)
			if not IsValid(ent) then return "" end
			ent:SetupBones() --before this a model that was just loaded has the right number of bones, but no names
			skeletons[model] = BoneNames(ent)
			ent:Remove()
		end
		return skeletons[model]
	end
	
	function session.GetPlayerModel(ply)
		local current, fromServer = ply:GetModel(), ply.vrmod_pm
		if not fromServer or fromServer == current then return current end
		local names = BoneNames(ply)
		local isCurrent, isFromServer = Skeleton(current) == names, Skeleton(fromServer) == names
		if isCurrent ~= isFromServer then
			return isCurrent and current or fromServer
		end
		--both have the same bones: GetModel() is only believed when it has changed since then
		return ply.vrmod_pm_before == current and fromServer or current
	end
	
	--Hides the own head in the eyes. Ears, eyes, a jaw or a hat can have bones of their own that stay visible when only the
	--head bone is scaled. The whole head goes into the neck, or the skin between the two would be stretched in front of the eyes
	local zeroVec, oneVec = Vector(0,0,0), Vector(1,1,1)
	local headBones, headBone, headModel, headCount = {}
	local hiddenPly, hiddenMatrices
	
	local function RestoreHead(ply)
		if not hiddenPly or ply and hiddenPly ~= ply then return end
		if IsValid(hiddenPly) and hiddenPly:GetBoneCount() == headCount then
			for bone, mtx in pairs(hiddenMatrices) do
				if hiddenPly:GetBoneMatrix(bone) then
					hiddenPly:SetBoneMatrix(bone, mtx)
				end
			end
		end
		hiddenPly, hiddenMatrices = nil, nil
	end
	
	--before the bones are set up
	function session.UpdateOwnHead(ply, head)
		RestoreHead(ply)
		local ep = EyePos()
		local hide = not session.showHead and (ep == session.eyePosLeft or ep == session.eyePosRight) and ply:GetViewEntity() == ply
		ply:ManipulateBoneScale(head, hide and zeroVec or oneVec)
		return hide
	end
	
	--after the bones are set up
	function session.HideOwnHead(ply, head)
		local model, count = ply:GetModel(), ply:GetBoneCount()
		if head ~= headBone or model ~= headModel or count ~= headCount then
			headBones, headBone, headModel, headCount = {}, head, model, count
			for i = 0, count-1 do
				local bone = i
				while bone and bone >= 0 and bone ~= head do
					bone = ply:GetBoneParent(bone)
				end
				if bone == head then
					headBones[#headBones+1] = i
				end
			end
		end
		local neck = ply:GetBoneMatrix(ply:GetBoneParent(head))
		if not neck then return end
		local hidden = Matrix()
		hidden:SetTranslation(neck:GetTranslation())
		hidden:SetAngles(neck:GetAngles())
		hidden:SetScale(zeroVec)
		hiddenPly, hiddenMatrices = ply, {}
		for i = 1,#headBones do
			local bone = headBones[i]
			local mtx = ply:GetBoneMatrix(bone)
			if mtx then --prevent unwritable bone errors
				hiddenMatrices[bone] = mtx
				ply:SetBoneMatrix(bone, hidden)
			end
		end
	end
	
	--other addons attach things to the head, for them it is where it was
	hook.Add("PostPlayerDraw","vrmod_hide_head",RestoreHead)
	
	--The body in vr is made for one model. Make it again when the player gets another one
	local checked = state.Cache("playermodel")
	local settleTime = 0.1 --seconds, some addons set the model several times in a row
	
	hook.Add("Think","vrmod_playermodel",function()
		for ply in pairs(players) do
			if not IsValid(ply) or not vrmod.IsPlayerInVR(ply) then
				checked[ply] = nil
				continue
			end
			local current, fromServer, bones = ply:GetModel(), ply.vrmod_pm, ply:GetBoneCount()
			local last = checked[ply]
			if not last then
				checked[ply] = { current = current, fromServer = fromServer, bones = bones, model = session.GetPlayerModel(ply) }
			elseif last.current ~= current or last.fromServer ~= fromServer or last.bones ~= bones then
				last.current, last.fromServer, last.bones = current, fromServer, bones
				last.changed = RealTime()
			elseif last.changed and RealTime()-last.changed > settleTime then
				last.changed = nil
				local model = session.GetPlayerModel(ply)
				if model ~= last.model then
					last.model = model
					local info = fullBodyInfo[ply]
					if info and (info.active or last.fullBody) then
						session.StartFullBodyTracking(ply)
						last.fullBody = not info.active --the model doesn't support it, try again with the next one
					else
						session.StartCharacterSystem(ply)
					end
				end
			end
		end
	end)


elseif SERVER then
	util.AddNetworkString("vrmod_pmchange")

	hook.Add("InitPostEntity","vrmod_pmchange",function()
	
		local og = getmetatable(Entity(0)).SetModel
		
		getmetatable(Entity(0)).SetModel = function(...)
			local args = {...}
			og(unpack(args))
			if args[1]:IsPlayer() then
				net.Start("vrmod_pmchange")
				net.WriteString(args[1]:SteamID())
				net.WriteString(args[2])
				net.Broadcast()
			end
		end
	
	end)


end