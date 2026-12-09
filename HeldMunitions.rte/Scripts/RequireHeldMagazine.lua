function Create(self)
	self.stackIcon = CreateMOSParticle("Ammo Icon", "Base.rte");
	self.magazinesOfStacks = {};
	-- The engine finds the next magazine by the name and module of the loaded one, which may be another mod's; GetNextMagazineName gives only the name.
	local magazinePreset = self.Magazine and PresetMan:GetPreset("Magazine", self.Magazine.PresetName, self.Magazine.ModuleName) or PresetMan:GetPreset("Magazine", self:GetNextMagazineName(), self.ModuleName);
	self.nextMagazine = magazinePreset and ToMagazine(magazinePreset);
	self.nextMagazineName = self:GetNextMagazineName();
	-- Read from the preset: a save writes custom values in full, so the gun's own would keep what another mod list gave it.
	local preset = PresetMan:GetPreset("HDFirearm", self.PresetName, self.ModuleName);
	self.heldStack = preset and ToHDFirearm(preset):GetStringValue("HeldStack") or self:GetStringValue("HeldStack");
	self.acceptedFeedPatterns = {};

	for feedPattern in (preset and ToHDFirearm(preset):StringValueExists("FeedPattern") and ToHDFirearm(preset):GetStringValue("FeedPattern") or ""):gmatch("[^,]+") do
		self.acceptedFeedPatterns[feedPattern:match("^%s*(.-)%s*$")] = true;
	end

	if self:IsInGroup("SingleLoads") then
		-- NextRound is nil for an empty magazine, so the round is read from the full preset.
		local round = self.nextMagazine and self.nextMagazine.NextRound;
		local chambering;

		if round then
			for group in round.Groups do
				chambering = chambering or group:match("^Chambering: (.*)$");
				self.load = self.load or group:match("^Load: (.*)$");
			end
		end

		-- A chambered round without a Load group is its chambering's standard load, named as the chambering.
		self.load = chambering and (self.load or chambering);
	end
end

function Update(self)
	local rootParent = self:GetRootParent();

	if not IsAHuman(rootParent) then
		self.Reloadable = false;
		return;
	end

	rootParent = ToAHuman(rootParent);

	if self:GetNumberValue("FreeMagazines") > 0 then
		local freeStack = CreateHeldDevice(self.heldStack, self.ModuleName);
		freeStack:SendMessage("set_stack", self:GetNumberValue("FreeMagazines") * freeStack:GetNumberValue("DropQuantity"));
		rootParent:AddInventoryItem(freeStack);
		-- Zeroed, not removed: a save is a CopyOf the preset plus the values still present, so a removed value comes back from the preset on load.
		self:SetNumberValue("FreeMagazines", 0);
	end

	if self:GetNextMagazineName() ~= self.nextMagazineName then
		-- Another script set the next magazine; of the module it meant, the gun's own is the best guess.
		local magazinePreset = PresetMan:GetPreset("Magazine", self:GetNextMagazineName(), self.ModuleName);
		self.nextMagazine = magazinePreset and ToMagazine(magazinePreset);
		self.nextMagazineName = self:GetNextMagazineName();
	end

	local ammo;
	local ammoMagazine;
	local ammoIsNext = false;
	local carried = 0;
	-- Mass is not saved, so a loaded stack weighs as its preset until its script starts, which in an inventory only a message does.
	local refreshing = self.refreshedInventoryOf ~= rootParent.UniqueID;

	for item in rootParent.Inventory do
		local itemMagazine;

		if item:StringValueExists("RepresentingMagazine") then
			local stackName = item:GetModuleAndPresetName();

			if self.magazinesOfStacks[stackName] == nil then
				-- A stack saved before stacks named their magazine's module names it bare, as found from the stack's own module.
				local magazinePreset = PresetMan:GetPreset("Magazine", item:GetStringValue("RepresentingMagazine"), item.ModuleName);
				self.magazinesOfStacks[stackName] = magazinePreset and ToMagazine(magazinePreset) or false;
			end

			itemMagazine = self.magazinesOfStacks[stackName] or nil;
		end

		local isNext = self.nextMagazine ~= nil and (item:GetModuleAndPresetName() == self.nextMagazine:GetModuleAndPresetName() or (itemMagazine ~= nil and itemMagazine.UniqueID == self.nextMagazine.UniqueID));

		if isNext or (itemMagazine and not (itemMagazine:StringValueExists("FeedPattern") and self.acceptedFeedPatterns[itemMagazine:GetStringValue("FeedPattern")])) then
			itemMagazine = nil;
		end

		if isNext or itemMagazine or (self.load and (item:StringValueExists("RepresentingLoad") and item:GetStringValue("RepresentingLoad") or item:StringValueExists("RepresentingChambering") and item:GetStringValue("RepresentingChambering")) == self.load) then
			if not ammo or (isNext and not ammoIsNext) then
				ammo = item;
				ammoMagazine = itemMagazine;
				ammoIsNext = isNext;
			end

			carried = carried + (item:NumberValueExists("StackRepresented") and item:GetNumberValue("StackRepresented") or 1);
		end

		if refreshing and item:NumberValueExists("StackRepresented") then
			item:SendMessage("change_stack", 0);
		end
	end

	self.refreshedInventoryOf = rootParent.UniqueID;

	-- Unsetting Reloadable also cancels a reload in progress, so ammo lost mid-reload is not loaded for free.
	self.Reloadable = ammo ~= nil;

	-- A pattern-mate drawn from when a reload completes means the loaded magazine's stack was lost that same frame, after the engine had cloned it.
	if ammo and not ammoMagazine and self:DoneReloading() then
		carried = carried - 1;

		if ammo:GetNumberValue("StackRepresented") > 1 then
			ammo:SendMessage("change_stack", -1);
		else
			rootParent:RemoveInventoryItem(ammo.ModuleName, ammo.PresetName);
		end
	end

	-- A reload loads a clone of the next magazine, so a carried magazine of another accepted pattern is made the next one, and fires its own round.
	if ammoMagazine then
		self:SetNextMagazineName(ammoMagazine:GetModuleAndPresetName());
		self.nextMagazine = ammoMagazine;
		self.nextMagazineName = ammoMagazine.PresetName;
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
