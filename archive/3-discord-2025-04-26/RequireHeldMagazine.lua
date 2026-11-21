function OnAttach(self, newParent)
	local rootParent = newParent:GetRootParent();

	if rootParent and IsAHuman(rootParent) then
		self.rootParent = ToAHuman(rootParent);
	end
end

function Update(self)
	local rootParent = self.rootParent;
	local reloadable = false;

	if rootParent and not MovableMan:ValidMO(rootParent) then
		rootParent = nil;
		self.rootParent = rootParent;
	end

	if rootParent and rootParent:HasObject(self:GetNextMagazineName()) then
		reloadable = true;
	end

	if self.ReloadProgress == 1 and not self.Magazine then
		local i = 0;

		for item in rootParent.Inventory do
			if item.PresetName == self:GetNextMagazineName() then
				local removing = true;
				
				if item:NumberValueExists("RepresentingMagazines") then
					local currentMags = item:GetNumberValue("RepresentingMagazines");
					
					if currentMags > 1 then
						item:SendMessage("add_magazines", -1);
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

	self.Reloadable = reloadable;
end