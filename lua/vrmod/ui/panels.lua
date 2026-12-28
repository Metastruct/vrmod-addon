if CLIENT then
	local session = vrmod.state.session
	session.menuFocus = false
	session.menuCursorX = 0
	session.menuCursorY = 0
	
	local rt_beam = GetRenderTarget("vrmod_rt_beam",64,64,false)
	local mat_beam = CreateMaterial("vrmod_mat_beam", "UnlitGeneric",{ ["$basetexture"] = rt_beam:GetName() })
	render.PushRenderTarget(rt_beam)
	render.Clear(0,0,255,255)
	render.PopRenderTarget()
	
	session.menus = {}
	local menus = session.menus
	local menuOrder = {}
	local menusExist = false
	local prevFocusPanel = nil
	
	--The pointer. The game ignores input.SetCursorPos while its window is not focused, which is normal in vr, so
	--the cursor is moved with gui.InternalCursorMoved and lua is told the same position.
	local cursorX, cursorY = 0, 0
	local pressX, pressY = nil, nil
	local mouseDown = {}
	local pressedMenu = nil --keeps the pointer while a button is held, so that windows and sliders can be dragged
	local scroll = 0
	local clickDistance = 24 --the hand shakes: less movement than this is still a click, not a drag
	
	local function PointerActive()
		return session.active and (session.menuFocus or next(mouseDown)) and true or false
	end
	
	local originals = session.cursorFunctions
	if not originals then
		originals = { MouseX = gui.MouseX, MouseY = gui.MouseY, MousePos = gui.MousePos, GetCursorPos = input.GetCursorPos, IsMouseDown = input.IsMouseDown, CursorPos = FindMetaTable("Panel").CursorPos }
		session.cursorFunctions = originals
	end
	originals.EnableScreenClicker = originals.EnableScreenClicker or gui.EnableScreenClicker --see popups.lua
	gui.MouseX = function(...) if PointerActive() then return cursorX end return originals.MouseX(...) end
	gui.MouseY = function(...) if PointerActive() then return cursorY end return originals.MouseY(...) end
	gui.MousePos = function(...) if PointerActive() then return cursorX, cursorY end return originals.MousePos(...) end
	input.GetCursorPos = function(...) if PointerActive() then return cursorX, cursorY end return originals.GetCursorPos(...) end
	input.IsMouseDown = function(button, ...) return mouseDown[button] or originals.IsMouseDown(button, ...) end
	FindMetaTable("Panel").CursorPos = function(self, ...) if PointerActive() then return self:ScreenToLocal(cursorX, cursorY) end return originals.CursorPos(self, ...) end
	
	local function MovePointer(x, y)
		x, y = math.floor(x), math.floor(y)
		if pressX then
			if math.abs(x-pressX) + math.abs(y-pressY) < clickDistance then
				x, y = pressX, pressY
			else
				pressX, pressY = nil, nil
			end
		end
		cursorX, cursorY = x, y
		input.SetCursorPos(x, y)
		gui.InternalCursorMoved(x, y)
	end
	
	local function MouseButton(button, pressed)
		if pressed then
			pressedMenu = pressedMenu or session.menuFocus
			mouseDown[button] = true
			pressX, pressY = nil, nil
			MovePointer(session.menuCursorX, session.menuCursorY)
			pressX, pressY = cursorX, cursorY
			gui.InternalMousePressed(button)
		elseif mouseDown[button] then
			gui.InternalMouseReleased(button)
			mouseDown[button] = nil
			pressX, pressY = nil, nil
			if not next(mouseDown) then
				pressedMenu = nil
			end
		end
	end
	
	--Vibration and sound for every menu, also for menus that draw themselves: vrmod.MenuFeedback("hover" or "click")
	local convars, convarValues = vrmod.AddCallbackedConvar("vrmod_ui_haptics", nil, "1", nil, nil, nil, nil, tobool)
	vrmod.AddCallbackedConvar("vrmod_ui_sounds", nil, "1", nil, nil, nil, nil, tobool)
	local feedback = {
		hover = { sound = "garrysmod/ui_hover.wav", duration = 0.01, frequency = 200, amplitude = 0.25 },
		click = { sound = "garrysmod/ui_click.wav", duration = 0.03, frequency = 150, amplitude = 0.8 },
	}
	function vrmod.MenuFeedback(kind)
		local f = feedback[kind]
		if not f or not session.active then return end
		if convarValues.vrmod_ui_haptics and VRMOD_TriggerHaptic then
			VRMOD_TriggerHaptic("vibration_right", 0, f.duration, f.frequency, f.amplitude)
		end
		if convarValues.vrmod_ui_sounds then
			surface.PlaySound(f.sound)
		end
	end
	
	local hovered = nil
	local function Clickable(panel)
		return IsValid(panel) and panel.DoClick ~= nil and not (panel.GetDisabled and panel:GetDisabled())
	end
	local function UpdateHovered()
		local panel = session.menuFocus and vgui.GetHoveredPanel() or nil
		if panel == hovered then return end
		hovered = panel
		if Clickable(panel) and not next(mouseDown) then
			vrmod.MenuFeedback("hover")
		end
	end
	
	local function Click(button, pressed)
		if pressed then
			if not session.menuFocus then return end
			if Clickable(vgui.GetHoveredPanel()) then
				vrmod.MenuFeedback("click")
			end
		end
		MouseButton(button, pressed)
	end
	
	--In a vehicle the triggers are the pedals and the actions for on foot are off. The pedals click while there
	--is a menu under the pointer, see also input/locomotion.lua
	local pedals = { vector1_forward = MOUSE_LEFT, vector1_reverse = MOUSE_RIGHT }
	local pedalDown = {}
	local function UpdatePedals(inVehicle)
		for action,button in pairs(pedals) do
			local value = inVehicle and session.input[action] or 0
			local down = value > (pedalDown[action] and 0.3 or 0.6)
			if down ~= (pedalDown[action] or false) then
				pedalDown[action] = down
				Click(button, down)
			end
		end
	end
	
	local function PaintPanel(menu)
		menu.nextPaint = RealTime() + (session.menuFocus == menu.uid and 1/30 or 1/5)
		render.PushRenderTarget(menu.rt)
		cam.Start2D()
		render.ClearDepth()
		render.Clear(0,0,0,0)
		menu.panel:PaintManual()
		cam.End2D()
		render.PopRenderTarget()
	end
	
	--where a menu is in the world
	local function MenuTransform(menu)
		local pos, ang = menu.pos, menu.ang
		if menu.attachment == 1 then
			return LocalToWorld(pos, ang, session.tracking.pose_lefthand.pos, session.tracking.pose_lefthand.ang)
		elseif menu.attachment == 2 then
			return LocalToWorld(pos, ang, session.tracking.pose_righthand.pos, session.tracking.pose_righthand.ang)
		elseif menu.attachment == 3 then
			return LocalToWorld(pos, ang, session.tracking.hmd.pos, session.tracking.hmd.ang)
		elseif menu.attachment == 4 then
			return LocalToWorld(pos, ang, session.origin, session.originAngle)
		end
		return pos, ang
	end
	
	--pos, ang: top left corner. nil if it is not open
	function session.GetMenuTransform(uid)
		local menu = menus[uid]
		if not menu then return end
		local pos, ang = MenuTransform(menu)
		return pos, ang, menu.scale
	end
	
	--fastens it to something else, it stays where it is
	function session.SetMenuAttachment(uid, attachment)
		local menu = menus[uid]
		if not menu then return end
		local pos, ang = MenuTransform(menu)
		if attachment == 4 then
			pos, ang = WorldToLocal(pos, ang, session.origin, session.originAngle)
		end
		menu.attachment, menu.pos, menu.ang = attachment, pos, ang
	end
	
	--around the middle
	function session.SetMenuScale(uid, scale)
		local menu = menus[uid]
		if not menu then return end
		local change = (menu.scale-scale)*0.5
		menu.pos = menu.pos + menu.ang:Forward()*menu.width*change + menu.ang:Right()*menu.height*change
		menu.scale = scale
	end
	
	--Moving menus: hold grip while pointing at one. It stays at the same place on the pointer and turns with the hand, but
	--is always level. The stick moves it closer or away (up and down) and turns it on the spot (left and right).
	--With vrmod_menu_rotate 0 it turns to the head by itself instead. Only for menus that stand in the room, not for those on a hand,
	--and for those in the world (attachment 0) that have menu.movable. With menu.reach only those nearby have a pointer.
	local grabbed --{ menu, center and angle relative to the hand }
	vrmod.AddCallbackedConvar("vrmod_menu_rotate", nil, "1", nil, nil, nil, nil, tobool)
	
	--the stick belongs to the menu then, see input/locomotion.lua
	function session.IsMenuGrabbed()
		return grabbed ~= nil
	end
	
	local function IsMovable(menu)
		return menu ~= nil and (menu.attachment == 4 or menu.movable == true)
	end
	
	local function MenuCenter(menu, pos, ang)
		return pos + ang:Forward()*menu.width*menu.scale*0.5 + ang:Right()*menu.height*menu.scale*0.5
	end
	
	--which way somebody looks who looks straight at the menu
	local function GrabbedDirection(center, hand)
		if not convarValues.vrmod_menu_rotate then
			local view = center - session.tracking.hmd.pos
			if view:LengthSqr() < 1 then return end
			view = view:Angle()
			return view.pitch, view.yaw
		end
		local _, ang = LocalToWorld(Vector(), grabbed.offsetAng, hand.pos, hand.ang)
		local view = ang:Up()*-1
		if view.x^2 + view.y^2 > 0.02 then --lying flat it has no direction, it keeps the last one
			grabbed.yaw = view:Angle().yaw
		end
		return view:Angle().pitch, grabbed.yaw + grabbed.turned
	end
	
	local function UpdateGrabbed(stickX, stickY)
		local menu, hand = grabbed.menu, session.tracking.pose_righthand
		if math.abs(stickX) > 0.4 then
			grabbed.turned = grabbed.turned + stickX*120*RealFrameTime()
		end
		if math.abs(stickY) > 0.4 then
			local distance = grabbed.offset.x --along the pointer, so that it keeps pointing at the same place
			grabbed.offset.x = math.Clamp(distance + stickY*40*RealFrameTime(), math.min(distance, 10), math.max(distance, 120))
		end
		local center = LocalToWorld(grabbed.offset, Angle(), hand.pos, hand.ang)
		local pitch, yaw = GrabbedDirection(center, hand)
		if not pitch then return end
		--Forward() = right, Right() = down, Up() = towards the player
		local ang = Angle(0, yaw-90, 90-math.Clamp(math.NormalizeAngle(pitch), -80, 80))
		local pos = center - ang:Forward()*menu.width*menu.scale*0.5 - ang:Right()*menu.height*menu.scale*0.5
		grabbed.center, grabbed.ang = center, ang
		if menu.attachment == 4 then
			pos, ang = WorldToLocal(pos, ang, session.origin, session.originAngle)
		end
		menu.pos, menu.ang = pos, ang
		if menu.onMoved then
			menu.onMoved(menu)
		end
	end
	
	local function Grab(pressed)
		if not pressed then
			local moved = grabbed
			grabbed = nil
			if moved and moved.center and menus[moved.menu.uid] == moved.menu then
				hook.Run("VRMod_MenuMoved", moved.menu.uid, moved.center, moved.ang)
			end
			return
		end
		local menu = menus[session.menuFocus]
		if not IsMovable(menu) then return end
		local hand = session.tracking.pose_righthand
		local pos, ang = MenuTransform(menu)
		local offset, offsetAng = WorldToLocal(MenuCenter(menu, pos, ang), ang, hand.pos, hand.ang)
		if offset:LengthSqr() < 1 then return end
		grabbed = { menu = menu, offset = offset, offsetAng = offsetAng, yaw = ang.yaw+90, turned = 0 }
		vrmod.MenuFeedback("click")
	end
	
	--once per frame, the menus are drawn once per eye
	hook.Add("VRMod_PreRender","vrmod_ui",function()
		if not menusExist then return end
		UpdateHovered()
		local inVehicle = LocalPlayer():InVehicle()
		UpdatePedals(inVehicle)
		if session.menuFocus then
			MovePointer(session.menuCursorX, session.menuCursorY)
			local stick = session.input[inVehicle and "vector2_steer" or "vector2_smoothturn"]
			local y = stick and math.abs(stick.y) > 0.4 and math.abs(stick.y) > math.abs(stick.x) and stick.y or 0
			scroll = (y == 0 or grabbed) and 0 or scroll + y*RealFrameTime()*15
			while math.abs(scroll) >= 1 do
				local step = scroll > 0 and 1 or -1
				gui.InternalMouseWheeled(step)
				scroll = scroll - step
			end
		end
		if grabbed then
			if menus[grabbed.menu.uid] == grabbed.menu then
				local stick = session.input.vector2_smoothturn
				local vertical = stick and math.abs(stick.y) > math.abs(stick.x)
				UpdateGrabbed(stick and not vertical and stick.x or 0, vertical and stick.y or 0)
			else
				grabbed = nil
			end
		end
		for _,v in ipairs(menuOrder) do
			if IsValid(v.panel) and RealTime() >= (v.nextPaint or 0) then
				PaintPanel(v)
			end
		end
	end)
	
	function VRUtilMenuRenderPanel(uid)
		timer.Simple(0.1,function()
			if menus[uid] == nil or menus[uid].panel == nil or not menus[uid].panel:IsValid() then return end
			render.PushRenderTarget(menus[uid].rt)
			cam.Start2D()
			render.ClearDepth()
			render.Clear(0,0,0,0)
			menus[uid].panel:PaintManual()
			cam.End2D()
			render.PopRenderTarget()
		end)
	end
	
	function VRUtilMenuRenderStart(uid)
		render.PushRenderTarget(menus[uid].rt)
		cam.Start2D()
		render.ClearDepth()
		render.Clear(0,0,0,0)
	end
	
	function VRUtilMenuRenderEnd()
		cam.End2D()
		render.PopRenderTarget()
	end
	
	function VRUtilIsMenuOpen(uid)
		return menus[uid] ~= nil
	end
	
	--All panels share the same screen coordinates, so only the one under the pointer may get the mouse
	local function SetPanelInput(menu, enabled)
		if IsValid(menu.panel) then
			menu.panel:SetMouseInputEnabled(enabled)
		end
		if IsValid(menu.owner) then
			menu.owner:SetMouseInputEnabled(enabled)
		end
	end
	
	function VRUtilRenderMenuSystem()
		if menusExist == false then return end
		render.DepthRange(0,0.001)
		session.menuFocus = false
		local menuFocusDist = 99999
		local menuFocusPanel = nil
		if pressedMenu and not menus[pressedMenu] then
			pressedMenu = nil
		end
		local menuFocusCursorWorldPos = nil
		local heldMenu = pressedMenu or grabbed and grabbed.menu.uid --keeps the pointer until it is let go
		local tms = render.GetToneMappingScaleLinear()
		render.SetToneMappingScaleLinear(session.view.dopostprocess and Vector(0.75,0.75,0.75) or Vector(1,1,1))
		for k,v in ipairs(menuOrder) do
			k = v.uid
			if v.panel then
				if not IsValid(v.panel) or not v.panel:IsVisible() or v.owner and not (IsValid(v.owner) and v.owner:IsVisible()) then
					VRUtilMenuClose(k)
					continue
				end
			end
			local pos, ang = MenuTransform(v)
			cam.Start3D2D( pos, ang, v.scale )
				surface.SetDrawColor(255,255,255,255)
				surface.SetMaterial(v.mat)
				surface.DrawTexturedRect(0,0,v.width,v.height)
				--debug outline
				--surface.SetDrawColor(255,0,0,255)
				--surface.DrawOutlinedRect(0,0,v.width,v.height)
			cam.End3D2D()
			if v.cursorEnabled and (heldMenu == k or not heldMenu and not session.IsWeaponSlotsOpen()) then --the weapon columns are in front of everything
				local cursorX, cursorY = -1,-1
				local cursorWorldPos = Vector(0,0,0)
				local start = session.tracking.pose_righthand.pos
				local dir = session.tracking.pose_righthand.ang:Forward()
				local dist = nil
				local normal = ang:Up()
				local A = normal:Dot(dir)
				if A < 0 then
					local B = normal:Dot(pos-start)
					if B <  0 then
						dist = B/A
						cursorWorldPos = start+dir*dist
						local tp, unused = WorldToLocal( cursorWorldPos, Angle(0,0,0), pos, ang)
						cursorX = tp.x*(1/v.scale)
						cursorY = -tp.y*(1/v.scale)
					end
				end
				local minX, minY, maxX, maxY = 0, 0, v.width, v.height
				if heldMenu then
					minX, minY, maxX, maxY = -math.huge, -math.huge, math.huge, math.huge
					cursorX, cursorY = math.Clamp(cursorX, 0, v.width-1), math.Clamp(cursorY, 0, v.height-1)
				elseif v.bounded then --the panel only covers a part of the menu, don't block what is behind the rest
					minX, minY = v.panel:LocalToScreen(0,0)
					maxX, maxY = math.min(maxX, minX + v.panel:GetWide()), math.min(maxY, minY + v.panel:GetTall())
					minX, minY = math.max(minX, 0), math.max(minY, 0)
				end
				if dist and (dist < (v.reach or math.huge) or heldMenu) and cursorX > minX and cursorY > minY and cursorX < maxX and cursorY < maxY and dist < menuFocusDist then
					session.menuFocus = k
					session.menuCursorX = cursorX
					session.menuCursorY = cursorY
					menuFocusDist = dist
					menuFocusPanel = v.panel
					menuFocusCursorWorldPos = cursorWorldPos
				end
			end
		end
		render.SetToneMappingScaleLinear(tms)
		if menuFocusPanel ~= prevFocusPanel then
			for _,v in ipairs(menuOrder) do
				SetPanelInput(v, v.panel == menuFocusPanel)
			end
			originals.EnableScreenClicker(menuFocusPanel ~= nil)
			prevFocusPanel = menuFocusPanel
		end
		if session.menuFocus then
			render.SetMaterial(mat_beam)
			render.DrawBeam(session.tracking.pose_righthand.pos, menuFocusCursorWorldPos, 0.1, 0, 0, Color(255,255,255,255))
			render.DrawSphere(menuFocusCursorWorldPos, 0.12, 8, 8, Color(255,255,255,255))
		end
		render.DepthRange(0,1)
	end
	
	--owner: optional, the panel that shows this one, the menu closes with it
	function VRUtilMenuOpen(uid, width, height, panel, attachment, pos, ang, scale, cursorEnabled, closeFunc, owner)
		if menus[uid] then
			return
		end
		
		menus[uid] = {
			uid = uid,
			panel = panel,
			owner = owner,
			closeFunc = closeFunc,
			attachment = attachment,
			pos = pos,
			ang = ang,
			scale = scale,
			cursorEnabled = cursorEnabled,
			rt = GetRenderTarget("vrmod_rt_ui_"..uid, width, height, false),
			width = width,
			height = height,
		}
		
		menuOrder[#menuOrder+1] = menus[uid]
		
		local mat = Material("!vrmod_mat_ui_"..uid)
		menus[uid].mat = not mat:IsError() and mat or CreateMaterial("vrmod_mat_ui_"..uid, "UnlitGeneric",{ ["$basetexture"] = menus[uid].rt:GetName(), ["$translucent"] = 1 })
		
		if panel then
			panel:SetPaintedManually( true )
			SetPanelInput(menus[uid], false)
			VRUtilMenuRenderPanel(uid)
		end
		
		render.PushRenderTarget(menus[uid].rt)
		render.Clear(0,0,0,0)
		render.PopRenderTarget()

		if session.usingWorldModels then --the session doesn't draw the menus then
			hook.Add( "PostDrawTranslucentRenderables", "vrutil_hook_drawmenus", function( bDrawingDepth, bDrawingSkybox )
				if bDrawingSkybox then return end
				VRUtilRenderMenuSystem()
			end)
		end
		
		menusExist = true
		return menus[uid]
	end
	
	function VRUtilMenuClose(uid)
		local closing = {}
		for k,v in pairs(menus) do
			if k == uid or not uid then
				closing[#closing+1] = v
			end
		end
		for _,v in ipairs(closing) do
			if menus[v.uid] ~= v then continue end --closed by the closeFunc of another one
			if IsValid(v.panel) then
				v.panel:SetPaintedManually(false)
			end
			SetPanelInput(v, true)
			menus[v.uid] = nil
			table.RemoveByValue(menuOrder, v)
			if v.closeFunc then --last, it may open the same menu again
				v.closeFunc()
			end
		end
		if table.Count(menus) == 0 then
			grabbed = nil
			hook.Remove( "PostDrawTranslucentRenderables", "vrutil_hook_drawmenus")
			session.menuFocus = false
			menusExist = false
			prevFocusPanel = nil
			for button in pairs(mouseDown) do
				MouseButton(button, false)
			end
			originals.EnableScreenClicker(false)
		end
	end
	
	hook.Add("VRMod_Input","ui",function(action, pressed)
		if action == "boolean_right_pickup" then
			if not session.gripIsTrigger then
				Grab(pressed)
			end
		elseif action == "boolean_use" and session.gripIsTrigger then
			Grab(pressed)
		end
		local button = action == "boolean_primaryfire" and MOUSE_LEFT or action == "boolean_left_primaryfire" and MOUSE_RIGHT
		if action == "boolean_changeweapon" and session.menuFocus ~= "weaponmenu" then
			button = MOUSE_RIGHT
		end
		if not button then return end
		Click(button, pressed)
	end)
	
	--these are used for pointing and scrolling while there is a menu under the pointer
	local menuActions = { boolean_secondaryfire = true, boolean_flashlight = true }
	local rightClicking = false --the weapon menu button is a right click in menus, until it is let go
	hook.Add("VRMod_AllowDefaultAction","vrmod_ui",function(action)
		if action == "boolean_changeweapon" then
			if session.input[action] then
				rightClicking = session.menuFocus and session.menuFocus ~= "weaponmenu" or false
			end
			if rightClicking then return false end
		end
		if session.menuFocus and menuActions[action] and session.input[action] then return false end
		if (action == "boolean_right_pickup" or action == "boolean_use" and session.gripIsTrigger) and session.input[action] then --moves the menu
			local menu = menus[session.menuFocus]
			if IsMovable(menu) then return false end
		end
	end)
	
end