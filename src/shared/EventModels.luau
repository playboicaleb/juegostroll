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
		if not crab then
			model:Destroy()
			return nil
		end
		local red = Color3.fromRGB(241,67,34)
		ball(model,v(0,1,0),v(3,1.6,2),red)
		for _,i in {-1,1} do
			ball(model,v(i*1.8,1,-1),v(1.3,1.3,1.3),red)
			ball(model,v(i*.6,1.8,-.5),v(.45,.5,.45),Color3.new())
			for j=-1,1 do ball(model,v(i*1.45,.4,j*.6),v(1.6,.45,.4),red) end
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
-- No external meshes or textures. This model is ready even when the store is offline.
function Models.localPipe()
	local model = Instance.new("Model")
	model.Name = "Pipe Cruz"
	local rgb = Color3.fromRGB
	local skin, hair = rgb(240,169,113),rgb(79,41,24)
	local orange, denim = rgb(239,85,19),rgb(32,43,61)
	local ink, white = rgb(39,22,26),rgb(255,248,223)
	local function piece(name,color,x,y,z,w,h,d,angle,square)
		local p = Instance.new("Part")
		p.Name,p.Color,p.Material = name,color,Enum.Material.SmoothPlastic
		p.Size = Vector3.new(w,h,d)
		p.CFrame = CFrame.new(x,y,z)*CFrame.Angles(0,0,math.rad(angle or 0))
		p.Anchored,p.CanCollide,p.CanQuery,p.CanTouch = true,false,false,false
		if not square then
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
		end
		p.Parent = model
	end
	piece("Pantalón",denim,0,5,0,10,4.4,7)
	piece("Camiseta",orange,0,9,0,12,9,9)
	piece("Cuello",rgb(162,44,17),0,12.6,0,6,1.15,5)
	piece("Cabeza",skin,0,14.5,-.4,7.2,6,6.1)
	piece("Pelo",hair,0,16.65,0,7.35,3.5,6.2)
	piece("Flequillo",hair,-1.15,16.96,-2.45,5.5,1.7,1.8,13)
	piece("Mechón",hair,1.3,17.7,-.65,4.2,1.7,2.1,28)
	piece("Nariz",skin,0,14,-3.4,1.05,.85,.76)
	piece("Gesto",ink,0,13.23,-3.18,2.55,.85,.42)
	piece("Dientes",white,0,13.31,-3.35,2.14,.44,.23)
	for _,side in {-1,1} do
		piece("Pierna",denim,side*2.6,3.25,0,4.95,5.4,5.5)
		piece("Suela",rgb(204,41,31),side*2.7,.55,-.72,5,.95,7)
		piece("Tenis",ink,side*2.7,1.2,-.72,5,2.1,7)
		piece("Puntera",white,side*2.7,1.14,-3.24,4.1,1.48,2.25)
		piece("Manga",orange,side*5.42,10.26,0,3.9,4.3,4.5,side*23)
		piece("Brazo",skin,side*6.35,8.39,-.58,2.9,4,3,side*16)
		piece("Puño",skin,side*6.66,6.8,-1.28,3.1,3,3.3)
		piece("Oreja",skin,side*3.46,14.38,-.35,1.28,2,1.35)
		piece("Ojo",white,side*1.32,14.73,-3.16,1.64,1.44,.61)
		piece("Pupila",ink,side*1.18,14.67,-3.46,.62,.88,.27)
		piece("Ceja",hair,side*1.38,15.36,-3.5,2.18,.42,.32,side*21,true)
		piece("Mejilla",rgb(223,100,73),side*2.17,13.96,-2.8,1.12,.43,.38)
	end
	local bounds,size = model:GetBoundingBox()
	model.WorldPivot = bounds
	model:ScaleTo(19/size.Y)
	return model
end

return Models
