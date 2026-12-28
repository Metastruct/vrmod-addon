if SERVER then return end

--The vr main menu. Its content comes from vrmod.AddMenuPage and vrmod.AddMenuItem, see menu_api.lua

local session = vrmod.state.session

local width, height, scale = 1024, 680, 0.026
local menuUid = "mainmenu"

local colBack, colSide, colTile = Color(20,22,28,245), Color(30,33,41,255), Color(44,48,59,255)
local colHover, colAccent, colText, colDim = Color(64,70,86,255), Color(45,125,220,255), Color(240,242,247,255), Color(160,168,184,255)

surface.CreateFont("vrmod_menu_title", { font = "Roboto", size = 34, weight = 700 })
surface.CreateFont("vrmod_menu_text", { font = "Roboto", size = 24, weight = 500 })
surface.CreateFont("vrmod_menu_small", { font = "Roboto", size = 19, weight = 500 })

local frame, content
local currentPage = "home"

--one broken addon must not take the menu down
local function Try(id, func, ...)
	local ok, result = pcall(func, ...)
	if ok then return result, true end
	ErrorNoHalt("[VRMod] menu \""..tostring(id).."\": "..tostring(result).."\n")
	return nil, false
end

local function Sorted(list, filter)
	local out = {}
	for id,v in pairs(list) do
		if filter and not filter(v) then continue end
		if v.visible and Try(id, v.visible) == false then continue end
		out[#out+1] = { id = id, data = v, order = v.order or 100 }
	end
	table.sort(out, function(a,b)
		if a.order ~= b.order then return a.order < b.order end
		return a.id < b.id
	end)
	return out
end

local function Close()
	VRUtilMenuClose(menuUid)
end

local materials = {}
local function Icon(path)
	if not path then return end
	materials[path] = materials[path] or Material(path, "smooth")
	return materials[path]
end

local function Button(parent, title, icon, onClick)
	local button = vgui.Create("DButton", parent)
	button:SetText("")
	button.icon = Icon(icon)
	button.DoClick = onClick
	button:SetDoubleClickingEnabled(false) --or the second of two fast clicks is ignored
	function button:Paint(w, h)
		local lit = self.lit and self.lit()
		draw.RoundedBox(8, 0, 0, w, h, lit and colAccent or self:IsHovered() and colHover or self.background or colTile)
		if self:IsHovered() then
			surface.SetDrawColor(colText)
			surface.DrawOutlinedRect(0, 0, w, h, 2)
		end
		local x = 14
		if self.icon then
			surface.SetDrawColor(255,255,255,255)
			surface.SetMaterial(self.icon)
			surface.DrawTexturedRect(x, h/2-12, 24, 24)
			x = x + 36
		end
		local text = isfunction(title) and title() or title
		surface.SetFont("vrmod_menu_text")
		local font = surface.GetTextSize(text) > w-x-8 and "vrmod_menu_small" or "vrmod_menu_text"
		draw.SimpleText(text, self.centered and "vrmod_menu_text" or font, self.centered and w/2 or x, h/2, colText, self.centered and TEXT_ALIGN_CENTER or TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		return true
	end
	return button
end

--for the other windows of vrmod
session.MenuButton = Button
session.menuColors = { back = colBack, side = colSide, tile = colTile, text = colText, dim = colDim }

--slider = { convar, min, max, step, onChange, noDrag }, see menu_api.lua. Drag it, or use the buttons for single steps
local function Slider(parent, title, slider, icon)
	local cvar = GetConVar(slider.convar)
	local decimals = slider.step < 0.01 and 3 or slider.step < 1 and 1 or 0
	local function Set(value)
		value = math.Clamp(math.Round(value/slider.step)*slider.step, slider.min, slider.max)
		if math.abs(value - cvar:GetFloat()) < slider.step*0.01 then return end
		RunConsoleCommand(slider.convar, string.format("%."..decimals.."f", value))
		if slider.onChange then
			timer.Simple(0, slider.onChange) --the convar changes at the end of the frame
		end
	end
	local panel = vgui.Create("DPanel", parent)
	icon = Icon(icon)
	function panel:Paint(w, h)
		draw.RoundedBox(8, 0, 0, w, h, colTile)
		if icon then
			surface.SetDrawColor(255,255,255,255)
			surface.SetMaterial(icon)
			surface.DrawTexturedRect(14, h/2-12, 24, 24)
		end
		draw.SimpleText(title, "vrmod_menu_text", icon and 50 or 14, h/2, colText, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		draw.SimpleText(string.format("%."..decimals.."f", cvar:GetFloat()), "vrmod_menu_text", w*0.46, h/2, colText, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
	end
	local minus = Button(panel, "-", nil, function() Set(cvar:GetFloat() - slider.step) end)
	local plus = Button(panel, "+", nil, function() Set(cvar:GetFloat() + slider.step) end)
	minus.background, plus.background = colHover, colHover
	local track = vgui.Create("DPanel", panel)
	track:SetMouseInputEnabled(not slider.noDrag)
	function track:Paint(w, h)
		local fraction = math.Clamp((cvar:GetFloat()-slider.min) / (slider.max-slider.min), 0, 1)
		draw.RoundedBox(4, 0, h/2-4, w, 8, colHover)
		draw.RoundedBox(4, 0, h/2-4, w*fraction, 8, colAccent)
		draw.RoundedBox(10, math.Clamp(w*fraction-10, 0, w-20), h/2-10, 20, 20, colText)
	end
	function track:Drag()
		local x = self:CursorPos()
		Set(slider.min + (slider.max-slider.min) * math.Clamp(x/self:GetWide(), 0, 1))
	end
	function track:OnMousePressed()
		self.dragging = true
		self:MouseCapture(true)
		self:Drag()
	end
	function track:OnMouseReleased()
		self.dragging = false
		self:MouseCapture(false)
	end
	function track:OnCursorMoved()
		if self.dragging then
			self:Drag()
		end
	end
	function panel:PerformLayout(w, h)
		local x = w*0.48
		minus:SetPos(x, 6) minus:SetSize(44, h-12)
		plus:SetPos(w-50, 6) plus:SetSize(44, h-12)
		track:SetPos(x+58, 6) track:SetSize(w-50-14-x-58, h-12)
	end
	return panel
end

local function Heading(parent, text)
	local label = vgui.Create("DLabel", parent)
	label:SetFont("vrmod_menu_small")
	label:SetTextColor(colDim)
	label:SetText(text)
	label:SetTall(26)
	label:Dock(TOP)
	label:DockMargin(2,6,0,2)
	return label
end

local function Scroll(parent)
	local scroll = vgui.Create("DScrollPanel", parent)
	scroll:Dock(FILL)
	return scroll
end

local function BuildItems(parent, pageId)
	local scroll = Scroll(parent)
	local items = Sorted(session.menuPageItems, function(v) return (v.page or "home") == pageId end)
	
	--groups in the order of their first item
	local groups, byName = {}, {}
	for _,item in ipairs(items) do
		local name = item.data.group or ""
		if not byName[name] then
			byName[name] = { name = name }
			groups[#groups+1] = byName[name]
		end
		table.insert(byName[name], item)
	end
	
	local columns, tall, gap = 3, 64, 8
	for _,group in ipairs(groups) do
		if group.name ~= "" then
			Heading(scroll, group.name)
		end
		local row, used = nil, 0
		for _,item in ipairs(group) do
			local data = item.data
			if data.slider then
				row = nil
				local panel = Try(item.id, Slider, scroll, data.title or item.id, data.slider, data.icon)
				if panel then
					panel:SetTall(52)
					panel:Dock(TOP)
					panel:DockMargin(0,0,0,gap)
				end
				continue
			end
			if data.build then
				row = nil
				local panel = vgui.Create("DPanel", scroll)
				panel:SetPaintBackground(false)
				panel:SetTall(data.height or tall)
				panel:Dock(TOP)
				panel:DockMargin(0,0,0,gap)
				Try(item.id, data.build, panel)
				continue
			end
			if not row or used == columns then
				row, used = vgui.Create("DPanel", scroll), 0
				row:SetPaintBackground(false)
				row:SetTall(tall)
				row:Dock(TOP)
				row:DockMargin(0,0,0,gap)
				local thisRow = row
				function thisRow:PerformLayout(w, h)
					local each = (w - gap*(columns-1)) / columns
					for k,child in ipairs(self:GetChildren()) do
						child:SetPos((k-1)*(each+gap), 0)
						child:SetSize(each, h)
					end
				end
			end
			used = used + 1
			local button = Button(row, data.title or item.id, data.icon, function()
				if data.keepOpen or data.state then
					Try(item.id, data.func)
					return
				end
				Close()
				timer.Simple(0, function() Try(item.id, data.func) end) --it may open another menu
			end)
			button.lit = data.state and function() return Try(item.id, data.state) end
		end
	end
end

session.BuildMenuItems = BuildItems --for pages with their own build that also show their items

local function ShowPage(id)
	local page = session.menuPages[id]
	if not page then
		id, page = "home", session.menuPages.home
	end
	currentPage = id
	content:Clear()
	if page.build then
		Try(id, page.build, content)
	else
		BuildItems(content, id)
	end
end

function session.RebuildMenu()
	if IsValid(frame) then
		ShowPage(currentPage)
	end
end

local function CreateMenu()
	frame = vgui.Create("DPanel")
	frame:SetPos(0,0)
	frame:SetSize(width,height)
	function frame:Paint(w, h)
		draw.RoundedBox(14, 0, 0, w, h, colBack)
	end
	
	local top = vgui.Create("DPanel", frame)
	top:Dock(TOP)
	top:SetTall(64)
	function top:Paint(w, h)
		local page = session.menuPages[currentPage]
		draw.SimpleText(page and page.title or "VRMod", "vrmod_menu_title", 236, h/2, colText, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		draw.SimpleText("VRMod", "vrmod_menu_title", 20, h/2, colAccent, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		if not LocalPlayer():InVehicle() then --grip has no action there
			draw.SimpleText("Hold grip to move the menu", "vrmod_menu_small", w-170, h/2, colDim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end
		draw.SimpleText(os.date("%H:%M"), "vrmod_menu_text", w-90, h/2, colDim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
	end
	local close = Button(top, "X", nil, Close)
	close:Dock(RIGHT)
	close:SetWide(48)
	close:DockMargin(0,10,14,10)
	
	local side = vgui.Create("DPanel", frame)
	side:Dock(LEFT)
	side:SetWide(210)
	side:DockMargin(10,0,0,10)
	side:DockPadding(8,8,8,8)
	function side:Paint(w, h)
		draw.RoundedBox(10, 0, 0, w, h, colSide)
	end
	
	content = vgui.Create("DPanel", frame)
	content:SetPaintBackground(false)
	content:Dock(FILL)
	content:DockMargin(16,0,14,10)
	
	--bottom first, the page list gets the rest
	local confirmUntil = 0
	local exit = Button(side, function() return RealTime() < confirmUntil and "Really exit?" or "Exit VR" end, "icon16/door_out.png", function()
		if RealTime() > confirmUntil then
			confirmUntil = RealTime() + 3
			return
		end
		Close()
		timer.Simple(0, VRUtilClientExit)
	end)
	exit:Dock(BOTTOM)
	exit:SetTall(52)
	local mic = Button(side, function() return vrmod.IsMicrophoneOn() and "Mic on" or "Mic off" end, "icon16/sound.png", function()
		vrmod.SetMicrophone(not vrmod.IsMicrophoneOn())
	end)
	mic.lit = vrmod.IsMicrophoneOn
	mic:Dock(BOTTOM)
	mic:SetTall(52)
	mic:DockMargin(0,8,0,8)
	
	local pages = Scroll(side)
	for _,page in ipairs(Sorted(session.menuPages)) do
		local tab = Button(pages, page.data.title or page.id, page.data.icon, function() ShowPage(page.id) end)
		tab.background = colSide
		tab.lit = function() return currentPage == page.id end
		tab:Dock(TOP)
		tab:SetTall(52)
		tab:DockMargin(0,0,0,6)
	end
	
	ShowPage(currentPage)
	return frame
end

--where the player has put the menu, relative to the head
local movedPos, movedAng

function session.ResetMenuPosition()
	movedPos, movedAng = nil, nil
end

--called when a menu was moved with the grip button, with its center
hook.Add("VRMod_MenuMoved","vrmod_menu",function(uid, center, ang)
	if uid ~= menuUid then return end
	local hmd = session.tracking.hmd
	local offset, offsetAng = WorldToLocal(center, ang, hmd.pos, Angle(0,hmd.ang.yaw,0))
	if offset.x < math.max(math.abs(offset.y), math.abs(offset.z)) then return end --put away, the next time it should be in view again
	movedPos, movedAng = offset, offsetAng
end)

--position and angle for a new menu, in front of the head, a bit down and tilted back. Or at centerPos, relative to the head
function session.PlaceMenu(width, height, scale, centerPos, centerAng)
	--Forward() = right, Right() = down, Up() = towards the player
	local hmd = session.tracking.hmd
	local ang = Angle(0,hmd.ang.yaw-90,75)
	local center = hmd.pos + Angle(0,hmd.ang.yaw,0):Forward()*28 - Vector(0,0,6)
	if centerPos then
		center, ang = LocalToWorld(centerPos, centerAng, hmd.pos, Angle(0,hmd.ang.yaw,0))
	end
	local pos = center - ang:Forward()*width*scale*0.5 - ang:Right()*height*scale*0.5
	return WorldToLocal(pos, ang, session.origin, session.originAngle)
end

--page: its id, or nil for the last one
function session.MenuOpen(page)
	if not session.tracking.hmd then return end
	currentPage = page or currentPage
	if VRUtilIsMenuOpen(menuUid) then
		if page then
			ShowPage(page)
		end
		return
	end
	vrmod.CloseChat()
	hook.Run("VRMod_BuildMenu")
	local panel = CreateMenu()
	
	local pos, ang = session.PlaceMenu(width, height, scale, movedPos, movedAng)
	VRUtilMenuOpen(menuUid, width, height, panel, 4, pos, ang, scale, true, function()
		panel:Remove()
	end)
end

session.MenuClose = Close

--the menu button: closes whatever is open, otherwise opens the menu
function session.MenuToggle()
	session.WeaponMenuCancel()
	if hook.Call("VRMod_OpenQuickMenu") == false then return end
	if VRUtilIsMenuOpen(menuUid) then
		Close()
	else
		session.MenuOpen()
	end
end

--the pages and items of vrmod itself

vrmod.AddMenuPage("home", { title = "Home", icon = "icon16/house.png", order = 0 })
vrmod.AddMenuPage("settings", { title = "Settings", icon = "icon16/cog.png", order = 900 })

vrmod.AddMenuItem("vrmod_undo", { title = "Undo", icon = "icon16/arrow_undo.png", order = 70, keepOpen = true, func = function()
	LocalPlayer():ConCommand("gmod_undo")
end })


--items from vrmod.AddInGameMenuItem
local legacyIcons = {
	["Spawn Menu"] = "icon16/application_view_tile.png", ["Context Menu"] = "icon16/wrench.png", ["Chat"] = "icon16/comments.png",
	["Settings"] = "icon16/cog.png", ["Map Browser"] = "icon16/map.png", ["Toggle Noclip"] = "icon16/arrow_out.png",
	["Calibrate Full-body Tracking"] = "icon16/user.png", ["Body tracker missing"] = "icon16/user_gray.png", ["Cancel calibration"] = "icon16/cancel.png",
	["Turn off full body"] = "icon16/user_delete.png", ["Turn on full body"] = "icon16/user_add.png", ["Reset Vehicle View"] = "icon16/car.png",
}
--where vrmod's own ones are on the page. Those of others come after them, by slot, and the map browser is the last one
local legacyOrder = {
	["Spawn Menu"] = 10, ["Calibrate Full-body Tracking"] = 20, ["Body tracker missing"] = 20, ["Cancel calibration"] = 20,
	["Turn off full body"] = 21, ["Turn on full body"] = 21, ["Chat"] = 30, ["Context Menu"] = 40, --mirror 50
	["Toggle Noclip"] = 60, ["Reset Vehicle View"] = 65, --undo 70, number pad 75
	["Flexbinder"] = 80, ["Map Browser"] = 1000,
}
local added = {}
hook.Add("VRMod_BuildMenu","vrmod_legacy",function()
	for id in pairs(added) do
		vrmod.RemoveMenuItem(id)
	end
	added = {}
	for _,v in ipairs(session.menuItems) do
		local id = "legacy_"..v.name
		added[id] = true
		local settings = v.name == "Settings"
		vrmod.AddMenuItem(id, {
			title = settings and "Settings window" or v.name == "Calibrate Full-body Tracking" and "Calibrate body" or v.name == "Body tracker missing" and session.CalibrateBodyTitle or v.name,
			icon = legacyIcons[v.name] or "icon16/plugin.png",
			page = settings and "settings" or "home",
			group = settings and "More" or nil,
			order = settings and 900 or legacyOrder[v.name] or 100 + (v.slot or 0) + (v.slotPos or 0)*0.01,
			visible = v.name == "Reset Vehicle View" and function() return LocalPlayer():InVehicle() end or nil,
			func = v.func,
		})
	end
end)
