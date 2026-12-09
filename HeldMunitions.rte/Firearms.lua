-- Runs as this module loads, so that it works alone under -module, then again from a hook in UserScenes.rte, which loads after every mod.
-- Each run brings the registry to what everything loaded by then asks for; a run with nothing new changes nothing.
do
	-- The engine writes UserScenes.rte with its Index.ini at the end of the first launch, which also makes Mods/; without it, this mod was installed into an instance that never finished that launch.
	if not LuaMan:FileExists("UserScenes.rte/Index.ini") then
		-- Nothing lets a script show a dialog, except that the engine shows the name it was asked to load a saved game by when there is no such game.
		-- No part of a path between slashes may be longer than 255 bytes, so each line starts a new part. Should the engine fail to make a path of it anyway, it is only printed to the console.
		local text = "\n\nHeld Munitions won't work in this launch\n/ Cortex Command hadn't finished its first launch when Held Munitions was installed.\n/ Restart the game.\n\n";
		ConsoleMan:PrintString("ERROR: " .. text);
		pcall(function() ActivityMan:LoadGame(text); end);
		return;
	end

	for _, fileName in ipairs({ "_HeldMunitionsHook.ini", "_HeldMunitionsHook.lua" }) do
		if not LuaMan:FileExists("UserScenes.rte/" .. fileName) then
			local template = LuaMan:FileOpen("HeldMunitions.rte/Hook/" .. fileName, "r");
			local hook = LuaMan:FileOpen("UserScenes.rte/" .. fileName, "w");

			while not LuaMan:FileEOF(template) do
				LuaMan:FileWriteLine(hook, LuaMan:FileReadLine(template));
			end

			LuaMan:FileClose(template);
			LuaMan:FileClose(hook);
		end
	end

	local function editablePreset(className, moduleAndPresetName)
		local moduleName, presetName = moduleAndPresetName:match("^(.-)/(.*)$");
		-- A preset its module lacks is looked for in every module, or in the official ones, so only one found in the module named is the one meant.
		local preset = PresetMan:GetPreset(className, presetName, moduleName);
		-- GetPreset gives a const Entity, which can't be edited; FindObjectByUniqueID gives the same preset as a nonconst.
		return preset and preset.ModuleName == moduleName and MovableMan:FindObjectByUniqueID(ToMovableObject(preset).UniqueID) or nil;
	end

	local function acceptFeedPattern(firearm, feedPattern)
		local accepted = firearm:StringValueExists("FeedPattern") and firearm:GetStringValue("FeedPattern") or "";

		if not (", " .. accepted .. ", "):find(", " .. feedPattern .. ", ", 1, true) then
			firearm:SetStringValue("FeedPattern", accepted == "" and feedPattern or accepted .. ", " .. feedPattern);
		end
	end

	-- A module gives data for presets it doesn't own in Support/HeldMunitions.lua, as Void Wanderers finds Support/VoidWanderers.lua; a value a preset already has is its owner's or an earlier module's, and is kept.
	for module in PresetMan.Modules do
		local dataPath = module.FileName .. "/Support/HeldMunitions.lua";

		if LuaMan:FileExists(dataPath) then
			local data = dofile(dataPath);

			if data.chamberings then
				-- A Round isn't a MovableObject, so it can't hold custom values or be found by FindObjectByUniqueID; it is marked by group, reached as nonconst through GetAllEntitiesOfGroup.
				for round in PresetMan:GetAllEntitiesOfGroup("All", "Round") do
					local chambering = data.chamberings[round:GetModuleAndPresetName()];
					local chambered = false;

					for group in round.Groups do
						chambered = chambered or group:find("^Chambering: ") ~= nil;
					end

					if chambering and not chambered then
						round:AddToGroup("Chambering: " .. chambering);
					end
				end
			end

			for moduleAndPresetName, feedPattern in pairs(data.feedPatterns or {}) do
				local magazine = editablePreset("Magazine", moduleAndPresetName);

				if magazine and not magazine:StringValueExists("FeedPattern") then
					magazine:SetStringValue("FeedPattern", feedPattern);
				end
			end

			for moduleAndPresetName, feedPatterns in pairs(data.acceptedFeedPatterns or {}) do
				local firearm = editablePreset("HDFirearm", moduleAndPresetName);

				for _, feedPattern in ipairs(firearm and feedPatterns or {}) do
					acceptFeedPattern(firearm, feedPattern);
				end
			end

			for moduleAndPresetName in pairs(data.singleLoaders or {}) do
				local firearm = editablePreset("HDFirearm", moduleAndPresetName);

				if firearm then
					firearm:AddToGroup("SingleLoads");
				end
			end
		end
	end

	for module in PresetMan.Modules do
		for entity in module.Presets do
			if entity.ClassName == "HDFirearm" and ToHDFirearm(entity).Magazine then
				local magazine = ToHDFirearm(entity).Magazine;
				-- The gun's own magazine was copied from its preset when the gun was read, before the pattern was set.
				local magazinePreset = PresetMan:GetPreset("Magazine", magazine.PresetName, magazine.ModuleName);

				if magazinePreset and ToMagazine(magazinePreset):StringValueExists("FeedPattern") then
					acceptFeedPattern(ToHDFirearm(MovableMan:FindObjectByUniqueID(ToHDFirearm(entity).UniqueID)), ToMagazine(magazinePreset):GetStringValue("FeedPattern"));
				end
			end
		end
	end

	local requireHeldMagazinePath = PresetMan:GetFullModulePath("HeldMunitions.rte/Scripts/RequireHeldMagazine.lua");
	local heldStackPath = PresetMan:GetFullModulePath("HeldMunitions.rte/Scripts/HeldStack.lua");
	local magazineStereotype = ToHeldDevice(MovableMan:FindObjectByUniqueID(ToHeldDevice(PresetMan:GetPreset("HeldDevice", "Held Magazine Stereotype", "HeldMunitions.rte")).UniqueID));
	local magazinesPerStack = magazineStereotype:GetNumberValue("MagazinesPerStack");
	local magazineLoadsPerRoundStack = magazineStereotype:GetNumberValue("MagazineLoadsPerRoundStack");
	local goldValuePerFirearmValue = magazineStereotype:GetNumberValue("GoldValuePerFirearmValue");
	local freeMagazines = magazineStereotype:GetNumberValue("FreeMagazines");
	magazineStereotype:RemoveNumberValue("MagazinesPerStack");
	magazineStereotype:RemoveNumberValue("MagazineLoadsPerRoundStack");
	magazineStereotype:RemoveNumberValue("GoldValuePerFirearmValue");
	magazineStereotype:RemoveNumberValue("FreeMagazines");

	-- Keyed by the qualified magazine, or "Chambering: " and the chambering; each lists its supplied stacks in load order.
	local suppliedStacks = {};

	for module in PresetMan.Modules do
		for entity in module.Presets do
			-- A stack made here is Stamped, or a copy of a supplied one carrying SuppliedBy, and is not itself supplied.
			if entity.ClassName == "HeldDevice" and not (entity:IsInGroup("Stamped") or ToHeldDevice(entity):StringValueExists("SuppliedBy")) then
				local stack = ToHeldDevice(entity);
				local represented = stack:StringValueExists("RepresentingMagazine") and stack:GetStringValue("RepresentingMagazine") or stack:StringValueExists("RepresentingChambering") and "Chambering: " .. stack:GetStringValue("RepresentingChambering");

				if represented then
					suppliedStacks[represented] = suppliedStacks[represented] or {};
					table.insert(suppliedStacks[represented], stack);
				end
			end
		end
	end

	local groups = {};
	local groupsByKey = {};
	local firstOfChambering = {};
	local buyableFirearms = {};

	for module in PresetMan.Modules do
		for entity in module.Presets do
			if entity.ClassName == "HDFirearm" and ToHDFirearm(entity).Buyable then
				table.insert(buyableFirearms, ToHDFirearm(entity));
			end
		end
	end

	for module in PresetMan.Modules do
		for entity in module.Presets do
			if entity.ClassName == "HDFirearm" then
				local firearm = ToHDFirearm(MovableMan:FindObjectByUniqueID(ToHDFirearm(entity).UniqueID));
				local magazine = firearm.Magazine;
				-- The engine finds the gun's next magazine by the name and module of the one it was read with.
				local magazinePreset = magazine and PresetMan:GetPreset("Magazine", magazine.PresetName, magazine.ModuleName);
				local armed = not firearm:IsInGroup("NoHeldMagazine") and firearm:IsInGroup("Weapons") and magazinePreset and magazine.RoundCount >= 0 and magazine.Capacity > 0;

				if armed and not firearm.Buyable then
					local feedPattern = ToMagazine(magazinePreset):StringValueExists("FeedPattern") and ToMagazine(magazinePreset):GetStringValue("FeedPattern");
					armed = false;

					for _, buyableFirearm in ipairs(buyableFirearms) do
						armed = armed or (feedPattern and buyableFirearm:StringValueExists("FeedPattern") and (", " .. buyableFirearm:GetStringValue("FeedPattern") .. ", "):find(", " .. feedPattern .. ", ", 1, true) ~= nil);
					end
				end

				local namedStack = armed and firearm:StringValueExists("HeldStack") and PresetMan:GetPreset("HeldDevice", firearm:GetStringValue("HeldStack"), module.FileName);

				-- A stack the gun names is kept, unless it was stamped and something supplied has come since.
				if namedStack and not namedStack:IsInGroup("Stamped") then
					table.insert(groups, { namedStack = ToHeldDevice(namedStack), firearms = { firearm } });
				elseif armed then
					local magazineName = magazinePreset:GetModuleAndPresetName();
					local chambering;

					if firearm:IsInGroup("SingleLoads") and magazine.NextRound then
						for group in magazine.NextRound.Groups do
							chambering = chambering or group:match("^Chambering: (.*)$");
						end
					end

					-- Hooked guns count too, so a later run stamps a held round from the same gun an earlier one did.
					if chambering and not firstOfChambering[chambering] then
						firstOfChambering[chambering] = { firearm = firearm, magazine = magazine };
					end

					local represented = chambering and "Chambering: " .. chambering or magazineName;
					local key = firearm.ModuleID .. "/" .. represented;
					local group = groupsByKey[key];

					if not group then
						local first = chambering and firstOfChambering[chambering] or { firearm = firearm, magazine = magazine };
						group = { moduleID = firearm.ModuleID, moduleName = module.FileName, represented = represented, magazineName = magazineName, chambering = chambering, firstFirearm = first.firearm, magazine = first.magazine, firearms = {}, firearmNames = {} };
						groupsByKey[key] = group;
						table.insert(groups, group);
					end

					table.insert(group.firearms, firearm);
					table.insert(group.firearmNames, firearm.PresetName);
				end
			end
		end
	end

	for _, group in ipairs(groups) do
		local supplied;

		-- The gun's own module comes first, then load order.
		for _, stack in ipairs(group.represented and suppliedStacks[group.represented] or {}) do
			if not supplied or (stack.ModuleID == group.moduleID and supplied.ModuleID ~= group.moduleID) then
				supplied = stack;
			end
		end

		local stack;

		if group.namedStack then
			stack = ToHeldDevice(MovableMan:FindObjectByUniqueID(group.namedStack.UniqueID));
		elseif supplied and supplied.ModuleID == group.moduleID then
			stack = ToHeldDevice(MovableMan:FindObjectByUniqueID(supplied.UniqueID));
		elseif supplied then
			local suppliedName = supplied:GetModuleAndPresetName();

			if not editablePreset("HeldDevice", group.moduleName .. "/" .. supplied.PresetName) then
				PresetMan:AddPreset(ToHeldDevice(MovableMan:FindObjectByUniqueID(supplied.UniqueID)), group.moduleID, false, "Same");
				local copy = editablePreset("HeldDevice", group.moduleName .. "/" .. supplied.PresetName);

				if copy then
					copy:SetStringValue("SuppliedBy", suppliedName);

					-- Copies in different modules merge.
					if not copy:StringValueExists("StackOf") then
						copy:SetStringValue("StackOf", suppliedName);
					end
				end
			end

			stack = editablePreset("HeldDevice", group.moduleName .. "/" .. supplied.PresetName);
			-- A preset of that name the gun's module had of its own is not a copy, and not what the gun means.
			stack = stack and stack:GetStringValue("SuppliedBy") == suppliedName and ToHeldDevice(stack) or nil;
		else
			for _, firearm in ipairs(group.firearms) do
				local stamped = firearm:StringValueExists("HeldStack") and editablePreset("HeldDevice", group.moduleName .. "/" .. firearm:GetStringValue("HeldStack"));
				stack = stamped and ToHeldDevice(stamped) or stack;
			end
		end

		if stack and not stack:IsInGroup("Stamped") then
			if not stack:HasScript(heldStackPath) then
				stack:AddScript(heldStackPath);
			end

			-- Only Tools are listed in the buy menu, and Void Wanderers lists no MissionCritical item, so a supplied stack is hidden until here.
			stack:AddToGroup("Tools");
			stack.MissionCritical = false;
		elseif not stack then
			local firearm = group.firstFirearm;
			local magazine = group.magazine;
			local perRound = group.chambering ~= nil or firearm:HasScript(PresetMan:GetFullModulePath("Base.rte/Devices/Shared/Scripts/ShotgunReload.lua"));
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
				stereotype = ToHeldDevice(MovableMan:FindObjectByUniqueID(ToHeldDevice(PresetMan:GetPreset("HeldDevice", fallbackName .. " Stereotype", "HeldMunitions.rte")).UniqueID));
				attachment = CreateAttachable(fallbackName, "HeldMunitions.rte");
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
			local stereotypeDescription = stereotype.Description;
			local stereotypeMass = stereotype.Mass;
			local stereotypeGoldValue = stereotype:GetGoldValue(0, 1, 1);

			-- No slash: a preset lookup by name takes everything before the first slash as a module name.
			if group.chambering then
				stereotype.PresetName = group.chambering .. " Rounds";
				stereotype.Description = "Ammunition for any " .. group.chambering .. " gun loaded one round at a time.";
				stereotype:SetStringValue("RepresentingChambering", group.chambering);
				stereotype:SetStringValue("StackOf", "HeldMunitions.rte/" .. stereotype.PresetName);
			else
				stereotype.PresetName = table.concat(group.firearmNames, ", ") .. (perRound and " Rounds" or " Magazines");
				stereotype.Description = "Ammunition for the " .. table.concat(group.firearmNames, ", ") .. ".";
				stereotype:SetStringValue("RepresentingMagazine", group.magazineName);
				-- Stacks of one magazine stamped in different modules merge, unless counted in different units.
				stereotype:SetStringValue("StackOf", (perRound and "Rounds of " or "") .. group.magazineName);
			end

			stereotype.Mass = massPerStack * stackSize;
			stereotype:SetGoldValue(goldValuePerFirearmValue * firearm:GetGoldValue(0, 1, 1));
			stereotype:SetNumberValue("StackRepresented", stackSize);
			stereotype:SetNumberValue("DropQuantity", perRound and magazine.Capacity or 1);
			stereotype:SetNumberValue("MassPerStack", massPerStack);
			stereotype:AddToGroup("Stamped");
			stereotype:AddToGroup("Tools");
			stereotype:AddAttachable(attachment);

			if PresetMan:AddPreset(stereotype, group.moduleID, false, "Same") then
				stack = ToHeldDevice(editablePreset("HeldDevice", group.moduleName .. "/" .. stereotype.PresetName));
			end

			-- A removed attachment that deletes itself is handed to MovableMan, which must not happen to one on a preset.
			attachment.DeleteWhenRemovedFromParent = false;
			stereotype:RemoveAttachable(attachment.UniqueID, false, false);
			stereotype:RemoveFromGroup("Tools");
			stereotype:RemoveFromGroup("Stamped");
			-- Left on a stereotype, these would mark the next stack stamped from it.
			stereotype:RemoveNumberValue("StackRepresented");
			stereotype:RemoveNumberValue("DropQuantity");
			stereotype:RemoveNumberValue("MassPerStack");
			stereotype:RemoveStringValue("RepresentingMagazine");
			stereotype:RemoveStringValue("RepresentingChambering");
			stereotype:RemoveStringValue("StackOf");
			stereotype:SetGoldValue(stereotypeGoldValue);
			stereotype.Mass = stereotypeMass;
			stereotype.Description = stereotypeDescription;
			stereotype.PresetName = stereotypeName;
		end

		for _, firearm in ipairs(stack and group.firearms or {}) do
			if firearm:StringValueExists("HeldStack") and firearm:GetStringValue("HeldStack") ~= stack.PresetName then
				-- Only a stamped stack is replaced. It stays registered, so saves holding it still load, but is hidden as a supplied stack is.
				local replaced = editablePreset("HeldDevice", group.moduleName .. "/" .. firearm:GetStringValue("HeldStack"));

				if replaced then
					replaced:RemoveFromGroup("Tools");
					replaced.MissionCritical = true;
				end
			end

			firearm:SetStringValue("HeldStack", stack.PresetName);

			if not firearm:NumberValueExists("FreeMagazines") then
				firearm:SetNumberValue("FreeMagazines", freeMagazines);
			end

			if not firearm:HasScript(requireHeldMagazinePath) then
				firearm:AddScript(requireHeldMagazinePath);
			end
		end
	end

	magazineStereotype:SetNumberValue("MagazinesPerStack", magazinesPerStack);
	magazineStereotype:SetNumberValue("MagazineLoadsPerRoundStack", magazineLoadsPerRoundStack);
	magazineStereotype:SetNumberValue("GoldValuePerFirearmValue", goldValuePerFirearmValue);
	magazineStereotype:SetNumberValue("FreeMagazines", freeMagazines);

	local heldBandolierPath = PresetMan:GetFullModulePath("HeldMunitions.rte/Scripts/HeldBandolier.lua");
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
