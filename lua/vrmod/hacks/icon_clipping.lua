if SERVER then return end

--[[

	Hack: the engine draws the picture of a model icon (ModelImage, in every SpawnIcon) without cutting it off at the edge
	of the list when a panel is painted into a texture, as the menus are in vr. In the spawn menu the icons then cover
	the tabs above and stick out below. This sets the clipping while one of them is drawn. Only for textures, so the
	menus on the desktop are drawn as always.

--]]

local session = vrmod.state.session

local cache, cacheFrame = {}, nil

--the part of the texture where the panel is visible: x1, y1, x2, y2
local function VisibleRect(panel)
	if cacheFrame ~= FrameNumber() then
		cache, cacheFrame = {}, FrameNumber()
	end
	local rect = cache[panel]
	if rect then return rect end
	local x, y = panel:LocalToScreen(0, 0)
	rect = { x, y, x+panel:GetWide(), y+panel:GetTall() }
	local parent = panel:GetParent()
	if IsValid(parent) then
		local outer = VisibleRect(parent)
		rect = { math.max(rect[1], outer[1]), math.max(rect[2], outer[2]), math.min(rect[3], outer[3]), math.min(rect[4], outer[4]) }
	end
	cache[panel] = rect
	return rect
end

--the panels are loaded after the addons, and the spawn menu is made after this
hook.Add("PreGamemodeLoaded","vrmod_icon_clipping",function()
	local icon = vgui.GetControlTable("SpawnIcon")
	if not icon or not icon.Paint or not icon.PaintOver then return end
	local originals = session.spawnIconFunctions or { Paint = icon.Paint, PaintOver = icon.PaintOver }
	session.spawnIconFunctions = originals

	--Paint runs before the picture inside is drawn, PaintOver after it
	function icon:Paint(...)
		if session.active and render.GetRenderTarget() then
			local rect = VisibleRect(self)
			if rect[3] > rect[1] and rect[4] > rect[2] then
				render.SetScissorRect(rect[1], rect[2], rect[3], rect[4], true)
			else
				render.SetScissorRect(0, 0, 1, 1, true)
			end
			self.vrmodClipped = true
		end
		return originals.Paint(self, ...)
	end

	function icon:PaintOver(...)
		if self.vrmodClipped then
			self.vrmodClipped = nil
			render.SetScissorRect(0, 0, 0, 0, false)
		end
		return originals.PaintOver(self, ...)
	end
end)
