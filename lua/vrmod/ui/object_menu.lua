if SERVER then return end

--The menu of an object, which is opened with a right click in the context menu outside of vr: point at the object with
--the tool gun or the physics gun and choose "Object menu" in the quick menu.

local session = vrmod.state.session

local weapons = { gmod_tool = true, weapon_physgun = true }
local ent, trace

local function FindObject()
	ent, trace = nil, nil
	local wep = LocalPlayer():GetActiveWeapon()
	if not properties or not IsValid(wep) or not weapons[wep:GetClass()] then return end
	--where the weapon points, like in input/locomotion.lua
	local hand, muzzle = session.tracking.pose_righthand, session.viewModelMuzzle
	local useMuzzle = muzzle and not (session.currentvmi and session.currentvmi.wrongMuzzleAng)
	ent, trace = properties.GetHovered(useMuzzle and muzzle.Pos or hand.pos, (useMuzzle and muzzle.Ang or hand.ang):Forward())
	return IsValid(ent)
end

local function OpenObjectMenu()
	if not IsValid(ent) then return end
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
vrmod.AddQuickMenuItem("vrmod_object", { title = "Object menu", icon = "icon16/application_view_list.png", direction = "forward", order = 20,
	visible = FindObject,
	func = OpenObjectMenu,
})
