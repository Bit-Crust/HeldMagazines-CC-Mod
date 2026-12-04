function Create(self)
	self.stackIconAngle = math.pi;
end

function Update(self)
	local rootParent = self:GetRootParent();

	-- Throw velocity is divided by the held mass at release, so the stack is thrown as one unit's weight.
	if IsAHuman(rootParent) and ToAHuman(rootParent).UpperBodyState == AHuman.THROWING_PREP then
		self.Mass = self.massPerStack;
	else
		self.Mass = self.massPerStack * self.stack;
	end
end
