if SERVER then return end

--[[

	The quick menu: hold the menu button and it appears at the hand, with up to six axes and something to choose at the
	end of each. Move the hand along one and let go. Letting go in the middle cancels.
	The axes always turn with the hand, so "up" is the same gesture however the wrist is held, and every direction
	has its own notes and vibration: it works without looking.

	vrmod.AddQuickMenuItem(id, item)	an item with the same id is replaced. item is a table, or a function that returns it
		title		text, or a function that returns it
		icon		path of an image, for example "icon16/bug.png"
		direction	"up", "down", "left", "right", "forward" or "back". Without it, or if it is taken: one that is free
		spare		true: gives its place to another item that finds none
		order		lower numbers choose their direction first, default 100
		func		runs when it is chosen
		visible		function, the item is only there when it returns true
		state		function, the item is lit when it returns true
		items		a menu behind this item: a table items[direction] = item, or a function that returns it. It opens around the
					hand after staying on the item for a moment. Letting go before that runs func
		notes		pitches (100 is normal) that are played when it is reached, instead of those of the direction
	vrmod.RemoveQuickMenuItem(id)

	hook VRMod_QuickMenuItem(id, item)	for every item when it opens. Return false to leave it out, or a table with the
										fields to change, for example { title = "My undo", func = MyUndo }.
										Items of vrmod: vrmod_spawnmenu, vrmod_contextmenu, vrmod_undo, vrmod_noclip,
										vrmod_object, vrmod_custom, vrmod_gameui. Not for those of a menu behind an item
	hook VRMod_BuildQuickMenu(items)	after that. items[direction] = item, change it as you like. item.id is its id
	hook VRMod_BuildQuickSubMenu(id, items)	the same for the menu behind the item with that id
	hook VRMod_QuickMenuChosen(id, item, direction)	return true to do something else than item.func
	hook VRMod_QuickMenuSelect(direction, item)
										another one is reached, nil in the middle. Return true to replace sound and vibration
	hook VRMod_DrawQuickMenu(items, selected, pos, ang, tip, length)
										return true to draw it yourself. selected: direction or nil, pos and ang: the
										middle, tip: the hand, length: of the axes

	To replace all of it use the hook VRMod_MenuHold, see input/menu_button.lua. Example:

		hook.Add("VRMod_BuildQuickMenu", "my_addon", function(items)
			items.back = { title = "Jump", func = function() RunConsoleCommand("+jump") end }
		end)

--]]

local session = vrmod.state.session

local length = 6 --of the axes
local forward = 6 --it is drawn this far in front of the hand, so that the hand doesn't cover it. Only when it
--opens: after that the middle stays there and the axes turn around it, not around the hand
local threshold = 2.2 --how far from the middle something is chosen, about 5 cm
local enterTime = 0.35 --seconds on an item until the menu behind it opens
local margin = 0.6 --another one has to be this much further, so that it doesn't flicker between two
local directions = {
	up = Vector(0,0,1), right = Vector(0,-1,0), down = Vector(0,0,-1), left = Vector(0,1,0), forward = Vector(1,0,0), back = Vector(-1,0,0),
}
--told apart by their melody: up rises, down falls, left is one note, right two, forward rises and back falls in three
local notes = {
	up = { 100, 150 }, down = { 100, 67 }, left = { 100 }, right = { 100, 100 }, forward = { 100, 125, 150 }, back = { 100, 80, 63 },
}
local noteSound, noteTime = "buttons/blip1.wav", 0.09
local directionOrder = { "up", "right", "left", "down", "forward", "back" }
local colText, colTile, colLit, colSelected = Color(240,242,247), Color(20,22,30,225), Color(35,110,70,235), Color(45,125,220,245)
local colAxis, colAxisSelected = Color(200,205,215,160), Color(90,170,255)

local registered = session.quickMenuItems or {}
session.quickMenuItems = registered

local items = nil --direction = item, while it is open
local selected = nil
local selectedSince = 0
local localPos, localCenter --where the hand was and where it is drawn, relative to the play space, so that it comes along when walking and turning
local pos, ang, tip, center

function vrmod.AddQuickMenuItem(id, item)
	registered[id] = item
end

function vrmod.RemoveQuickMenuItem(id)
	registered[id] = nil
end

--the item with the changes of the hook, or nil if it is not shown
local function Prepare(id, registeredItem)
	local item = registeredItem
	if isfunction(item) then
		item = item()
	end
	if not item then return end
	item = table.Copy(item)
	item.id = id
	local change = hook.Run("VRMod_QuickMenuItem", id, item)
	if change == false then return end
	if istable(change) then
		table.Merge(item, change)
	end
	if item.visible and not item.visible() then return end
	return item
end

local function Build()
	local list = {}
	for id,registeredItem in pairs(registered) do
		local ok, item = pcall(Prepare, id, registeredItem)
		if not ok then --one broken addon must not take the menu down
			ErrorNoHalt("[VRMod] quick menu \""..tostring(id).."\": "..tostring(item).."\n")
		elseif item then
			list[#list+1] = { id = tostring(id), item = item, order = item.order or 100 }
		end
	end
	table.sort(list, function(a,b)
		if a.order ~= b.order then return a.order < b.order end
		return a.id < b.id
	end)
	local out, rest = {}, {}
	for _,v in ipairs(list) do
		local direction = v.item.direction
		if directions[direction] and not out[direction] then
			out[direction] = v.item
		else
			rest[#rest+1] = v.item
		end
	end
	for _,item in ipairs(rest) do
		local place
		for _,direction in ipairs(directionOrder) do
			if not out[direction] then
				place = direction
				break
			elseif out[direction].spare and not item.spare then
				place = place or direction
			end
		end
		if place then
			out[place] = item
		end
	end
	hook.Run("VRMod_BuildQuickMenu", out)
	return out
end

local function Pulse(duration, frequency, amplitude)
	if VRMOD_TriggerHaptic and GetConVar("vrmod_ui_haptics"):GetBool() then
		VRMOD_TriggerHaptic("vibration_right", 0, duration, frequency, amplitude)
	end
end

local melody, melodyIndex, nextNote = nil, 0, 0

local function StopNotes()
	melody = nil
end

--not with a timer, those stand still while a singleplayer game is paused
local function UpdateNotes()
	if not melody or RealTime() < nextNote then return end
	local pitch = melody[melodyIndex]
	if not pitch then
		melody = nil
		return
	end
	if GetConVar("vrmod_ui_sounds"):GetBool() then
		LocalPlayer():EmitSound(noteSound, 60, pitch, 0.6, CHAN_STATIC)
	end
	Pulse(0.045, 1.6*pitch, 0.8)
	melodyIndex, nextNote = melodyIndex + 1, RealTime() + noteTime
end

local function PlayNotes(list)
	melody, melodyIndex, nextNote = list, 1, 0
	UpdateNotes()
end

local function Select(direction)
	selected, selectedSince = direction, RealTime() --CurTime stands still while paused
	local item = items[direction]
	if hook.Run("VRMod_QuickMenuSelect", direction, item) == true then return end
	if item then
		PlayNotes(item.notes or notes[direction])
	else
		StopNotes()
		Pulse(0.02, 60, 0.4) --back in the middle
	end
end

local function SetMiddle()
	local hand = session.tracking.pose_righthand
	pos, ang, tip = hand.pos, hand.ang, hand.pos
	center = pos + ang:Forward()*forward
	localPos = WorldToLocal(pos, Angle(), session.origin, session.originAngle)
	localCenter = WorldToLocal(center, Angle(), session.origin, session.originAngle)
end

--opens the menu behind an item around the hand
local function Enter(item)
	local ok, list = pcall(function()
		local list = item.items
		if isfunction(list) then
			list = list()
		end
		list = istable(list) and table.Copy(list) or {}
		hook.Run("VRMod_BuildQuickSubMenu", item.id, list)
		return list
	end)
	if not ok then
		ErrorNoHalt("[VRMod] quick menu \""..tostring(item.id).."\": "..tostring(list).."\n")
	end
	if not ok or not next(list) then
		item.items = nil --stays a normal item
		return
	end
	items, selected = list, nil
	StopNotes()
	SetMiddle()
	vrmod.MenuFeedback("click")
	Pulse(0.06, 90, 0.8)
end

function session.IsQuickMenuOpen()
	return items ~= nil
end

function session.QuickMenuOpen()
	if items or not session.tracking.pose_righthand then return false end
	items = Build()
	if not next(items) then
		items = nil
		return false
	end
	selected = nil
	SetMiddle()
	vrmod.MenuFeedback("click")
	return true
end

function session.QuickMenuClose(choose)
	local direction = selected
	local item = items and choose and direction and items[direction]
	StopNotes()
	items, selected = nil, nil
	if not item then return end
	vrmod.MenuFeedback("click")
	if hook.Run("VRMod_QuickMenuChosen", item.id, item, direction) == true then return end
	if item.func then
		item.func()
	end
end

hook.Add("VRMod_PreRender","vrmod_quick_menu",function()
	if not items then return end
	local hand = session.tracking.pose_righthand
	pos = LocalToWorld(localPos, Angle(), session.origin, session.originAngle)
	center = LocalToWorld(localCenter, Angle(), session.origin, session.originAngle)
	tip, ang = hand.pos, hand.ang
	local offset = WorldToLocal(tip, Angle(), pos, ang)
	local best, bestDistance = nil, math.max(threshold, offset:Length()*0.6) --nothing if there is no item in that direction
	if selected then
		bestDistance = bestDistance - margin
	end
	for direction in pairs(items) do
		local distance = directions[direction] and offset:Dot(directions[direction]) or 0
		if direction == selected then
			distance = distance + margin
		end
		if distance > bestDistance then
			best, bestDistance = direction, distance
		end
	end
	if best ~= selected then
		Select(best)
	elseif selected and items[selected].items and RealTime()-selectedSince >= enterTime then
		Enter(items[selected])
	else
		UpdateNotes()
	end
end)

local icons = {}
local function Icon(path)
	icons[path] = icons[path] or Material(path)
	return icons[path]
end

local function DrawLabel(item, at, isSelected)
	local title = isfunction(item.title) and item.title() or item.title or ""
	if item.items then
		title = title.." ..."
	end
	local view = (at - session.tracking.hmd.pos):Angle()
	cam.Start3D2D(at, Angle(0, view.yaw-90, 90-math.NormalizeAngle(view.pitch)), isSelected and 0.034 or 0.028)
		surface.SetFont("vrmod_menu_text")
		local textW = surface.GetTextSize(title)
		local w, h = textW + (item.icon and 58 or 28), 44
		draw.RoundedBox(10, -w/2, -h/2, w, h, isSelected and colSelected or item.state and item.state() and colLit or colTile)
		if item.icon then
			surface.SetDrawColor(255,255,255,255)
			surface.SetMaterial(Icon(item.icon))
			surface.DrawTexturedRect(-w/2+12, -12, 24, 24)
		end
		draw.SimpleText(title, "vrmod_menu_text", w/2-14, 0, colText, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
	cam.End3D2D()
end

--after the hands and the weapon, which are drawn in PostDrawTranslucentRenderables: they must not cover it
hook.Add("PreDrawEffects","vrmod_quick_menu",function()
	if not items or not session.active or EyePos() ~= session.view.origin then return end
	local pos, tip = center, center + (tip - pos)
	if hook.Run("VRMod_DrawQuickMenu", items, selected, pos, ang, tip, length) == true then return end
	cam.IgnoreZ(true)
	render.SetColorMaterialIgnoreZ()
	for direction in pairs(items) do
		local target = LocalToWorld(directions[direction]*length, Angle(), pos, ang)
		render.DrawBeam(pos, target, direction == selected and 0.16 or 0.07, 0, 1, direction == selected and colAxisSelected or colAxis)
	end
	render.DrawSphere(pos, 0.25, 10, 10, selected and colAxis or colAxisSelected)
	render.DrawSphere(tip, 0.18, 10, 10, colText)
	for direction,item in pairs(items) do
		if direction ~= selected then
			DrawLabel(item, LocalToWorld(directions[direction]*length, Angle(), pos, ang), false)
		end
	end
	if selected then --in front of the others
		DrawLabel(items[selected], LocalToWorld(directions[selected]*length, Angle(), pos, ang), true)
	end
	cam.IgnoreZ(false)
end)

--the items of vrmod itself

vrmod.AddQuickMenuItem("vrmod_spawnmenu", { title = "Spawn menu", icon = "icon16/application_view_tile.png", direction = "up", order = 10,
	visible = function() return IsValid(g_SpawnMenu) end,
	state = function() return IsValid(g_SpawnMenu) and g_SpawnMenu:IsVisible() end,
	func = function() session.ToggleSpawnMenu() end,
})
vrmod.AddQuickMenuItem("vrmod_contextmenu", { title = "Context menu", icon = "icon16/wrench.png", direction = "right", order = 10,
	visible = function() return IsValid(g_ContextMenu) end,
	state = function() return IsValid(g_ContextMenu) and g_ContextMenu:IsVisible() end,
	func = function() session.ToggleContextMenu() end,
})
vrmod.AddQuickMenuItem("vrmod_undo", { title = "Undo", icon = "icon16/arrow_undo.png", direction = "left", order = 10,
	func = function() LocalPlayer():ConCommand("gmod_undo") end,
})
vrmod.AddQuickMenuItem("vrmod_noclip", { title = "Noclip", icon = "icon16/arrow_out.png", direction = "down", order = 10,
	state = function() return LocalPlayer():GetMoveType() == MOVETYPE_NOCLIP end,
	func = function() LocalPlayer():ConCommand("noclip") end,
})
--it takes all clicks while it is open on the desktop, see ui/focus_hint.lua
vrmod.AddQuickMenuItem("vrmod_gameui", { title = "Close game menu", icon = "icon16/cross.png", direction = "forward", order = 5,
	visible = function() return gui.IsGameUIVisible() end,
	func = function() gui.HideGameUI() end,
})
