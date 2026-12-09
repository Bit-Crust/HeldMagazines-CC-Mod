function Create(self)
	self.stackIcon = CreateMOSParticle("Ammo Icon", "Base.rte");
	-- The engine finds the next magazine by the name and module of the loaded one, which may be another mod's; GetNextMagazineName gives only the name.
	local magazinePreset = self.Magazine and PresetMan:GetPreset("Magazine", self.Magazine.PresetName, self.Magazine.ModuleName) or PresetMan:GetPreset("Magazine", self:GetNextMagazineName(), self.ModuleName);
	self.nextMagazine = magazinePreset and ToMagazine(magazinePreset);
	self.nextMagazineName = self:GetNextMagazineName();
	-- Read from the preset: a save writes custom values in full, so the gun's own would keep what another mod list gave it.
	local preset = PresetMan:GetPreset("HDFirearm", self.PresetName, self.ModuleName);
	self.firearmPreset = preset and ToHDFirearm(preset) or self;
	self.heldStack = self.firearmPreset:GetStringValue("HeldStack");
	-- Keyed by Magazine: <key> or Load: <load>; the qualified magazine the gun loads for it, or false.
	self.magazinesOfStacks = {};
	self.tubeRounds = 0;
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

	if self.Magazine then
		if self.Magazine.UniqueID ~= self.tubeMagazineID then
			local loaded = PresetMan:GetPreset("Magazine", self.Magazine.PresetName, self.Magazine.ModuleName);
			self.tubeMagazineID = self.Magazine.UniqueID;
			self.tubeLoad = loaded and ToMagazine(loaded):StringValueExists("Load") and ToMagazine(loaded):GetStringValue("Load") or nil;
		end

		self.tubeRounds = self.Magazine.RoundCount;
	elseif self.FiredFrame then
		-- A reload removes the magazine before scripts see it, so the rounds fired since it was last seen are counted off here.
		self.tubeRounds = self.tubeRounds - self.RoundsFired;
	end

	-- ShotgunReload.lua loads every round as a fresh clone of the next magazine, so a single loader holding rounds keeps their load until it is empty.
	local heldLoad = self:IsInGroup("SingleLoads") and self.tubeRounds > 0 and self.tubeLoad;
	local ammo;
	local ammoMagazineName;
	local ammoFitsNext;
	local carried = 0;
	-- Mass is not saved, so a loaded stack weighs as its preset until its script starts, which in an inventory only a message does.
	local refreshing = self.refreshedInventoryOf ~= rootParent.UniqueID;

	for item in rootParent.Inventory do
		local mapKey;
		local fitsNext = false;

		if item:StringValueExists("RepresentingMagazine") then
			mapKey = "Magazine: " .. (item:StringValueExists("StackOf") and item:GetStringValue("StackOf") or item:GetModuleAndPresetName());
		elseif item:StringValueExists("RepresentingLoad") or item:StringValueExists("RepresentingChambering") then
			local load = item:StringValueExists("RepresentingLoad") and item:GetStringValue("RepresentingLoad") or item:GetStringValue("RepresentingChambering");
			mapKey = "Load: " .. load;
			-- The next magazine may be one the gun's own script chose, of the same load.
			fitsNext = self.nextMagazine ~= nil and self.nextMagazine:StringValueExists("Load") and self.nextMagazine:GetStringValue("Load") == load;
		end

		if mapKey and self.magazinesOfStacks[mapKey] == nil then
			self.magazinesOfStacks[mapKey] = self.firearmPreset:StringValueExists(mapKey) and self.firearmPreset:GetStringValue(mapKey) or false;
		end

		local magazineName = mapKey and self.magazinesOfStacks[mapKey] or nil;

		if magazineName then
			fitsNext = fitsNext or (self.nextMagazine ~= nil and self.nextMagazine:GetModuleAndPresetName() == magazineName);

			if not ammo and (not heldLoad or mapKey == "Load: " .. heldLoad) then
				ammo = item;
				ammoMagazineName = magazineName;
				ammoFitsNext = fitsNext;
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

	-- A stack drawn from that doesn't fit the next magazine when a reload completes means the loaded magazine's stack was lost that same frame, after the engine had cloned it.
	if ammo and ammoFitsNext and self:DoneReloading() then
		if ammo:GetNumberValue("StackRepresented") > 1 then
			ammo:SendMessage("change_stack", -1);
		else
			rootParent:RemoveInventoryItem(ammo.ModuleName, ammo.PresetName);
		end

		carried = carried - 1;
	end

	-- A reload loads a clone of the next magazine, so the gun is pointed at the magazine for the stack drawn from, and fires its round.
	if ammo and not ammoFitsNext then
		self:SetNextMagazineName(ammoMagazineName);
		self.nextMagazine = ToMagazine(PresetMan:GetPreset("Magazine", ammoMagazineName, self.ModuleName));
		self.nextMagazineName = self.nextMagazine.PresetName;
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
