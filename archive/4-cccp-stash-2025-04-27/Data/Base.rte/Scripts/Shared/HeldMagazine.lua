local function isThisMe(self, object)
	object:SendMessage("is_this_me", {});
	local flag = self:StringValueExists("IsThisMe");

	if flag then
		self:RemoveStringValue("IsThisMe");
	end

	if object:StringValueExists("IsThisMe") then
		object:RemoveStringValue("IsThisMe");
	end

	return flag;
end

function Create(self)
	self.isThisMe = isThisMe;
	self.dropQuantity = self:NumberValueExists("DropQuantity") and self:GetNumberValue("DropQuantity") or 1;
	self.massPerStack = self:NumberValueExists("MassPerStack") and self:GetNumberValue("MassPerStack") or ToMovableObject(PresetMan:GetPreset(self.ClassName, self.PresetName, self.ModuleID)).Mass;
	self.stack = self:NumberValueExists("StackRepresented") and self:GetNumberValue("StackRepresented") or 1;
	self.magazineAmmoIcon = CreateMOSParticle("Ammo Icon", "Base.rte");
end

function OnAttach(self, newParent)
	local rootParent = newParent:GetRootParent();
	self:Activate();

	if rootParent and IsAHuman(rootParent) then
		rootParent = ToAHuman(rootParent);
		self.rootParent = rootParent;
	end
end

function Update(self)
	if self.rootParent and not self:isThisMe(self:GetRootParent()) then
		self:Activate();
		local rootParent = self.rootParent;
		local controller = rootParent:GetController();

		for item in rootParent.Inventory do
			if not (item.ClassName == self.ClassName and item.PresetName == self.PresetName and item.ModuleName == self.ModuleName) then
				break;
			end

			self.rootParent:RemoveInventoryItemAtIndex(0);
			self:SendMessage("set_magazines", self.stack + (item:NumberValueExists("StackRepresented") and item:GetNumberValue("StackRepresented") or 1));
		end
		
		-- Draw the magazine ammo icon and text.
		if rootParent.HUDVisible and rootParent:IsPlayerControlled() and not (rootParent.Jetpack and rootParent.Jetpack:IsEmitting()) then
			local distanceBetweenIconAndText = 2 + math.floor(self.magazineAmmoIcon:GetSpriteWidth() * 0.5);
			local drawPosition = rootParent.AboveHUDPos + Vector(-distanceBetweenIconAndText, controller:IsState(Controller.PIE_MENU_ACTIVE) and -1 or 2);

			PrimitiveMan:DrawBitmapPrimitive(controller.Player, drawPosition, self.magazineAmmoIcon, 0, 0, true, true);
			drawPosition = drawPosition + Vector(distanceBetweenIconAndText, -self.magazineAmmoIcon:GetSpriteHeight() * 0.5);
			PrimitiveMan:DrawTextPrimitive(controller.Player, drawPosition, tostring(self.stack), true, 0);
		end
	end
end

function OnMessage(self, message, context)
	if "is_this_me" == message then
		self:SetStringValue("IsThisMe", "YEAH");
	elseif "change_magazines" == message then
		if type(context) == "number" then
			self.stack = self.stack + context;
			self:SetNumberValue("StackRepresented", self.stack);
			self.Mass = self.massPerStack * self.stack;
		end
	elseif "set_magazines" == message then
		if type(context) == "number" then
			self.stack = context;
			self:SetNumberValue("StackRepresented", self.stack);
			self.Mass = self.massPerStack * self.stack;
		end
	end
end

function OnDetach(self, oldParent)
	local beingHeld = self:IsActivated();
	local itemInReach = ToAHuman(oldParent:GetRootParent()).ItemInReach;
	local itemInReachGrabbed = not not (itemInReach and not MovableMan:ValidMO(itemInReach));

	if (beingHeld or itemInReachGrabbed) then
		if itemInReachGrabbed then
			local item = itemInReach;

			if item.ClassName == self.ClassName and item.PresetName == self.PresetName and item.ModuleName == self.ModuleName then
				self.ToDelete = true;
				item:SendMessage("set_magazines", self.stack + item:GetNumberValue("StackRepresented"));
			end
		end
	else
		if self.rootParent and self:isThisMe(self:GetRootParent()) then
			local rootParent = self.rootParent;
			self.rootParent = nil;

			if rootParent and IsAHuman(rootParent) and self.stack >= self.dropQuantity + 1 then
				rootParent = ToAHuman(rootParent);
			
				rootParent.UpperBodyState = AHuman.WEAPON_READY;

				local clone = self:Clone();
				clone:SendMessage("set_magazines", self.stack - self.dropQuantity);

				local items = {};

				for item in rootParent.Inventory do
					table.insert(items, rootParent:RemoveInventoryItemAtIndex(0));
				end

				rootParent:AddInventoryItem(clone);

				for _, item in ipairs(items) do
					if item then
						rootParent:AddInventoryItem(item);
					end
				end

				self:SendMessage("set_magazines", self.dropQuantity);
			end
		end
	end
end