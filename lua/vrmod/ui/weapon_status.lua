if SERVER then return end

--[[

	Health, suit and ammo above the weapon columns, see weapon_slots.lua. It only uses the hook VRMod_PostDrawWeaponSlots, so
	it is also an example of how to add something there yourself.

	vrmod_weapon_status 0 turns it off
	hook VRMod_WeaponStatus(status)		when the menu opens. A list, change it as you like:
										status[#status+1] = { title = "Money", value = "100" }
						title		text
						value		text, or a function that returns it. With nil it is left out
						color		of the value, or a function that returns it
	hook VRMod_DrawWeaponStatus(status, left, top, right, bottom)
										return true to draw it yourself, the numbers are those of VRMod_PostDrawWeaponSlots

--]]

local _, settings = vrmod.AddCallbackedConvar("vrmod_weapon_status", nil, "1", nil, nil, nil, nil, tobool)

local tileHeight, gap = 40, 6
local colTile, colTitle = Color(20,22,30,225), Color(160,166,180)
local colValue, colLow = Color(255,215,70), Color(255,80,70)

local status, statusColumns

local function Reserve(kind)
	return kind >= 0 and LocalPlayer():GetAmmoCount(kind) or nil
end

local function Ammo()
	local weapon = LocalPlayer():GetActiveWeapon()
	if not IsValid(weapon) then return end
	local clip, reserve = weapon:Clip1(), Reserve(weapon:GetPrimaryAmmoType())
	return clip >= 0 and clip.." / "..(reserve or 0) or reserve
end

local function AltAmmo()
	local weapon = LocalPlayer():GetActiveWeapon()
	return IsValid(weapon) and Reserve(weapon:GetSecondaryAmmoType()) or nil
end

local function Build()
	local list = {
		{ title = "Health", value = function() return LocalPlayer():Health() end, color = function() return LocalPlayer():Health() > 19 and colValue or colLow end },
		{ title = "Suit", value = function() return LocalPlayer():Armor() end },
		{ title = "Ammo", value = Ammo },
		{ title = "Alt", value = AltAmmo },
	}
	ProtectedCall(function() hook.Run("VRMod_WeaponStatus", list) end)
	return list
end

hook.Add("VRMod_PostDrawWeaponSlots","vrmod_weapon_status",function(columns, selected, left, top, right, bottom)
	if not settings.vrmod_weapon_status then return end
	if columns ~= statusColumns then --opened again
		status, statusColumns = Build(), columns
	end
	if hook.Run("VRMod_DrawWeaponStatus", status, left, top, right, bottom) == true then return end
	surface.SetFont("vrmod_menu_text")
	local tiles, total = {}, -gap
	for _,v in ipairs(status) do
		local value = v.value
		if isfunction(value) then
			value = value()
		end
		if value ~= nil then
			local tile = { title = v.title or "", value = tostring(value), color = isfunction(v.color) and v.color() or v.color or colValue }
			tile.titleWidth = surface.GetTextSize(tile.title)
			tile.width = tile.titleWidth + surface.GetTextSize(tile.value) + 30
			tiles[#tiles+1], total = tile, total + tile.width + gap
		end
	end
	local x, y = (left+right-total)/2, top - tileHeight - gap
	for _,v in ipairs(tiles) do
		draw.RoundedBox(8, x, y, v.width, tileHeight, colTile)
		draw.SimpleText(v.title, "vrmod_menu_text", x+10, y+tileHeight/2, colTitle, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		draw.SimpleText(v.value, "vrmod_menu_text", x+v.titleWidth+20, y+tileHeight/2, v.color, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		x = x + v.width + gap
	end
end)
