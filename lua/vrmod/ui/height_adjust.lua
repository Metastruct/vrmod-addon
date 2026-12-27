if SERVER then return end

--Height adjustment: a window to the left with a talking head above it that explains what to do, and the mirror in front.
--It measures the eye height after a countdown. Standing sets the scale of the world, sitting adds an offset.

local session = vrmod.state.session

local convars, convarValues = vrmod.GetConvars()

local menuUid = "heightmenu"
local width, height, scale = 900, 640, 0.034
local eyeHeight = 66.8 --of the player in the game, standing
local countdown = 3
local maxDistance = 120 --walking away closes it
local limits = { standing = { 0.9, 2.3 }, sitting = { 0.4, 1.7 } } --meters, anything else is a mistake or a wrong floor
local colGood, colBad = Color(110,220,130), Color(255,110,90)

local steps = {
	"1. Choose \"I am standing\" or \"I am sitting\"",
	"2. Look straight ahead and hold still for three beeps",
	"3. Check yourself in the mirror, then press Done",
	"    Both triggers together measure again",
}

local measuring --{ sitting, start, beeps, sum, count }
local message, messageColor
local speech
local openedMirror = false

--without the seated offset and crouching, in units
local function RealHeight()
	return session.tracking.hmd.pos.z - session.origin.z - session.GetHeightOffset()
end

--the seat decides where the head is, and it can be tilted
local function CanMeasure()
	if not LocalPlayer():InVehicle() then return true end
	message, messageColor = "This doesn't work in a vehicle", colBad
	surface.PlaySound("buttons/button10.wav")
	return false
end

local function StartMeasuring(sitting)
	if not CanMeasure() then return end
	measuring = { sitting = sitting, start = RealTime(), beeps = 0, sum = 0, count = 0 }
end

local function Finish()
	local sitting = measuring.sitting
	local units = measuring.sum/measuring.count
	measuring = nil
	local meters = units/session.scale
	local limit = limits[sitting and "sitting" or "standing"]
	if meters < limit[1] or meters > limit[2] then
		message, messageColor = string.format("%.2f m can't be right. Is the floor of the headset set up?", meters), colBad
		surface.PlaySound("buttons/button10.wav")
		return
	end
	if sitting then
		convars.vrmod_seatedoffset:SetFloat(eyeHeight-units)
	else
		session.scale = eyeHeight/meters
		convars.vrmod_scale:SetFloat(session.scale)
	end
	convars.vrmod_seated:SetBool(sitting)
	message, messageColor = string.format("Done, your eyes are at %.2f m", meters), colGood
	surface.PlaySound("garrysmod/content_downloaded.wav")
end

local function Think()
	local pos, ang, menuScale = session.GetMenuTransform(menuUid)
	local hmd = session.tracking.hmd
	if not pos or not hmd then return end
	local center = pos + ang:Forward()*width*menuScale*0.5
	if (center-hmd.pos):Length2D() > maxDistance then
		VRUtilMenuClose(menuUid)
		return
	end
	if speech then --above the window, also while that is moved
		speech.pos = center - ang:Right()*7
	end
	if not measuring then return end
	if LocalPlayer():InVehicle() then
		measuring = nil
		return
	end
	local time = RealTime()-measuring.start
	if time >= measuring.beeps and measuring.beeps < countdown then
		measuring.beeps = measuring.beeps+1
		surface.PlaySound("buttons/blip1.wav")
	end
	if time > countdown-0.5 then
		measuring.sum, measuring.count = measuring.sum+RealHeight(), measuring.count+1
	end
	if time >= countdown then
		Finish()
	end
end

--finer than the measurement
local function Adjust(direction)
	if not CanMeasure() then return end
	if convarValues.vrmod_seated then
		convars.vrmod_seatedoffset:SetFloat(convarValues.vrmod_seatedoffset+direction)
	else
		session.scale = math.max(session.scale+direction*0.5, 1)
		convars.vrmod_scale:SetFloat(session.scale)
	end
end

local function StatusText()
	if measuring then
		return "Look straight ahead and hold still: "..math.max(math.ceil(countdown-(RealTime()-measuring.start)), 1), color_white
	end
	if message then return message, messageColor end
	return string.format("Now %s, your eyes are at %.2f m", convarValues.vrmod_seated and "sitting" or "standing", RealHeight()/session.scale), session.menuColors.dim
end

local function CreatePanel()
	local colors = session.menuColors
	local panel = vgui.Create("DPanel")
	panel:SetPos(0,0)
	panel:SetSize(width, height)
	function panel:Paint(w, h)
		draw.RoundedBox(24, 0, 0, w, h, colors.back)
		draw.SimpleText("Height adjustment", "vrmod_fbt_title", 36, 24, Color(120,200,255), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		for i,line in ipairs(steps) do
			draw.SimpleText(line, "vrmod_height_text", 36, 68+i*44, colors.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		end
		draw.RoundedBox(8, 36, 300, w-72, 56, colors.side)
		local text, color = StatusText()
		draw.SimpleText(text, "vrmod_height_text", w/2, 328, color, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	local function Add(title, icon, x, y, w, h, func, lit)
		local button = session.MenuButton(panel, title, icon, func)
		button:SetPos(x, y)
		button:SetSize(w, h)
		button.lit = lit
	end
	local half = (width-72-16)/2
	Add("X", nil, width-36-56, 24, 56, 56, function() VRUtilMenuClose(menuUid) end)
	Add("I am standing", "icon16/user.png", 36, 376, half, 72, function() StartMeasuring(false) end, function() return not convarValues.vrmod_seated end)
	Add("I am sitting", "icon16/user_gray.png", 36+half+16, 376, half, 72, function() StartMeasuring(true) end, function() return convarValues.vrmod_seated end)
	Add("A bit lower", "icon16/arrow_down.png", 36, 464, half, 56, function() Adjust(-1) end)
	Add("A bit higher", "icon16/arrow_up.png", 36+half+16, 464, half, 56, function() Adjust(1) end)
	local third = (width-72-32)/3
	Add("Mirror", "icon16/user_comment.png", 36, 544, third, 64, vrmod.ToggleMirror, vrmod.IsMirrorOpen)
	Add("Show at start", "icon16/control_play_blue.png", 36+third+16, 544, third, 64, function()
		convars.vrmod_heightmenu:SetBool(not convars.vrmod_heightmenu:GetBool())
	end, function() return convars.vrmod_heightmenu:GetBool() end)
	Add("Done", "icon16/accept.png", 36+(third+16)*2, 544, third, 64, function()
		convars.vrmod_heightmenu:SetBool(false)
		VRUtilMenuClose(menuUid)
	end)
	return panel
end

surface.CreateFont("vrmod_height_text", { font = "Roboto", size = 32, weight = 500, antialias = true, extended = true })

function VRUtilOpenHeightMenu()
	if not session.threePoints or VRUtilIsMenuOpen(menuUid) then return end
	measuring, message = nil, nil
	openedMirror = not vrmod.IsMirrorOpen()
	if openedMirror then
		vrmod.OpenMirror()
	end
	local panel = CreatePanel()
	local pos, ang = session.PlaceMenu(width, height, scale, Vector(30,30,-6), Angle(0,-45,82)) --to the left, turned to the player
	VRUtilMenuOpen(menuUid, width, height, panel, 4, pos, ang, scale, true, function()
		hook.Remove("VRMod_PreRender","vrmod_height")
		hook.Remove("VRMod_Input","vrmod_height")
		measuring = nil
		if speech then
			speech:Remove()
			speech = nil
		end
		panel:Remove()
		if openedMirror and vrmod.IsMirrorOpen() then
			vrmod.CloseMirror()
		end
	end)
	speech = vrmod.CreateHelpSpeech("height_adjustment", session.tracking.hmd.pos)
	hook.Add("VRMod_PreRender","vrmod_height",Think)
	hook.Add("VRMod_Input","vrmod_height",function(action, pressed)
		if not pressed or measuring or session.menuFocus then return end --the triggers click in menus
		if (action == "boolean_primaryfire" or action == "boolean_left_primaryfire") and session.input.boolean_primaryfire and session.input.boolean_left_primaryfire then
			StartMeasuring(convarValues.vrmod_seated)
		end
	end)
	Think()
end

hook.Add("VRMod_Start","vrmod_OpenHeightMenuOnStartup",function(ply)
	if ply == LocalPlayer() and convars.vrmod_heightmenu:GetBool() then
		timer.Create("vrmod_HeightMenuStartupWait",1,0,function()
			if session.threePoints then
				timer.Remove("vrmod_HeightMenuStartupWait")
				VRUtilOpenHeightMenu()
			end
		end)
	end
end)
