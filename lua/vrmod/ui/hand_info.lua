if SERVER then return end

--[[

	Kill feed, notices and tooltips above the right hand. Dim while there is nothing new, bright when something was added
	or when the player looks at it, hidden while pointing at a menu.

	Hooks to change or replace it:

	hook VRMod_HandInfo(entry)		before something is added, return true to keep it out (and show it yourself).
									entry.kind is one of
										"kill"		attacker, attackerColor (nil if there is none), icon, victim, victimColor, extra (the
													last argument of AddDeathNotice: flags, or what the kill feed of a server puts there)
										"notice"	text, type (NOTIFY_ value), progress (0 to 1 or nil), id (nil without progress).
													Progress changes text and progress in the same table, done is set at the end
										"tip"		text (what the hand points at, runs every frame while it does)
	hook VRMod_DrawHandInfo(entries, tip, pos, ang, alpha)
									return true to draw everything yourself. entries: newest first, tip: text or nil,
									pos and ang: for cam.Start3D2D, x is centered and up is negative y, alpha: 0 to 1

	vrmod.AddHandInfo(entry)		adds an entry. entry.length is the time in seconds
	vrmod.SetHandTip(text)			shows a tooltip, call it again at least every 0.1 seconds to keep it

--]]

local session = vrmod.state.session

local _, settings = vrmod.AddCallbackedConvar("vrmod_hand_kills", nil, "1", nil, nil, nil, nil, tobool)
vrmod.AddCallbackedConvar("vrmod_hand_notices", nil, "1", nil, nil, nil, nil, tobool)
vrmod.AddCallbackedConvar("vrmod_tooltips", nil, "2", nil, nil, 0, 2, tonumber) --0 off, 1 at the object, 2 at the hand
vrmod.AddCallbackedConvar("vrmod_hand_size", nil, "1", nil, nil, nil, nil, tonumber)
vrmod.AddCallbackedConvar("vrmod_hand_dim", nil, "0.35", nil, nil, nil, nil, tonumber) --visibility while not looking at it

surface.CreateFont("vrmod_hand", { font = "Roboto", size = 30, weight = 600, antialias = true, extended = true })

local maxEntries = 6
local newTime = 2 --seconds that a new entry stays bright
local lookAngle = 13
local colText, colBack = Color(240,242,247), Color(0,0,0)
local colTip, colTipText = Color(250,250,200), Color(0,0,0)
local colEnemy, colFriend = Color(250,80,80), Color(80,210,80)

local entries = {} --newest first
local tip, tipUntil = nil, 0
local alpha = 0

local function Insert(entry)
	entry.added = RealTime()
	entry.dieTime = entry.added + (entry.length or 6)
	table.insert(entries, 1, entry)
	if #entries <= maxEntries then return end
	for i = #entries,2,-1 do
		if not entries[i].id then --progress stays until it is done
			table.remove(entries, i)
			return
		end
	end
	table.remove(entries)
end

function vrmod.AddHandInfo(entry)
	if not session.active or hook.Run("VRMod_HandInfo", entry) == true then return end
	Insert(entry)
	return entry
end

function vrmod.SetHandTip(text)
	if hook.Run("VRMod_HandInfo", { kind = "tip", text = text }) == true then return end
	tip, tipUntil = text, RealTime() + 0.15
end

--sources

local function Name(name)
	return name and language.GetPhrase((string.gsub(tostring(name), "^#", ""))) or nil
end

local function TeamColor(id)
	return id == -1 and colEnemy or id == -2 and colFriend or team.GetColor(id)
end

local function AddKill(attacker, team1, inflictor, victim, team2, extra)
	if not settings.vrmod_hand_kills or not victim then return end
	local time = GetConVar("hud_deathnotice_time")
	if inflictor == "suicide" then attacker = nil end
	vrmod.AddHandInfo({
		kind = "kill", icon = inflictor, length = time and time:GetFloat() or 6,
		attacker = Name(attacker), attackerColor = attacker and TeamColor(team1), victim = Name(victim), victimColor = TeamColor(team2),
		extra = extra,
	})
end

--Kill feeds of gamemodes and servers often call GAMEMODE:AddDeathNotice themselves, then the hook doesn't run. So both are
--watched, and what came through the hook isn't added again when the function is called for it.
local hooked --the last one of the hook
hook.Add("AddDeathNotice","vrmod_hand",function(attacker, team1, inflictor, victim, team2, extra)
	if not session.active then return end
	hooked = { frame = FrameNumber(), attacker = attacker, inflictor = inflictor, victim = victim }
	AddKill(attacker, team1, inflictor, victim, team2, extra)
end)

local function RestoreDeathNotice()
	local wrapped = session.deathNotice
	if wrapped and GAMEMODE and GAMEMODE.AddDeathNotice == wrapped.replacement then
		GAMEMODE.AddDeathNotice = wrapped.original
	end
	session.deathNotice = nil
end
RestoreDeathNotice() --if this file is reloaded

--runs every frame: a server can put its own function there at any time
local function WrapDeathNotice()
	local original = GAMEMODE and GAMEMODE.AddDeathNotice
	local wrapped = session.deathNotice
	if not original or wrapped and wrapped.replacement == original then return end
	wrapped = { original = original }
	wrapped.replacement = function(gm, attacker, team1, inflictor, victim, team2, extra, ...)
		if session.deathNotice == wrapped and session.active then --not if somebody wrapped this one and it was wrapped again
			local last = hooked
			hooked = nil
			if not last or last.frame ~= FrameNumber() or last.attacker ~= attacker or last.inflictor ~= inflictor or last.victim ~= victim then
				ProtectedCall(function() AddKill(attacker, team1, inflictor, victim, team2, extra) end) --an error must not take the kill feed away
			end
		end
		return original(gm, attacker, team1, inflictor, victim, team2, extra, ...)
	end
	session.deathNotice = wrapped
	GAMEMODE.AddDeathNotice = wrapped.replacement
end

--notification.AddLegacy(text, type, length), and AddProgress(id, text, fraction) with Kill(id)
local progress = {}
local originals = session.notificationFunctions
if not originals then --not again if this file is reloaded
	originals = { AddLegacy = notification.AddLegacy, AddProgress = notification.AddProgress, Kill = notification.Kill }
	session.notificationFunctions = originals
end
notification.AddLegacy = function(text, type, length, ...)
	if settings.vrmod_hand_notices then
		vrmod.AddHandInfo({ kind = "notice", text = Name(text), type = type, length = length })
	end
	return originals.AddLegacy(text, type, length, ...)
end
notification.AddProgress = function(id, text, fraction, ...)
	if settings.vrmod_hand_notices and session.active then
		local entry = progress[id]
		if not entry then
			entry = { kind = "notice", id = id, text = Name(text), type = NOTIFY_GENERIC, progress = fraction, length = 60 }
			progress[id] = entry
			entry.taken = not vrmod.AddHandInfo(entry) --by a hook
		else
			entry.text, entry.progress = Name(text), fraction
			if not entry.taken then
				entry.dieTime = RealTime() + 60
				if not table.HasValue(entries, entry) then
					Insert(entry)
				end
			end
		end
	end
	return originals.AddProgress(id, text, fraction, ...)
end
notification.Kill = function(id, ...)
	if progress[id] then
		progress[id].dieTime = RealTime() + 0.8
		progress[id].done = true
		progress[id] = nil
	end
	return originals.Kill(id, ...)
end

--the name of the player that the hand points at, like the game shows on the screen. Only where the game would show the
--same: gamemodes and addons with their own rules (disguises in Trouble in Terrorist Town) must not be bypassed.
local function NamesAllowed()
	local base = gamemode.Get("base")
	if not base or GAMEMODE.HUDDrawTargetID ~= base.HUDDrawTargetID then return false end
	local hooks = hook.GetTable().HUDDrawTargetID
	return not hooks or next(hooks) == nil
end

local nextTrace = 0
local function TraceTip()
	if settings.vrmod_tooltips ~= 2 or RealTime() < nextTrace then return end
	nextTrace = RealTime() + 0.1
	local hand = session.tracking.pose_righthand
	local trace = util.TraceLine({ start = hand.pos, endpos = hand.pos + hand.ang:Forward()*4000, filter = LocalPlayer() })
	local ply = trace.Entity
	if IsValid(ply) and ply:IsPlayer() and not ply:GetNoDraw() and NamesAllowed() then
		vrmod.SetHandTip(ply:Nick().."\n"..ply:Health().."%")
	end
end

--drawing

local noticeIcons = {}
local function NoticeIcon(type)
	if not noticeIcons[1] then
		noticeIcons = { Material("vgui/notices/generic"), Material("vgui/notices/error"), Material("vgui/notices/undo"), Material("vgui/notices/hint"), Material("vgui/notices/cleanup") }
	end
	return noticeIcons[(tonumber(type) or 0)+1] or noticeIcons[1]
end

local lineHeight, padding, gap = 44, 12, 6

local function Text(text, x, y, color, a)
	surface.SetTextColor(color.r, color.g, color.b, a)
	surface.SetTextPos(x, y)
	surface.DrawText(text)
end

local function DrawEntry(entry, y, a)
	surface.SetFont("vrmod_hand")
	local _, textHeight = surface.GetTextSize("A")
	local textY = y + (lineHeight-textHeight)/2
	if entry.kind == "kill" then
		local iconW, iconH = killicon.GetSize(entry.icon)
		iconW, iconH = iconW or 0, iconH or 0
		local leftW = entry.attacker and surface.GetTextSize(entry.attacker) + padding or 0
		local rightW = surface.GetTextSize(entry.victim) + padding
		local w = leftW + iconW + rightW + padding*2
		local x = -w/2
		surface.SetDrawColor(colBack.r, colBack.g, colBack.b, a*0.6)
		surface.DrawRect(x, y, w, lineHeight)
		if iconW > 0 then
			killicon.Render(x + padding + leftW, y + (lineHeight-iconH)/2, entry.icon, a)
		end
		surface.SetFont("vrmod_hand") --the icon can be a font too
		if entry.attacker then
			Text(entry.attacker, x + padding, textY, entry.attackerColor, a)
		end
		Text(entry.victim, x + padding*2 + leftW + iconW, textY, entry.victimColor, a)
		return
	end
	local text = entry.text or ""
	local textW = surface.GetTextSize(text)
	local w = textW + 32 + padding*3
	local x = -w/2
	surface.SetDrawColor(colBack.r, colBack.g, colBack.b, a*0.6)
	surface.DrawRect(x, y, w, lineHeight)
	if entry.progress then
		surface.SetDrawColor(45, 125, 220, a*0.7)
		surface.DrawRect(x, y+lineHeight-5, w*math.Clamp(entry.progress, 0, 1), 5)
	end
	surface.SetDrawColor(255, 255, 255, a)
	surface.SetMaterial(NoticeIcon(entry.type))
	surface.DrawTexturedRect(x + padding, y + 6, 32, 32)
	Text(text, x + padding*2 + 32, textY, colText, a)
end

local function DrawAll(tipText)
	local y = 0 --upwards from the hand
	if tipText then
		surface.SetFont("vrmod_hand")
		local w, h = surface.GetTextSize(tipText)
		y = y - h - padding*2
		surface.SetDrawColor(colTip.r, colTip.g, colTip.b, 235)
		surface.DrawRect(-w/2-padding, y, w+padding*2, h+padding*2)
		draw.DrawText(tipText, "vrmod_hand", 0, y+padding, colTipText, TEXT_ALIGN_CENTER)
		y = y - gap
	end
	local now = RealTime()
	for _,entry in ipairs(entries) do
		y = y - lineHeight - gap
		DrawEntry(entry, y, alpha*255*math.Clamp(entry.dieTime-now, 0, 1))
	end
end

--Where a panel above a hand is, turned to the head, and whether the player looks at it.
--height: of the panel, tolerance: 1 is normal
function session.GetHandPanel(hand, height, tolerance)
	local hmd = session.tracking.hmd
	local pos = hand.pos + Vector(0,0,5)
	local view = pos - hmd.pos
	local viewAng = view:Angle()
	local ang = Angle(0, viewAng.yaw-90, 90-math.Clamp(math.NormalizeAngle(viewAng.pitch), -80, 80))
	local forward, limit = hmd.ang:Forward(), math.cos(math.rad(lookAngle*(tolerance or 1)))
	local looking = view:GetNormalized():Dot(forward) > limit
	if not looking and height then --Right() is down
		looking = (view-ang:Right()*height*0.5):GetNormalized():Dot(forward) > limit or (view-ang:Right()*height):GetNormalized():Dot(forward) > limit
	end
	return pos, ang, looking
end

--once per frame: what is shown, where, and how bright
local drawPos, drawAng, drawTip
hook.Add("VRMod_PreRender","vrmod_hand",function()
	drawPos = nil
	WrapDeathNotice()
	local hand, hmd = session.tracking.pose_righthand, session.tracking.hmd
	if not hand or not hmd or session.menuFocus or session.IsQuickMenuOpen() then return end
	local now = RealTime()
	for i = #entries,1,-1 do
		if now > entries[i].dieTime then
			table.remove(entries, i)
		end
	end
	TraceTip()
	drawTip = now < tipUntil and tip or nil
	if not drawTip and #entries == 0 then
		alpha = 0
		return
	end
	local pos, ang, looking = session.GetHandPanel(hand)
	local new = entries[1] and now - entries[1].added < newTime
	local target = (looking or new) and 1 or math.Clamp(settings.vrmod_hand_dim or 0.35, 0, 1)
	alpha = math.Approach(alpha, target, RealFrameTime()*(target > alpha and 6 or 1.5))
	drawPos, drawAng = pos, ang
end)

hook.Add("PostDrawTranslucentRenderables","vrmod_hand",function(depth, sky)
	if depth or sky or not drawPos or not session.active or EyePos() ~= session.view.origin then return end
	if hook.Run("VRMod_DrawHandInfo", entries, drawTip, drawPos, drawAng, alpha) == true then return end
	cam.IgnoreZ(true)
	cam.Start3D2D(drawPos, drawAng, 0.016*math.Clamp(settings.vrmod_hand_size or 1, 0.3, 3))
		DrawAll(drawTip)
	cam.End3D2D()
	cam.IgnoreZ(false)
end)

hook.Add("VRMod_Exit","vrmod_hand",function(ply)
	if ply ~= LocalPlayer() then return end
	entries, progress, tip, drawPos = {}, {}, nil, nil
	RestoreDeathNotice()
end)
