if SERVER then return end

--[[

	A mirror to see yourself. Hold grip while pointing at it to move it, the stick moves it closer or away and turns it. It either comes
	along when walking and turning with the sticks, or stays where it was put in the world.
	The picture is made for each eye from the reflected position, and only while the eye is in front of the mirror.

	vrmod.OpenMirror()			vrmod.CloseMirror()			vrmod.ToggleMirror()
	vrmod.GetMirror()			the table below while it is open, or nil

	mirror table:
		pos, ang				the middle. ang:Up() is the direction of the picture, ang:Forward() is right. Set every frame
		width, height			in units, set every frame
		world					true: everything is in the picture. That is as slow as drawing the game twice
		back					color behind the player, with alpha
		frame					color of the border

	Hooks:

	hook VRMod_OpenMirror()					return true to open your own instead. VRMod_CloseMirror runs when it has to close
	hook VRMod_MirrorLayout(mirror)			once per frame, change mirror as you like. Return false to hide it
	hook VRMod_RenderMirror(mirror, view)	return true to draw the picture yourself. The render target is already set.
											view: origin, angles, fov, aspect, znear, zfar, w, h, for cam.Start or render.RenderView
	hook VRMod_MirrorPlayerDrawn(mirror, view)	after the player was drawn, 3d drawing goes into the picture. Not with world
	hook VRMod_DrawMirror(mirror, material, corners)
											return true to draw it into the world yourself. corners: 4 of { pos, u, v }
	hook VRMod_MirrorDrawn(mirror)			after that, 3d drawing goes into the world, for example to add a frame
	hook VRMod_MirrorButtons(buttons)		buttons are { title, icon, func, lit }, title can be a function

	Example, a pink background and a name below:

		hook.Add("VRMod_MirrorLayout", "my_addon", function(mirror) mirror.back = Color(255, 120, 200) end)

--]]

local session = vrmod.state.session

local _, settings = vrmod.AddCallbackedConvar("vrmod_mirror_follow", nil, "1", nil, nil, nil, nil, tobool, function()
	session.UpdateMirrorLock()
end)
vrmod.AddCallbackedConvar("vrmod_mirror_world", nil, "0", nil, nil, nil, nil, tobool)
vrmod.AddCallbackedConvar("vrmod_mirror_size", nil, "44", nil, nil, 15, 120, tonumber, function()
	session.UpdateMirrorSize()
end)

local menuUid = "vrmod_mirror"
local panelWidth, panelHeight = 440, 680
local pictureWidth, pictureHeight = 1024, 2048
local reach = 150 --further away it doesn't take the pointer
local far = 200 --from here on it has to be visible, and beyond maxDistance there is no picture
local maxDistance = 1500
local maxTan = 5 --from the side the picture would need an endless field of view
local zeroVec, fullTone = Vector(0,0,0), Vector(1,1,1)
local cameraAng = Angle(-90,-90,0) --looks out of the mirror, relative to its angle

local rt, material, worldMaterial
--only once a mirror is opened: the picture takes 16 MB of video memory, also for everyone without vr
local function CreatePicture()
	if rt then return end
	rt = GetRenderTarget("vrmod_rt_mirror", pictureWidth, pictureHeight, false)
	material = CreateMaterial("vrmod_mat_mirror", "UnlitGeneric", { ["$basetexture"] = rt:GetName(), ["$translucent"] = 1, ["$nocull"] = 1 })
	worldMaterial = CreateMaterial("vrmod_mat_mirror_world", "UnlitGeneric", { ["$basetexture"] = rt:GetName(), ["$nocull"] = 1 }) --alpha means nothing there
end

local mirror, mirrorMenu = nil, nil
local replaced = false
local bar, barUntil
local visible = false --what the layout hook says
local blocked = false --by walls
local corners = nil --of the picture of this eye, nil if there is none
local rendering = false

--errors of addons must not leave the render target or the camera on
local hookResult
local function RunHook(...)
	hookResult = hook.Run(...)
end
local function Ask(...)
	hookResult = nil
	ProtectedCall(RunHook, ...)
	return hookResult
end

function vrmod.GetMirror()
	return mirror
end

--where the eye sees the mirror: a camera at the reflected position behind it. It looks straight out of the mirror, so that
--the mirror is a rectangle in its picture and the near plane cuts away everything behind the glass
local function GetView(eye)
	local ang = mirror.ang
	local offset = eye - mirror.pos
	local distance = offset:Dot(ang:Up())
	if distance < 1 then return end --behind it
	local x, y = offset:Dot(ang:Forward()), -offset:Dot(ang:Right())
	local w, h = mirror.width*0.5, mirror.height*0.5
	local tanX, tanY = math.min((w+math.abs(x))/distance, maxTan), math.min((h+math.abs(y))/distance, maxTan)
	local _, camAng = LocalToWorld(zeroVec, cameraAng, zeroVec, ang)
	local view = {
		origin = eye - ang:Up()*distance*2, angles = camAng,
		fov = math.deg(math.atan(tanX))*2, aspect = tanX/tanY, znear = distance, zfar = 30000,
		x = 0, y = 0, w = pictureWidth, h = pictureHeight,
	}
	local list = {}
	for i,corner in ipairs({ {-w, h}, {w, h}, {w, -h}, {-w, -h} }) do
		list[i] = {
			pos = mirror.pos + ang:Forward()*corner[1] - ang:Right()*corner[2],
			u = 0.5 - 0.5*(corner[1]-x)/distance/tanX, --the right side of the mirror is on the left for this camera
			v = 0.5 - 0.5*(corner[2]-y)/distance/tanY,
		}
	end
	return view, list
end

local function DrawModels(ply)
	ply:DrawModel()
	local wep = ply:GetActiveWeapon()
	if IsValid(wep) and not ply:InVehicle() then
		wep:DrawModel()
	end
end

local function DrawPlayer(view)
	local ply = LocalPlayer()
	local back = mirror.back
	render.Clear(back.r, back.g, back.b, back.a or 255, true, true)
	cam.Start({ type = "3D", x = 0, y = 0, w = view.w, h = view.h, origin = view.origin, angles = view.angles, fov = view.fov, aspect = view.aspect, znear = view.znear, zfar = view.zfar })
		render.SetWriteDepthToDestAlpha(false) --alpha is what can be seen through
		--the light at the player, but never too dark to see something
		local light = render.GetLightColor(ply:WorldSpaceCenter()) or zeroVec
		render.SuppressEngineLighting(true)
		render.ResetModelLighting(math.min(0.3+light.x, 1), math.min(0.3+light.y, 1), math.min(0.3+light.z, 1))
		--the materials of some models leave holes in the alpha: remember where the player is and fill it there
		render.SetStencilEnable(true)
		render.ClearStencil()
		render.SetStencilWriteMask(255)
		render.SetStencilTestMask(255)
		render.SetStencilReferenceValue(1)
		render.SetStencilCompareFunction(STENCIL_ALWAYS)
		render.SetStencilPassOperation(STENCIL_REPLACE)
		render.SetStencilFailOperation(STENCIL_KEEP)
		render.SetStencilZFailOperation(STENCIL_KEEP)
		if ply:Alive() then --the body lies somewhere else
			ProtectedCall(DrawModels, ply)
		end
		render.SuppressEngineLighting(false)
		render.SetStencilCompareFunction(STENCIL_EQUAL)
		render.SetStencilPassOperation(STENCIL_KEEP)
		render.OverrideColorWriteEnable(true, false)
		render.OverrideAlphaWriteEnable(true, true)
		cam.Start2D()
			surface.SetDrawColor(255,255,255,255)
			surface.DrawRect(0, 0, view.w, view.h)
		cam.End2D()
		render.OverrideAlphaWriteEnable(false)
		render.OverrideColorWriteEnable(false)
		render.SetStencilEnable(false)
		Ask("VRMod_MirrorPlayerDrawn", mirror, view)
		render.SetWriteDepthToDestAlpha(true)
	cam.End3D()
end

local function DrawWorld(view)
	render.RenderView({ origin = view.origin, angles = view.angles, fov = view.fov, aspectratio = view.aspect, znear = view.znear, zfar = view.zfar,
		x = 0, y = 0, w = view.w, h = view.h, drawhud = false, drawviewmodel = false, drawmonitors = false, dopostprocess = false, bloomtone = false })
end

--walls, only checked from further away
local function IsBlocked(eye)
	if eye:DistToSqr(mirror.pos) < far*far then return false end
	local ang = mirror.ang
	local right, down, front = ang:Forward()*mirror.width*0.45, ang:Right()*mirror.height*0.45, ang:Up()
	for x = -1,1,2 do
		for y = -1,1,2 do
			if not util.TraceLine({ start = eye, endpos = mirror.pos+right*x+down*y+front, filter = LocalPlayer(), mask = MASK_OPAQUE }).Hit then return false end
		end
	end
	return true
end

--is a part of it in the picture of the eye
local function IsInView(eye)
	local direction = mirror.pos-eye
	local distance = direction:Length()
	if distance > maxDistance then return false end
	local radius = math.sqrt(mirror.width^2+mirror.height^2)*0.5
	if distance <= radius then return true end
	local angle = math.deg(math.acos(math.Clamp(direction:Dot(session.view.angles:Forward())/distance, -1, 1)))
	return angle-math.deg(math.asin(radius/distance)) < 70
end

local function RenderPicture()
	corners = nil
	if not mirror or not visible or blocked or rendering then return end
	local eye = session.view.origin
	if not IsInView(eye) then return end
	local view, list = GetView(eye)
	if not view then return end
	rendering = true
	local ply = LocalPlayer()
	local allowed, override = session.allowPlayerDraw, ply.RenderOverride
	session.allowPlayerDraw, session.showHead, ply.RenderOverride = true, true, nil
	cam.Start3D() cam.End3D() --the game remembers whether the player is drawn, this makes it ask again
	local tone = render.GetToneMappingScaleLinear()
	render.PushRenderTarget(rt)
		if Ask("VRMod_RenderMirror", mirror, view) ~= true then
			if mirror.world then
				DrawWorld(view)
			else
				render.SetToneMappingScaleLinear(fullTone)
				DrawPlayer(view)
			end
		end
	render.PopRenderTarget()
	render.SetToneMappingScaleLinear(tone)
	session.allowPlayerDraw, session.showHead, ply.RenderOverride = allowed, false, override
	cam.Start3D() cam.End3D()
	rendering = false
	corners = list
end
hook.Add("VRMod_BeforeEye","vrmod_mirror",RenderPicture)

local function GetMaterial()
	return mirror.world and worldMaterial or material
end

local function DrawQuad()
	render.SetMaterial(GetMaterial())
	mesh.Begin(MATERIAL_QUADS, 1)
	for _,corner in ipairs(corners) do
		mesh.Position(corner.pos)
		mesh.TexCoord(0, corner.u, corner.v)
		mesh.Color(255,255,255,255)
		mesh.AdvanceVertex()
	end
	mesh.End()
end

local function DrawFrame()
	render.SetColorMaterial()
	for i,corner in ipairs(corners) do
		render.DrawBeam(corner.pos, corners[i%4+1].pos, 0.4, 0, 1, mirror.frame)
	end
end

--before anything translucent and before the hands, which can be in front of it
hook.Add("PreDrawTranslucentRenderables","vrmod_mirror",function(depth, sky)
	if depth or sky or not corners or not mirror or rendering or EyePos() ~= session.view.origin then return end
	if Ask("VRMod_DrawMirror", mirror, GetMaterial(), corners) ~= true then
		local tone = render.GetToneMappingScaleLinear()
		if not mirror.world then
			render.SetToneMappingScaleLinear(fullTone)
		end
		render.OverrideDepthEnable(true, true)
		DrawQuad()
		DrawFrame()
		render.OverrideDepthEnable(false)
		render.SetToneMappingScaleLinear(tone)
	end
	Ask("VRMod_MirrorDrawn", mirror)
end)

hook.Add("VRMod_PreRender","vrmod_mirror",function()
	if not mirror then return end
	local pos, ang, scale = session.GetMenuTransform(menuUid)
	if not pos then return end
	mirror.width, mirror.height = panelWidth*scale, panelHeight*scale
	mirror.pos, mirror.ang = pos + ang:Forward()*mirror.width*0.5 + ang:Right()*mirror.height*0.5, ang
	mirror.world = settings.vrmod_mirror_world
	visible = Ask("VRMod_MirrorLayout", mirror) ~= false
	blocked = visible and IsBlocked(session.view.origin)
	mirrorMenu.cursorEnabled = visible and not blocked
	--the buttons are only there while they are needed
	if session.menuFocus == menuUid then
		barUntil = math.max(barUntil, RealTime()+1)
	end
	if IsValid(bar) then
		bar:SetVisible(visible and RealTime() < barUntil)
	end
end)

function session.UpdateMirrorLock()
	session.SetMenuAttachment(menuUid, settings.vrmod_mirror_follow and 4 or 0)
end

function session.UpdateMirrorSize()
	session.SetMenuScale(menuUid, (settings.vrmod_mirror_size or 44)/panelHeight)
end

local function Resize(factor)
	RunConsoleCommand("vrmod_mirror_size", tostring(math.Clamp(math.Round(settings.vrmod_mirror_size*factor), 15, 120)))
end

local function Switch(cvar)
	RunConsoleCommand(cvar, settings[cvar] and "0" or "1")
end

local function CreatePanel()
	local panel = vgui.Create("DPanel")
	panel:SetPos(0,0)
	panel:SetSize(panelWidth, panelHeight)
	function panel:Paint() end
	local buttons = {
		{ title = function() return settings.vrmod_mirror_follow and "Moves with me" or "Stays in the world" end, icon = "icon16/anchor.png",
			lit = function() return not settings.vrmod_mirror_follow end, func = function() Switch("vrmod_mirror_follow") end },
		{ title = function() return settings.vrmod_mirror_world and "Shows everything" or "Shows only me" end, icon = "icon16/world.png",
			lit = function() return settings.vrmod_mirror_world end, func = function() Switch("vrmod_mirror_world") end },
		{ title = "Smaller", icon = "icon16/zoom_out.png", func = function() Resize(1/1.15) end },
		{ title = "Larger", icon = "icon16/zoom_in.png", func = function() Resize(1.15) end },
		{ title = "Close", icon = "icon16/cross.png", func = function() vrmod.CloseMirror() end },
	}
	Ask("VRMod_MirrorButtons", buttons)
	local barHeight = math.ceil(#buttons/2)*56+8
	bar = vgui.Create("DPanel", panel)
	bar:SetSize(panelWidth, barHeight)
	bar:SetPos(0, panelHeight-barHeight)
	function bar:Paint(w, h)
		draw.RoundedBox(12, 0, 0, w, h, session.menuColors.back)
	end
	for i,b in ipairs(buttons) do
		local button = session.MenuButton(bar, b.title, b.icon, b.func)
		button.lit = b.lit
		local last = i == #buttons and i%2 == 1
		button:SetSize(last and panelWidth-16 or panelWidth/2-12, 48)
		button:SetPos(i%2 == 1 and 8 or panelWidth/2+4, 8+math.floor((i-1)/2)*56)
	end
	return panel
end

function vrmod.IsMirrorOpen()
	return mirror ~= nil or replaced
end

function vrmod.OpenMirror()
	if vrmod.IsMirrorOpen() or not session.active or not session.tracking.hmd then return end
	if Ask("VRMod_OpenMirror") == true then
		replaced = true
		return
	end
	CreatePicture()
	local panel = CreatePanel()
	local scale = (settings.vrmod_mirror_size or 44)/panelHeight
	mirror = { back = Color(25,28,36,170), frame = Color(200,205,215) }
	barUntil = RealTime()+6
	visible, corners = false, nil
	--low enough to see the feet
	local pos, ang = session.PlaceMenu(panelWidth, panelHeight, scale, Vector(50,0,-17), Angle(0,-90,90))
	local menu = VRUtilMenuOpen(menuUid, panelWidth, panelHeight, panel, 4, pos, ang, scale, true, function()
		panel:Remove()
		mirror, corners = nil, nil
		Ask("VRMod_CloseMirror")
	end)
	menu.movable, menu.reach = true, reach
	mirrorMenu = menu
	session.UpdateMirrorLock()
end

function vrmod.CloseMirror()
	if replaced then
		replaced = false
		Ask("VRMod_CloseMirror")
		return
	end
	VRUtilMenuClose(menuUid)
end

function vrmod.ToggleMirror()
	if vrmod.IsMirrorOpen() then
		vrmod.CloseMirror()
	else
		vrmod.OpenMirror()
	end
end
concommand.Add("vrmod_mirror", vrmod.ToggleMirror)

vrmod.AddMenuItem("vrmod_mirror", { title = "Mirror", icon = "icon16/user_comment.png", order = 50, state = vrmod.IsMirrorOpen, func = vrmod.ToggleMirror })

hook.Add("VRMod_QuickMenuCustom","vrmod_mirror",function(choices)
	choices.mirror = { title = "Mirror", icon = "icon16/user_comment.png", order = 45, state = vrmod.IsMirrorOpen, func = vrmod.ToggleMirror }
end)

hook.Add("VRMod_Exit","vrmod_mirror",function(ply)
	if ply == LocalPlayer() and replaced then
		vrmod.CloseMirror()
	end
end)
