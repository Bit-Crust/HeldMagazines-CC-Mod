function Update(self)
	local rootParent = self:GetRootParent();

	if not IsAHuman(rootParent) then
		self.Reloadable = false;
		return;
	end

	rootParent = ToAHuman(rootParent);
	local magazineName = self:GetNextMagazineName();
	local ammo;

	for item in rootParent.Inventory do
		if item.PresetName == magazineName or item:GetStringValue("RepresentingMagazine") == magazineName then
			ammo = item;
			break;
		end
	end

	-- Unsetting Reloadable also cancels a reload in progress, so ammo lost mid-reload is not loaded for free.
	self.Reloadable = ammo ~= nil;

	if ammo and self:DoneReloading() then
		if ammo:GetNumberValue("StackRepresented") > 1 then
			ammo:SendMessage("change_magazines", -1);
		else
			rootParent:RemoveInventoryItem(ammo.ModuleName, ammo.PresetName);
		end
	end
end
