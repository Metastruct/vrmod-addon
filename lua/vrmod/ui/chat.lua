if SERVER then return end

--[[

	The vr chat window: messages, a keyboard, and switches for the microphone and name tags.

	Addons can replace or extend it:

	hook VRMod_OpenChat()			open your own chat instead and return its panel, or true if it isn't a panel. With true,
									call vrmod.CloseChat() when the player closes it
	hook VRMod_CloseChat()			close it again, only runs if your chat is open
	hook VRMod_ChatMessage(parts)	a new message, parts is what chat.AddText gets, with players replaced by their
									color and name. Return true to keep it out of the vr chat
	vrmod.OpenChat(), vrmod.CloseChat(), vrmod.IsChatOpen()
	vrmod.GetChatLog()				the last messages, oldest first
	vrmod.CreateKeyboard(parent, onKey)		a panel with keys, onKey gets the character, "back" or "enter"

--]]

local session = vrmod.state.session

local menuUid = "chat"
local width, height, scale = 900, 760, 0.024
local maxMessages = 60
local chatLog = {}
local frame, log
local text = "" --kept while the window is closed
local replaced = false --the chat of an addon that is open: its panel or true
local nametags = false

local function ToggleNametags()
	nametags = not nametags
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
	log:GotoTextEnd()
end

local function AddMessage(parts)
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
			parts[#parts+1] = GAMEMODE:GetTeamColor(part)
			parts[#parts+1] = part:Nick()
		else
			parts[#parts+1] = IsColor(part) and part or tostring(part)
		end
	end
	AddMessage(parts)
end

--keyboard

local rows = { "1234567890+", "qwertyuiopå", "asdfghjklöä", "zxcvbnm,.-'" }
local shiftedRows = { "!\"#$%&/()=?", "QWERTYUIOPÅ", "ASDFGHJKLÖÄ", "ZXCVBNM;:_*" }
local utf8Character = "[%z\1-\127\194-\244][\128-\191]*"

function vrmod.CreateKeyboard(parent, onKey)
	local panel = vgui.Create("DPanel", parent)
	panel:SetPaintBackground(false)
	local shift, keys = false, {}
	local function Key(row, column, wide, label, icon, onClick)
		local key = session.MenuButton(panel, label, icon, onClick)
		key.centered = true
		keys[#keys+1] = { panel = key, row = row, column = column, wide = wide }
		return key
	end
	for y = 1,#rows do
		local normal, shifted = {}, {}
		for c in string.gmatch(rows[y], utf8Character) do normal[#normal+1] = c end
		for c in string.gmatch(shiftedRows[y], utf8Character) do shifted[#shifted+1] = c end
		for x = 1,#normal do
			local function Character() return shift and shifted[x] or normal[x] end
			Key(y, x-1, 1, Character, nil, function()
				onKey(Character())
				shift = false
			end)
		end
	end
	Key(5, 0, 2, "Shift", nil, function() shift = not shift end).lit = function() return shift end
	Key(5, 2, 5, "Space", nil, function() onKey(" ") end)
	Key(5, 7, 2, "Back", nil, function() onKey("back") end)
	Key(5, 9, 2, "Enter", nil, function() onKey("enter") end)
	function panel:PerformLayout(w, h)
		local cellW, cellH = w/11, h/5
		for _,key in ipairs(keys) do
			key.panel:SetPos(key.column*cellW+2, (key.row-1)*cellH+2)
			key.panel:SetSize(key.wide*cellW-4, cellH-4)
		end
	end
	return panel
end

--window

local function OnKey(key)
	if key == "enter" then
		if string.Trim(text) ~= "" then
			RunConsoleCommand("say", text)
		end
		text = ""
	elseif key == "back" then
		text = string.gsub(text, utf8Character.."$", "")
	elseif #text < 120 then --the game cuts off longer messages
		text = text..key
	end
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
	TopButton("Name tags", "icon16/tag_blue.png", 180, ToggleNametags, function() return nametags end)
	TopButton(function() return vrmod.IsMicrophoneOn() and "Mic on" or "Mic off" end, "icon16/sound.png", 150, function()
		vrmod.SetMicrophone(not vrmod.IsMicrophoneOn())
	end, vrmod.IsMicrophoneOn)
	
	local keyboard = vrmod.CreateKeyboard(frame, OnKey)
	keyboard:Dock(BOTTOM)
	keyboard:SetTall(310)
	keyboard:DockMargin(12,0,12,12)
	
	local input = vgui.Create("DPanel", frame)
	input:Dock(BOTTOM)
	input:SetTall(48)
	input:DockMargin(14,8,14,8)
	function input:Paint(w, h)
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
