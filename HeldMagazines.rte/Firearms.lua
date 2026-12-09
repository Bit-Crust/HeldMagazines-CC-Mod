-- Runs as this module loads, so that it works alone under -module, then again from a hook in UserScenes.rte, which loads after every mod.
-- A run changes nothing an earlier one did; each covers the mods loaded by then.
do
	-- The engine writes UserScenes.rte with its Index.ini at the end of the first launch, which also makes Mods/; without it, this mod was installed into an instance that never finished that launch.
	if not LuaMan:FileExists("UserScenes.rte/Index.ini") then
		-- Nothing lets a script show a dialog, except that the engine shows the name it was asked to load a saved game by when there is no such game.
		-- No part of a path between slashes may be longer than 255 bytes, so each line starts a new part. Should the engine fail to make a path of it anyway, it is only printed to the console.
		local text = "\n\nHeld Magazines won't work in this launch\n/ Cortex Command hadn't finished its first launch when Held Magazines was installed.\n/ Restart the game.\n\n";
		ConsoleMan:PrintString("ERROR: " .. text);
		pcall(function() ActivityMan:LoadGame(text); end);
		return;
	end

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

	for entity in PresetMan:GetDataModule(PresetMan:GetModuleID("HeldMagazines.rte")).Presets do
		if entity.ClassName == "HeldDevice" and ToHeldDevice(entity):StringValueExists("RepresentingMagazine") then
			local handMadeStack = ToHeldDevice(MovableMan:FindObjectByUniqueID(ToHeldDevice(entity).UniqueID));
			handMadeStacks[handMadeStack:GetStringValue("RepresentingMagazine")] = handMadeStack;
		end
	end

	local stacksToHook = {};
	local stacks = {};
	local stacksByKey = {};

	for module in PresetMan.Modules do
		for entity in module.Presets do
			if entity.ClassName == "HDFirearm" then
				local firearm = ToHDFirearm(MovableMan:FindObjectByUniqueID(ToHDFirearm(entity).UniqueID));
				local magazine = firearm.Magazine;

				if not firearm:HasScript(requireHeldMagazinePath) and firearm.Buyable and firearm:IsInGroup("Weapons") and magazine and magazine.RoundCount >= 0 and magazine.Capacity > 0 then
					local magazineName = firearm:GetNextMagazineName();
					local key = firearm.ModuleID .. "/" .. magazineName;
					local stack = stacksByKey[key];

					if not stack then
						stack = { moduleID = firearm.ModuleID, magazineName = magazineName, magazine = magazine, handMadeStack = handMadeStacks[magazineName], firearms = {}, firearmNames = {} };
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
			-- One original is added to every module needing it, and the copies merge as one.
			stack.handMadeStack:SetStringValue("StackOf", "HeldMagazines.rte/" .. stack.handMadeStack.PresetName);
			-- Only Tools are listed in the buy menu, so the original here stays out of it.
			stack.handMadeStack:AddToGroup("Tools");

			if PresetMan:AddPreset(stack.handMadeStack, stack.moduleID, false, "Same") then
				stack.presetName = stack.handMadeStack.PresetName;
				table.insert(stacksToHook, stack);
			end

			stack.handMadeStack:RemoveFromGroup("Tools");
		else
			local firearm = stack.firearms[1];
			local magazine = stack.magazine;
			local perRound = firearm:HasScript(PresetMan:GetFullModulePath("Base.rte/Devices/Shared/Scripts/ShotgunReload.lua"));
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
			local stereotypeDescription = stereotype.Description;
			local stereotypeMass = stereotype.Mass;
			local stereotypeGoldValue = stereotype:GetGoldValue(0, 1, 1);

			-- No slash: a preset lookup by name takes everything before the first slash as a module name.
			stereotype.PresetName = table.concat(stack.firearmNames, ", ") .. (perRound and " Rounds" or " Magazines");
			stereotype.Description = "Ammunition for the " .. table.concat(stack.firearmNames, ", ") .. ".";
			stereotype.Mass = massPerStack * stackSize;
			stereotype:SetGoldValue(goldValuePerFirearmValue * firearm:GetGoldValue(0, 1, 1));
			stereotype:SetNumberValue("StackRepresented", stackSize);
			stereotype:SetNumberValue("DropQuantity", perRound and magazine.Capacity or 1);
			stereotype:SetNumberValue("MassPerStack", massPerStack);
			stereotype:SetStringValue("RepresentingMagazine", stack.magazineName);
			-- Stacks of one magazine stamped in different modules merge, unless counted in different units.
			stereotype:SetStringValue("StackOf", (perRound and "Rounds of " or "") .. magazine:GetModuleAndPresetName());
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
			-- Left on a stereotype, a RepresentingMagazine would make it a hand-made stack on the next run.
			stereotype:RemoveNumberValue("StackRepresented");
			stereotype:RemoveNumberValue("DropQuantity");
			stereotype:RemoveNumberValue("MassPerStack");
			stereotype:RemoveStringValue("RepresentingMagazine");
			stereotype:RemoveStringValue("StackOf");
			stereotype:SetGoldValue(stereotypeGoldValue);
			stereotype.Mass = stereotypeMass;
			stereotype.Description = stereotypeDescription;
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
