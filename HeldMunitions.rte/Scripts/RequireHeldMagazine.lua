function Create(self)
	-- A saved magazine is read with the capacity of the rounds it had (Magazine.cpp:81), so it reads as full and can't be reloaded, or as infinite when it had none. The capacity can't be set, so the magazine is replaced; only when it differs from its preset's, as Void Wanderers does, so whichever of us is second changes nothing.
	if self.Magazine then
		local fresh = CreateMagazine(self.Magazine.PresetName, self.Magazine.ModuleName);

		if fresh and fresh.Capacity ~= self.Magazine.Capacity then
			fresh.RoundCount = self.Magazine.RoundCount;
			self.Magazine = fresh;
		end
	end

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
	self.foreignNext = false;
	self.loadsEachRound = self:HasScript(PresetMan:GetFullModulePath("Base.rte/Devices/Shared/Scripts/ShotgunReload.lua"));
	-- Keyed by module ID, then preset name: the hidden copies of rounds written over that module's rounds as the gun fires.
	self.sourceRounds = {};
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
		-- A magazine whose round has no load isn't ours to supply, such as the RPG-7's shovel, which its own script takes from the inventory; it is loaded as set, once.
		self.foreignNext = not (self.nextMagazine and self.nextMagazine:StringValueExists("Load"));
	end

	if self.Magazine then
		if self.Magazine.UniqueID ~= self.loadedMagazineID then
			local loaded = PresetMan:GetPreset("Magazine", self.Magazine.PresetName, self.Magazine.ModuleName);
			self.loadedMagazineID = self.Magazine.UniqueID;
			self.loadedMagazine = loaded and ToMagazine(loaded);
		end

	end

	-- A single loader's tube is one magazine whose round is written over at each shot, so the load of each round in it is kept here, the last loaded last; saved, as the tube is.
	local tubeLoads = {};

	for load in (self:IsInGroup("SingleLoads") and self:GetStringValue("TubeLoads") or ""):gmatch("[^,]+") do
		table.insert(tubeLoads, load:match("^%s*(.-)%s*$"));
	end

	-- A reload removes the magazine before scripts see it, so rounds fired are counted off whether or not it is there.
	for _ = 1, self.FiredFrame and self.RoundsFired or 0 do
		table.remove(tubeLoads);
	end

	local ammo;
	local chosenAmmo;
	local carried = 0;
	local index = 0;
	-- What the munitions menu lists, once per key in inventory order.
	local menuStacks = {};
	local menuStackOfKey = {};
	-- Mass is not saved, so a loaded stack weighs as its preset until its script starts, which in an inventory only a message does.
	local refreshing = self.refreshedInventoryOf ~= rootParent.UniqueID;

	for item in rootParent.Inventory do
		local mapKey;
		local load;

		if item:StringValueExists("RepresentingMagazine") then
			mapKey = "Magazine: " .. (item:StringValueExists("StackOf") and item:GetStringValue("StackOf") or item:GetModuleAndPresetName());
		elseif item:StringValueExists("RepresentingLoad") or item:StringValueExists("RepresentingChambering") then
			load = item:StringValueExists("RepresentingLoad") and item:GetStringValue("RepresentingLoad") or item:GetStringValue("RepresentingChambering");
			mapKey = "Load: " .. load;
		end

		if mapKey and self.magazinesOfStacks[mapKey] == nil then
			self.magazinesOfStacks[mapKey] = self.firearmPreset:StringValueExists(mapKey) and self.firearmPreset:GetStringValue(mapKey) or false;
		end

		local magazineName = mapKey and self.magazinesOfStacks[mapKey] or nil;

		if magazineName then
			local count = item:NumberValueExists("StackRepresented") and item:GetNumberValue("StackRepresented") or 1;
			local candidate = { item = item, key = mapKey, magazineName = magazineName, load = load, index = index };
			ammo = ammo or candidate;
			chosenAmmo = chosenAmmo or mapKey == self.chosenKey and candidate or nil;
			carried = carried + count;

			if not menuStackOfKey[mapKey] then
				local preset = PresetMan:GetPreset("HeldDevice", item.PresetName, item.ModuleName);
				menuStackOfKey[mapKey] = { key = mapKey, name = item.PresetName, count = 0, slice = preset and ToHeldDevice(preset):StringValueExists("MunitionsSlice") and ToHeldDevice(preset):GetStringValue("MunitionsSlice") or "HeldMunitions.rte/Held Munitions Stack" };
				table.insert(menuStacks, menuStackOfKey[mapKey]);
			end

			menuStackOfKey[mapKey].count = menuStackOfKey[mapKey].count + count;
		end

		if refreshing and item:NumberValueExists("StackRepresented") then
			item:SendMessage("change_stack", 0);
		end

		index = index + 1;
	end

	self.refreshedInventoryOf = rootParent.UniqueID;
	self.chosenKey = nil;

	if chosenAmmo and chosenAmmo ~= ammo then
		-- Nothing bound inserts into the inventory, so everything from the first munition on is taken out and put back with the chosen one first.
		local items = {};

		while rootParent.InventorySize > ammo.index do
			table.insert(items, rootParent:RemoveInventoryItemAtIndex(ammo.index));
		end

		table.insert(items, 1, table.remove(items, chosenAmmo.index - ammo.index + 1));

		for _, item in ipairs(items) do
			rootParent:AddInventoryItem(item);
		end

		ammo = chosenAmmo;
	end

	self.drawnKey = ammo and ammo.key;

	-- Unsetting Reloadable also cancels a reload in progress, so ammo lost mid-reload is not loaded for free.
	self.Reloadable = ammo ~= nil or self.foreignNext;

	local loaded = self.loadedMagazine;
	local reloaded = self:DoneReloading();

	if reloaded then
		-- A stack drawn from that isn't the loaded magazine's means that magazine's stack was lost in the very frame the engine cloned it, or that the magazine wasn't ours.
		if ammo and loaded and (loaded:GetModuleAndPresetName() == ammo.magazineName or ammo.load and loaded:GetStringValue("Load") == ammo.load) then
			if ammo.item:GetNumberValue("StackRepresented") > 1 then
				ammo.item:SendMessage("change_stack", -1);
			else
				rootParent:RemoveInventoryItem(ammo.item.ModuleName, ammo.item.PresetName);
			end

			carried = carried - 1;

			-- ShotgunReload.lua loads one round per reload; any other reload replaces the tube.
			if not self.loadsEachRound then
				tubeLoads = {};
			end

			table.insert(tubeLoads, ammo.load or loaded:GetStringValue("Load"));
		end

		self.foreignNext = false;
	elseif self.Magazine and loaded and self.Magazine.RoundCount >= 0 then
		-- ShotgunReload.lua sets the count of a reloaded tube a frame after the reload, so the tube is matched to it on any other; rounds of unknown load, such as a new gun's, are its magazine's own.
		while #tubeLoads > self.Magazine.RoundCount do
			table.remove(tubeLoads, 1);
		end

		while #tubeLoads < self.Magazine.RoundCount do
			table.insert(tubeLoads, 1, loaded:GetStringValue("Load"));
		end
	end

	-- An empty string value is saved as a bare "Key = ", and the reader takes the next line as its value, so a load fails.
	if self:IsInGroup("SingleLoads") and #tubeLoads > 0 then
		self:SetStringValue("TubeLoads", table.concat(tubeLoads, ", "));
	else
		self:RemoveStringValue("TubeLoads");
	end

	-- A reload loads a clone of the next magazine, so the gun is pointed at the magazine for the stack drawn from, and fires its round. Of the same load, the next magazine may be one the gun's own script chose.
	if ammo and not self.foreignNext and not (self.nextMagazine and (self.nextMagazine:GetModuleAndPresetName() == ammo.magazineName or ammo.load and self.nextMagazine:GetStringValue("Load") == ammo.load)) then
		self:SetNextMagazineName(ammo.magazineName);
		self.nextMagazine = ToMagazine(PresetMan:GetPreset("Magazine", ammo.magazineName, self.ModuleName));
		self.nextMagazineName = self.nextMagazine.PresetName;
	end

	-- No Round can be changed from Lua, but its preset can be cloned over by AddPreset, in place, so every magazine pointing to it fires the copy. This Update runs inside the gun's own, before it fires, and the clone it fires is made then.
	if self.Magazine and self.Magazine.RoundCount ~= 0 and self:IsActivated() and loaded then
		local load = self:IsInGroup("SingleLoads") and tubeLoads[#tubeLoads] or loaded:GetStringValue("Load");
		local key = "Retype: " .. loaded:GetModuleAndPresetName() .. " | " .. load;
		local sourceMagazine = self.firearmPreset:StringValueExists(key) and PresetMan:GetPreset("Magazine", self.firearmPreset:GetStringValue(key), self.ModuleName);
		local target = sourceMagazine and self.Magazine.NextRound;

		if target then
			local targetName = target:GetModuleAndPresetName();
			local roundName = ToMagazine(sourceMagazine):GetStringValue(loaded:GetStringValue("TracerRound") == targetName and "TracerRound" or "RegularRound");
			roundName = roundName ~= "" and roundName or ToMagazine(sourceMagazine):GetStringValue("RegularRound");
			local roundModuleName, roundPresetName = roundName:match("^(.-)/(.*)$");

			if not self.sourceRounds[target.ModuleID] then
				self.sourceRounds[target.ModuleID] = {};

				for round in PresetMan:GetAllEntitiesOfGroup("RetypeSource", "Round", target.ModuleID) do
					self.sourceRounds[target.ModuleID][round.PresetName] = round;
				end
			end

			local source = roundPresetName and self.sourceRounds[target.ModuleID][roundPresetName .. " (retype source from " .. roundModuleName .. ")"];

			if source then
				local sourceName = source.PresetName;
				source.PresetName = target.PresetName;
				PresetMan:AddPreset(source, target.ModuleID, true, "Same");
				source.PresetName = sourceName;
			end
		end
	end

	local pieMenu = rootParent.PieMenu;
	local menuSlice;

	-- Kept from here rather than WhilePieMenuOpen, whose listener is registered as the gun is attached, and only if its scripts have loaded by then.
	if pieMenu:IsEnabled() then
		for slice in pieMenu.PieSlices do
			if slice.PresetName == "Held Munitions Menu" and slice.OriginalSource and ToMovableObject(slice.OriginalSource).UniqueID == self.UniqueID then
				menuSlice = slice;
			end
		end
	end

	-- A gun held when its holder was made, or loaded, is attached without OnAttach.
	if pieMenu:IsEnabled() and not menuSlice then
		pieMenu:AddPieSlice(CreatePieSlice("Held Munitions Menu", "HeldMunitions.rte"), self);
	elseif menuSlice then
		local subPieMenu = menuSlice.SubPieMenu;
		local slices = {};
		local sliceCount = 0;

		for slice in subPieMenu.PieSlices do
			if slice.PresetName:find("^Held Munitions: ") then
				slices[slice.PresetName] = slice;
				sliceCount = sliceCount + 1;
			end
		end

		local keys = {};

		for _, stack in ipairs(menuStacks) do
			table.insert(keys, stack.key);
		end

		local listed = sliceCount == #menuStacks and table.concat(keys, "\n") == self.listedKeys;

		for _, stack in ipairs(menuStacks) do
			listed = listed and slices["Held Munitions: " .. stack.key] ~= nil;
		end

		-- Removing a slice doesn't unhover it, so slices are replaced only when the stacks listed or their order change.
		if not listed then
			self.listedKeys = table.concat(keys, "\n");

			for presetName in pairs(slices) do
				subPieMenu:RemovePieSlicesByPresetName(presetName);
			end

			slices = {};

			for _, stack in ipairs(menuStacks) do
				local slice = CreatePieSlice(stack.slice) or CreatePieSlice("Held Munitions Stack", "HeldMunitions.rte");
				slice.PresetName = "Held Munitions: " .. stack.key;
				subPieMenu:AddPieSlice(slice, self);
			end

			for slice in subPieMenu.PieSlices do
				slices[slice.PresetName] = slice;
			end
		end

		for _, stack in ipairs(menuStacks) do
			local slice = slices["Held Munitions: " .. stack.key];
			slice.Description = stack.name .. " (" .. stack.count .. ")";
			slice.Enabled = stack.key ~= self.drawnKey;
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

function OnAttach(self, newParent)
	local rootParent = self:GetRootParent();

	if IsAHuman(rootParent) and MovableMan:IsActor(rootParent) then
		ToAHuman(rootParent).PieMenu:AddPieSlice(CreatePieSlice("Held Munitions Menu", "HeldMunitions.rte"), self);
	end
end

function OnMessage(self, message, context)
	if message == "choose_stack" and type(context) == "string" then
		self.chosenKey = context;
	end
end
