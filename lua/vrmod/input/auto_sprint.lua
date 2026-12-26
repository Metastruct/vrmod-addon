--[[

	Auto sprint: sprints when the walking stick is held far in any direction for a while, so that it doesn't have to
	be pressed in.

	This file is also an example of an addon for VRMod. It only uses things that every addon can use, so a copy of it
	works in lua/autorun/client/ of another addon (use other names for the convars and hooks there).

--]]
if SERVER then return end

--settings, saved for the player
local enabled = CreateClientConVar("vrmod_autosprint", "1", true, false, "Sprint when the stick is held for a while", 0, 1)
local delay = CreateClientConVar("vrmod_autosprint_delay", "1", true, false, "Seconds until auto sprint starts", 0, 5)

--Worn sticks don't reach 1 any more and don't return to exactly 0, so stay away from both ends. Two limits,
--so that a stick that jitters around one of them doesn't switch all the time.
local startAt, stopAt = 0.7, 0.5
local heldSince = nil

hook.Add("CreateMove", "vrmod_autosprint", function(cmd)
	local ply = LocalPlayer()
	--with gradual speed (input/locomotion.lua) the stick already goes up to running
	if not enabled:GetBool() or vrmod.IsSpeedFromStick() or vrmod.GetInput("boolean_slowwalk") or not vrmod.IsPlayerInVR(ply) or ply:InVehicle() or bit.band(cmd:GetButtons(), IN_USE) ~= 0 then --with use, the stick turns the prop on the physgun
		heldSince = nil
		return
	end
	local stick = vrmod.GetInput("vector2_walkdirection") --x and y from -1 to 1
	local distance = stick and math.sqrt(stick.x*stick.x + stick.y*stick.y) or 0 --the same in every direction
	if distance < stopAt then
		heldSince = nil
	elseif distance > startAt then
		heldSince = heldSince or RealTime()
	end
	if heldSince and RealTime() - heldSince >= delay:GetFloat() then
		cmd:SetButtons(bit.bor(cmd:GetButtons(), IN_SPEED))
	end
end)

--"Reset all settings"
hook.Add("VRMod_Reset", "vrmod_autosprint", function()
	enabled:Revert()
	delay:Revert()
end)

--two settings in the vr menu, see ui/menu_api.lua for everything that is possible
hook.Add("VRMod_BuildMenu", "vrmod_autosprint", function()
	local function visible() return not vrmod.IsSpeedFromStick() end
	vrmod.AddMenuItem("vrmod_autosprint", {
		title = "Auto sprint", icon = "icon16/user_go.png", page = "settings", group = "Movement", order = 15, visible = visible,
		state = function() return enabled:GetBool() end,
		func = function() RunConsoleCommand("vrmod_autosprint", enabled:GetBool() and "0" or "1") end,
	})
	vrmod.AddMenuItem("vrmod_autosprint_delay", {
		title = "Auto sprint after (s)", icon = "icon16/time.png", page = "settings", group = "Movement", order = 15.1, visible = visible,
		slider = { convar = "vrmod_autosprint_delay", min = 0, max = 3, step = 0.1 },
	})
end)
