if SERVER then return end

--[[

	Favourite weapons in the quick menu: hold the menu button, move the hand back to "Weapons" and wait a moment, then
	move it to a weapon. Forward is the weapon that was in the hand before.
	Letting go of "Weapons" at once opens the menu with all weapons.
	They are chosen on the page "Quick menu" of the main menu.

	vrmod_favourite_weapons		the classes for up, right, left, down, forward and back. "-" is nothing, "last" the weapon
								that was in the hand before and "all" the menu with all weapons. With slashes there are
								more choices for a place, the first one that the player has is taken:
								weapon_pistol/weapon_crowbar

	hook VRMod_FavouriteWeapons(weapons)	weapons.up = "weapon_pistol" and so on, change it as you like
	The hook VRMod_BuildQuickSubMenu("vrmod_custom", items) changes the finished menu, see quick_menu.lua

--]]

local session = vrmod.state.session

local directions = { "up", "right", "left", "down", "forward", "back" }
local names = { up = "Up", right = "Right", left = "Left", down = "Down", forward = "Forward", back = "Back" }
local default = "weapon_vrmod_empty weapon_physgun gmod_tool weapon_pistol/weapon_crowbar last weapon_physcannon"
local favourites = CreateClientConVar("vrmod_favourite_weapons", default)

local titles = { last = "Last weapon", all = "All weapons", gmod_tool = "Tool gun", weapon_vrmod_empty = "Hands", weapon_physgun = "Physics gun", weapon_physcannon = "Gravity gun", weapon_pistol = "Pistol", weapon_crowbar = "Crowbar" }
local icons = { gmod_tool = "icon16/wand.png", weapon_vrmod_empty = "icon16/user.png" }

local function Weapon(class) --the hands can be those of another addon, see vrmod.GetEmptyHands
	return class == "weapon_vrmod_empty" and vrmod.GetEmptyHands() or LocalPlayer():GetWeapon(class)
end

local function Title(class)
	if not titles[class] then
		local weapon = LocalPlayer():GetWeapon(class)
		local name = IsValid(weapon) and weapon:GetPrintName()
		if not name then
			local known = list.GetForEdit("Weapon")[class] --not list.Get, that copies all of it
			name = known and known.PrintName or class
		end
		titles[class] = language.GetPhrase(name)
	end
	return titles[class]
end

local function Icon(class)
	if not icons[class] then
		local path = "entities/"..class..".png"
		icons[class] = file.Exists("materials/"..path, "GAME") and path or vrmod.IsEmptyHands(LocalPlayer():GetWeapon(class)) and icons.weapon_vrmod_empty or "icon16/gun.png"
	end
	return icons[class]
end

session.GetWeaponIcon = Icon

local function Get()
	local weapons = {}
	local classes = string.Explode(" ", favourites:GetString())
	for k,direction in ipairs(directions) do
		local class = classes[k]
		if class and class ~= "" and class ~= "-" then
			weapons[direction] = class
		end
	end
	return weapons
end

local function Split(classes)
	return string.Explode("/", classes or "")
end

--choice is 1 or 2, those after that stay as they are
local function Set(direction, choice, class)
	local weapons, places = Get(), {}
	local choices = Split(weapons[direction])
	choices[choice] = class or ""
	for k = #choices,1,-1 do
		if choices[k] == nil or choices[k] == "" then
			table.remove(choices, k)
		end
	end
	weapons[direction] = choices[1] and table.concat(choices, "/")
	for k,v in ipairs(directions) do
		places[k] = weapons[v] or "-"
	end
	favourites:SetString(table.concat(places, " "))
end

local function Item(class)
	if class == "all" then
		return { id = "all", title = titles.all, icon = "icon16/gun.png", func = function() VRUtilWeaponMenuOpen() end }
	end
	local last = class == "last"
	local weapon = last and session.GetPreviousWeapon() or not last and Weapon(class)
	if not IsValid(weapon) then return end --its place stays empty, the others don't move
	return { id = class, title = last and "Last: "..Title(weapon:GetClass()) or Title(class), icon = last and "icon16/arrow_undo.png" or Icon(class),
		state = function() return LocalPlayer():GetActiveWeapon() == weapon end,
		func = function()
			if IsValid(weapon) then
				input.SelectWeapon(weapon)
			end
		end,
	}
end

local function Items()
	local weapons, items = Get(), {}
	hook.Run("VRMod_FavouriteWeapons", weapons)
	for direction,class in pairs(weapons) do
		for _,choice in ipairs(Split(class)) do
			items[direction] = Item(choice)
			if items[direction] then break end
		end
		if not items[direction] and string.find("/"..class.."/", "/last/", 1, true) then
			items[direction] = Item("all") --there is no last weapon yet
		end
	end
	return items
end

--for the place in the quick menu that the player can choose, see quick_menu_custom.lua
function session.FavouriteWeaponsItem()
	return { title = "Weapons", icon = "icon16/gun.png", order = 5, items = Items,
		visible = function() return not LocalPlayer():InVehicle() end,
		func = function() VRUtilWeaponMenuOpen() end,
	}
end

--the page: a place is picked, then the weapon for it

local editing, editingChoice = "up", 1

local function AddPlace(k, direction)
	vrmod.AddMenuItem("vrmod_favourite_"..direction, { page = "quickmenu", order = 200+k, group = "Favourite weapons: choose a place",
		title = function()
			local text = {}
			for k,class in ipairs(Split(Get()[direction])) do
				text[k] = class == "" and "nothing" or Title(class)
			end
			return names[direction]..": "..table.concat(text, " / ")
		end,
		icon = "icon16/bullet_go.png", keepOpen = true,
		state = function() return editing == direction end,
		func = function() editing = direction end,
	})
end

local function AddChoice(choice, title)
	vrmod.AddMenuItem("vrmod_favourite_choice_"..choice, { title = title, page = "quickmenu", order = 250+choice, icon = "icon16/bullet_go.png",
		group = "Which choice", keepOpen = true,
		state = function() return editingChoice == choice end,
		func = function() editingChoice = choice end,
	})
end

local added = {}

local function AddWeapon(class, title, icon, order)
	local id = "vrmod_favourite_weapon_"..(class or "")
	added[#added+1] = id
	vrmod.AddMenuItem(id, { title = title, icon = icon, page = "quickmenu", order = order, group = "and the weapon for it", keepOpen = true,
		state = function() return (Split(Get()[editing])[editingChoice] or "") == (class or "") end,
		func = function() Set(editing, editingChoice, class) end,
	})
end

hook.Add("VRMod_BuildMenu","vrmod_favourite_weapons",function()
	for _,id in ipairs(added) do
		vrmod.RemoveMenuItem(id)
	end
	added = {}
	for k,direction in ipairs(directions) do
		AddPlace(k, direction)
	end
	AddChoice(1, "First choice")
	AddChoice(2, "If I don't have that")
	local classes, sorted = {}, {}
	for _,weapon in ipairs(LocalPlayer():GetWeapons()) do
		classes[vrmod.IsEmptyHands(weapon) and "weapon_vrmod_empty" or weapon:GetClass()] = true
	end
	for _,place in pairs(Get()) do --also those that are chosen but not there now
		for _,class in ipairs(Split(place)) do
			classes[class] = true
		end
	end
	for class in pairs(classes) do
		if class ~= "last" and class ~= "all" and class ~= "" then
			sorted[#sorted+1] = { class = class, title = Title(class) }
		end
	end
	table.sort(sorted, function(a, b) return a.title < b.title end)
	for k,v in ipairs(sorted) do
		AddWeapon(v.class, v.title, Icon(v.class), 300+k)
	end
	AddWeapon("last", titles.last, "icon16/arrow_undo.png", 997)
	AddWeapon("all", titles.all, "icon16/application_view_tile.png", 998)
	AddWeapon(nil, "Nothing", "icon16/cross.png", 999)
end)
