if SERVER then return end

--Spoken help from a floating head. It talks while the player looks at it, pauses when they look away and
--continues when they look back.
--
--	local speech = vrmod.CreateHelpSpeech(name, pos)	plays sound/vrmod/help/<name>.ogg
--	speech:Remove()

local session = vrmod.state.session

--a folder in the game files, or a web address such as "https://raw.githubusercontent.com/<user>/<repo>/<branch>/sound/vrmod/help/"
local source = "sound/vrmod/help/"

local headModel = "models/kleiner.mdl"
local startAngle = math.cos(math.rad(35)) --looking at it
local stopAngle = math.cos(math.rad(50)) --looking away, larger so that it doesn't stutter at the edge

local meta = {}
meta.__index = meta

local function CreateHead(pos)
	local head = ClientsideModel(headModel)
	if not IsValid(head) then return end
	local headBone = head:LookupBone("ValveBiped.Bip01_Head1")
	if not headBone then
		head:Remove()
		return
	end
	--hide everything but the head
	for i = 0,head:GetBoneCount()-1 do
		if i ~= headBone then
			head:ManipulateBoneScale(i, Vector(0,0,0))
		end
	end
	--what is left of the body hangs below the chin
	local up = Vector(0,0,1)
	function head:RenderOverride()
		local clipping = render.EnableClipping(true)
		render.PushCustomClipPlane(up, self.vrmod_clip or 0)
		self:DrawModel()
		render.PopCustomClipPlane()
		render.EnableClipping(clipping)
	end
	head:SetPos(pos)
	head:SetupBones()
	local mtx = head:GetBoneMatrix(headBone)
	head.vrmod_headOffset = mtx and WorldToLocal(mtx:GetTranslation(), Angle(0,0,0), pos, head:GetAngles()) or Vector(0,0,64)
	head.vrmod_jaw = head.GetFlexIDByName and head:GetFlexIDByName("jaw_drop")
	return head
end

function meta:Think()
	local hmd = session.tracking.hmd
	if not hmd then return end
	local dir = self.pos - hmd.pos
	dir:Normalize()
	local dot = hmd.ang:Forward():Dot(dir)
	local channel = IsValid(self.channel) and self.channel
	
	if channel and not self.finished then
		if self.playing then
			if channel:GetState() == GMOD_CHANNEL_STOPPED then
				self.playing = false
				self.finished = true
			elseif dot < stopAngle then
				channel:Pause()
				self.playing = false
			end
		elseif dot > startAngle then
			channel:Play()
			self.playing = true
		end
	end
	
	local head = self.head
	if IsValid(head) then
		local ang = Angle(0, (hmd.pos - self.pos):Angle().yaw, 0) --face the player
		head.vrmod_clip = self.pos.z - 3
		head:SetAngles(ang)
		head:SetPos(self.pos - LocalToWorld(head.vrmod_headOffset, Angle(0,0,0), Vector(0,0,0), ang))
		if head.vrmod_jaw then
			local left, right = 0, 0
			if self.playing and channel then left, right = channel:GetLevel() end
			head:SetFlexWeight(head.vrmod_jaw, math.min(math.max(left, right)*2, 1))
		end
	end
end

function meta:Remove()
	if self.removed then return end
	self.removed = true
	hook.Remove("VRMod_PreRender", self.hookName)
	if IsValid(self.channel) then self.channel:Stop() end
	if IsValid(self.head) then self.head:Remove() end
end

function meta:IsValid()
	return not self.removed
end

function vrmod.CreateHelpSpeech(name, pos)
	local speech = setmetatable({ pos = pos, head = CreateHead(pos), playing = false, finished = false, hookName = "vrmod_help_speech_"..name }, meta)
	local play = string.match(source, "^https?://") and sound.PlayURL or sound.PlayFile
	play(source..name..".ogg", "noplay noblock", function(channel, errorId, errorName)
		if not IsValid(channel) then
			print("VRMod: help speech \""..name.."\" failed to load: "..tostring(errorName))
			return
		end
		if speech.removed then
			channel:Stop()
			return
		end
		speech.channel = channel
	end)
	hook.Add("VRMod_PreRender", speech.hookName, function() speech:Think() end)
	return speech
end
