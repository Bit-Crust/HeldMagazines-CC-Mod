function Create(self)
	self.grenadeName = self:StringValueExists("GrenadeName") and self:GetStringValue("GrenadeName") or "Frag Grenade";
	self.grenadeTech = self:StringValueExists("GrenadeTech") and self:GetStringValue("GrenadeTech") or "Base.rte";
	self.grenadeIsThrownDevice = self:NumberValueExists("GrenadeIsThrownDevice");
end

function Update(self)
	local rootParent = self:GetRootParent();

	if not IsAHuman(rootParent) then
		return;
	end

	rootParent = ToAHuman(rootParent);

	-- Most bandoliers are their own presets, without their grenade's gibs or scripts, so the held unit must be the grenade itself.
	-- Swapping in OnAttach would nest inside the arm's SetHeldDevice, which then deletes the bandolier; here the arm's update loop tolerates the removal.
	-- The grenade starts empty and absorbs the bandolier, now in the inventory, by its StackOf.
	local grenade = (self.grenadeIsThrownDevice and CreateThrownDevice or CreateTDExplosive)(self.grenadeName, self.grenadeTech);
	grenade:SendMessage("set_stack", 0);
	rootParent:AddInventoryItem(grenade);
	rootParent:EquipNamedDevice(grenade.ModuleName, grenade.PresetName, true);
end
