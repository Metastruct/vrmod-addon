if CLIENT then

	local session = vrmod.state.session
	session.viewModelInfo = session.viewModelInfo or {}
	
	session.viewModelInfo.autoOffsetAddPos = Vector(1,0.2, 0)
	
	session.currentvmi = nil
	
	session.viewModelInfo.gmod_tool = {
		--modelOverride = "models/weapons/w_toolgun.mdl",
		offsetPos = Vector(-12, 6.5, 7), --forw, left, up
		offsetAng = Angle(0, 0, 0),
	}
	
	session.viewModelInfo.weapon_physgun = {
		offsetPos = Vector(-24.5, 13.4, 14.5),
		offsetAng = Angle(0, 0, 0),
	}
	
	session.viewModelInfo.weapon_physcannon = {
		offsetPos = Vector(-24.5, 13.4, 14.5),
		offsetAng = Angle(0, 0, 0),
	}
	
	
	session.viewModelInfo.weapon_shotgun = {
		offsetPos = Vector(-14.5, 10, 8.5),
		offsetAng = Angle(0, 0, 0),
	}
	
	session.viewModelInfo.weapon_rpg = {
		offsetPos = Vector(-27.5, 19, 10.5),
		offsetAng = Angle(0, 0, 0),
	}
	
	session.viewModelInfo.weapon_crossbow = {
		offsetPos = Vector(-14.5, 10, 8.5),
		offsetAng = Angle(0, 0, 0),
	}
	
	session.viewModelInfo.weapon_medkit = {
		offsetPos = Vector(-23,10,5),
		offsetAng = Angle(0, 0, 0),
	}
	
	session.viewModelInfo.weapon_crowbar = {
		wrongMuzzleAng = true --lol
	}
	
	session.viewModelInfo.weapon_stunstick = {
		wrongMuzzleAng = true
	}
	
end