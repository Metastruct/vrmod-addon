local session, players = vrmod.state.session, vrmod.state.players

local convars = vrmod.GetConvars()

vrmod.AddCallbackedConvar("vrmod_configversion", nil, "5")

if convars.vrmod_configversion:GetString() ~= convars.vrmod_configversion:GetDefault() then
	timer.Simple(1,function()
		for k,v in pairs(convars) do
			pcall(function() v:Revert() end) --reverting certain convars makes error
		end
	end)
end



if CLIENT then

	session.scale = 0
	session.origin = Vector(0,0,0)
	session.originAngle = Angle(0,0,0)
	session.viewModel = nil --this will point to either the viewmodel, worldmodel or nil
	session.viewModelMuzzle = nil
	session.viewModelPos = Vector(0,0,0)
	session.viewModelAng = Angle(0,0,0)
	session.usingWorldModels = false
	session.active = false
	session.threePoints = false --hmd + 2 controllers
	session.sixPoints = false --hmd + 2 controllers + 3 trackers
	session.tracking = {}
	session.input = {}
	session.changedInputs = {}
	session.errorText = ""
	
	--todo move some of these to the files where they belong
	vrmod.AddCallbackedConvar("vrmod_althead", nil, "0")
	vrmod.AddCallbackedConvar("vrmod_autostart", nil, "0")
	vrmod.AddCallbackedConvar("vrmod_scale", nil, "38.7")
	vrmod.AddCallbackedConvar("vrmod_heightmenu", nil, "1")
	vrmod.AddCallbackedConvar("vrmod_floatinghands", nil, "0")
	vrmod.AddCallbackedConvar("vrmod_desktopview", nil, "3")
	vrmod.AddCallbackedConvar("vrmod_useworldmodels", nil, "0")
	vrmod.AddCallbackedConvar("vrmod_laserpointer", nil, "0")
	vrmod.AddCallbackedConvar("vrmod_znear", nil, "1")
	vrmod.AddCallbackedConvar("vrmod_oldcharacteryaw", nil, "0")
	vrmod.AddCallbackedConvar("vrmod_controlleroffset_x", nil, "-15")
	vrmod.AddCallbackedConvar("vrmod_controlleroffset_y", nil, "-1")
	vrmod.AddCallbackedConvar("vrmod_controlleroffset_z", nil, "5")
	vrmod.AddCallbackedConvar("vrmod_controlleroffset_pitch", nil, "50")
	vrmod.AddCallbackedConvar("vrmod_controlleroffset_yaw", nil, "0")
	vrmod.AddCallbackedConvar("vrmod_controlleroffset_roll", nil, "0")
	vrmod.AddCallbackedConvar("vrmod_multicore", nil, "1")
	vrmod.AddCallbackedConvar("vrmod_postprocess", nil, "0", nil, nil, nil, nil, tobool, function(val)
		if session.view then
			session.view.dopostprocess = val
		end
	end)
	
	function session.ApplyControllerOffsets()
		session.rightControllerOffsetPos  = Vector(convars.vrmod_controlleroffset_x:GetFloat(), convars.vrmod_controlleroffset_y:GetFloat(), convars.vrmod_controlleroffset_z:GetFloat())
		session.leftControllerOffsetPos  = session.rightControllerOffsetPos * Vector(1,-1,1)
		session.rightControllerOffsetAng = Angle(convars.vrmod_controlleroffset_pitch:GetFloat(), convars.vrmod_controlleroffset_yaw:GetFloat(), convars.vrmod_controlleroffset_roll:GetFloat())
		session.leftControllerOffsetAng = session.rightControllerOffsetAng
	end
	
	hook.Add("VRMod_Menu","vrmod_options",function(frame)
		local form = frame.SettingsForm
		form:CheckBox("Use floating hands", "vrmod_floatinghands")
		form:CheckBox("Use weapon world models", "vrmod_useworldmodels")
		form:CheckBox("Add laser pointer to tools/weapons", "vrmod_laserpointer")
		--
		local tmp = form:CheckBox("Show height adjustment menu", "vrmod_heightmenu")
		local checkTime = 0
		function tmp:OnChange(checked)
			if checked and SysTime()-checkTime < 0.1 then --only triggers when checked manually (not when using reset button)
				VRUtilOpenHeightMenu()
			end
			checkTime = SysTime()
		end
		--
		form:CheckBox("Alternative head angle manipulation method", "vrmod_althead")
		form:ControlHelp("Less precise, compatibility for jigglebones")
		form:CheckBox("Automatically start VR after map loads", "vrmod_autostart")
		form:CheckBox("Replace climbing mechanics (when available)", "vrmod_climbing")
		form:CheckBox("Replace door use mechanics (when available)", "vrmod_doors")
		form:CheckBox("Enable engine postprocessing", "vrmod_postprocess")
		if VRMOD_SetThreadedFrames then
			form:CheckBox("Multicore rendering (restart VR to apply)", "vrmod_multicore")
		end
		--
		local panel = vgui.Create( "DPanel" )
		panel:SetSize( 300, 30 )
		panel.Paint = function() end			
		local dlabel = vgui.Create( "DLabel", panel )
		dlabel:SetSize(100,30)
		dlabel:SetPos(0,-3)
		dlabel:SetText( "Desktop view:" )
		dlabel:SetColor(Color(0,0,0))
		local DComboBox = vgui.Create( "DComboBox",panel )
		DComboBox:Dock( TOP )
		DComboBox:DockMargin( 70, 0, 0, 5 )
		DComboBox:AddChoice( "none" )
		DComboBox:AddChoice( "left eye" )
		DComboBox:AddChoice( "right eye" )
		DComboBox.OnSelect = function( self, index, value )
			convars.vrmod_desktopview:SetInt(index)
		end
		DComboBox.Think = function(self)
			local v = convars.vrmod_desktopview:GetInt()
			if self.ConvarVal ~= v then
				self.ConvarVal = v
				self:ChooseOptionID(v)
			end
		end
		form:AddItem(panel)
		--
		form:Button("Edit custom controller input actions","vrmod_actioneditor")
		form:Button("Reset settings to default","vrmod_reset")
		--
		local offsetForm = vgui.Create("DForm",form)
		offsetForm:SetName("Controller offsets")
		offsetForm:Dock(TOP)
		offsetForm:DockMargin(10,10,10,0)
		offsetForm:DockPadding(0,0,0,0)
		offsetForm:SetExpanded(false)
		local tmp = offsetForm:NumSlider("X","vrmod_controlleroffset_x",-30,30,0)
		tmp.PerformLayout = function(self) self.TextArea:SetWide(30) self.Label:SetWide(30) end
		tmp = offsetForm:NumSlider("Y","vrmod_controlleroffset_y",-30,30,0)
		tmp.PerformLayout = function(self) self.TextArea:SetWide(30) self.Label:SetWide(30) end
		tmp = offsetForm:NumSlider("Z","vrmod_controlleroffset_z",-30,30,0)
		tmp.PerformLayout = function(self) self.TextArea:SetWide(30) self.Label:SetWide(30) end
		tmp = offsetForm:NumSlider("Pitch","vrmod_controlleroffset_pitch",-180,180,0)
		tmp.PerformLayout = function(self) self.TextArea:SetWide(30) self.Label:SetWide(30) end
		tmp = offsetForm:NumSlider("Yaw","vrmod_controlleroffset_yaw",-180,180,0)
		tmp.PerformLayout = function(self) self.TextArea:SetWide(30) self.Label:SetWide(30) end
		tmp = offsetForm:NumSlider("Roll","vrmod_controlleroffset_roll",-180,180,0)
		tmp.PerformLayout = function(self) self.TextArea:SetWide(30) self.Label:SetWide(30) end
		local tmp = offsetForm:Button("Apply offsets","")
		function tmp:OnReleased()
			session.ApplyControllerOffsets()
		end
		--
	end)
		
	concommand.Add( "vrmod_start", function( ply, cmd, args )
		if vgui.CursorVisible() then
			print("vrmod: attempting startup when game is unpaused")
		end
		timer.Create("vrmod_start",0.1,0,function()
			if not vgui.CursorVisible() then
				timer.Remove("vrmod_start")
				VRUtilClientStart()
			end
		end)
	end )
	
	local function stopCommand()
		timer.Remove("vrmod_start")
		VRUtilClientExit()
	end
	concommand.Add( "vrmod_exit", stopCommand )
	concommand.Add( "vrmod_stop", stopCommand )
	
	concommand.Add( "vrmod_reset", function( ply, cmd, args )
		for k,v in pairs(vrmod.GetConvars()) do
			pcall(function() v:Revert() end)
		end
		hook.Call("VRMod_Reset")
	end )
	
	concommand.Add( "vrmod_info", function( ply, cmd, args )
		print("========================================================================")
		print(string.format("| %-30s %s", "Addon Version:",vrmod.GetVersion()))
		print(string.format("| %-30s %s", "Module Version:",vrmod.GetModuleVersion()))
		print(string.format("| %-30s %s", "GMod Version:",VERSION..", Branch: "..BRANCH))
		print(string.format("| %-30s %s", "Operating System:",system.IsWindows() and "Windows" or system.IsLinux() and "Linux" or system.IsOSX() and "OSX" or "Unknown"))
		print(string.format("| %-30s %s", "Server Type:",game.SinglePlayer() and "Single Player" or "Multiplayer"))
		print(string.format("| %-30s %s", "Server Name:",GetHostName()))
		print(string.format("| %-30s %s", "Server Address:",game.GetIPAddress()))
		print(string.format("| %-30s %s", "Gamemode:",GAMEMODE_NAME))
		local workshopCount = 0
		for k,v in ipairs(engine.GetAddons()) do
			workshopCount = workshopCount + (v.mounted and 1 or 0)
		end
		local _,folders = file.Find("addons/*","GAME")
		local legacyBlacklist = {checkers=true,chess=true,common=true,go=true,hearts=true,spades=true}
		local legacyCount = 0
		for k,v in ipairs(folders) do
			legacyCount = legacyCount+ (legacyBlacklist[v] == nil and 1 or 0)
		end
		print(string.format("| %-30s %s", "Workshop Addons:",workshopCount))
		print(string.format("| %-30s %s", "Legacy Addons:",legacyCount))
		print("|----------")
		local function test(path)
			local files, folders = file.Find(path.."/*","GAME")
			for k,v in ipairs(folders) do
				test(path.."/"..v)
			end
			for k,v in ipairs(files) do
				print(string.format("| %-60s %X", path.."/"..v,util.CRC(file.Read(path.."/"..v,"GAME") or "")))
			end
		end
		test("data/vrmod")
		print("|----------")
		test("lua/bin")
		print("|----------")
		local convarNames = {}
		for k,v in pairs(convars) do
			convarNames[#convarNames+1] = v:GetName()
		end
		table.sort(convarNames)
		for k,v in ipairs(convarNames) do
			v = GetConVar(v)
			print(string.format("| %-30s %-20s %s",v:GetName(),v:GetString(),v:GetString()==v:GetDefault() and "" or "*"))
		end
		print("========================================================================")
	end )
	
	local moduleLoaded = false
	session.moduleVersion = 0
	if vrmod.IsModuleInstalled() then
		local tmp = vrmod
		vrmod = {}
		local moduleError
		moduleLoaded, moduleError = pcall(function() require("vrmod") end)
		for k,v in pairs(vrmod) do
			_G["VRMOD_"..k] = v
		end
		vrmod = tmp
		session.moduleVersion = moduleLoaded and VRMOD_GetVersion and VRMOD_GetVersion() or 0
		session.moduleError = not moduleLoaded and tostring(moduleError) or nil
		if session.moduleError then
			print("VRMod: failed to load module: "..session.moduleError)
		end
	end
	
	local convarOverrides = {}
	
	local function overrideConvar(name, value)
		local cv = GetConVar(name)
		if cv then
			convarOverrides[name] = cv:GetString()
			RunConsoleCommand(name, value)
		end
	end
	local function restoreConvarOverrides()
		for k,v in pairs(convarOverrides) do
			RunConsoleCommand(k, v)
		end
		convarOverrides = {}
	end
	
	--The game window is usually not focused in vr. The game then limits itself to 20 fps (fps_max_nofocus,
	--engine_no_focus_sleep in older versions), and to 150 otherwise (fps_max). Addons may not change that, so the module
	--has to, and only until vr ends:
	--	vrmod_fps_custom		both get the value of vrmod_fps_limit, 0 is no limit. Off by default
	--	vrmod_fps_unfocused		no limit without focus. On by default only on linux, where it has always been like that
	--The game saves these settings, and when it quits it does so before lua can set them back. So the old values are also
	--in a file, which stays there if the game quits or crashes in vr, and the next start sets them back.
	local fpsFile = "vrmod/vrmod_fps_limits.txt"
	local fpsSetters = { fps_max_nofocus = "VRMOD_SetUnfocusedFpsLimit", fps_max = "VRMOD_SetFpsLimit" }
	local fpsLimits = {} --[name] = { old, limit }, only of those that are changed now
	local shuttingDown = false
	local function setFpsLimit(name, limit) --nil: back to what it was
		local setter, changed = _G[fpsSetters[name]], fpsLimits[name]
		if not setter then return end
		if limit then
			local old = setter(limit)
			if old then
				fpsLimits[name] = { old = changed and changed.old or old, limit = limit }
			end
		elseif changed then
			setter(changed.old)
			fpsLimits[name] = nil
		end
	end
	local function saveFpsLimits()
		if next(fpsLimits) then
			file.Write(fpsFile, util.TableToJSON(fpsLimits))
		elseif not shuttingDown and file.Exists(fpsFile, "DATA") then
			file.Delete(fpsFile)
		end
	end
	local function restoreFpsLimits()
		for name in pairs(fpsSetters) do
			setFpsLimit(name, nil)
		end
		saveFpsLimits()
	end
	if moduleLoaded and file.Exists(fpsFile, "DATA") then
		local saved = util.JSONToTable(file.Read(fpsFile, "DATA") or "") or {}
		for name in pairs(fpsSetters) do
			local cv, data = GetConVar(name), saved[name]
			if cv and istable(data) and isnumber(data.old) and cv:GetFloat() == data.limit then --otherwise it is back already, or the player has changed it
				fpsLimits[name] = data
			end
		end
		restoreFpsLimits()
	end
	local function applyFpsLimits()
		local custom = convars.vrmod_fps_custom:GetBool() and math.max(convars.vrmod_fps_limit:GetInt(), 0) or nil
		setFpsLimit("fps_max", custom)
		setFpsLimit("fps_max_nofocus", custom or convars.vrmod_fps_unfocused:GetBool() and 0 or nil)
		saveFpsLimits()
	end
	local function fpsSettingChanged()
		if session.active then applyFpsLimits() end
	end
	vrmod.AddCallbackedConvar("vrmod_fps_custom", nil, "0", nil, nil, nil, nil, nil, fpsSettingChanged)
	vrmod.AddCallbackedConvar("vrmod_fps_limit", nil, "0", nil, nil, 0, 500, nil, fpsSettingChanged)
	vrmod.AddCallbackedConvar("vrmod_fps_unfocused", nil, system.IsLinux() and "1" or "0", nil, nil, nil, nil, nil, fpsSettingChanged)
	
	local function liftFpsLimits()
		applyFpsLimits()
		--anything below the refresh rate of the headset makes the picture stutter
		for _, name in ipairs({"fps_max_nofocus", "fps_max", "engine_no_focus_sleep"}) do
			local cv = GetConVar(name)
			local value = cv and cv:GetFloat() or 0
			if value > 0 and (name == "engine_no_focus_sleep" or value < 90) then
				local text = "VR will be slow: enter \""..name.." 0\" in the console"
				print("VRMod: "..text)
				chat.AddText(Color(255,120,80), "[VRMod] ", Color(255,255,255), text)
				if notification then
					notification.AddLegacy(text, NOTIFY_ERROR, 15)
				end
			end
		end
	end
	
	local function pow2ceil(x)
		return math.pow(2, math.ceil(math.log(x,2)))
	end
	
	--The buttons need some help, the second table of the module is what the runtime says has changed:
	--xrizer forgets to tell that a button was let go when an action is on both hands (use), it would stay pressed for the game.
	--Actions that are in both action sets (menu, microphone, pickup) have the state of the driving one in the first table,
	--always false on foot. Only what has changed is right for them.
	local held = {} --what the rest of vrmod knows
	local reliable = {} --the first table showed it as pressed
	local function UpdateInput()
		local input, runtimeChanged = VRMOD_GetActions()
		local changed = {}
		for action, value in pairs(input) do
			if not isbool(value) then continue end
			local before = held[action] or false
			local now = before
			if value then
				now, reliable[action] = true, true
			elseif runtimeChanged[action] ~= nil then
				now, reliable[action] = runtimeChanged[action], false
			elseif reliable[action] then
				now = false
			end
			if now ~= before then
				changed[action] = now
				held[action] = now
			end
		end
		for action, value in pairs(held) do --not inside of the loop above
			if input[action] ~= nil then
				input[action] = value
			end
		end
		if changed.boolean_right_pickup then --on some controllers (Vive) the trigger picks things up too and the grip is use
			session.gripIsTrigger = changed.boolean_primaryfire or false
		end
		session.input, session.changedInputs = input, changed
	end

	local function DrawDesktopMessage(text)
		render.Clear(0,0,0,255,true,true)
		cam.Start2D()
		draw.DrawText( text, "DermaLarge", ScrW() / 2, ScrH() / 2, Color( 255,255,255, 255 ), TEXT_ALIGN_CENTER )
		cam.End2D()
	end

	--a line at the top of the desktop window. hook VRMod_DesktopNote(text): return another text, or false for none
	local function DrawDesktopNote()
		local text = session.IsOverlayOpen() and "The SteamVR menu is open"
			or not system.IsLinux() and not system.HasFocus() and "Click here to use the keyboard and mouse in the game" or nil
		local changed = hook.Run("VRMod_DesktopNote", text)
		if changed ~= nil then
			text = changed
		end
		if not text then return end
		cam.Start2D()
		surface.SetFont("DermaLarge")
		local w, h = surface.GetTextSize(text)
		draw.RoundedBox(8, ScrW()/2-w/2-16, 12, w+32, h+16, Color(20,22,30,225))
		draw.SimpleText(text, "DermaLarge", ScrW()/2, 20, Color(255,200,90), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		cam.End2D()
	end

	--Vr takes the hook RenderScene for itself, but many addons only use it to find out where the eyes are, for example to
	--play sounds from the right direction. Those get the view of the headset instead.
	--hook VRMod_ViewHooks(names): add the names of your RenderScene hooks that only read the position and angles
	local viewHookNames, viewHooks = {}, {}
	local function FindViewHooks()
		viewHookNames = { "webaudio2" } --chatsounds
		ProtectedCall(function() hook.Run("VRMod_ViewHooks", viewHookNames) end)
	end
	local function RunViewHooks(pos, ang)
		local hooks = hook.GetTable().RenderScene or {}
		for _,name in ipairs(viewHookNames) do
			if isfunction(hooks[name]) then --taken out, or it could run a second time in the same frame with the view of the desktop
				viewHooks[name] = hooks[name]
				hook.Remove("RenderScene", name)
			end
			local func = viewHooks[name]
			if func then
				ProtectedCall(function() func(pos, ang, session.view.fov) end)
			end
		end
	end
	local function RestoreViewHooks()
		local hooks = hook.GetTable().RenderScene or {}
		for name,func in pairs(viewHooks) do
			if not hooks[name] then
				hook.Add("RenderScene", name, func)
			end
		end
		viewHooks = {}
	end

	function VRUtilClientStart()
		local error = vrmod.GetStartupError()
		if error then
			print("VRMod failed to start: "..error)
			return
		end
		
		VRMOD_Shutdown() --in case we're retrying after an error and shutdown wasn't called
		
		local ok, result = pcall(VRMOD_Init) --throws if SteamVR or the headset is not available
		if not ok or result == false then
			VRMOD_Shutdown()
			print("VRMod failed to start: "..(ok and "vr init failed" or tostring(result)))
			print(system.IsLinux() and "Start SteamVR or Monado and turn on the headset, then enter vrmod_start again." or "Start SteamVR and turn on the headset, then enter vrmod_start again.")
			return
		end
		
		local displayInfo = VRMOD_GetDisplayInfo(1,10)
		
		local rtWidth, rtHeight = displayInfo.RecommendedWidth*2, displayInfo.RecommendedHeight
		if system.IsLinux() then
			rtWidth, rtHeight = math.min(4096,pow2ceil(rtWidth)), math.min(4096,pow2ceil(rtHeight)) --todo pow2ceil might not be necessary
		end
		
		VRMOD_ShareTextureBegin()
		session.rt = GetRenderTarget( "vrmod_rt".. tostring(SysTime()), rtWidth, rtHeight)
		VRMOD_ShareTextureFinish()
		
		--
		local displayCalculations = { left = {}, right = {}}
		
		for k,v in pairs(displayCalculations) do
			local mtx = (k=="left") and displayInfo.ProjectionLeft or displayInfo.ProjectionRight
			local xscale = mtx[1][1]
			local xoffset = mtx[1][3]
			local yscale = mtx[2][2]
			local yoffset = mtx[2][3]
			--The lenses are off center but the engine renders a centered view. Render one that is
			--wide enough for both sides and submit the part of it that the headset shows.
			--(xrizer rejects bounds that reach outside of the texture)
			local tan_left, tan_right = (xoffset - 1) / xscale, (xoffset + 1) / xscale
			local tan_down, tan_up = (yoffset - 1) / yscale, (yoffset + 1) / yscale
			local w = math.max(math.abs(tan_left), math.abs(tan_right)) * 2
			local h = math.max(math.abs(tan_down), math.abs(tan_up)) * 2
			v.HorizontalFOV = math.atan(w / 2.0) * 180 / math.pi * 2
			v.AspectRatio = w / h
			v.uMin = math.Clamp(0.5 + tan_left / w, 0, 1)
			v.uMax = math.Clamp(0.5 + tan_right / w, 0, 1)
			v.vMin = math.Clamp(0.5 - tan_up / h, 0, 1)
			v.vMax = math.Clamp(0.5 - tan_down / h, 0, 1)
			if not system.IsWindows() then
				v.vMin, v.vMax = v.vMax, v.vMin
			end
		end
		local left, right = displayCalculations.left, displayCalculations.right
		VRMOD_SetSubmitTextureBounds(left.uMin * 0.5, left.vMin, left.uMax * 0.5, left.vMax, 0.5 + right.uMin * 0.5, right.vMin, 0.5 + right.uMax * 0.5, right.vMax)
		
		local hfovLeft = displayCalculations.left.HorizontalFOV
		local hfovRight = displayCalculations.right.HorizontalFOV
		local aspectLeft = displayCalculations.left.AspectRatio
		local aspectRight = displayCalculations.right.AspectRatio
		local ipd = displayInfo.TransformRight[1][4]*2
		local eyez = displayInfo.TransformRight[3][4]
		--
		
		
		--set up active bindings
		session.SetApplicationKey()
		VRMOD_SetActionManifest("vrmod/vrmod_action_manifest.txt")
		VRMOD_SetActiveActionSets("/actions/base", LocalPlayer():InVehicle() and "/actions/driving" or "/actions/main")
		VRUtilLoadCustomActions()
		held, reliable = {}, {}
		UpdateInput() --make inputs immediately available
		
		--start transmit loop and send join msg to server
		VRUtilNetworkInit() 
		
		--set initial origin
		session.origin = LocalPlayer():GetPos()
		
		--
		session.scale = convars.vrmod_scale:GetFloat()
		
		--
		session.ApplyControllerOffsets()
		
		session.active = true
		
		--With multicore rendering the frame is still being drawn when lua is done with it, so the module has to submit
		--it from the thread that draws. Modules that can't do that (Windows, older versions) need it off.
		local threaded = VRMOD_SetThreadedFrames and VRMOD_SetThreadedFrames(convars.vrmod_multicore:GetBool()) or false
		overrideConvar("gmod_mcore_test", threaded and "1" or "0")
		liftFpsLimits()
		overrideConvar("pac_suppress_frames", "0")
		overrideConvar("pac_override_fov", "1")
		
		--3D audio fix
		hook.Add("CalcView","vrutil_hook_calcview",function(ply, pos, ang, fv)
			return {origin = session.tracking.hmd.pos, angles = session.tracking.hmd.ang, fov = fv} 
		end)
		
		vrmod.StartLocomotion()
		
		
		session.tracking = {
			hmd = {pos=LocalPlayer():GetPos()+Vector(0,0,66.8),ang=Angle(),vel=Vector(),angvel=Vector()},
			pose_lefthand = {pos=LocalPlayer():GetPos(),ang=Angle(),vel=Vector(),angvel=Vector()},
			pose_righthand = {pos=LocalPlayer():GetPos(),ang=Angle(),vel=Vector(),angvel=Vector()},
		}
		session.threePoints = true
		
		--simulate missing hands
		local simulate = {
			{pose = session.tracking.pose_lefthand, offset = Vector(0,10,-30)},
			{pose = session.tracking.pose_righthand, offset = Vector(0,-10,-30)},
		}
		for k,v in ipairs(simulate) do v.pose.simulatedPos = v.pose.pos end
		hook.Add("VRMod_Tracking","simulatehands",function()
			for k,v in ipairs(simulate) do
				if v.pose.pos == v.pose.simulatedPos then
					v.pose.pos,v.pose.ang = LocalToWorld(v.offset,Angle(90,0,0),session.tracking.hmd.pos,Angle(0,session.tracking.hmd.ang.yaw,0)) 
					v.pose.simulatedPos = v.pose.pos
				else
					v.pose.simulatedPos = nil
					table.remove(simulate,k)
				end
			end
			if #simulate == 0 then
				hook.Remove("VRMod_Tracking","simulatehands")
			end
		end)
		
		
		--rendering
		
		
		session.view = {
				x = 0, y = 0,
				w = rtWidth/2, h = rtHeight,
				--aspectratio = aspect,
				--fov = hfov,
				drawmonitors = true,
				drawviewmodel = false,
				znear = convars.vrmod_znear:GetFloat(),
				dopostprocess = convars.vrmod_postprocess:GetBool()
			}
		
		local cropVerticalMargin = (1 - (ScrH()/ScrW() * (rtWidth/2) / rtHeight)) / 2
		local mat_rt = CreateMaterial("vrmod_mat_rt"..tostring(SysTime()), "UnlitGeneric",{ ["$basetexture"] = session.rt:GetName() })
			
		local currentViewEnt = LocalPlayer()
		local pos1, ang1
			
		local lastFrame = 0
		FindViewHooks()
		hook.Add("RenderScene","vrutil_hook_renderscene",function()
			
			local frameNumber = FrameNumber()
			if threaded and frameNumber ~= lastFrame + 1 then
				VRMOD_SetThreadedFrames(true) --the game has shown frames that weren't ours (VR just started, loading...)
			end
			lastFrame = frameNumber
			
			VRMOD_SubmitSharedTexture()
			VRMOD_UpdatePosesAndActions()
			if threaded then
				VRMOD_QueueFrame() --before anything else, so that tracking continues if a hook of another addon has an error
			end

			--handle tracking
			local rawPoses = VRMOD_GetPoses()
			local trackerRoles = session.trackerRoles
			for k,v in pairs(rawPoses) do
				k = trackerRoles and trackerRoles[k] or k --see AssignTrackers in body/full_body.lua
				session.tracking[k] = session.tracking[k] or {}
				local worldPose = session.tracking[k]
				worldPose.pos, worldPose.ang = LocalToWorld(v.pos * session.scale, v.ang, session.origin, session.originAngle)
				local sum = v.pos.x + v.pos.y + v.pos.z --the last pose of a tracker that is gone stays, exactly the same
				if sum ~= worldPose.sum then
					worldPose.sum, worldPose.movedAt = sum, RealTime()
				end
				worldPose.vel = LocalToWorld(v.vel, Angle(0,0,0), Vector(0,0,0), session.originAngle) * session.scale
				worldPose.angvel = LocalToWorld(Vector(v.angvel.pitch, v.angvel.yaw, v.angvel.roll), Angle(0,0,0), Vector(0,0,0), session.originAngle)
				if k == "pose_righthand" then
					worldPose.pos, worldPose.ang = LocalToWorld(session.rightControllerOffsetPos * 0.01 * session.scale, session.rightControllerOffsetAng, worldPose.pos, worldPose.ang)
				elseif k == "pose_lefthand" then
					worldPose.pos, worldPose.ang = LocalToWorld(session.leftControllerOffsetPos * 0.01 * session.scale, session.leftControllerOffsetAng, worldPose.pos, worldPose.ang)
				end
			end
			session.sixPoints = (session.tracking.pose_waist and session.tracking.pose_leftfoot and session.tracking.pose_rightfoot) ~= nil
			hook.Call("VRMod_Tracking")
			
			--handle input
			UpdateInput()
			for k,v in pairs(session.changedInputs) do
				hook.Call("VRMod_Input",nil,k,v)
			end
			
			--
			if #session.errorText > 0 then
				DrawDesktopMessage(session.errorText)
				return true
			end
			
			--update clientside local player net frame
			local netFrame = VRUtilNetUpdateLocalPly()
			
			--update viewmodel position
			if session.currentvmi then
				local pos, ang = LocalToWorld(session.currentvmi.offsetPos,session.currentvmi.offsetAng,session.tracking.pose_righthand.pos,session.tracking.pose_righthand.ang)
				session.viewModelPos = pos
				session.viewModelAng = ang
			end
			if IsValid(session.viewModel) then
				if not session.usingWorldModels then
					session.viewModel:SetPos(session.viewModelPos)
					session.viewModel:SetAngles(session.viewModelAng)
					session.viewModel:SetupBones()
					--override hand pose in net frame
					if netFrame then
						local b = session.viewModel:LookupBone("ValveBiped.Bip01_R_Hand")
						if b then
							local mtx = session.viewModel:GetBoneMatrix(b)
							netFrame.righthandPos = mtx:GetTranslation()
							netFrame.righthandAng = mtx:GetAngles() - Angle(0,0,180)
						end
					end
				end
				session.viewModelMuzzle = session.viewModel:GetAttachment(1)
			end
			
			--set view according to viewentity
			local localply = LocalPlayer() --not cached, a full update can recreate the entity
			local viewEnt = localply:GetViewEntity()
			if viewEnt ~= localply then
				local rawPos, rawAng = WorldToLocal(session.tracking.hmd.pos, session.tracking.hmd.ang, session.origin, session.originAngle)
				if viewEnt ~= currentViewEnt then
					local pos,ang = LocalToWorld(rawPos,rawAng,viewEnt:GetPos(),viewEnt:GetAngles())
					pos1, ang1 = WorldToLocal(viewEnt:GetPos(),viewEnt:GetAngles(),pos,ang)
				end
				rawPos, rawAng = LocalToWorld(rawPos, rawAng, pos1, ang1)
				session.view.origin, session.view.angles = LocalToWorld(rawPos,rawAng,viewEnt:GetPos(),viewEnt:GetAngles())
			else
				session.view.origin, session.view.angles = session.tracking.hmd.pos, session.tracking.hmd.ang
			end
			currentViewEnt = viewEnt
			RunViewHooks(Vector(session.view.origin), Angle(session.view.angles))
			
			--
			session.view.origin = session.view.origin + session.view.angles:Forward()*-(eyez*session.scale)
			session.eyePosLeft = session.view.origin + session.view.angles:Right()*-(ipd*0.5*session.scale)
			session.eyePosRight = session.view.origin + session.view.angles:Right()*(ipd*0.5*session.scale)

			render.PushRenderTarget( session.rt )

				-- left
				session.view.origin = session.eyePosLeft
				session.view.x = 0
				session.view.fov = hfovLeft
				session.view.aspectratio = aspectLeft
				hook.Call("VRMod_PreRender")
				hook.Call("VRMod_BeforeEye", nil, false)
				render.RenderView(session.view)
				-- right
				
				session.view.origin = session.eyePosRight
				session.view.x = rtWidth/2
				session.view.fov = hfovRight
				session.view.aspectratio = aspectRight
				hook.Call("VRMod_PreRenderRight")
				hook.Call("VRMod_BeforeEye", nil, true)
				render.RenderView(session.view)
				--
				if not LocalPlayer():Alive() then
					cam.Start2D()
					surface.SetDrawColor( 255, 0, 0, 128 )
					surface.DrawRect( 0, 0, rtWidth, rtHeight )
					cam.End2D()
				end
			

			render.PopRenderTarget( session.rt )
			
			--The headset always gets its picture, otherwise it freezes while a desktop overlay or another window is used.
			--The desktop shows one of the two eyes again, so it costs next to nothing. A note there says if the game has
			--no keyboard and mouse.
			local desktopView = convars.vrmod_desktopview:GetInt()
			if desktopView > 1 then
				local cropHorizontalOffset = (desktopView==3) and 0.5 or 0
				surface.SetDrawColor(255,255,255,255)
				surface.SetMaterial(mat_rt)
				render.CullMode(1)
				surface.DrawTexturedRectUV(-1, -1, 2, 2, cropHorizontalOffset, 1-cropVerticalMargin, 0.5+cropHorizontalOffset, cropVerticalMargin)
				render.CullMode(0)
			else
				render.Clear(0,0,0,255,true,true)
			end
			DrawDesktopNote()
			
			hook.Call("VRMod_PostRender")
			
			--return true to override default scene rendering
			return true
		end)
		
		session.usingWorldModels = convars.vrmod_useworldmodels:GetBool()
		
		if not session.usingWorldModels then
			overrideConvar("viewmodel_fov", GetConVar("fov_desired"):GetString())
	
			hook.Add("CalcViewModelView","vrutil_hook_calcviewmodelview",function(wep, vm, oldPos, oldAng, pos, ang)
				return session.viewModelPos, session.viewModelAng
			end)
	
			local blockViewModelDraw = true
			session.allowPlayerDraw = false
			local hideplayer = convars.vrmod_floatinghands:GetBool()
			local fullBodyInfo = vrmod.state.Cache("fbt") --see full_body.lua
			hook.Add("PostDrawTranslucentRenderables","vrutil_hook_drawplayerandviewmodel",function( bDrawingDepth, bDrawingSkybox )
				if bDrawingSkybox or not LocalPlayer():Alive() or not (EyePos()==session.eyePosLeft or EyePos()==session.eyePosRight) then return end
				--draw viewmodel
				if IsValid(session.viewModel) then
					blockViewModelDraw = false
					session.viewModel:DrawModel()
					blockViewModelDraw = true
				end
				--draw playermodel
				local fullBody = fullBodyInfo[LocalPlayer()]
				if not hideplayer or fullBody and fullBody.active then
					session.allowPlayerDraw = true
					cam.Start3D() cam.End3D() --this invalidates ShouldDrawLocalPlayer cache
					local tmp = render.GetBlend()
					render.SetBlend(1) --without this the despawning bullet casing effect gets applied to the player???
					LocalPlayer():DrawModel()
					render.SetBlend(tmp)
					cam.Start3D() cam.End3D()
					session.allowPlayerDraw = false
				end
				--draw menus
				VRUtilRenderMenuSystem()
			end)
	
			hook.Add("PreDrawPlayerHands","vrutil_hook_predrawplayerhands",function()
				return true
			end)
	
			hook.Add("PreDrawViewModel","vrutil_hook_predrawviewmodel",function(vm, ply, wep)
				return blockViewModelDraw or nil
			end)
			
		else
			session.allowPlayerDraw = true
		end
		
		hook.Add("ShouldDrawLocalPlayer","vrutil_hook_shoulddrawlocalplayer",function(ply)
			return session.allowPlayerDraw
		end)
		
		-- add laser pointer
		if convars.vrmod_laserpointer:GetBool() then
			local mat = Material("cable/redlaser")
			hook.Add("PostDrawTranslucentRenderables","vr_laserpointer",function( bDrawingDepth, bDrawingSkybox )
				if bDrawingSkybox then return end
				if session.viewModelMuzzle and not session.menuFocus then
					render.SetMaterial(mat)
					render.DrawBeam(session.viewModelMuzzle.Pos, session.viewModelMuzzle.Pos + session.viewModelMuzzle.Ang:Forward()*10000, 1, 0, 1, Color(255,255,255,255))
				end
			end)
		end
		
	end
	
	function VRUtilClientExit()
		if not session.active then return end
		
		restoreConvarOverrides()
		restoreFpsLimits()
		
		VRUtilMenuClose()
		
		VRUtilNetworkCleanup()
		
		vrmod.StopLocomotion()
		
		if IsValid(session.viewModel) and session.viewModel:GetClass() == "class C_BaseFlex" then
			session.viewModel:Remove()
		end
		session.viewModel = nil
		session.viewModelMuzzle = nil
		
		LocalPlayer():GetViewModel().RenderOverride = nil
		LocalPlayer():GetViewModel():RemoveEffects(EF_NODRAW)
		
		hook.Remove("RenderScene","vrutil_hook_renderscene")
		RestoreViewHooks()
		hook.Remove("PreDrawViewModel","vrutil_hook_predrawviewmodel")
		hook.Remove( "DrawPhysgunBeam", "vrutil_hook_drawphysgunbeam")
		hook.Remove( "PreDrawHalos", "vrutil_hook_predrawhalos")
		hook.Remove("EntityFireBullets","vrutil_hook_entityfirebullets")
		hook.Remove("Tick","vrutil_hook_tick")
		hook.Remove("PostDrawSkyBox","vrutil_hook_postdrawskybox")
		hook.Remove("CalcView","vrutil_hook_calcview")
		hook.Remove("PostDrawTranslucentRenderables","vr_laserpointer")
		hook.Remove("CalcViewModelView","vrutil_hook_calcviewmodelview")
		hook.Remove("PostDrawTranslucentRenderables","vrutil_hook_drawplayerandviewmodel")
		hook.Remove("PreDrawPlayerHands","vrutil_hook_predrawplayerhands")
		hook.Remove("PreDrawViewModel","vrutil_hook_predrawviewmodel")
		hook.Remove("ShouldDrawLocalPlayer","vrutil_hook_shoulddrawlocalplayer")
		
		session.tracking = {}
		session.threePoints = false
		session.sixPoints = false
		

		

		VRMOD_Shutdown()
		
		session.active = false
		
		
	end
	
	hook.Add("ShutDown","vrutil_hook_shutdown",function()
		shuttingDown = true
		if IsValid(LocalPlayer()) and players[LocalPlayer()] then
			VRUtilClientExit()
		end
	end)
	
	
elseif SERVER then
	
	CreateConVar("vrmod_version", vrmod.GetVersion(), FCVAR_NOTIFY)
end


