function Create(self)
	self.stack = self:NumberValueExists("StackRepresented") and self:GetNumberValue("StackRepresented") or 1;
	self.dropQuantity = self:NumberValueExists("DropQuantity") and self:GetNumberValue("DropQuantity") or 1;
	self.massPerStack = self:NumberValueExists("MassPerStack") and self:GetNumberValue("MassPerStack") or self.Mass / self.stack;
	self.Mass = self.massPerStack * self.stack;
	self.goldPerStack = self:GetGoldValue(0, 1, 1) / self.stack;
	self.stackKey = self:StringValueExists("StackOf") and self:GetStringValue("StackOf") or self:GetModuleAndPresetName();
	self.isThrownDevice = self:IsThrownDevice();
	self.stackIcon = CreateMOSParticle("Ammo Icon", "Base.rte");
	self.stackIconAngle = self.isThrownDevice and math.pi or 0;
	self.maxThrowVel = self.isThrownDevice and self.MaxThrowVel or nil;

	-- Pickup finds only what gets hit by MOs, and a stamped stack's own sprite is empty, so its attachments must be hittable while loose.
	for attachable in self.Attachables do
		attachable.GetsHitByMOs = self:GetParent() == nil;
	end
end

function OnAttach(self, newParent)
	-- GetsHitByMOsWhenHeld covers only the stack itself, not its attachments.
	for attachable in self.Attachables do
		attachable.GetsHitByMOs = false;
	end
end

function Update(self)
	-- A mass changed during detachment is subtracted from the old parent as changed, so OnDetach leaves the mass to be set here.
	self.Mass = self.massPerStack * self.stack;

	local rootParent = self:GetRootParent();

	if not IsAHuman(rootParent) then
		return;
	end

	rootParent = ToAHuman(rootParent);
	self.foregroundOccupied = rootParent.EquippedItem ~= nil and rootParent.EquippedItem.UniqueID ~= self.UniqueID;

	if self.maxThrowVel == 0 and IsArm(self:GetParent()) then
		-- Without a MaxThrowVel the engine divides the arm's throw strength by the held mass, so the stack is thrown at one unit's speed.
		self.MaxThrowVel = (ToArm(self:GetParent()).ThrowStrength + math.abs(rootParent.AngularVel * 0.5)) / math.sqrt(math.abs(self.massPerStack) + 1);
	end

	local stack = self.stack;
	local merged = {};
	-- Nothing tells an item it has entered an inventory, so a stack clumps once each time it is drawn, with the run of its key just after it.
	local clumping = not self.clumped;
	-- Mass is not saved, so a loaded stack weighs as its preset until its script starts, which in an inventory only a message does.
	local refreshing = self.refreshedInventoryOf ~= rootParent.UniqueID;

	for item in rootParent.Inventory do
		clumping = clumping and (item:StringValueExists("StackOf") and item:GetStringValue("StackOf") or item:GetModuleAndPresetName()) == self.stackKey;

		if clumping then
			stack = stack + (item:NumberValueExists("StackRepresented") and item:GetNumberValue("StackRepresented") or 1);
			table.insert(merged, { item.ModuleName, item.PresetName });
		elseif refreshing and item:NumberValueExists("StackRepresented") then
			item:SendMessage("change_stack", 0);
		end
	end

	self.clumped = true;
	self.refreshedInventoryOf = rootParent.UniqueID;

	if #merged > 0 then
		-- The run is at the front, so the first item of each name is the one meant.
		for _, names in ipairs(merged) do
			rootParent:RemoveInventoryItem(names[1], names[2]);
		end

		self:SendMessage("set_stack", stack);
	end

	if rootParent.HUDVisible and rootParent:IsPlayerControlled() and not (rootParent.Jetpack and rootParent.Jetpack:IsEmitting()) then
		local controller = rootParent:GetController();
		local distanceBetweenIconAndText = 2 + math.floor(self.stackIcon:GetSpriteWidth() * 0.5);
		local drawPosition = rootParent.AboveHUDPos + Vector(-distanceBetweenIconAndText, controller:IsState(Controller.PIE_MENU_ACTIVE) and -1 or 2);

		PrimitiveMan:DrawBitmapPrimitive(controller.Player, drawPosition, self.stackIcon, self.stackIconAngle, 0, true, true);
		drawPosition = drawPosition + Vector(distanceBetweenIconAndText, -self.stackIcon:GetSpriteHeight() * 0.5);
		PrimitiveMan:DrawTextPrimitive(controller.Player, drawPosition, tostring(self.stack), true, 0);
	end
end

function OnMessage(self, message, context)
	if type(context) ~= "number" then
		return;
	end

	if message == "change_stack" then
		self.stack = self.stack + context;
	elseif message == "set_stack" then
		self.stack = context;
	else
		return;
	end

	self:SetNumberValue("StackRepresented", self.stack);
	self.Mass = self.massPerStack * self.stack;
	self:SetGoldValue(self.goldPerStack * self.stack);
end

function OnDetach(self, oldParent)
	self.clumped = false;

	for attachable in self.Attachables do
		attachable.GetsHitByMOs = true;
	end

	if self.maxThrowVel then
		self.MaxThrowVel = self.maxThrowVel;
	end

	local rootParent = oldParent:GetRootParent();

	if not IsAHuman(rootParent) or self.stack <= self.dropQuantity then
		return;
	end

	rootParent = ToAHuman(rootParent);

	-- The engine gives no detach reason; drops and throws detach mid-update, while the drop input or throw state is still set.
	-- A drop with both arms full detaches the background item only to hand it to the emptied foreground arm.
	if not (rootParent:GetController():IsState(Controller.WEAPON_DROP) or rootParent.UpperBodyState == AHuman.THROWING_RELEASE) or self.foregroundOccupied then
		return;
	end

	local remainder = self:Clone();
	-- Clones keep the activation, which for a thrown device is a lit fuse.
	remainder:Deactivate();
	remainder:SendMessage("set_stack", self.stack - self.dropQuantity);

	-- Nothing bound adds to the front of the inventory, so it is rebuilt to put the remainder first.
	local items = {};

	while rootParent.InventorySize > 0 do
		table.insert(items, rootParent:RemoveInventoryItemAtIndex(0));
	end

	rootParent:AddInventoryItem(remainder);

	for _, item in ipairs(items) do
		rootParent:AddInventoryItem(item);
	end

	-- Not set_stack, which would change the mass before the old parent subtracts it.
	self.stack = self.dropQuantity;
	self:SetNumberValue("StackRepresented", self.stack);
	self:SetGoldValue(self.goldPerStack * self.stack);
end
