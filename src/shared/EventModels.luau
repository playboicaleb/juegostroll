-- Static, non-colliding skins. Only geometry from the catalog is retained.
local Models = {}
local function ball(model,pos,size,color)
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Ball
	part.Size, part.Position, part.Color = size,pos,color
	part.Parent = model
end

function Models.build(source,crab)
	local model = Instance.new("Model")
	model.Name = if crab then "CrabSkin" else "PipeSkin"
	if source then
		for _,p in source:GetDescendants() do
			if not p:IsA("BasePart") then continue end
			local copy = p:Clone()
			if not copy then continue end
			for _,child in copy:GetChildren() do
				if child:IsA("DataModelMesh") or child:IsA("SurfaceAppearance") or child:IsA("Decal") then
					child:ClearAllChildren()
				else child:Destroy() end
			end
			copy.Parent = model
		end
		source:Destroy()
	end
	local v = Vector3.new
	if #model:GetChildren()==0 then
		local red = Color3.fromRGB(241,67,34)
		local skin = Color3.fromRGB(216,150,91)
		if crab then
			ball(model,v(0,1,0),v(3,1.6,2),red)
			for _,i in {-1,1} do
				ball(model,v(i*1.8,1,-1),v(1.3,1.3,1.3),red)
				ball(model,v(i*.6,1.8,-.5),v(.45,.5,.45),Color3.new())
				for j=-1,1 do ball(model,v(i*1.45,.4,j*.6),v(1.6,.45,.4),red) end
			end
		else
			ball(model,v(0,4,0),v(8,7,6),red)
			ball(model,v(0,8,0),v(4,4,4),skin)
			for _,i in {-1,1} do
				ball(model,v(i,8,-1.8),v(.45,.65,.45),Color3.new())
				ball(model,v(i*4,4,0),v(2,4,2),skin)
				ball(model,v(i*2,1,0),v(3,3,3),Color3.fromRGB(28,37,65))
			end
		end
	end
	for _,p in model:GetChildren() do
		p.Anchored,p.CanCollide,p.CanQuery,p.CanTouch,p.Massless = true,false,false,false,true
	end
	local cf,size = model:GetBoundingBox()
	model.WorldPivot = cf
	model:ScaleTo(if crab then 5/math.max(size.X,size.Y,size.Z) else 19/math.max(1,size.Y))
	return model
end
return Models
