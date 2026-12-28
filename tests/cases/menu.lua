-- The vr menus: pointer, menu button, microphone and the interface for other addons.
local H = require("harness")
local test, ok, eq = H.test, H.ok, H.eq
local new = { baseline = "new in the rewritten menu" }

local function session(c) return c.env.vrmod.state.session end

test("menu: the pointer position reaches the game before the click, also without window focus", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a)
	local log = {}
	for _, n in ipairs { "InternalCursorMoved", "InternalMousePressed", "InternalMouseReleased", "InternalMouseWheeled" } do
		a.env.gui[n] = function(x, y) log[#log + 1] = { n, x, y } end
	end
	a.env.VRUtilMenuOpen("t", 100, 100, nil, 4, H.V(), H.A(), 1, true)
	local s = session(a)
	local function point(x, y) s.menuFocus, s.menuCursorX, s.menuCursorY = "t", x, y end
	local function input(action, down) a.env.hook.Run("VRMod_Input", action, down) end
	point(30, 40) input("boolean_primaryfire", true)
	eq(log[#log - 1][1], "InternalCursorMoved") eq(log[#log - 1][2], 30) eq(log[#log - 1][3], 40) eq(log[#log][1], "InternalMousePressed") eq(log[#log][2], a.env.MOUSE_LEFT)
	eq(a.env.gui.MouseX(), 30) eq(a.env.input.IsMouseDown(a.env.MOUSE_LEFT), true)
	s.menuFocus = false input("boolean_primaryfire", false) -- let go beside the menu
	eq(log[#log][1], "InternalMouseReleased", "release without focus") ok(not a.env.input.IsMouseDown(a.env.MOUSE_LEFT), "button is stuck")
	local n = #log input("boolean_primaryfire", true) eq(#log, n, "click without a menu")
	a.env.VRUtilMenuClose("t")
end)

test("menu: a tap on B opens and closes it when let go, holding it is for the quick menu or an addon", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local env, open = a.env, a.env.VRUtilIsMenuOpen
	local function down() H.press(a, "boolean_spawnmenu", true) end local function up() H.press(a, "boolean_spawnmenu", false) end
	down() eq(open("mainmenu"), false, "only when let go") up() eq(open("mainmenu"), true, "opened") w:step(60) eq(open("mainmenu"), true, "stays")
	down() eq(open("mainmenu"), true) up() eq(open("mainmenu"), false)
	down() w:step(60) eq(session(a).IsQuickMenuOpen(), true) up() eq(session(a).IsQuickMenuOpen(), false) eq(open("mainmenu"), false, "the middle cancels")
	local log = {} env.hook.Add("VRMod_MenuHold", "t", function() log[#log + 1] = "hold" return true end) env.hook.Add("VRMod_MenuHoldEnd", "t", function(c) log[#log + 1] = c and "cancel" or "end" end)
	down() w:step(60) eq(log[1], "hold") eq(session(a).IsQuickMenuOpen(), false) up() eq(log[2], "end") eq(open("mainmenu"), false)
	down() w:step(60) env.hook.Run("VRMod_EnterVehicle") eq(log[4], "cancel") up() eq(#log, 4) eq(open("mainmenu"), false) env.hook.Remove("VRMod_MenuHold", "t")
	env.RunConsoleCommand("vrmod_quickmenu", "0") w:step(2) down() w:step(60) eq(session(a).IsQuickMenuOpen(), false) up() eq(open("mainmenu"), true, "turned off: always the main menu")
	down() H.stopVR(a) eq(open("mainmenu"), false, "after exit")
end)

test("quick menu: moving the hand chooses, the axes turn with it, items and hooks of addons", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local env, s, v = a.env, session(a), a.env.vrmod
	local ran, items, selected, reached = {}, nil, nil, {}
	for _, id in ipairs { "vrmod_undo", "vrmod_noclip" } do s.quickMenuItems[id].func = function() ran[#ran + 1] = id end end
	v.AddQuickMenuItem("mine", { title = "Mine", direction = "left", func = function() ran[#ran + 1] = "mine" end })
	env.hook.Add("VRMod_BuildQuickMenu", "t", function(i) items = i end)
	local middle, dot env.hook.Add("VRMod_DrawQuickMenu", "t", function(_, sel, p, _, tip) selected, middle, dot = sel, p, tip return true end)
	env.hook.Add("VRMod_QuickMenuSelect", "t", function(d) reached[#reached + 1] = d or "middle" end)
	env.EyePos = function() return s.view.origin end
	local hand = s.tracking.pose_righthand
	local pos, ang = hand.pos, hand.ang
	local function to(move, turn) -- move is relative to the hand after turning
		hand.ang = turn and select(2, env.LocalToWorld(env.Vector(), turn, env.Vector(), ang)) or ang
		hand.pos = pos + env.LocalToWorld(move, env.Angle(), env.Vector(), hand.ang)
		env.hook.GetTable().VRMod_PreRender.vrmod_quick_menu() selected = nil env.hook.Run("PreDrawEffects") return selected
	end
	local function try(move, turn, choose) s.QuickMenuOpen() local sel = to(move, turn) s.QuickMenuClose(choose ~= false) hand.pos, hand.ang = pos, ang return sel end
	eq(try(env.Vector(0, 3, 0)), "left") eq(ran[1], "vrmod_undo", "the own item keeps its direction")
	eq(try(env.Vector(0, 0, -3)), "down") eq(ran[2], "vrmod_noclip") eq(try(env.Vector(0, 0.5, 1)), nil) eq(#ran, 2, "nothing in the middle")
	for _, turn in ipairs { env.Angle(0, 0, 90), env.Angle(40, 0, 0), env.Angle(-20, 70, 30) } do eq(try(env.Vector(0, 3, 0), turn), "left", "the same gesture with the wrist turned") end
	s.QuickMenuOpen() to(env.Vector()) local first = middle to(env.Vector(), env.Angle(50, 60, 20)) H.near(middle, first, 0.01, "the middle stays when the wrist turns") H.near(dot, first, 0.01) to(env.Vector(1, 0, 0)) H.near(middle, first, 0.01, "and when the hand moves") eq(math.abs(dot:Distance(first) - 1) < 0.01, true) s.QuickMenuClose(false) hand.pos, hand.ang = pos, ang
	eq(#ran, 5) eq(try(env.Vector(), env.Angle(30, 40, 50)), nil, "turning alone chooses nothing") eq(try(env.Vector(0, 3, 0), nil, false), "left") eq(#ran, 5, "cancelled")
	reached = {} s.QuickMenuOpen() to(env.Vector(0, 3, 0)) to(env.Vector(0, 3, 0)) to(env.Vector(0, 1.9, 0)) eq(#reached, 1, "no flicker at the limit") to(env.Vector()) to(env.Vector(0, 0, 3)) s.QuickMenuClose(false) eq(table.concat(reached, " "), "left middle up")
	hand.pos, hand.ang = pos, ang
	local free for d, i in pairs(items) do if i.title == "Mine" then free = d end end ok(free, "gets a free direction")
	v.RemoveQuickMenuItem("mine") env.gui.IsGameUIVisible = function() return true end local hidden = 0 env.gui.HideGameUI = function() hidden = hidden + 1 end
	eq(try(env.Vector(4, 0, 0)), "forward") eq(hidden, 1, "closes the menu of the game")
	env.hook.Remove("VRMod_DrawQuickMenu", "t")
	local played, shaken = {}, 0 env.hook.Remove("VRMod_QuickMenuSelect", "t")
	local P = env.FindMetaTable("Entity") local emit = P.EmitSound P.EmitSound = function(_, _, _, pitch) played[#played + 1] = pitch end env.VRMOD_TriggerHaptic = function() shaken = shaken + 1 end
	s.QuickMenuOpen() hand.pos = pos + env.LocalToWorld(env.Vector(0, 0, 3), env.Angle(), env.Vector(), ang) env.hook.GetTable().VRMod_PreRender.vrmod_quick_menu() env.hook.Run("PreDrawEffects")
	local now = env.RealTime() + 0.1 env.RealTime = function() return now end for i = 1, 3 do env.hook.GetTable().VRMod_PreRender.vrmod_quick_menu() now = now + 0.1 end P.EmitSound = emit eq(table.concat(played, " "), "100 150", "up rises") ok(shaken >= 2)
	s.QuickMenuClose(false)
end)

test("focus hint: shown at a press while clicks can't work, and gone soon after", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	a.env.gui.IsGameUIVisible = function() return false end H.startVR(a) H.settle(w)
	local env, ui = a.env, false env.gui.IsGameUIVisible = function() return ui end
	local function shown() return env.VRUtilIsMenuOpen("vrmod_focus_hint") end
	local function press(x) H.press(a, x, true) H.press(a, x, false) return shown() end
	eq(press("boolean_reload"), false) ui = true eq(shown(), false) eq(press("boolean_walk"), false) eq(press("boolean_reload"), true)
	w:step(100) eq(shown(), true) w:step(200) eq(shown(), false) press("boolean_reload") ui = false w:step(2) eq(shown(), false, "gone at once when it works again")
	a.noFocus = true eq(press("boolean_primaryfire"), true) env.RunConsoleCommand("vrmod_focushint", "0") w:step(300) eq(press("boolean_primaryfire"), false)
	env.RunConsoleCommand("vrmod_focushint", "1") w:step(2) press("boolean_primaryfire") H.stopVR(a) eq(shown(), false)
end)

test("walking: the stick goes gradually from standing to running, also a worn one", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local env, s = a.env, session(a)
	local meta = getmetatable(env.LocalPlayer()) local P = env.FindMetaTable("Player") P.GetWalkSpeed = function() return 200 end P.GetRunSpeed = function() return 400 end P.GetSlowWalkSpeed = function() return 100 end
	local move = env.hook.GetTable().CreateMove.vrmod_locomotion
	local f0, r0 = 0, 0 -- following the headset
	local function speed(x, y, held)
		local b, f, r = held or 0, 0, 0
		s.input.vector2_walkdirection = env.Vector(x, y, 0)
		move({ GetButtons = function() return b end, SetButtons = function(_, n) b = n end, SetForwardMove = function(_, n) f = n end, SetSideMove = function(_, n) r = n end, SetUpMove = function() end, SetViewAngles = function() end })
		if not held and x == 0 and y == 0 then f0, r0 = f, r end
		return math.sqrt((f - f0) ^ 2 + (r - r0) ^ 2), bit.band(b, env.IN_SPEED) ~= 0
	end
	speed(0, 0) ok(speed(0.08, 0.05) < 0.1, "a worn stick at rest")
	local last = -1 for i = 1, 10 do local v = speed(0, i / 10) ok(v >= last, "never slower: " .. i) last = v end
	local v, run = speed(0, 0.4) ok(v > 20 and v < 200) eq(run, false) v, run = speed(0, 0.75) ok(v > 200 and v < 400) eq(run, true)
	v = speed(0, 0.95) ok(math.abs(v - 400) < 8, "full speed before the end") v = speed(0.7, 0.7) ok(math.abs(v - 400) < 8, "diagonal")
	v, run = speed(0, 1, env.IN_USE) eq(run, true, "also with use held")
	s.input.boolean_jump = true v, run = speed(0, 1) eq(run, true, "a running jump") s.input.boolean_jump = false eq(env.vrmod.IsSpeedFromStick(), true)
	local E = env.FindMetaTable("Entity") local moveType = E.GetMoveType E.GetMoveType = function() return env.MOVETYPE_NOCLIP end v, run = speed(0, 1) eq(run, true, "fast noclip") v, run = speed(0, 0.4) eq(run, false) E.GetMoveType = moveType
	s.input.boolean_slowwalk = true v, run = speed(0, 1) ok(math.abs(v - 100) < 8) eq(run, false) s.input.boolean_slowwalk = false
	env.RunConsoleCommand("vrmod_analogwalk", "0") w:step(2) s.input.boolean_sprint = false v, run = speed(0, 1) eq(run, false, "old way") ok(v < 200)
	s.input.boolean_sprint = true v, run = speed(0, 1) eq(run, true) s.input.boolean_sprint = false
end)

test("menu: other addons add buttons and pages, a second one with the same id replaces the first", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a)
	local v, built, pages = a.env.vrmod, 0, 0
	a.env.hook.Add("VRMod_BuildMenu", "t", function()
		v.AddMenuItem("t", { title = "old" }) v.AddMenuItem("t", { height = 50, build = function() built = built + 1 end })
		v.AddMenuPage("p", { title = "P", build = function() pages = pages + 1 end })
	end)
	session(a).MenuOpen() eq(built, 1) v.RefreshMenu() eq(built, 2) eq(pages, 0, "a page is built when it is shown")
	session(a).MenuClose() v.RemoveMenuItem("t") v.RemoveMenuPage("p") eq(session(a).menuPages.p, nil)
	v.AddInGameMenuItem("Old style", 1, 1, function() end) session(a).MenuOpen() ok(session(a).menuPageItems["legacy_Old style"])
	session(a).MenuClose() v.RemoveInGameMenuItem("Old style") session(a).MenuOpen() eq(session(a).menuPageItems["legacy_Old style"], nil)
	-- the order of the home page, the map browser is behind what others add
	session(a).MenuClose() v.AddInGameMenuItem("Old style", 1, 1, function() end) session(a).MenuOpen()
	local last = -1 for _, id in ipairs { "legacy_Spawn Menu", "legacy_Chat", "legacy_Context Menu", "vrmod_mirror", "legacy_Toggle Noclip", "vrmod_undo", "legacy_Old style", "legacy_Map Browser" } do
		local item = session(a).menuPageItems[id] ok(item, id) ok(item.order > last, id) last = item.order end
end)

test("menu: the mute button switches the microphone, leaving vr turns it off", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a)
	local calls, granted = {}, false
	a.env.permissions.IsGranted = function() return granted end a.env.permissions.EnableVoiceChat = function(on) calls[#calls + 1] = on end
	local function tap() w:step(60) H.press(a, "boolean_mute", true) H.press(a, "boolean_mute", false) return a.env.vrmod.IsMicrophoneOn() end
	eq(tap(), false, "not allowed yet") granted = true
	eq(tap(), true) eq(calls[#calls], true) eq(tap(), false) eq(calls[#calls], false)
	tap() H.stopVR(a) eq(a.env.vrmod.IsMicrophoneOn(), false) eq(calls[#calls], false)
end)

test("menu: in a vehicle the pedals click and the vehicle does not drive meanwhile", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a)
	local log = {}
	a.env.gui.InternalMousePressed = function(b) log[#log + 1] = b end a.env.gui.InternalMouseReleased = function(b) log[#log + 1] = -b end
	local uid = "t" a.env.VRUtilMenuOpen(uid, 100, 100, nil, 4, H.V(), H.A(), 1, true)
	local veh = w:addEdict { class = "prop_vehicle_prisoner_pod", vehicle = true, model = "models/nova/airboat_seat.mdl", pos = a.ed.pos, ang = H.A() } w:enterVehicle(a.ed, veh) w:step(5)
	local s = session(a)
	local frame = a.env.hook.GetTable().VRMod_PreRender.vrmod_ui
	s.menuFocus = uid s.input.vector1_forward = 1 frame() eq(log[#log], a.env.MOUSE_LEFT) frame() eq(#log, 1, "once per pull")
	s.input.vector1_forward = 0 frame() eq(log[#log], -a.env.MOUSE_LEFT)
	w:leaveVehicle(a.ed) w:step(5) s.menuFocus = uid s.input.vector1_forward = 1 frame() eq(#log, 2, "on foot")
	s.input.vector1_forward = 0 a.env.VRUtilMenuClose(uid)
end)

test("menu: grip moves the menu, it faces the head and opens there again", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local s, env = session(a), a.env
	env.GetConVar("vrmod_menu_rotate"):SetBool(false)
	local menu, open = nil, env.VRUtilMenuOpen
	env.VRUtilMenuOpen = function(...) menu = open(...) return menu end
	s.MenuOpen() ok(menu)
	local function center()
		local pos, ang = env.LocalToWorld(menu.pos, menu.ang, s.origin, s.originAngle)
		return pos + ang:Forward() * menu.width * menu.scale * 0.5 + ang:Right() * menu.height * menu.scale * 0.5, ang
	end
	local before = center()
	local pickups = w.sent.vrmod_pickup or 0
	local function input(down) s.input.boolean_right_pickup = down env.hook.Run("VRMod_Input", "boolean_right_pickup", down) end
	local frame = env.hook.GetTable().VRMod_PreRender.vrmod_ui
	s.menuFocus = "mainmenu" s.menuCursorX, s.menuCursorY = 5, 5 input(true) frame()
	H.near(center(), before, 0.01, "does not jump")
	eq(w.sent.vrmod_pickup or 0, pickups, "gripping a menu picks nothing up")
	local hand = s.tracking.pose_righthand hand.pos = hand.pos + H.V(0, 0, 10) frame()
	local after, ang = center()
	H.near(after, before + H.V(0, 0, 10), 0.01, "follows the hand")
	ok(ang:Up():Dot((s.tracking.hmd.pos - after):GetNormalized()) > 0.999, "faces the head")
	input(false) hand.pos = hand.pos + H.V(0, 0, 10) frame() H.near(center(), after, 0.01, "stays")
	s.MenuClose() s.MenuOpen() H.near(center(), after, 0.01, "opens there again")
	s.MenuClose() s.ResetMenuPosition() s.MenuOpen() H.near(center(), before, 0.01, "reset")
	-- the stick changes the distance and the pointer stays on the same place
	local hand = s.tracking.pose_righthand
	local function aim() local c = center() return (env.WorldToLocal(c, env.Angle(), hand.pos, hand.ang)) end
	s.menuFocus = "mainmenu" input(true) frame() local d = aim() s.input.vector2_smoothturn = env.Vector(0, 1, 0) for _ = 1, 10 do frame() end s.input.vector2_smoothturn = env.Vector()
	ok(aim().x > d.x, "further away") H.near(H.V(0, aim().y, aim().z), H.V(0, d.y, d.z), 0.01, "same direction") input(false)
	-- put away at the feet: opens in front again
	s.ResetMenuPosition() env.hook.Run("VRMod_MenuMoved", "mainmenu", s.tracking.hmd.pos + H.V(3, 0, -45), H.A()) s.MenuClose() s.MenuOpen() ok(center().z > s.tracking.hmd.pos.z - 30, "in view")
	-- only menus that can be moved take the grip button
	env.VRUtilMenuOpen("hand", 10, 10, nil, 1, H.V(), H.A(), 1, true) s.input.boolean_right_pickup = true s.menuFocus = "hand"
	eq(env.hook.Run("VRMod_AllowDefaultAction", "boolean_right_pickup"), nil) s.menuFocus = "mainmenu" eq(env.hook.Run("VRMod_AllowDefaultAction", "boolean_right_pickup"), false)
	env.VRUtilMenuClose("hand")
	-- closing it while it is held
	s.menuFocus = "mainmenu" input(true) s.MenuClose() frame() input(false)
end)

test("weapon menu: flicker of the button does not select, a tap keeps it open", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local env, s = a.env, session(a)
	local opened, closed, isOpen, hovered = 0, 0, false, nil
	env.RunConsoleCommand("vrmod_weapon_slots", "0") w:step(2)
	local selected = {} env.input.SelectWeapon = function(x) selected[#selected + 1] = x end
	local open, close = env.VRUtilMenuOpen, env.VRUtilMenuClose
	env.VRUtilMenuOpen = function(uid, ...) if uid == "weaponmenu" then opened = opened + 1 end return open(uid, ...) end
	env.VRUtilMenuClose = function(uid, ...) if uid == "weaponmenu" then closed = closed + 1 end return close(uid, ...) end
	local function press() H.press(a, "boolean_changeweapon", true) end local function release() H.press(a, "boolean_changeweapon", false) end
	press() eq(opened, 1) w:step(60)
	for i = 1, 3 do release() press() end -- one frame each
	w:step(20) eq(opened, 1, "opened again") eq(closed, 0, "closed by flicker")
	release() w:step(20) eq(closed, 1, "closed after letting go")
	press() release() w:step(60) eq(opened, 2) eq(closed, 1, "a tap keeps it open")
	press() eq(closed, 2, "the next press closes it") release() w:step(20) eq(opened, 2) eq(closed, 2)
	press() release() w:step(20) s.menuFocus = "weaponmenu" env.hook.Run("VRMod_Input", "boolean_primaryfire", true) eq(closed, 3, "the trigger selects")
	local n = #selected press() release() w:step(20) eq(closed, 3) env.hook.Run("VRMod_EnterVehicle") eq(closed, 4, "closes in a vehicle") eq(#selected, n)
	press() release() w:step(20) w:kill(a.ed) w:step(5) eq(closed, 5, "closes on death")
end)

test("weapon columns: the hand chooses up, down and sideways, letting go takes it, hooks replace it", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local env, s = a.env, session(a)
	local taken = {} env.input.SelectWeapon = function(x) taken[#taken + 1] = x.name end
	local function wep(name, slot, pos) return { name = name, IsValid = function() return true end, GetSlot = function() return slot end, GetSlotPos = function() return pos end,
		GetPrintName = function() return name end, GetClass = function() return name end, EntIndex = function() return pos end, Clip1 = function() return 3 end, GetPrimaryAmmoType = function() return -1 end } end
	local weapons = { wep("c2", 2, 2), wep("a1", 0, 1), wep("c1", 2, 1), wep("e1", 5, 1), wep("c3", 2, 3) }
	local meta = env.FindMetaTable("Player") local get = meta.GetWeapons meta.GetWeapons = function() return weapons end
	local hand, start
	local function press() env.VRUtilWeaponMenuOpen() start = env.Vector(s.tracking.pose_righthand.pos) end
	local function move(right, up) -- through the tracking of the test, relative to where the button was pressed
		local to = (start - s.tracking.hmd.pos):Angle() s.tracking.pose_righthand.ang = env.Angle(0, to.yaw, 0) -- the hand points away from the eyes
		s.tracking.pose_righthand.pos = start + env.Angle(0, to.yaw, 0):Right() * right + env.Vector(0, 0, up)
		env.hook.GetTable().VRMod_PreRender.vrmod_weapon_slots()
		local item = s.WeaponSlotsSelected() return item and item.title
	end
	-- locked by default, that is tested further down. First the one that turns with the hand
	eq(env.GetConVar("vrmod_weapon_slots_lock"):GetString(), "1", "locked by default") env.RunConsoleCommand("vrmod_weapon_slots_lock", "0") w:step(2)
	press() ok(s.IsWeaponSlotsOpen(), "open") eq(move(0, 0), nil, "nothing at the start")
	-- the hand points straight at it, also when the head moves afterwards
	do local plane env.EyePos = function() return s.view.origin end env.hook.Add("VRMod_DrawWeaponSlots", "f", function(_, _, pos, ang) plane = { pos, ang } return true end)
		local head = s.tracking.hmd.pos for _, by in ipairs { env.Vector(), env.Vector(-9, 7, 5), env.Vector(-6, -4, 4) } do
			s.tracking.hmd.pos = head + by env.hook.GetTable().PreDrawEffects.vrmod_weapon_slots() 
			H.near(plane[2]:Up():Dot(s.tracking.pose_righthand.ang:Forward()), -1, 1e-3, "the hand points at it") H.near(plane[1], start + s.tracking.pose_righthand.ang:Forward() * 6, 0.01, "straight in front of the hand") ok(plane[2]:Right().z < 0, "not upside down") end
		s.tracking.hmd.pos = head
		-- it turns with the hand, and "up" is up for the hand
		local hand = s.tracking.pose_righthand local level = hand.ang local function draw() env.hook.GetTable().PreDrawEffects.vrmod_weapon_slots() return plane[2] end
		H.near(draw():Forward():Dot(hand.ang:Right()), 1, 0.02, "right is right") local rolled = env.Angle(0, level.yaw, 60) hand.ang = rolled local flat = draw():Forward() ok(flat:Dot(rolled:Right()) > 0.5, "rolled") ok(flat.z < -0.15, "to the same side as the hand")
		hand.pos = start + rolled:Up() * 1.4 env.hook.GetTable().VRMod_PreRender.vrmod_weapon_slots() eq(s.WeaponSlotsSelected().title, "c1", "up for the hand")
		-- at every angle: fixed to the hand, never seen from behind, and the chosen one can always be read
		for _, ang in ipairs { { 0, 100, 16 }, { 50, 20, -30 }, { -20, 89, 27 }, { 0, 180, 0 }, { 10, 270, 80 }, { -60, 135, 170 } } do
			hand.ang = env.Angle(ang[1], level.yaw + ang[2], ang[3]) hand.pos = start + hand.ang:Up() * 1.4 env.hook.GetTable().VRMod_PreRender.vrmod_weapon_slots() eq(s.WeaponSlotsSelected().title, "c1", "same gesture")
			local at = draw() H.near(at:Forward():Dot(hand.ang:Right()), 1, 1e-3) H.near(at:Right():Dot(hand.ang:Up()), -1, 1e-3) H.near(at:Up():Dot(hand.ang:Forward()), -1, 1e-3)
			local planes, start3d = {}, env.cam.Start3D2D env.cam.Start3D2D = function(p, a, ...) planes[#planes + 1] = { p, a } return start3d(p, a, ...) end
			env.hook.Remove("VRMod_DrawWeaponSlots", "f") env.hook.GetTable().PreDrawEffects.vrmod_weapon_slots() env.cam.Start3D2D = start3d
			env.hook.Add("VRMod_DrawWeaponSlots", "f", function(_, _, pos, a) plane = { pos, a } return true end)
			local best = 0 for _, v in ipairs(planes) do local f = v[2]:Up():Dot((s.tracking.hmd.pos - v[1]):GetNormalized()) ok(f >= -1e-3, "from behind") best = math.max(best, f) end ok(best > 0.4, "can't be read") end
		hand.ang, hand.pos = level, start
		env.hook.Remove("VRMod_DrawWeaponSlots", "f") end
	-- three columns, the empty slots are left out: a, c, e. The middle one is c
	eq(move(0, 1.4), "c1") eq(move(0, -1.4), "c2") eq(move(0, 2.7), "c3") eq(move(0, 9), "c3", "further than the last one") eq(move(0, -9), "c2")
	eq(move(-3, 1.4), "a1") eq(move(-3, 0), "a1", "only sideways") eq(move(3, -0.2), "e1") eq(move(3, 1.4), "e1") eq(move(20, 1.4), "e1", "further than the last column")
	env.VRUtilWeaponMenuClose() eq(taken[1], "e1") eq(s.IsWeaponSlotsOpen(), false)
	press() move(0, 0) env.VRUtilWeaponMenuClose() eq(#taken, 1, "nothing at the height of the start")
	press() move(0, 1.4) s.WeaponMenuCancel() eq(#taken, 1, "cancelled") eq(s.IsWeaponSlotsOpen(), false)
	-- a small step back doesn't flicker
	press() eq(move(0, 0.7), nil) eq(move(0, 1), "c1") eq(move(0, 0.8), "c1") eq(move(0, 0.4), nil) env.VRUtilWeaponMenuClose()
	-- the trigger takes it and doesn't fire
	env.VRUtilWeaponMenuOpen() start = env.Vector(s.tracking.pose_righthand.pos) move(0, 1.4) s.menuFocus = false
	local commands = {} local cc = meta.ConCommand meta.ConCommand = function(_, c) commands[#commands + 1] = c end
	env.hook.Run("VRMod_Input", "boolean_primaryfire", true) eq(taken[2], "c1") eq(#commands, 0, "fired") meta.ConCommand = cc
	-- a fast gesture is not a tap, one without a weapon is
	s.WeaponMenuButton(true) start = env.Vector(s.tracking.pose_righthand.pos) move(0, 1.4) s.WeaponMenuButton(false) w:step(20) eq(s.IsWeaponSlotsOpen(), false, "fast gesture") eq(#taken, 3) taken[3] = nil
	s.WeaponMenuButton(true) s.WeaponMenuButton(false) w:step(20) eq(s.IsWeaponSlotsOpen(), true, "a tap keeps it open") s.WeaponMenuCancel()
	-- not while the hand holds something
	do local prop = { IsValid = function() return true end } s.heldEntityRight = prop s.WeaponMenuButton(true) eq(s.IsWeaponSlotsOpen(), false, "holding") s.heldEntityRight = nil s.WeaponMenuButton(false) w:step(20) eq(s.IsWeaponSlotsOpen(), false) eq(env.timer.Exists("vrmod_weaponmenu_release"), false)
		s.heldEntityLeft = prop s.WeaponMenuButton(true) eq(s.IsWeaponSlotsOpen(), true, "the other hand") s.WeaponMenuButton(false) w:step(20) s.WeaponMenuCancel() s.heldEntityLeft = nil end
	-- it can be drawn from any side, with the row of health and ammo, and other things in it. What is wrong there doesn't break it
	local drawn, box, errors = {}, nil, 0 local text, halt = env.draw.SimpleText, env.ErrorNoHalt env.draw.SimpleText = function(x) drawn[tostring(x)] = true end env.ErrorNoHalt = function() errors = errors + 1 end
	env.hook.Add("VRMod_WeaponStatus", "t", function(status) status[#status + 1] = { title = "Money", value = function() return 77 end } status[#status + 1] = { title = "Hidden" } end)
	env.hook.Add("VRMod_PostDrawWeaponSlots", "t", function(_, item, left, top, right, bottom) box = { item and item.title, left, top, right, bottom } end)
	press() move(0, 1.4) env.EyePos = function() return s.view.origin end env.hook.GetTable().PreDrawEffects.vrmod_weapon_slots()
	ok(drawn.Health and drawn["100"] and drawn.Suit and drawn.Money and drawn["77"] and drawn.c1, "row") ok(not drawn.Hidden) eq(errors, 0) eq(box[1], "c1") ok(box[2] < 0 and box[3] < -100 and box[4] > 0 and box[5] > 50)
	local own = 0 drawn = {} env.hook.Add("VRMod_DrawWeaponStatus", "t", function(status) own = #status return true end) env.hook.GetTable().PreDrawEffects.vrmod_weapon_slots() eq(own, 6) ok(not drawn.Health, "replaced") env.hook.Remove("VRMod_DrawWeaponStatus", "t")
	env.RunConsoleCommand("vrmod_weapon_status", "0") w:step(2) drawn = {} env.hook.GetTable().PreDrawEffects.vrmod_weapon_slots() ok(not drawn.Health, "off") env.RunConsoleCommand("vrmod_weapon_status", "1") w:step(2)
	s.WeaponMenuCancel() env.hook.Remove("VRMod_WeaponStatus", "t") env.hook.Remove("VRMod_PostDrawWeaponSlots", "t") env.draw.SimpleText, env.ErrorNoHalt = text, halt
	-- locked: it stays the way it opened while the hand turns and moves, and comes along with the play space
	do env.RunConsoleCommand("vrmod_weapon_slots_lock", "1") w:step(2) local hand, plane = s.tracking.pose_righthand env.hook.Add("VRMod_DrawWeaponSlots", "l", function(_, _, pos, ang) plane = { pos, ang } return true end)
		local function draw() env.hook.GetTable().VRMod_PreRender.vrmod_weapon_slots() env.hook.GetTable().PreDrawEffects.vrmod_weapon_slots() return plane[1], plane[2] end
		press() move(0, 0) s.WeaponMenuCancel() press() local pos, ang = draw() H.near(pos, start + hand.ang:Forward() * 6, 0.01) local right, up = hand.ang:Right(), hand.ang:Up()
		hand.ang = env.Angle(30, hand.ang.yaw + 70, 50) hand.pos = start + up * 1.4 local pos2, ang2 = draw() H.near(pos2, pos, 0.01, "stays") H.near(ang2:Forward():Dot(right), 1, 1e-3, "does not turn") eq(s.WeaponSlotsSelected().title, "c1", "up")
		local origin = s.origin s.origin = origin + env.Vector(50, 0, 0) H.near(draw(), pos + env.Vector(50, 0, 0), 0.01, "walking") s.origin = origin
		s.WeaponMenuCancel() env.RunConsoleCommand("vrmod_weapon_slots_lock", "0") w:step(2) press() hand.ang = env.Angle(0, hand.ang.yaw + 40, 0) local _, ang3 = draw() H.near(ang3:Up():Dot(hand.ang:Forward()), -1, 1e-3, "turns again") s.WeaponMenuCancel() env.hook.Remove("VRMod_DrawWeaponSlots", "l") end
	-- colours: of the default ones, of a weapon, of the hook, off, and a tile that an addon draws itself
	do local list, boxes, args, box = weapons, {}, {}, env.draw.RoundedBox weapons = { wep("weapon_physgun", 0, 1), wep("own", 1, 1), wep("plain", 2, 1), wep("mine", 3, 1) } weapons[2].VRMenuColor = env.Color(1, 2, 3)
		env.draw.RoundedBox = function(_, _, _, _, _, col) boxes[col.r .. " " .. col.g .. " " .. col.b] = true end
		env.hook.Add("VRMod_BuildWeaponSlots", "t", function(columns) columns[4].items[1].color = env.Color(9, 9, 9) columns[3].items[1].color = "red" end)
		env.hook.Add("VRMod_DrawWeaponSlotItem", "t", function(item, x, y, w, h, big, active) args[item.title] = { w, h, big, active } return item.title == "own" end)
		local function draw() boxes = {} env.hook.GetTable().PreDrawEffects.vrmod_weapon_slots() end
		press() draw() ok(boxes["165 205 247"], "physgun") ok(boxes["9 9 9"], "hook") ok(boxes["20 22 30"], "plain") ok(not boxes["1 2 3"], "drawn by the addon") ok(args.own[1] > 0 and args.own[3] == false and args.own[4] == false)
		env.hook.Remove("VRMod_DrawWeaponSlotItem", "t") draw() ok(boxes["1 2 3"], "of the weapon")
		env.RunConsoleCommand("vrmod_weapon_colors", "0") w:step(2) draw() ok(not boxes["1 2 3"] and not boxes["165 205 247"], "off") env.RunConsoleCommand("vrmod_weapon_colors", "1") w:step(2)
		s.WeaponMenuCancel() env.hook.Remove("VRMod_BuildWeaponSlots", "t") env.draw.RoundedBox = box weapons = list end
	-- hooks
	env.hook.Add("VRMod_BuildWeaponSlots", "t", function(columns) columns[1].items = {} columns[2].items[1].title = "mine" end)
	env.VRUtilWeaponMenuOpen() start = env.Vector(s.tracking.pose_righthand.pos) eq(move(-20, 1.4), "mine", "an emptied column is gone") env.hook.Remove("VRMod_BuildWeaponSlots", "t")
	env.hook.Add("VRMod_WeaponChosen", "t", function() return true end) env.VRUtilWeaponMenuClose() eq(#taken, 2) env.hook.Remove("VRMod_WeaponChosen", "t")
	local log = {} env.hook.Add("VRMod_WeaponMenuOpen", "t", function() log[#log + 1] = "open" return true end) env.hook.Add("VRMod_WeaponMenuClose", "t", function(x) log[#log + 1] = tostring(x) end)
	env.VRUtilWeaponMenuOpen() eq(s.IsWeaponSlotsOpen(), false) env.VRUtilWeaponMenuClose() env.VRUtilWeaponMenuOpen() s.WeaponMenuCancel() eq(table.concat(log, " "), "open true open false")
	env.hook.Remove("VRMod_WeaponMenuOpen", "t") weapons = {} env.VRUtilWeaponMenuOpen() eq(s.IsWeaponSlotsOpen(), false, "no weapons") s.WeaponMenuCancel()
	meta.GetWeapons = get
end)

test("full body: calibration sorts out trackers whose roles are mixed up", new, function(t)
	for _, order in ipairs { { "pose_leftfoot", "pose_rightfoot", "pose_waist" }, { "pose_waist", "pose_rightfoot", "pose_leftfoot" }, { "pose_rightfoot", "pose_waist", "pose_leftfoot" } } do
		local w = t:world() local a = H.players(w, "alice")
		local right, mixed = H.stance(true, 20), H.stance(true, 20)
		for i, role in ipairs { "pose_waist", "pose_leftfoot", "pose_rightfoot" } do mixed[order[i]] = right[role] end
		H.startVR(a, mixed) H.settle(w) H.calibrate(a) H.settle(w)
		local s = session(a) eq(a.env.vrmod.state.Cache("fbt")[a:ent(a.ed)].active, true, "calibrated")
		local tr = s.tracking ok(tr.pose_waist.pos.z - tr.pose_leftfoot.pos.z > 30 and tr.pose_waist.pos.z - tr.pose_rightfoot.pos.z > 30, "waist")
		local side = (tr.pose_leftfoot.pos - tr.pose_rightfoot.pos):Dot(a.env.Angle(0, 20, 0):Right()) ok(side < -5, "feet: " .. side)
		H.press(a, "boolean_reload", false) H.calibrate(a) H.settle(w) ok(s.tracking.pose_waist.pos.z - s.tracking.pose_leftfoot.pos.z > 30, "again")
	end
end)

test("view hooks: addons that only want to know where the eyes are get the headset, once a frame, and are put back", new, function(t)
	local w = t:world() local a = H.players(w, "alice") local env = a.env
	local calls, pos, ang = 0, nil, nil local function listener(p, r) calls, pos, ang = calls + 1, p, r end
	env.hook.Add("RenderScene", "webaudio2", listener) local mine = 0 env.hook.Add("RenderScene", "my_view", function() mine = mine + 1 end)
	env.hook.Add("VRMod_ViewHooks", "t", function(names) names[#names + 1] = "my_view" end)
	H.startVR(a) H.settle(w) local s = session(a) calls, mine = 0, 0 w:step(10)
	ok(calls >= 9 and calls <= 10, "calls: " .. calls) ok(mine >= 9 and mine <= 10) ok(pos:Distance(s.tracking.hmd.pos) < 0.01) eq(ang.yaw, s.tracking.hmd.ang.yaw)
	calls = 0 env.hook.Add("RenderScene", "webaudio2", function() listener(pos, ang) end) w:step(10) ok(calls <= 10, "added again: " .. calls)
	H.stopVR(a) ok(env.hook.GetTable().RenderScene.webaudio2) ok(env.hook.GetTable().RenderScene.my_view)
end)

test("steamvr menu: walking goes on as it was, until it is closed", new, function(t)
	local w = t:world() local a = H.players(w, "alice") H.startVR(a) H.settle(w)
	local env, s, open = a.env, session(a), false
	env.VRMOD_IsDashboardVisible = function() return open end
	s.input.vector2_walkdirection.x, s.input.vector2_walkdirection.y = 0, 1 eq(s.GetWalkStick().y, 1)
	local think = env.hook.GetTable().Think.vrmod_overlay
	open = true think() s.input.vector2_walkdirection.y = 0 think() eq(s.GetWalkStick().y, 1, "goes on") open = false think() eq(s.GetWalkStick().y, 0, "stops with the menu")
	env.RunConsoleCommand("vrmod_overlay_move", "0") w:step(2) s.input.vector2_walkdirection.y = 1 open = true think() s.input.vector2_walkdirection.y = 0 think() eq(s.GetWalkStick().y, 0, "turned off")
end)

test("steamvr menu: the state arrives at most once a second, the last one always", new, function(t)
	local w = t:world() local a, b = H.players(w, "alice", "bob") H.startVR(a) H.settle(w)
	local open, changes = false, 0
	a.env.VRMOD_ShouldApplicationPause = function() return open end
	w.sv.env.hook.Add("VRMod_OverlayChanged", "t", function() changes = changes + 1 end)
	local function seen(r) return r.env.vrmod.IsPlayerInOverlay(r:ent(a.ed)) end
	w:step(200) eq(seen(w.sv), false)
	open = true w:step(60) eq(seen(w.sv), true) eq(seen(b), true) eq(changes, 1)
	for i = 1, 41 do open = not open w:step(8) end -- quickly on and off, ends with off
	eq(open, false) ok(changes <= 8, "too many: " .. changes) w:step(200) eq(seen(w.sv), false) eq(seen(b), false, "the last one arrives")
	open = true w:step(200) eq(seen(b), true) H.stopVR(a) w:step(200) eq(seen(b), false, "leaving vr ends it")
end)

test("number pad: keys are down as long as the trigger, hold keeps them, what the module can't goes to the server", new, function(t)
	local w = t:world() local a = H.players(w, "alice") H.startVR(a) H.settle(w)
	local env, sent, server = a.env, {}, {}
	env.VRMOD_SendKeyEvent = function(vk, down) sent[#sent + 1] = (down and "+" or "-") .. ("%x"):format(vk) return true end
	env.VRMOD_IsDashboardVisible = nil
	w.sv.env.hook.Add("PlayerButtonDown", "t", function(_, k) server[#server + 1] = "+" .. k end) w.sv.env.hook.Add("PlayerButtonUp", "t", function(_, k) server[#server + 1] = "-" .. k end)
	local keys = {} env.hook.Add("VRMod_KeypadLayout", "t", function(rows, full) keys = {} for _, row in ipairs(rows) do for _, key in ipairs(row) do if key.label then keys[key.label] = key end end end end)
	env.vrmod.OpenKeypad() ok(env.vrmod.IsKeypadOpen(), "open")
	local function down(l) keys[l].panel:OnDepressed() end local function up(l) keys[l].panel:OnReleased() end
	down("5") eq(table.concat(sent, " "), "+65") up("5") eq(table.concat(sent, " "), "+65 -65")
	sent = {} keys.Hold.func() down("4") up("4") down("6") up("6") eq(table.concat(sent, " "), "+64 +66", "both stay down") down("4") eq(sent[3], "-64")
	env.vrmod.CloseKeypad() eq(sent[4], "-66", "closing lets go") eq(env.vrmod.IsKeypadOpen(), false)
	sent = {} env.vrmod.OpenKeypad() down("Enter") w:step(10) eq(#sent, 0) eq(server[1], "+" .. env.KEY_PAD_ENTER) H.stopVR(a) w:step(20) eq(server[2], "-" .. env.KEY_PAD_ENTER, "leaving vr lets go")
end)

test("full body: calibration can be cancelled, and full body turned off and on from the menu", new, function(t)
	local w = t:world() local a = H.players(w, "alice") local b = w:connect("bob", { pos = H.V(100, 0, 0) }) w:step(150)
	H.startVR(a, H.stance(true, 20)) H.settle(w, 120)
	local env, s = a.env, session(a)
	local function item(name) env.hook.Run("VRMod_OpenQuickMenu") for _, v in ipairs(s.menuItems) do if v.name == name then return v.func end end end
	local function model() local n = 0 for e in pairs(a.csEnts) do if e:IsValid() and env.LocalPlayer():GetModel() == e:GetModel() then n = n + 1 end end return n end
	local none = model()
	eq(item("Cancel calibration"), nil) eq(item("Turn off full body"), nil) eq(item("Turn on full body"), nil)
	item("Calibrate Full-body Tracking")() w:step(2) eq(model(), none + 1) eq(item("Calibrate Full-body Tracking"), nil)
	item("Cancel calibration")() w:step(2) eq(model(), none, "cancelled")
	item("Calibrate Full-body Tracking")() w:step(2) env.hook.Run("PostDrawTranslucentRenderables", false, false) eq(model(), none + 1, "still there")
	local far = H.stance(true, 20) for _, p in pairs(far) do if p.pos then p.pos = p.pos + H.u(70, 0, 0) end end
	s.tracking.hmd.pos = s.tracking.hmd.pos + H.V(70, 0, 0) env.hook.Run("PostDrawTranslucentRenderables", false, false) eq(model(), none, "cancelled by walking away")
	w:step(5) H.calibrate(a) H.settle(w)
	local fbt = function(r) return r.env.vrmod.state.Cache("fbt")[r:ent(a.ed)].active == true end
	eq(fbt(a), true) eq(fbt(b), true)
	item("Turn off full body")() H.settle(w) eq(fbt(a), false) eq(fbt(b), false)
	H.press(a, "boolean_walk", true) H.press(a, "boolean_walk", false) H.settle(w) eq(fbt(a), false, "walking turns it on again")
	w:kill(a.ed) w:step(20) w:spawn(a.ed) H.settle(w) eq(fbt(a), false, "respawning turns it on again") eq(fbt(b), false)
	item("Turn on full body")() H.settle(w) eq(fbt(a), true) eq(fbt(b), true)
	w:kill(a.ed) w:step(20) w:spawn(a.ed) H.settle(w) eq(fbt(a), true, "resumes") eq(fbt(b), true)
end)

test("auto sprint: starts after holding the stick in any direction, also with a worn stick", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a) H.settle(w) a.env.RunConsoleCommand("vrmod_analogwalk", "0") w:step(2)
	local env, now = a.env, 100
	env.RealTime = function() return now end
	local buttons = 0
	local cmd = { GetButtons = function() return buttons end, SetButtons = function(_, b) buttons = b end }
	local stick = session(a).input
	local function sprints(x, y, seconds) stick.vector2_walkdirection = env.Vector(x, y, 0) now = now + seconds buttons = 0
		env.hook.GetTable().CreateMove.vrmod_autosprint(cmd) return buttons == env.IN_SPEED end
	eq(sprints(0, 0.8, 0), false) eq(sprints(0, 0.8, 0.9), false) eq(sprints(0, 0.6, 0.2), true, "jitter below the start limit")
	eq(sprints(0.1, 0.05, 0.1), false, "stops, the stick doesn't return to zero") eq(sprints(0.1, 0.05, 5), false)
	eq(sprints(-0.6, -0.6, 0), false) eq(sprints(-0.6, -0.6, 1.1), true, "diagonal") eq(sprints(0, 0, 0), false)
	eq(sprints(0, 0.6, 5), false, "walking slowly") env.RunConsoleCommand("vrmod_autosprint", "0") w:step(2)
	eq(sprints(0, 1, 0), false) eq(sprints(0, 1, 5), false, "turned off")
end)

test("chat: typing, sending, the log, and an addon that replaces the window", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local env, v = a.env, a.env.vrmod
	local function onKey(k) local kb = v.GetKeyboard() if k == "back" then kb:Backspace() elseif k == "enter" then kb:Enter() else kb:Type(k) end end
	local said = {} local run = env.RunConsoleCommand env.RunConsoleCommand = function(c, ...) if c == "say" then said[#said + 1] = (...) else return run(c, ...) end end
	for i = 1, 70 do env.chat.AddText("message " .. i) end eq(#v.GetChatLog(), 60) eq(v.GetChatLog()[60][1], "message 70")
	v.OpenChat() eq(v.IsChatOpen(), true)
	for _, k in ipairs { "h", "\195\164", "back", "i", ";", " ", "q" } do onKey(k) end onKey("enter") eq(said[1], "hi; q") onKey("enter") eq(#said, 1, "nothing to send")
	ok(v.GetKeyboard(), "stays after sending") onKey(("\195\164"):rep(100)) eq(#v.GetKeyboard():GetText(), 120, "limit in bytes") v.GetKeyboard():Clear()
	v.CloseChat() eq(v.IsChatOpen(), false) w:step(2) eq(v.GetKeyboard(), nil, "closes with the chat")
	local log = {}
	env.hook.Add("VRMod_OpenChat", "t", function() log[#log + 1] = "open" return true end) env.hook.Add("VRMod_CloseChat", "t", function() log[#log + 1] = "close" end)
	v.OpenChat() eq(log[1], "open") eq(env.VRUtilIsMenuOpen("chat"), false) eq(v.IsChatOpen(), true) H.stopVR(a) eq(log[2], "close", "closed when vr ends") eq(#log, 2)
	env.hook.Add("VRMod_ChatMessage", "t", function(parts) return parts[1] == "hidden" end) env.chat.AddText("hidden") eq(v.GetChatLog()[60][1], "message 70")
end)

test("scoreboard: holding the microphone button shows it, a short press switches the microphone", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local env, log = a.env, {}
	env.permissions.IsGranted = function() return true end env.permissions.EnableVoiceChat = function() end
	env.hook.Add("ScoreboardShow", "t", function() log[#log + 1] = "show" end) env.hook.Add("ScoreboardHide", "t", function() log[#log + 1] = "hide" end)
	H.press(a, "boolean_mute", true) w:step(60) eq(log[1], "show") H.press(a, "boolean_mute", false) eq(log[2], "hide") eq(env.vrmod.IsMicrophoneOn(), false, "holding doesn't switch the microphone")
	H.press(a, "boolean_mute", true) H.press(a, "boolean_mute", false) eq(env.vrmod.IsMicrophoneOn(), true) w:step(60) eq(#log, 2)
	H.press(a, "boolean_mute", true) w:step(60) H.stopVR(a) eq(log[4], "hide", "hidden when vr ends")
end)

test("right hand: kill feed, notices and tooltips, settings, and hooks that replace them", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	a.env.RunConsoleCommand("vrmod_hand_notices", "0") H.startVR(a) H.settle(w) a.env.RunConsoleCommand("vrmod_hand_notices", "1") w:step(1)
	local env, got, drawn = a.env, nil, nil
	env.hook.Add("VRMod_DrawHandInfo", "t", function(entries, tip, pos, ang, alpha) got, drawn = entries, { tip = tip, pos = pos, ang = ang, alpha = alpha } return true end)
	env.EyePos = function() return session(a).view.origin end
	local function frame() w:step(1) got, drawn = nil, nil env.hook.Run("PostDrawTranslucentRenderables", false, false) return got and #got or 0 end
	eq(frame(), 0)
	env.hook.Run("AddDeathNotice", "alice", 1, "weapon_pistol", "#npc_zombie", -1, 0) eq(frame(), 1) eq(got[1].kind, "kill") eq(got[1].victim, "npc_zombie")
	env.notification.AddLegacy("Undone Prop", 2, 3) eq(frame(), 2) eq(got[1].text, "Undone Prop", "newest first")
	ok(drawn.pos:Distance(session(a).tracking.pose_righthand.pos) < 10) ok(drawn.alpha > 0)
	w:step(300) eq(frame(), 1, "notice is gone after its time") w:step(400) eq(frame(), 0)
	env.RunConsoleCommand("vrmod_hand_kills", "0") w:step(2) env.hook.Run("AddDeathNotice", "alice", 1, "weapon_pistol", "bob", 1, 0) eq(frame(), 0, "turned off")
	env.AddWorldTip(nil, "a tool", nil, H.V(), nil) frame() eq(drawn and drawn.tip, "a tool") w:step(60) eq(frame(), 0) eq(drawn, nil)
	env.hook.Add("VRMod_HandInfo", "t", function(e) return e.kind == "notice" end) env.notification.AddLegacy("x", 0, 5) eq(frame(), 0, "taken by a hook")
	env.hook.Remove("VRMod_HandInfo", "t") for i = 1, 9 do env.notification.AddLegacy("n" .. i, 0, 50) end eq(frame(), 6)
	env.hook.Remove("VRMod_DrawHandInfo", "t") env.hook.Run("PostDrawTranslucentRenderables", false, false)
	H.stopVR(a) env.hook.Run("PostDrawTranslucentRenderables", false, false)
end)

test("right hand: kills of a kill feed that doesn't run the hook, each one once", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	local env, called, got = a.env, {}, {}
	local function own(name) return function(gm, attacker, _, _, victim, _, extra) called[#called + 1] = name .. " " .. victim .. " " .. tostring(extra) return name end end
	local first = own("first") env.GAMEMODE.AddDeathNotice = first
	H.startVR(a) H.settle(w)
	env.hook.Add("VRMod_HandInfo", "t", function(e) if e.kind == "kill" then got[#got + 1] = e end end)
	local gm, extra = env.GAMEMODE, { victim = 1 }
	eq(gm:AddDeathNotice("alice", 1, "wow", "bob", 1, extra), "first", "the own one still works") eq(#got, 1) eq(got[1].victim, "bob") eq(got[1].extra, extra) eq(called[1], "first bob " .. tostring(extra))
	env.hook.Run("AddDeathNotice", "alice", 1, "wow", "carl", 1, 0) eq(#got, 2, "through the hook: once") eq(called[2], "first carl 0")
	env.hook.Add("AddDeathNotice", "stop", function() return true end) env.hook.Run("AddDeathNotice", "alice", 1, "wow", "dora", 1, 0) env.hook.Remove("AddDeathNotice", "stop") w:step(1)
	local n = #got gm:AddDeathNotice("alice", 1, "wow", "dora", 1) eq(#got, n + 1, "again in another frame")
	-- replaced later, and wrapped by somebody else
	gm.AddDeathNotice = own("second") w:step(2) n = #got eq(gm:AddDeathNotice(nil, 0, "suicide", "eve", 1), "second") eq(#got, n + 1) eq(got[#got].attacker, nil)
	local inner = gm.AddDeathNotice local outer = function(...) return inner(...) end gm.AddDeathNotice = outer w:step(2) n = #got eq(gm:AddDeathNotice("x", 1, "wow", "fay", 1), "second") eq(#got, n + 1, "wrapped twice: once")
	env.RunConsoleCommand("vrmod_hand_kills", "0") w:step(2) gm:AddDeathNotice("x", 1, "wow", "gus", 1) eq(#got, n + 1, "turned off") env.RunConsoleCommand("vrmod_hand_kills", "1") w:step(2)
	H.stopVR(a) w:step(2) eq(gm.AddDeathNotice, outer, "set back") n = #got eq(gm:AddDeathNotice("x", 1, "wow", "hal", 1), "second") eq(#got, n)
end)

test("right hand: progress notices stay until done, and hooks can follow them", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	a.env.RunConsoleCommand("vrmod_hand_notices", "0") H.startVR(a) H.settle(w) a.env.RunConsoleCommand("vrmod_hand_notices", "1") w:step(1)
	local env, got = a.env, {}
	env.EyePos = function() return session(a).view.origin end
	env.hook.Add("VRMod_DrawHandInfo", "t", function(entries) got = entries return true end)
	local function frame() w:step(1) got = {} env.hook.Run("PostDrawTranslucentRenderables", false, false) return got end
	local function find() for _, e in ipairs(frame()) do if e.id == "dl" then return e end end end
	env.notification.AddProgress("dl", "Loading", 0.1) eq(find().progress, 0.1)
	for i = 1, 9 do env.notification.AddLegacy("n" .. i, 0, 50) end
	eq(#frame(), 6) ok(find(), "not pushed out by others") env.notification.AddProgress("dl", "Loading", 0.5) eq(find().progress, 0.5) eq(#frame(), 6)
	env.notification.Kill("dl") w:step(200) eq(find(), nil)
	local seen = {} env.hook.Add("VRMod_HandInfo", "t", function(e) seen[#seen + 1] = e return true end)
	for i = 1, 3 do env.notification.AddProgress("x", "Working", i / 4) end eq(#seen, 1, "one entry for all updates") eq(seen[1].id, "x") eq(seen[1].progress, 0.75) eq(seen[1].done, nil)
	env.notification.Kill("x") eq(seen[1].done, true)
end)

test("right hand: no player names where the gamemode or an addon has its own rules", new, function(t)
	local w = t:world() local a, b = H.players(w, "alice", "bob")
	H.startVR(a) H.settle(w)
	local env, tips = a.env, 0
	local bob for _, p in ipairs(env.player.GetAll()) do if p ~= env.LocalPlayer() then bob = p end end
	env.util.TraceLine = function() return { Entity = bob, Hit = true, HitPos = H.V(), Fraction = 0.5, HitNormal = H.V(0, 0, 1) } end
	env.hook.Add("VRMod_HandInfo", "t", function(e) if e.kind == "tip" then tips = tips + 1 end end)
	local function shown() tips = 0 w:step(60) return tips > 0 end
	eq(shown(), true)
	env.hook.Add("HUDDrawTargetID", "own", function() return false end) eq(shown(), false) env.hook.Remove("HUDDrawTargetID", "own") eq(shown(), true)
	local base = env.GAMEMODE.HUDDrawTargetID env.GAMEMODE.HUDDrawTargetID = function() end eq(shown(), false) env.GAMEMODE.HUDDrawTargetID = base
	env.RunConsoleCommand("vrmod_tooltips", "1") w:step(2) eq(shown(), false)
end)

test("chat: the window of an addon that the player closed is not closed again", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local env, closed, valid = a.env, 0, true
	local panel = { IsValid = function() return valid end, IsVisible = function() return true end }
	env.hook.Add("VRMod_OpenChat", "t", function() return panel end) env.hook.Add("VRMod_CloseChat", "t", function() closed = closed + 1 end)
	env.vrmod.OpenChat() eq(env.vrmod.IsChatOpen() and true, true) valid = false H.stopVR(a) eq(closed, 0)
	valid = true H.startVR(a) H.settle(w) env.vrmod.OpenChat() env.vrmod.CloseChat() eq(closed, 1)
end)

test("physgun: the stick of the same hand moves the object, grip freezes it and lets go", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local env, s = a.env, session(a)
	local sent = {} local E = env.FindMetaTable("Player") E.ConCommand = function(_, c) sent[#sent + 1] = c end
	local function count(c) local n = 0 for _, x in ipairs(sent) do if x == c then n = n + 1 end end return n end
	local wep = { IsValid = function() return true end, GetClass = function() return "weapon_physgun" end }
	local P = env.FindMetaTable("Player") local get = P.GetActiveWeapon P.GetActiveWeapon = function() return wep end
	local hooks, sv = env.hook.GetTable(), w.sv
	local now = 50 env.RealTime = function() return now end
	local buttons, wheel, mouse
	local function cmd(b, n) buttons, wheel, mouse = b, 0, nil hooks.CreateMove.vrmod_physgun({ GetButtons = function() return buttons end, SetButtons = function(_, x) buttons = x end,
		CommandNumber = function() return n or 1 end, SetMouseWheel = function(_, x) wheel = x end, SetMouseX = function(_, x) mouse = x end, SetMouseY = function() end }) end
	local function has(b) return bit.band(buttons, b) ~= 0 end
	local function input(changes) s.changedInputs = changes for k, v in pairs(changes) do s.input[k] = v end for k, v in pairs(changes) do env.hook.Run("VRMod_Input", k, v) end hooks.VRMod_PreRender.vrmod_physgun() end
	local svply for _, p in ipairs(sv.env.player.GetAll()) do svply = p end
	local prop = w:prop(H.V(50, 0, 50))
	local function grab() input { boolean_primaryfire = true } sv.env.hook.Run("OnPhysgunPickup", svply, sv:ent(prop)) for i = 1, 5 do w:step(1) end s.input.boolean_primaryfire = true end
	local felt = {} env.hook.Add("VRMod_GrabFeedback", "t", function(_, kind) felt[#felt + 1] = kind end)
	eq(s.GetPhysgunTarget(), nil) grab() eq(table.concat(felt, " "), "grab") input { boolean_primaryfire = false } eq(table.concat(felt, " "), "grab release") sv.env.hook.Run("PhysgunDrop", svply, sv:ent(prop)) for i = 1, 5 do w:step(1) end eq(#felt, 2) grab() ok(s.GetPhysgunTarget(), "held")
	local function push(x, y) s.input.vector2_smoothturn = env.Vector(x, y, 0) local sum = 0 for i = 1, 60 do cmd(env.IN_ATTACK) sum = sum + wheel end return sum end
	s.menuFocus = "x" eq(push(0, 1), 0, "scrolls the menu") input { boolean_right_pickup = true } ok(s.GetPhysgunTarget(), "grip moves the menu") input { boolean_right_pickup = false } s.menuFocus = false
	ok(push(0, 1) > 5) ok(push(0, -1) < -5) eq(push(0, 0.1), 0, "a worn stick") eq(push(1, 0.5), 0, "turning") ok(push(0, 0.6) < push(0, 1)) push(0, 0) cmd(0, 0) eq(wheel, 0)
	input { boolean_secondaryfire = true } eq(count("+attack2"), 0, "the stick doesn't fire") input { boolean_secondaryfire = false }
	input { boolean_left_pickup = true, boolean_use = true } eq(count("+use"), 1) eq(s.IsPhysgunRotating(), true) s.input.vector2_walkdirection = env.Vector(1, 0, 0) cmd(env.IN_ATTACK) eq(mouse, 50, "turns it")
	input { boolean_left_pickup = false, boolean_use = false } eq(count("-use"), 1) ok(s.GetPhysgunTarget())
	input { boolean_right_pickup = true, boolean_use = true } eq(count("+use"), 1, "grip only freezes") cmd(env.IN_ATTACK) ok(has(env.IN_ATTACK) and has(env.IN_ATTACK2), "freezes")
	now = now + 0.2 cmd(env.IN_ATTACK) eq(has(env.IN_ATTACK), false, "lets go") eq(has(env.IN_ATTACK2), false) eq(s.GetPhysgunTarget(), nil)
	input { boolean_right_pickup = false, boolean_use = false } cmd(env.IN_ATTACK) eq(has(env.IN_ATTACK), false, "until the trigger is up")
	input { boolean_primaryfire = false } cmd(env.IN_ATTACK) eq(has(env.IN_ATTACK), true, "works again") input { boolean_use = true } eq(count("+use"), 2) input { boolean_use = false }
	grab() ok(s.GetPhysgunTarget()) sv.env.hook.Run("PhysgunDrop", svply, sv:ent(prop)) for i = 1, 5 do w:step(1) end s.input.boolean_primaryfire = true eq(s.GetPhysgunTarget(), nil, "dropped")
	grab() input { boolean_use = true } cmd(env.IN_ATTACK) ok(has(env.IN_ATTACK2), "controllers with only use on the grip") P.GetActiveWeapon = get
end)

test("object menu: for everything that has one, with every weapon but the gravity gun, and a hook", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local env, s, class, hit, opened, x = a.env, session(a), "gmod_tool", true, nil, nil
	local player = false local thing = { IsValid = function() return true end, IsPlayer = function() return player end, Nick = function() return "bob" end }
	local has = true
	env.properties = { List = { broken = { Filter = function() error("x") end }, nothing = {}, good = { Filter = function(self, e, ply) return has and e == thing and ply == env.LocalPlayer() end } },
		GetHovered = function() if hit then return thing, "trace" end end, OpenEntityMenu = function(e, tr) opened = e == thing and tr x = env.gui.MouseX() end }
	local P = env.FindMetaTable("Player") local get = P.GetActiveWeapon P.GetActiveWeapon = function() return { IsValid = function() return class ~= nil end, GetClass = function() return class end } end
	local item = s.quickMenuItems.vrmod_object
	eq(item.visible(), true) eq(item.title(), "Object menu") item.func() eq(opened, "trace") eq(x, 560)
	class = "weapon_pistol" eq(item.visible(), true, "any weapon") class = nil eq(item.visible(), true, "no weapon") player = true eq(item.visible(), true) eq(item.title(), "bob") player = false
	has = false eq(item.visible(), false, "an empty menu") env.hook.Add("VRMod_ObjectMenu", "t", function() return true end) eq(item.visible(), true) env.hook.Remove("VRMod_ObjectMenu", "t") has = true
	class = "weapon_physcannon" eq(item.visible(), false, "not the gravity gun") class = "weapon_physgun" eq(item.visible(), true) env.hook.Add("VRMod_ObjectMenu", "t", function() return false end) eq(item.visible(), false) env.hook.Remove("VRMod_ObjectMenu", "t")
	hit = false eq(item.visible() or false, false) P.GetActiveWeapon = get
end)

test("double tap: menu button gives the last weapon or the hook, mute opens the chat", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local env, open, v = a.env, a.env.VRUtilIsMenuOpen, a.env.vrmod
	local function tap(b) H.press(a, b, true) H.press(a, b, false) end
	local function weapon(n) return { n = n, IsValid = function() return true end, GetOwner = function() return env.LocalPlayer() end, GetClass = function() return n end } end
	local pistol, crowbar = weapon("pistol"), weapon("crowbar") local active, chosen = pistol, nil
	local P = env.FindMetaTable("Player") local get = P.GetActiveWeapon P.GetActiveWeapon = function() return active end env.input.SelectWeapon = function(x) chosen = x.n end
	local update = env.hook.GetTable().VRMod_PreRender.vrmod_menu_button update() active = crowbar update()
	tap("boolean_spawnmenu") eq(open("mainmenu"), true) tap("boolean_spawnmenu") eq(open("mainmenu"), false, "closed again") eq(chosen, "pistol")
	tap("boolean_spawnmenu") eq(open("mainmenu"), true, "the third is a single one") w:step(60) tap("boolean_spawnmenu") eq(open("mainmenu"), false)
	w:step(60) local ran = 0 chosen = nil env.hook.Add("VRMod_MenuDoubleTap", "t", function() ran = ran + 1 return true end) tap("boolean_spawnmenu") tap("boolean_spawnmenu") eq(ran, 1) eq(chosen, nil) eq(open("mainmenu"), false)
	env.hook.Remove("VRMod_MenuDoubleTap", "t") env.RunConsoleCommand("vrmod_menu_doubletap", "0") w:step(60) tap("boolean_spawnmenu") tap("boolean_spawnmenu") eq(chosen, nil) eq(open("mainmenu"), false) P.GetActiveWeapon = get
	env.permissions.IsGranted = function() return true end env.permissions.EnableVoiceChat = function() end
	tap("boolean_mute") eq(v.IsMicrophoneOn(), true) tap("boolean_mute") eq(v.IsMicrophoneOn(), false, "as it was before") eq(v.IsChatOpen(), true) w:step(60) tap("boolean_mute") tap("boolean_mute") eq(v.IsChatOpen(), false) w:step(60)
	env.hook.Add("VRMod_MicrophoneDoubleTap", "t", function() ran = ran + 1 return true end) tap("boolean_mute") tap("boolean_mute") eq(ran, 2) eq(v.IsChatOpen(), false)
end)

test("quick menu: hooks change, hide and replace items, the custom place", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local env, s, v, hook, items = a.env, session(a), a.env.vrmod, a.env.hook, nil
	hook.Add("VRMod_BuildQuickMenu", "t", function(i) items = i end)
	local function build() s.QuickMenuOpen() s.QuickMenuClose(false) return items end
	eq(build().back.id, "vrmod_custom") eq(items.back.title, "Weapons", "the default")
	hook.Add("VRMod_QuickMenuCustom", "t", function(c) c.mine = { title = "Mine" } end) env.RunConsoleCommand("vrmod_quickmenu_custom", "mine") w:step(2) eq(build().back.title, "Mine")
	env.RunConsoleCommand("vrmod_quickmenu_custom", "flashlight") w:step(2) eq(build().back.title, "Flashlight")
	v.AddQuickMenuItem("none", function() end) v.AddQuickMenuItem("broken", { visible = function() error("x") end }) env.ErrorNoHalt = function() end eq(build().up.id, "vrmod_spawnmenu") v.RemoveQuickMenuItem("none") v.RemoveQuickMenuItem("broken")
	hook.Add("VRMod_QuickMenuItem", "t", function(id) if id == "vrmod_noclip" then return false end if id == "vrmod_undo" then return { title = "X" } end end)
	eq(build().down, nil) eq(items.left.title, "X") eq(s.quickMenuItems.vrmod_undo.title, "Undo", "the original stays") hook.Remove("VRMod_QuickMenuItem", "t")
	for i = 1, 6 do v.AddQuickMenuItem("full" .. i, { title = "full" }) end build() for d, i in pairs(items) do ok(i.id ~= "vrmod_custom", "gives its place away") end for i = 1, 6 do v.RemoveQuickMenuItem("full" .. i) end
	local ran, chosen = 0, nil s.quickMenuItems.vrmod_undo.func = function() ran = ran + 1 end
	local hand = s.tracking.pose_righthand local pos = hand.pos
	local function choose() s.QuickMenuOpen() hand.pos = pos + env.LocalToWorld(env.Vector(0, 3, 0), env.Angle(), env.Vector(), hand.ang) hook.GetTable().VRMod_PreRender.vrmod_quick_menu() s.QuickMenuClose(true) hand.pos = pos end
	choose() eq(ran, 1) hook.Add("VRMod_QuickMenuChosen", "t", function(id, _, d) chosen = id .. d return true end) choose() eq(ran, 1) eq(chosen, "vrmod_undoleft")
end)

test("quick menu: favourite weapons behind an item, the last weapon, choosing them", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a) H.settle(w) a.env.RunConsoleCommand("vrmod_weapon_slots", "0") w:step(2)
	local env, s, hook = a.env, session(a), a.env.hook
	local sp = w.sv:ent(a.ed) for _, c in ipairs { "gmod_tool", "weapon_physgun", "weapon_pistol", "weapon_physcannon", "weapon_smg1" } do sp:Give(c) end w:step(3)
	local picked env.input.SelectWeapon = function(x) picked = x:GetClass() a.ed.active = H.W.D[x].ed end
	local now = env.RealTime() env.RealTime = function() return now end
	local hand = s.tracking.pose_righthand local pos = hand.pos
	local function move(x, y, z) hand.pos = hand.pos + env.LocalToWorld(env.Vector(x, y, z), env.Angle(), env.Vector(), hand.ang) hook.GetTable().VRMod_PreRender.vrmod_quick_menu() end
	local sub hook.Add("VRMod_BuildQuickSubMenu", "t", function(id, items) sub = id == "vrmod_custom" and items end)
	local function open() sub = nil hand.pos = pos s.QuickMenuOpen() move(-4, 0, 0) now = now + 0.5 move(0, 0, 0) end
	local function choose(x, y, z) picked = nil open() move(x, y, z) s.QuickMenuClose(true) return picked end
	hook.GetTable().VRMod_PreRender.vrmod_menu_button()
	eq(choose(0, 4, 0), "gmod_tool") hook.GetTable().VRMod_PreRender.vrmod_menu_button() eq(choose(0, -4, 0), "weapon_physgun") hook.GetTable().VRMod_PreRender.vrmod_menu_button()
	open() eq(sub.forward.id, "last") s.QuickMenuClose(true) eq(env.VRUtilIsMenuOpen("weaponmenu"), false, "the middle cancels")
	eq(choose(4, 0, 0), "gmod_tool", "the last one") hook.GetTable().VRMod_PreRender.vrmod_menu_button() eq(choose(4, 0, 0), "weapon_physgun", "and back")
	eq(choose(0, 0, 4), "weapon_vrmod_empty") eq(choose(0, 0, -4), "weapon_pistol") eq(choose(-4, 0, 0), "weapon_physcannon")
	hand.pos = pos s.QuickMenuOpen() move(-4, 0, 0) s.QuickMenuClose(true) eq(env.VRUtilIsMenuOpen("weaponmenu"), true, "let go at once: all weapons") s.WeaponMenuCancel()
	env.RunConsoleCommand("vrmod_favourite_weapons", "weapon_smg1 - weapon_nothing") w:step(2) open() eq(sub.up.id, "weapon_smg1") eq(sub.right, nil) eq(sub.left, nil, "not owned") eq(sub.down, nil) s.QuickMenuClose(false)
	env.RunConsoleCommand("vrmod_favourite_weapons", "weapon_nothing/weapon_smg1/weapon_pistol") w:step(2) open() eq(sub.up.id, "weapon_smg1", "the second choice") s.QuickMenuClose(false) env.RunConsoleCommand("vrmod_favourite_weapons", "weapon_smg1 - weapon_nothing") w:step(2)
	s.GetPreviousWeapon = function() end env.RunConsoleCommand("vrmod_favourite_weapons", "last/weapon_smg1 last") w:step(2) open() eq(sub.up.id, "weapon_smg1", "no last weapon") eq(sub.right.id, "all") s.QuickMenuClose(false) env.RunConsoleCommand("vrmod_favourite_weapons", "weapon_smg1 - weapon_nothing") w:step(2)
	env.vrmod.AddQuickMenuItem("nothing", { title = "x", direction = "forward", order = 1, items = function() end }) hand.pos = pos s.QuickMenuOpen() move(4, 0, 0) now = now + 0.5 move(0, 0, 0) move(0, 0, 0) eq(s.IsQuickMenuOpen(), true, "nothing behind it") s.QuickMenuClose(false) env.vrmod.RemoveQuickMenuItem("nothing")
	hook.Add("VRMod_FavouriteWeapons", "t", function(l) l.down = "weapon_pistol" end) open() eq(sub.down.id, "weapon_pistol") s.QuickMenuClose(false) hook.Remove("VRMod_FavouriteWeapons", "t")
	hook.Run("VRMod_BuildMenu") local m = s.menuPageItems m.vrmod_favourite_back.func() eq(m.vrmod_favourite_back.state(), true) m.vrmod_favourite_weapon_weapon_pistol.func()
	eq(env.GetConVar("vrmod_favourite_weapons"):GetString(), "weapon_smg1 - weapon_nothing - - weapon_pistol") eq(m.vrmod_favourite_back.title(), "Back: Pistol") m.vrmod_favourite_choice_2.func() eq(m.vrmod_favourite_weapon_.state(), true) m.vrmod_favourite_weapon_gmod_tool.func() eq(m.vrmod_favourite_back.title(), "Back: Pistol / Tool gun")
	m.vrmod_favourite_choice_1.func() m.vrmod_favourite_weapon_.func() eq(m.vrmod_favourite_back.title(), "Back: Tool gun", "the second moves up") m.vrmod_favourite_weapon_.func() eq(m.vrmod_favourite_back.title(), "Back: nothing")
	hook.Remove("VRMod_BuildQuickSubMenu", "t") hook.Add("VRMod_BuildQuickSubMenu", "t", function() error("x") end) env.ErrorNoHalt = function() end open() eq(s.IsQuickMenuOpen(), true, "a broken hook doesn't close it") s.QuickMenuClose(false)
end)

test("teleport: others see the beam, hooks and noclip decide, limits stay", new, function(t)
	local w = t:world() local a, b = H.players(w, "alice", "bob")
	H.startVR(a) H.settle(w)
	local env, sv = a.env, w.sv.env
	local svply for _, p in ipairs(sv.player.GetAll()) do if p:Nick() == "alice" then svply = p end end ok(svply)
	local s, seen, noclip, moved = session(a), {}, true, nil
	local clock = 0 sv.SysTime = function() clock = clock + 2 return clock end -- no limit per second here
	sv.hook.Add("PlayerNoClip", "t", function() if not noclip then return false end end) sv.hook.Add("VRMod_Teleported", "t", function(_, _, to, kind) moved = kind end)
	b.env.hook.Add("VRMod_TeleportAim", "t", function(p, on, allowed) seen[#seen + 1] = p:Nick() .. " " .. tostring(on) .. " " .. tostring(allowed) end)
	for _, c in ipairs { a, b } do c.env.util.TraceLine = function(x) local hit = x.endpos.z < 0 return { Hit = hit, HitPos = c.env.Vector(x.endpos.x, x.endpos.y, 0), HitNormal = c.env.Vector(0, 0, 1) } end end
	local drawn = {} for _, c in ipairs { a, b } do c.env.hook.Add("VRMod_DrawTeleport", "t", function(p, points, hit, _, allowed) drawn[c] = { p:Nick(), #points, hit, allowed } return true end) end
	local ents = {} for _, c in ipairs { a, b } do local make = c.env.ClientsideModel c.env.ClientsideModel = function(...) local e = make(...) ents[c] = e return e end end
	local function aim() moved = nil H.press(a, "boolean_chat", true) for i = 1, 8 do w:step(1) end end
	local function release() H.press(a, "boolean_chat", false) for i = 1, 8 do w:step(1) end return moved end
	aim() eq(seen[1], "alice true true") ok(ents[b], "bob has a beam") ents[a].RenderOverride(ents[a]) ents[b].RenderOverride(ents[b]) eq(drawn[a][4], true) eq(drawn[b][1], "alice") eq(drawn[b][4], true) eq(drawn[b][2], 17) ok(drawn[a][3]:Distance(drawn[b][3]) < 30, "the same place")
	eq(release(), "beam") eq(seen[2], "alice false false")
	noclip = false aim() eq(seen[3], "alice true false") eq(release(), nil, "no noclip, no teleport")
	sv.hook.Add("CanPlayerTeleport", "t", function() return true end) aim() eq(release(), "beam", "the hook decides first")
	local far = sv.Vector(9000, 0, 0) eq(sv.vrmod.CanTeleport(svply, far), false, "limits stay") eq(sv.vrmod.Teleport(svply, far), false)
	sv.hook.Add("VRMod_CanTeleport", "t", function() return false end) eq(sv.vrmod.CanTeleport(svply, svply:GetPos()), false, "a no wins") sv.hook.Remove("CanPlayerTeleport", "t") sv.hook.Add("VRMod_CanTeleport", "t", function() return true end) eq(sv.vrmod.CanTeleport(svply, svply:GetPos()), false, "the old hook gives no permission") sv.hook.Remove("VRMod_CanTeleport", "t")
	eq(sv.vrmod.CanTeleport(svply, svply:GetPos(), "ladder"), true, "ladders don't need noclip")
	sv.util.TraceLine = function(x) local hit = x.endpos.z < 0 return { Hit = hit, HitPos = sv.Vector(x.endpos.x, x.endpos.y, 0), HitNormal = sv.Vector(0, 0, 1) } end
	local pad = false sv.hook.Add("CanPlayerTeleport", "t", function(_, pos) return pad end) seen = {} aim() eq(seen[1], "alice true false") pad = true for i = 1, 20 do w:step(1) end eq(seen[2], "alice true true", "asked for the place the hand points at") ents[b].RenderOverride(ents[b]) eq(drawn[b][4], true) eq(release(), "beam") sv.hook.Remove("CanPlayerTeleport", "t")
	noclip = true env.hook.Add("CanPlayerTeleport", "t", function() return false end) aim() eq(release(), nil, "red on the client") env.hook.Remove("CanPlayerTeleport", "t")
	aim() local n = #seen H.stopVR(a) for i = 1, 8 do w:step(1) end eq(seen[n + 1], "alice false false", "gone after leaving vr")
end)

test("voice bubble: off by default, level only with loopback, own voice is silent meanwhile", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	local env = a.env local loop, volume, scale = false, 0.3, 1
	local get = env.GetConVar env.GetConVar = function(n) if n == "voice_loopback" then return { GetBool = function() return loop end } end return get(n) end
	local P = env.FindMetaTable("Player") P.VoiceVolume = function() return volume end P.SetVoiceVolumeScale = function(_, x) scale = x end
	env.permissions.IsGranted = function() return true end env.permissions.EnableVoiceChat = function() end
	H.startVR(a) H.settle(w) env.vrmod.SetMicrophone(true)
	local s, drawn = session(a), {} env.hook.Add("VRMod_DrawVoiceBubble", "t", function(_, level, _, _, view) drawn[#drawn + 1] = { level, view } return true end)
	local function frame(mirror) drawn = {} env.EyePos = function() return mirror and env.Vector(9, 9, 9) or s.view.origin end for i = 1, 30 do env.hook.GetTable().VRMod_PreRender.vrmod_voice_bubble() end env.hook.GetTable().PostDrawTranslucentRenderables.vrmod_voice_bubble(false, false) return drawn[1] end
	eq(frame(), nil) env.RunConsoleCommand("vrmod_voicebubble", "1") w:step(2)
	eq(frame(), nil, "level not known, not in view all the time") eq(scale, 1) eq(frame(true)[1], nil) eq(frame(true)[2], false)
	loop = true ok(frame()[1] > 0.3) eq(frame()[2], true) eq(scale, 0) volume = 0 frame() frame() frame() eq(frame(), nil, "silent, no bubble") env.vrmod.SetMicrophone(false) frame() eq(scale, 1)
	-- the module sets the loopback while the microphone is on
	local calls = {} loop = false env.VRMOD_SetVoiceLoopback = function(on) local old = loop loop = on calls[#calls + 1] = tostring(on) return old end
	env.vrmod.SetMicrophone(true) volume = 0.3 ok(frame()[1] > 0.3) env.vrmod.SetMicrophone(false) frame() eq(loop, false) eq(table.concat(calls, " "), "true false", "once each")
	env.vrmod.SetMicrophone(true) frame() eq(loop, true) H.stopVR(a) eq(loop, false, "leaving vr sets it back") H.startVR(a) H.settle(w) calls = {} loop = true env.vrmod.SetMicrophone(true) frame() env.vrmod.SetMicrophone(false) frame() eq(#calls, 0, "the player's own choice stays")
end)

local function field(env, text) -- a text field like in the game: the first # is removed, the caret counts characters
	local p = env.vgui.Create("TextEntry")
	local s = { text = text or "", caret = 0, changed = 0, entered = 0, left = 0, enabled = true, visible = true }
	local function def(k, f) rawset(p, k, f) end
	def("GetClassName", function() return "TextEntry" end) def("GetText", function() return s.text end) def("SetText", function(_, x) s.text = x:gsub("^#", "") s.caret = 0 end)
	def("GetCaretPos", function() return s.caret end) def("SetCaretPos", function(_, x) s.caret = x end) def("OnTextChanged", function() s.changed = s.changed + 1 end)
	def("GetSelectedTextRange", function() if s.sel then return s.sel[1], s.sel[2] end return 0, 0 end) def("SelectNone", function() s.sel = nil end) def("GetMaximumCharCount", function() return s.max or -1 end)
	def("AllowInput", function(_, c) return s.numeric and not c:find("%d") or nil end) def("OnKeyCodeTyped", function(_, k) s.entered = s.entered + (k == env.KEY_ENTER and 1 or 0) if s.onEnter then s.onEnter() end end)
	def("IsMultiline", function() return s.multi or false end) def("IsEnabled", function() return s.enabled end) def("IsVisible", function() return s.visible end) def("GetParent", function() return nil end) def("OnLoseFocus", function() s.left = s.left + 1 end)
	return p, s
end

test("keyboard: opens for text fields, edits at the caret, enter, and closes with the field", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	local env, v = a.env, a.env.vrmod env.KEY_ENTER = 64
	local p, f = field(env, "ab") local function click(x) env.hook.Run("OnTextEntryGetFocus", x or p) return v.GetKeyboard() end
	eq(click(), nil, "not outside of vr") H.startVR(a) H.settle(w)
	local kb = click() ok(kb) ok(env.VRUtilIsMenuOpen("keyboard")) eq(kb.version, 1) eq(kb.branch, "metastruct") eq(kb.entry, p) ok(kb.addonVersion)
	f.caret = 1 kb:Type("\195\164x") eq(f.text, "a\195\164xb") eq(f.caret, 3) kb:Backspace() kb:Backspace() eq(f.text, "ab") eq(f.caret, 1) ok(f.changed >= 3, "the field notices")
	kb:MoveCaret(-5) eq(f.caret, 0) kb:Backspace() eq(f.text, "ab") kb:Type("#") eq(f.text, "#ab", "# at the start") f.sel = { 0, 3 } kb:Type("z") eq(f.text, "z", "replaces the selection") kb:Type("yx") f.sel = { 1, 3 } kb:Backspace() eq(f.text, "z")
	f.max = 3 kb:Type("12345") eq(f.text, "z12") f.max = nil f.numeric = true kb:Clear() kb:Type("1a2") eq(f.text, "12") f.numeric = false
	kb:Press(kb:FindKey("shift")) kb:Press(kb:FindKey("q")) kb:Press(kb:FindKey("q")) eq(f.text, "12Qq", "shift for one key") kb:Press(kb:FindKey("shift")) kb:Press(kb:FindKey("shift")) kb:Press(kb:FindKey("q")) kb:Press(kb:FindKey("q")) eq(f.text, "12QqQQ") kb:Press(kb:FindKey("shift")) eq(kb.shift, false)
	kb:Press(kb:FindKey("symbols")) kb:Press(kb:FindKey("@")) eq(f.text, "12QqQQ@") kb:Press(kb:FindKey("symbols")) kb:Press(kb:FindKey("language")) eq(kb.layout, "us") ok(kb:FindKey("[")) kb:Press(kb:FindKey("language")) eq(kb.layout, "nordic")
	local other, g = field(env) f.onEnter = function() env.hook.Run("OnTextEntryGetFocus", other) end kb:Press(kb:FindKey("enter")) eq(f.entered, 1) eq(v.GetKeyboard(), nil, "enter closes it, the next field doesn't open it") eq(f.left, 1, "saved") eq(env.VRUtilIsMenuOpen("keyboard"), false)
	kb = click() eq(click(other), kb, "the same keyboard") eq(f.left, 2) eq(kb.entry, other) kb:Type("hi") eq(g.text, "hi") g.multi = true click() click(other) v.GetKeyboard():Enter() eq(g.text, "hi\n", "a new line") ok(v.GetKeyboard())
	g.visible = false w:step(2) eq(v.GetKeyboard(), nil, "closes with the field") g.enabled = false g.visible = true eq(click(other), nil, "disabled field")
	env.RunConsoleCommand("vrmod_keyboard", "0") w:step(2) eq(click(), nil, "turned off") env.RunConsoleCommand("vrmod_keyboard", "1") w:step(2)
	ok(click()) env.VRUtilMenuClose("keyboard") eq(v.GetKeyboard(), nil) ok(click()) H.stopVR(a) eq(v.GetKeyboard(), nil)
end)

test("keyboard: hooks add keys, swallow them, refuse fields and replace the window", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local env, v, hook, log = a.env, a.env.vrmod, a.env.hook, {}
	local p, f = field(env) local function click() hook.Run("OnTextEntryGetFocus", p) return v.GetKeyboard() end
	hook.Add("VRMod_KeyboardWanted", "t", function() return false end) eq(click(), nil) hook.Remove("VRMod_KeyboardWanted", "t")
	hook.Add("VRMod_KeyboardLayout", "t", function(kb, rows) table.insert(rows[#rows], { id = "smile", text = ":-)" }) table.insert(rows, { { id = "clear", func = function(k) k:Clear() end } }) end)
	hook.Add("VRMod_KeyboardBuilt", "t", function(kb) log[#log + 1] = kb:FindKey("smile").panel and "built" end)
	local kb = click() eq(log[1], "built") kb:Press(kb:FindKey("smile")) eq(f.text, ":-)") kb:SetSymbols(true) kb:Press(kb:FindKey("clear")) eq(f.text, "")
	hook.Add("VRMod_KeyboardKey", "t", function(_, key) return key.id == "1" end) kb:Press(kb:FindKey("1")) kb:Press(kb:FindKey("2")) eq(f.text, "2") kb:Close()
	hook.Add("VRMod_KeyboardOpen", "t", function() log[#log + 1] = "open" return true end) hook.Add("VRMod_KeyboardClose", "t", function() log[#log + 1] = "close" end)
	kb = click() eq(log[#log], "open") eq(kb.replaced, true) eq(env.VRUtilIsMenuOpen("keyboard"), false) kb:Type("x") kb:SetLayout("us") kb:SetSymbols(true) f.visible = false w:step(2) eq(log[#log], "close") eq(v.GetKeyboard(), nil)
end)

test("menu: the weapon button is a right click while pointing at a menu", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a) H.settle(w) a.env.RunConsoleCommand("vrmod_weapon_slots", "0") w:step(2)
	local env, s, log = a.env, session(a), {}
	env.gui.InternalMousePressed = function(b) log[#log + 1] = b end env.gui.InternalMouseReleased = function(b) log[#log + 1] = -b end
	env.VRUtilMenuOpen("t", 100, 100, nil, 4, H.V(), H.A(), 1, true)
	local function input(down) s.input.boolean_changeweapon = down env.hook.Run("VRMod_Input", "boolean_changeweapon", down) end
	s.menuFocus, s.menuCursorX, s.menuCursorY = "t", 3, 4 input(true) s.menuFocus = false input(false) eq(log[1], env.MOUSE_RIGHT) eq(log[2], -env.MOUSE_RIGHT) eq(env.VRUtilIsMenuOpen("weaponmenu"), false)
	input(true) eq(env.VRUtilIsMenuOpen("weaponmenu"), true, "the weapon menu otherwise") eq(#log, 2)
end)

test("keyboard: counts as focus, saves when something else is clicked, survives hooks that close or reopen it", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local env, v, hook = a.env, a.env.vrmod, a.env.hook
	local p, f = field(env, "100") local function click() hook.Run("OnTextEntryGetFocus", p) return v.GetKeyboard() end
	local during rawset(p, "OnTextChanged", function() during = env.vgui.GetKeyboardFocus() == p end)
	local kb = click() kb:Type("1") eq(during, true) f.sel = { 0, 4 } f.numeric = true kb:Type("a") eq(f.text, "1100", "a refused character keeps the selection")
	hook.Run("VGUIMousePressed", kb.panel, env.MOUSE_LEFT) hook.Run("VGUIMousePressed", p, env.MOUSE_LEFT) ok(v.GetKeyboard(), "clicks on the keys and the field") eq(f.left, 0)
	hook.Run("VGUIMousePressed", env.vgui.Create("DButton"), env.MOUSE_LEFT) eq(v.GetKeyboard(), nil) eq(f.left, 1) ok(env.vgui.GetKeyboardFocus() ~= p)
	hook.Add("VRMod_KeyboardBuilt", "t", function(k) k:Close() end) eq(click(), nil) eq(env.VRUtilIsMenuOpen("keyboard"), false) hook.Remove("VRMod_KeyboardBuilt", "t")
	click() local once hook.Add("VRMod_KeyboardClose", "t", function() if not once then once = true click() end end) env.VRUtilMenuClose("keyboard") ok(v.GetKeyboard()) eq(env.VRUtilIsMenuOpen("keyboard"), true) w:step(3) ok(v.GetKeyboard()) v.CloseKeyboard() eq(env.VRUtilIsMenuOpen("keyboard"), false)
end)

test("menu: on controllers where the trigger is also the pickup, the grip moves menus", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local env, s, moved = a.env, session(a), 0
	env.hook.Add("VRMod_MenuMoved", "t", function() moved = moved + 1 end)
	env.VRUtilMenuOpen("t", 100, 100, nil, 4, H.V(20, 0, 60), H.A(0, -90, 90), 0.1, true)
	local function input(down, ...) s.changedInputs = {} local both = select("#", ...) > 1 if down and (...) ~= "boolean_use" then s.gripIsTrigger = both end for _, k in ipairs({ ... }) do s.input[k] = down s.changedInputs[k] = down end for _, k in ipairs({ ... }) do env.hook.Run("VRMod_Input", k, down) end end
	local function hold(...) s.menuFocus = "t" input(true, ...) env.hook.Run("VRMod_PreRender") s.menuFocus = "t" input(false, ...) end
	hold("boolean_right_pickup") eq(moved, 1) hold("boolean_use") eq(moved, 1) hold("boolean_primaryfire", "boolean_right_pickup") eq(moved, 1, "the trigger only clicks") hold("boolean_use") eq(moved, 2) hold("boolean_right_pickup") eq(moved, 3)
end)

test("input: buttons are let go even if the runtime doesn't say that they changed", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local env, log = a.env, {}
	env.hook.Add("VRMod_Input", "t", function(k, v) log[#log + 1] = k .. " " .. tostring(v) end)
	a.vr.input.boolean_use = true w:step(3) eq(#log, 1) eq(log[1], "boolean_use true") a.vr.input.boolean_use = false w:step(3) eq(#log, 2) eq(log[2], "boolean_use false")
	a.vr.changed = { boolean_use = false } w:step(2) eq(#log, 2, "nothing really changed") a.vr.changed = {}
	local s = session(a) H.press(a, "boolean_spawnmenu", true) w:step(5) eq(#log, 3) eq(log[3], "boolean_spawnmenu true", "in both action sets") eq(s.input.boolean_spawnmenu, true) H.press(a, "boolean_spawnmenu", false) w:step(5) eq(#log, 4) eq(s.input.boolean_spawnmenu, false)
	a.vr.changed = { boolean_mute = true } a.vr.input.boolean_mute = true w:step(1) a.vr.changed = {} w:step(2) eq(#log, 5) a.vr.input.boolean_mute = false w:step(2) eq(#log, 6, "held while the action set changes")
end)

test("physgun: the walking stick walks while something is held, and only turns it with the grip of the other hand", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local env, s = a.env, session(a)
	local target = true s.GetPhysgunTarget = function() return target or nil end
	local physgun, mouse, buttons = env.hook.GetTable().CreateMove.vrmod_physgun
	local function cmd() buttons, mouse = bit.bor(env.IN_USE, env.IN_ATTACK), nil physgun({ GetButtons = function() return buttons end, SetButtons = function(_, x) buttons = x end, CommandNumber = function() return 0 end, SetMouseX = function(_, x) mouse = x end, SetMouseY = function() end }) return bit.band(buttons, env.IN_USE) ~= 0 end
	s.input.vector2_walkdirection = env.Vector(1, 0, 0)
	s.input.boolean_use = false eq(cmd(), false, "a stuck use doesn't reach the game") eq(mouse, nil)
	s.input.boolean_use, s.input.boolean_right_pickup = true, true eq(cmd(), false, "same hand") eq(mouse, nil) eq(s.IsPhysgunRotating(), false)
	s.input.boolean_left_pickup = true eq(cmd(), true) eq(mouse, 50) eq(s.IsPhysgunRotating(), true) s.input.boolean_right_pickup = false eq(cmd(), true)
	s.input.boolean_left_pickup = false s.input.boolean_right_pickup = true s.gripIsTrigger = true eq(s.IsPhysgunRotating(), true, "grip is only use there") s.gripIsTrigger = false
	eq(cmd(), false) target = false eq(cmd(), false, "not a new press after dropping it") s.input.boolean_use = false eq(cmd(), true) s.input.boolean_use = true eq(cmd(), true, "use works when nothing is held")
end)

test("left hand: chat follows the hand, shows older messages when looked at, settings and hooks", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local env, s, got = a.env, session(a), nil
	env.EyePos = function() return s.view.origin end
	local function frame(n) w:step(n or 30) got = nil env.hook.Run("PostDrawTranslucentRenderables", false, false) return got and #got.messages or 0 end
	env.hook.Add("VRMod_DrawHandChat", "t", function(view) got = view return true end)
	local function look(on) s.GetHandPanel = function(hand) return hand.pos + env.Vector(0, 0, 5), env.Angle(), on end end look(false)
	for i = #env.vrmod.GetChatLog(), 1, -1 do env.vrmod.GetChatLog()[i] = nil end eq(frame(), 0, "nothing without messages")
	env.chat.AddText(env.LocalPlayer(), env.Color(255, 255, 255), ": hello") eq(frame(), 1) ok(got.messages[1].player == env.LocalPlayer()) ok(got.messages[1].color) ok(got.pos:Distance(s.tracking.pose_lefthand.pos) < 10) ok(got.alpha > 0.9, "new is bright")
	for i = 1, 11 do env.chat.AddText("m" .. i) end eq(frame(), 4, "not everything at once") eq(got.messages[1][1], "m11", "newest first")
	look(true) eq(frame(60), 8, "older ones when looking") eq(got.looking, true) look(false) eq(frame(120), 4) ok(got.alpha < 0.5, "dim") w:step(900) eq(frame(), 0, "gone after a while")
	look(true) eq(frame(60), 8) env.RunConsoleCommand("vrmod_hand_chat", "1") w:step(2) eq(frame(120), 0, "only new ones") env.chat.AddText("x") eq(frame(), 1) env.RunConsoleCommand("vrmod_hand_chat", "0") w:step(2) eq(frame(), 0) env.RunConsoleCommand("vrmod_hand_chat", "2") w:step(2)
	env.hook.Add("VRMod_HandChatLayout", "t", function(view) while #view.messages > 2 do table.remove(view.messages) end end) eq(frame(60), 2, "changed by a hook") env.hook.Add("VRMod_HandChatLayout", "t", function() return false end) eq(frame(), 0) env.hook.Remove("VRMod_HandChatLayout", "t")
	env.hook.Add("VRMod_ChatMessage", "t", function() return true end) env.chat.AddText("secret") frame() eq(got.messages[1][1], "x", "kept out") env.hook.Remove("VRMod_ChatMessage", "t")
	env.hook.Add("VRMod_HandChatLayout", "t", function(view) view.alpha = view.alpha * 0.5 end) env.chat.AddText("y") frame(60) ok(got.alpha > 0.45, "a relative change doesn't add up") env.hook.Remove("VRMod_HandChatLayout", "t")
	env.hook.Add("VRMod_HandChatMessage", "t", function(m) return m[1] ~= "no" end) env.chat.AddText("yes") for i = 1, 9 do env.chat.AddText("no") end frame() eq(got.messages[1][1], "yes", "left out ones don't count") env.hook.Remove("VRMod_HandChatMessage", "t")
	local tall env.hook.Add("VRMod_DrawHandChat", "t", function(view) got = view view.height = 100 return true end) local panel = s.GetHandPanel s.GetHandPanel = function(hand, height, ...) tall = height return panel(hand, height, ...) end
	frame() ok(math.abs(tall - 100 * got.scale) < 0.001, "height of a replacement") env.hook.Add("VRMod_DrawHandChat", "t", function(view) got = view return true end) frame() eq(tall, 0, "not the old height") s.GetHandPanel = panel
	env.hook.Remove("VRMod_DrawHandChat", "t") local own, after = 0, 0 env.hook.Add("VRMod_DrawHandChatMessage", "t", function(view, m, x, y, wide, h, al) own = own + 1 ok(h > 0) return own % 2 == 0 end) env.hook.Add("VRMod_HandChatDrawn", "t", function() after = after + 1 end)
	env.chat.AddText(env.Color(255, 0, 0), ("word "):rep(80), ("x"):rep(200), "\n\n", "") frame(60) ok(own >= 8) after = 0 env.hook.Run("PostDrawTranslucentRenderables", false, false) eq(after, 1)
	local v = env.vrmod v.OpenChat() w:step(2) after = 0 frame() eq(after, 0, "not together with the chat window") v.CloseChat() frame() ok(after > 0) H.stopVR(a) after = 0 env.hook.Run("PostDrawTranslucentRenderables", false, false) eq(after, 0)
end)

test("hack: the spawn menu takes out the tool gun, only in vr and while it is open", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	local env, s, log = a.env, session(a), {}
	-- the commands arrive at the original function, so watch the convars and the console command
	local seen = {} env.concommand.Add("gm_spawn", function(_, _, args) seen[#seen + 1] = "spawn " .. args[1] end) env.concommand.Add("gm_giveswep", function() seen[#seen + 1] = "give" end)
	env.concommand.Add("gmod_tool", function(_, _, args) seen[#seen + 1] = "tool " .. args[1] end) for _, c in ipairs { "type", "name", "override" } do env.CreateConVar("creator_" .. c, "") end
	local visible, has = true, true env.g_SpawnMenu = { IsValid = function() return true end, IsVisible = function() return visible end, Open = function() visible = true end, Close = function() visible = false end }
	env.FindMetaTable("Player").HasWeapon = function() return has end
	local function spawn(...) seen = {} env.RunConsoleCommand(...) w:step(3) return table.concat(seen, ",") end
	local function cv(n) return env.GetConVar("creator_" .. n):GetString() end
	eq(spawn("gm_spawn", "m.mdl", 1, "01"), "spawn m.mdl", "not in vr") H.startVR(a) H.settle(w)
	visible = true eq(spawn("gm_spawn", "m.mdl", 1, "01"), "tool creator") eq(cv("type"), "4") eq(cv("name"), "m.mdl") eq(cv("override"), "1 01") eq(visible, false, "closed")
	eq(spawn("gm_spawn", "m.mdl"), "spawn m.mdl", "not from elsewhere") visible = true eq(spawn("gm_giveswep", "x"), "give") eq(visible, true)
	spawn("gmod_spawnnpc", "npc_x", "weapon_y") eq(cv("type"), "2") eq(cv("override"), "weapon_y") visible = true
	has = false eq(spawn("gm_spawn", "m.mdl"), "spawn m.mdl", "no tool gun") has = true
	local P = env.FindMetaTable("Player") local get = P.InVehicle P.InVehicle, P.GetAllowWeaponsInVehicle = function() return true end, function() return false end env.RunConsoleCommand("gm_spawn", "x") P.InVehicle = get seen = {} w:step(1) eq(visible, true, "in a vehicle")
	env.hook.Add("VRMod_SpawnWithToolgun", "t", function() return false end) eq(spawn("gm_spawn", "m.mdl"), "spawn m.mdl") env.hook.Remove("VRMod_SpawnWithToolgun", "t")
	local option local menu = { AddOption = function(_, title, f) option = f return { SetIcon = function() end } end }
	env.hook.Run("SpawnmenuIconMenuOpen", menu, { IsValid = function() return true end, DoClick = function() env.RunConsoleCommand("gm_spawn", "m.mdl") end }, "model")
	seen = {} option() w:step(2) eq(table.concat(seen, ","), "spawn m.mdl", "right away") eq(spawn("gm_spawn", "m.mdl"), "tool creator") visible = true
	env.RunConsoleCommand("vrmod_hack_spawn_toolgun", "0") w:step(2) eq(spawn("gm_spawn", "m.mdl"), "spawn m.mdl", "turned off")
end)

test("grabbing: the hand vibrates when something is grabbed and let go", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local env, log = a.env, {}
	env.VRMOD_TriggerHaptic = function(name) log[#log + 1] = name end
	local v = env.vrmod v.GrabFeedback(true, "grab") eq(log[1], "vibration_left") v.GrabFeedback(false, "release") eq(log[2], "vibration_right")
	env.hook.Add("VRMod_GrabFeedback", "t", function() return true end) v.GrabFeedback(true, "grab") eq(#log, 2) env.hook.Remove("VRMod_GrabFeedback", "t")
	env.RunConsoleCommand("vrmod_grab_haptics", "0") w:step(2) v.GrabFeedback(true, "grab") eq(#log, 2) env.RunConsoleCommand("vrmod_grab_haptics", "1") w:step(2)
	local s = session(a) v.Pickup(true, true) eq(#log, 2, "nothing was held")
	local prop = w:prop(H.V(0, 0, 0)) s.heldEntityLeft = a:ent(prop) v.Pickup(true, true) eq(log[3], "vibration_left", "let go")
end)

test("mirror: a real reflection for each eye, nothing from behind, movable, both locks and hooks", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	local env, v = a.env, a.env.vrmod v.OpenMirror() eq(v.GetMirror(), nil, "not outside of vr")
	H.startVR(a) H.settle(w) local s = session(a)
	local views, corners, drawn = {}, nil, 0
	env.hook.Add("VRMod_RenderMirror", "t", function(m, view) views[#views + 1] = view end)
	env.hook.Add("VRMod_DrawMirror", "t", function(m, mat, c) corners = c drawn = drawn + 1 return true end)
	local function frame() views, corners, drawn = {}, nil, 0 w:step(1) end
	v.OpenMirror() local m = ok(v.GetMirror()) w:step(2) frame() eq(#views, 2, "one for each eye") ok(views[1].origin ~= views[2].origin) eq(s.showHead, false) eq(drawn, 2)
	-- what the camera sees of a point has to be where the eye sees its mirror image
	local eye, view, n = s.view.origin, views[2], m.ang:Up() ok((eye - m.pos):Dot(n) > 20, "faces the player")
	local fw, right, up = view.angles:Forward(), view.angles:Right(), view.angles:Up() local tx = math.tan(math.rad(view.fov / 2)) local ty = tx / view.aspect
	for _, o in ipairs { { 40, 5, 9 }, { 25, -8, -20 }, { 90, 30, 4 } } do
		local q = m.pos + n * o[1] + m.ang:Forward() * o[2] - m.ang:Right() * o[3]
		local image = q - n * (2 * o[1]) local d = image - eye local hit = eye + d * ((m.pos - eye):Dot(n) / d:Dot(n))
		local c = corners local e1, e2 = c[2].pos - c[1].pos, c[4].pos - c[1].pos
		local r1, r2 = (hit - c[1].pos):Dot(e1) / e1:Dot(e1), (hit - c[1].pos):Dot(e2) / e2:Dot(e2)
		local x, y = c[1].u + (c[2].u - c[1].u) * r1, c[1].v + (c[4].v - c[1].v) * r2
		local p = q - view.origin local z = p:Dot(fw)
		H.near(x, 0.5 + 0.5 * p:Dot(right) / z / tx, 0.001, "u") H.near(y, 0.5 - 0.5 * p:Dot(up) / z / ty, 0.001, "v")
	end
	H.near(view.znear, (eye - m.pos):Dot(n), 0.001, "nothing behind the glass")
	-- the locks: the view turns with the stick, the mirror with it or not
	local menu, before = s.menus.vrmod_mirror, m.pos eq(menu.attachment, 4) s.origin = s.origin + env.Vector(10, 0, 0) frame() ok(m.pos:Distance(before) > 5, "comes along")
	before = m.pos env.RunConsoleCommand("vrmod_mirror_follow", "0") w:step(2) eq(menu.attachment, 0) H.near(m.pos, before, 1, "doesn't jump") before = m.pos s.origin = s.origin + env.Vector(10, 0, 0) frame() H.near(m.pos, before, 0.001, "stays")
	before = m.pos env.RunConsoleCommand("vrmod_mirror_size", "60") w:step(3) H.near(m.height, 60, 0.01) H.near(m.pos, before, 0.01, "grows around the middle")
	s.menuFocus = "vrmod_mirror" s.input.boolean_right_pickup = true eq(env.hook.Run("VRMod_AllowDefaultAction", "boolean_right_pickup"), false, "grip moves it") s.input.boolean_right_pickup = false s.menuFocus = false
	-- behind it nothing is drawn
	menu.ang = menu.ang + env.Angle(0, 180, 0) frame() frame() eq(#views, 0, "behind") eq(drawn, 0) menu.ang = menu.ang - env.Angle(0, 180, 0)
	env.hook.Add("VRMod_MirrorLayout", "t", function() return false end) frame() frame() eq(#views, 0, "hidden") env.hook.Remove("VRMod_MirrorLayout", "t")
	frame() eq(menu.cursorEnabled, true) menu.pos = menu.pos + env.Vector(5000, 0, 0) frame() frame() eq(#views, 0, "far away") menu.pos = menu.pos - env.Vector(5000, 0, 0)
	menu.pos = menu.pos + n * -400 local trace = env.util.TraceLine env.util.TraceLine = function() return { Hit = true, Fraction = 0.5 } end frame() frame() eq(#views, 0, "behind a wall") eq(menu.cursorEnabled, false) env.util.TraceLine = function() return { Hit = false, Fraction = 1 } end frame() frame() eq(#views, 2, "seen from afar") env.util.TraceLine = trace
	v.ToggleMirror() eq(v.GetMirror(), nil) frame() eq(drawn, 0) local closed env.hook.Add("VRMod_OpenMirror", "t", function() return true end) env.hook.Add("VRMod_CloseMirror", "t", function() closed = true end)
	v.ToggleMirror() eq(v.IsMirrorOpen(), true) eq(v.GetMirror(), nil, "replaced") H.stopVR(a) eq(closed, true) eq(v.IsMirrorOpen(), false)
end)

test("height: measures standing and sitting after a countdown, refuses nonsense and closes when walking away", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local env, s, now = a.env, session(a), 100 env.RealTime = function() return now end
	local buttons = {} local make = s.MenuButton s.MenuButton = function(p, title, icon, f) buttons[title] = f return make(p, title, icon, f) end
	env.VRUtilOpenHeightMenu() ok(env.VRUtilIsMenuOpen("heightmenu")) ok(env.vrmod.GetMirror(), "with the mirror") eq(a.lastChannel.source, "sound/vrmod/help/height_adjustment.ogg")
	local hmd = a.vr.poses.hmd local z = hmd.pos.z
	local function measure(b) buttons[b]() for i = 1, 40 do now = now + 0.1 w:step(1) end end
	hmd.pos.z = 1.6 measure("I am standing") H.near(s.scale, 66.8 / 1.6, 0.05) H.near(s.tracking.hmd.pos.z - s.origin.z, 66.8, 0.1, "as tall as the player") H.near(env.GetConVar("vrmod_scale"):GetFloat(), s.scale, 0.01)
	local scale = s.scale hmd.pos.z = 0.1 measure("I am standing") eq(s.scale, scale, "nonsense")
	hmd.pos.z = 1.1 measure("I am sitting") eq(s.scale, scale) eq(env.GetConVar("vrmod_seated"):GetBool(), true) w:step(2) H.near(s.tracking.hmd.pos.z - s.origin.z, 66.8, 0.1) local offset = env.GetConVar("vrmod_seatedoffset"):GetFloat() measure("I am sitting") H.near(env.GetConVar("vrmod_seatedoffset"):GetFloat(), offset, 0.05, "the offset doesn't count")
	hmd.pos.z = 1.6 measure("I am standing") eq(env.GetConVar("vrmod_seated"):GetBool(), false) H.near(s.scale, scale, 0.05)
	hmd.pos.x = hmd.pos.x + 5 w:step(3) eq(env.VRUtilIsMenuOpen("heightmenu"), false, "walked away") eq(env.vrmod.GetMirror(), nil) hmd.pos.z = z
end)

test("chat: the hand chat can be switched in the chat window", new, function(t)
	local w = t:world()
	local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local session = a.env.vrmod.state.session
	local cv = a.env.GetConVar("vrmod_hand_chat")
	eq(session.IsHandChatOn(), true, "on by default")
	session.ToggleHandChat() w:step(1) eq(cv:GetInt(), 0) eq(session.IsHandChatOn(), false)
	session.ToggleHandChat() w:step(1) eq(cv:GetInt(), 2) eq(session.IsHandChatOn(), true)
	cv:SetInt(1) session.ToggleHandChat() w:step(1) session.ToggleHandChat() w:step(1) eq(cv:GetInt(), 1, "the mode it had before")
end)

test("spawn menu: model icons are cut off at the edge of the list", new, function(t)
	local w = t:world()
	local a = H.players(w, "alice")
	local env, icon, log, target = a.env, {}, {}, nil
	icon.Paint = function() log[#log + 1] = "paint" end
	icon.PaintOver = function() log[#log + 1] = "over" end
	env.vgui.GetControlTable = function(name) return name == "SpawnIcon" and icon or nil end
	env.render.GetRenderTarget = function() return target end
	env.render.SetScissorRect = function(x, y, x2, y2, on) log[#log + 1] = on and table.concat({ x, y, x2, y2 }, ",") or "off" end
	env.hook.Run("PreGamemodeLoaded")
	local function panel(parent, x, y, width, height)
		return { IsValid = function() return true end, GetParent = function() return parent end, GetWide = function() return width end, GetTall = function() return height end,
			LocalToScreen = function() return x, y end, Paint = icon.Paint, PaintOver = icon.PaintOver }
	end
	local list = panel(nil, 100, 50, 300, 200)
	local function draw(y) log = {} w:step(1) log = {} local p = panel(list, 120, y, 64, 64) p:Paint(64, 64) p:PaintOver(64, 64) return table.concat(log, " ") end
	target = {} eq(draw(60), "paint over", "not in vr")
	H.startVR(a) H.settle(w)
	eq(draw(20), "120,50,184,84 paint off over", "top edge") eq(draw(230), "120,230,184,250 paint off over", "bottom edge")
	eq(draw(-60), "0,0,1,1 paint off over", "outside of the list")
	target = nil eq(draw(20), "paint over", "on the desktop")
end)

test("menu: a grabbed menu turns with the hand and the stick, and stays level", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local s, env = session(a), a.env
	local menu, open = nil, env.VRUtilMenuOpen
	env.VRUtilMenuOpen = function(...) menu = open(...) return menu end
	s.MenuOpen()
	local function angle() local _, ang = env.LocalToWorld(menu.pos, menu.ang, s.origin, s.originAngle) return ang end
	local function turned(from) return math.abs(env.math.NormalizeAngle(angle().yaw - from)) end
	local function level() return math.abs(angle():Forward().z) end --Forward is the right edge
	local function input(down) s.input.boolean_right_pickup = down env.hook.Run("VRMod_Input", "boolean_right_pickup", down) end
	local frame = env.hook.GetTable().VRMod_PreRender.vrmod_ui
	local hand = s.tracking.pose_righthand
	eq(s.IsMenuGrabbed(), false)
	local start = angle()
	s.menuFocus = "mainmenu" s.menuCursorX, s.menuCursorY = 5, 5 input(true) frame()
	eq(s.IsMenuGrabbed(), true) ok(turned(start.yaw) < 0.1, "does not jump") ok(math.abs(angle().roll - start.roll) < 0.1, "same tilt")
	hand.pos = hand.pos + H.V(0, 0, 10) frame() ok(turned(start.yaw) < 0.1, "moving does not turn it")
	hand.ang = H.A(hand.ang.pitch, hand.ang.yaw + 30, hand.ang.roll) frame() ok(math.abs(turned(start.yaw) - 30) < 0.5, "turns with the hand")
	hand.ang = H.A(hand.ang.pitch, hand.ang.yaw, hand.ang.roll + 40) frame() ok(level() < 0.001, "stays level")
	local before = angle().yaw
	s.input.vector2_smoothturn = env.Vector(1, 0, 0) for _ = 1, 10 do frame() end s.input.vector2_smoothturn = env.Vector()
	ok(turned(before) > 1, "the stick turns it") ok(level() < 0.001)
	local last = angle().yaw
	input(false) eq(s.IsMenuGrabbed(), false) hand.ang = H.A(0, 0, 0) frame() ok(turned(last) < 0.01, "stays")
	s.MenuClose() s.MenuOpen() ok(turned(last) < 0.1, "opens there again")
end)

test("performance page: has its settings, other addons add to it with a hook", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local env, s = a.env, session(a)
	local items = s.menuPageItems
	ok(s.menuPages.performance) eq(items.vrmod_postprocess.page, "performance") eq(items.vrmod_desktopview.page, "performance") eq(items.vrmod_hud.page, "settings")
	env.CreateConVar("my_effects", "1")
	env.hook.Add("VRMod_PerformanceMenu", "t", function(menu)
		menu.Toggle("my_effects", "Effects", "Mine") menu.Slider("my_distance", "Distance", "Mine", 0, 10, 1) menu.Item("my_clear", { title = "Clear", group = "Mine", func = function() end })
	end)
	for _ = 1, 2 do s.MenuOpen("performance") eq(items.my_effects.page, "performance") eq(items.my_effects.state(), true) eq(items.my_distance.slider.max, 10) eq(items.my_clear.group, "Mine") s.MenuClose() end
	env.hook.Remove("VRMod_PerformanceMenu", "t") s.MenuOpen() eq(items.my_effects, nil) eq(items.my_clear, nil) ok(items.vrmod_postprocess) s.MenuClose()
end)

test("microphone: not allowed yet, a notice first and two fast presses open the question", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local env, s = a.env, session(a)
	local asked, granted, ui, chat = 0, false, false, 0
	env.permissions.IsGranted = function() return granted end env.permissions.EnableVoiceChat = function(on) if on and not granted then asked = asked + 1 ui = true end end
	env.gui.IsGameUIVisible = function() return ui end
	env.hook.Add("VRMod_MicrophoneDoubleTap", "t", function() chat = chat + 1 return true end)
	local function tap() H.press(a, "boolean_mute", true) H.press(a, "boolean_mute", false) end
	local function wait(seconds) local till = env.RealTime() + seconds while env.RealTime() < till do w:step(1) end end
	tap() eq(asked, 0) ok(s.IsMicrophoneNoticeOpen()) tap() eq(chat, 1, "fast from the start is the chat") eq(s.IsMicrophoneNoticeOpen(), false)
	wait(1) tap() wait(1) tap() eq(asked, 0, "one more") wait(1) tap() eq(asked, 0, "slow") tap() eq(asked, 1, "two fast ones") eq(chat, 1) eq(env.vrmod.IsMicrophoneOn(), false)
	granted = true wait(1) eq(env.vrmod.IsMicrophoneOn(), true, "on after a yes") env.vrmod.SetMicrophone(false)
	granted, ui = false, false for _ = 1, 3 do env.vrmod.SetMicrophone(true) end eq(asked, 2, "buttons of menus")
	ui = false wait(5) granted = true wait(1) eq(env.vrmod.IsMicrophoneOn(), false, "the answer was no") granted = false
	env.vrmod.SetMicrophone(true) wait(7) eq(s.IsMicrophoneNoticeOpen(), false, "goes away")
	env.hook.Add("VRMod_MicrophoneNotAllowed", "t", function() return true end) for _ = 1, 3 do env.vrmod.SetMicrophone(true) end eq(asked, 2) env.hook.Remove("VRMod_MicrophoneNotAllowed", "t")
	env.RunConsoleCommand("vrmod_microphone_confirm", "0") w:step(2) env.vrmod.SetMicrophone(true) eq(asked, 3, "without the notice")
end)

test("microphone: a refused question says so, the quick menu needs no fast presses", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a) H.settle(w)
	local env, s = a.env, session(a)
	local asked, granted, ui = 0, false, false
	env.permissions.IsGranted = function() return granted end env.permissions.EnableVoiceChat = function(on) if on and not granted then asked = asked + 1 end end
	env.gui.IsGameUIVisible = function() return ui end
	local function wait(seconds) local till = env.RealTime() + seconds while env.RealTime() < till do w:step(1) end end
	env.vrmod.SetMicrophone(true) wait(2) eq(asked, 0) ok(s.IsMicrophoneNoticeOpen()) s.AskForMicrophone() eq(asked, 1) eq(s.IsMicrophoneNoticeOpen(), false)
	ui = true wait(1) ui = false wait(5) ui = true wait(1) granted = true wait(1) eq(env.vrmod.IsMicrophoneOn(), true, "answered after the main menu was closed and opened again")
	env.vrmod.SetMicrophone(false) granted, ui = false, false s.AskForMicrophone() H.stopVR(a) wait(5) eq(env.timer.Exists("vrmod_microphone_question"), false, "nothing left after vr")
end)

test("noclip: flies where the head looks, the hand points or the weapon points, the view stays on the weapon", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	a.env.GAMEMODE = a.env.GAMEMODE or {} -- one that only knows the keyboard
	local keyboard = function(_, cmd) cmd:SetForwardMove(0) cmd:SetSideMove(0) cmd:SetUpMove(0) end a.env.GAMEMODE.CreateMove = keyboard
	H.startVR(a) H.settle(w)
	local env, s = a.env, session(a)
	local P, E = env.FindMetaTable("Player"), env.FindMetaTable("Entity") P.GetWalkSpeed = function() return 200 end P.GetRunSpeed = function() return 400 end P.GetMaxSpeed = function() return 200 end
	E.GetMoveType = function() return env.MOVETYPE_NOCLIP end
	local move = env.hook.GetTable().CreateMove.vrmod_locomotion
	local function fly(x, y) --what noclip makes of the command
		local b, f, r, u, view = 0, 0, 0, 0, nil
		s.input.vector2_walkdirection = env.Vector(x, y, 0)
		local cmd = { GetButtons = function() return b end, SetButtons = function(_, n) b = n end, SetForwardMove = function(_, n) f = n end, SetSideMove = function(_, n) r = n end, SetUpMove = function(_, n) u = n end, SetViewAngles = function(_, n) view = n end }
		move(cmd)
		env.GAMEMODE:CreateMove(cmd)
		return view:Forward() * f + view:Right() * r + env.Vector(0, 0, u), view, bit.band(b, env.IN_SPEED) ~= 0
	end
	local function near(got, want, text) ok((got - want):Length() < 2, text .. ": " .. tostring(got) .. " instead of " .. tostring(want)) end
	local head, hand, gun = env.Angle(-35, 70, 20), env.Angle(20, -100, 0), nil
	s.tracking.hmd.ang = head s.tracking.pose_lefthand.ang = hand
	for _, aim in ipairs { env.Angle(0, 0, 0), env.Angle(50, 200, 0), env.Angle(-80, 10, 0) } do
		s.viewModelMuzzle = { Ang = aim, Pos = env.Vector() } s.currentvmi = nil gun = aim
		local flat = function(x) return env.Angle(x.pitch, x.yaw, 0) end
		env.RunConsoleCommand("vrmod_noclip_direction", "0") w:step(2) s.tracking.hmd.ang = head s.tracking.pose_lefthand.ang = hand s.viewModelMuzzle = { Ang = aim, Pos = env.Vector() }
		local v, view, run = fly(0, 1) near(v, flat(head):Forward() * 400, "head") eq(run, true) ok((view:Forward() - aim:Forward()):Length() < 0.01, "still aims")
		near(fly(1, 0), flat(head):Right() * 400, "sideways") near(fly(0, 0.05), env.Vector(), "a worn stick") near(fly(0, 0), env.Vector(), "rest")
		env.RunConsoleCommand("vrmod_noclip_direction", "1") w:step(2) s.tracking.hmd.ang = head s.tracking.pose_lefthand.ang = hand s.viewModelMuzzle = { Ang = aim, Pos = env.Vector() } near(fly(0, 1), hand:Forward() * 400, "left hand")
		env.RunConsoleCommand("vrmod_noclip_direction", "2") w:step(2) s.tracking.hmd.ang = head s.viewModelMuzzle = { Ang = aim, Pos = env.Vector() } near(fly(0, 1), aim:Forward() * 400, "weapon")
	end
	eq(s.menuPageItems.vrmod_noclip_direction.page, "controls") eq(s.menuPageItems.vrmod_smoothturn.page, "controls")
	local built, build = {}, s.BuildMenuItems s.BuildMenuItems = function(_, page) built[#built + 1] = page end
	s.MenuOpen("controls") eq(table.concat(built, " "), "controls", "the settings are shown first") s.MenuClose() s.BuildMenuItems = build
	H.stopVR(a) eq(env.GAMEMODE.CreateMove, keyboard, "the gamemode is as before")
end)

test("experimental windows: a window that only turns the cursor on is shown, other panels are not", { baseline = "new setting" }, function(t)
	local w = t:world() local a = H.players(w, "alice")
	local env, s = a.env, session(a)
	local children = {} rawset(env.vgui.GetWorldPanel(), "GetChildren", function() return children end)
	local function panel(x, y, wide, tall)
		local p = env.vgui.Create("DFrame") local visible = true
		for k, v in pairs { IsVisible = function() return visible and p:IsValid() end, SetVisible = function(_, v) visible = v end, IsMouseInputEnabled = function() return true end,
			GetPos = function() return x, y end, SetPos = function(_, nx, ny) x, y = nx, ny end, GetSize = function() return wide, tall end, GetWide = function() return wide end, GetTall = function() return tall end,
			LocalToScreen = function() return x, y end } do rawset(p, k, v) end
		children[#children + 1] = p return p
	end
	local function shows(p) for _, m in pairs(s.menus) do if m.panel == p then return m end end end
	local hud = panel(0, 0, 300, 100)
	H.startVR(a) H.settle(w)
	local off = panel(0, 0, 400, 300) env.gui.EnableScreenClicker(true) w:step(5) eq(shows(off), nil, "off by default") off:Remove() table.remove(children)
	env.RunConsoleCommand("vrmod_experimental_windows", "1") w:step(5)
	local tiny, shop = panel(0, 0, 10, 10), panel(1200, 700, 900, 600)
	w:step(5) eq(shows(shop), nil, "nothing has turned the cursor on")
	env.gui.EnableScreenClicker(true) w:step(5)
	ok(shows(shop), "the window") eq(shows(hud), nil, "was there before") eq(shows(tiny), nil, "too small")
	local x, y = shop:GetPos() eq(x, 466) eq(y, 168, "inside the picture")
	local n = env.table.Count(s.menus) env.gui.EnableScreenClicker(true) w:step(5) eq(env.table.Count(s.menus), n, "only once")
	shop:SetPos(500, 900) w:step(2) eq(select(2, shop:GetPos()), 168, "slides in further than the picture")
	env.gui.EnableScreenClicker(false) shop:SetPos(500, 900) w:step(2) eq(select(2, shop:GetPos()), 900, "may slide out")
	shop:SetVisible(false) env.gui.EnableScreenClicker(false) w:step(40) eq(shows(shop), nil, "closes when hidden")
	shop:SetVisible(true) env.gui.EnableScreenClicker(true) w:step(5) ok(shows(shop), "opens again")
	env.gui.EnableScreenClicker(false) local cursor env.vrmod.state.session.cursorFunctions.EnableScreenClicker = function(on) cursor = on end
	H.stopVR(a) w:step(5) eq(shows(shop), nil, "after exit") eq(cursor or false, false, "the cursor stays off when it was off")
	env.gui.EnableScreenClicker(true) w:step(5) eq(shows(shop), nil, "not outside of vr")
end)
