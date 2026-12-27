if SERVER then return end

--[[

	The menu button. A tap opens or closes the main menu when it is let go. Holding it opens the quick menu, see
	ui/quick_menu.lua, or whatever an addon does instead:

	hook VRMod_MenuHold()		the button has been held for a moment. Return true to do something else than the quick menu
	hook VRMod_MenuHoldEnd(cancelled)	the button was let go, only runs if VRMod_MenuHold returned true. cancelled is
								true if vr has ended or the player got into or out of a vehicle meanwhile
	hook VRMod_MenuDoubleTap()	two fast taps. The first one has already opened (or closed) a menu, which is closed again
								before this runs. Return true to replace what vrmod does: change to the previous weapon

--]]

local session = vrmod.state.session

local _, settings = vrmod.AddCallbackedConvar("vrmod_quickmenu", nil, "1", nil, nil, nil, nil, tobool)

vrmod.AddCallbackedConvar("vrmod_menu_doubletap", nil, "1", nil, nil, nil, nil, tobool)

local holdTime = 0.25
local doubleTime = 0.35 --between letting go two times
local lastTap, tapOpened = nil, false
local weapon, previousWeapon
local downSince = nil --RealTime, timers stand still while a singleplayer game is paused
local tried = false
local holding = nil --"hook" or "quickmenu"

--the one that was in the hand before, nil if it is gone
function session.GetPreviousWeapon()
	if IsValid(previousWeapon) and previousWeapon:GetOwner() == LocalPlayer() then
		return previousWeapon
	end
end

local function Hold()
	tried = true
	if hook.Run("VRMod_MenuHold") == true then
		holding = "hook"
	elseif settings.vrmod_quickmenu and session.QuickMenuOpen() then
		holding = "quickmenu"
	end
end

local function Tap()
	local double = lastTap and RealTime()-lastTap < doubleTime
	lastTap = nil
	if not double then
		lastTap = RealTime()
		session.MenuToggle()
		tapOpened = VRUtilIsMenuOpen("mainmenu")
		return
	end
	if tapOpened then
		session.MenuClose()
	end
	if hook.Run("VRMod_MenuDoubleTap") == true then return end
	if settings.vrmod_menu_doubletap then
		local last = session.GetPreviousWeapon()
		if last then
			input.SelectWeapon(last)
		end
	elseif not tapOpened then
		session.MenuToggle()
	end
end

local function Release(cancelled)
	if not downSince then return end
	local was = holding
	downSince, holding = nil, nil
	if was == "hook" then
		hook.Run("VRMod_MenuHoldEnd", cancelled)
	elseif was == "quickmenu" then
		session.QuickMenuClose(not cancelled)
	elseif not cancelled then
		Tap()
	end
end

function session.MenuButtonInput(pressed)
	if not pressed then
		Release(false)
		return
	end
	if downSince then return end
	downSince, tried = RealTime(), false
end

hook.Add("VRMod_PreRender","vrmod_menu_button",function()
	local active = LocalPlayer():GetActiveWeapon()
	if active ~= weapon then
		weapon, previousWeapon = active, weapon
	end
	if downSince and not tried and RealTime()-downSince >= holdTime then
		Hold()
	end
end)

local function Cancel()
	Release(true)
end
hook.Add("VRMod_Exit","vrmod_menu_button",function(ply)
	if ply == LocalPlayer() then
		Cancel()
	end
end)
hook.Add("VRMod_EnterVehicle","vrmod_menu_button",Cancel)
hook.Add("VRMod_ExitVehicle","vrmod_menu_button",Cancel)
