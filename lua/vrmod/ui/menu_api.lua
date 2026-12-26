if SERVER then return end

--The vr main menu is made of pages and items, and other addons can add their own:
--
--	hook.Add("VRMod_BuildMenu", "my_addon", function()	--runs every time the menu opens
--
--		--a button
--		vrmod.AddMenuItem("my_addon_heal", {
--			title = "Heal me",
--			icon = "icon16/heart.png",
--			func = function() RunConsoleCommand("my_heal") end,
--		})
--
--		--a switch, lit while state() is true. The menu stays open
--		vrmod.AddMenuItem("my_addon_glow", {
--			title = "Glow", page = "settings",
--			state = function() return glowing end,
--			func = function() glowing = not glowing end,
--		})
--
--		--a slider for a convar
--		vrmod.AddMenuItem("my_addon_size", { title = "Size", page = "settings", slider = { convar = "my_size", min = 0, max = 10, step = 0.5 } })
--
--		--anything else: build gets an empty full width panel of the given height
--		vrmod.AddMenuItem("my_addon_info", {
--			height = 60,
--			build = function(panel) local l = panel:Add("DLabel") l:SetText("Hello") l:Dock(FILL) end,
--		})
--
--		--a whole page with its own tab
--		vrmod.AddMenuPage("my_addon", { title = "My addon", icon = "icon16/star.png", build = function(panel) end })
--	end)
--
--Fields that work for both: icon, order (number, default 100), visible (function, hidden if it returns false).
--Items also have: page ("home"), group (a heading above the items that share it), keepOpen (don't close the menu).
--title can be a function if the text changes (not for sliders).
--A page without build shows the items that were added to it.
--slider can also have onChange (function) and noDrag (true: only the - and + buttons).
--Adding the same id again replaces it. vrmod.RefreshMenu() rebuilds the open page.
--vrmod.AddInGameMenuItem still works, those items are on the home page.

local session = vrmod.state.session

session.menuPages = session.menuPages or {}
session.menuPageItems = session.menuPageItems or {}

function vrmod.AddMenuPage(id, page)
	assert(isstring(id) and istable(page), "vrmod.AddMenuPage(id, table)")
	session.menuPages[id] = page
end

function vrmod.RemoveMenuPage(id)
	session.menuPages[id] = nil
end

function vrmod.AddMenuItem(id, item)
	assert(isstring(id) and istable(item), "vrmod.AddMenuItem(id, table)")
	session.menuPageItems[id] = item
end

function vrmod.RemoveMenuItem(id)
	session.menuPageItems[id] = nil
end

function vrmod.RefreshMenu()
	if session.RebuildMenu then
		session.RebuildMenu()
	end
end
