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

		-- A Round isn't a MovableObject, so it can't be found by FindObjectByUniqueID; it is reached as nonconst through GetAllEntitiesOfGroup.
		if className == "Round" then
			local moduleID = PresetMan:GetModuleID(moduleName);

			if moduleID < 0 then
				return nil;
			end

			for round in PresetMan:GetAllEntitiesOfGroup("All", "Round", moduleID) do
				if round.PresetName == presetName then
					return round;
				end
			end

			return nil;
		end

		-- A preset its module lacks is looked for in every module, or in the official ones, so only one found in the module named is the one meant.
		local preset = PresetMan:GetPreset(className, presetName, moduleName);
		-- GetPreset gives a const Entity, which can't be edited; FindObjectByUniqueID gives the same preset as a nonconst.
		return preset and preset.ModuleName == moduleName and MovableMan:FindObjectByUniqueID(ToMovableObject(preset).UniqueID) or nil;
	end

	-- AddPreset sets the module of the preset given to the module it adds a copy to, and Lua can't set a module back, so a preset is never itself added to another module.
	-- It is added to its own module again under another name, which moves nothing, and that working copy is changed and added in its place; the next add remakes it from the preset.
	local function addCopy(className, preset, moduleID, change)
		local presetName = preset.PresetName;
		local workingName = presetName .. " (working copy)";
		preset.PresetName = workingName;
		PresetMan:AddPreset(preset, preset.ModuleID, true, "Same");
		preset.PresetName = presetName;
		local copy = editablePreset(className, preset.ModuleName .. "/" .. workingName);
		copy.PresetName = presetName;
		change(copy);
		local added = PresetMan:AddPreset(copy, moduleID, false, "Same") and editablePreset(className, PresetMan:GetDataModule(moduleID).FileName .. "/" .. copy.PresetName);
		copy.PresetName = workingName;
		-- Kept out of every search, and hidden as a supplied stack is.
		copy:AddToGroup("WorkingCopy");

		if className ~= "Round" then
			copy:RemoveFromGroup("Tools");
			copy.MissionCritical = true;
		end

		return added;
	end

	-- A chambered round without a Load group is its chambering's standard load, named as the chambering.
	local function loadOf(round)
		local chambering;
		local load;

		for group in round.Groups do
			chambering = chambering or group:match("^Chambering: (.*)$");
			load = load or group:match("^Load: (.*)$");
		end

		return chambering and (load or chambering), chambering;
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

			if data.chamberings or data.loads or data.tailoredRounds then
				-- A Round isn't a MovableObject, so it can't hold custom values or be found by FindObjectByUniqueID; it is marked by group, reached as nonconst through GetAllEntitiesOfGroup.
				for round in PresetMan:GetAllEntitiesOfGroup("All", "Round") do
					local chambering = data.chamberings and data.chamberings[round:GetModuleAndPresetName()];
					local load = data.loads and data.loads[round:GetModuleAndPresetName()];
					local firearmName = data.tailoredRounds and data.tailoredRounds[round:GetModuleAndPresetName()];
					local chambered = false;
					local loaded = false;
					local tailored = false;

					for group in round.Groups do
						chambered = chambered or group:find("^Chambering: ") ~= nil;
						loaded = loaded or group:find("^Load: ") ~= nil;
						tailored = tailored or group:find("^ForFirearm: ") ~= nil;
					end

					if chambering and not chambered then
						round:AddToGroup("Chambering: " .. chambering);
					end

					if load and not loaded then
						round:AddToGroup("Load: " .. load);
					end

					if firearmName and not tailored then
						round:AddToGroup("ForFirearm: " .. firearmName);
					end
				end
			end

			for moduleAndPresetName, firearmName in pairs(data.tailoredMagazines or {}) do
				local magazine = editablePreset("Magazine", moduleAndPresetName);

				if magazine and not magazine:StringValueExists("ForFirearm") then
					magazine:SetStringValue("ForFirearm", firearmName);
				end
			end

			-- A gun's own script choosing its magazine, from its pie menu say, is replaced with one that leaves that to us. Clones keep a script disabled.
			for moduleAndPresetName, replacements in pairs(data.replacedScripts or {}) do
				local firearm = editablePreset("HDFirearm", moduleAndPresetName);

				for scriptPath, replacementPath in pairs(firearm and replacements or {}) do
					scriptPath = PresetMan:GetFullModulePath(scriptPath);
					replacementPath = PresetMan:GetFullModulePath(replacementPath);

					if firearm:HasScript(scriptPath) and not firearm:HasScript(replacementPath) then
						firearm:DisableScript(scriptPath);
						firearm:AddScript(replacementPath);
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

	local homeModuleOfLoad = {};
	-- Only loads other than their chambering's standard one, which exist because something supplied them.
	local chamberingOfSuppliedLoad = {};
	local chamberingOfLoad = {};
	local loadsOfChambering = {};
	-- What a gun fires of a load it has no round of its own for: a round tailored to it, else the load's first in load order.
	local firstRoundOfLoad = {};
	local tailoredRounds = {};

	for round in PresetMan:GetAllEntitiesOfGroup("All", "Round") do
		local load, chambering;

		if not (round:IsInGroup("WorkingCopy") or round:IsInGroup("RetypeSource")) then
			load, chambering = loadOf(round);
		end

		local tailored = false;

		if load then
			for group in round.Groups do
				local firearmName = group:match("^ForFirearm: (.*)$");

				if firearmName then
					tailored = true;
					tailoredRounds[firearmName] = tailoredRounds[firearmName] or {};
					tailoredRounds[firearmName][load] = tailoredRounds[firearmName][load] or round:GetModuleAndPresetName();
				end
			end
		end

		if load and not tailored and (not firstRoundOfLoad[load] or round.ModuleID < PresetMan:GetModuleID(firstRoundOfLoad[load]:match("^(.-)/"))) then
			firstRoundOfLoad[load] = round:GetModuleAndPresetName();
		end

		if load and (not homeModuleOfLoad[load] or round.ModuleID < homeModuleOfLoad[load]) then
			homeModuleOfLoad[load] = round.ModuleID;
		end

		if load and load ~= chambering then
			chamberingOfSuppliedLoad[load] = chambering;
		end

		if load and not chamberingOfLoad[load] then
			chamberingOfLoad[load] = chambering;
			loadsOfChambering[chambering] = loadsOfChambering[chambering] or {};
			table.insert(loadsOfChambering[chambering], load);
		end
	end

	local loadOfMagazine = {};

	-- Ours, rewritten every run: what a magazine's round is, read by guns at runtime without reading groups.
	for module in PresetMan.Modules do
		for entity in module.Presets do
			local load = entity.ClassName == "Magazine" and ToMagazine(entity).NextRound and loadOf(ToMagazine(entity).NextRound);

			if load then
				ToMagazine(MovableMan:FindObjectByUniqueID(ToMagazine(entity).UniqueID)):SetStringValue("Load", load);
				loadOfMagazine[ToMagazine(entity):GetModuleAndPresetName()] = load;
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

	-- Keyed by the qualified magazine, or "Load: " and the load; each lists its supplied stacks in load order.
	local suppliedStacks = {};
	-- A stack is any held device but a gun, and a preset is found only by its exact class; keyed by the qualified stack.
	local stackClasses = {};

	for module in PresetMan.Modules do
		for entity in module.Presets do
			if IsHeldDevice(entity) and not IsHDFirearm(entity) then
				local stack = ToHeldDevice(entity);
				stackClasses[stack:GetModuleAndPresetName()] = stack.ClassName;

				-- A stack made here is Stamped, a copy of a supplied one carrying SuppliedBy, or a WorkingCopy, and is not itself supplied.
				if not (stack:IsInGroup("Stamped") or stack:IsInGroup("WorkingCopy") or stack:StringValueExists("SuppliedBy")) then
					local load = stack:StringValueExists("RepresentingLoad") and stack:GetStringValue("RepresentingLoad") or stack:StringValueExists("RepresentingChambering") and stack:GetStringValue("RepresentingChambering");
					local represented = stack:StringValueExists("RepresentingMagazine") and stack:GetStringValue("RepresentingMagazine") or load and "Load: " .. load;

					if represented then
						suppliedStacks[represented] = suppliedStacks[represented] or {};
						table.insert(suppliedStacks[represented], stack);
					end
				end
			end
		end
	end

	local groups = {};
	local groupsByKey = {};
	local hookedFirearms = {};
	local firstOfLoad = {};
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

				-- An unqualified HeldStack names a stack in the gun's module.
				if firearm:StringValueExists("HeldStack") and not firearm:GetStringValue("HeldStack"):find("/") then
					firearm:SetStringValue("HeldStack", module.FileName .. "/" .. firearm:GetStringValue("HeldStack"));
				end

				local heldStack = firearm:GetStringValue("HeldStack");
				local namedStack = armed and stackClasses[heldStack] and editablePreset(stackClasses[heldStack], heldStack);

				-- A stack the gun names is kept, unless it was stamped and something supplied has come since.
				if namedStack and not namedStack:IsInGroup("Stamped") then
					table.insert(groups, { namedStack = ToHeldDevice(namedStack), firearms = { firearm } });
				elseif armed then
					local magazineName = magazinePreset:GetModuleAndPresetName();
					local load, chambering;

					if firearm:IsInGroup("SingleLoads") and magazine.NextRound then
						load, chambering = loadOf(magazine.NextRound);
					end

					-- Hooked guns count too, so a later run stamps a held round from the same gun an earlier one did.
					if load and not firstOfLoad[load] then
						firstOfLoad[load] = { firearm = firearm, magazine = magazine };
					end

					local perRound = load ~= nil or firearm:HasScript(PresetMan:GetFullModulePath("Base.rte/Devices/Shared/Scripts/ShotgunReload.lua"));
					local represented = load and "Load: " .. load or magazineName;
					-- A magazine's stack is counted in rounds for a gun reloading round by round, so guns reloading it differently get different stacks.
					local key = (load == nil and perRound and "Rounds of " or "") .. represented;
					local group = groupsByKey[key];

					if not group then
						local first = load and firstOfLoad[load] or { firearm = firearm, magazine = magazine };
						-- A round that isn't a registered preset has no home module of its own, so its load's is the magazine's.
						local moduleID = load and homeModuleOfLoad[load] or magazinePreset.ModuleID;
						group = { moduleID = moduleID, moduleName = PresetMan:GetDataModule(moduleID).FileName, represented = represented, magazineName = magazineName, load = load, chambering = chambering, perRound = perRound, firstFirearm = first.firearm, magazine = first.magazine, firearms = {}, firearmNames = {} };
						groupsByKey[key] = group;
						table.insert(groups, group);
					end

					table.insert(group.firearms, firearm);
					table.insert(group.firearmNames, firearm.PresetName);
				end
			end
		end
	end

	-- The supplied stack for what a stack represents, kept in its home module: one supplied there, else a copy of the first supplied in load order.
	local function homeSuppliedStack(represented, moduleID)
		local supplied;

		for _, stack in ipairs(suppliedStacks[represented] or {}) do
			if not supplied or (stack.ModuleID == moduleID and supplied.ModuleID ~= moduleID) then
				supplied = stack;
			end
		end

		if not supplied then
			return nil;
		elseif supplied.ModuleID == moduleID then
			return ToHeldDevice(MovableMan:FindObjectByUniqueID(supplied.UniqueID));
		end

		local moduleName = PresetMan:GetDataModule(moduleID).FileName;
		local suppliedName = supplied:GetModuleAndPresetName();

		if not editablePreset(supplied.ClassName, moduleName .. "/" .. supplied.PresetName) then
			addCopy(supplied.ClassName, ToHeldDevice(MovableMan:FindObjectByUniqueID(supplied.UniqueID)), moduleID, function(copy)
				copy:SetStringValue("SuppliedBy", suppliedName);

				-- Copies in different modules merge.
				if not copy:StringValueExists("StackOf") then
					copy:SetStringValue("StackOf", suppliedName);
				end
			end);
		end

		local stack = editablePreset(supplied.ClassName, moduleName .. "/" .. supplied.PresetName);
		-- A preset of that name the home module had of its own is not a copy, and not what is meant.
		return stack and stack:GetStringValue("SuppliedBy") == suppliedName and ToHeldDevice(stack) or nil;
	end

	local function adopt(stack)
		if not stack:HasScript(heldStackPath) then
			stack:AddScript(heldStackPath);
		end

		-- Only Tools are listed in the buy menu, and Void Wanderers lists no MissionCritical item, so a supplied stack is hidden until here.
		stack:AddToGroup("Tools");
		stack.MissionCritical = false;
	end

	local adoptedStacks = {};
	local representedByGroup = {};

	for _, group in ipairs(groups) do
		local stack;

		if group.namedStack then
			stack = ToHeldDevice(MovableMan:FindObjectByUniqueID(group.namedStack.UniqueID));
		else
			representedByGroup[group.represented] = true;
			stack = homeSuppliedStack(group.represented, group.moduleID);

			for _, firearm in ipairs(not stack and group.firearms or {}) do
				local heldStack = firearm:GetStringValue("HeldStack");
				local stamped = stackClasses[heldStack] and editablePreset(stackClasses[heldStack], heldStack);
				stack = stamped and ToHeldDevice(stamped) or stack;
			end
		end

		if stack and not stack:IsInGroup("Stamped") then
			adopt(stack);
			table.insert(adoptedStacks, stack);
		elseif not stack then
			local firearm = group.firstFirearm;
			local magazine = group.magazine;
			local perRound = group.perRound;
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

			stack = addCopy("HeldDevice", stereotype, group.moduleID, function(copy)
				copy = ToHeldDevice(copy);

				-- No slash: a preset lookup by name takes everything before the first slash as a module name.
				if group.load then
					copy.PresetName = group.load .. " Rounds";
					copy.Description = (group.load == group.chambering and "Ammunition" or group.load .. " ammunition") .. " for any " .. group.chambering .. " gun loaded one round at a time.";
					copy:SetStringValue("RepresentingLoad", group.load);
				else
					copy.PresetName = table.concat(group.firearmNames, ", ") .. (perRound and " Rounds" or " Magazines");
					copy.Description = "Ammunition for the " .. table.concat(group.firearmNames, ", ") .. ".";
					copy:SetStringValue("RepresentingMagazine", group.magazineName);
					-- Stacks of one magazine merge, whoever made them, unless counted in different units.
					copy:SetStringValue("StackOf", (perRound and "Rounds of " or "") .. group.magazineName);
				end

				copy:RemoveNumberValue("MagazinesPerStack");
				copy:RemoveNumberValue("MagazineLoadsPerRoundStack");
				copy:RemoveNumberValue("GoldValuePerFirearmValue");
				copy:RemoveNumberValue("FreeMagazines");
				copy.Mass = massPerStack * stackSize;
				copy:SetGoldValue(goldValuePerFirearmValue * firearm:GetGoldValue(0, 1, 1));
				copy:SetNumberValue("StackRepresented", stackSize);
				copy:SetNumberValue("DropQuantity", perRound and magazine.Capacity or 1);
				copy:SetNumberValue("MassPerStack", massPerStack);
				copy:AddToGroup("Stamped");
				copy:AddToGroup("Tools");
				copy:AddAttachable(attachment);
			end);
			stack = stack and ToHeldDevice(stack);
		end

		for _, firearm in ipairs(stack and group.firearms or {}) do
			local heldStack = firearm:GetStringValue("HeldStack");

			if stackClasses[heldStack] and heldStack ~= stack:GetModuleAndPresetName() then
				-- Only a stamped stack is replaced. It stays registered, so saves holding it still load, but is hidden as a supplied stack is.
				local replaced = editablePreset(stackClasses[heldStack], heldStack);

				if replaced then
					replaced:RemoveFromGroup("Tools");
					replaced.MissionCritical = true;
				end
			end

			firearm:SetStringValue("HeldStack", stack:GetModuleAndPresetName());
			firearm:SetStringValue("HeldStackClass", stack.ClassName);

			if not firearm:NumberValueExists("FreeMagazines") then
				firearm:SetNumberValue("FreeMagazines", freeMagazines);
			end

			if not firearm:HasScript(requireHeldMagazinePath) then
				firearm:AddScript(requireHeldMagazinePath);
			end

			table.insert(hookedFirearms, { firearm = firearm, stack = stack });
		end
	end

	-- A stack supplied for another load or magazine than any gun's own, its home module being the load's or the magazine's.
	for represented, stacks in pairs(suppliedStacks) do
		if not representedByGroup[represented] then
			local load = represented:match("^Load: (.*)$");
			local magazine = not load and editablePreset("Magazine", represented);
			local moduleID = load and (homeModuleOfLoad[load] or stacks[1].ModuleID) or magazine and magazine.ModuleID;
			local stack = moduleID and homeSuppliedStack(represented, moduleID);

			if stack then
				adopt(stack);
				table.insert(adoptedStacks, stack);
			end
		end
	end

	-- A magazine is held as its HeldAs, else as the stack representing it, keyed by its StackOf or its own name as stacks merge.
	local keyOfMagazine = {};

	local representingStacks = {};

	for _, stack in ipairs(adoptedStacks) do
		table.insert(representingStacks, stack);
	end

	for _, hooked in ipairs(hookedFirearms) do
		table.insert(representingStacks, hooked.stack);
	end

	for _, stack in ipairs(representingStacks) do
		if stack:StringValueExists("RepresentingMagazine") then
			keyOfMagazine[stack:GetStringValue("RepresentingMagazine")] = stack:StringValueExists("StackOf") and stack:GetStringValue("StackOf") or stack:GetModuleAndPresetName();
		end
	end

	-- Each in load order.
	local magazinesOfKey = {};
	local tailoredMagazines = {};

	for module in PresetMan.Modules do
		for entity in module.Presets do
			if entity.ClassName == "Magazine" then
				local magazine = ToMagazine(entity);
				local magazineName = magazine:GetModuleAndPresetName();
				local key = magazine:StringValueExists("HeldAs") and magazine:GetStringValue("HeldAs") or keyOfMagazine[magazineName];

				if magazine:StringValueExists("ForFirearm") then
					local firearmName = magazine:GetStringValue("ForFirearm");
					tailoredMagazines[firearmName] = tailoredMagazines[firearmName] or {};
					table.insert(tailoredMagazines[firearmName], { name = magazineName, key = magazine:StringValueExists("HeldAs") and key, load = magazine:StringValueExists("Load") and magazine:GetStringValue("Load") });
				elseif key then
					magazinesOfKey[key] = magazinesOfKey[key] or {};
					table.insert(magazinesOfKey[key], { name = magazineName, feedPattern = magazine:StringValueExists("FeedPattern") and magazine:GetStringValue("FeedPattern") });
				end
			end
		end
	end

	-- Ours, rewritten every run: the magazine a gun loads for each stack it can take, Load: <load> for a held round and Magazine: <key> for a held magazine stack.
	-- Later rules overwrite earlier ones, so they are set from the least preferred up.
	-- Reported only by the run from the hook, which sees every module.
	local reporting = PresetMan:GetModuleID("UserScenes.rte") >= 0;
	local retypes = {};

	for _, hooked in ipairs(hookedFirearms) do
		local firearm = hooked.firearm;
		local firearmName = firearm:GetModuleAndPresetName();
		local ownMagazineName = PresetMan:GetPreset("Magazine", firearm.Magazine.PresetName, firearm.Magazine.ModuleName):GetModuleAndPresetName();
		local accepted = ", " .. (firearm:StringValueExists("FeedPattern") and firearm:GetStringValue("FeedPattern") or "") .. ", ";
		local singleLoads = firearm:IsInGroup("SingleLoads");
		local ownLoad, chambering;
		local map = {};

		if firearm.Magazine.NextRound then
			ownLoad, chambering = loadOf(firearm.Magazine.NextRound);
		end

		for key, magazines in pairs(magazinesOfKey) do
			for i = #magazines, 1, -1 do
				if magazines[i].feedPattern and accepted:find(", " .. magazines[i].feedPattern .. ", ", 1, true) then
					map["Magazine: " .. key] = magazines[i].name;
				end
			end
		end

		if hooked.stack:StringValueExists("RepresentingMagazine") then
			map["Magazine: " .. (hooked.stack:StringValueExists("StackOf") and hooked.stack:GetStringValue("StackOf") or hooked.stack:GetModuleAndPresetName())] = ownMagazineName;
		end

		-- A single loader's own magazine takes every load of its chambering, its round written over as it fires.
		for _, load in ipairs(singleLoads and chambering and loadsOfChambering[chambering] or {}) do
			map["Load: " .. load] = ownMagazineName;
		end

		for _, tailored in ipairs(tailoredMagazines[firearmName] or {}) do
			if tailored.key then
				map["Magazine: " .. tailored.key] = tailored.name;
			end
		end

		local firedLoads = {};

		for key, magazineName in pairs(map) do
			local load = key:match("^Load: (.*)$") or loadOfMagazine[magazineName];
			firearm:SetStringValue(key, magazineName);
			firedLoads[load or ""] = true;

			-- What the gun fires of a load: a round or magazine tailored to it, else its own magazine's, else, from a magazine, that magazine's, else the load's first round.
			local sourceMagazineName = load == ownLoad and load and ownMagazineName or not key:find("^Load: ") and magazineName;
			local sourceRoundName = not sourceMagazineName and firstRoundOfLoad[load];

			for _, tailored in ipairs(tailoredMagazines[firearmName] or {}) do
				if load and tailored.load == load then
					sourceMagazineName = tailored.name;
					sourceRoundName = nil;
				end
			end

			if load and tailoredRounds[firearmName] and tailoredRounds[firearmName][load] then
				sourceMagazineName = nil;
				sourceRoundName = tailoredRounds[firearmName][load];
			end

			table.insert(retypes, { firearm = firearm, key = "Retype: " .. magazineName .. " | " .. (load or "") .. " | ", magazineName = magazineName, sourceMagazineName = sourceMagazineName or not sourceRoundName and magazineName, sourceRoundName = sourceRoundName });
		end

		for load, loadChambering in pairs(reporting and chambering and chamberingOfSuppliedLoad or {}) do
			if loadChambering == chambering and not firedLoads[load] then
				ConsoleMan:PrintString("Held Munitions: nothing loads " .. load .. " into the " .. firearmName .. "; copy " .. ownMagazineName .. " with a round of that load, as a held magazine stack's magazine.");
			end
		end
	end

	-- A magazine's rounds can only be read as the next one, which is its tracer when its count is a multiple of its ratio of rounds to tracers, so a copy of it is counted down; the rarer is the tracer.
	local roundsOfMagazine = {};

	local function roundsOf(magazineName)
		if not roundsOfMagazine[magazineName] then
			local moduleName, presetName = magazineName:match("^(.-)/(.*)$");
			local magazine = CreateMagazine(presetName, moduleName);
			local counts = {};
			local names = {};

			for roundCount = 1, math.min(math.max(magazine.Capacity, 1), 60) do
				magazine.RoundCount = roundCount;
				local name = magazine.NextRound and magazine.NextRound:GetModuleAndPresetName();

				if name and not counts[name] then
					counts[name] = 0;
					table.insert(names, name);
				end

				if name then
					counts[name] = counts[name] + 1;
				end
			end

			table.sort(names, function(a, b) return counts[a] > counts[b]; end);
			roundsOfMagazine[magazineName] = { regular = names[1], tracer = names[2] };
		end

		return roundsOfMagazine[magazineName];
	end

	-- A round preset some gun fires another round from is written over at every shot by every gun firing it, from a hidden copy in its own module, so that the write moves no preset's module.
	local contested = {};

	for _, retype in ipairs(retypes) do
		local rounds = roundsOf(retype.magazineName);
		local sourceRounds = retype.sourceRoundName and { regular = retype.sourceRoundName } or roundsOf(retype.sourceMagazineName);
		retype.targets = { { target = rounds.regular, source = sourceRounds.regular }, { target = rounds.tracer, source = sourceRounds.tracer or sourceRounds.regular } };

		for _, pair in ipairs(retype.targets) do
			contested[pair.target or ""] = contested[pair.target or ""] or pair.target ~= nil and pair.source ~= pair.target;
		end
	end

	local copied = {};

	for _, retype in ipairs(retypes) do
		local written = false;

		for _, pair in ipairs(retype.targets) do
			written = written or contested[pair.target or ""];
		end

		for _, pair in ipairs(written and retype.targets or {}) do
			local targetModuleID = pair.target and pair.source and PresetMan:GetModuleID(pair.target:match("^(.-)/"));
			local source = targetModuleID and not copied[targetModuleID .. pair.source] and editablePreset("Round", pair.source);

			if source then
				local copyName = source.PresetName .. " (retype source from " .. source.ModuleName .. ")";
				copied[targetModuleID .. pair.source] = true;

				if not editablePreset("Round", PresetMan:GetDataModule(targetModuleID).FileName .. "/" .. copyName) then
					addCopy("Round", source, targetModuleID, function(copy)
						copy.PresetName = copyName;
						copy:AddToGroup("RetypeSource");
					end);
				end
			end
		end

		for _, pair in ipairs(retype.targets) do
			if pair.target and written and pair.source then
				retype.firearm:SetStringValue(retype.key .. pair.target, pair.source);
			elseif pair.target and retype.firearm:StringValueExists(retype.key .. pair.target) then
				retype.firearm:RemoveStringValue(retype.key .. pair.target);
			end
		end
	end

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
