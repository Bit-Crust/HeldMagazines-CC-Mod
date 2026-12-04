function Create(self)
	self.stackIcon = CreateMOSParticle("Ammo Icon", "Base.rte");
end

function Update(self)
	local rootParent = self:GetRootParent();

	if not IsAHuman(rootParent) then
		self.Reloadable = false;
		return;
	end

	rootParent = ToAHuman(rootParent);
	local magazineName = self:GetNextMagazineName();
	local ammo;
	local carried = 0;

	for item in rootParent.Inventory do
		if item.PresetName == magazineName or item:GetStringValue("RepresentingMagazine") == magazineName then
			ammo = ammo or item;
			carried = carried + (item:NumberValueExists("StackRepresented") and item:GetNumberValue("StackRepresented") or 1);
		end
	end

	-- Unsetting Reloadable also cancels a reload in progress, so ammo lost mid-reload is not loaded for free.
	self.Reloadable = ammo ~= nil;

	if ammo and self:DoneReloading() then
		carried = carried - 1;

		if ammo:GetNumberValue("StackRepresented") > 1 then
			ammo:SendMessage("change_stack", -1);
		else
			rootParent:RemoveInventoryItem(ammo.ModuleName, ammo.PresetName);
		end
	end

	if rootParent.EquippedItem and rootParent.EquippedItem.UniqueID == self.UniqueID and rootParent.HUDVisible and rootParent:IsPlayerControlled() and not (rootParent.Jetpack and rootParent.Jetpack:IsEmitting()) then
		local controller = rootParent:GetController();
		local distanceBetweenIconAndText = 2 + math.floor(self.stackIcon:GetSpriteWidth() * 0.5);
		local drawPosition = rootParent.AboveHUDPos + Vector(-1 - distanceBetweenIconAndText, controller:IsState(Controller.PIE_MENU_ACTIVE) and -1 or 2);

		PrimitiveMan:DrawBitmapPrimitive(controller.Player, drawPosition, self.stackIcon, 0, 0, true, true);
		drawPosition = drawPosition + Vector(1 + distanceBetweenIconAndText, -self.stackIcon:GetSpriteHeight() * 0.5);
		PrimitiveMan:DrawTextPrimitive(controller.Player, drawPosition, tostring(carried), true, 0);
	end
end
