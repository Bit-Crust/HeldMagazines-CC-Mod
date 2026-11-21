function OnAttach(self, newParent)
	local rootParent = newParent:GetRootParent();

	if rootParent and IsAHuman(rootParent) then
		self.rootParent = ToAHuman(rootParent);
	end
end

function Update(self)
	local rootParent = self.rootParent;

	if rootParent and not MovableMan:ValidMO(rootParent) then
		rootParent = nil;
		self.rootParent = rootParent;
	end

	if not rootParent then
		local rootParent = self:GetRootParent();

		if rootParent and IsAHuman(rootParent) then
			self.rootParent = ToAHuman(rootParent);
		end
	end

	if rootParent then
		local ammoFound = rootParent:HasObject(self:GetNextMagazineName());

		if not ammoFound then
			for item in rootParent.Inventory do
				if item:StringValueExists("RepresentingMagazine") and item:GetStringValue("RepresentingMagazine") == self:GetNextMagazineName() then
					ammoFound = true;
					break;
				end
			end
		end

		if ammoFound and rootParent:GetController():IsState(Controller.WEAPON_RELOAD) then
			self.reloadingOverride = true;
		end
	else
		self.reloadingOverride = false;
	end

	self.Reloadable = self.reloadingOverride or false;

	if rootParent and self:DoneReloading() then
		self.reloadingOverride = false;
		local anyMatched = false;

		for stringMatch in string.gmatch(self:GetStringValue("IgnorableReloadPeriods"), "([^,]+)") do
			print(self.BaseReloadTime)
			if self.BaseReloadTime == tonumber(stringMatch) then
				anyMatched = true;
			end
		end

		if not anyMatched then
			local i = 0;

			for item in rootParent.Inventory do
				if item.PresetName == self:GetNextMagazineName() or (item:StringValueExists("RepresentingMagazine") and item:GetStringValue("RepresentingMagazine") == self:GetNextMagazineName()) then
					local removing = true;
				
					if item:NumberValueExists("StackRepresented") then
						local currentMags = item:GetNumberValue("StackRepresented");
					
						if currentMags > 1 then
							item:SendMessage("change_magazines", -1);
							removing = false;
						end
					end

					if removing then
						rootParent:RemoveInventoryItemAtIndex(i);
					end

					break;
				end

				i = i + 1;
			end
		end
	end
end