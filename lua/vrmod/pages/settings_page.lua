if SERVER then return end

--The settings of vrmod in the vr menu. Settings of other addons (hook VRMod_Menu) are in the settings window.
--What makes the game faster or slower has a page of its own. Other addons can add to that:
--
--	hook VRMod_PerformanceMenu(menu)	runs every time the menu opens
--
--		hook.Add("VRMod_PerformanceMenu", "my_addon", function(menu)
--			menu.Toggle("my_effects", "Effects", "My addon")					--convar, title, heading
--			menu.Slider("my_distance", "Distance", "My addon", 0, 5000, 100)	--and min, max, step
--			menu.Item("my_addon_clear", { title = "Clear decals", group = "My addon", func = function() end })
--		end)
--
--	Item takes everything that vrmod.AddMenuItem does, see ui/menu_api.lua.

local session = vrmod.state.session
local convars = vrmod.GetConvars()

local icons = {
	vrmod_ui_haptics = "transmit",
	vrmod_grab_haptics = "transmit",
	vrmod_pickup_hint = "transmit",
	vrmod_pickup_hold = "lock",
	vrmod_pickup_reach = "arrow_out",
	vrmod_hack_spawn_toolgun = "wand",
	vrmod_mirror_follow = "anchor",
	vrmod_mirror_world = "world",
	vrmod_mirror_size = "zoom",
	vrmod_ui_sounds = "sound",
	vrmod_menu_position = "application_double",
	vrmod_quickmenu = "arrow_out",
	vrmod_focushint = "information",
	vrmod_analogwalk = "joystick",
	vrmod_overlay_move = "arrow_right",
	vrmod_smoothturn = "arrow_rotate_clockwise",
	vrmod_controlleroriented = "arrow_right",
	vrmod_noclip_direction = "arrow_out",
	vrmod_climbing = "arrow_up",
	vrmod_doors = "door",
	vrmod_experimental_windows = "application_add",
	vrmod_smoothturnrate = "time",
	vrmod_crouchthreshold = "arrow_down",
	vrmod_height = "user",
	vrmod_heightmenu = "user_go",
	vrmod_seated = "user_gray",
	vrmod_seatedoffset = "arrow_down",
	vrmod_hud = "monitor",
	vrmod_hudscale = "zoom",
	vrmod_huddistance = "arrow_out",
	vrmod_hudcurve = "contrast",
	vrmod_postprocess = "color_wheel",
	vrmod_flashlight_attachment = "lightbulb",
	vrmod_hand_kills = "bomb",
	vrmod_hand_notices = "bell",
	vrmod_tooltips = "comment",
	vrmod_hand_size = "zoom",
	vrmod_hand_dim = "eye",
	vrmod_hand_chat = "comments",
	vrmod_hand_chat_time = "time",
	vrmod_hand_chat_size = "zoom",
	vrmod_hand_chat_dim = "eye",
	vrmod_floatinghands = "cut",
	vrmod_useworldmodels = "gun",
	vrmod_laserpointer = "bullet_red",
	vrmod_althead = "user_edit",
	vrmod_multicore = "lightning",
	vrmod_desktopview = "monitor",
	vrmod_use_sranipal = "emoticon_smile",
	vrmod_autostart = "control_play_blue",
	vrmod_keyboard = "keyboard",
	vrmod_menu_doubletap = "arrow_refresh",
	vrmod_weapon_slots = "gun",
	vrmod_weapon_slots_lock = "lock",
	vrmod_weapon_status = "heart",
	vrmod_weapon_colors = "color_wheel",
	vrmod_keypad = "calculator",
	vrmod_voicebubble = "comments",
	vrmod_fps_custom = "clock",
	vrmod_fps_limit = "time",
	vrmod_fps_unfocused = "application_go",
	vrmod_teleport_others = "group",
}

local order = 10
local page = "settings"
local function Add(id, item)
	item.page = page
	item.icon = item.icon or "icon16/"..(icons[id] or string.StartsWith(id, "vrmod_controlleroffset_") and "arrow_inout" or "wrench")..".png"
	item.order = order
	order = order + 1
	vrmod.AddMenuItem(id, item)
end

local function Toggle(cvar, title, group)
	Add(cvar, { title = title, group = group,
		visible = function() return ConVarExists(cvar) end, --climbing is only there in singleplayer
		state = function() return GetConVar(cvar):GetBool() end,
		func = function() RunConsoleCommand(cvar, GetConVar(cvar):GetBool() and "0" or "1") end,
	})
end

local function Slider(cvar, title, group, min, max, step, onChange)
	Add(cvar, { title = title, group = group, slider = { convar = cvar, min = min, max = max, step = step, onChange = onChange, noDrag = onChange ~= nil } })
end

--steps through the options, value is the convar value of the first one
local function Choice(cvar, title, group, first, options)
	Add(cvar, { group = group, keepOpen = true,
		title = function() return title..": "..(options[GetConVar(cvar):GetInt()-first+1] or "?") end,
		func = function() RunConsoleCommand(cvar, tostring(first + (GetConVar(cvar):GetInt()-first+1) % #options)) end,
	})
end

Toggle("vrmod_ui_haptics", "Menu vibration", "Menu")
Toggle("vrmod_ui_sounds", "Menu sounds", "Menu")
Add("vrmod_menu_position", { title = "Reset menu position", group = "Menu", func = function()
	session.ResetMenuPosition()
	session.ResetKeyboardPosition()
	session.MenuOpen()
end })

Toggle("vrmod_menu_rotate", "Moving windows turns them too", "Menu")
Toggle("vrmod_quickmenu", "Hold menu button: quick menu", "Menu")
Toggle("vrmod_menu_doubletap", "Menu button twice: last weapon", "Menu")
Toggle("vrmod_keyboard", "Keyboard for text fields", "Menu")
Toggle("vrmod_weapon_slots", "Weapon menu in columns", "Menu")
Toggle("vrmod_weapon_slots_lock", "Lock it where it opens", "Menu")
Toggle("vrmod_weapon_status", "Health and ammo in it", "Menu")
Toggle("vrmod_weapon_colors", "Colours in it", "Menu")
Toggle("vrmod_keypad", "Number pad in the menu", "Menu")
Toggle("vrmod_focushint", "Tell when clicks don't work", "Menu")

Slider("vrmod_pickup_reach", "Reach, in units", "Grabbing", 0, 20, 1)
Toggle("vrmod_pickup_hold", "Hold until the hand opens", "Grabbing")
Toggle("vrmod_pickup_hint", "Vibrate when in reach", "Grabbing")
Toggle("vrmod_grab_haptics", "Vibrate when grabbing", "Grabbing")

Add("vrmod_height", { title = "Height adjustment", group = "Body", func = function() VRUtilOpenHeightMenu() end })
Add("vrmod_calibrate_body", { title = session.CalibrateBodyTitle, icon = "icon16/user.png", group = "Body", func = session.CalibrateBody })
Toggle("vrmod_heightmenu", "Height menu on start", "Body")
Toggle("vrmod_seated", "Seated offset", "Body")
Slider("vrmod_seatedoffset", "Seated offset", "Body", -60, 60, 1)

Toggle("vrmod_hud", "HUD", "View")
Slider("vrmod_hudscale", "HUD size", "View", 0.01, 0.1, 0.005)
Slider("vrmod_huddistance", "HUD distance", "View", 20, 150, 5)
Slider("vrmod_hudcurve", "HUD curve", "View", 5, 120, 5)
Toggle("vrmod_voicebubble", "Own speech bubble", "View")
Toggle("vrmod_teleport_others", "Teleport beams of others", "View")
Choice("vrmod_flashlight_attachment", "Flashlight", "View", 0, { "right hand", "left hand", "head" })

Toggle("vrmod_hand_kills", "Kill feed", "Above the right hand")
Toggle("vrmod_hand_notices", "Notices", "Above the right hand")
Choice("vrmod_tooltips", "Tooltips", "Above the right hand", 0, { "off", "at object", "at hand" })
Slider("vrmod_hand_size", "Size", "Above the right hand", 0.5, 2, 0.1)
Slider("vrmod_hand_dim", "Visibility when not looking", "Above the right hand", 0, 1, 0.1)

Choice("vrmod_hand_chat", "Chat", "Above the left hand", 0, { "off", "new messages", "new, older when looking" })
Slider("vrmod_hand_chat_time", "Seconds", "Above the left hand", 3, 60, 1)
Slider("vrmod_hand_chat_size", "Size", "Above the left hand", 0.5, 2, 0.1)
Slider("vrmod_hand_chat_dim", "Visibility when not looking", "Above the left hand", 0, 1, 0.1)

Toggle("vrmod_mirror_follow", "Moves with me", "Mirror")
Slider("vrmod_mirror_size", "Size", "Mirror", 15, 120, 1)

Toggle("vrmod_experimental_windows", "Show more windows of addons", "Experimental")

Toggle("vrmod_hack_spawn_toolgun", "Spawn menu: place with tool gun", "Hacks")

--applied immediately, so these also move the pointer: only single steps
for _,axis in ipairs({"x", "y", "z", "pitch", "yaw", "roll"}) do
	local angle = #axis > 1
	Slider("vrmod_controlleroffset_"..axis, "Offset "..axis, "Controller offsets", angle and -180 or -30, angle and 180 or 30, angle and 1 or 0.5, function()
		session.ApplyControllerOffsets()
	end)
end

local restart = "These need a VR restart"
Add("vrmod_restart", { title = "Restart VR now", icon = "icon16/arrow_refresh.png", group = restart, func = function()
	VRUtilClientExit()
	timer.Simple(1, VRUtilClientStart)
end })
Toggle("vrmod_floatinghands", "Floating hands", restart)
Toggle("vrmod_useworldmodels", "Weapon world models", restart)
Toggle("vrmod_laserpointer", "Laser pointer", restart)
Toggle("vrmod_althead", "Alternative head method", restart)
if VRMOD_SetApplicationKey then
	Toggle("vrmod_own_app", "Own SteamVR bindings", restart)
end
if VRMOD_SRanipalInit then
	Toggle("vrmod_use_sranipal", "SRanipal face tracking", restart)
end

Toggle("vrmod_autostart", "Start VR with the map", "More")
local confirmUntil = 0
Add("vrmod_reset", { group = "More", keepOpen = true, icon = "icon16/arrow_undo.png",
	title = function() return RealTime() < confirmUntil and "Really reset?" or "Reset all settings" end,
	func = function()
		if RealTime() > confirmUntil then
			confirmUntil = RealTime() + 3
			return
		end
		confirmUntil = 0
		RunConsoleCommand("vrmod_reset")
		timer.Simple(0.1, function() --these are only read when vr starts
			session.ApplyControllerOffsets()
			session.scale = convars.vrmod_scale:GetFloat()
		end)
	end,
})

--on the controls page, next to what the buttons do (ui/controls_page.lua)

page = "controls"

Toggle("vrmod_controlleroriented", "Walk where the hand points", "Direction")
Choice("vrmod_noclip_direction", "Noclip", "Direction", 0, { "head", "left hand", "weapon" })

Toggle("vrmod_analogwalk", "Stick sets the speed", "Walking")
Toggle("vrmod_overlay_move", "Keep moving in the SteamVR menu", "Walking")
Slider("vrmod_crouchthreshold", "Crouch below this height", "Walking", 10, 70, 1)

Toggle("vrmod_smoothturn", "Smooth turning", "Turning")
Slider("vrmod_smoothturnrate", "Turning speed", "Turning", 30, 360, 10)

Toggle("vrmod_climbing", "Climbing", "With the hands")
Toggle("vrmod_doors", "Door mechanics", "With the hands")

--the performance page

page = "performance"
vrmod.AddMenuPage(page, { title = "Performance", icon = "icon16/lightning.png", order = 850 })

if VRMOD_SetFpsLimit then
	Toggle("vrmod_fps_custom", "Own limit in VR", "Frame rate, the game's own limits come back after VR")
	Slider("vrmod_fps_limit", "Limit, 0 is none", "Frame rate, the game's own limits come back after VR", 0, 300, 10)
end
if VRMOD_SetUnfocusedFpsLimit then
	Toggle("vrmod_fps_unfocused", "No limit without focus", "Frame rate, the game's own limits come back after VR")
end

Toggle("vrmod_postprocess", "Post processing", "Picture, off is faster")
Toggle("vrmod_mirror_world", "Mirror shows everything", "Picture, off is faster")
--a copy of an eye that is there already, nothing is rendered for it
Choice("vrmod_desktopview", "Desktop window", "Picture, off is faster", 1, { "nothing", "left eye", "right eye" })

Add("vrmod_restart_performance", { title = "Restart VR now", icon = "icon16/arrow_refresh.png", group = restart, func = function()
	session.menuPageItems.vrmod_restart.func()
end })
if VRMOD_SetThreadedFrames then
	Toggle("vrmod_multicore", "Multicore rendering", restart)
end

--items of other addons, made again every time so that those of a removed hook disappear
local added = {}
hook.Add("VRMod_BuildMenu","vrmod_performance",function()
	for id in pairs(added) do
		vrmod.RemoveMenuItem(id)
	end
	added = {}
	local firstOrder = order
	page = "performance"
	local function Adder(func)
		return function(id, ...)
			assert(added[id] or not session.menuPageItems[id], "VRMod_PerformanceMenu: "..tostring(id).." is there already")
			added[id] = true
			func(id, ...)
		end
	end
	ProtectedCall(function()
		hook.Run("VRMod_PerformanceMenu", { Toggle = Adder(Toggle), Slider = Adder(Slider), Item = Adder(Add) })
	end)
	order = firstOrder
end)
