if CLIENT then

	local session = vrmod.state.session

	hook.Add("VRMod_EnterVehicle","vrmod_switchactionset",function()
		VRMOD_SetActiveActionSets("/actions/base", "/actions/driving")
	end)
	
	hook.Add("VRMod_ExitVehicle","vrmod_switchactionset",function()
		VRMOD_SetActiveActionSets("/actions/base", "/actions/main")
	end)
	

	hook.Add("VRMod_Input","vrutil_hook_defaultinput",function( action, pressed )

		if hook.Call("VRMod_AllowDefaultAction", nil, action) == false then return end
		
		if action == "boolean_primaryfire" and pressed and (session.menuFocus == "weaponmenu" or not session.menuFocus and session.IsWeaponSlotsOpen()) then
			VRUtilWeaponMenuClose() --selects the weapon
			return
		end
		
		if (action == "boolean_primaryfire" or action == "boolean_turret") and not (pressed and session.menuFocus) then
			LocalPlayer():ConCommand(pressed and "+attack" or "-attack")
			return
		end
		
		if action == "boolean_secondaryfire" then
			LocalPlayer():ConCommand(pressed and "+attack2" or "-attack2")
			return
		end
		
		if action == "boolean_left_pickup" then
			session.PickupButton(true, pressed)
			return
		end
		
		if action == "boolean_right_pickup" then
			session.PickupButton(false, pressed)
			return
		end
		
		if action == "boolean_use" or action == "boolean_exit" then
			LocalPlayer():ConCommand(pressed and "+use" or "-use")
			return
		end
		
		if action == "boolean_changeweapon" then
			session.WeaponMenuButton(pressed)
			return
		end
		
		if action == "boolean_flashlight" and pressed then
			LocalPlayer():ConCommand("impulse 100")
			return
		end
		
		if action == "boolean_reload" then
			LocalPlayer():ConCommand(pressed and "+reload" or "-reload")
			return
		end
		
		if action == "boolean_mute" then
			session.MicrophoneButton(pressed) --see ui/scoreboard.lua
			return
		end
		
		if action == "boolean_undo" then
			if pressed then
				LocalPlayer():ConCommand("gmod_undo")
			end
			return
		end
		
		if action == "boolean_spawnmenu" then
			session.MenuButtonInput(pressed) --see input/menu_button.lua
			return
		end
		
		for i = 1,#session.CustomActions do
			if action == session.CustomActions[i][1] then
				local commands = string.Explode(";",session.CustomActions[i][pressed and 2 or 3],false)
				for j = 1,#commands do
					local args = string.Explode(" ",commands[j],false)
					RunConsoleCommand(args[1],unpack(args,2))
				end
			end
		end
		
	end)
end