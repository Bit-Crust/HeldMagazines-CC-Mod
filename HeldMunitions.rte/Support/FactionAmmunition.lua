-- Run by Void Wanderers after its faction files: every faction sells the held stacks of the guns it sells, unlocked with the first of them.
for _, factionId in ipairs(CF.Factions) do
	local itemCount = CF.ItmPresets[factionId] and #CF.ItmPresets[factionId] or 0;
	local listedStacks = {};
	local stacks = {};
	local stacksByKey = {};

	for i = 1, itemCount do
		local class = CF.ItmClasses[factionId][i];
		local item = class and PresetMan:GetPreset(class, CF.ItmPresets[factionId][i], CF.ItmModules[factionId][i]);

		if item and IsHeldDevice(item) and not IsHDFirearm(item) and (ToHeldDevice(item):StringValueExists("RepresentingMagazine") or ToHeldDevice(item):StringValueExists("RepresentingLoad") or ToHeldDevice(item):StringValueExists("RepresentingChambering")) then
			listedStacks[item:GetModuleAndPresetName()] = i;
		elseif item and IsHDFirearm(item) and ToHDFirearm(item):StringValueExists("HeldStackClass") then
			local preset = PresetMan:GetPreset(ToHDFirearm(item):GetStringValue("HeldStackClass"), ToHDFirearm(item):GetStringValue("HeldStack"), PresetMan:GetDataModule(item.ModuleID).FileName);

			if preset then
				local key = preset:GetModuleAndPresetName();
				local stack = stacksByKey[key];

				if not stack then
					stack = { key = key, preset = ToHeldDevice(preset), firearmIndices = {} };
					stacksByKey[key] = stack;
					table.insert(stacks, stack);
				end

				table.insert(stack.firearmIndices, i);
			end
		end
	end

	for _, stack in ipairs(stacks) do
		local index = listedStacks[stack.key];

		if index == nil then
			index = #CF.ItmPresets[factionId] + 1;
			CF.ItmNames[factionId][index] = stack.preset.PresetName;
			CF.ItmPresets[factionId][index] = stack.preset.PresetName;
			CF.ItmModules[factionId][index] = PresetMan:GetDataModule(stack.preset.ModuleID).FileName;
			CF.ItmClasses[factionId][index] = stack.preset.ClassName;
			CF.ItmPrices[factionId][index] = stack.preset:GetGoldValue(0, 1, 1);
			CF.ItmDescriptions[factionId][index] = stack.preset.Description;
		elseif CF.ItmUnlockData[factionId][index] == 0 then
			-- Void Wanderers' autoloaded factions list a module's buyable stacks as rifles, and one can be chosen as a starting weapon; its cheapest gun starts instead.
			local cheapest = stack.firearmIndices[1];

			for _, firearmIndex in ipairs(stack.firearmIndices) do
				if CF.ItmPrices[factionId][firearmIndex] < CF.ItmPrices[factionId][cheapest] then
					cheapest = firearmIndex;
				end
			end

			CF.ItmUnlockData[factionId][cheapest] = 0;
		end

		local unlockData = math.huge;

		for _, firearmIndex in ipairs(stack.firearmIndices) do
			unlockData = math.min(unlockData, CF.ItmUnlockData[factionId][firearmIndex]);
		end

		CF.ItmUnlockData[factionId][index] = unlockData;
		CF.ItmTypes[factionId][index] = CF.WeaponTypes.TOOL;
		CF.ItmPowers[factionId][index] = 0;
	end
end
