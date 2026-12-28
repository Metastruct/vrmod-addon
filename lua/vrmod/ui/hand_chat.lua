if SERVER then return end

--[[

	The chat above the left hand, the counterpart of hand_info.lua. New messages are bright for a moment and stay for a
	while. Looking at the hand also shows the older ones.

	Hooks to change or replace it, view is always the same table:

	hook VRMod_HandChatMessage(message)	return false to leave this message out. Asked once for every message
	hook VRMod_HandChatLayout(view)		before every frame that shows it: change anything in view, or return false to
										hide it for this frame
	hook VRMod_DrawHandChat(view)		return true to draw everything yourself. Set view.height to how tall that is, in pixels,
										so that looking at the upper part also counts as looking
	hook VRMod_DrawHandChatMessage(view, message, x, y, w, h, alpha)
										return true to draw this message yourself, inside of cam.Start3D2D
	hook VRMod_HandChatDrawn(view, x, y, w, h)
										after the default one was drawn, to add something. Also inside of cam.Start3D2D
	To keep a message out of every vr chat use VRMod_ChatMessage, see ui/chat.lua.

	view:	messages		what is shown, newest first. Each is what chat.AddText got (colors and texts), and has
							time (RealTime), player (the sender, or nil), color (of the stripe)
			appear			appear[message]: 0 to 1, how far it has moved in
			pos, ang		for cam.Start3D2D, x is centered and up is negative y
			scale, width	size of a pixel, and pixels
			alpha, looking	0 to 1, and whether the player looks at the hand
			style			colors and sizes, see below. This is only made once, so changes stay. Everything else in view is
							set again before every frame

	Example, a red background, and only messages of players:

		local red = Color(60, 0, 0)
		hook.Add("VRMod_HandChatLayout", "my_addon", function(view)
			view.style.back = red
		end)
		hook.Add("VRMod_HandChatMessage", "my_addon", function(message)
			if not message.player then return false end
		end)

--]]

local session = vrmod.state.session

local _, settings = vrmod.AddCallbackedConvar("vrmod_hand_chat", nil, "2", nil, nil, 0, 2, tonumber) --0 off, 1 new messages, 2 also older ones when looking
vrmod.AddCallbackedConvar("vrmod_hand_chat_time", nil, "12", nil, nil, nil, nil, tonumber)
vrmod.AddCallbackedConvar("vrmod_hand_chat_size", nil, "1", nil, nil, nil, nil, tonumber)
vrmod.AddCallbackedConvar("vrmod_hand_chat_dim", nil, "0.35", nil, nil, nil, nil, tonumber)

--the switch in the chat window, turning it on again goes back to the mode it had
local lastMode = 2
function session.IsHandChatOn()
	return settings.vrmod_hand_chat ~= 0
end
function session.ToggleHandChat()
	local on = session.IsHandChatOn()
	if on then
		lastMode = settings.vrmod_hand_chat or 2
	end
	RunConsoleCommand("vrmod_hand_chat", on and "0" or tostring(lastMode))
end

surface.CreateFont("vrmod_hand_chat", { font = "Roboto", size = 28, weight = 500, antialias = true, extended = true })
surface.CreateFont("vrmod_hand_chat_small", { font = "Roboto", size = 20, weight = 500, antialias = true, extended = true })

local style = {
	font = "vrmod_hand_chat", smallFont = "vrmod_hand_chat_small",
	text = Color(225,232,245), dim = Color(165,172,188), back = Color(10,12,18), backAlpha = 0.68,
	lineHeight = 32, padding = 10, gap = 6, corner = 8, stripe = 5,
	maxLines = 5,		--of one message
	newMessages = 4,	--at the same time
	oldMessages = 8,	--while looking at the hand
}
local newTime = 2.5 --seconds that a new message stays bright
local lookDelay = 0.25
local maxCharacters = 400

local appear = setmetatable({}, { __mode = "k" })
local layouts = setmetatable({}, { __mode = "k" })
local accepted = setmetatable({}, { __mode = "k" }) --what VRMod_HandChatMessage said
local alpha = 0 --view.alpha belongs to the hooks
local view = { style = style, appear = appear, messages = {}, width = 620, alpha = 0, looking = false }
local lookingSince = nil
local height = 0 --of what was drawn last
local shown = false

--text

local utf8Character = "[%z\1-\127\194-\244][\128-\191]*"

--lines of runs: { text, color, x }
local function Layout(message, width)
	surface.SetFont(style.font)
	local lines, line, x, color, left = { {} }, nil, 0, style.text, maxCharacters
	line = lines[1]
	local function NewLine()
		line, x = {}, 0
		lines[#lines+1] = line
	end
	local function Append(text)
		local run = line[#line]
		if run and run.color == color then
			run.text = run.text..text
		else
			run = { text = text, color = color, x = x }
			line[#line+1] = run
		end
		x = run.x + surface.GetTextSize(run.text)
	end
	for _,part in ipairs(message) do
		if IsColor(part) then
			color = part
			continue
		end
		for word, space in string.gmatch(tostring(part), "(%S*)(%s?)") do
			if word == "" and space == "" or left <= 0 then continue end
			left = left - #word - 1
			local wordWidth = surface.GetTextSize(word)
			if x > 0 and x + wordWidth > width then
				NewLine()
			end
			if wordWidth > width then --longer than a line
				for c in string.gmatch(word, utf8Character) do
					if x > 0 and x + surface.GetTextSize(c) > width then
						NewLine()
					end
					Append(c)
				end
			elseif word ~= "" then
				Append(word)
			end
			if space == "\n" then
				NewLine()
			elseif space ~= "" and x > 0 then
				Append(" ")
			end
		end
	end
	while #lines > 1 and #lines[#lines] == 0 do
		lines[#lines] = nil
	end
	if #lines > style.maxLines or left <= 0 then
		for i = #lines,style.maxLines+1,-1 do
			lines[i] = nil
		end
		line = lines[#lines]
		if #line > 0 then
			color = line[#line].color
		end
		Append(" ...")
	end
	return lines
end

local function GetLayout(message, width)
	local layout = layouts[message]
	if not layout or layout.width ~= width or layout.font ~= style.font or layout.maxLines ~= style.maxLines or layout.color ~= style.text or layout.parts ~= #message then
		layout = { width = width, font = style.font, maxLines = style.maxLines, color = style.text, parts = #message, lines = Layout(message, width) }
		layouts[message] = layout
	end
	return layout.lines
end

local function Age(message)
	local seconds = RealTime() - (message.time or 0)
	return seconds < 60 and "now" or seconds < 3600 and math.floor(seconds/60).." min" or math.floor(seconds/3600).." h"
end

--drawing

local drawColor = Color(0,0,0)
local function WithAlpha(color, alpha)
	drawColor.r, drawColor.g, drawColor.b, drawColor.a = color.r, color.g, color.b, alpha
	return drawColor
end

local ageWidth = 62

local function DrawMessage(message, lines, x, y, w, h, alpha)
	local a = alpha*255
	draw.RoundedBox(style.corner, x, y, w, h, WithAlpha(style.back, a*style.backAlpha))
	draw.RoundedBox(2, x+4, y+6, style.stripe, h-12, WithAlpha(message.color or style.dim, a))
	local textX = x + 4 + style.stripe + style.padding
	surface.SetFont(style.font)
	for i,line in ipairs(lines) do
		for _,run in ipairs(line) do
			surface.SetTextColor(run.color.r, run.color.g, run.color.b, a)
			surface.SetTextPos(textX + run.x, y + style.padding/2 + (i-1)*style.lineHeight)
			surface.DrawText(run.text)
		end
	end
	if view.looking then
		draw.SimpleText(Age(message), style.smallFont, x+w-style.padding, y+style.padding/2+5, WithAlpha(style.dim, a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
	end
end

local function DrawAll()
	local w = view.width
	local x, y = -w/2, 0 --upwards from the hand
	local textWidth = w - 4 - style.stripe - style.padding*2 - ageWidth
	for _,message in ipairs(view.messages) do
		local amount = appear[message] or 1
		amount = 1-(1-amount)^2
		local lines = GetLayout(message, textWidth)
		local h = #lines*style.lineHeight + style.padding
		y = y - (h + style.gap)*amount
		local alpha = view.alpha*amount
		if hook.Run("VRMod_DrawHandChatMessage", view, message, x, y, w, h, alpha) ~= true then
			DrawMessage(message, lines, x, y, w, h, alpha)
		end
	end
	height = -y*view.scale
	hook.Run("VRMod_HandChatDrawn", view, x, y, w, -y)
end

--once per frame: what is shown, where, and how bright

--errors of addons must not stop the picture
local hookResult
local function AskMessage(message)
	hookResult = hook.Run("VRMod_HandChatMessage", message)
end
local function AskLayout()
	hookResult = hook.Run("VRMod_HandChatLayout", view)
end
local function AskDraw()
	hookResult = hook.Run("VRMod_DrawHandChat", view)
end
local function Ask(func, ...)
	hookResult = nil
	ProtectedCall(func, ...)
	return hookResult
end

local function IsAccepted(message)
	if accepted[message] == nil then
		accepted[message] = Ask(AskMessage, message) ~= false
	end
	return accepted[message]
end

local function Update()
	shown = false
	local hand, hmd = session.tracking.pose_lefthand, session.tracking.hmd
	local log = vrmod.GetChatLog()
	local mode = settings.vrmod_hand_chat or 2
	if mode == 0 or not hand or not hmd or #log == 0 or vrmod.IsChatOpen() then
		alpha, view.looking, lookingSince, height = 0, false, nil, 0
		return
	end
	local now, frameTime = RealTime(), RealFrameTime()
	local pos, ang, looking = session.GetHandPanel(hand, height, view.looking and 1.4 or 1)
	--not every time the hand passes by
	lookingSince = looking and (lookingSince or now) or nil
	view.looking = lookingSince ~= nil and now-lookingSince >= lookDelay

	local messages = {}
	view.messages = messages
	local old = view.looking and mode == 2
	local index, newest = 0, 0
	for i = #log,1,-1 do
		local message = log[i]
		if not IsAccepted(message) then continue end
		index = index + 1
		if index > style.oldMessages then break end
		newest = math.max(newest, message.time or 0)
		local wanted = old or index <= style.newMessages and now-(message.time or 0) < (settings.vrmod_hand_chat_time or 12)
		local amount = math.Approach(appear[message] or 0, wanted and 1 or 0, frameTime*(wanted and 6 or 2))
		appear[message] = amount
		if amount > 0 then
			messages[#messages+1] = message
		end
	end
	if #messages == 0 then
		alpha, height = 0, 0
		return
	end
	local new = now-newest < newTime
	local target = (view.looking or new) and 1 or math.Clamp(settings.vrmod_hand_chat_dim or 0.35, 0, 1)
	alpha = math.Approach(alpha, target, frameTime*(target > alpha and 6 or 1.5))
	view.alpha = alpha
	view.pos, view.ang, view.width = pos, ang, 620
	view.scale = 0.016*math.Clamp(settings.vrmod_hand_chat_size or 1, 0.3, 3)
	shown = Ask(AskLayout) ~= false and #view.messages > 0
end
hook.Add("VRMod_PreRender","vrmod_hand_chat",Update)

hook.Add("PostDrawTranslucentRenderables","vrmod_hand_chat",function(depth, sky)
	if depth or sky or not shown or not session.active or EyePos() ~= session.view.origin then return end
	view.height = nil
	if Ask(AskDraw) == true then
		height = (tonumber(view.height) or 0)*view.scale
		return
	end
	cam.IgnoreZ(true)
	cam.Start3D2D(view.pos, view.ang, view.scale)
		ProtectedCall(DrawAll) --an error of an addon must not leave the 3d2d mode on
	cam.End3D2D()
	cam.IgnoreZ(false)
end)

hook.Add("VRMod_Exit","vrmod_hand_chat",function(ply)
	if ply == LocalPlayer() then
		shown = false
	end
end)
