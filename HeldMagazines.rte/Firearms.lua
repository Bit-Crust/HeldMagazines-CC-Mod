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

	local requireHeldMagazinePath = PresetMan:GetFullModulePath("HeldMagazines.rte/Scripts/RequireHeldMagazine.lua");
	-- GetPreset gives a const Entity, which can't be edited; FindObjectByUniqueID gives the same preset as a nonconst.
	local stereotype = ToHeldDevice(MovableMan:FindObjectByUniqueID(ToHeldDevice(PresetMan:GetPreset("HeldDevice", "Held Magazine Stereotype", "HeldMagazines.rte")).UniqueID));
	local stereotypeName = stereotype.PresetName;
	local magazinesPerStack = stereotype:GetNumberValue("MagazinesPerStack");
	local magazineLoadsPerRoundStack = stereotype:GetNumberValue("MagazineLoadsPerRoundStack");
	local goldValuePerFirearmValue = stereotype:GetNumberValue("GoldValuePerFirearmValue");
	stereotype:RemoveNumberValue("MagazinesPerStack");
	stereotype:RemoveNumberValue("MagazineLoadsPerRoundStack");
	stereotype:RemoveNumberValue("GoldValuePerFirearmValue");

	local handMadeStacks = {};

	for entity in PresetMan:GetDataModule(PresetMan:GetModuleID("HeldMagazines.rte")).Presets do
		if entity.ClassName == "HeldDevice" and ToHeldDevice(entity):StringValueExists("RepresentingMagazine") then
			local handMadeStack = ToHeldDevice(MovableMan:FindObjectByUniqueID(ToHeldDevice(entity).UniqueID));
			handMadeStacks[handMadeStack:GetStringValue("RepresentingMagazine")] = handMadeStack;
		end
	end

	local firearmsToHook = {};
	local stacks = {};
	local stacksByKey = {};

	for module in PresetMan.Modules do
		for entity in module.Presets do
			if entity.ClassName == "HDFirearm" then
				local firearm = ToHDFirearm(MovableMan:FindObjectByUniqueID(ToHDFirearm(entity).UniqueID));
				local magazine = firearm.Magazine;

				if not firearm:HasScript(requireHeldMagazinePath) and firearm.Buyable and firearm:IsInGroup("Weapons") and magazine and magazine.RoundCount >= 0 and magazine.Capacity > 0 then
					local magazineName = firearm:GetNextMagazineName();

					local handMadeStack = handMadeStacks[magazineName];

					if handMadeStack then
						if PresetMan:AddPreset(handMadeStack, firearm.ModuleID, false, "Same") then
							table.insert(firearmsToHook, firearm);
						end
					else
						local key = firearm.ModuleID .. "/" .. magazineName;
						local stack = stacksByKey[key];

						if not stack then
							stack = { moduleID = firearm.ModuleID, magazineName = magazineName, magazine = magazine, firearms = {}, firearmNames = {} };
							stacksByKey[key] = stack;
							table.insert(stacks, stack);
						end

						table.insert(stack.firearms, firearm);
						table.insert(stack.firearmNames, firearm.PresetName);
					end
				end
			end
		end
	end

	for _, stack in ipairs(stacks) do
		local firearm = stack.firearms[1];
		local magazine = stack.magazine;
		local perRound = firearm:HasScript(PresetMan:GetFullModulePath("Base.rte/Devices/Shared/Scripts/ShotgunReload.lua"));
		local spriteless = magazine:GetSpriteWidth() <= 3 and magazine:GetSpriteHeight() <= 3;
		local attachment;

		if perRound or (spriteless and firearm:IsInGroup("Weapons - CQB")) then
			attachment = CreateAttachable("Held Shells", "HeldMagazines.rte");
		elseif spriteless and firearm:IsInGroup("Weapons - Explosive") then
			attachment = CreateAttachable("Held Rockets", "HeldMagazines.rte");
		elseif spriteless then
			attachment = CreateAttachable("Held Generic Magazine", "HeldMagazines.rte");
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

		stereotype.PresetName = table.concat(stack.firearmNames, " / ") .. (perRound and " Rounds" or " Magazines");
		stereotype.Description = "Ammunition for the " .. table.concat(stack.firearmNames, ", ") .. ".";
		stereotype.Mass = massPerStack * stackSize;
		stereotype:SetGoldValue(goldValuePerFirearmValue * firearm:GetGoldValue(0, 1, 1));
		stereotype:SetNumberValue("StackRepresented", stackSize);
		stereotype:SetNumberValue("DropQuantity", perRound and magazine.Capacity or 1);
		stereotype:SetNumberValue("MassPerStack", massPerStack);
		stereotype:SetStringValue("RepresentingMagazine", stack.magazineName);
		stereotype:AddToGroup("Tools");
		stereotype:AddAttachable(attachment);

		if PresetMan:AddPreset(stereotype, stack.moduleID, false, "Same") then
			for _, stackFirearm in ipairs(stack.firearms) do
				table.insert(firearmsToHook, stackFirearm);
			end
		end

		-- A removed attachment that deletes itself is handed to MovableMan, which must not happen to one on a preset.
		attachment.DeleteWhenRemovedFromParent = false;
		stereotype:RemoveAttachable(attachment.UniqueID, false, false);
		stereotype:RemoveFromGroup("Tools");
	end

	stereotype.PresetName = stereotypeName;
	stereotype:SetNumberValue("MagazinesPerStack", magazinesPerStack);
	stereotype:SetNumberValue("MagazineLoadsPerRoundStack", magazineLoadsPerRoundStack);
	stereotype:SetNumberValue("GoldValuePerFirearmValue", goldValuePerFirearmValue);

	for _, firearm in ipairs(firearmsToHook) do
		firearm:AddScript(requireHeldMagazinePath);
	end
end
