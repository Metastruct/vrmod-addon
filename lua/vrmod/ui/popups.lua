if SERVER then return end

local session = vrmod.state.session

local meta = getmetatable(vgui.GetWorldPanel())
local orig = meta.MakePopup

local popups = {} --slot number = panel
local basePos, baseAng

meta.MakePopup = function(...)
	local args = {...}
	orig(unpack(args))
	
	if not session.threePoints then return end
	
	local panel = args[1]
	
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
		local menu = VRUtilMenuOpen("popup_"..slot,1366,768, panel, 4, pos, ang, 0.04, true, function()
			timer.Simple(0.001,function()
				if not session.active and IsValid(panel) then
					panel:MakePopup() --make sure we don't leave unclickable panels open when exiting vr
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

--A modal window would take the mouse away from every other menu, also from the keyboard
local origDoModal = meta.DoModal
meta.DoModal = function(...)
	if session.active then return end
	return origDoModal(...)
end

hook.Add("VRMod_Start","dermapopups",function(ply)
	if ply ~= LocalPlayer() then return end
	vgui.GetWorldPanel():SetSize(1366,768)
end)

hook.Add("VRMod_Exit","dermapopups",function(ply)
	if ply ~= LocalPlayer() then return end
	vgui.GetWorldPanel():SetSize(ScrW(),ScrH())
end)
