if SERVER then return end

--[[

	The menu button. A tap opens or closes the main menu when it is let go. Holding it opens the quick menu, see
	ui/quick_menu.lua, or whatever an addon does instead:

	hook VRMod_MenuHold()		the button has been held for a moment. Return true to do something else than the quick menu
	hook VRMod_MenuHoldEnd(cancelled)	the button was let go, only runs if VRMod_MenuHold returned true. cancelled is
								true if vr has ended or the player got into or out of a vehicle meanwhile

--]]

local session = vrmod.state.session

local _, settings = vrmod.AddCallbackedConvar("vrmod_quickmenu", nil, "1", nil, nil, nil, nil, tobool)

local holdTime = 0.25
local downSince = nil --RealTime, timers stand still while a singleplayer game is paused
local tried = false
local holding = nil --"hook" or "quickmenu"

local function Hold()
	tried = true
	if hook.Run("VRMod_MenuHold") == true then
		holding = "hook"
	elseif settings.vrmod_quickmenu and session.QuickMenuOpen() then
		holding = "quickmenu"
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
		session.MenuToggle()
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
