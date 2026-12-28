if SERVER then return end

--[[

	The vr chat window: messages and switches for the microphone, name tags and the chat above the left hand.

	Addons can replace or extend it:

	hook VRMod_OpenChat()			open your own chat instead and return its panel, or true if it isn't a panel. With true,
									call vrmod.CloseChat() when the player closes it
	hook VRMod_CloseChat()			close it again, only runs if your chat is open
	hook VRMod_ChatMessage(parts)	a new message, parts is what chat.AddText gets, with players replaced by their
									color and name. Return true to keep it out of the vr chat, also of the one above the
									left hand (ui/hand_chat.lua). parts.time is RealTime(), parts.player the first player
									in it (nil if there is none), parts.color their color
	vrmod.OpenChat(), vrmod.CloseChat(), vrmod.IsChatOpen()
	vrmod.GetChatLog()				the last messages, oldest first

	The keyboard is in ui/keyboard.lua.

--]]

local session = vrmod.state.session

local menuUid = "chat"
local width, height, scale = 900, 440, 0.024
local maxMessages = 60
local chatLog = {}
local frame, log
local text = "" --kept while the window is closed
local replaced = false --the chat of an addon that is open: its panel or true
local nametags = false

--Servers with name tags of their own can use those for the button:
--	hook VRMod_ToggleNametags(on)	return true if you show your own instead
--	hook VRMod_NametagsState()		return true or false if yours are shown or not
local function AreNametagsOn()
	local on = hook.Run("VRMod_NametagsState")
	if on ~= nil then return on end
	return nametags
end

local function ToggleNametags()
	nametags = not AreNametagsOn()
	if nametags then
		if hook.Run("VRMod_ToggleNametags",true,session) ~= nil then return end
		hook.Add( "PostDrawTranslucentRenderables", "vrutil_hook_nametags", function( depth, sky )
			if not session.threePoints or depth or sky then return end
			surface.SetFont("vrmod_Verdana37")
			surface.SetDrawColor( 0, 0, 0, 128 )
			local ep = EyePos()
			for k,v in pairs(player.GetAll()) do
				if v == LocalPlayer() or ep:DistToSqr(v:GetPos()) > 1024^2 then continue end
				local mtx = v:GetBoneMatrix(v:LookupBone("ValveBiped.Bip01_Head1") or -1)
				local pos = mtx and mtx:GetTranslation()+Vector(0,0,15) or v:GetPos()+Vector(0,0,74)
				cam.Start3D2D( pos, Angle(0,(session.tracking.hmd.pos - v:GetPos()):Angle().yaw+90,90), 0.1 )
					local textWidth, textHeight = surface.GetTextSize(v:Nick())
					surface.DrawRect(textWidth*-0.5-5,0,textWidth+10,textHeight)
					surface.SetTextPos( textWidth*-0.5, 0 )
					surface.SetTextColor( GAMEMODE:GetTeamColor( v ) )
					surface.DrawText( v:Nick() )
				cam.End3D2D()
			end
		end )
	else
		hook.Remove( "PostDrawTranslucentRenderables", "vrutil_hook_nametags")
		hook.Run("VRMod_ToggleNametags",false)
	end
end

--messages

local function Append(parts)
	if not IsValid(log) then return end
	log:InsertColorChange(151, 211, 255, 255)
	for _,part in ipairs(parts) do
		if IsColor(part) then
			log:InsertColorChange(part.r, part.g, part.b, 255)
		else
			log:AppendText(tostring(part))
		end
	end
	log:AppendText("\n")
	log.toEndUntil = RealTime() + 0.3 --it can't scroll before the text has been laid out, when it is drawn
end

local function AddMessage(parts)
	parts.time = RealTime()
	if hook.Run("VRMod_ChatMessage", parts) == true then return end
	chatLog[#chatLog+1] = parts
	if #chatLog > maxMessages then
		table.remove(chatLog, 1)
	end
	Append(parts)
end

function vrmod.GetChatLog()
	return chatLog
end

hook.Add("ChatText","vrutil_hook_chattext",function(index, name, message, kind)
	AddMessage(kind == "joinleave" and {Color(162, 255, 162, 255), message} or {message})
end)

local orig = session.chatAddText or chat.AddText --not our own if this file is reloaded
session.chatAddText = orig
chat.AddText = function(...)
	orig(...)
	local parts = {}
	for i = 1,select("#", ...) do
		local part = select(i, ...)
		if isentity(part) and IsValid(part) and part:IsPlayer() then
			local color = GAMEMODE:GetTeamColor(part)
			if not parts.player then
				parts.player, parts.color = part, color
			end
			parts[#parts+1] = color
			parts[#parts+1] = part:Nick()
		else
			parts[#parts+1] = IsColor(part) and part or tostring(part)
		end
	end
	AddMessage(parts)
end

--window

local function OpenKeyboard()
	vrmod.OpenKeyboard({
		get = function() return text end,
		set = function(new) text = new end,
		allow = function(c, before) return #before + #c <= 120 end, --the game cuts off longer messages
		enter = function()
			if string.Trim(text) ~= "" then
				RunConsoleCommand("say", text)
			end
			text = ""
		end,
		valid = function() return IsValid(frame) end,
		keepOpen = true,
	})
end

local function CreateWindow()
	local colors = session.menuColors
	frame = vgui.Create("DPanel")
	frame:SetPos(0,0)
	frame:SetSize(width,height)
	function frame:Paint(w, h)
		draw.RoundedBox(14, 0, 0, w, h, colors.back)
	end
	
	local top = vgui.Create("DPanel", frame)
	top:Dock(TOP)
	top:SetTall(60)
	function top:Paint(w, h)
		draw.SimpleText("Chat", "vrmod_menu_title", 20, h/2, colors.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
	local function TopButton(title, icon, wide, onClick, lit)
		local button = session.MenuButton(top, title, icon, onClick)
		button:Dock(RIGHT)
		button:SetWide(wide)
		button:DockMargin(0,8,10,8)
		button.lit = lit
	end
	TopButton("X", nil, 48, vrmod.CloseChat)
	TopButton("Name tags", "icon16/tag_blue.png", 180, ToggleNametags, AreNametagsOn)
	TopButton("Hand chat", "icon16/comments.png", 180, function() session.ToggleHandChat() end, function() return session.IsHandChatOn() end)
	TopButton(function() return vrmod.IsMicrophoneOn() and "Mic on" or "Mic off" end, "icon16/sound.png", 150, function()
		vrmod.SetMicrophone(not vrmod.IsMicrophoneOn())
	end, vrmod.IsMicrophoneOn)
	
	local input = vgui.Create("DPanel", frame)
	input:Dock(BOTTOM)
	input:SetTall(48)
	input:DockMargin(14,8,14,14)
	input:SetCursor("beam")
	input.OnMousePressed = OpenKeyboard
	input:SetZPos(1)
	function input:Paint(w, h)
		--the last lines of the messages are drawn lower than their panel when it is not scrolled to the end
		local clipping = DisableClipping(true)
		surface.SetDrawColor(colors.back)
		surface.DrawRect(0, -8, w, h+8)
		DisableClipping(clipping)
		draw.RoundedBox(8, 0, 0, w, h, colors.tile)
		if text == "" then
			draw.SimpleText("Type a message", "vrmod_menu_text", 14, h/2, colors.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			return
		end
		--long messages: the end stays visible
		surface.SetFont("vrmod_menu_text")
		local overflow = surface.GetTextSize(text) > w-28
		draw.SimpleText(text..(RealTime()%1 < 0.5 and "|" or ""), "vrmod_menu_text", overflow and w-14 or 14, h/2, colors.text, overflow and TEXT_ALIGN_RIGHT or TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
	
	log = vgui.Create("RichText", frame)
	log:Dock(FILL)
	log:DockMargin(14,0,14,0)
	function log:PerformLayout()
		self:SetFontInternal("vrmod_menu_text")
		self:SetBGColor(colors.side)
	end
	function log:Think()
		if self.toEndUntil then
			self:GotoTextEnd()
			if RealTime() > self.toEndUntil then
				self.toEndUntil = nil
			end
		end
	end
	for _,parts in ipairs(chatLog) do
		Append(parts)
	end
	return frame
end

function vrmod.IsChatOpen()
	if replaced and replaced ~= true and not (IsValid(replaced) and replaced:IsVisible()) then
		replaced = false --closed by the player
	end
	return replaced ~= false or VRUtilIsMenuOpen(menuUid)
end

function vrmod.OpenChat()
	if vrmod.IsChatOpen() or not session.tracking.hmd then return end
	local own = hook.Run("VRMod_OpenChat")
	if own then
		replaced = own
		return
	end
	session.MenuClose() --both windows open at the same place
	local panel = CreateWindow()
	local pos, ang = session.PlaceMenu(width, height, scale)
	VRUtilMenuOpen(menuUid, width, height, panel, 4, pos, ang, scale, true, function()
		panel:Remove()
	end)
	OpenKeyboard()
end

function vrmod.CloseChat()
	if not vrmod.IsChatOpen() then return end
	if replaced then
		replaced = false
		hook.Run("VRMod_CloseChat")
		return
	end
	VRUtilMenuClose(menuUid)
end

--both windows open at the same place
hook.Add("VRMod_OpenQuickMenu","vrmod_chat",function()
	VRUtilMenuClose(menuUid)
end)

hook.Add("VRMod_Exit","vrmod_chat",function(ply)
	if ply == LocalPlayer() then
		vrmod.CloseChat()
	end
end)

vrmod.AddInGameMenuItem("Chat", 1, 0, function()
	if vrmod.IsChatOpen() then
		vrmod.CloseChat()
	else
		vrmod.OpenChat()
	end
end)
