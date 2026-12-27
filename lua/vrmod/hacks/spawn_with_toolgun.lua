if SERVER then return end

--[[

	Hack: choosing something in the spawn menu takes out the tool gun to place it, instead of spawning it right away
	where the player looks. The same as "Spawn using toolgun" in the right click menu of the icon, which gets the entry
	"Spawn right away" instead. Weapons are still given with a click.

	It replaces RunConsoleCommand, because every icon of the spawn menu spawns with it, also those of other addons.
	Only the spawn commands are changed, only in vr and only while the spawn menu is open.

	hook VRMod_SpawnWithToolgun(command, name)	return false to spawn it right away

--]]

local session = vrmod.state.session

local _, settings = vrmod.AddCallbackedConvar("vrmod_hack_spawn_toolgun", nil, "1", nil, nil, nil, nil, tobool)

local types = { gm_spawnsent = 0, gm_spawnvehicle = 1, gmod_spawnnpc = 2, gm_spawnswep = 3, gm_spawn = 4 } --of the creator tool
local rightAway = false

session.originalRunConsoleCommand = session.originalRunConsoleCommand or RunConsoleCommand
local original = session.originalRunConsoleCommand

local function Enabled()
	if not session.active or not settings.vrmod_hack_spawn_toolgun then return false end
	local ply, allowed = LocalPlayer(), GetConVar("toolmode_allow_creator")
	if ply:InVehicle() and not ply:GetAllowWeaponsInVehicle() then return false end
	return ply:HasWeapon("gmod_tool") and (not allowed or allowed:GetBool())
end

local function CloseSpawnMenu()
	if IsValid(g_SpawnMenu) and g_SpawnMenu:IsVisible() then
		session.ToggleSpawnMenu()
	end
end

function RunConsoleCommand(command, ...)
	local kind = types[command]
	local name, extra, body = ...
	if not kind or not name or rightAway or not IsValid(g_SpawnMenu) or not g_SpawnMenu:IsVisible() or not Enabled()
		or hook.Run("VRMod_SpawnWithToolgun", command, name) == false then
		return original(command, ...)
	end
	original("gmod_tool", "creator")
	original("creator_type", tostring(kind))
	original("creator_name", tostring(name))
	if kind == 4 then
		original("creator_override", (extra or 0).." "..(body or "")) --skin and body groups
	elseif kind == 2 then
		original("creator_override", tostring(extra or "")) --weapon
	end
	timer.Simple(0, CloseSpawnMenu) --it would be in the way
end

hook.Add("SpawnmenuIconMenuOpen","vrmod_spawn_toolgun",function(menu, icon, contentType)
	if contentType == "weapon" or not Enabled() then return end
	menu:AddOption("Spawn right away", function()
		if not IsValid(icon) then return end
		rightAway = true
		ProtectedCall(function() icon:DoClick() end)
		rightAway = false
	end):SetIcon("icon16/lightning.png")
end)
