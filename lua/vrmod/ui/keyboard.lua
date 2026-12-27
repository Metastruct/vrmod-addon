if SERVER then return end

--[[

	The vr keyboard. It opens for every text field that is clicked, in its own window that can be moved with the grip.

	vrmod.OpenKeyboard(target)	target is a text field (DTextEntry, TextEntry) or a table:
		get()				returns the text
		set(text)			changes it
		enter()				optional, the enter key
		valid()				optional, the keyboard closes when it returns false
		allow(char, text)	optional, return false to refuse a character
		keepOpen			true: enter doesn't close the keyboard
		multiline			true: enter makes a new line instead
	vrmod.CloseKeyboard()
	vrmod.GetKeyboard()			the open keyboard or nil
	vrmod.AddKeyboardLayout(id, layout)		see the layouts below. rows and shifted are strings with one character for each key

	Hooks, kb is always the keyboard object:

	hook VRMod_KeyboardWanted(panel)	a text field was clicked. Return false to leave it alone
	hook VRMod_KeyboardOpen(kb)			return true if you show your own keyboard instead. Use the functions of kb to type.
										vrmod still closes it when the text field is gone
	hook VRMod_KeyboardLayout(kb, rows)	before the keys are made, every time they change. rows[y][x] = key, add your own
										keys or rows or change what is there
	hook VRMod_KeyboardBuilt(kb)		the panels exist: kb.panel, and key.panel for every key in kb.rows
	hook VRMod_KeyboardKey(kb, key)		a key was pressed. Return true to do something else
	hook VRMod_KeyboardTarget(kb)		it writes into something else now (kb.target)
	hook VRMod_KeyboardClose(kb)

	A key:	id			"enter", "backspace", "shift", "symbols", "language", "left", "right", "space", or the character
			text		what it types, shifted: the same with shift
			label		text on the key, or a function that returns it. icon: path of an image
			func(kb, key)	instead of typing
			lit(kb)		the key is lit when it returns true
			wide		in key widths, default 1. repeats: true to repeat while it is held

	The keyboard object:
			version, branch, addonVersion	what this keyboard is. version goes up when something here changes
			target, entry		what it writes into, entry is the text field or nil
			layout, symbols, shift		the id of the layout, whether it shows symbols, false, true or "lock"
			replaced			true if an addon shows its own. Set kb.panel to your panel then: a click anywhere else closes the keyboard
			rows, panel, menu	the keys, the window and its entry in the menu system (nil if replaced)
			GetText(), SetText(text, caret), GetCaret(), SetCaret(caret)	caret: characters before it
			Type(text), Backspace(), Enter(), Clear(), MoveCaret(steps)
			Press(key), FindKey(id), SetShift(shift), SetSymbols(on), SetLayout(id), Rebuild()
			SetTarget(target), Close(), IsOpen()

	Example, a key that types a smiley and one that clears the field:

		hook.Add("VRMod_KeyboardLayout", "my_addon", function(kb, rows)
			table.insert(rows[#rows], { id = "smile", text = ":-)", icon = "icon16/emoticon_smile.png" })
			table.insert(rows, { { id = "clear", label = "Clear", wide = 3, func = function(kb) kb:Clear() end } })
		end)

--]]

local session = vrmod.state.session

local version, branch = 1, "metastruct"

local menuUid = "keyboard"
local width, height, scale = 1000, 440, 0.022
local defaultPos, defaultAng = Vector(19,0,-19), Angle(0,-90,45) --relative to the head

local _, settings = vrmod.AddCallbackedConvar("vrmod_keyboard", nil, "1", nil, nil, nil, nil, tobool)
local layoutConvar = CreateClientConVar("vrmod_keyboard_layout", "nordic")

local layouts = session.keyboardLayouts or {}
session.keyboardLayouts = layouts

function vrmod.AddKeyboardLayout(id, layout)
	layouts[id] = layout
end

vrmod.AddKeyboardLayout("nordic", { title = "ÅÄÖ", order = 1,
	rows = { "1234567890+", "qwertyuiopå", "asdfghjklöä", "zxcvbnm,.-'" },
	shifted = { "!\"#¤%&/()=?", "QWERTYUIOPÅ", "ASDFGHJKLÖÄ", "ZXCVBNM;:_*" },
})
vrmod.AddKeyboardLayout("us", { title = "US", order = 2,
	rows = { "1234567890-=", "qwertyuiop[]", "asdfghjkl;'\\", "zxcvbnm,./`" },
	shifted = { "!@#$%^&*()_+", "QWERTYUIOP{}", "ASDFGHJKL:\"|", "ZXCVBNM<>?~" },
})
local symbolLayout = {
	rows = { "1234567890", "@#$%&*-+=/", "()[]{}<>\\|", "!?\"':;,._~" },
	shifted = { "¹²³½¼§°µ±×", "€£¥¤¢^¨´`÷", "«»“”‘’¿¡–—", "áéíóúñçßøæ" },
}

local kb = nil --the open keyboard

local utf8Character = "[%z\1-\127\194-\244][\128-\191]*"
local function Characters(text)
	local list = {}
	for c in string.gmatch(text, utf8Character) do
		list[#list+1] = c
	end
	return list
end

--what the keyboard writes into. Both kinds get the same functions

local function IsTextField(panel)
	return ispanel(panel) and IsValid(panel) and panel:GetClassName() == "TextEntry"
end

local function IsShown(panel)
	while IsValid(panel) do
		if not panel:IsVisible() then return false end
		panel = panel:GetParent()
	end
	return true
end

--Many controls ask whether their text field has the focus before they take over what is typed, and otherwise write the
--old value back. The game gives no focus while its window is in the background, which is normal in vr.
local typing = nil --the field the keyboard writes into
local meta = FindMetaTable("Panel")
local focusFunctions = session.focusFunctions
if not focusFunctions then
	focusFunctions = { GetKeyboardFocus = vgui.GetKeyboardFocus, HasFocus = meta.HasFocus }
	session.focusFunctions = focusFunctions
end
vgui.GetKeyboardFocus = function(...)
	if IsValid(typing) then return typing end --also when its window has the focus
	return focusFunctions.GetKeyboardFocus(...)
end
meta.HasFocus = function(self, ...)
	return focusFunctions.HasFocus(self, ...) or self == typing and IsValid(typing)
end

local function EntryTarget(panel)
	local loseFocusOnClick = panel.m_bLoseFocusOnClickAway
	panel.m_bLoseFocusOnClickAway = false --the keys are clicks too
	local target = { entry = panel, multiline = panel:IsMultiline() }
	function target.get()
		return panel:GetText()
	end
	function target.set(text, caret)
		panel:SetText(string.sub(text, 1, 1) == "#" and "#"..text or text) --the first # is removed, it marks translated texts
		panel:SetCaretPos(caret)
		if panel.OnTextChanged then
			panel:OnTextChanged()
		end
	end
	function target.getCaret()
		return panel:GetCaretPos()
	end
	function target.setCaret(caret)
		panel:SetCaretPos(caret)
	end
	function target.selection()
		local first, last = panel:GetSelectedTextRange()
		if first and last and first ~= last then
			return math.min(first, last), math.max(first, last)
		end
	end
	function target.unselect()
		panel:SelectNone()
	end
	function target.allow(char, text)
		local limit = panel:GetMaximumCharCount()
		if limit and limit > 0 and #Characters(text) >= limit then return false end
		return not (panel.AllowInput and panel:AllowInput(char))
	end
	function target.enter()
		if panel.OnKeyCodeTyped then
			panel:OnKeyCodeTyped(KEY_ENTER)
		end
	end
	function target.valid()
		return IsValid(panel) and IsShown(panel) and panel:IsEnabled()
	end
	--like clicking somewhere else: many fields only save their text then
	function target.leave()
		if not IsValid(panel) then return end
		panel.m_bLoseFocusOnClickAway = loseFocusOnClick
		if focusFunctions.GetKeyboardFocus() == panel then
			panel:KillFocus()
		elseif panel.OnLoseFocus then
			panel:OnLoseFocus()
		end
	end
	return target
end

--the object

local KEYBOARD = {}
KEYBOARD.__index = KEYBOARD

function KEYBOARD:IsOpen()
	return kb == self
end

function KEYBOARD:GetText()
	return self.target.get() or ""
end

function KEYBOARD:GetCaret()
	local count = #Characters(self:GetText())
	return math.Clamp(self.target.getCaret and self.target.getCaret() or self.caret or count, 0, count)
end

function KEYBOARD:SetCaret(caret)
	self.caret = math.Clamp(caret, 0, #Characters(self:GetText()))
	if self.target.unselect then
		self.target.unselect()
	end
	if self.target.setCaret then
		self.target.setCaret(self.caret)
	end
end

function KEYBOARD:SetText(text, caret)
	self.caret = caret or #Characters(text)
	if self.target.unselect then
		self.target.unselect()
	end
	self.target.set(text, self.caret)
end

--replaces the characters after first up to last
local function Replace(self, first, last, new)
	local chars = Characters(self:GetText())
	local before, after = table.concat(chars, "", 1, first), table.concat(chars, "", last+1)
	local added = 0
	for _,c in ipairs(Characters(new)) do
		if not self.target.allow or self.target.allow(c, before..after) ~= false then
			before, added = before..c, added+1
		end
	end
	if added == 0 and (new ~= "" or first == last) then return end --a refused character must not delete the selection
	self:SetText(before..after, first+added)
end

local function Selection(self)
	if self.target.selection then
		return self.target.selection()
	end
end

function KEYBOARD:Type(text)
	local first, last = Selection(self)
	if not first then
		first = self:GetCaret()
		last = first
	end
	Replace(self, first, last, text)
end

function KEYBOARD:Backspace()
	local first, last = Selection(self)
	if not first then
		last = self:GetCaret()
		first = math.max(last-1, 0)
	end
	Replace(self, first, last, "")
end

function KEYBOARD:Clear()
	self:SetText("")
end

function KEYBOARD:MoveCaret(steps)
	self:SetCaret(self:GetCaret()+steps)
end

function KEYBOARD:Enter()
	if self.target.multiline then
		self:Type("\n")
		return
	end
	local target = self.target
	self.entering = true --the game goes to the next field after enter, that shouldn't open the keyboard again
	ProtectedCall(function()
		if target.enter then
			target.enter()
		end
	end)
	self.entering = false
	if self:IsOpen() and self.target == target and not target.keepOpen then
		self:Close()
	end
end

function KEYBOARD:Press(key)
	if hook.Run("VRMod_KeyboardKey", self, key) == true then return end
	if key.func then
		key.func(self, key)
	elseif key.text then
		self:Type(self.shift and key.shifted or key.text)
		if self.shift == true then
			self:SetShift(false)
		end
	end
end

function KEYBOARD:FindKey(id)
	for _,row in ipairs(self.rows) do
		for _,key in ipairs(row) do
			if key.id == id then return key end
		end
	end
end

function KEYBOARD:SetShift(shift)
	self.shift = shift
end

function KEYBOARD:SetSymbols(on)
	self.symbols, self.shift = on, false
	self:Rebuild()
end

function KEYBOARD:SetLayout(id)
	if not layouts[id] then return end
	self.layout, self.symbols = id, false
	layoutConvar:SetString(id)
	self:Rebuild()
end

function KEYBOARD:SetTarget(target)
	if ispanel(target) then
		if self.entry == target then return end
		target = EntryTarget(target)
	end
	local old = self.target
	self.target, self.entry, self.caret = target, target.entry, nil
	if old and old.leave then
		ProtectedCall(old.leave)
	end
	typing = self.entry
	if old then
		hook.Run("VRMod_KeyboardTarget", self)
	end
end

function KEYBOARD:Close()
	if kb ~= self then return end
	kb = nil
	VRUtilMenuClose(menuUid)
	if self.target.leave then
		ProtectedCall(self.target.leave)
	end
	if not kb then
		typing = nil
	end
	hook.Run("VRMod_KeyboardClose", self)
end

local function NextLayout(current)
	local ids = table.GetKeys(layouts)
	table.sort(ids, function(a, b)
		local orderA, orderB = layouts[a].order or 100, layouts[b].order or 100
		if orderA ~= orderB then return orderA < orderB end
		return a < b
	end)
	return ids[(table.KeyFromValue(ids, current) or 0) % #ids + 1]
end

local function BuildRows(self)
	local layout, rows = self.symbols and symbolLayout or layouts[self.layout], {}
	for y = 1,#layout.rows do
		local row, shifted = {}, Characters(layout.shifted[y])
		for x,c in ipairs(Characters(layout.rows[y])) do
			row[x] = { id = c, text = c, shifted = shifted[x] }
		end
		rows[y] = row
	end
	rows[#rows+1] = {
		{ id = "shift", wide = 1.6, label = function(self) return self.shift == "lock" and "SHIFT" or "Shift" end,
			func = function(self) self:SetShift(not self.shift and true or self.shift == true and "lock" or false) end,
			lit = function(self) return self.shift ~= false end },
		{ id = "symbols", wide = 1.3, label = self.symbols and "abc" or "@#?", func = function(self) self:SetSymbols(not self.symbols) end },
		{ id = "language", wide = 1.2, label = layouts[self.layout].title or self.layout, func = function(self) self:SetLayout(NextLayout(self.layout)) end },
		{ id = "space", wide = 3, label = "Space", text = " " },
		{ id = "left", label = "<", repeats = true, func = function(self) self:MoveCaret(-1) end },
		{ id = "right", label = ">", repeats = true, func = function(self) self:MoveCaret(1) end },
		{ id = "backspace", wide = 1.4, label = "Back", repeats = true, func = function(self) self:Backspace() end },
		{ id = "enter", wide = 1.5, label = "Enter", func = function(self) self:Enter() end },
	}
	return rows
end

--window

local repeatDelay, repeatTime = 0.45, 0.07

local function CreateKey(self, parent, key)
	local held, nextRepeat
	local panel = session.MenuButton(parent, function()
		local label = key.label
		if isfunction(label) then
			label = label(self)
		end
		return label or not key.icon and (self.shift and key.shifted or key.text or key.id) or ""
	end, key.icon, function()
		if held == "repeated" then return end --let go
		self:Press(key)
	end)
	panel.centered = not key.icon
	if key.lit then
		panel.lit = function() return key.lit(self) end
	end
	if key.repeats then
		panel.keyboard = self
		function panel:Think()
			if not self:IsDown() or not self:IsHovered() then
				held = nil
			elseif not held then
				held, nextRepeat = "down", RealTime() + repeatDelay
			elseif RealTime() >= nextRepeat then
				held, nextRepeat = "repeated", RealTime() + repeatTime
				self.keyboard:Press(key)
			end
		end
	end
	return panel
end

function KEYBOARD:Rebuild()
	if self.replaced or not IsValid(self.keyPanel) then return end
	self.keyPanel:Clear()
	self.rows = BuildRows(self)
	ProtectedCall(function() hook.Run("VRMod_KeyboardLayout", self, self.rows) end) --an error must not take the keyboard away
	for _,row in ipairs(self.rows) do
		for _,key in ipairs(row) do
			key.panel = CreateKey(self, self.keyPanel, key)
		end
	end
	self.keyPanel:InvalidateLayout()
	hook.Run("VRMod_KeyboardBuilt", self)
end

local function CreateWindow(self)
	local kb = self --the global one is gone while this one is closing
	local colors = session.menuColors
	local frame = vgui.Create("DPanel")
	frame:SetPos(0,0)
	frame:SetSize(width,height)
	function frame:Paint(w, h)
		draw.RoundedBox(14, 0, 0, w, h, colors.back)
	end
	
	local top = vgui.Create("DPanel", frame)
	top:Dock(TOP)
	top:SetTall(48)
	top:DockMargin(12,10,12,4)
	top:SetPaintBackground(false)
	local close = session.MenuButton(top, "X", nil, function() self:Close() end)
	close.centered = true
	close:Dock(RIGHT)
	close:SetWide(48)
	close:DockMargin(8,0,0,0)
	
	--the text again, the field can be small or behind the keyboard
	local preview = vgui.Create("DPanel", top)
	preview:Dock(FILL)
	function preview:Paint(w, h)
		draw.RoundedBox(8, 0, 0, w, h, colors.tile)
		if kb.target.valid and not kb.target.valid() then return end
		local chars = Characters((string.gsub(kb:GetText(), "\n", " ")))
		if #chars == 0 then
			draw.SimpleText("Hold grip to move the keyboard", "vrmod_menu_small", w-14, h/2, colors.dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end
		--the caret stays visible in long texts
		local caret = kb:GetCaret()
		surface.SetFont("vrmod_menu_text")
		local first = 1
		while first < caret and surface.GetTextSize(table.concat(chars, "", math.max(first, caret-200), caret)) > w-60 do
			first = math.max(first, caret-200) + 1
		end
		local before = table.concat(chars, "", first, caret)
		local after = table.concat(chars, "", caret+1, math.min(#chars, caret+200))
		local x = 14 + surface.GetTextSize(before)
		draw.SimpleText(before, "vrmod_menu_text", 14, h/2, colors.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		draw.SimpleText(after, "vrmod_menu_text", x, h/2, colors.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		if RealTime()%1 < 0.6 then
			surface.SetDrawColor(colors.text)
			surface.DrawRect(x, 10, 2, h-20)
		end
	end
	
	local keys = vgui.Create("DPanel", frame)
	keys:Dock(FILL)
	keys:DockMargin(10,0,10,10)
	keys:SetPaintBackground(false)
	function keys:PerformLayout(w, h)
		local most = 1
		local wides = {}
		for y,row in ipairs(kb.rows) do
			wides[y] = 0
			for _,key in ipairs(row) do
				wides[y] = wides[y] + (key.wide or 1)
			end
			most = math.max(most, wides[y])
		end
		local cellW, cellH = w/most, h/#kb.rows
		for y,row in ipairs(kb.rows) do
			local x = (w - wides[y]*cellW)/2
			for _,key in ipairs(row) do
				local wide = (key.wide or 1)*cellW
				if IsValid(key.panel) then
					key.panel:SetPos(x+2, (y-1)*cellH+2)
					key.panel:SetSize(wide-4, cellH-4)
				end
				x = x + wide
			end
		end
	end
	self.panel, self.keyPanel = frame, keys
	self:Rebuild()
	return frame
end

--where the player has put it, relative to the head
local movedPos, movedAng

hook.Add("VRMod_MenuMoved","vrmod_keyboard",function(uid, center, ang)
	if uid ~= menuUid then return end
	local hmd = session.tracking.hmd
	local offset, offsetAng = WorldToLocal(center, ang, hmd.pos, Angle(0,hmd.ang.yaw,0))
	if offset.x < math.max(math.abs(offset.y), math.abs(offset.z)*0.5) then return end --put away, the next time it should be in view again
	movedPos, movedAng = offset, offsetAng
end)

function session.ResetKeyboardPosition()
	movedPos, movedAng = nil, nil
end

function vrmod.GetKeyboard()
	return kb
end

function vrmod.CloseKeyboard()
	if kb then
		kb:Close()
	end
end

function vrmod.OpenKeyboard(target)
	if not session.active or not session.tracking.hmd then return end
	assert(IsTextField(target) or istable(target) and target.get and target.set, "vrmod.OpenKeyboard(text field or table with get and set)")
	if kb then
		kb:SetTarget(target)
		return kb
	end
	local self = setmetatable({
		version = version, branch = branch, addonVersion = vrmod.GetVersion(),
		layout = layouts[layoutConvar:GetString()] and layoutConvar:GetString() or "nordic",
		symbols = false, shift = false, replaced = false, rows = {},
	}, KEYBOARD)
	self:SetTarget(target)
	kb = self
	if hook.Run("VRMod_KeyboardOpen", self) == true then
		self.replaced = true
		return self
	end
	if kb ~= self then return kb end
	local panel = CreateWindow(self)
	if kb ~= self then --closed by a hook
		panel:Remove()
		return kb
	end
	local pos, ang = session.PlaceMenu(width, height, scale, movedPos or defaultPos, movedAng or defaultAng)
	self.menu = VRUtilMenuOpen(menuUid, width, height, panel, 4, pos, ang, scale, true, function()
		panel:Remove()
		self:Close() --if something else has closed the window
	end)
	return self
end

--text fields

local function FieldClicked(panel)
	if not session.active or not settings.vrmod_keyboard or kb and (kb.entering or kb.entry == panel) then return end
	if not IsTextField(panel) or not panel:IsEnabled() or not IsShown(panel) then return end
	if hook.Run("VRMod_KeyboardWanted", panel) == false then return end
	vrmod.OpenKeyboard(panel)
end

hook.Add("OnTextEntryGetFocus","vrmod_keyboard",FieldClicked)

local function BelongsTo(panel, parent)
	while IsValid(panel) do
		if panel == parent or panel.m_bIsMenuComponent then return true end --autocompletion is a menu
		panel = panel:GetParent()
	end
	return false
end

hook.Add("VGUIMousePressed","vrmod_keyboard",function(panel, button)
	if not session.active or not IsValid(panel) then return end
	if IsTextField(panel) and button == MOUSE_LEFT then
		FieldClicked(panel) --fields that are not a DTextEntry, or have changed what it does with a click
	elseif kb and kb.entry and IsValid(kb.panel) and not BelongsTo(panel, kb.panel) and not BelongsTo(panel, kb.entry) then
		kb:Close() --somewhere else: the field has to save its text before that does something
	end
end)

hook.Add("VRMod_PreRender","vrmod_keyboard",function()
	if kb and kb.target.valid and not kb.target.valid() then
		kb:Close()
	end
end)

--the menu button closes it together with whatever it belongs to
hook.Add("VRMod_OpenQuickMenu","vrmod_keyboard",vrmod.CloseKeyboard)

hook.Add("VRMod_Exit","vrmod_keyboard",function(ply)
	if ply == LocalPlayer() then
		vrmod.CloseKeyboard()
	end
end)
