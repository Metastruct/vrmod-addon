if SERVER then return end

--[[

	The weapon menu as columns in front of the hand: one for every weapon slot that has something in it, side by side.
	The hand starts in the middle. Move it up or down to a weapon, and sideways to another slot. Letting go of the button
	takes the weapon, letting go at the height of the start takes nothing.
	The first weapon of a slot is one step up, the second one step down, the third two steps up and so on, so that the
	first ones are always near.

	vrmod_weapon_slots 0 brings the old window back. To replace the whole menu use VRMod_WeaponMenuOpen, see weapon_select.lua

	hook VRMod_BuildWeaponSlots(columns)	columns[k] = { title, items }, from left to right, change them as you like. Items:
						weapon		the entity
						title		its name
						icon		path of an image
						ammo		text, or a function that returns it
						func		instead of weapon: runs when it is chosen
	hook VRMod_DrawWeaponSlots(columns, selected, pos, ang, tip)
						return true to draw it yourself. selected: item or nil. pos and ang: the middle, for cam.Start3D2D.
						item.x and item.y: where it is from there, in units to the right and up. tip: the hand there

--]]

local session = vrmod.state.session

local _, settings = vrmod.AddCallbackedConvar("vrmod_weapon_slots", nil, "1", nil, nil, nil, nil, tobool)

local forward = 6 --it is drawn this far in front of the hand, which would cover it
local columnWidth, rowHeight, tallest = 4.2, 1.9, 15 --units, more than tallest up or down is pushed together
local gain = 1.5 --the point moves this much further than the hand
local margin = 0.2 --of a column or row: another one has to be this much nearer, so that it doesn't flicker
local scale = 0.03

local colText, colDim = Color(240,242,247), Color(160,166,180)
local colTile, colActive, colSelected = Color(20,22,30,225), Color(35,110,70,235), Color(45,125,220,250)
local colLine = Color(200,205,215,110)

local columns, height
local column, row, selected
local localStart, localCenter, localAng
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
			ammo = Ammo(weapon), order = weapon:GetSlotPos() }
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
		rows = math.max(rows, math.ceil(#v.items/2))
	end
	height = math.min(rowHeight, tallest/rows)
	for k,v in ipairs(list) do
		v.x = (k-(#list+1)/2)*columnWidth
		for i,item in ipairs(v.items) do
			item.row = i%2 == 1 and (i+1)/2 or -i/2
			item.x, item.y = v.x, item.row*height
		end
	end
	return list
end

--an item of the column, the last one if the hand is further than that
local function ItemAt(k, r)
	local best
	for _,item in ipairs(columns[k].items) do
		if r > 0 and item.row > 0 and item.row <= r or r < 0 and item.row < 0 and item.row >= r then
			if not best or math.abs(item.row) > math.abs(best.row) then
				best = item
			end
		end
	end
	return best
end

local function Update()
	local start = LocalToWorld(localStart, localAng, session.origin, session.originAngle)
	local _, ang = LocalToWorld(localCenter, localAng, session.origin, session.originAngle)
	local offset = session.tracking.pose_righthand.pos - start
	tipX, tipY = offset:Dot(ang:Forward())*gain, -offset:Dot(ang:Right())*gain
	--sideways
	local best, bestDistance
	for k,v in ipairs(columns) do
		local distance = math.abs(tipX-v.x) - (k == column and margin*columnWidth or 0)
		if not best or distance < bestDistance then
			best, bestDistance = k, distance
		end
	end
	--up and down
	local r = math.Round(tipY/height)
	if r ~= row and math.abs(tipY/height-row) < 0.5+margin then
		r = row
	end
	column, row = best, r
	local item = ItemAt(column, row)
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
	local yaw = hmd.ang.yaw
	local ang = Angle(0,yaw-90,90) --Forward() = right, Right() = down, Up() = towards the player
	localStart, localAng = WorldToLocal(hand.pos, ang, session.origin, session.originAngle)
	localCenter = WorldToLocal(hand.pos + Angle(0,yaw,0):Forward()*forward, ang, session.origin, session.originAngle)
	row, selected = 0, nil
	column = math.ceil(#list/2)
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
	local id = width.." "..text
	if not fitted[id] then
		local short = text
		while #short > 1 and surface.GetTextSize(short == text and text or short.."...") > width do
			short = string.sub(short, 1, utf8.offset(short, -1)-1)
		end
		fitted[id] = short == text and text or short.."..."
	end
	return fitted[id]
end

local function DrawItem(item, big)
	local w, h = (columnWidth-0.2)/scale, (height-0.15)/scale
	local x, y = item.x/scale, -item.y/scale
	local ammo = ""
	surface.SetFont("vrmod_menu_small")
	if big then
		ammo = isfunction(item.ammo) and item.ammo() or item.ammo or ""
		surface.SetFont("vrmod_menu_text")
		h = math.max(h, 60)
		w = math.max(w, surface.GetTextSize(item.title)+62, 150)
	end
	local active = item.weapon and item.weapon == LocalPlayer():GetActiveWeapon()
	draw.RoundedBox(8, x-w/2, y-h/2, w, h, big and colSelected or active and colActive or colTile)
	local size = math.min(h-8, 40)
	if item.icon then
		surface.SetDrawColor(255,255,255,255)
		surface.SetMaterial(Icon(item.icon))
		surface.DrawTexturedRect(x-w/2+6, y-size/2, size, size)
	end
	local left = item.icon and size+12 or 8
	draw.SimpleText(big and item.title or Fit(item.title, w-left-4), big and "vrmod_menu_text" or "vrmod_menu_small", x-w/2+left, y - (ammo ~= "" and 11 or 0), colText, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	if ammo ~= "" then
		draw.SimpleText(ammo, "vrmod_menu_small", x-w/2+left, y+15, colText, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
end

--after the hands and the weapon, like the quick menu
hook.Add("PreDrawEffects","vrmod_weapon_slots",function()
	if not columns or not session.active or EyePos() ~= session.view.origin then return end
	local pos, ang = LocalToWorld(localCenter, localAng, session.origin, session.originAngle)
	local tip = pos + ang:Forward()*tipX - ang:Right()*tipY
	if hook.Run("VRMod_DrawWeaponSlots", columns, selected, pos, ang, tip) == true then return end
	cam.IgnoreZ(true)
	cam.Start3D2D(pos, ang, scale)
		local first, last = columns[1].x/scale, columns[#columns].x/scale
		surface.SetDrawColor(colLine)
		surface.DrawRect(first-60, -1, last-first+120, 2)
		for k,v in ipairs(columns) do
			draw.SimpleText(v.title, "vrmod_menu_text", v.x/scale, 0, k == column and colText or colDim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			for _,item in ipairs(v.items) do
				if item ~= selected then
					DrawItem(item)
				end
			end
		end
		if selected then --in front of the others
			DrawItem(selected, true)
		end
		draw.RoundedBox(6, tipX/scale-6, -tipY/scale-6, 12, 12, colText)
	cam.End3D2D()
	cam.IgnoreZ(false)
end)
