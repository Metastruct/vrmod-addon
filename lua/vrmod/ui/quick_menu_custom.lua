if SERVER then return end

--The place in the quick menu that the player can choose. It is chosen on the page "Quick menu" of the main menu.
--
--	hook VRMod_QuickMenuCustom(choices)		add your own: choices.my_id = item, with the fields of vrmod.AddQuickMenuItem
--
--vrmod_quickmenu_custom is the id of the choice (empty: the favourite weapons, see favourite_weapons.lua), vrmod_quickmenu_command the console command for "Own command"

local session = vrmod.state.session

local chosen = CreateClientConVar("vrmod_quickmenu_custom", "")
local command = CreateClientConVar("vrmod_quickmenu_command", "")

local function Choices()
	local choices = {
		weapons = session.FavouriteWeaponsItem(),
		weaponselect = { title = "All weapons", icon = "icon16/gun.png", order = 6,
			visible = function() return not LocalPlayer():InVehicle() end,
			func = function() VRUtilWeaponMenuOpen() end,
		},
		flashlight = { title = "Flashlight", icon = "icon16/lightbulb.png", order = 10,
			state = function() return session.IsFlashlightOn() end,
			func = function() LocalPlayer():ConCommand("impulse 100") end,
		},
		microphone = { title = "Microphone", icon = "icon16/sound.png", order = 20,
			state = vrmod.IsMicrophoneOn,
			func = function()
				if session.IsMicrophoneNoticeOpen() then --choosing it two times fast is not possible
					session.AskForMicrophone()
				else
					vrmod.SetMicrophone(not vrmod.IsMicrophoneOn())
				end
			end,
		},
		chat = { title = "Chat", icon = "icon16/comments.png", order = 30, func = function() vrmod.OpenChat() end },
		keypad = { title = "Number pad", icon = "icon16/calculator.png", order = 35, visible = function() return GetConVar("vrmod_keypad"):GetBool() end,
			state = vrmod.IsKeypadOpen, func = function() vrmod.OpenKeypad() end },
		mainmenu = { title = "Main menu", icon = "icon16/house.png", order = 40, func = function() session.MenuOpen("home") end },
		cleanup = { title = "Clean up my things", icon = "icon16/bin.png", order = 50, func = function() LocalPlayer():ConCommand("gmod_cleanup") end },
		command = { title = command:GetString() ~= "" and command:GetString() or "Own command", icon = "icon16/application_xp_terminal.png", order = 60,
			func = function() LocalPlayer():ConCommand(command:GetString()) end,
		},
	}
	ProtectedCall(function() hook.Run("VRMod_QuickMenuCustom", choices) end) --an error must not take the menus down
	return choices
end

vrmod.AddQuickMenuItem("vrmod_custom", function()
	local choices = Choices()
	local item = table.Copy(choices[chosen:GetString()] or choices.weapons or { title = "Choose...", icon = "icon16/star.png",
		func = function() session.MenuOpen("quickmenu") end,
	})
	item.direction, item.order, item.spare = "back", 1000, true
	return item
end)

vrmod.AddMenuPage("quickmenu", { title = "Quick menu", icon = "icon16/star.png", order = 700 })

hook.Add("VRMod_BuildMenu","vrmod_quick_menu_custom",function()
	for id,choice in pairs(Choices()) do
		vrmod.AddMenuItem("vrmod_custom_"..id, { title = choice.title, icon = choice.icon, order = choice.order,
			page = "quickmenu", group = "Behind the hand when the menu button is held",
			state = function() return chosen:GetString() == id or id == "weapons" and chosen:GetString() == "" end,
			func = function() chosen:SetString(chosen:GetString() == id and "" or id) end,
		})
	end
end)

vrmod.AddMenuItem("vrmod_custom_help", { page = "quickmenu", order = 1000, height = 40, build = function(panel)
	local label = panel:Add("DLabel")
	label:SetFont("vrmod_menu_small")
	label:SetText("The own command is set on the desktop, in the console: vrmod_quickmenu_command \"say hello\"")
	label:Dock(FILL)
end })
