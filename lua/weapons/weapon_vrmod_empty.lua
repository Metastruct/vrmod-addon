SWEP.PrintName = "Empty Hand"

SWEP.Slot = 0
SWEP.SlotPos = 0

SWEP.Spawnable = false

SWEP.ViewModel = "models/weapons/c_arms.mdl"
SWEP.WorldModel = ""

SWEP.DrawAmmo = false

SWEP.Weight = 0
SWEP.AutoSwitchTo = false --it is given after the weapons of the gamemode, the chosen one stays

SWEP.Primary.Ammo = "none"
SWEP.Primary.ClipSize = -1
SWEP.Primary.DefaultClip = -1

SWEP.Secondary.Ammo = "none"
SWEP.Secondary.ClipSize = -1
SWEP.Secondary.DefaultClip = -1

function SWEP:Initialize()
	self:SetHoldType( "normal" )
end

function SWEP:PrimaryAttack()
end

function SWEP:SecondaryAttack()
end