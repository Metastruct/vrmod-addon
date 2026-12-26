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
	for _, id in ipairs { "vrmod_flashlight", "vrmod_voice" } do s.quickMenuItems[id].func = function() ran[#ran + 1] = id end end
	v.AddQuickMenuItem("mine", { title = "Mine", direction = "left", func = function() ran[#ran + 1] = "mine" end })
	env.hook.Add("VRMod_BuildQuickMenu", "t", function(i) items = i end)
	env.hook.Add("VRMod_DrawQuickMenu", "t", function(_, sel) selected = sel return true end)
	env.hook.Add("VRMod_QuickMenuSelect", "t", function(d) reached[#reached + 1] = d or "middle" end)
	env.EyePos = function() return s.view.origin end
	local hand = s.tracking.pose_righthand
	local pos, ang = hand.pos, hand.ang
	local function to(move, turn) -- move is relative to the hand after turning
		hand.ang = turn and select(2, env.LocalToWorld(env.Vector(), turn, env.Vector(), ang)) or ang
		hand.pos = pos + env.LocalToWorld(move, env.Angle(), env.Vector(), hand.ang)
		env.hook.GetTable().VRMod_PreRender.vrmod_quick_menu() selected = nil env.hook.Run("PostDrawTranslucentRenderables", false, false) return selected
	end
	local function try(move, turn, choose) s.QuickMenuOpen() local sel = to(move, turn) s.QuickMenuClose(choose ~= false) hand.pos, hand.ang = pos, ang return sel end
	eq(try(env.Vector(0, 3, 0)), "left") eq(ran[1], "vrmod_flashlight", "the own item keeps its direction")
	eq(try(env.Vector(0, 0, -3)), "down") eq(ran[2], "vrmod_voice") eq(try(env.Vector(0, 0.5, 1)), nil) eq(#ran, 2, "nothing in the middle")
	for _, turn in ipairs { env.Angle(0, 0, 90), env.Angle(40, 0, 0), env.Angle(-20, 70, 30) } do eq(try(env.Vector(0, 3, 0), turn), "left", "the same gesture with the wrist turned") end
	eq(#ran, 5) eq(try(env.Vector(), env.Angle(30, 40, 50)), nil, "turning alone chooses nothing") eq(try(env.Vector(0, 3, 0), nil, false), "left") eq(#ran, 5, "cancelled")
	reached = {} s.QuickMenuOpen() to(env.Vector(0, 3, 0)) to(env.Vector(0, 3, 0)) to(env.Vector(0, 1.9, 0)) eq(#reached, 1, "no flicker at the limit") to(env.Vector()) to(env.Vector(0, 0, 3)) s.QuickMenuClose(false) eq(table.concat(reached, " "), "left middle up")
	hand.pos, hand.ang = pos, ang
	local free for d, i in pairs(items) do if i.title == "Mine" then free = d end end ok(free, "gets a free direction")
	v.RemoveQuickMenuItem("mine") env.gui.IsGameUIVisible = function() return true end local hidden = 0 env.gui.HideGameUI = function() hidden = hidden + 1 end
	eq(try(env.Vector(4, 0, 0)), "forward") eq(hidden, 1, "closes the menu of the game")
	env.hook.Remove("VRMod_DrawQuickMenu", "t")
	local played, shaken = {}, 0 env.hook.Remove("VRMod_QuickMenuSelect", "t")
	local P = env.FindMetaTable("Entity") local emit = P.EmitSound P.EmitSound = function(_, _, _, pitch) played[#played + 1] = pitch end env.VRMOD_TriggerHaptic = function() shaken = shaken + 1 end
	s.QuickMenuOpen() hand.pos = pos + env.LocalToWorld(env.Vector(0, 0, 3), env.Angle(), env.Vector(), ang) env.hook.GetTable().VRMod_PreRender.vrmod_quick_menu() env.hook.Run("PostDrawTranslucentRenderables", false, false)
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
		move({ GetButtons = function() return b end, SetButtons = function(_, n) b = n end, SetForwardMove = function(_, n) f = n end, SetSideMove = function(_, n) r = n end, SetViewAngles = function() end })
		if not held and x == 0 and y == 0 then f0, r0 = f, r end
		return math.sqrt((f - f0) ^ 2 + (r - r0) ^ 2), bit.band(b, env.IN_SPEED) ~= 0
	end
	speed(0, 0) ok(speed(0.08, 0.05) < 0.1, "a worn stick at rest")
	local last = -1 for i = 1, 10 do local v = speed(0, i / 10) ok(v >= last, "never slower: " .. i) last = v end
	local v, run = speed(0, 0.4) ok(v > 20 and v < 200) eq(run, false) v, run = speed(0, 0.75) ok(v > 200 and v < 400) eq(run, true)
	v = speed(0, 0.95) ok(math.abs(v - 400) < 8, "full speed before the end") v = speed(0.7, 0.7) ok(math.abs(v - 400) < 8, "diagonal")
	v, run = speed(0, 1, env.IN_USE) eq(run, false, "physgun")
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
end)

test("menu: the mute button switches the microphone, leaving vr turns it off", new, function(t)
	local w = t:world() local a = H.players(w, "alice")
	H.startVR(a)
	local calls, granted = {}, false
	a.env.permissions.IsGranted = function() return granted end a.env.permissions.EnableVoiceChat = function(on) calls[#calls + 1] = on end
	local function tap() H.press(a, "boolean_mute", true) H.press(a, "boolean_mute", false) return a.env.vrmod.IsMicrophoneOn() end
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
	local onKey, create = nil, v.CreateKeyboard v.CreateKeyboard = function(parent, f) onKey = f return create(parent, f) end
	local said = {} local run = env.RunConsoleCommand env.RunConsoleCommand = function(c, ...) if c == "say" then said[#said + 1] = (...) else return run(c, ...) end end
	for i = 1, 70 do env.chat.AddText("message " .. i) end eq(#v.GetChatLog(), 60) eq(v.GetChatLog()[60][1], "message 70")
	v.OpenChat() eq(v.IsChatOpen(), true)
	for _, k in ipairs { "h", "\195\164", "back", "i", ";", " ", "q" } do onKey(k) end onKey("enter") eq(said[1], "hi; q") onKey("enter") eq(#said, 1, "nothing to send")
	v.CloseChat() eq(v.IsChatOpen(), false)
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
