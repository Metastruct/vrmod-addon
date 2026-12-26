if SERVER then return end

--[[

	The quick menu: hold the menu button and it appears at the hand, with up to six axes and something to choose at the
	end of each. Move the hand along one and let go. Letting go in the middle cancels.
	The axes always turn with the hand, so "up" is the same gesture however the wrist is held, and every direction
	has its own notes and vibration: it works without looking.

	vrmod.AddQuickMenuItem(id, item)	an item with the same id is replaced
		title		text, or a function that returns it
		icon		path of an image, for example "icon16/bug.png"
		direction	"up", "down", "left", "right", "forward" or "back". Without it, or if it is taken: one that is free
		order		lower numbers choose their direction first, default 100
		func		runs when it is chosen
		visible		function, the item is only there when it returns true
		state		function, the item is lit when it returns true
		notes		pitches (100 is normal) that are played when it is reached, instead of those of the direction
	vrmod.RemoveQuickMenuItem(id)

	hook VRMod_BuildQuickMenu(items)	when it opens. items[direction] = item, change it as you like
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
local threshold = 2.2 --how far from the middle something is chosen, about 5 cm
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
local localPos --relative to the play space, so that it comes along when walking and turning
local pos, ang, tip

function vrmod.AddQuickMenuItem(id, item)
	registered[id] = item
end

function vrmod.RemoveQuickMenuItem(id)
	registered[id] = nil
end

local function Build()
	local list = {}
	for id,item in pairs(registered) do
		if not item.visible or item.visible() then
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
		for _,direction in ipairs(directionOrder) do
			if not out[direction] then
				out[direction] = item
				break
			end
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
	selected = direction
	local item = items[direction]
	if hook.Run("VRMod_QuickMenuSelect", direction, item) == true then return end
	if item then
		PlayNotes(item.notes or notes[direction])
	else
		StopNotes()
		Pulse(0.02, 60, 0.4) --back in the middle
	end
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
	local hand = session.tracking.pose_righthand
	pos, ang, tip = hand.pos, hand.ang, hand.pos
	localPos = WorldToLocal(pos, Angle(), session.origin, session.originAngle)
	vrmod.MenuFeedback("click")
	return true
end

function session.QuickMenuClose(choose)
	local item = items and choose and selected and items[selected]
	StopNotes()
	items, selected = nil, nil
	if not item then return end
	vrmod.MenuFeedback("click")
	if item.func then
		item.func()
	end
end

hook.Add("VRMod_PreRender","vrmod_quick_menu",function()
	if not items then return end
	local hand = session.tracking.pose_righthand
	pos = LocalToWorld(localPos, Angle(), session.origin, session.originAngle)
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

hook.Add("PostDrawTranslucentRenderables","vrmod_quick_menu",function(depth, sky)
	if depth or sky or not items or not session.active or EyePos() ~= session.view.origin then return end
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
vrmod.AddQuickMenuItem("vrmod_flashlight", { title = "Flashlight", icon = "icon16/lightbulb.png", direction = "left", order = 10,
	state = function() return session.IsFlashlightOn() end,
	func = function() LocalPlayer():ConCommand("impulse 100") end,
})
vrmod.AddQuickMenuItem("vrmod_voice", { icon = "icon16/sound.png", direction = "down", order = 10,
	title = function() return vrmod.IsMicrophoneOn() and "Voice off" or "Voice on" end,
	state = function() return vrmod.IsMicrophoneOn() end,
	func = function() vrmod.SetMicrophone(not vrmod.IsMicrophoneOn()) end,
})
--it takes all clicks while it is open on the desktop, see ui/focus_hint.lua
vrmod.AddQuickMenuItem("vrmod_gameui", { title = "Close game menu", icon = "icon16/cross.png", direction = "forward", order = 5,
	visible = function() return gui.IsGameUIVisible() end,
	func = function() gui.HideGameUI() end,
})
