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
	-- The grenade starts empty and absorbs the bandolier by its StackOf as it clumps.
	local grenade = (self.grenadeIsThrownDevice and CreateThrownDevice or CreateTDExplosive)(self.grenadeName, self.grenadeTech);
	grenade:SendMessage("set_stack", 0);
	rootParent:AddInventoryItem(grenade);
	rootParent:EquipNamedDevice(grenade.ModuleName, grenade.PresetName, true);

	-- Equipping stores the bandolier at the back, and nothing bound adds to the front, so the inventory is rebuilt to put it first, just after the grenade.
	local items = {};

	while rootParent.InventorySize > 0 do
		local item = rootParent:RemoveInventoryItemAtIndex(0);
		table.insert(items, item.UniqueID == self.UniqueID and 1 or #items + 1, item);
	end

	for _, item in ipairs(items) do
		rootParent:AddInventoryItem(item);
	end
end
