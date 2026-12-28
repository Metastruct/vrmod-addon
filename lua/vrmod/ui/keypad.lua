--[[

	Real keys: a number pad for contraptions, and a button in it for a whole keyboard. A key is down for as long as the
	trigger is held on it. With "Hold" it stays down until it is pressed again, so that more than one can be down.
	This is not the keyboard for text, that is ui/keyboard.lua.

	vrmod.OpenKeypad(full)	full: the whole keyboard
	vrmod.CloseKeypad()		lets go of everything

	The module presses the key in the game window. What it can't press goes to the server, which tells its hooks
	PlayerButtonDown and PlayerButtonUp about it: that is enough for contraptions, but not for the binds of the player.

	hook VRMod_KeypadOpen(full)			return true if you show your own
	hook VRMod_KeypadLayout(rows, full)	rows[y][x] = key, change them as you like. Keys:
						label	text
						button	KEY_...
						vk, scan	what the module sends: Windows virtual key and scan code. Without: through the server
						wide	in key widths, default 1
						func	instead of a key
						gap		true: an empty place
	hook VRMod_KeypadKey(key, down)		return true to do something else

--]]

local lastButton = 106 --KEY_LAST

if SERVER then
	util.AddNetworkString("vrmod_key")
	local down = setmetatable({}, { __mode = "k" })

	local function Release(ply)
		local buttons = down[ply]
		down[ply] = nil
		for button in pairs(buttons or {}) do
			hook.Run("PlayerButtonUp", ply, button)
		end
	end

	net.Receive("vrmod_key", function(len, ply)
		local button, pressed = net.ReadUInt(8), net.ReadBool()
		if button < 1 or button > lastButton or not vrmod.IsPlayerInVR(ply) then return end
		down[ply] = down[ply] or {}
		if (down[ply][button] or false) == pressed then return end
		down[ply][button] = pressed or nil
		hook.Run(pressed and "PlayerButtonDown" or "PlayerButtonUp", ply, button)
	end)
	hook.Add("VRMod_Exit", "vrmod_keypad", function(ply)
		if IsValid(ply) then
			Release(ply)
		end
	end)
	return
end

local session = vrmod.state.session

local _, settings = vrmod.AddCallbackedConvar("vrmod_keypad", nil, "1", nil, nil, nil, nil, tobool)

local uid = "vrmod_keypad" --with the size, because the texture of a menu keeps its first size

--label, button, virtual key, scan code, width
local function K(label, button, vk, scan, wide)
	return { label = label, button = button, vk = vk, scan = scan, wide = wide }
end

local holding = false --the "Hold" switch
local held = {} --[button] = key

local function Send(key, down)
	if hook.Run("VRMod_KeypadKey", key, down) == true then return end
	--older modules don't take the scan code, and send another key for those where that matters: 0x36 is the right shift
	local possible = VRMOD_SendKeyEvent and key.vk and (VRMOD_IsDashboardVisible or not key.scan or key.scan < 0xE000 and key.scan ~= 0x36)
	if possible and VRMOD_SendKeyEvent(key.vk, down, key.scan) then return end
	net.Start("vrmod_key")
	net.WriteUInt(key.button, 8)
	net.WriteBool(down)
	net.SendToServer()
end

local function Press(key)
	if not key.button or held[key.button] then return end
	held[key.button] = key
	Send(key, true)
end

local function Release(key)
	if not key.button or not held[key.button] then return end
	held[key.button] = nil
	Send(key, false)
end

local function ReleaseAll()
	for _,key in pairs(table.Copy(held)) do
		Release(key)
	end
end

local function NumpadRows()
	return {
		{ { label = "Hold", func = function() holding = not holding if not holding then ReleaseAll() end end, lit = function() return holding end },
			K("/", KEY_PAD_DIVIDE, 0x6F, 0xE035), K("*", KEY_PAD_MULTIPLY, 0x6A, 0x37), K("-", KEY_PAD_MINUS, 0x6D, 0x4A) },
		{ K("7", KEY_PAD_7, 0x67, 0x47), K("8", KEY_PAD_8, 0x68, 0x48), K("9", KEY_PAD_9, 0x69, 0x49), K("+", KEY_PAD_PLUS, 0x6B, 0x4E) },
		{ K("4", KEY_PAD_4, 0x64, 0x4B), K("5", KEY_PAD_5, 0x65, 0x4C), K("6", KEY_PAD_6, 0x66, 0x4D), { gap = true } },
		{ K("1", KEY_PAD_1, 0x61, 0x4F), K("2", KEY_PAD_2, 0x62, 0x50), K("3", KEY_PAD_3, 0x63, 0x51), { gap = true } },
		{ K("0", KEY_PAD_0, 0x60, 0x52, 2), K(".", KEY_PAD_DECIMAL, 0x6E, 0x53), K("Enter", KEY_PAD_ENTER, 0x0D, 0xE01C) },
	}
end

--one row of keys next to each other on the keyboard: their scan codes are too
local function Run(row, letters, scan)
	for k = 1,#letters do
		local c = string.sub(letters, k, k)
		row[#row+1] = K(c, input.GetKeyCode(c), string.byte(c), scan+k-1)
	end
	return row
end

local function FullRows()
	local functions = {}
	for k = 1,12 do
		functions[k] = K("F"..k, KEY_F1+k-1, 0x6F+k, k <= 10 and 0x3A+k or 0x4C+k)
	end
	table.Add(functions, { { gap = true, wide = 0.5 }, K("Ins", KEY_INSERT, 0x2D, 0xE052), K("Del", KEY_DELETE, 0x2E, 0xE053), K("Home", KEY_HOME, 0x24, 0xE047), K("End", KEY_END, 0x23, 0xE04F),
		K("PgUp", KEY_PAGEUP, 0x21, 0xE049), K("PgDn", KEY_PAGEDOWN, 0x22, 0xE051), { gap = true, wide = 0.5 } })

	local numbers = Run({ K("`", KEY_BACKQUOTE, 0xC0, 0x29) }, "1234567890", 0x02)
	table.Add(numbers, { K("-", KEY_MINUS, 0xBD, 0x0C), K("=", KEY_EQUAL, 0xBB, 0x0D), K("Back", KEY_BACKSPACE, 0x08, 0x0E, 2) })
	local top = Run({ K("Tab", KEY_TAB, 0x09, 0x0F, 1.5) }, "QWERTYUIOP", 0x10)
	table.Add(top, { K("[", KEY_LBRACKET, 0xDB, 0x1A), K("]", KEY_RBRACKET, 0xDD, 0x1B), K("\\", KEY_BACKSLASH, 0xDC, 0x2B, 1.5) })
	local middle = Run({ K("Caps", KEY_CAPSLOCK, 0x14, 0x3A, 1.75) }, "ASDFGHJKL", 0x1E)
	table.Add(middle, { K(";", KEY_SEMICOLON, 0xBA, 0x27), K("'", KEY_APOSTROPHE, 0xDE, 0x28), K("Enter", KEY_ENTER, 0x0D, 0x1C, 2.25) })
	local bottom = Run({ K("Shift", KEY_LSHIFT, 0x10, 0x2A, 2.25) }, "ZXCVBNM", 0x2C)
	table.Add(bottom, { K(",", KEY_COMMA, 0xBC, 0x33), K(".", KEY_PERIOD, 0xBE, 0x34), K("/", KEY_SLASH, 0xBF, 0x35), K("Shift", KEY_RSHIFT, 0x10, 0x36, 2.75) })
	local last = { K("Ctrl", KEY_LCONTROL, 0x11, 0x1D, 1.5), K("Alt", KEY_LALT, 0x12, 0x38, 1.5), K("Space", KEY_SPACE, 0x20, 0x39, 5), K("Alt", KEY_RALT, 0x12, 0xE038, 1.5), K("Ctrl", KEY_RCONTROL, 0x11, 0xE01D, 1.5),
		K("Left", KEY_LEFT, 0x25, 0xE04B), K("Up", KEY_UP, 0x26, 0xE048), K("Down", KEY_DOWN, 0x28, 0xE050), K("Right", KEY_RIGHT, 0x27, 0xE04D) }

	local rows = { numbers, top, middle, bottom, last }
	for y,pad in ipairs(NumpadRows()) do
		rows[y][#rows[y]+1] = { gap = true, wide = 0.5 }
		table.Add(rows[y], pad)
	end
	table.insert(rows, 1, functions)
	return rows
end

local function RowWidth(row)
	local wide = 0
	for _,key in ipairs(row) do
		wide = wide + (key.wide or 1)
	end
	return wide
end

local function CreateKey(parent, key)
	local panel = session.MenuButton(parent, key.label, nil, key.func or function() end)
	panel.centered = true
	panel.lit = key.lit or function() return held[key.button] ~= nil end
	if key.func then return panel end
	local own = false --down because of this trigger press
	function panel:OnDepressed()
		if holding then
			if held[key.button] then
				Release(key)
			else
				Press(key)
			end
		elseif not held[key.button] then
			own = true
			Press(key)
		end
	end
	local function LetGo()
		if not own then return end
		own = false
		Release(key)
	end
	panel.OnReleased = LetGo
	function panel:Think() --in case the release never comes
		if own and not self:IsDown() then
			LetGo()
		end
	end
	panel.OnRemove = LetGo
	return panel
end

function vrmod.CloseKeypad()
	ReleaseAll()
	VRUtilMenuClose(uid)
end

function vrmod.IsKeypadOpen()
	return VRUtilIsMenuOpen(uid) or false
end

function vrmod.OpenKeypad(full)
	if not session.active or not session.tracking.hmd then return end
	full = full == true
	vrmod.CloseKeypad()
	holding = false
	if hook.Run("VRMod_KeypadOpen", full) == true then return end
	local rows = full and FullRows() or NumpadRows()
	ProtectedCall(function() hook.Run("VRMod_KeypadLayout", rows, full) end)
	local wide = 1
	for _,row in ipairs(rows) do
		wide = math.max(wide, RowWidth(row))
	end
	--the whole keyboard has smaller keys, to stay within reach of the hand
	local keySize, scale = full and 58 or 74, full and 0.0255 or 0.02
	local bar = 52
	local width, height = math.ceil(wide*keySize)+20, #rows*keySize+bar+26

	local frame = vgui.Create("DPanel")
	frame:SetPos(0,0)
	frame:SetSize(width,height)
	function frame:Paint(w, h)
		draw.RoundedBox(14, 0, 0, w, h, session.menuColors.back)
	end
	local close = session.MenuButton(frame, "X", nil, vrmod.CloseKeypad)
	close.centered = true
	close:SetPos(width-10-bar, 10)
	close:SetSize(bar, bar)
	local switch = session.MenuButton(frame, full and "Number pad" or "All keys", "icon16/keyboard.png", function()
		vrmod.OpenKeypad(not full)
	end)
	switch:SetPos(10, 10)
	switch:SetSize(200, bar)
	for y,row in ipairs(rows) do
		local x = 10
		for _,key in ipairs(row) do
			local w = (key.wide or 1)*keySize
			if not key.gap then
				key.panel = CreateKey(frame, key)
				key.panel:SetPos(x+2, 16+bar+(y-1)*keySize+2)
				key.panel:SetSize(w-4, keySize-4)
			end
			x = x + w
		end
	end

	local pos, ang = session.PlaceMenu(width, height, scale, Vector(full and 26 or 21,0,-14), Angle(0,-90,55))
	uid = "vrmod_keypad_"..width.."x"..height
	VRUtilMenuOpen(uid, width, height, frame, 4, pos, ang, scale, true, function()
		ReleaseAll()
		frame:Remove()
	end)
end

hook.Add("VRMod_Exit", "vrmod_keypad", function(ply)
	if ply == LocalPlayer() then
		ReleaseAll()
	end
end)

vrmod.AddMenuItem("vrmod_keypad", { title = "Number pad", icon = "icon16/calculator.png", order = 55,
	visible = function() return settings.vrmod_keypad end,
	state = vrmod.IsKeypadOpen,
	func = function()
		if vrmod.IsKeypadOpen() then
			vrmod.CloseKeypad()
		else
			vrmod.OpenKeypad()
		end
	end,
})
