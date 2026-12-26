if SERVER then return end

local session = vrmod.state.session

--after a text field was used, the first Close() only clears this flag
local function ClosePanel(panel)
	if panel.SetHangOpen then
		panel:SetHangOpen(false)
	end
	panel:Close()
end

local function OpenSpawnMenu()
	if not IsValid(g_SpawnMenu) then return end
	g_SpawnMenu:Open()
	hook.Add("VRMod_OpenQuickMenu","close_spawnmenu",function()
		hook.Remove("VRMod_OpenQuickMenu","close_spawnmenu")
		if not IsValid(g_SpawnMenu) or not g_SpawnMenu:IsVisible() then return end
		ClosePanel(g_SpawnMenu)
		return false
	end)
end
vrmod.AddInGameMenuItem("Spawn Menu", 2, 0, OpenSpawnMenu)

function session.ToggleSpawnMenu()
	if IsValid(g_SpawnMenu) and g_SpawnMenu:IsVisible() then
		hook.Remove("VRMod_OpenQuickMenu","close_spawnmenu")
		ClosePanel(g_SpawnMenu)
	else
		OpenSpawnMenu()
	end
end

local function OpenContextMenu()
	if not IsValid(g_ContextMenu) then return end
	g_ContextMenu:Open()		
	hook.Add("VRMod_OpenQuickMenu","closecontextmenu",function()
		hook.Remove("VRMod_OpenQuickMenu","closecontextmenu")
		if not IsValid(g_ContextMenu) or not g_ContextMenu:IsVisible() then return end
		ClosePanel(g_ContextMenu)
		return false
	end)
end
vrmod.AddInGameMenuItem("Context Menu", 3, 0, OpenContextMenu)

function session.ToggleContextMenu()
	if IsValid(g_ContextMenu) and g_ContextMenu:IsVisible() then
		hook.Remove("VRMod_OpenQuickMenu","closecontextmenu")
		ClosePanel(g_ContextMenu)
	else
		OpenContextMenu()
	end
end

hook.Add("VRMod_Exit","restore_spawnmenu",function(ply)
	if ply ~= LocalPlayer() then return end
	timer.Simple(0.1,function()
		if IsValid(g_SpawnMenu) and g_SpawnMenu.HorizontalDivider ~= nil then
			g_SpawnMenu.HorizontalDivider:SetLeftWidth(ScrW())
		end
	end)
end)