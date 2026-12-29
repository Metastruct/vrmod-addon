-- One mock server plus any number of mock clients, each a separate Lua environment.
-- Shared state lives in "edicts"; every realm has its own entity objects (userdata,
-- as in GMod) for them, so an entity can be recreated in one realm only.
local ffi = require("ffi")
local G = require("gmath")
local translate = require("translate").translate
local skeleton = require("skeleton")
local V, A = G.Vector, G.Angle

local W = {}
W.__index = W
local D = setmetatable({}, { __mode = "k" }) -- entity userdata -> realm-local data
W.D = D

local f32 = ffi.new("float[1]")
local function tofloat(x) f32[0] = x return tonumber(f32[0]) end
local function trunc(x) return x < 0 and math.ceil(x) or math.floor(x) end

---------------------------------------------------------------- addon source tree
local trees = {}
local function listFiles(path)
	local list, p, root = {}, nil, nil
	if jit.os == "Windows" then -- full paths with backslashes; the first line is the directory itself
		p = io.popen('cd /d "' .. path:gsub("/", "\\") .. '" && cd && dir /s /b /a-d lua models materials 2>nul')
		root = (p:read("*l") or ""):gsub("[\r\\]+$", "")
	else
		p = io.popen("cd '" .. path:gsub("'", "'\\''") .. "' && find lua models materials -type f 2>/dev/null")
	end
	for f in p:lines() do
		if root then f = f:gsub("\r$", ""):sub(#root + 2):gsub("\\", "/") end
		list[#list + 1] = f
	end
	p:close()
	table.sort(list)
	return list
end

local function loadTree(path)
	if trees[path] then return trees[path] end
	local t = { files = {}, dirs = {}, chunks = {}, all = {} }
	for _, f in ipairs(listFiles(path)) do
		t.all[f] = true
		local l = f:match("^lua/(.*)$")
		if l and l:find("%.lua$") then t.files[#t.files + 1] = l end
	end
	if #t.files == 0 then error("no lua files under " .. path .. "/lua") end
	trees[path] = t
	t.path = path
	return t
end

local function compile(tree, rel, patches)
	local patch = patches and patches[rel]
	local c = not patch and tree.chunks[rel]
	if not c then
		local f = io.open(tree.path .. "/lua/" .. rel, "rb")
		if not f then return nil, "Couldn't include file '" .. rel .. "' (File not found)" end
		local src = f:read("*a")
		f:close()
		local ok, res = pcall(translate, src)
		if not ok then return nil, rel .. ": " .. res end
		c = res
		if patch then
			local a, b = c:find(patch[1], 1, true)
			if not a then return nil, rel .. ": text to patch not found" end
			c = c:sub(1, a - 1) .. patch[2] .. c:sub(b + 1)
		else tree.chunks[rel] = c end
	end
	return loadstring(c, "@" .. rel)
end

---------------------------------------------------------------- world
function W.new(path, opt)
	local self = setmetatable({}, W)
	self.opt = opt or {}
	self.tree = loadTree(path)
	self.time, self.tick, self.frame = 10, 0, 0
	self.edicts, self.nextIndex, self.nextUser = {}, 129, 2
	self.clients, self.realms = {}, {}
	self.queue, self.errors, self.log = {}, {}, {}
	self.wire, self.sent = {}, {}
	self.netWarnings = {}
	self.edicts[0] = { index = 0, class = "worldspawn", pos = V(), ang = A() }
	self.sv = self:newRealm("server")
	self:loadAddon(self.sv)
	return self
end

function W:fail(realm, where, err)
	self.errors[#self.errors + 1] = { realm = realm.name, where = where, err = tostring(err) }
	if self.opt.verbose then print("LUA ERROR", realm.name, where, err) end
end
-- run as the engine would: an error is reported and does not stop the engine
function W:call(realm, where, fn, ...)
	local n, args = select("#", ...), { ... }
	local function tb(e)
		if self.opt.trace then return debug.traceback(tostring(e), 2) end
		return tostring(e)
	end
	local r = { xpcall(function() return fn(unpack(args, 1, n)) end, tb) }
	if not r[1] then self:fail(realm, where, r[2]) return end
	return unpack(r, 2, 10)
end

---------------------------------------------------------------- bones
local function newBones(d)
	local model = skeleton.models[d.model or d.ed.model]
	if d.skelFor ~= model then d.skelFor, d.bones = model, nil end
	return model
end

local function setupBones(ent, d)
	local model = newBones(d)
	if not model then return end
	local w = d.realm.world
	if not (w.opt.cheapBones and d.bones) then
		local pos = d.pos or d.ed.pos
		local ang = d.renderAng or d.ang or d.ed.ang
		if d.ed.player then ang = A(0, ang.yaw, 0) end
		-- matrices are never changed in place, so an unchanged pose can be reused
		local c = d.poseCache
		if not (c and c.model == model and c.pos == pos and c.ang == ang and c.manip == d.manipSerial) then
			local out = {}
			local base = G.matrix(pos, ang)
			for i, b in ipairs(model.bones) do
				local m = G.mul(out[b.parent + 1] or base, b.rel)
				local manip = d.manipAng and d.manipAng[i - 1]
				if manip then m = G.mul(m, G.matrix(nil, manip)) end
				out[i] = m
			end
			c = { model = model, pos = V(pos), ang = A(ang), manip = d.manipSerial, out = out }
			d.poseCache = c
		end
		d.bones = {}
		for i = 1, #c.out do d.bones[i] = c.out[i] end
	end
	d.bonesValid = true
	if not d.inBuild then
		d.inBuild = true
		local cbs = d.callbacks and d.callbacks.BuildBonePositions
		if cbs then
			local ids = {}
			for id in pairs(cbs) do ids[#ids + 1] = id end
			table.sort(ids)
			for _, id in ipairs(ids) do
				if cbs[id] then w:call(d.realm, "BuildBonePositions", cbs[id], ent, #model.bones) end
			end
		end
		d.inBuild = false
	end
end

local function drawModel(ent)
	local d = D[ent]
	if not d or not d.valid then error("Tried to use a NULL entity!", 2) end
	local ro = d.tab.RenderOverride
	if ro and not d.inOverride then
		d.inOverride = true
		local ok, err = pcall(ro, ent)
		d.inOverride = false
		if not ok then error(err, 0) end
		return
	end
	d.bonesValid = false
	d.drawCount = (d.drawCount or 0) + 1
	if d.ed.player then
		local hook = d.realm.env.hook
		if hook.Run("PrePlayerDraw", ent, 1) == true then return end
		if not d.bonesValid then setupBones(ent, d) end
		if not d.realm.world.opt.cheapBones and d.bones then
			d.drawn = {}
			for i, m in ipairs(d.bones) do d.drawn[i - 1] = m end
			d.drawnPos = V(d.pos or d.ed.pos)

		end
		hook.Run("PostPlayerDraw", ent, 1)
	else
		if not d.bonesValid then setupBones(ent, d) end
		d.drawnPos, d.drawnAng = V(d.pos or d.ed.pos), A(d.ang or d.ed.ang)
	end
end

---------------------------------------------------------------- entity metatables
local function makeMetas(realm)
	local w, env = realm.world, realm.env
	local E, P, WP, VH = { MetaName = "Entity" }, { MetaName = "Player" }, { MetaName = "Weapon" }, { MetaName = "Vehicle" }
	realm.meta = { Entity = E, Player = P, Weapon = WP, Vehicle = VH }
	local function data(s, level)
		local d = D[s]
		if not d then error("bad self (Entity expected, got " .. type(s) .. ")", 3) end
		if not d.valid then error("Tried to use a NULL entity!", 3) end
		return d
	end
	local function install(m, base)
		m.__index = function(s, k)
			local v = m[k]
			if v ~= nil then return v end
			if base then v = base[k] if v ~= nil then return v end end
			local d = D[s]
			if d and d.valid then return d.tab[k] end
		end
		m.__newindex = function(s, k, v)
			local d = D[s]
			if not d.valid then error("Tried to use a NULL entity!", 2) end
			d.tab[k] = v
		end
		m.__tostring = function(s)
			local d = D[s]
			if not d.valid then return "[NULL Entity]" end
			if d.ed.player then return ("Player [%d][%s]"):format(d.ed.index, d.ed.name) end
			return ("Entity [%d][%s]"):format(d.ed.index, d.ed.class)
		end
	end
	install(E) install(P, E) install(WP, E) install(VH, E)

	function E:IsValid() local d = D[self] return d ~= nil and d.valid and d.ed.index ~= 0 end
	function E:IsPlayer() local d = D[self] return d.valid and d.ed.player == true or false end
	function E:IsWorld() return D[self].ed.index == 0 end
	function E:IsVehicle() return D[self].ed.vehicle == true end
	function E:Armor() return 0 end
	function E:GetAmmoCount() return 0 end
	function E:Clip1() return 0 end
	function E:GetPrimaryAmmoType() return 0 end
	function E:GetSecondaryAmmoType() return 0 end
	function E:GetSlot() return 0 end
	function E:GetSlotPos() return 0 end
	function E:GetPrintName() return self:GetClass() end
	function E:IsWeapon() return D[self].ed.weapon == true end
	function E:IsNPC() return false end
	function E:IsDormant() data(self) return false end
	function E:GetTable() local d = D[self] return d.valid and d.tab or nil end
	function E:EntIndex() local d = D[self] return d.valid and d.ed.index or 0 end
	function E:GetClass() return data(self).ed.class end
	function E:GetCreationID() return data(self).id end
	function E:GetPos() local d = data(self) return V(d.pos or d.ed.pos) end
	function E:SetPos(p) local d = data(self) if realm.server then d.ed.pos = V(p) else d.pos = V(p) end end
	E.GetNetworkOrigin = function(self) return V(data(self).ed.pos) end
	E.WorldSpaceCenter = function(self) return self:GetPos() + V(0, 0, 36) end
	function E:GetAngles()
		local d = data(self)
		if d.ed.inVehicle then return A(d.ed.inVehicle.ang) end
		return A(d.ang or d.ed.ang)
	end
	function E:SetAngles(a) local d = data(self) if realm.server then d.ed.ang = A(a) else d.ang = A(a) end end
	E.GetRenderAngles = function(self) local d = data(self) return A(d.renderAng or d.ang or d.ed.ang) end
	E.SetRenderAngles = function(self, a) data(self).renderAng = a and A(a) end
	E.GetRenderOrigin, E.SetRenderOrigin = E.GetPos, E.SetPos
	function E:EyePos() local d = data(self) return self:GetPos() + V(d.ed.viewOffset or V(0, 0, 64)) end
	function E:EyeAngles() return A(data(self).ed.eyeAng or A()) end
	function E:GetVelocity() return V(data(self).ed.vel or V()) end
	function E:SetVelocity(v) data(self).ed.vel = V(v) end
	function E:GetModel() local d = data(self) return d.model or d.ed.model end
	function E:SetModel(m) local d = data(self) if realm.server then d.ed.model = m else d.model = m end end
	function E:GetMoveType() return data(self).ed.moveType or 2 end
	function E:SetNWBool(k, v) local ed = data(self).ed ed.nw = ed.nw or {} ed.nw[k] = v end
	function E:GetNWBool(k, default) local v = (data(self).ed.nw or {})[k] if v == nil then return default or false end return v end
	function E:SetMoveType(m) data(self).ed.moveType = m end
	function E:GetGroundEntity() data(self) return realm:ent(w.edicts[0]) end
	function E:OnGround() data(self) return true end
	E.IsOnGround = E.OnGround
	function E:GetForward() return self:GetAngles():Forward() end
	function E:LocalToWorld(v) return (G.LocalToWorld(v, A(), self:GetPos(), self:GetAngles())) end
	function E:WorldToLocal(v) return (G.WorldToLocal(v, A(), self:GetPos(), self:GetAngles())) end
	function E:GetWorldTransformMatrix() return G.matrix(self:GetPos(), self:GetAngles()) end
	function E:OBBMins() return V(data(self).ed.mins or V(-8, -8, -8)) end
	function E:OBBMaxs() return V(data(self).ed.maxs or V(8, 8, 8)) end
	function E:GetBodygroup() return 0 end
	function E:GetFlexNum() data(self) return 4 end
	function E:GetFlexWeight(i) local d = data(self) return d.flex and d.flex[i] or 0 end
	function E:SetFlexWeight(i, v) local d = data(self) d.flex = d.flex or {} d.flex[i] = v end
	function E:SetEyeTarget(v) data(self).eyeTarget = V(v) end
	function E:GetCollisionGroup() return data(self).ed.collisionGroup or 0 end
	function E:SetCollisionGroup(g) data(self).ed.collisionGroup = g end
	function E:GetKeyValues() return {} end
	function E:Health() return data(self).ed.alive == false and 0 or 100 end
	function E:GetOwner() local o = data(self).ed.owner return o and realm:ent(o) or env.NULL end
	function E:GetAttachment(i)
		if data(self).ed.vehicle then return { Pos = self:LocalToWorld(V(0, 0, 62)), Ang = self:GetAngles() + A(0, 90, 0) } end
		if i == 1 and self:GetClass() ~= "class C_BaseFlex" and not data(self).ed.player then return { Pos = self:GetPos() + self:GetAngles():Forward() * 10, Ang = self:GetAngles() } end
	end
	function E:LookupAttachment(n) data(self) return n == "vehicle_driver_eyes" and 1 or 0 end
	for _, n in ipairs { "DrawShadow", "SetLOD", "SetRenderBounds", "SetRenderMode", "SetColor", "AddEffects", "RemoveEffects",
		"SetParent", "SetOwner", "PhysicsInit", "SetSolid", "Spawn", "Activate", "SetNotSolid", "SetMaterial", "SetSequence", "ResetSequence",
		"SetCycle", "InvalidateBoneCache", "DestroyShadow", "SetModelScale", "FrameAdvance", "SetTransmitWithParent", "EmitSound", "Fire", "SetHoldType" } do
		E[n] = function(self) data(self) end
	end
	function E:Use(ply) local u = data(self).ed u.uses = u.uses or {} u.uses[#u.uses + 1] = ply end
	function E:AddCallback(name, fn)
		local d = data(self)
		if type(fn) ~= "function" then error("AddCallback: function expected", 2) end
		d.callbacks = d.callbacks or {}
		d.callbacks[name] = d.callbacks[name] or {}
		d.cbid = (d.cbid or 0) + 1
		d.callbacks[name][d.cbid] = fn
		return d.cbid
	end
	function E:GetCallbacks(name)
		local d, r = data(self), {}
		for k, v in pairs(d.callbacks and d.callbacks[name] or {}) do r[k] = v end
		return r
	end
	function E:RemoveCallback(name, id)
		local d = data(self)
		if d.callbacks and d.callbacks[name] and id ~= nil then d.callbacks[name][id] = nil end
	end
	function E:CallOnRemove(name, fn, ...) local d = data(self) d.onRemove = d.onRemove or {} d.onRemove[name] = { fn, ... } end
	function E:RemoveCallOnRemove(name) local d = data(self) if d.onRemove then d.onRemove[name] = nil end end
	function E:Remove()
		local d = data(self)
		if d.clientside then realm.csEnts[self] = nil realm:invalidate(self, false) return end
		if realm.server then w:removeEdict(d.ed) end
	end
	-- bones
	function E:SetupBones() setupBones(self, data(self)) end
	function E:DrawModel() drawModel(self) end
	function E:SetNoDraw(b) data(self).noDraw = b end
	function E:GetNoDraw() return data(self).noDraw == true end
	function E:GetBoneCount() local m = newBones(data(self)) return m and #m.bones or 0 end
	function E:LookupBone(n)
		if type(n) ~= "string" then error("bad argument #1 to 'LookupBone' (string expected, got " .. type(n) .. ")", 2) end
		local m = newBones(data(self)) return m and m.index[n]
	end
	local function boneArg(i, fn) if type(i) ~= "number" then error("bad argument #1 to '" .. fn .. "' (number expected, got " .. type(i) .. ")", 3) end end
	-- a clientside model that was just made has its bones, but no names for them until the first SetupBones, as in the game
	function E:GetBoneName(i) boneArg(i, "GetBoneName") local d = data(self) local m = newBones(d) if d.clientside and not d.bones then return "__INVALIDBONE__" end local b = m and m.bones[i + 1] return b and b.name or "__INVALIDBONE__" end
	function E:GetBoneParent(i) boneArg(i, "GetBoneParent") local m = newBones(data(self)) local b = m and m.bones[i + 1] return b and b.parent or -1 end
	function E:GetChildBones(i)
		boneArg(i, "GetChildBones")
		local r, m = {}, newBones(data(self))
		for k, b in ipairs(m and m.bones or {}) do if b.parent == i then r[#r + 1] = k - 1 end end
		return r
	end
	local function ensure(self, d) newBones(d) if not d.bones then setupBones(self, d) end return d.bones end
	function E:GetBoneMatrix(i)
		boneArg(i, "GetBoneMatrix")
		local d = data(self)
		local b = ensure(self, d)
		local m = b and b[i + 1]
		return m and G.Matrix(m) or nil
	end
	function E:SetBoneMatrix(i, m)
		boneArg(i, "SetBoneMatrix")
		if not G.ismatrix(m) then error("bad argument #2 to 'SetBoneMatrix' (VMatrix expected, got " .. type(m) .. ")", 2) end
		local d = data(self)
		local b = ensure(self, d)
		if b and b[i + 1] then b[i + 1] = w.opt.cheapBones and m or G.Matrix(m) end
	end
	function E:GetBonePosition(i) local m = self:GetBoneMatrix(i) if m then return m:GetTranslation(), m:GetAngles() end return self:GetPos(), A() end
	function E:SetBonePosition(i, p, a) self:SetBoneMatrix(i, G.matrix(p, a)) end
	function E:ManipulateBoneAngles(i, a)
		boneArg(i, "ManipulateBoneAngles")
		if not G.isangle(a) then error("bad argument #2 to 'ManipulateBoneAngles' (Angle expected)", 2) end
		local d = data(self)
		d.manipAng = d.manipAng or {}
		local old, new = d.manipAng[i], (i >= 0 and not a:IsZero()) and A(a) or nil
		if (old or new) and not (old and new and old == new) then d.manipSerial = (d.manipSerial or 0) + 1 end
		d.manipAng[i] = new
	end
	function E:GetManipulateBoneAngles(i) local d = data(self) return A(d.manipAng and d.manipAng[i] or A()) end
	function E:ManipulateBoneScale(i, v)
		boneArg(i, "ManipulateBoneScale")
		local d = data(self)
		d.manipScale = d.manipScale or {}
		d.manipScale[i] = (v.x ~= 1 or v.y ~= 1 or v.z ~= 1) and V(v) or nil
	end
	function E:GetManipulateBoneScale(i) local d = data(self) return V(d.manipScale and d.manipScale[i] or V(1, 1, 1)) end
	-- physics
	function E:GetPhysicsObject()
		local ed = data(self).ed
		return ed.phys and realm:phys(ed) or realm.nullPhys
	end
	function E:PhysWake() data(self) end
	function E:StartMotionController() data(self).ed.motion = data(self).ed.motion or {} end
	function E:StopMotionController() data(self).ed.motion = nil end
	function E:AddToMotionController(p) local ed = data(self).ed ed.motion = ed.motion or {} ed.motion[p.ed] = true end
	function E:RemoveFromMotionController(p) local ed = data(self).ed if ed.motion then ed.motion[p.ed] = nil end end

	-- players
	local C = realm.count
	function P:SteamID()
		C.SteamID = C.SteamID + 1
		local ed = data(self).ed
		if ed.bot then return realm.server and "BOT" or (w.opt.clientBotSteamID or "BOT") end
		if w.opt.singleplayer and realm.server then return "STEAM_ID_PENDING" end
		return ed.steamid
	end
	function P:SteamID64() C.SteamID64 = C.SteamID64 + 1 local ed = data(self).ed return ed.bot and tostring(90071996842377216 + ed.index) or tostring(76561197960265728 + ed.index) end
	function P:AccountID() local ed = data(self).ed return ed.bot and 0 or ed.index end
	function P:UniqueID() return tostring(data(self).ed.index) end
	function P:UserID() return data(self).ed.userid end
	function P:IsBot() return data(self).ed.bot == true end
	function P:IsListenServerHost() return false end
	function P:Nick() return data(self).ed.name end
	P.Name, P.GetName = P.Nick, P.Nick
	function P:GetInfoNum(n, default)
		for _, c in ipairs(w.clients) do if c.ed == data(self).ed and c.convars[n] then return tonumber(c.convars[n].value) or default end end
		return default
	end
	function P:Alive() return data(self).ed.alive ~= false end
	function P:InVehicle() return data(self).ed.inVehicle ~= nil end
	function P:GetVehicle() local v = data(self).ed.inVehicle return v and realm:ent(v) or env.NULL end
	function P:GetViewEntity() local d = data(self) return d.ed.viewEnt and realm:ent(d.ed.viewEnt) or self end
	function P:GetViewModel() local d = data(self) if not d.viewmodel then d.viewmodel = realm:clientside("models/weapons/c_arms.mdl", "viewmodel") realm.csEnts[d.viewmodel] = nil end return d.viewmodel end
	function P:GetActiveWeapon() local wep = data(self).ed.active return wep and realm:ent(wep) or env.NULL end
	function P:GetWeapon(c) for _, x in ipairs(data(self).ed.weapons or {}) do if x.class == c then return realm:ent(x) end end return env.NULL end
	function P:HasWeapon(c) return self:GetWeapon(c):IsValid() end
	function P:GetWeapons() local r = {} for i, x in ipairs(data(self).ed.weapons or {}) do r[i] = realm:ent(x) end return r end
	function P:Give(c)
		local ed = data(self).ed
		if self:HasWeapon(c) then return env.NULL end
		ed.weapons = ed.weapons or {}
		local x = w:addEdict { class = c, weapon = true, model = "", vm = c == "weapon_vrmod_empty" and "models/weapons/c_arms.mdl" or "models/weapons/c_pistol.mdl", pos = ed.pos, ang = A(), owner = ed }
		ed.weapons[#ed.weapons + 1] = x
		return realm:ent(x)
	end
	function P:StripWeapon(c)
		local ed = data(self).ed
		for i, x in ipairs(ed.weapons or {}) do
			if x.class == c then
				table.remove(ed.weapons, i)
				if ed.active == x then ed.active = nil end
				w:removeEdict(x) return
			end
		end
	end
	function P:SelectWeapon(c)
		local ed = data(self).ed
		local new = self:GetWeapon(type(c) == "string" and c or c:GetClass())
		if not new:IsValid() or D[new].ed == ed.active then return end
		if realm.server then
			if env.hook.Run("PlayerSwitchWeapon", self, self:GetActiveWeapon(), new) == true then return end
		end
		ed.active = D[new].ed
	end
	function P:SetActiveWeapon(x) data(self).ed.active = x:IsValid() and D[x].ed or nil end
	function P:GetViewOffset() return V(data(self).ed.viewOffsetBase or V(0, 0, 64)) end
	function P:SetViewOffset(v) if not G.isvector(v) then error("bad argument #1 to 'SetViewOffset' (Vector expected, got " .. type(v) .. ")", 2) end data(self).ed.viewOffsetBase = V(v) end
	function P:GetCurrentViewOffset() return V(data(self).ed.viewOffset or V(0, 0, 64)) end
	function P:SetCurrentViewOffset(v) if not G.isvector(v) then error("bad argument #1 to 'SetCurrentViewOffset' (Vector expected, got " .. type(v) .. ")", 2) end data(self).ed.viewOffset = V(v) end
	function P:TestPVS(x) return w.opt.pvs == nil or w.opt.pvs(self, x) end
	E.TestPVS = P.TestPVS
	function P:PickupObject(e) data(self).ed.pickedUp = (data(self).ed.pickedUp or 0) + 1 end
	function P:DropObject() data(self) end
	function P:ConCommand(s) local ed = data(self).ed ed.concmds = ed.concmds or {} ed.concmds[#ed.concmds + 1] = s end
	function P:ChatPrint(s) local ed = data(self).ed ed.chat = ed.chat or {} ed.chat[#ed.chat + 1] = s end
	function P:GetDuckSpeed() return 0.3 end
	function P:GetMaxSpeed() return 200 end
	P.GetWalkSpeed, P.GetRunSpeed = P.GetMaxSpeed, P.GetMaxSpeed
	function P:GetSlowWalkSpeed() return 100 end
	function P:IsSpeaking() return false end
	function P:Team() return 1 end
	function P:KeyDown() return false end
	function P:GetEyeTrace() return { Entity = realm:ent(w.edicts[0]), HitPos = V() } end
	function P:Crouching() return false end
	function P:GetAimVector() return self:EyeAngles():Forward() end
	function WP:GetWeaponViewModel() return data(self).ed.vm or "" end
	function WP:GetWeaponWorldModel() return "" end
end

---------------------------------------------------------------- physics objects
local PhysMeta = {}
PhysMeta.__index = PhysMeta
function PhysMeta:IsValid() return self.ed.phys ~= nil and not self.ed.removed end
function PhysMeta:IsMoveable() return self.ed.phys.moveable end
PhysMeta.IsMotionEnabled = PhysMeta.IsMoveable
function PhysMeta:EnableMotion(b) self.ed.phys.moveable = b end
function PhysMeta:GetMass() return self.ed.phys.mass end
function PhysMeta:HasGameFlag() return false end
function PhysMeta:Wake() end
function PhysMeta:GetEntity() return self.realm:ent(self.ed) end
function PhysMeta:GetPos() return V(self.ed.pos) end
function PhysMeta:GetAngles() return A(self.ed.ang) end
function PhysMeta:SetPos(p) self.ed.pos = V(p) end
function PhysMeta:SetAngles(a) self.ed.ang = A(a) end
function PhysMeta:GetVelocity() return V(self.ed.vel or V()) end
function PhysMeta:SetVelocity(v) self.ed.vel = V(v) end
function PhysMeta:GetAngleVelocity() return V(self.ed.angvel or V()) end
function PhysMeta:AddAngleVelocity(v) self.ed.angvel = (self.ed.angvel or V()) + v end
function PhysMeta:WorldToLocalVector(v) return (G.WorldToLocal(v, A(), V(), self.ed.ang)) end
function PhysMeta:LocalToWorldVector(v) return (G.LocalToWorld(v, A(), V(), self.ed.ang)) end
function PhysMeta:ComputeShadowControl(p) self.ed.pos, self.ed.ang = V(p.pos), A(p.angle) self.ed.shadow = (self.ed.shadow or 0) + 1 end
function PhysMeta:UpdateShadow(p, a) self.ed.pos, self.ed.ang = V(p), A(a) end

---------------------------------------------------------------- realms
local R = {}
R.__index = R

function R:ent(ed)
	if not ed or ed.removed then return self.env.NULL end
	local e = self.ents[ed.index]
	if e and D[e].ed == ed then return e end
	return self.env.NULL
end
function R:create(ed)
	local kind = ed.player and "Player" or ed.weapon and "Weapon" or ed.vehicle and "Vehicle" or "Entity"
	local e = newproxy(self.proto[kind])
	self.nextId = (self.nextId or 0) + 1
	D[e] = { ed = ed, realm = self, tab = {}, valid = true, id = self.nextId }
	self.ents[ed.index] = e
	self.playerList = nil
	return e
end
function R:invalidate(e, fullUpdate)
	local d = D[e]
	if d.onRemove then for _, t in pairs(d.onRemove) do self.world:call(self, "CallOnRemove", t[1], e, unpack(t, 2)) end end
	d.valid = false
	if self.ents[d.ed.index] == e then self.ents[d.ed.index] = nil end
	self.playerList = nil
end
function R:clientside(model, class)
	local e = newproxy(self.proto.Entity)
	D[e] = { ed = { index = -1, class = class or "class C_BaseFlex", pos = V(), ang = A(), model = model }, realm = self, tab = {}, valid = true, clientside = true }
	self.csEnts[e] = model
	return e
end
function R:phys(ed)
	ed.physObj = ed.physObj or {}
	local p = ed.physObj[self]
	if not p then p = setmetatable({ ed = ed, realm = self }, PhysMeta) ed.physObj[self] = p end
	return p
end
function R:systime() return self.world.time + self.clockOffset end
function R:run(name, ...) return self.world:call(self, "hook " .. name, self.env.hook.Run, name, ...) end
function R:player(ed) return self:ent(ed) end
function R:cvar(name, value) local cv = self.convars[name] if not cv then error("no convar " .. name) end cv:SetString(tostring(value)) end

-- permissive stand-in for rendering and UI only
local function noop() end
local function stubTable(realm, label, t)
	return setmetatable(t or {}, { __index = function(_, k)
		if type(k) == "string" then realm.world.log["stub:" .. label .. "." .. k] = true end
		return noop
	end })
end
local Panel = {}
Panel.__index = function(t, k)
	local v = Panel[k]
	if v ~= nil then return v end
	if type(k) == "string" and k:find("^[A-Z]") and k ~= "Paint" and not k:find("^On") then
		return function() return rawget(t, "_child") or t end
	end
end
function Panel:IsValid() return not rawget(self, "_removed") end
function Panel:Remove() rawset(self, "_removed", true) end
function Panel:MakePopup() end
function Panel:GetName() return rawget(self, "_class") end
function Panel:IsVisible() return not rawget(self, "_removed") end
function Panel:GetChildren() return {} end
function Panel:GetParent() return nil end
local function newPanel(class) return setmetatable({ _class = class or "Panel" }, Panel) end

function W:newRealm(name, ed)
	local world = self
	local r = setmetatable({ world = self, name = name, server = name == "server", ed = ed, ents = {}, csEnts = {}, timers = {}, convars = {},
		concommands = {}, receivers = {}, files = {}, count = { SteamID = 0, SteamID64 = 0, GetBySteamID = 0, GetBySteamID64 = 0, GetAll = 0 }, unknown = {} }, R)
	self.realms[#self.realms + 1] = r
	r.clockOffset = r.server and (self.opt.serverUptime or 1000) or 200 + 137.3 * (#self.realms - 1)
	local env = {}
	r.env = env
	env._G = env
	for _, k in ipairs { "assert", "error", "getfenv", "getmetatable", "ipairs", "next", "pairs", "pcall", "rawequal", "rawget", "rawset", "select",
		"setfenv", "setmetatable", "tonumber", "tostring", "type", "unpack", "xpcall", "collectgarbage", "newproxy", "coroutine", "jit", "bit", "gcinfo" } do env[k] = _G[k] end
	env.os, env.debug = { time = os.time, clock = os.clock, date = os.date }, { traceback = debug.traceback, getinfo = debug.getinfo }
	env.SERVER, env.CLIENT, env.MENU_DLL = r.server, not r.server, false
	env.VERSION, env.BRANCH, env.GAMEMODE_NAME = 250101, "x86-64", "sandbox"
	env.print = function(...)
		local t = { ... }
		for i = 1, select("#", ...) do t[i] = tostring(t[i]) end
		r.lastPrint = table.concat(t, "\t")
		if world.opt.verbose then print("[" .. name .. "] " .. r.lastPrint) end
	end
	env.Msg, env.MsgN, env.MsgC, env.PrintTable = env.print, env.print, env.print, env.print
	env.ErrorNoHalt = function(...) world:fail(r, "ErrorNoHalt", table.concat({ ... })) end
	env.ErrorNoHaltWithStack = env.ErrorNoHalt

	-- library extensions
	local m = setmetatable({}, { __index = nil })
	for k, v in pairs(math) do m[k] = v end
	function m.Clamp(x, a, b) return math.min(math.max(x, a), b) end
	m.NormalizeAngle = G.NormalizeAngle
	function m.AngleDifference(a, b) local d = G.NormalizeAngle(a - b) return d end
	function m.Round(x, n) local p = 10 ^ (n or 0) return math.floor(x * p + 0.5) / p end
	function m.Approach(c, t, i) i = math.abs(i) if c < t then return math.min(c + i, t) end return math.max(c - i, t) end
	function m.Remap(v, a, b, c, d) return c + (v - a) / (b - a) * (d - c) end
	m.Rand = function(a, b) return a + (b - a) * 0.5 end
	m.Truncate = trunc
	m.atan2, m.pow, m.mod, m.log = math.atan2, math.pow, math.fmod, math.log
	env.math = m
	local t = {}
	for k, v in pairs(table) do t[k] = v end
	function t.Copy(x)
		if x == nil then return nil end
		local seen = {}
		local function copy(v)
			if G.isvector(v) then return V(v) elseif G.isangle(v) then return A(v) elseif G.ismatrix(v) then return G.Matrix(v) end
			if type(v) ~= "table" then return v end
			if seen[v] then return seen[v] end
			local c = setmetatable({}, getmetatable(v))
			seen[v] = c
			for a, b in pairs(v) do c[a] = copy(b) end
			return c
		end
		return copy(x)
	end
	function t.Count(x) local n = 0 for _ in pairs(x) do n = n + 1 end return n end
	function t.IsEmpty(x) return next(x) == nil end
	function t.Empty(x) for k in pairs(x) do x[k] = nil end end
	function t.HasValue(x, v) for _, a in pairs(x) do if a == v then return true end end return false end
	function t.KeyFromValue(x, v) for k, a in pairs(x) do if a == v then return k end end end
	function t.RemoveByValue(x, v) for k, a in ipairs(x) do if a == v then table.remove(x, k) return k end end return false end
	function t.GetKeys(x) local q = {} for k in pairs(x) do q[#q + 1] = k end return q end
	function t.Merge(a, b) for k, v in pairs(b) do if type(v) == "table" and type(a[k]) == "table" then t.Merge(a[k], v) else a[k] = v end end return a end
	function t.Add(a, b) for _, v in pairs(b) do a[#a + 1] = v end return a end
	env.table = t
	local s = {}
	for k, v in pairs(string) do s[k] = v end
	function s.Explode(sep, str)
		if sep == "" then local q = {} for i = 1, #str do q[i] = str:sub(i, i) end return q end
		local q, i = {}, 1
		while true do
			local a, b = str:find(sep, i, true)
			if not a then q[#q + 1] = str:sub(i) return q end
			q[#q + 1] = str:sub(i, a - 1) i = b + 1
		end
	end
	s.Split = function(str, sep) return s.Explode(sep, str) end
	s.Trim = function(x) return (x:match("^%s*(.-)%s*$")) end
	s.StartWith = function(x, y) return x:sub(1, #y) == y end
	s.StartsWith = s.StartWith
	s.EndsWith = function(x, y) return y == "" or x:sub(-#y) == y end
	s.Replace = function(x, a, b) return table.concat(s.Explode(a, x), b) end
	s.GetFileFromFilename = function(x) return x:match("[^/\\]*$") end
	s.StripExtension = function(x) return (x:gsub("%.[^%.]*$", "")) end
	env.string = s

	-- types
	env.Vector, env.Angle, env.Matrix = G.Vector, G.Angle, G.Matrix
	env.LocalToWorld, env.WorldToLocal = G.LocalToWorld, G.WorldToLocal
	env.Lerp, env.LerpVector, env.LerpAngle = G.Lerp, G.LerpVector, G.LerpAngle
	env.isvector, env.isangle, env.ismatrix = G.isvector, G.isangle, G.ismatrix
	env.isnumber = function(x) return type(x) == "number" end
	env.isstring = function(x) return type(x) == "string" end
	env.istable = function(x) return type(x) == "table" and not G.isvector(x) and not G.isangle(x) end
	env.isfunction = function(x) return type(x) == "function" end
	env.isbool = function(x) return type(x) == "boolean" end
	env.isentity = function(x) return D[x] ~= nil end
	env.IsEntity = env.isentity
	env.tobool = function(x) if x == nil or x == false or x == 0 or x == "0" or x == "false" or x == "" then return false end return true end
	env.IsValid = function(x)
		if not x then return false end
		local f = x.IsValid
		if not f then return false end
		return f(x)
	end
	local ColorMeta = {}
	ColorMeta.__index = ColorMeta
	env.Color = function(a, b, c, d) return setmetatable({ r = a, g = b, b = c, a = d or 255 }, ColorMeta) end
	env.IsColor = function(x) return getmetatable(x) == ColorMeta end

	-- entities
	makeMetas(r)
	r.proto = {}
	for k, meta in pairs(r.meta) do
		local p = newproxy(true)
		local mt = getmetatable(p)
		-- userdata metatables cannot be replaced, so copy the metamethods; getmetatable() must
		-- return the registry table, as FindMetaTable does
		mt.__index, mt.__newindex, mt.__tostring, mt.__metatable = meta.__index, meta.__newindex, meta.__tostring, meta
		r.proto[k] = p
	end
	local rawgetmt = getmetatable
	env.getmetatable = rawgetmt
	env.FindMetaTable = function(n)
		return r.meta[n] or ({ Vector = G.VectorMeta, Angle = G.AngleMeta, VMatrix = G.MatrixMeta, PhysObj = PhysMeta, Panel = Panel })[n]
	end
	local null = newproxy(r.proto.Entity)
	D[null] = { ed = { index = 0, class = "NULL" }, realm = r, tab = {}, valid = false }
	env.NULL = null
	r.nullPhys = setmetatable({ ed = {} }, PhysMeta)
	env.Entity = function(i) local e = r.ents[i] return e or null end
	env.Player = function(uid) for _, e in ipairs(env.player.GetAll()) do if D[e].ed.userid == uid then return e end end return null end
	env.SafeRemoveEntity = function(e) if env.IsValid(e) then e:Remove() end end
	local function sortedEnts()
		local ks, q = {}, {}
		for i in pairs(r.ents) do if i ~= 0 then ks[#ks + 1] = i end end
		table.sort(ks)
		for i, k in ipairs(ks) do q[i] = r.ents[k] end
		return q
	end
	env.ents = {
		GetAll = sortedEnts,
		Create = function(c) return r:ent(world:addEdict { class = c, pos = V(), ang = A(), model = "" }) end,
		FindInSphere = function(p, rad)
			local q = {}
			for _, e in ipairs(sortedEnts()) do if D[e].ed.pos:Distance(p) <= rad + 12 then q[#q + 1] = e end end
			return q
		end,
		FindByClass = function(c) local q = {} for _, e in ipairs(sortedEnts()) do if D[e].ed.class == c then q[#q + 1] = e end end return q end,
		GetByIndex = env.Entity,
	}
	env.ents.Iterator = function() return ipairs(sortedEnts()) end
	local C = r.count
	env.player = {
		GetAll = function()
			C.GetAll = C.GetAll + 1
			if not r.playerList then
				r.playerList = {}
				for i = 1, 128 do local e = r.ents[i] if e then r.playerList[#r.playerList + 1] = e end end
			end
			local q = {}
			for i, e in ipairs(r.playerList) do q[i] = e end
			return q
		end,
		-- same algorithm as garrysmod/lua/includes/extensions/player.lua: a linear scan
		GetBySteamID = function(id)
			C.GetBySteamID = C.GetBySteamID + 1
			id = string.upper(id)
			for _, e in ipairs(env.player.GetAll()) do if e:SteamID() == id then return e end end
			return false
		end,
		GetBySteamID64 = function(id)
			C.GetBySteamID64 = C.GetBySteamID64 + 1
			for _, e in ipairs(env.player.GetAll()) do if e:SteamID64() == tostring(id) then return e end end
			return false
		end,
		GetByID = env.Entity,
		GetCount = function() return #env.player.GetAll() end,
		GetHumans = function() local q = {} for _, e in ipairs(env.player.GetAll()) do if not e:IsBot() then q[#q + 1] = e end end return q end,
		GetBots = function() local q = {} for _, e in ipairs(env.player.GetAll()) do if e:IsBot() then q[#q + 1] = e end end return q end,
		Iterator = function() return ipairs(env.player.GetAll()) end,
	}
	env.scripted_ents = { Register = noop, Get = noop, GetStored = noop }
	env.weapons = { Register = noop, Get = noop, GetStored = noop }

	-- hooks. Order is undefined in GMod; here it is by name (or reversed), so runs are repeatable
	local hooks = {}
	local hook = {}
	env.hook = hook
	hook.GetTable = function() return hooks end
	hook.Add = function(ev, id, fn)
		if type(fn) ~= "function" then error("bad argument #3 to 'Add' (function expected, got " .. type(fn) .. ")", 2) end
		if id == nil then error("bad argument #2 to 'Add'", 2) end
		hooks[ev] = hooks[ev] or {}
		hooks[ev][id] = fn
	end
	hook.Remove = function(ev, id) if hooks[ev] then hooks[ev][id] = nil end end
	local reverse = self.opt.reverseHooks
	hook.Call = function(ev, gm, ...)
		local h = hooks[ev]
		if h and next(h) ~= nil then
			local ids, n = {}, 0
			for id in pairs(h) do n = n + 1 ids[n] = id end
			if n > 1 then
				table.sort(ids, function(a, b)
					if reverse then return tostring(a) > tostring(b) end
					return tostring(a) < tostring(b)
				end)
			end
			for i = 1, n do
				local id = ids[i]
				local fn = h[id]
				if fn then
					local a, b, c, d
					if type(id) == "string" then a, b, c, d = fn(...)
					elseif env.IsValid(id) then a, b, c, d = fn(id, ...)
					else h[id] = nil end
					if a ~= nil then return a, b, c, d end
				end
			end
		end
		if gm and gm[ev] then return gm[ev](gm, ...) end
	end
	hook.Run = function(ev, ...) return hook.Call(ev, env.GAMEMODE, ...) end
	env.GAMEMODE = { MouthMoveAnimation = function() end, GetTeamColor = function() return env.Color(255, 255, 255) end }
	env.GAMEMODE.HUDDrawTargetID = function() end
	local baseGamemode = { HUDDrawTargetID = env.GAMEMODE.HUDDrawTargetID }
	env.gamemode = env.gamemode or { Get = function() return baseGamemode end }
	env.GM = env.GAMEMODE
	env.gameevent = { Listen = function(n) r.gameevents = r.gameevents or {} r.gameevents[n] = true end }

	-- time
	env.SysTime = function() return r:systime() end
	env.CurTime = function() return world.time end
	env.RealTime, env.UnPredictedCurTime = env.CurTime, env.CurTime
	env.FrameTime = function() return world.dt or 0.015 end
	env.RealFrameTime = env.FrameTime
	env.FrameNumber = function() return world.frame end
	env.engine = { TickInterval = function() return 0.015 end, TickCount = function() return world.tick end, GetAddons = function() return {} end, ActiveGamemode = function() return "sandbox" end }
	local timers = r.timers
	local seq = 0
	local function newTimer(id, delay, reps, fn)
		if type(delay) ~= "number" or type(fn) ~= "function" then error("bad timer arguments", 3) end
		seq = seq + 1
		timers[id] = { id = id, delay = delay, reps = reps, fn = fn, next = world.time + delay, seq = seq }
	end
	env.timer = {
		Create = function(id, d, n, fn) newTimer(id, d, n, fn) end,
		Simple = function(d, fn) newTimer({}, d, 1, fn) end,
		Remove = function(id) timers[id] = nil end,
		Destroy = function(id) timers[id] = nil end,
		Exists = function(id) return timers[id] ~= nil end,
		RepsLeft = function(id) local x = timers[id] return not x and 0 or x.reps > 0 and x.reps or -1 end, -- the last run counts as 0, like in the game
		Adjust = function(id, d, n, fn) local x = timers[id] if x then x.delay, x.reps, x.fn = d, n or x.reps, fn or x.fn x.next = world.time + d end end,
		Start = noop, Stop = noop,
	}

	-- convars, commands
	local CV = {}
	CV.__index = CV
	function CV:GetString() return self.value end
	function CV:GetInt() return trunc(tonumber(self.value) or 0) end
	function CV:GetFloat() return tonumber(self.value) or 0 end
	function CV:GetBool() return (tonumber(self.value) or 0) ~= 0 end
	function CV:GetDefault() return self.default end
	function CV:GetName() return self.name end
	function CV:SetString(x)
		x = tostring(x)
		local old = self.value
		if old == x then return end
		self.value = x
		for _, cb in pairs(self.callbacks) do world:call(r, "convar " .. self.name, cb, self.name, old, x) end
	end
	function CV:SetInt(x) self:SetString(tostring(trunc(x))) end
	function CV:SetFloat(x) self:SetString(tostring(x)) end
	function CV:SetBool(x) self:SetString(x and "1" or "0") end
	function CV:Revert() self:SetString(self.default) end
	env.CreateConVar = function(n, default)
		if not r.convars[n] then r.convars[n] = setmetatable({ name = n, value = tostring(default), default = tostring(default), callbacks = {} }, CV) end
		return r.convars[n]
	end
	env.CreateClientConVar = env.CreateConVar
	env.GetConVar = function(n) return r.convars[n] end
	env.GetConVarNumber = function(n) return r.convars[n] and r.convars[n]:GetFloat() or 0 end
	env.GetConVarString = function(n) return r.convars[n] and r.convars[n]:GetString() or "" end
	env.ConVarExists = function(n) return r.convars[n] ~= nil end
	for n, v in pairs { gmod_mcore_test = 0, engine_no_focus_sleep = 50, viewmodel_fov = 54, fov_desired = 90, r_flashlightfov = 45, r_flashlightfar = 750, spawnmenu_border = 0 } do env.CreateConVar(n, v) end
	env.cvars = {
		AddChangeCallback = function(n, fn, id) local cv = r.convars[n] if cv then cv.callbacks[id or fn] = fn end end,
		RemoveChangeCallback = function(n, id) local cv = r.convars[n] if cv then cv.callbacks[id] = nil end end,
		Bool = function(n) return r.convars[n] and r.convars[n]:GetBool() end, Number = env.GetConVarNumber, String = env.GetConVarString,
	}
	env.concommand = { Add = function(n, fn) r.concommands[n] = fn end, Remove = function(n) r.concommands[n] = nil end }
	env.RunConsoleCommand = function(n, ...)
		if r.convars[n] then r.convars[n]:SetString(...) return end
		if r.concommands[n] then r.concommands[n](r.server and null or env.LocalPlayer(), n, { ... }) end
	end
	for i, n in ipairs { "FCVAR_ARCHIVE", "FCVAR_REPLICATED", "FCVAR_NOTIFY", "FCVAR_USERINFO", "FCVAR_CHEAT" } do env[n] = 2 ^ (6 + i) end

	-- files: LUA is what this realm may see (clients only what the server sent)
	local function luaFiles()
		if r.server then return world.tree.files end
		local q = {}
		for _, f in ipairs(world.tree.files) do if world.csLua[f] or f:find("^autorun/client/") or f:find("^autorun/[^/]*$") or f:find("^weapons/") then q[#q + 1] = f end end
		return q
	end
	local function visible(f) for _, x in ipairs(luaFiles()) do if x == f then return true end end return false end
	env.file = {
		Find = function(pat, where)
			local files, dirs, seen = {}, {}, {}
			local list = {}
			if where == "LUA" or where == "lsv" or where == "lcl" then list = luaFiles()
			elseif where == "GAME" then for f in pairs(world.tree.all) do list[#list + 1] = f end
			else for f in pairs(r.files) do list[#list + 1] = f end end
			local base = pat:match("^(.*/)") or ""
			local mask = "^" .. pat:sub(#base + 1):gsub("[%.%-%+%[%]%(%)%$%^%%%?]", "%%%0"):gsub("%*", ".*") .. "$"
			for _, f in ipairs(list) do
				if f:sub(1, #base) == base then
					local rest = f:sub(#base + 1)
					local dir = rest:match("^([^/]+)/")
					if dir then if not seen[dir] and dir:find(mask) then seen[dir] = true dirs[#dirs + 1] = dir end
					elseif rest:find(mask) then files[#files + 1] = rest end
				end
			end
			table.sort(files) table.sort(dirs)
			return files, dirs
		end,
		Exists = function(p, where)
			if p:find("gmcl_vrmod", 1, true) then return not world.opt.noModule end
			if where == "LUA" then return visible(p) end
			if where == "GAME" then return world.tree.all[p] == true end
			return r.files[p] ~= nil or p == "vrmod"
		end,
		Read = function(p) return r.files[p] end,
		Write = function(p, x) r.files[p] = x end,
		Append = function(p, x) r.files[p] = (r.files[p] or "") .. x end,
		CreateDir = noop, Delete = function(p) r.files[p] = nil end, IsDir = function() return true end, Time = function() return 0 end, Size = function() return 0 end,
	}
	env.AddCSLuaFile = function(f)
		if r.server then world.csLua = world.csLua or {} world.csLua[f and r:resolve(f) or r.current] = true end
	end
	env.include = function(f) return r:include(f) end
	env.require = function(n)
		if n == "vrmod" and not r.server and not world.opt.noModule then r:installModule() return end
		error("Module not found: " .. n, 2)
	end
	env.CompileString = function(src, n) local f = assert(loadstring(translate(src), n)) return setfenv(f, env) end
	env.RunString = function(src, n) return env.CompileString(src, n)() end

	-- misc
	env.util = setmetatable({
		AddNetworkString = function(n) world.netStrings = world.netStrings or {} world.netStrings[n] = true return 1 end,
		NetworkStringToID = function(n) return world.netStrings and world.netStrings[n] and 1 or 0 end,
		IsInWorld = function(p) return world.opt.inWorld == nil or world.opt.inWorld(p) end,
		TraceLine = function(q)
			local hit = q.endpos.z < 0 and q.start.z >= 0
			local fr = hit and q.start.z / (q.start.z - q.endpos.z) or 1
			return { Hit = hit, Fraction = fr, HitPos = q.start + (q.endpos - q.start) * fr, HitNormal = V(0, 0, 1), Entity = null }
		end,
		JSONToTable = function() return {} end, TableToJSON = function() return "[]" end, CRC = function() return "0" end,
	}, { __index = function(_, k) r.unknown["util." .. tostring(k)] = true end })
	env.game = { SinglePlayer = function() return world.opt.singleplayer == true end, GetMap = function() return "gm_flatgrass" end, GetIPAddress = function() return "loopback" end, MaxPlayers = function() return 128 end, IsDedicated = function() return r.server end, GetWorld = function() return env.Entity(0) end }
	env.system = { IsLinux = function() return true end, IsWindows = function() return false end, IsOSX = function() return false end, HasFocus = function() return not r.noFocus end }
	env.GetHostName = function() return "mock" end
	env.ProjectedTexture = function() return newPanel("ProjectedTexture") end
	env.HTTP, env.http = noop, { Fetch = noop, Post = noop }
	env.halo = { Add = noop, Render = noop }
	env.permissions = stubTable(r, "permissions")
	env.team = { GetColor = function() return env.Color(255, 255, 100) end }
	env.notification = { AddLegacy = noop, AddProgress = noop, Kill = noop }
	env.killicon = { GetSize = function() return 32, 32 end, Render = noop }
	env.list = { Get = function() return {} end, GetForEdit = function() return {} end }
	env.language = { Add = noop, GetPhrase = function(x) return x end }

	local consts = { "ACT_HL2MP_IDLE", "ACT_HL2MP_JUMP_PASSIVE", "ACT_HL2MP_RUN", "ACT_HL2MP_WALK", "ACT_INVALID", "PLAYERANIMEVENT_JUMP", "PLAYERANIMEVENT_ATTACK_PRIMARY",
		"COLLISION_GROUP_PASSABLE_DOOR", "FVPHYSICS_MULTIOBJECT_ENTITY", "EF_NODRAW", "RENDERMODE_TRANSCOLOR", "TEXT_ALIGN_LEFT", "TEXT_ALIGN_CENTER", "TEXT_ALIGN_BOTTOM", "TEXT_ALIGN_RIGHT", "TEXT_ALIGN_TOP",
		"MOUSE_LEFT", "MOUSE_RIGHT", "SOLID_VPHYSICS", "TOP", "BOTTOM", "FILL", "LEFT", "RIGHT", "NODOCK", "IN_RELOAD" }
	for i, n in ipairs(consts) do env[n] = 1000 + i end
	for i, n in ipairs { "IN_ATTACK", "IN_JUMP", "IN_DUCK", "IN_FORWARD", "IN_BACK", "IN_USE", "IN_SPEED", "IN_WALK", "IN_ATTACK2" } do env[n] = 2 ^ i end
	env.MOVETYPE_WALK, env.MOVETYPE_NOCLIP, env.MOVETYPE_LADDER = 2, 8, 9
	env.COLLISION_GROUP_NONE = 0
	for i, n in ipairs { "0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "DIVIDE", "MULTIPLY", "MINUS", "PLUS", "ENTER", "DECIMAL" } do env["KEY_PAD_" .. n] = 36 + i end

	if not r.server then self:clientLibs(r) end
	self:netLib(r)
	setmetatable(env, { __index = function(_, k) if type(k) == "string" then r.unknown[k] = true end end })
	for k, v in pairs(self.opt.globals or {}) do env[k] = v end
	r:create(self.edicts[0])
	return r
end

function R:resolve(f)
	local dir = (self.current or ""):match("^(.*/)") or ""
	for _, x in ipairs(self.world.tree.files) do if x == dir .. f then return dir .. f end end
	return f
end
function R:include(f)
	f = self:resolve(f)
	if not self.server and not self.env.file.Exists(f, "LUA") then
		self.world:fail(self, "include", "Couldn't include file '" .. f .. "' (not sent with AddCSLuaFile)") return
	end
	local fn, err = compile(self.world.tree, f, self.world.opt.patches)
	if not fn then self.world:fail(self, "include", err) return end
	setfenv(fn, self.env)
	local prev = self.current
	self.current = f
	-- an error in an included file does not stop the including file
	local res = { self.world:call(self, "include " .. f, fn) }
	self.current = prev
	return unpack(res)
end

function W:loadAddon(r)
	local list = {}
	for _, f in ipairs(self.tree.files) do
		if f:find("^autorun/[^/]+$") or f:find(r.server and "^autorun/server/[^/]+$" or "^autorun/client/[^/]+$") then list[#list + 1] = f end
	end
	for _, f in ipairs(list) do if r.server then self.csLua = self.csLua or {} end r:include(f) end
	r.env.SWEP = { Primary = {}, Secondary = {} }
	for _, f in ipairs(self.tree.files) do if f:find("^weapons/[^/]+%.lua$") then r:include(f) end end
	r.env.SWEP = nil
	r.loaded = true
	r:run("Initialize")
	r:run("InitPostEntity")
end

---------------------------------------------------------------- client-only libraries
function W:clientLibs(r)
	local env, world = r.env, self
	env.LocalPlayer = function() return r:ent(r.ed) end
	env.ScrW, env.ScrH = function() return 1920 end, function() return 1080 end
	env.EyePos = function() return V(r.eyePos or V()) end
	env.EyeAngles = function() return A(r.eyeAng or A()) end
	env.ispanel = function(p) return type(p) == "table" and getmetatable(p) == Panel end
	env.ProtectedCall = function(f, ...) f(...) return true end
	env.ClientsideModel = function(m) return r:clientside(m) end
	env.ents.CreateClientProp = function(m) return r:clientside(m) end
	local function material(n) return newPanel("Material:" .. tostring(n)) end
	local mat = { IsError = function() return false end }
	env.Material = function(n) local x = material(n) rawset(x, "IsError", mat.IsError) return x end
	env.CreateMaterial = env.Material
	env.GetRenderTarget = env.Material
	env.Mesh = function() return newPanel("Mesh") end
	env.render = stubTable(r, "render", {
		GetBlend = function() return 1 end, GetToneMappingScaleLinear = function() return V(1, 1, 1) end,
		RenderView = function(view) world:renderView(r, view.origin, view.angles) end,
	})
	env.surface = stubTable(r, "surface", { GetTextSize = function(x) return #tostring(x) * 8, 16 end })
	env.cam, env.mesh = stubTable(r, "cam"), stubTable(r, "mesh")
	env.GMOD_CHANNEL_STOPPED, env.GMOD_CHANNEL_PLAYING, env.GMOD_CHANNEL_PAUSED = 0, 1, 2
	-- a sound channel that only remembers its state; the callback comes in the same call
	local function play(source, _, callback)
		local c = { source = source, state = 0 }
		function c:IsValid() return true end
		function c:Play() self.state = 1 end
		function c:Pause() self.state = 2 end
		function c:Stop() self.state = 0 self.stopped = true end
		function c:GetState() return self.state end
		function c:GetLevel() return 0.2, 0.3 end
		r.lastChannel = c
		callback(c)
	end
	env.sound = { PlayFile = play, PlayURL = play }
	env.draw = stubTable(r, "draw")
	env.gui = stubTable(r, "gui")
	env.input = stubTable(r, "input", { IsKeyDown = function() return false end })
	env.chat = stubTable(r, "chat")
	env.vgui = { Create = function(c) return newPanel(c) end, GetWorldPanel = (function() local p = newPanel("WorldPanel") return function() return p end end)(), CursorVisible = function() return r.cursor == true end, Register = noop, RegisterTable = noop, GetKeyboardFocus = noop, GetHoveredPanel = noop }
	env.AddWorldTip = noop
	env.g_SpawnMenu, env.g_ContextMenu = newPanel("SpawnMenu"), newPanel("ContextMenu")
	rawset(env.g_SpawnMenu, "HorizontalDivider", newPanel("DHorizontalDivider"))
end

function R:installModule()
	local r, v = self, self.env.vrmod
	local vr = { poses = {}, input = {}, changed = {}, calls = {} }
	self.vr = vr
	local function matrix() return { { 1, 0, 0, 0.032 }, { 0, 1, 0, 0 }, { 0, 0, 1, 0.01 }, { 0, 0, 0, 1 } } end
	function v.GetVersion() return 21 end
	function v.IsHMDPresent() return true end
	function v.Init() vr.running = true vr.inits = (vr.inits or 0) + 1 return true end
	function v.Shutdown() vr.running = false end
	function v.GetDisplayInfo() return { RecommendedWidth = 1024, RecommendedHeight = 1024, ProjectionLeft = matrix(), ProjectionRight = matrix(), TransformRight = matrix() } end
	function v.GetPoses()
		local out = {}
		for k, p in pairs(vr.poses) do out[k] = { pos = V(p.pos), ang = A(p.ang), vel = V(p.vel or V()), angvel = A(p.angvel or A()) } end
		return out
	end
	function v.GetActions() return vr.input, vr.changed end
	function v.UpdatePosesAndActions() end
	function v.GetTrackedDeviceNames() return { "mock" } end
	for _, n in ipairs { "SetActionManifest", "SetActiveActionSets", "ShareTextureBegin", "ShareTextureFinish", "SubmitSharedTexture", "SetSubmitTextureBounds", "TriggerHaptic" } do v[n] = noop end
	vr.input = {
		skeleton_lefthand = { fingerCurls = { 0.1, 0.2, 0.3, 0.4, 0.5 } }, skeleton_righthand = { fingerCurls = { 0.6, 0.7, 0.8, 0.9, 0.25 } },
		vector2_walkdirection = { x = 0, y = 0 }, vector2_smoothturn = { x = 0, y = 0 }, vector2_steer = { x = 0, y = 0 }, vector1_forward = 0, vector1_reverse = 0,
	}
end

---------------------------------------------------------------- net
-- Messages are recorded as typed items; values lose precision as on the real wire.
local function coord(x)
	local a = math.abs(x)
	local i, f = math.floor(a), math.floor(a * 32) % 32
	-- WriteBitVec3Coord: one "present" flag per component, then WriteBitCoord if it is not zero
	if i == 0 and f == 0 then return 0, 1 end
	local bits = 1 + 2 + 1 + (i > 0 and 14 or 0) + (f > 0 and 5 or 0)
	return (x < 0 and -1 or 1) * ((i > 0 and (i - 1) % 16384 + 1 or 0) + f / 32), bits
end
function W:netLib(r)
	local world, net = self, {}
	r.env.net = net
	local out, inc
	local function put(kind, v, bits)
		if not out then error("net.Write" .. kind .. " outside of a message", 3) end
		out.items[#out.items + 1] = { kind, v } out.bits = out.bits + bits
	end
	local function need(v, ok, kind) if not ok then error("bad argument #1 to 'Write" .. kind .. "' (got " .. type(v) .. ")", 3) end end
	function net.Start(name, unreliable)
		if not (world.netStrings and world.netStrings[name]) then error("Calling net.Start with unpooled message name! [" .. tostring(name) .. "]", 2) end
		out = { name = name, items = {}, bits = 0, unreliable = unreliable or false, from = r }
	end
	function net.WriteBit(b) put("Bool", b and b ~= 0 and true or false, 1) end
	net.WriteBool = net.WriteBit
	function net.WriteUInt(v, n) need(v, type(v) == "number", "UInt") put("UInt" .. n, v == v and trunc(v) % 2 ^ n or 0, n) end
	function net.WriteInt(v, n) need(v, type(v) == "number", "Int") local m = 2 ^ n v = trunc(v) % m put("Int" .. n, v >= m / 2 and v - m or v, n) end
	function net.WriteFloat(v) need(v, type(v) == "number", "Float") put("Float", tofloat(v), 32) end
	function net.WriteDouble(v) need(v, type(v) == "number", "Double") put("Double", v, 64) end
	function net.WriteString(v) need(v, type(v) == "string", "String") put("String", v, 8 * (#v + 1)) end
	function net.WriteVector(v)
		need(v, G.isvector(v), "Vector")
		local x, a = coord(v.x) local y, b = coord(v.y) local z, c = coord(v.z)
		put("Vector", V(x, y, z), a + b + c)
	end
	function net.WriteAngle(v)
		need(v, G.isangle(v), "Angle")
		local x, a = coord(v.pitch) local y, b = coord(v.yaw) local z, c = coord(v.roll)
		put("Angle", A(x, y, z), a + b + c)
	end
	function net.WriteNormal(v) put("Normal", V(v), 24) end
	function net.WriteEntity(e) need(e, e == nil or D[e] ~= nil, "Entity") put("Entity", (e and D[e].valid and D[e].ed.index > 0) and D[e].ed.index or 0, 13) end
	function net.WritePlayer(e) put("Player", (D[e] and D[e].valid) and D[e].ed.index or 0, 8) end
	function net.WriteTable(t) put("Table", r.env.table.Copy(t), 64) end
	function net.WriteData(s, n) put("Data", s:sub(1, n), 8 * (n or #s)) end
	function net.BytesWritten() return out and math.ceil(out.bits / 8) or 0 end

	local function read(kind, default)
		if not inc then error("net.Read" .. kind .. " outside of a receiver", 3) end
		inc.pos = inc.pos + 1
		local it = inc.msg.items[inc.pos]
		if not it then world.netWarnings[#world.netWarnings + 1] = inc.msg.name .. ": read past end (" .. kind .. ")" return default end
		if it[1] ~= kind then error("net type mismatch in " .. inc.msg.name .. ": wrote " .. it[1] .. ", read " .. kind, 3) end
		return it[2]
	end
	function net.ReadBool() return read("Bool", false) end
	function net.ReadBit() return read("Bool", false) and 1 or 0 end
	function net.ReadUInt(n) return read("UInt" .. n, 0) end
	function net.ReadInt(n) return read("Int" .. n, 0) end
	function net.ReadFloat() return read("Float", 0) end
	function net.ReadDouble() return read("Double", 0) end
	function net.ReadString() return read("String", "") end
	function net.ReadVector() return V(read("Vector", V())) end
	function net.ReadAngle() return A(read("Angle", A())) end
	function net.ReadNormal() return V(read("Normal", V())) end
	function net.ReadEntity() return r.env.Entity(read("Entity", 0)) end
	function net.ReadPlayer() return r.env.Entity(read("Player", 0)) end
	function net.ReadTable() return read("Table", {}) end
	function net.ReadData() return read("Data", "") end
	function net.Receive(name, fn) r.receivers[name:lower()] = fn end
	net.Receivers = r.receivers

	local function flush(targets)
		local msg = out
		if not msg then error("net.Send without net.Start", 3) end
		out = nil
		local sig = {}
		for i, it in ipairs(msg.items) do sig[i] = it[1] end
		world.wire[(r.server and "sv->cl " or "cl->sv ") .. msg.name .. "(" .. table.concat(sig, ",") .. ")"] = true
		world.sent[msg.name] = (world.sent[msg.name] or 0) + 1
		for _, t in ipairs(targets) do world.queue[#world.queue + 1] = { msg = msg, to = t } end
		if world.onMessage then world.onMessage(msg, r) end
	end
	local function clientsOf(list)
		local q, set = {}, {}
		if D[list] then set[D[list].ed] = true else for _, p in pairs(list or {}) do if D[p] and D[p].valid then set[D[p].ed] = true end end end
		for _, c in ipairs(world.clients) do if set[c.ed] then q[#q + 1] = c end end
		return q, set
	end
	if r.server then
		function net.Send(who) flush((clientsOf(who))) end
		function net.Broadcast() local q = {} for i, c in ipairs(world.clients) do q[i] = c end flush(q) end
		function net.SendOmit(who)
			local _, set = clientsOf(who)
			local q = {}
			for _, c in ipairs(world.clients) do if not set[c.ed] then q[#q + 1] = c end end
			flush(q)
		end
		function net.SendPVS() net.Broadcast() end
		net.SendPAS = net.SendPVS
	else
		function net.SendToServer() flush { world.sv } end
	end
	r.deliver = function(msg, ply)
		local fn = r.receivers[msg.name:lower()]
		if not fn then return end
		local prev = inc
		inc = { msg = msg, pos = 0 }
		world:call(r, "net " .. msg.name, fn, msg.bits, ply)
		inc = prev
		if out then world:fail(r, "net " .. msg.name, "message " .. out.name .. " started but never sent") out = nil end
	end
end

function W:pump()
	local n = 0
	while self.queue[1] do
		local q = self.queue
		self.queue = {}
		for _, m in ipairs(q) do
			local from = m.msg.sender or m.msg.from.ed
			if m.to.server then
				if not from.removed then m.to.deliver(m.msg, m.to:ent(from)) end
			elseif not m.to.closed then m.to.deliver(m.msg) end
		end
		n = n + 1
		if n > 50 then error("network message loop") end
	end
end
-- deliver a captured client message as if another player had sent it
function W:replay(msg, ed)
	self.sv.deliver({ name = msg.name, items = msg.items, bits = msg.bits, from = msg.from }, self.sv:ent(ed))
end

---------------------------------------------------------------- edicts
function W:addEdict(ed)
	if not ed.index then
		if ed.player then
			for i = 1, 128 do if not self.edicts[i] then ed.index = i break end end
		else ed.index = self.nextIndex self.nextIndex = self.nextIndex + 1 end
	end
	self.edicts[ed.index] = ed
	for _, r in ipairs(self.realms) do
		if not r.closed and (r.server or not (ed.hiddenFrom and ed.hiddenFrom[r])) then
			local e = r:create(ed)
			if r.loaded then r:run("OnEntityCreated", e) if not r.server then r:run("NetworkEntityCreated", e) end end
		end
	end
	return ed
end
function W:removeEdict(ed)
	if ed.removed then return end
	for _, r in ipairs(self.realms) do self:removeFrom(r, ed) end
	ed.removed = true
	self.edicts[ed.index] = nil
end
function W:removeFrom(r, ed, fullUpdate)
	local e = r.ents[ed.index]
	if r.closed or not e or D[e].ed ~= ed then return end
	r:run("EntityRemoved", e, fullUpdate or false)
	r:invalidate(e, fullUpdate)
end
function W:prop(pos, opt)
	local ed = { class = "prop_physics", model = "models/props_junk/watermelon01.mdl", pos = V(pos), ang = A(), phys = { mass = 10, moveable = true } }
	for k, v in pairs(opt or {}) do ed[k] = v end
	return self:addEdict(ed)
end

-- adds a player and its client realm; opt.bot and opt.headless players have no realm
function W:connect(name, opt)
	opt = opt or {}
	local ed = { player = true, class = "player", name = name, pos = opt.pos or V(), ang = A(), eyeAng = A(), model = opt.model or "models/player/group01/male_01.mdl", alive = true, bot = opt.bot, weapons = {} }
	ed.userid = self.nextUser self.nextUser = self.nextUser + 1
	ed.steamid = opt.steamid or ("STEAM_0:1:" .. (1000 + ed.userid))
	self:addEdict(ed)
	local ply = self.sv:ent(ed)
	local r
	if not (opt.bot or opt.headless) then
		r = self:newRealm(name, ed)
		local list = {}
		for i, e in pairs(self.edicts) do if i ~= 0 then list[#list + 1] = e end end
		table.sort(list, function(a, b) return a.index < b.index end)
		for _, e in ipairs(list) do r:create(e) end
		self:loadAddon(r)
		self.clients[#self.clients + 1] = r
	end
	self.sv:run("PlayerInitialSpawn", ply)
	self.sv:run("PlayerSpawn", ply)
	return r or ed, ed
end
-- entityFirst: clients lose the entity before the server's messages arrive
function W:disconnect(ed, entityFirst)
	for i, c in ipairs(self.clients) do if c.ed == ed then c.closed = true table.remove(self.clients, i) break end end
	self:event("player_disconnect", { networkid = ed.bot and "BOT" or ed.steamid, userid = ed.userid, name = ed.name, reason = "Disconnect", bot = ed.bot and 1 or 0, index = ed.index - 1 })
	self.sv:run("PlayerDisconnected", self.sv:ent(ed))
	if not entityFirst then self:pump() end
	self:removeEdict(ed)
	self:pump()
end
function W:event(name, data)
	for _, r in ipairs(self.realms) do if not r.closed and r.gameevents and r.gameevents[name] then r:run(name, data) end end
end
function W:kill(ed)
	local ply = self.sv:ent(ed)
	ed.alive = false
	self.sv:run("PlayerDeath", ply, ply, ply)
	for i = #ed.weapons, 1, -1 do self:removeEdict(ed.weapons[i]) end
	ed.weapons, ed.active = {}, nil
	self:pump()
end
function W:spawn(ed)
	ed.alive = true
	self.sv:run("PlayerSpawn", self.sv:ent(ed))
	self:pump()
end
-- the client's object for this entity is destroyed and a new one made (cl_fullupdate)
function W:fullUpdate(r, ed)
	self:removeFrom(r, ed, true)
	local e = r:create(ed)
	r:run("OnEntityCreated", e)
	r:run("NetworkEntityCreated", e)
	return e
end
function W:enterVehicle(ed, veh)
	ed.inVehicle = veh
	self.sv:run("PlayerEnteredVehicle", self.sv:ent(ed), self.sv:ent(veh), 0)
	self:pump()
end
function W:leaveVehicle(ed)
	local veh = ed.inVehicle
	ed.inVehicle = nil
	self.sv:run("PlayerLeaveVehicle", self.sv:ent(ed), self.sv:ent(veh))
	self:pump()
end

---------------------------------------------------------------- running
function W:runTimers(r)
	local due = {}
	for _, t in pairs(r.timers) do if self.time >= t.next - 1e-9 then due[#due + 1] = t end end
	table.sort(due, function(a, b) if a.next ~= b.next then return a.next < b.next end return a.seq < b.seq end)
	for _, t in ipairs(due) do
		if r.timers[t.id] == t then
			if t.reps == 1 then r.timers[t.id] = nil
			else if t.reps > 1 then t.reps = t.reps - 1 end t.next = math.max(t.next + t.delay, self.time) end
			self:call(r, "timer " .. tostring(type(t.id) == "string" and t.id or "simple"), t.fn)
		end
	end
end

local cmdMeta = { CommandNumber = function() return 1 end }
cmdMeta.__index = function(t, k)
	if cmdMeta[k] then return cmdMeta[k] end
	local g = k:match("^Get(.*)") if g then return function(s) return rawget(s, "_" .. g) or 0 end end
	local st = k:match("^Set(.*)") if st then return function(s, v) rawset(s, "_" .. st, v) end end
end

function W:serverTick()
	local sv = self.sv
	self.tick = self.tick + 1
	self:runTimers(sv)
	sv:run("Think")
	sv:run("Tick")
	for _, ed in pairs(self.edicts) do
		if ed.motion then
			local e = sv:ent(ed)
			local list = {}
			for p in pairs(ed.motion) do list[#list + 1] = p end
			table.sort(list, function(a, b) return a.index < b.index end)
			for _, p in ipairs(list) do if not p.removed and e.PhysicsSimulate then self:call(sv, "PhysicsSimulate", e.PhysicsSimulate, e, sv:phys(p), 0.015) end end
		end
	end
end

function W:renderView(r, origin, angles)
	local pe, pa = r.eyePos, r.eyeAng
	r.eyePos, r.eyeAng = V(origin), A(angles)
	local lp = r:ent(r.ed)
	r:run("PreDrawOpaqueRenderables", false, false)
	for i = 1, 128 do
		local e = r.ents[i]
		if e and D[e].ed.alive and not D[e].ed.dormant then
			if e ~= lp or r.env.hook.Run("ShouldDrawLocalPlayer", e) == true then self:call(r, "draw player", drawModel, e) end
		end
	end
	for _, e in ipairs(r.env.ents.GetAll()) do
		if D[e].ed.phys then self:call(r, "draw entity", drawModel, e) end
	end
	r:run("PreDrawTranslucentRenderables", false, false, false)
	r:run("PostDrawTranslucentRenderables", false, false, false)
	r.eyePos, r.eyeAng = pe, pa
end

function W:clientFrame(r)
	if r.onFrame then r.onFrame(r) end
	self:runTimers(r)
	for _, e in pairs(r.ents) do local d = D[e] d.pos, d.ang, d.renderAng = nil, nil, nil end -- interpolation and the player anim state reset these
	r:run("Think")
	r:run("Tick")
	r:run("CreateMove", setmetatable({}, cmdMeta))
	for i = 1, 128 do
		local e = r.ents[i]
		if e then
			r:run("CalcMainActivity", e, V(D[e].ed.vel or V()))
			r:run("UpdateAnimation", e, V(D[e].ed.vel or V()), 200)
		end
	end
	local lp = r:ent(r.ed)
	r.eyePos, r.eyeAng = lp:EyePos(), lp:EyeAngles()
	r:run("PreRender")
	if r:run("RenderScene", r.eyePos, r.eyeAng, 90) ~= true then
		self:renderView(r, r.eyePos, r.eyeAng)
	end
	r:run("PostRender")
end

function W:step(n, dt)
	for _ = 1, n or 1 do
		self.dt = dt or 0.015
		self.time = self.time + self.dt
		self.frame = self.frame + 1
		self:serverTick()
		self:pump()
		for _, c in ipairs(self.clients) do self:clientFrame(c) end
		self:pump()
	end
end

return W
