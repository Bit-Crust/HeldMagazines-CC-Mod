-- Browncoats.rte/Devices/Weapons/Magmaul/Magmaul.lua without its pie slices switching between fuel and fire, which are loads chosen in the munitions menu.
function Create(self)
	self.mechSound = CreateSoundContainer("Mech Browncoat GL-1", "Browncoats.rte");
end

function OnFire(self)
	self.mechSound:Play(self.Pos);
end
