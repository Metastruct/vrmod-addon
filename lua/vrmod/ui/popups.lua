if SERVER then return end

local session = vrmod.state.session

local meta = getmetatable(vgui.GetWorldPanel())
local orig = meta.MakePopup

local popups = {} --slot number = panel
local plainWindows = setmetatable({}, { __mode = "k" }) --panels that are not popups
local basePos, baseAng
local cursorWanted = false --what somebody else than vrmod has asked for

--plain: it is not a popup and doesn't become one
local function OpenWindow(panel, plain)
	timer.Simple(0.001,function() --wait because makepopup might be called before menu is fully built
		if not IsValid(panel) then return end
		
		local owner = nil
	
		if panel:GetName() == "DMenu" then
			--temporary hack because paintmanual doesnt seem to work on the dmenu for some reason
			owner = panel
			panel = panel:GetChildren()[1]
			if not IsValid(panel) then return end
			panel.Paint = function(self,w,h) surface.SetDrawColor(255,255,255,255) surface.DrawRect( 0, 0, w, h ) end
		end
	
		local slot = 0 --in front of every open popup
		for k,v in pairs(popups) do
			if v == panel and VRUtilIsMenuOpen("popup_"..k) then return end
			slot = math.max(slot, k+1)
		end
		
		if slot == 0 then
			local ang = Angle(0,session.tracking.hmd.ang.yaw-90,45)
			basePos, baseAng = WorldToLocal( session.tracking.hmd.pos + Vector(0,0,-20) + Angle(0,session.tracking.hmd.ang.yaw,0):Forward()*30 + ang:Forward()*1366*-0.02 + ang:Right()*768*-0.02, ang, session.origin, session.originAngle)
		end
		
		--right = down, up = normal, forward = right
		local ang = baseAng
		local pos = basePos + ang:Up()*slot*0.1
		
		popups[slot] = panel
		plainWindows[panel] = plain
		local menu = VRUtilMenuOpen("popup_"..slot,1366,768, panel, 4, pos, ang, 0.04, true, function()
			timer.Simple(0.001,function()
				if not session.active and IsValid(panel) then
					--make sure we don't leave unclickable panels open when exiting vr
					if not plain then
						panel:MakePopup()
					elseif panel:IsVisible() and cursorWanted then --some are closed but still visible, out of the screen
						gui.EnableScreenClicker(true)
					end
				end
			end)
			popups[slot] = nil
		end, owner)
		if menu then
			menu.bounded = true
			--moved with the grip button: dropdowns and dialogs stay with their window
			menu.onMoved = function()
				basePos, baseAng = menu.pos - menu.ang:Up()*slot*0.1, menu.ang
				for k in pairs(popups) do
					local other = session.menus["popup_"..k]
					if other then
						other.pos, other.ang = basePos + baseAng:Up()*k*0.1, baseAng
					end
				end
			end
		end

	end)
end

meta.MakePopup = function(...)
	local args = {...}
	orig(unpack(args))
	
	if not session.threePoints then return end
	
	OpenWindow(args[1])
end

--Experimental: some windows are not popups, they are shown together with the mouse cursor. So a panel that has just
--appeared when something turns the cursor on is a window. What was there before is not, it may be a part of the hud.
local originals = session.cursorFunctions
local appeared = {} --panel = when
local watching = false
local newFor = 2 --seconds, windows can fade in before they turn the cursor on

local function IsOpen(panel)
	for _,menu in pairs(session.menus) do
		if menu.panel == panel or menu.owner == panel then return true end
	end
	return false
end

local function UpdateAppeared()
	for panel in pairs(appeared) do
		if not IsValid(panel) or not panel:IsVisible() then
			appeared[panel] = nil
		end
	end
	for _,panel in ipairs(vgui.GetWorldPanel():GetChildren()) do
		if panel:IsVisible() and not appeared[panel] then
			appeared[panel] = RealTime()
		end
	end
end

local function KeepInside(panel)
	local x, y = panel:GetPos()
	local w, h = panel:GetSize()
	local newX, newY = math.Clamp(x, 0, math.max(1366-w, 0)), math.Clamp(y, 0, math.max(768-h, 0))
	if newX ~= x or newY ~= y then
		panel:SetPos(newX, newY)
	end
end

--Windows can move by themselves, for example slide in from the edge of the screen, which is bigger. When the cursor is off
--they may slide out again.
local function KeepWindowsInside()
	if not cursorWanted then return end
	for slot,panel in pairs(popups) do
		if plainWindows[panel] and IsValid(panel) then
			KeepInside(panel)
		end
	end
end

local function OpenNewWindows()
	if not watching then return end --everything would look new
	UpdateAppeared()
	for _,panel in ipairs(vgui.GetWorldPanel():GetChildren()) do
		local since = appeared[panel]
		if since and RealTime()-since < newFor and panel:IsMouseInputEnabled() and panel:GetWide() >= 64 and panel:GetTall() >= 32 and not IsOpen(panel) then
			OpenWindow(panel, true)
		end
	end
end

local convarValues

local function SetWatching(on)
	appeared = {}
	watching = on and true or false
	if not on then
		timer.Remove("vrmod_plain_windows")
		hook.Remove("VRMod_PreRender","vrmod_plain_windows")
		return
	end
	hook.Add("VRMod_PreRender","vrmod_plain_windows",KeepWindowsInside)
	UpdateAppeared()
	for panel in pairs(appeared) do
		appeared[panel] = -newFor
	end
	timer.Create("vrmod_plain_windows", 0.25, 0, UpdateAppeared)
end

convarValues = select(2, vrmod.AddCallbackedConvar("vrmod_experimental_windows", nil, "0", nil, "Experimental: in VR also show windows that are not popups but turn the mouse cursor on", nil, nil, tobool, function(on)
	SetWatching(on and session.active)
end))

gui.EnableScreenClicker = function(enabled, ...)
	originals.EnableScreenClicker(enabled, ...)
	cursorWanted = enabled and true or false
	if not enabled or not session.threePoints or not convarValues.vrmod_experimental_windows then return end
	timer.Simple(0, function() --popups and the windows of vrmod come first
		if session.threePoints and convarValues.vrmod_experimental_windows then
			OpenNewWindows()
		end
	end)
end

--A modal window would take the mouse away from every other menu, also from the keyboard
local origDoModal = meta.DoModal
meta.DoModal = function(...)
	if session.active then return end
	return origDoModal(...)
end

hook.Add("VRMod_Start","dermapopups",function(ply)
	if ply ~= LocalPlayer() then return end
	vgui.GetWorldPanel():SetSize(1366,768)
	SetWatching(convarValues.vrmod_experimental_windows)
end)

if session.active and session.threePoints then --this file has been loaded again
	SetWatching(convarValues.vrmod_experimental_windows)
end

hook.Add("VRMod_Exit","dermapopups",function(ply)
	if ply ~= LocalPlayer() then return end
	vgui.GetWorldPanel():SetSize(ScrW(),ScrH())
	SetWatching(false)
end)
