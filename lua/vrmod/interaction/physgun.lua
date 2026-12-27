--[[

	The physics gun while it holds something:

	stick of the same hand	up and down moves the object away and closer
	grip of the same hand	freezes the object and lets go, also when the trigger is still held
	grip of the other hand	hold it to turn the object with the walking stick. Otherwise that stick still walks
							(controllers without a pickup action on the grip: hold use before grabbing)

	session.GetPhysgunTarget()	the object that is held, or nil

--]]
local session, players = vrmod.state.session, vrmod.state.players

if SERVER then
	util.AddNetworkString("vrmod_physgun")
	
	local function Send(ply, ent)
		if not players[ply] then return end
		net.Start("vrmod_physgun")
		net.WriteBool(ent ~= nil)
		if ent then
			net.WriteUInt(ent:EntIndex(), 13) --the client may not know a new object yet
		end
		net.Send(ply)
	end
	hook.Add("OnPhysgunPickup","vrmod_physgun",function(ply, ent)
		Send(ply, ent)
	end)
	hook.Add("PhysgunDrop","vrmod_physgun",function(ply)
		Send(ply)
	end)
	return
end

local target = nil --entity index
local freezeUntil = nil --freezing: until then secondary fire is pressed, after that the trigger is held back until it is let go
local blocked = {} --actions of the grip press that froze something, until the button is up
local wheel = 0
local hideUse = false --from the game, until it is let go

local wheelsPerSecond = 20 --at full stick, one step is about 20 units
local freezeTime = 0.1

local function SetTarget(index)
	local before = target
	target = index
	if (index ~= nil) ~= (before ~= nil) then
		vrmod.GrabFeedback(false, index and "grab" or "release", Entity(index or before))
	end
end

net.Receive("vrmod_physgun",function()
	SetTarget(net.ReadBool() and net.ReadUInt(13) or nil)
end)

function session.GetPhysgunTarget()
	if not target or freezeUntil or not session.active then return end
	local ent = Entity(target)
	if not IsValid(ent) or not session.input.boolean_primaryfire then return end
	local wep = LocalPlayer():GetActiveWeapon()
	if not IsValid(wep) or wep:GetClass() ~= "weapon_physgun" then return end
	return ent
end

--The walking stick turns the object. Use is on both grips: the one of the hand with the gun doesn't count.
function session.IsPhysgunRotating()
	local input = session.input
	if not input.boolean_use or blocked.boolean_use or input.boolean_right_pickup and not input.boolean_left_pickup and not session.gripIsTrigger then return false end
	return session.GetPhysgunTarget() ~= nil
end

local function Freeze()
	freezeUntil = RealTime() + freezeTime
	--the grip can be bound to several actions, none of them may do anything else now
	for _,action in ipairs({"boolean_right_pickup", "boolean_use"}) do
		if session.input[action] and session.changedInputs[action] then
			blocked[action] = true
		end
	end
	if VRMOD_TriggerHaptic then
		VRMOD_TriggerHaptic("vibration_right", 0, 0.06, 120, 0.9)
	end
end

hook.Add("VRMod_AllowDefaultAction","vrmod_physgun",function(action)
	if blocked[action] then return false end
	if not session.input[action] or not session.GetPhysgunTarget() then return end
	--these are on the stick that moves the object
	if action == "boolean_secondaryfire" or action == "boolean_flashlight" then return false end
	--the grip of the other hand is use too, but together with its own pickup action
	if session.menuFocus then return end --grip moves the menu
	if action == "boolean_right_pickup" or action == "boolean_use" and not session.input.boolean_left_pickup then
		Freeze()
		return false
	end
end)

hook.Add("VRMod_PreRender","vrmod_physgun",function()
	for action in pairs(blocked) do
		if not session.input[action] then
			blocked[action] = nil
		end
	end
	if not session.input.boolean_primaryfire then --not when the server says so, the trigger may be pulled again before
		freezeUntil = nil
		SetTarget(nil)
	end
end)

hook.Add("CreateMove","vrmod_physgun",function(cmd)
	if not session.active then return end
	local held, rotating = session.GetPhysgunTarget() ~= nil, session.IsPhysgunRotating()
	if held then
		hideUse = not rotating
	elseif not session.input.boolean_use then
		hideUse = false
	end
	if hideUse then --The game would turn the object and stop the player. Not back after dropping it: that would be a new press
		cmd:SetButtons(bit.band(cmd:GetButtons(), bit.bnot(IN_USE)))
	end
	if freezeUntil then
		if RealTime() < freezeUntil then
			cmd:SetButtons(bit.bor(cmd:GetButtons(), IN_ATTACK, IN_ATTACK2))
		else --it would be picked up again
			cmd:SetButtons(bit.band(cmd:GetButtons(), bit.bnot(IN_ATTACK)))
		end
		return
	end
	if not held then
		wheel = 0
		return
	end
	if rotating then
		local stick = session.input.vector2_walkdirection
		cmd:SetMouseX(stick.x*50)
		cmd:SetMouseY(stick.y*-50)
	end
	if cmd:CommandNumber() == 0 then return end --only for the view, not sent
	local stick = session.input.vector2_smoothturn
	local amount = math.Clamp((math.abs(stick.y)-0.2)/0.7, 0, 1)
	if amount == 0 or session.menuFocus or math.abs(stick.x) > math.abs(stick.y) then
		wheel = 0
		return
	end
	wheel = wheel + (stick.y > 0 and 1 or -1)*amount*amount*wheelsPerSecond*engine.TickInterval()
	local steps = wheel > 0 and math.floor(wheel) or math.ceil(wheel)
	if steps ~= 0 then
		cmd:SetMouseWheel(steps)
		wheel = wheel - steps
	end
end)

hook.Add("VRMod_Exit","vrmod_physgun",function(ply)
	if ply ~= LocalPlayer() then return end
	target, freezeUntil, blocked, hideUse = nil, nil, {}, false
end)
