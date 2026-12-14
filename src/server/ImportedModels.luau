local InsertService = game:GetService("InsertService")

local ImportedModels = {}

function ImportedModels.load(assetId: number, useAssetService: boolean?): Model?
	local ok, model = false, nil
	if useAssetService then
		ok, model = pcall(function()
			return game:GetService("AssetService"):LoadAssetAsync(assetId)
		end)
	end
	if not ok or not model then
		ok, model = pcall(InsertService.LoadAsset, InsertService, assetId)
	end
	if not ok or not model then
		warn(("[ImportedModels] Could not load %d: %s"):format(assetId, tostring(model)))
		return nil
	end
	-- The Creator Store provides visuals only. Run all gameplay from this repo.
	for _, item in model:GetDescendants() do
		if item:IsA("LuaSourceContainer") or item:IsA("ProximityPrompt") or item:IsA("ClickDetector")
			or item:IsA("Tool") or item:IsA("Sound") then
			item:Destroy()
		end
	end
	return model
end

return ImportedModels
