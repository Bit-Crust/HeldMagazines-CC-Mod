function HeldMunitionsChooseStack(pieMenuOwner, pieMenu, pieSlice)
	if IsAHuman(pieMenuOwner) then
		local key = pieSlice.PresetName:match("^Held Munitions: (.*)$");

		for _, item in pairs({ ToAHuman(pieMenuOwner).EquippedItem, ToAHuman(pieMenuOwner).EquippedBGItem }) do
			item:SendMessage("choose_stack", key);
		end
	end
end
