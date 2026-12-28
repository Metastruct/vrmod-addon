if SERVER then return end

--The scoreboard, shown while the microphone button is held. A short press switches the microphone.
--Two fast presses open the chat, or close it. hook VRMod_MicrophoneDoubleTap(): return true to do something else.
--The scoreboard works with every scoreboard that uses the hooks ScoreboardShow and ScoreboardHide and shows a panel.

local session = vrmod.state.session

local holdTime = 0.35
local doubleTime = 0.35 --between letting go two times
local lastTap, microphoneBefore = nil, false
local shown = false

local width, height = 1366, 768 --windows in vr, see popups.lua

--Scoreboards use ScrW() and ScrH(), which can be bigger than the window in vr: keep them inside and centered.
local fitted = {}
local function Fit(panel)
	if not fitted[panel] then
		fitted[panel] = true
		local setSize, setPos = panel.SetSize, panel.SetPos
		local function Center(self)
			local w, h = self:GetSize()
			setPos(self, math.floor((width-w)/2), math.floor((height-h)/2))
		end
		function panel:SetSize(w, h)
			if not session.active then return setSize(self, w, h) end
			setSize(self, math.min(w, width), math.min(h, height))
			Center(self)
		end
		function panel:SetPos(x, y)
			if not session.active then return setPos(self, x, y) end
			Center(self)
		end
	end
	panel:InvalidateLayout(true)
end

local function RestoreSizes()
	for panel in pairs(fitted) do
		if IsValid(panel) then
			panel:InvalidateLayout()
		else
			fitted[panel] = nil
		end
	end
end

--Popups get a window in vr. Some scoreboards, like the one of Trouble in Terrorist Town, are plain panels: make every
--panel that appears a popup, each time, because the window is closed when the panel is hidden.
local function ShowScoreboard()
	local before = {}
	for _,panel in ipairs(vgui.GetWorldPanel():GetChildren()) do
		before[panel] = panel:IsVisible()
	end
	hook.Run("ScoreboardShow")
	for _,panel in ipairs(vgui.GetWorldPanel():GetChildren()) do
		if panel:IsVisible() and not before[panel] then
			Fit(panel)
			panel:MakePopup()
			panel:SetKeyboardInputEnabled(false)
		end
	end
end

local function Hide()
	timer.Remove("vrmod_scoreboard")
	if not shown then return end
	shown = false
	hook.Run("ScoreboardHide")
	if session.active then
		session.cursorFunctions.EnableScreenClicker(session.menuFocus and true or false) --some scoreboards turn it off, menus need it
	end
end

function session.MicrophoneButton(pressed)
	if pressed then
		timer.Create("vrmod_scoreboard", holdTime, 1, function()
			if not session.active then return end
			shown = true
			ShowScoreboard()
		end)
		return
	end
	if timer.Exists("vrmod_scoreboard") then --let go before the scoreboard was shown
		if lastTap and RealTime()-lastTap < doubleTime then
			lastTap = nil
			session.CloseMicrophoneNotice() --it was for the chat
			if vrmod.IsMicrophoneOn() ~= microphoneBefore then
				vrmod.SetMicrophone(microphoneBefore)
			end
			if hook.Run("VRMod_MicrophoneDoubleTap") ~= true then
				if vrmod.IsChatOpen() then
					vrmod.CloseChat()
				else
					vrmod.OpenChat()
				end
			end
		elseif session.IsMicrophoneNoticeOpen() then --two fast presses answer the notice now, not the chat
			lastTap = nil
			vrmod.SetMicrophone(true)
		else
			lastTap, microphoneBefore = RealTime(), vrmod.IsMicrophoneOn()
			vrmod.SetMicrophone(not microphoneBefore)
		end
	end
	Hide()
end

hook.Add("VRMod_Exit","vrmod_scoreboard",function(ply)
	if ply ~= LocalPlayer() then return end
	Hide()
	RestoreSizes()
end)
hook.Add("VRMod_EnterVehicle","vrmod_scoreboard",Hide)
hook.Add("VRMod_ExitVehicle","vrmod_scoreboard",Hide)
