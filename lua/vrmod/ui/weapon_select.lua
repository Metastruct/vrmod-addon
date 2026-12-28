if SERVER then return end

local session = vrmod.state.session

surface.CreateFont( "vrmod_HalfLife2", {
	font = "HalfLife2",
	extended = false,
	size = 50,
	weight = 0,
	blursize = 0,
	scanlines = 0,
	antialias = true,
} )
		
surface.CreateFont( "vrmod_HalfLife2Small", {
	font = "HalfLife2",
	extended = false,
	size = 25,
	weight = 0,
	blursize = 0,
	scanlines = 0,
	antialias = true,
} )
		
surface.CreateFont( "vrmod_Verdana37", {
	font = "Verdana",
	size = 37,
	weight = 600,
	antialias = true,
} )

--[[
	hook VRMod_WeaponMenuOpen()			return true if you show your own
	hook VRMod_WeaponMenuClose(select)	the button was let go, only runs then. select is false if nothing should be chosen
	hook VRMod_WeaponChosen(weapon)		return true to do something else than taking it in the hand
	hook VRMod_WeaponButtonWhileHolding(ent)	the button does nothing while the hand holds something, return true if it should
	Otherwise it is the one of weapon_slots.lua, or the window below with vrmod_weapon_slots 0.
--]]

local open = false
local style --"hook", "slots" or "window"
local releaseItem --what was pointed at when the button was let go, -1 for nothing

local function Choose(weapon)
	if not IsValid(weapon) or hook.Run("VRMod_WeaponChosen", weapon) == true then return end
	input.SelectWeapon(weapon)
end

local function OpenWindow()
	--
	local items = {}
		
	local overrides = {
		weapon_smg1 		= {label = "a", font = "vrmod_HalfLife2"},
		weapon_shotgun	= {label = "b", font = "vrmod_HalfLife2"},
		weapon_crowbar	= {label = "c", font = "vrmod_HalfLife2"},
		weapon_pistol		= {label = "d", font = "vrmod_HalfLife2"},
		weapon_357 		= {label = "e", font = "vrmod_HalfLife2"},
		weapon_crossbow	= {label = "g", font = "vrmod_HalfLife2"},
		weapon_physgun	= {label = "h", font = "vrmod_HalfLife2"},
		weapon_rpg		= {label = "i", font = "vrmod_HalfLife2"},
		weapon_bugbait	= {label = "j", font = "vrmod_HalfLife2"},
		weapon_frag		= {label = "k", font = "vrmod_HalfLife2"},
		weapon_ar2		= {label = "l", font = "vrmod_HalfLife2"},
		weapon_physcannon	= {label = "m", font = "vrmod_HalfLife2"},
		weapon_stunstick	= {label = "n", font = "vrmod_HalfLife2"},
		weapon_slam		= {label = "o", font = "vrmod_HalfLife2"},
	}
		
	for k,v in pairs(LocalPlayer():GetWeapons()) do
		local slot, slotPos = v:GetSlot(), v:GetSlotPos()
		local index = #items+1
		for i = 1, #items do
			if items[i].slot > slot or items[i].slot == slot and items[i].slotPos > slotPos then
				index = i
				break
			end
		end
		table.insert(items, index, {title = v:GetPrintName(), label = language.GetPhrase(overrides[v:GetClass()] == nil and v:GetPrintName() or overrides[v:GetClass()].label), font = (overrides[v:GetClass()] == nil and "HudSelectionText" or overrides[v:GetClass()].font), wep = v, slot = slot, slotPos = slotPos})
	end

	local currentSlot, actualSlotPos = 0, 0
	for i = 1,#items do
		if items[i].slot ~= currentSlot then
			actualSlotPos = 0
			currentSlot = items[i].slot
		end
		items[i].actualSlotPos = actualSlotPos
		actualSlotPos = actualSlotPos + 1
	end
	--
	
	local prevValues = {hoveredItem = -1, health = -1, suit = -1, clip = -1, total = -1, alt = -1}
	
	local ply = LocalPlayer()
	
	local renderCount = 0
	
	local tmp = Angle(0,session.tracking.hmd.ang.yaw-90,45) --Forward() = right, Right() = back, Up() = up (relative to panel, panel forward is looking at top of panel from middle of panel, up is normal)
	local pos, ang = WorldToLocal( session.tracking.pose_righthand.pos + tmp:Forward()*-9 + tmp:Right()*-11 + tmp:Up()*-7, tmp, session.origin, session.originAngle)
	--uid, width, height, panel, attachment, pos, ang, scale, cursorEnabled, closeFunc
	VRUtilMenuOpen("weaponmenu", 512, 512, nil, 4, pos, ang, 0.03, true, function()
		hook.Remove("PreRender","vrutil_hook_renderweaponselect")
		open = false
		session.GetHoveredWeapon = nil
		local item = items[releaseItem or prevValues.hoveredItem]
		releaseItem = nil
		if item then
			Choose(item.wep)
		end
	end)
	releaseItem = nil
	session.GetHoveredWeapon = function() return prevValues.hoveredItem end
	
	hook.Add("PreRender","vrutil_hook_renderweaponselect",function()
	
		local values = {}
		values.hoveredItem = -1
	
		local hoveredSlot, hoveredSlotPos = -1, -1
		
		if session.menuFocus == "weaponmenu" then
			hoveredSlot, hoveredSlotPos = math.floor(session.menuCursorX/86), math.floor((session.menuCursorY-114)/57)
		end
		
		for i = 1,#items do
			if items[i].slot == hoveredSlot and items[i].actualSlotPos == hoveredSlotPos then
				values.hoveredItem = i
				break
			end
		end
		
		if values.hoveredItem ~= prevValues.hoveredItem and values.hoveredItem > 0 then
			vrmod.MenuFeedback("hover")
		end
		
		values.health, values.suit = ply:Health(), ply:Armor()
		values.clip, values.total, values.alt = 0, 0, 0
		local wep = ply:GetActiveWeapon()
		if IsValid(wep) then
			values.clip, values.total, values.alt = wep:Clip1(), ply:GetAmmoCount(wep:GetPrimaryAmmoType()), ply:GetAmmoCount(wep:GetSecondaryAmmoType())
		end
		
		local changes = false
		for k,v in pairs(values) do
			if v ~= prevValues[k] then
				changes = true
				break
			end
		end
		
		prevValues = values
		
		if not changes then return end
	
		VRUtilMenuRenderStart("weaponmenu")
			
		--debug rendercount
		--renderCount = renderCount + 1
		--draw.SimpleText( renderCount, "HudSelectionText", 0, 512, Color( 255, 250, 0, 255 ), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM )
		
		--health
		draw.RoundedBox(8, 0, 0, 145, 53, Color(0, 0, 0, 128))
		draw.SimpleText( "HEALTH", "HudSelectionText", 10, 45, Color( 255, values.health > 19 and 250 or 0, 0, 255 ), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM )
		draw.SimpleText( values.health, "vrmod_HalfLife2", 140, 50, Color( 255, values.health > 19 and 250 or 0, 0, 255 ), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM )
		
		--suit
		draw.RoundedBox(8, 149, 0, 130, 53, Color(0, 0, 0, 128))
		draw.SimpleText( "SUIT", "HudSelectionText", 165, 45, Color( 255, 250, 0, 255 ), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM )
		draw.SimpleText( values.suit, "vrmod_HalfLife2", 270, 50, Color( 255, 250, 0, 255 ), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM )
			
		--ammo
		draw.RoundedBox(8, 283, 0, 150, 53, Color(0, 0, 0, 128))
		draw.SimpleText( "AMMO", "HudSelectionText", 290, 45, Color( 255, values.clip == 0 and 0 or 250, 0, 255 ), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM )
		draw.SimpleText( values.clip, "vrmod_HalfLife2", 338, 50, Color( 255, values.clip == 0 and 0 or 250, 0, 255 ), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM )
		draw.SimpleText( values.total, "vrmod_HalfLife2Small", 429, 47, Color( 255, values.clip == 0 and 0 or 250, 0, 255 ), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM )
			
		draw.RoundedBox(8, 437, 0, 75, 53, Color(0, 0, 0, 128))
		draw.SimpleText( "ALT", "HudSelectionText", 440, 45, Color( 255, 250, 0, 255 ), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM )
		draw.SimpleText( values.alt, "vrmod_HalfLife2", 512, 50, Color( 255, 250, 0, 255 ), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM )
		
		--hovered item name
		draw.RoundedBox(8, 0, 57, 512, 53, Color(0, 0, 0, 128))
		draw.SimpleText( items[values.hoveredItem] and items[values.hoveredItem].title or "", "vrmod_Verdana37", 256, 85, Color( 255, 250, 0, 255 ), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER )
			
		--weapon list/buttons
		local buttonWidth, buttonHeight = 82, 53
		local gap = (512-buttonWidth*6)/5
		for i = 1,#items do
			local x, y = items[i].slot, items[i].actualSlotPos
			draw.RoundedBox(8, x*(buttonWidth+gap), 114+y*(buttonHeight+gap), buttonWidth, buttonHeight, Color(0, 0, 0, values.hoveredItem == i and 200 or 128))
			local explosion = string.Explode(" ", items[i].label, false)
			for j = 1,#explosion do
				draw.SimpleText( explosion[j], items[i].font, buttonWidth/2 + x*(buttonWidth+gap), 114+buttonHeight/2+y*(buttonHeight+gap) - (#explosion*6 - 6 - (j-1)*12), Color( 255, 250, 0, 255 ), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER )
			end
		end
			
		VRUtilMenuRenderEnd()
	end)
	
end

function VRUtilWeaponMenuOpen()
	if open then return end
	open, releaseItem = true, nil
	if hook.Run("VRMod_WeaponMenuOpen") == true then
		style = "hook"
	elseif session.WeaponSlotsOpen() then
		style = "slots"
		session.GetHoveredWeapon = function() return session.WeaponSlotsSelected() or -1 end
	else
		style = "window"
		OpenWindow()
	end
end

function VRUtilWeaponMenuClose()
	if style == "window" or not open then
		VRUtilMenuClose("weaponmenu")
		return
	end
	open = false
	local item = releaseItem
	releaseItem, session.GetHoveredWeapon = nil, nil
	if style == "hook" then
		hook.Run("VRMod_WeaponMenuClose", item ~= -1)
		return
	end
	item = item or session.WeaponSlotsSelected()
	session.WeaponSlotsClose()
	if not istable(item) then return end
	vrmod.MenuFeedback("click")
	if item.func then
		item.func()
	else
		Choose(item.weapon)
	end
end

--[[
	The weapon menu button. Hold it, point and let go to select, or tap it: then the menu stays open until the button
	is pressed again or the trigger is pulled.
	Pressure sensitive buttons (Index trackpad) flicker when the thumb relaxes while aiming, with gaps of up to about
	40 ms. That must not select anything, so the button only counts as released after it has been up for a while.
--]]
local releaseDelay, tapTime = 0.1, 0.35
local downTime, closing = 0, false

--closes it without selecting
function session.WeaponMenuCancel()
	timer.Remove("vrmod_weaponmenu_release")
	if not open then return end
	releaseItem = -1
	VRUtilWeaponMenuClose()
end

--the button and the trigger don't work for it any more in a vehicle, and the weapons are gone after dying
hook.Add("VRMod_EnterVehicle", "vrmod_weaponmenu", session.WeaponMenuCancel)
hook.Add("VRMod_Exit", "vrmod_weaponmenu", function(ply)
	if ply == LocalPlayer() then
		session.WeaponMenuCancel()
	end
end)

local ignored = false

function session.WeaponMenuButton(pressed)
	if pressed then
		if timer.Exists("vrmod_weaponmenu_release") then --flickered
			timer.Remove("vrmod_weaponmenu_release")
			releaseItem = nil
			return
		end
		if not open and IsValid(session.heldEntityRight) and hook.Run("VRMod_WeaponButtonWhileHolding", session.heldEntityRight) ~= true then
			ignored = true --holding on with the whole hand presses it too
			return
		end
		ignored = false
		closing = open --was left open by a tap
		if closing then
			VRUtilWeaponMenuClose()
		else
			downTime = SysTime()
			VRUtilWeaponMenuOpen()
		end
		return
	end
	if ignored then return end
	--the hand is often faster than a tap: if it is on a weapon already, that is what is meant
	local tapped = SysTime() - downTime < tapTime and not (style == "slots" and session.WeaponSlotsSelected())
	releaseItem = open and not tapped and session.GetHoveredWeapon and session.GetHoveredWeapon() or nil
	timer.Create("vrmod_weaponmenu_release", releaseDelay, 1, function()
		if open and not closing and not tapped then
			VRUtilWeaponMenuClose()
		end
	end)
end
