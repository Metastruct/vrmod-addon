if SERVER then return end

--The "Controls" page of the main menu: the settings for moving (see pages/settings_page.lua, and menu items of other
--addons with page = "controls"), and what the buttons do. That is made from the default bindings of the controllers in
--use, so it stays right when those are changed.

local session = vrmod.state.session

local types = {
	knuckles = { "Valve Index", "bindings_knuckles" },
	oculus_touch = { "Quest / Touch", "bindings_touch" },
	vive_controller = { "Vive", "bindings_vive" },
	holographic_controller = { "Windows Mixed Reality", "bindings_holographic" },
	vive_cosmos_controller = { "Vive Cosmos", "bindings_cosmos" },
}

local actionNames = {
	boolean_primaryfire = "Fire", boolean_secondaryfire = "Secondary fire", boolean_spawnmenu = "This menu (hold: quick menu, twice: last weapon)",
	boolean_mute = "Microphone (hold: scoreboard, twice: chat)", boolean_changeweapon = "Weapon menu (hold or tap), right click in menus", boolean_chat = "Teleport",
	boolean_left_pickup = "Pick up", boolean_right_pickup = "Pick up, physics gun: freeze", boolean_use = "Use", boolean_undo = "Undo",
	boolean_reload = "Reload", boolean_jump = "Jump", boolean_crouch = "Crouch", boolean_sprint = "Sprint", boolean_slowwalk = "Walk slowly", boolean_flashlight = "Flashlight",
	boolean_turnleft = "Turn", boolean_turnright = "Turn", vector2_walkdirection = "Walk",
	vector1_forward = "Accelerate", vector1_reverse = "Reverse", vector2_steer = "Steer", boolean_turbo = "Turbo",
	boolean_handbrake = "Handbrake", boolean_exit = "Leave the vehicle", boolean_turret = "Fire turret",
}
local buttonNames = {
	a = "A", b = "B", x = "X", y = "Y", trigger = "Trigger", grip = "Grip", trackpad = "Trackpad",
	thumbstick = "Stick", joystick = "Stick", application_menu = "Menu button",
}
local buttonOrder = { trigger = 1, grip = 2, a = 3, x = 3, b = 4, y = 4, application_menu = 5, thumbstick = 6, joystick = 6, trackpad = 7 }
local directions = { north = "up", south = "down", east = "left / right", west = "left / right", center = "middle" }

local function ControllerType()
	for _,name in ipairs(session.active and VRMOD_GetTrackedDeviceNames and VRMOD_GetTrackedDeviceNames() or {}) do
		if types[name] then return name end
	end
	return "knuckles"
end

--{ left = { {button, text, actions}, ... }, right = ... }
function vrmod.GetBindingHelp(controllerType, set)
	local bindings = util.JSONToTable(session[types[controllerType][2]])
	local out, rows = { left = {}, right = {} }, {}
	for _,source in ipairs(bindings.bindings["/actions/"..set].sources) do
		local hand, input = string.match(source.path, "^/user/hand/(%a+)/input/([%w_]+)$")
		for kind,target in pairs(source.inputs) do
			local action = string.match(target.output, "([%w_]+)$")
			local text = actionNames[action]
			if not text or not out[hand] then continue end
			local name = buttonNames[input] or input
			if directions[kind] then
				name = name.." "..directions[kind]
			elseif kind == "click" and buttonOrder[input] >= 6 then
				name = name.." press"
			end
			local key = hand..name
			local row = rows[key]
			if not row then
				row = { button = name, texts = {}, actions = {}, order = buttonOrder[input] or 9 }
				rows[key] = row
				table.insert(out[hand], row)
			end
			row.actions[action] = true
			if not table.HasValue(row.texts, text) then
				table.insert(row.texts, text)
			end
		end
	end
	for _,list in pairs(out) do
		for _,row in ipairs(list) do
			table.sort(row.texts)
			row.text = table.concat(row.texts, ", ")
		end
		table.sort(list, function(a,b)
			if a.order ~= b.order then return a.order < b.order end
			return a.button < b.button
		end)
	end
	return out
end

local colRow, colPressed, colText, colDim = Color(44,48,59,255), Color(45,125,220,255), Color(240,242,247,255), Color(160,168,184,255)
local set = "settings" --or an action set, to show its buttons

local function Pressed(row)
	for action in pairs(row.actions) do
		local value = session.input[action]
		if value == true or isnumber(value) and value > 0.3 or istable(value) and math.abs(value.x)+math.abs(value.y) > 0.3 then return true end
	end
	return false
end

vrmod.AddMenuPage("controls", { title = "Controls", icon = "icon16/controller.png", order = 800, build = function(parent)
	local controllerType = ControllerType()
	
	local top = vgui.Create("DPanel", parent)
	top:Dock(TOP)
	top:SetTall(44)
	function top:Paint(w, h)
		draw.SimpleText(types[controllerType][1], "vrmod_menu_text", 2, h/2, colText, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
	for _,v in ipairs({ {"driving","In vehicle"}, {"main","On foot"}, {"settings","Settings"} }) do
		local tab = vgui.Create("DButton", top)
		tab:SetText("")
		tab:Dock(RIGHT)
		tab:SetWide(130)
		tab:DockMargin(6,2,0,2)
		function tab:Paint(w, h)
			draw.RoundedBox(8, 0, 0, w, h, (set == v[1] or self:IsHovered()) and colPressed or colRow)
			draw.SimpleText(v[2], "vrmod_menu_small", w/2, h/2, colText, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			return true
		end
		function tab:DoClick()
			set = v[1]
			vrmod.RefreshMenu()
		end
	end
	
	if set == "settings" then
		session.BuildMenuItems(parent, "controls")
		return
	end
	
	local help = vrmod.GetBindingHelp(controllerType, set)
	local list = vgui.Create("DPanel", parent)
	list:Dock(FILL)
	function list:Paint(w, h)
		local column = (w-16)/2
		for k,hand in ipairs({"left","right"}) do
			local x, y = (k-1)*(column+16), 4
			draw.SimpleText(hand == "left" and "Left hand" or "Right hand", "vrmod_menu_small", x+2, y, colDim)
			y = y + 26
			for _,row in ipairs(help[hand]) do
				draw.RoundedBox(6, x, y, column, 36, Pressed(row) and colPressed or colRow)
				draw.SimpleText(row.button, "vrmod_menu_small", x+10, y+18, colDim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				draw.SimpleText(row.text, "vrmod_menu_small", x+column-10, y+18, colText, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
				y = y + 40
			end
		end
		draw.SimpleText("In menus: right trigger = click, left trigger = right-click, "..(LocalPlayer():InVehicle() and "left" or "right").." stick = scroll", "vrmod_menu_small", 2, h-46, colText)
		draw.SimpleText("Press a button to see it light up. These are the default bindings.", "vrmod_menu_small", 2, h-22, colDim)
	end
end })
