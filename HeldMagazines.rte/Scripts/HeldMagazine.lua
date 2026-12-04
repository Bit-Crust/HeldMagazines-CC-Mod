function Create(self)
	self.stack = self:NumberValueExists("StackRepresented") and self:GetNumberValue("StackRepresented") or 1;
	self.dropQuantity = self:NumberValueExists("DropQuantity") and self:GetNumberValue("DropQuantity") or 1;
	self.massPerStack = self:NumberValueExists("MassPerStack") and self:GetNumberValue("MassPerStack") or self.Mass / self.stack;
	self.Mass = self.massPerStack * self.stack;
	self.magazineAmmoIcon = CreateMOSParticle("Ammo Icon", "Base.rte");
end

function OnAttach(self, newParent)
	self:Activate();
end

function Update(self)
	local rootParent = self:GetRootParent();

	if not IsAHuman(rootParent) then
		return;
	end

	rootParent = ToAHuman(rootParent);
	self:Activate();

	local stack = self.stack;
	local mergedCount = 0;

	for item in rootParent.Inventory do
		if item.PresetName == self.PresetName and item.ModuleName == self.ModuleName then
			stack = stack + (item:NumberValueExists("StackRepresented") and item:GetNumberValue("StackRepresented") or 1);
			mergedCount = mergedCount + 1;
		end
	end

	if mergedCount > 0 then
		for _ = 1, mergedCount do
			rootParent:RemoveInventoryItem(self.ModuleName, self.PresetName);
		end

		self:SendMessage("set_magazines", stack);
	end

	-- Draw the magazine ammo icon and text.
	if rootParent.HUDVisible and rootParent:IsPlayerControlled() and not (rootParent.Jetpack and rootParent.Jetpack:IsEmitting()) then
		local controller = rootParent:GetController();
		local distanceBetweenIconAndText = 2 + math.floor(self.magazineAmmoIcon:GetSpriteWidth() * 0.5);
		local drawPosition = rootParent.AboveHUDPos + Vector(-distanceBetweenIconAndText, controller:IsState(Controller.PIE_MENU_ACTIVE) and -1 or 2);

		PrimitiveMan:DrawBitmapPrimitive(controller.Player, drawPosition, self.magazineAmmoIcon, 0, 0, true, true);
		drawPosition = drawPosition + Vector(distanceBetweenIconAndText, -self.magazineAmmoIcon:GetSpriteHeight() * 0.5);
		PrimitiveMan:DrawTextPrimitive(controller.Player, drawPosition, tostring(self.stack), true, 0);
	end
end

function OnMessage(self, message, context)
	if type(context) ~= "number" then
		return;
	end

	if message == "change_magazines" then
		self.stack = self.stack + context;
	elseif message == "set_magazines" then
		self.stack = context;
	else
		return;
	end

	self:SetNumberValue("StackRepresented", self.stack);
	self.Mass = self.massPerStack * self.stack;
end

function OnDetach(self, oldParent)
	local rootParent = oldParent:GetRootParent();

	-- Swaps and pickups detach while still activated from last frame; drops and equips come after the engine deactivates held devices.
	if self:IsActivated() or not IsAHuman(rootParent) or self.stack <= self.dropQuantity then
		return;
	end

	rootParent = ToAHuman(rootParent);
	rootParent.UpperBodyState = AHuman.WEAPON_READY;

	local remainder = self:Clone();
	remainder:SendMessage("set_magazines", self.stack - self.dropQuantity);

	-- Nothing bound adds to the front of the inventory, so it is rebuilt to put the remainder first.
	local items = {};

	while rootParent.InventorySize > 0 do
		table.insert(items, rootParent:RemoveInventoryItemAtIndex(0));
	end

	rootParent:AddInventoryItem(remainder);

	for _, item in ipairs(items) do
		rootParent:AddInventoryItem(item);
	end

	self:SendMessage("set_magazines", self.dropQuantity);
end
