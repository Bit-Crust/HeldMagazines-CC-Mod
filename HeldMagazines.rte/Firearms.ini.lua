-- The engine also runs this while it reads only the module's properties, before there are any presets.
if PresetMan:GetPreset("HeldDevice", "AK-47 Magazines", "HeldMagazines.rte") then
	local firearms = {
		{ "Ronin.rte", ".357 Magnum" },
		{ "Ronin.rte", "AK-47" },
		{ "Ronin.rte", "Beretta 93R" },
		{ "Ronin.rte", "Desert Eagle" },
		{ "Ronin.rte", "Kar98k" },
		{ "Ronin.rte", "Luger P08" },
		{ "Ronin.rte", "M16A2" },
		{ "Ronin.rte", "M1 Garand" },
		{ "Ronin.rte", "M60" },
		{ "Ronin.rte", "M79" },
		{ "Ronin.rte", "MP5K" },
		{ "Ronin.rte", "Model 590" },
		{ "Ronin.rte", "RPG-7" },
		{ "Ronin.rte", "RPC M17" },
		{ "Ronin.rte", "SPAS 12" },
		{ "Ronin.rte", "Stoner 63" },
		{ "Ronin.rte", "UZI" },
		{ "Imperatus.rte", "Devastator CN-72" },
	};

	for _, firearm in ipairs(firearms) do
		-- GetPreset gives a const Entity, which can't be edited; FindObjectByUniqueID gives the same preset as a nonconst.
		local preset = ToHDFirearm(PresetMan:GetPreset("HDFirearm", firearm[2], firearm[1]));
		MovableMan:FindObjectByUniqueID(preset.UniqueID):AddScript("HeldMagazines.rte/Scripts/RequireHeldMagazine.lua");
	end
end
