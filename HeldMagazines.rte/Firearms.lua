-- Runs as this module loads, then again from a hook in UserScenes.rte, which loads after every mod. Each run skips what an earlier one did.
do
	-- The engine creates UserScenes.rte and its Index.ini only after all mods load; a folder made here first would stop it writing the Index.ini.
	if LuaMan:FileExists("UserScenes.rte/Index.ini") then
		for _, fileName in ipairs({ "_HeldMagazinesHook.ini", "_HeldMagazinesHook.lua" }) do
			if not LuaMan:FileExists("UserScenes.rte/" .. fileName) then
				local template = LuaMan:FileOpen("HeldMagazines.rte/Hook/" .. fileName, "r");
				local hook = LuaMan:FileOpen("UserScenes.rte/" .. fileName, "w");

				while not LuaMan:FileEOF(template) do
					LuaMan:FileWriteLine(hook, LuaMan:FileReadLine(template));
				end

				LuaMan:FileClose(template);
				LuaMan:FileClose(hook);
			end
		end
	end

	local assignment = dofile("HeldMagazines.rte/Chambering.lua");

	-- A Round isn't a MovableObject, so it can't hold custom values or be found by FindObjectByUniqueID; it is marked by group, reached as nonconst through GetAllEntitiesOfGroup.
	for round in PresetMan:GetAllEntitiesOfGroup("All", "Round") do
		local chambering = assignment.chamberings[round:GetModuleAndPresetName()];

		if chambering then
			round:AddToGroup("Chambering: " .. chambering);
		end
	end

	for moduleAndPresetName, feedPattern in pairs(assignment.feedPatterns) do
		local moduleName, presetName = moduleAndPresetName:match("^(.-)/(.*)$");
		local magazine = ToMagazine(MovableMan:FindObjectByUniqueID(ToMagazine(PresetMan:GetPreset("Magazine", presetName, moduleName)).UniqueID));
		magazine:SetStringValue("FeedPattern", feedPattern);
	end

	for module in PresetMan.Modules do
		for entity in module.Presets do
			if entity.ClassName == "HDFirearm" and ToHDFirearm(entity).Magazine then
				local magazine = ToHDFirearm(entity).Magazine;
				-- The gun's own magazine was copied from its preset when the gun was read, before the pattern was set.
				local magazinePreset = PresetMan:GetPreset("Magazine", magazine.PresetName, magazine.ModuleName);

				if magazinePreset and ToMagazine(magazinePreset):StringValueExists("FeedPattern") then
					local firearm = ToHDFirearm(MovableMan:FindObjectByUniqueID(ToHDFirearm(entity).UniqueID));
					firearm:SetNumberValue("FeedPattern: " .. ToMagazine(magazinePreset):GetStringValue("FeedPattern"), 1);
				end
			end
		end
	end

	for moduleAndPresetName, feedPatterns in pairs(assignment.acceptedFeedPatterns) do
		local moduleName, presetName = moduleAndPresetName:match("^(.-)/(.*)$");
		local firearm = ToHDFirearm(MovableMan:FindObjectByUniqueID(ToHDFirearm(PresetMan:GetPreset("HDFirearm", presetName, moduleName)).UniqueID));

		for _, feedPattern in ipairs(feedPatterns) do
			firearm:SetNumberValue("FeedPattern: " .. feedPattern, 1);
		end
	end

	for moduleAndPresetName in pairs(assignment.singleLoaders) do
		local moduleName, presetName = moduleAndPresetName:match("^(.-)/(.*)$");
		local firearm = ToHDFirearm(MovableMan:FindObjectByUniqueID(ToHDFirearm(PresetMan:GetPreset("HDFirearm", presetName, moduleName)).UniqueID));
		firearm:SetNumberValue("SingleLoads", 1);
	end

	local requireHeldMagazinePath = PresetMan:GetFullModulePath("HeldMagazines.rte/Scripts/RequireHeldMagazine.lua");
	-- GetPreset gives a const Entity, which can't be edited; FindObjectByUniqueID gives the same preset as a nonconst.
	local magazineStereotype = ToHeldDevice(MovableMan:FindObjectByUniqueID(ToHeldDevice(PresetMan:GetPreset("HeldDevice", "Held Magazine Stereotype", "HeldMagazines.rte")).UniqueID));
	local magazinesPerStack = magazineStereotype:GetNumberValue("MagazinesPerStack");
	local magazineLoadsPerRoundStack = magazineStereotype:GetNumberValue("MagazineLoadsPerRoundStack");
	local goldValuePerFirearmValue = magazineStereotype:GetNumberValue("GoldValuePerFirearmValue");
	local freeMagazines = magazineStereotype:GetNumberValue("FreeMagazines");
	magazineStereotype:RemoveNumberValue("MagazinesPerStack");
	magazineStereotype:RemoveNumberValue("MagazineLoadsPerRoundStack");
	magazineStereotype:RemoveNumberValue("GoldValuePerFirearmValue");
	magazineStereotype:RemoveNumberValue("FreeMagazines");

	local handMadeStacks = {};
	local handMadeHeldRounds = {};

	for entity in PresetMan:GetDataModule(PresetMan:GetModuleID("HeldMagazines.rte")).Presets do
		if entity.ClassName == "HeldDevice" and ToHeldDevice(entity):StringValueExists("RepresentingMagazine") then
			local handMadeStack = ToHeldDevice(MovableMan:FindObjectByUniqueID(ToHeldDevice(entity).UniqueID));
			handMadeStacks[handMadeStack:GetStringValue("RepresentingMagazine")] = handMadeStack;
		elseif entity.ClassName == "HeldDevice" and ToHeldDevice(entity):StringValueExists("RepresentingChambering") then
			local handMadeHeldRound = ToHeldDevice(MovableMan:FindObjectByUniqueID(ToHeldDevice(entity).UniqueID));
			handMadeHeldRounds[handMadeHeldRound:GetStringValue("RepresentingChambering")] = handMadeHeldRound;
		end
	end

	local stacksToHook = {};
	local stacks = {};
	local stacksByKey = {};
	local firstOfChambering = {};

	for module in PresetMan.Modules do
		for entity in module.Presets do
			if entity.ClassName == "HDFirearm" then
				local firearm = ToHDFirearm(MovableMan:FindObjectByUniqueID(ToHDFirearm(entity).UniqueID));
				local magazine = firearm.Magazine;

				if not firearm:HasScript(requireHeldMagazinePath) and firearm.Buyable and firearm:IsInGroup("Weapons") and magazine and magazine.RoundCount >= 0 and magazine.Capacity > 0 then
					local magazineName = firearm:GetNextMagazineName();
					local chambering;

					if firearm:NumberValueExists("SingleLoads") and magazine.NextRound then
						for group in magazine.NextRound.Groups do
							chambering = chambering or group:match("^Chambering: (.*)$");
						end
					end

					local key = firearm.ModuleID .. "/" .. (chambering and "Chambering: " .. chambering or magazineName);
					local stack = stacksByKey[key];

					if chambering and not firstOfChambering[chambering] then
						firstOfChambering[chambering] = { firearm = firearm, magazine = magazine };
					end

					if not stack then
						local first = chambering and firstOfChambering[chambering] or { firearm = firearm, magazine = magazine };
						stack = { moduleID = firearm.ModuleID, magazineName = magazineName, chambering = chambering, firstFirearm = first.firearm, magazine = first.magazine, handMadeStack = chambering and handMadeHeldRounds[chambering] or handMadeStacks[magazineName], firearms = {}, firearmNames = {} };
						stacksByKey[key] = stack;
						table.insert(stacks, stack);
					end

					table.insert(stack.firearms, firearm);
					table.insert(stack.firearmNames, firearm.PresetName);
				end
			end
		end
	end

	for _, stack in ipairs(stacks) do
		if stack.handMadeStack then
			if stack.chambering then
				stack.handMadeStack:SetStringValue("StackOf", "HeldMagazines.rte/" .. stack.handMadeStack.PresetName);
			end

			if PresetMan:AddPreset(stack.handMadeStack, stack.moduleID, false, "Same") then
				stack.presetName = stack.handMadeStack.PresetName;
				table.insert(stacksToHook, stack);
			end
		else
			local firearm = stack.firstFirearm;
			local magazine = stack.magazine;
			local perRound = stack.chambering ~= nil or firearm:HasScript(PresetMan:GetFullModulePath("Base.rte/Devices/Shared/Scripts/ShotgunReload.lua"));
			local spriteless = magazine:GetSpriteWidth() <= 3 and magazine:GetSpriteHeight() <= 3;
			local fallbackName;

			if perRound or (spriteless and firearm:IsInGroup("Weapons - CQB")) then
				fallbackName = "Held Shells";
			elseif spriteless and firearm:IsInGroup("Weapons - Explosive") then
				fallbackName = "Held Rockets";
			elseif spriteless then
				fallbackName = "Held Generic Magazine";
			end

			local stereotype = magazineStereotype;
			local attachment;

			if fallbackName then
				stereotype = ToHeldDevice(MovableMan:FindObjectByUniqueID(ToHeldDevice(PresetMan:GetPreset("HeldDevice", fallbackName .. " Stereotype", "HeldMagazines.rte")).UniqueID));
				attachment = CreateAttachable(fallbackName, "HeldMagazines.rte");
			else
				attachment = CreateMagazine(magazine.PresetName, magazine.ModuleName);
				attachment:EnableOrDisableAllScripts(false);
				attachment.Mass = 0;
			end

			attachment.ParentOffset = Vector();
			attachment.JointOffset = Vector();
			attachment.CollidesWithTerrainWhileAttached = true;
			attachment.DeleteWhenRemovedFromParent = true;

			local stackSize = perRound and magazine.Capacity * magazineLoadsPerRoundStack or magazinesPerStack;
			local massPerStack = perRound and magazine.Mass / magazine.Capacity or magazine.Mass;
			local stereotypeName = stereotype.PresetName;

			-- No slash: a preset lookup by name takes everything before the first slash as a module name.
			if stack.chambering then
				stereotype.PresetName = stack.chambering .. " Rounds";
				stereotype.Description = "Ammunition for any " .. stack.chambering .. " gun loaded one round at a time.";
				stereotype:SetStringValue("RepresentingChambering", stack.chambering);
				stereotype:SetStringValue("StackOf", "HeldMagazines.rte/" .. stereotype.PresetName);
			else
				stereotype.PresetName = table.concat(stack.firearmNames, ", ") .. (perRound and " Rounds" or " Magazines");
				stereotype.Description = "Ammunition for the " .. table.concat(stack.firearmNames, ", ") .. ".";
				stereotype:SetStringValue("RepresentingMagazine", stack.magazineName);
			end

			stereotype.Mass = massPerStack * stackSize;
			stereotype:SetGoldValue(goldValuePerFirearmValue * firearm:GetGoldValue(0, 1, 1));
			stereotype:SetNumberValue("StackRepresented", stackSize);
			stereotype:SetNumberValue("DropQuantity", perRound and magazine.Capacity or 1);
			stereotype:SetNumberValue("MassPerStack", massPerStack);
			stereotype:AddToGroup("Tools");
			stereotype:AddAttachable(attachment);

			if PresetMan:AddPreset(stereotype, stack.moduleID, false, "Same") then
				stack.presetName = stereotype.PresetName;
				table.insert(stacksToHook, stack);
			end

			-- A removed attachment that deletes itself is handed to MovableMan, which must not happen to one on a preset.
			attachment.DeleteWhenRemovedFromParent = false;
			stereotype:RemoveAttachable(attachment.UniqueID, false, false);
			stereotype:RemoveFromGroup("Tools");
			-- Left on a stereotype, these would mark the next stack stamped from it, or make it a hand-made stack on the next run.
			stereotype:RemoveStringValue("RepresentingMagazine");
			stereotype:RemoveStringValue("RepresentingChambering");
			stereotype:RemoveStringValue("StackOf");
			stereotype.PresetName = stereotypeName;
		end
	end

	magazineStereotype:SetNumberValue("MagazinesPerStack", magazinesPerStack);
	magazineStereotype:SetNumberValue("MagazineLoadsPerRoundStack", magazineLoadsPerRoundStack);
	magazineStereotype:SetNumberValue("GoldValuePerFirearmValue", goldValuePerFirearmValue);
	magazineStereotype:SetNumberValue("FreeMagazines", freeMagazines);

	for _, stack in ipairs(stacksToHook) do
		for _, firearm in ipairs(stack.firearms) do
			firearm:SetStringValue("HeldStack", stack.presetName);
			firearm:SetNumberValue("FreeMagazines", freeMagazines);
			firearm:AddScript(requireHeldMagazinePath);
		end
	end

	local heldStackPath = PresetMan:GetFullModulePath("HeldMagazines.rte/Scripts/HeldStack.lua");
	local heldBandolierPath = PresetMan:GetFullModulePath("HeldMagazines.rte/Scripts/HeldBandolier.lua");
	local grenadeBandolierPath = PresetMan:GetFullModulePath("Base.rte/Devices/Shared/Scripts/GrenadeBandolier.lua");

	for module in PresetMan.Modules do
		for entity in module.Presets do
			if entity.ClassName == "TDExplosive" or entity.ClassName == "ThrownDevice" then
				local bandolier = ToThrownDevice(MovableMan:FindObjectByUniqueID(ToThrownDevice(entity).UniqueID));
				local grenadeCount = bandolier:NumberValueExists("GrenadeCount") and bandolier:GetNumberValue("GrenadeCount") or 3;

				-- A GrenadeCount of -1 is an infinite bandolier, which a stack can't represent.
				if not bandolier:HasScript(heldStackPath) and bandolier:HasScript(grenadeBandolierPath) and grenadeCount > 0 then
					local grenadeName = bandolier:StringValueExists("GrenadeName") and bandolier:GetStringValue("GrenadeName") or "Frag Grenade";
					local grenadeTech = bandolier:StringValueExists("GrenadeTech") and bandolier:GetStringValue("GrenadeTech") or "Base.rte";
					local grenadeClass = bandolier:NumberValueExists("GrenadeIsThrownDevice") and "ThrownDevice" or "TDExplosive";
					local grenadePreset = PresetMan:GetPreset(grenadeClass, grenadeName, grenadeTech);

					if grenadePreset then
						local grenade = ToThrownDevice(MovableMan:FindObjectByUniqueID(ToThrownDevice(grenadePreset).UniqueID));
						local massPerStack = bandolier:NumberValueExists("GrenadeMass") and bandolier:GetNumberValue("GrenadeMass") or grenade.Mass;

						if not grenade:HasScript(heldStackPath) then
							grenade:AddScript(heldStackPath);
						end

						bandolier:DisableScript(grenadeBandolierPath);
						bandolier.Mass = massPerStack * grenadeCount;
						bandolier:SetNumberValue("StackRepresented", grenadeCount);
						bandolier:SetNumberValue("MassPerStack", massPerStack);
						bandolier:SetStringValue("StackOf", grenade:GetModuleAndPresetName());
						bandolier:AddScript(heldStackPath);
						bandolier:AddScript(heldBandolierPath);
					end
				end
			end
		end
	end
end
