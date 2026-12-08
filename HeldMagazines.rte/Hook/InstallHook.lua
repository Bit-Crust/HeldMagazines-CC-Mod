-- Runs as this module loads. UserScenes.rte loads after every mod, so once the hook is in it, the hook runs Firearms.lua instead, as late as anything can.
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

	-- Lua can't make a folder, so on a fresh install the hook is first in place on the next launch; until then, Firearms.lua runs here.
	if not LuaMan:FileExists("UserScenes.rte/_HeldMagazinesHook.ini") then
		dofile("HeldMagazines.rte/Firearms.lua");
	end
end
