if SERVER then return end

--The menu of an object, which is opened with a right click in the context menu outside of vr: point at anything that has
--one, also at players, and choose "Object menu" in the quick menu. With every weapon but the gravity gun.
--
--	hook VRMod_ObjectMenu(ent, trace, weapon)	return false to not offer it, true to offer it also with an empty menu or
--												the gravity gun. weapon can be NULL

local session = vrmod.state.session

local notWith = { weapon_physcannon = true }
local ent, trace

local function HasMenu(object)
	for _,property in pairs(properties.List) do
		if not property.Filter then continue end
		local ok, wanted = pcall(property.Filter, property, object, LocalPlayer())
		if ok and wanted then return true end
	end
	return false
end

local function FindObject()
	ent, trace = nil, nil
	if not properties then return end
	local wep = LocalPlayer():GetActiveWeapon()
	--where the weapon points, like in input/locomotion.lua
	local hand, muzzle = session.tracking.pose_righthand, session.viewModelMuzzle
	local useMuzzle = muzzle and not (session.currentvmi and session.currentvmi.wrongMuzzleAng)
	ent, trace = properties.GetHovered(useMuzzle and muzzle.Pos or hand.pos, (useMuzzle and muzzle.Ang or hand.ang):Forward())
	if not IsValid(ent) then return false end
	local wanted = hook.Run("VRMod_ObjectMenu", ent, trace, wep)
	if wanted ~= nil then return wanted end
	return not (IsValid(wep) and notWith[wep:GetClass()]) and HasMenu(ent)
end

local function Title()
	return IsValid(ent) and ent:IsPlayer() and ent:Nick() or "Object menu"
end

--"Edit Properties" and others put their window into the context menu, which is not open here
local function OpenContextMenuForWindows()
	local menu = g_ContextMenu
	if not IsValid(menu) or menu.vrmod_add then return end
	menu.vrmod_add = menu.Add
	function menu:Add(...)
		local window = self:vrmod_add(...)
		if session.active and not self:IsVisible() then
			timer.Simple(0, function()
				if IsValid(window) and IsValid(menu) and not menu:IsVisible() then
					session.ToggleContextMenu()
				end
			end)
		end
		return window
	end
end

local function OpenObjectMenu()
	if not IsValid(ent) then return end
	OpenContextMenuForWindows()
	--it opens at the cursor, which is anywhere now
	local mouseX, mouseY = gui.MouseX, gui.MouseY
	gui.MouseX, gui.MouseY = function() return 560 end, function() return 120 end
	ProtectedCall(function() properties.OpenEntityMenu(ent, trace) end)
	gui.MouseX, gui.MouseY = mouseX, mouseY
	--the menu button closes it
	hook.Add("VRMod_OpenQuickMenu","vrmod_object_menu",function()
		hook.Remove("VRMod_OpenQuickMenu","vrmod_object_menu")
		for _,menu in pairs(session.menus) do
			if IsValid(menu.owner) and menu.owner:GetName() == "DMenu" then
				CloseDermaMenus()
				return false
			end
		end
	end)
end

--the hand moves while choosing: visible runs when the quick menu opens, that is what counts
vrmod.AddQuickMenuItem("vrmod_object", { title = Title, icon = "icon16/application_view_list.png", direction = "forward", order = 20,
	visible = FindObject,
	func = OpenObjectMenu,
})
