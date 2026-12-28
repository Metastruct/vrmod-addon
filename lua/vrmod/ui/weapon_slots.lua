if SERVER then return end

--[[

	The weapon menu as columns around the hand: one for every weapon slot that has something in it, side by side.
	The hand starts in the middle. Move it towards a weapon, the nearest one is chosen. Letting go of the button takes it,
	letting go in the middle takes nothing.
	The first weapon of a slot is one step up, the second one step down, the third two steps up and so on, so that the
	first ones are always near. It stays where and how it opened, only the hand moves to the weapon.
	From behind the text is turned around, and what is chosen turns to the eyes when all is seen from the side.

	vrmod_weapon_slots_lock 0: it turns with the hand like the quick menu, the hand always points straight at it.
	vrmod_weapon_slots 0 brings the old window back. To replace the whole menu use VRMod_WeaponMenuOpen, see weapon_select.lua

	hook VRMod_BuildWeaponSlots(columns)	columns[k] = { title, items }, from left to right, change them as you like. Items:
						weapon		the entity
						title		its name
						icon		path of an image
						ammo		text, or a function that returns it
						func		instead of weapon: runs when it is chosen
						color		of its tile, the text gets dark or light to fit. A weapon can also
								bring its own: SWEP.VRMenuColor = Color(255, 200, 200)
	hook VRMod_DrawWeaponSlotItem(item, x, y, w, h, selected, active)
						return true to draw the tile of one weapon yourself, with surface and draw. x and y are
						its middle. selected: under the hand, it is larger then. active: it is held now
	hook VRMod_PostDrawWeaponSlots(columns, selected, left, top, right, bottom)
						draw what you like with surface and draw. 0, 0 is the middle, the rest is the edge of
						the columns. weapon_status.lua uses it for health and ammo, above top
	hook VRMod_DrawWeaponSlots(columns, selected, pos, ang, tip)
						return true to draw it yourself. selected: item or nil. pos and ang: the middle, for cam.Start3D2D.
						item.x and item.y: where it is from there, in units to the right and up. tip: the hand there.
						Its front is ang:Up(), the eyes can also be behind it

--]]

local session = vrmod.state.session

local _, settings = vrmod.AddCallbackedConvar("vrmod_weapon_slots", nil, "1", nil, nil, nil, nil, tobool)
vrmod.AddCallbackedConvar("vrmod_weapon_slots_lock", nil, "1", nil, nil, nil, nil, tobool)
vrmod.AddCallbackedConvar("vrmod_weapon_colors", nil, "1", nil, nil, nil, nil, tobool)

local rowHeight, tallest, widest = 2.2, 15, 24 --units, more than tallest up or down is pushed together, and columns get narrower
local narrowColumn, wideColumn = 4.2, 5.6
local forward = 6 --it is drawn this far in front of the hand, like the quick menu, so that the hand doesn't cover it
local gain = 1.5 --the point moves this much further than the hand
local middle = 1.4 --units of the point, about 2.5 cm of the hand: nothing is chosen there
local flat = 0.45 --seen from the side: cosine of the angle between the plane and the eyes
local margin = 0.35 --units, another one has to be this much nearer, so that it doesn't flicker
local scale = 0.03

local colText, colDim = Color(240,242,247), Color(160,166,180)
local colTile, colActive, colSelected = Color(20,22,30,225), Color(35,110,70,235), Color(45,125,220,250)
local colLine = Color(200,205,215,110)
local colDark, colHeld = Color(25,27,35), Color(60,200,115)
local colHands = Color(247,228,170)
local colors = { --what everybody has all the time, so that it is found quickly
	weapon_physgun = Color(165,205,247), weapon_physcannon = Color(250,205,160), weapon_crowbar = Color(245,175,175),
	gmod_tool = Color(178,230,185), gmod_camera = Color(212,190,242),
}

local columns, columnWidth, height
local selected
local localMiddle --where the hand was, relative to the play space, so that it comes along when walking and turning
local lockedPos, lockedAng --the plane, also relative to the play space. nil without vrmod_weapon_slots_lock
local tipX, tipY = 0, 0

local function Ammo(weapon)
	return function()
		if not IsValid(weapon) then return "" end
		local clip, kind = weapon:Clip1(), weapon:GetPrimaryAmmoType()
		if clip < 0 and kind < 0 then return "" end
		local reserve = kind >= 0 and LocalPlayer():GetAmmoCount(kind) or 0
		return clip >= 0 and clip.." / "..reserve or tostring(reserve)
	end
end

local function UsableColor(color)
	return istable(color) and isnumber(color.r) and isnumber(color.g) and isnumber(color.b)
end

local function WeaponColor(weapon)
	if UsableColor(weapon.VRMenuColor) then return weapon.VRMenuColor end
	return colors[weapon:GetClass()] or vrmod.IsEmptyHands(weapon) and colHands or nil
end

local function Build()
	local slots, list = {}, {}
	for _,weapon in ipairs(LocalPlayer():GetWeapons()) do
		local slot = weapon:GetSlot()
		if not slots[slot] then
			slots[slot] = { title = tostring(slot+1), slot = slot, items = {} }
			list[#list+1] = slots[slot]
		end
		local items = slots[slot].items
		items[#items+1] = { weapon = weapon, title = language.GetPhrase(weapon:GetPrintName()), icon = session.GetWeaponIcon(weapon:GetClass()),
			ammo = Ammo(weapon), order = weapon:GetSlotPos(), color = WeaponColor(weapon) }
	end
	table.sort(list, function(a, b) return a.slot < b.slot end)
	for _,v in ipairs(list) do
		table.sort(v.items, function(a, b)
			if a.order ~= b.order then return a.order < b.order end
			return a.weapon:EntIndex() < b.weapon:EntIndex()
		end)
	end
	ProtectedCall(function() hook.Run("VRMod_BuildWeaponSlots", list) end) --an error must not take the weapons away
	for k = #list,1,-1 do
		if #list[k].items == 0 then
			table.remove(list, k)
		end
	end
	local rows = 1
	for _,v in ipairs(list) do
		for _,item in ipairs(v.items) do
			item.color = UsableColor(item.color) and item.color or nil
		end
		rows = math.max(rows, math.ceil(#v.items/2))
	end
	height = math.min(rowHeight, tallest/rows)
	columnWidth = math.Clamp(widest/#list, narrowColumn, wideColumn)
	for k,v in ipairs(list) do
		v.x = (k-(#list+1)/2)*columnWidth
		for i,item in ipairs(v.items) do
			item.row = i%2 == 1 and (i+1)/2 or -i/2
			item.x, item.y = v.x, item.row*height
		end
	end
	return list
end

--the middle, and the angle of the plane: Forward() = right, Right() = down, both of the hand. It is
--straight in front of it, so moving towards it changes nothing
local function Plane()
	if lockedPos then return LocalToWorld(lockedPos, lockedAng, session.origin, session.originAngle) end
	local pos = LocalToWorld(localMiddle, Angle(), session.origin, session.originAngle)
	local hand = session.tracking.pose_righthand.ang
	return pos + hand:Forward()*forward, hand:Right():AngleEx(-hand:Forward())
end

local function Update()
	local pos, ang = Plane()
	local offset = session.tracking.pose_righthand.pos - pos
	tipX, tipY = offset:Dot(ang:Forward())*gain, -offset:Dot(ang:Right())*gain
	--the nearest one, but nothing around the middle
	local item, itemDistance
	if math.sqrt(tipX*tipX + tipY*tipY) > middle - (selected and margin or 0) then
		for _,v in ipairs(columns) do
			for _,other in ipairs(v.items) do
				local distance = math.sqrt((tipX-other.x)^2 + (tipY+0.1-other.y)^2) - (other == selected and margin or 0) --the first one of a slot if it is only sideways
				if not item or distance < itemDistance then
					item, itemDistance = other, distance
				end
			end
		end
	end
	if item ~= selected then
		selected = item
		if item then
			vrmod.MenuFeedback("hover")
		end
	end
end

function session.IsWeaponSlotsOpen()
	return columns ~= nil
end

--false if it is turned off or there is nothing to choose
function session.WeaponSlotsOpen()
	local hand, hmd = session.tracking.pose_righthand, session.tracking.hmd
	if not settings.vrmod_weapon_slots or columns or not hand or not hmd then return false end
	local list = Build()
	if #list == 0 then return false end
	columns = list
	localMiddle = WorldToLocal(hand.pos, Angle(), session.origin, session.originAngle)
	selected, lockedPos = nil, nil
	if settings.vrmod_weapon_slots_lock then
		local pos, ang = Plane()
		lockedPos, lockedAng = WorldToLocal(pos, ang, session.origin, session.originAngle)
	end
	Update()
	vrmod.MenuFeedback("click")
	return true
end

--the item under the hand or nil
function session.WeaponSlotsSelected()
	return selected
end

function session.WeaponSlotsClose()
	columns, selected = nil, nil
end

hook.Add("VRMod_PreRender","vrmod_weapon_slots",function()
	if columns and session.tracking.pose_righthand then
		Update()
	end
end)

--drawing

local materials = {}
local function Icon(path)
	materials[path] = materials[path] or Material(path)
	return materials[path]
end

--cuts off what doesn't fit
local fitted = {}
local function Fit(text, width)
	local id = height.." "..width.." "..text --the height decides the font
	if not fitted[id] then
		local short = text
		while #short > 1 and surface.GetTextSize(short == text and text or short.."...") > width do
			short = string.sub(short, 1, utf8.offset(short, -1)-1)
		end
		fitted[id] = short == text and text or short.."..."
	end
	return fitted[id]
end

local mirror = 1 ---1 when it is seen from behind

local function DrawItem(item, big, centered)
	local w, h = (columnWidth-0.2)/scale, (height-0.15)/scale
	local x, y = item.x*mirror/scale, -item.y/scale
	if centered then
		x, y = 0, 0
	end
	local ammo = ""
	local font = (big or h >= 40) and "vrmod_menu_text" or "vrmod_menu_small"
	surface.SetFont(font)
	if big then
		ammo = isfunction(item.ammo) and item.ammo() or item.ammo or ""
		h = math.max(h, 60)
		w = math.max(w, surface.GetTextSize(item.title)+62, 150)
	end
	local active = item.weapon and item.weapon == LocalPlayer():GetActiveWeapon()
	local replaced
	ProtectedCall(function() replaced = hook.Run("VRMod_DrawWeaponSlotItem", item, x, y, w, h, big or false, active or false) end)
	if replaced == true then return end
	surface.SetFont(font) --the hook can have changed it
	local color = not big and settings.vrmod_weapon_colors and item.color or nil
	local text = color and color.r*0.3 + color.g*0.59 + color.b*0.11 > 130 and colDark or colText
	if color and active then
		draw.RoundedBox(8, x-w/2-1, y-h/2-1, w+2, h+2, colHeld)
		draw.RoundedBox(6, x-w/2+4, y-h/2+4, w-8, h-8, color)
	else
		draw.RoundedBox(8, x-w/2, y-h/2, w, h, big and colSelected or color or active and colActive or colTile)
	end
	local size = math.min(h-8, big and 40 or 28)
	if item.icon then
		surface.SetDrawColor(255,255,255,255)
		surface.SetMaterial(Icon(item.icon))
		surface.DrawTexturedRect(x-w/2+6, y-size/2, size, size)
	end
	local left = item.icon and size+12 or 8
	draw.SimpleText(big and item.title or Fit(item.title, w-left-4), font, x-w/2+left, y - (ammo ~= "" and 11 or 0), text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	if ammo ~= "" then
		draw.SimpleText(ammo, "vrmod_menu_small", x-w/2+left, y+15, colText, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
end

--after the hands and the weapon, like the quick menu
hook.Add("PreDrawEffects","vrmod_weapon_slots",function()
	if not columns or not session.active or EyePos() ~= session.view.origin then return end
	local pos, ang = Plane()
	local tip = pos + ang:Forward()*tipX - ang:Right()*tipY
	if hook.Run("VRMod_DrawWeaponSlots", columns, selected, pos, ang, tip) == true then return end
	local eyes = (session.tracking.hmd.pos - pos):GetNormalized()
	local facing = ang:Up():Dot(eyes)
	mirror = facing < 0 and -1 or 1
	local drawAng = mirror < 0 and (-ang:Forward()):AngleEx(-ang:Up()) or ang
	local toEyes = selected and math.abs(facing) < flat
	cam.IgnoreZ(true)
	cam.Start3D2D(pos, drawAng, scale)
		local first, last = columns[1].x/scale, columns[#columns].x/scale --the same on both sides
		local top, bottom = 0, 0
		surface.SetDrawColor(colLine)
		surface.DrawRect(first-60, -1, last-first+120, 2)
		for k,v in ipairs(columns) do
			draw.SimpleText(v.title, "vrmod_menu_text", v.x*mirror/scale, 0, selected and selected.x == v.x and colText or colDim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			for _,item in ipairs(v.items) do
				top, bottom = math.min(top, -item.y/scale), math.max(bottom, -item.y/scale)
				if item ~= selected then
					DrawItem(item)
				end
			end
		end
		top, bottom = top - height/scale/2 - 10, bottom + height/scale/2
		local side = columnWidth/scale/2
		if selected and not toEyes then --in front of the others
			DrawItem(selected, true)
		end
		ProtectedCall(function() hook.Run("VRMod_PostDrawWeaponSlots", columns, selected, first-side, top, last+side, bottom) end)
		draw.RoundedBox(6, tipX*mirror/scale-6, -tipY/scale-6, 12, 12, colText)
	cam.End3D2D()
	if toEyes then
		local at = pos + ang:Forward()*selected.x - ang:Right()*selected.y
		local view = (at - session.tracking.hmd.pos):Angle()
		cam.Start3D2D(at, Angle(0, view.yaw-90, 90-math.NormalizeAngle(view.pitch)), scale)
			DrawItem(selected, true, true)
		cam.End3D2D()
	end
	cam.IgnoreZ(false)
end)
