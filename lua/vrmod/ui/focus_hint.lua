if SERVER then return end

--Clicks don't reach the menus while the game's own menu is open or another window has the focus. A small note at the
--right hand says so whenever a button is pressed meanwhile.

local session = vrmod.state.session

local _, settings = vrmod.AddCallbackedConvar("vrmod_focushint", nil, "1", nil, nil, nil, nil, tobool)

local uid = "vrmod_focus_hint"
local width, height, scale = 460, 76, 0.016
local showTime = 2.5
local closeAt, shown = 0, nil
local ignored = { boolean_walk = true, boolean_turnleft = true, boolean_turnright = true, boolean_sprint = true, boolean_slowwalk = true }

local function Reason()
	if gui.IsGameUIVisible() then
		return "The game's main menu is open", GetConVar("vrmod_quickmenu"):GetBool() and "Hold the menu button to close it" or "Close it on the desktop"
	elseif not system.HasFocus() then
		return "The game window is not focused", "Click it on the desktop"
	end
end

local function Close()
	shown = nil
	VRUtilMenuClose(uid)
end

local function Show(title, text)
	closeAt = RealTime() + showTime
	if shown == title..text and VRUtilIsMenuOpen(uid) then return end
	shown = title..text
	if not VRUtilIsMenuOpen(uid) then
		--below the pointer beam, facing the player
		VRUtilMenuOpen(uid, width, height, nil, 2, Vector(7, width*scale/2, -1.5), Angle(0,-90,60), scale, false)
	end
	VRUtilMenuRenderStart(uid)
	draw.RoundedBox(12, 0, 0, width, height, Color(20,22,30,225))
	draw.SimpleText(title, "vrmod_menu_text", width/2, 24, Color(255,200,90), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText(text, "vrmod_menu_small", width/2, 53, Color(240,242,247), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	VRUtilMenuRenderEnd()
end

hook.Add("VRMod_Input","vrmod_focus_hint",function(action, pressed)
	if pressed ~= true or ignored[action] or not settings.vrmod_focushint or not session.active then return end
	local title, text = Reason()
	if title then
		Show(title, text)
	end
end)

hook.Add("VRMod_PreRender","vrmod_focus_hint",function()
	if shown and (RealTime() > closeAt or not Reason()) then
		Close()
	end
end)

hook.Add("VRMod_Exit","vrmod_focus_hint",function(ply)
	if ply == LocalPlayer() and shown then
		Close()
	end
end)
