local ResetCharacter

ResetCharacter = vape.Categories.Utility:CreateModule({
	Name = 'ResetCharacter',
	Function = function(callback)
		if not callback or not ResetCharacter.Enabled then return end
		ResetCharacter:Toggle()
		local character = lplr.Character
		local humanoid = character and character:FindFirstChildOfClass('Humanoid')
		if humanoid then
			humanoid.Health = 0
		end
	end,
	Tooltip = 'Sets your character health to zero once, then automatically disables.'
})
