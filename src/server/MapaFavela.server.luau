--[[
	MapaFavela: builds the map when the server starts.

	A poor, run-down street on a hill, favela style: cracked asphalt with
	potholes, shacks of brick and concrete stacked up the hillside, tin roofs,
	water tanks, exposed rebar, tangled power lines, trash and graffiti.

	Everything is generated here from code, so it is saved in the repo and
	published automatically. Change SEED to get a different layout.
]]

local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local GameConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("Modules").GameConfig)
local ImportedModels = require(script.Parent.ImportedModels)

local SEED = 1337
local rng = Random.new(SEED)

local STREET_LENGTH = 320
local STREET_WIDTH = 26
local SIDEWALK = 6
local TERRACES = 4 -- rows of houses going up the hill on each side
local TERRACE_DEPTH = 22
local TERRACE_RISE = 12

local old = Workspace:FindFirstChild("MapaFavela")
if old then
	old:Destroy()
end

local map = Instance.new("Folder")
map.Name = "MapaFavela"
map.Parent = Workspace

local function part(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		if k ~= "Parent" then
			(p :: any)[k] = v
		end
	end
	p.Parent = props.Parent or map
	return p
end

local function pick(list)
	return list[rng:NextInteger(1, #list)]
end

-- Faded, dirty house colors
local WALL_COLORS = {
	Color3.fromRGB(176, 92, 64), -- raw brick
	Color3.fromRGB(160, 82, 58),
	Color3.fromRGB(150, 145, 135), -- bare concrete
	Color3.fromRGB(130, 128, 120),
	Color3.fromRGB(196, 170, 90), -- faded yellow
	Color3.fromRGB(120, 160, 150), -- faded green
	Color3.fromRGB(110, 140, 175), -- faded blue
	Color3.fromRGB(190, 120, 140), -- faded pink
	Color3.fromRGB(210, 200, 180), -- dirty white
}
local WALL_MATERIALS = { Enum.Material.Brick, Enum.Material.Brick, Enum.Material.Concrete, Enum.Material.Plaster }
local ROOF_COLORS = {
	Color3.fromRGB(120, 120, 125),
	Color3.fromRGB(140, 85, 55), -- rust
	Color3.fromRGB(100, 100, 100),
	Color3.fromRGB(70, 110, 140),
}
local GRAFFITI = {
	"PAOLO REY",
	"NO HAY AGUA",
	"SE VENDE",
	"FIADO NO",
	"AQUI MANDA PAOLO",
	"CUIDADO PERRO",
	"LUZ ROBADA",
	"SE ALQUILA",
	"VOTA X NADIE",
	"EL TROLL VIVE AQUI",
}

-- ============================================================ GROUND
part({
	Name = "Tierra",
	Size = Vector3.new(STREET_WIDTH + 2 * (SIDEWALK + TERRACES * TERRACE_DEPTH) + 80, 4, STREET_LENGTH + 120),
	Position = Vector3.new(0, -2, 0),
	Color = Color3.fromRGB(131, 109, 86),
	Material = Enum.Material.Ground,
})

-- Cracked asphalt street
part({
	Name = "Calle",
	Size = Vector3.new(STREET_WIDTH, 0.4, STREET_LENGTH),
	Position = Vector3.new(0, 0.2, 0),
	Color = Color3.fromRGB(78, 73, 76),
	Material = Enum.Material.Asphalt,
})

-- Faded center line, with gaps where it wore off
for z = -STREET_LENGTH / 2 + 6, STREET_LENGTH / 2 - 6, 14 do
	if rng:NextNumber() > 0.35 then
		part({
			Name = "Linea",
			Size = Vector3.new(0.6, 0.05, 6),
			Position = Vector3.new(0, 0.42, z),
			Color = Color3.fromRGB(190, 175, 110),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
		})
	end
end

-- Potholes and puddles
for _ = 1, 10 do
	local r = rng:NextNumber(2, 5)
	local x = rng:NextNumber(-STREET_WIDTH / 2 + 3, STREET_WIDTH / 2 - 3)
	local z = rng:NextNumber(-STREET_LENGTH / 2 + 5, STREET_LENGTH / 2 - 5)
	if z < -40 then continue end
	local isPuddle = rng:NextNumber() < 0.4
	part({
		Name = isPuddle and "Charco" or "Hueco",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.1, r * 2, r * 2),
		CFrame = CFrame.new(x, 0.43, z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = isPuddle and Color3.fromRGB(70, 80, 70) or Color3.fromRGB(35, 30, 28),
		Material = isPuddle and Enum.Material.Glass or Enum.Material.Ground,
		Transparency = isPuddle and 0.3 or 0,
		Reflectance = isPuddle and 0.2 or 0,
		CanCollide = false,
	})
end

-- Broken sidewalks
for _, side in { -1, 1 } do
	local x = side * (STREET_WIDTH / 2 + SIDEWALK / 2)
	for z = -STREET_LENGTH / 2, STREET_LENGTH / 2 - 8, 8 do
		if rng:NextNumber() > 0.15 then
			part({
				Name = "Acera",
				Size = Vector3.new(SIDEWALK, 0.8, 7.6),
				CFrame = CFrame.new(x, 0.4, z + 4) * CFrame.Angles(0, 0, math.rad(rng:NextNumber(-2, 2))),
				Color = Color3.fromRGB(140, 135, 125),
				Material = Enum.Material.Concrete,
			})
		end
	end
end

-- ============================================================ HOUSES
local function rebar(top: Vector3, size: Vector3)
	for _ = 1, rng:NextInteger(2, 5) do
		local h = rng:NextNumber(2, 4)
		part({
			Name = "Varilla",
			Size = Vector3.new(0.25, h, 0.25),
			Position = top
				+ Vector3.new(rng:NextNumber(-size.X / 2 + 0.5, size.X / 2 - 0.5), h / 2, rng:NextNumber(-size.Z / 2 + 0.5, size.Z / 2 - 0.5)),
			Color = Color3.fromRGB(110, 60, 40),
			Material = Enum.Material.CorrodedMetal,
			CanCollide = false,
		})
	end
end

local function waterTank(top: Vector3)
	part({
		Name = "Tanque",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(4, 4, 4),
		CFrame = CFrame.new(top + Vector3.new(rng:NextNumber(-2, 2), 2, rng:NextNumber(-2, 2))) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(40, 70, 150),
		Material = Enum.Material.Plastic,
	})
end

local function graffiti(wall: BasePart, face: Enum.NormalId)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 20
	gui.LightInfluence = 1
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 0.45)
	label.Position = UDim2.fromScale(0, rng:NextNumber(0.1, 0.45))
	label.Rotation = rng:NextNumber(-8, 8)
	label.Text = pick(GRAFFITI)
	label.Font = Enum.Font.Cartoon
	label.TextScaled = true
	label.TextColor3 = pick({
		Color3.fromRGB(20, 20, 20),
		Color3.fromRGB(200, 30, 30),
		Color3.fromRGB(30, 150, 60),
		Color3.fromRGB(250, 250, 250),
		Color3.fromRGB(240, 200, 0),
	})
	label.Parent = gui
	gui.Parent = wall
end

-- side: -1 or 1. facing: the house front looks toward the street (x = 0)
local function house(base: Vector3, side: number, width: number, depth: number)
	local floors = if math.abs(base.X) < 40 then rng:NextInteger(1, 2) else rng:NextInteger(1, 3)
	local color = pick(WALL_COLORS)
	local material = pick(WALL_MATERIALS)
	local floorH = 7.2
	local y = base.Y
	local frontFace = side == 1 and Enum.NormalId.Left or Enum.NormalId.Right
	local frontX = base.X - side * depth / 2

	for f = 1, floors do
		-- each floor slightly shifted, like it was added later by hand
		local shift = f == 1 and 0 or rng:NextNumber(-1.5, 1.5)
		if f > 1 and rng:NextNumber() < 0.4 then
			color = pick(WALL_COLORS)
			material = pick(WALL_MATERIALS)
		end
		local center = Vector3.new(base.X, y + floorH / 2, base.Z + shift)
		local wall = part({
			Name = "Casa",
			Size = Vector3.new(depth, floorH, width),
			Position = center,
			Color = color,
			Material = material,
		})
		-- windows: dark holes, some with bars
		for _ = 1, rng:NextInteger(1, 2) do
			local wz = center.Z + rng:NextNumber(-width / 2 + 2, width / 2 - 2)
			part({
				Name = "Ventana",
				Size = Vector3.new(0.3, 3, 3),
				Position = Vector3.new(frontX - side * 0.1, center.Y + 1, wz),
				Color = Color3.fromRGB(20, 22, 25),
				Material = Enum.Material.SmoothPlastic,
				CanCollide = false,
			})
		end
		if f == 1 then
			part({
				Name = "Puerta",
				Size = Vector3.new(0.3, 6.5, 3.5),
				Position = Vector3.new(frontX - side * 0.1, y + 3.25, center.Z + rng:NextNumber(-width / 4, width / 4)),
				Color = pick({ Color3.fromRGB(90, 60, 40), Color3.fromRGB(60, 90, 140), Color3.fromRGB(150, 40, 40) }),
				Material = pick({ Enum.Material.Wood, Enum.Material.CorrodedMetal }),
				CanCollide = false,
			})
		end
		if rng:NextNumber() < 0.35 then
			graffiti(wall, frontFace)
		end
		y += floorH
	end

	local top = Vector3.new(base.X, y, base.Z)
	local roll = rng:NextNumber()
	if roll < 0.45 then
		-- tin roof, a little tilted
		part({
			Name = "Techo",
			Size = Vector3.new(depth + 1.5, 0.4, width + 1.5),
			CFrame = CFrame.new(top + Vector3.new(0, 0.6, 0)) * CFrame.Angles(math.rad(rng:NextNumber(-4, 4)), 0, math.rad(rng:NextNumber(-6, 6))),
			Color = pick(ROOF_COLORS),
			Material = Enum.Material.CorrodedMetal,
		})
	else
		-- flat slab, unfinished, waiting for the next floor
		part({
			Name = "Losa",
			Size = Vector3.new(depth + 0.5, 0.6, width + 0.5),
			Position = top + Vector3.new(0, 0.3, 0),
			Color = Color3.fromRGB(125, 122, 115),
			Material = Enum.Material.Concrete,
		})
		rebar(top + Vector3.new(0, 0.6, 0), Vector3.new(depth, 0, width))
	end
	if rng:NextNumber() < 0.5 then
		waterTank(top + Vector3.new(0, 0.6, 0))
	end
	return top
end

local roofTops = {}

for _, side in { -1, 1 } do
	for row = 0, TERRACES - 1 do
		local groundY = row * TERRACE_RISE
		local xIn = STREET_WIDTH / 2 + SIDEWALK + row * TERRACE_DEPTH
		local xCenter = side * (xIn + TERRACE_DEPTH / 2)

		-- terrace (hillside step)
		if row > 0 then
			part({
				Name = "Ladera",
				Size = Vector3.new(TERRACE_DEPTH, groundY, STREET_LENGTH + 40),
				Position = Vector3.new(xCenter, groundY / 2, 0),
				Color = Color3.fromRGB(105, 78, 55),
				Material = Enum.Material.Ground,
			})
		end

		-- houses packed along the terrace, with narrow gaps (alleys / stairs)
		local z = -STREET_LENGTH / 2 + rng:NextNumber(0, 6)
		while z < STREET_LENGTH / 2 - 8 do
			local width = rng:NextNumber(10, 16)
			local depth = rng:NextNumber(12, TERRACE_DEPTH - 3)
			local houseZ = z + width / 2
			if row == 0 and (houseZ < -138 or math.abs(houseZ + 112) < 23 or math.abs(houseZ - 57) < 23) then
				z += width
				continue
			end
			if rng:NextNumber() < 0.1 then
				-- an alley with stairs going up the hill
				if row < TERRACES - 1 then
					for s = 0, 11 do
						part({
							Name = "Escalera",
							Size = Vector3.new(2, 1, 5),
							Position = Vector3.new(side * (xIn + TERRACE_DEPTH - 1 + s * 2 - 22), groundY + (s + 1) - 0.5, z + 2.5),
							Color = Color3.fromRGB(135, 130, 120),
							Material = Enum.Material.Concrete,
						})
					end
				end
				z += 6
			else
				local top = house(
					Vector3.new(side * (xIn + depth / 2 + rng:NextNumber(0, TERRACE_DEPTH - depth)), groundY, z + width / 2),
					side,
					width,
					depth
				)
				table.insert(roofTops, top)
				z += width + rng:NextNumber(0, 1.5)
			end
		end
	end
end

-- ============================================================ POWER POLES AND "GATO" WIRES
local function wire(a: Vector3, b: Vector3)
	-- sagging wire made of a few segments
	local segments = 5
	local sag = (a - b).Magnitude * 0.06
	local prev = a
	for i = 1, segments do
		local t = i / segments
		local p = a:Lerp(b, t) - Vector3.new(0, math.sin(t * math.pi) * sag, 0)
		local len = (p - prev).Magnitude
		part({
			Name = "Cable",
			Size = Vector3.new(0.12, 0.12, len),
			CFrame = CFrame.lookAt((prev + p) / 2, p),
			Color = Color3.fromRGB(15, 15, 15),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CastShadow = false,
		})
		prev = p
	end
end

local poleTops = {}
for _, side in { -1, 1 } do
	for z = -STREET_LENGTH / 2 + 10, STREET_LENGTH / 2 - 10, 32 do
		local x = side * (STREET_WIDTH / 2 + 1.5)
		if z == -150 or z == -86 or z == -54 then continue end
		local h = 26
		part({
			Name = "Poste",
			Size = Vector3.new(1.2, h, 1.2),
			CFrame = CFrame.new(x, h / 2, z) * CFrame.Angles(0, 0, math.rad(rng:NextNumber(-4, 4))),
			Color = Color3.fromRGB(120, 115, 105),
			Material = Enum.Material.Concrete,
		})
		part({
			Name = "Cruceta",
			Size = Vector3.new(6, 0.6, 0.6),
			Position = Vector3.new(x, h - 1.5, z),
			Color = Color3.fromRGB(90, 70, 50),
			Material = Enum.Material.Wood,
		})
		-- street light (only some work)
		local lamp = part({
			Name = "Foco",
			Size = Vector3.new(1.5, 0.8, 1.5),
			Position = Vector3.new(x - side * 3, h - 3, z),
			Color = Color3.fromRGB(255, 220, 150),
			Material = Enum.Material.Neon,
			CanCollide = false,
		})
		if rng:NextNumber() < 0.6 then
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 190, 110)
			light.Range = 30
			light.Brightness = 1.5
			light.Parent = lamp
		else
			lamp.Material = Enum.Material.SmoothPlastic
			lamp.Color = Color3.fromRGB(80, 80, 80)
		end
		local top = Vector3.new(x, h - 1.2, z)
		table.insert(poleTops, { pos = top, side = side })
	end
end

-- wires pole to pole, across the street, and stolen "gato" lines to the houses
for i, p in poleTops do
	local nextP = poleTops[i + 1]
	if nextP and nextP.side == p.side then
		for k = -1, 1 do
			wire(p.pos + Vector3.new(k * 2, 0, 0), nextP.pos + Vector3.new(k * 2, 0, 0))
		end
	end
	if rng:NextNumber() < 0.5 then
		for _, q in poleTops do
			if q.side ~= p.side and math.abs(q.pos.Z - p.pos.Z) < 1 then
				wire(p.pos, q.pos)
			end
		end
	end
	for _ = 1, rng:NextInteger(3, 7) do
		local roof = pick(roofTops)
		if (roof - p.pos).Magnitude < 70 then
			wire(p.pos + Vector3.new(rng:NextNumber(-2, 2), rng:NextNumber(-1, 0.5), 0), roof + Vector3.new(0, 0.8, 0))
		end
	end
end

-- ============================================================ JUNK
local function trashBag(pos: Vector3)
	local s = rng:NextNumber(1.5, 2.6)
	part({
		Name = "Basura",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(s, s, s),
		Position = pos + Vector3.new(0, s / 2.4, 0),
		Color = pick({ Color3.fromRGB(20, 20, 20), Color3.fromRGB(30, 60, 30), Color3.fromRGB(40, 40, 60) }),
		Material = Enum.Material.Plastic,
	})
end

local function tire(pos: Vector3)
	part({
		Name = "Llanta",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1, 3, 3),
		CFrame = CFrame.new(pos + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6), math.rad(90)),
		Color = Color3.fromRGB(25, 25, 25),
		Material = Enum.Material.Rubber,
	})
end

local function wreck(pos: Vector3, burned: boolean)
	local yaw = CFrame.Angles(0, math.rad(rng:NextNumber(-15, 15)), math.rad(rng:NextNumber(-4, 4)))
	local color = burned and Color3.fromRGB(45, 40, 38) or pick({ Color3.fromRGB(150, 40, 35), Color3.fromRGB(200, 200, 190), Color3.fromRGB(60, 90, 130) })
	local material = burned and Enum.Material.CorrodedMetal or Enum.Material.Metal
	local base = CFrame.new(pos) * yaw
	part({ Name = "Carro", Size = Vector3.new(7, 2.5, 14), CFrame = base * CFrame.new(0, 1.6, 0), Color = color, Material = material })
	part({ Name = "Carro", Size = Vector3.new(6.5, 2.2, 7), CFrame = base * CFrame.new(0, 4, 1), Color = color, Material = material })
	part({
		Name = "Vidrio",
		Size = Vector3.new(6.6, 1.8, 0.2),
		CFrame = base * CFrame.new(0, 4, -2.6),
		Color = Color3.fromRGB(30, 35, 40),
		Material = Enum.Material.Glass,
		Transparency = burned and 1 or 0.3,
	})
	if not burned then
		for _, o in { Vector3.new(-3.2, 0.9, -4.5), Vector3.new(3.2, 0.9, -4.5), Vector3.new(-3.2, 0.9, 4.5) } do
			part({
				Name = "Rueda",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(1, 2.6, 2.6),
				CFrame = base * CFrame.new(o),
				Color = Color3.fromRGB(20, 20, 20),
				Material = Enum.Material.Rubber,
			})
		end
	else
		local fire = part({ Name = "Humo", Size = Vector3.new(1, 1, 1), CFrame = base * CFrame.new(0, 5.5, 1), Transparency = 1, CanCollide = false })
		local smoke = Instance.new("Smoke")
		smoke.Color = Color3.fromRGB(60, 60, 60)
		smoke.Opacity = 0.15
		smoke.RiseVelocity = 4
		smoke.Parent = fire
	end
end

for _ = 1, 9 do
	local side = rng:NextNumber() < 0.5 and -1 or 1
	local x = side * (STREET_WIDTH / 2 + rng:NextNumber(0.5, SIDEWALK - 0.5))
	local z = rng:NextNumber(-20, 32)
	if rng:NextNumber() < 0.75 then
		trashBag(Vector3.new(x, 0.8, z))
	else
		tire(Vector3.new(x, 0.8, z))
	end
end

wreck(Vector3.new(-STREET_WIDTH / 2 + 3, 0.4, 82), false)

-- ============================================================ ENTRADA Y PLAZA DE ZAIRA
do
	local square = Instance.new("Model")
	square.Name = "Entrada de La Siesta"
	square.Parent = map
	local cement = Color3.fromRGB(177, 151, 126)
	local brick = Color3.fromRGB(134, 86, 71)
	local turquoise = Color3.fromRGB(65, 128, 123)
	part({ Parent = square, Name = "Plazoleta", Position = Vector3.new(0, 0.30, -143),
		Size = Vector3.new(39, 0.33, 29), Material = Enum.Material.Cobblestone, Color = cement })
	for _, side in { -1, 1 } do
		local x = side * 11.8
		part({ Parent = square, Name = "Base de la entrada", Position = Vector3.new(x, 0.82, -130),
			Size = Vector3.new(2.8, 1.2, 3.1), Material = Enum.Material.Slate, Color = brick })
		part({ Parent = square, Name = "Pilar", Position = Vector3.new(x, 5.85, -130),
			Size = Vector3.new(1.8, 10.4, 2.1), Material = Enum.Material.Brick, Color = brick })
		part({ Parent = square, Name = "Remate", Position = Vector3.new(x, 10.9, -130),
			Size = Vector3.new(2.6, 0.65, 2.8), Material = Enum.Material.Slate, Color = cement })
		for _, z in { -151, -137 } do
			local pos = Vector3.new(side * 17.3, 0.75, z)
			part({ Parent = square, Name = "Jardinera", Position = pos,
				Size = Vector3.new(3.4, 1.0, 4.4), Material = Enum.Material.Brick, Color = brick })
			for j = -1, 1 do
				part({ Parent = square, Name = "Planta", Position = pos + Vector3.new(0, 0.88 + 0.11 * j, j * 1.0),
					Size = Vector3.new(2.5, 1.7, 1.9), Shape = Enum.PartType.Ball, Material = Enum.Material.Grass,
					Color = Color3.fromRGB(69 + 11 * j, 112 + 10 * j, 80), CanCollide = false })
			end
		end
	end
	local board = part({ Parent = square, Name = "Cartel de La Siesta", Position = Vector3.new(0, 10.3, -130),
		Size = Vector3.new(24.5, 3.35, 0.55), Color = turquoise, Material = Enum.Material.WoodPlanks })
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.Parent = board
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Text = "Bienvenido a La Siesta"
		label.Font = Enum.Font.Cartoon
		label.TextScaled = true
		label.TextColor3 = Color3.new(1, 1, 1)
		label.TextStrokeTransparency = 0
		label.Parent = gui
	end
	for _, z in { -112, -91, -41, 57 } do
		for stripe = -3, 3 do
			part({ Parent = square, Name = "Paso pintado", Position = Vector3.new(stripe * 2.4, 0.416, z),
				Size = Vector3.new(1.45, 0.02, 1.05), Material = Enum.Material.Concrete,
				Color = Color3.fromRGB(164, 152, 126), CanCollide = false })
		end
	end
end

-- Visuals acquired from the Creator Store by the owner of this experience.
local function placeImported(assetId, name, width, positions, fallback, maxHeight)
	task.spawn(function()
		local source = ImportedModels.load(assetId)
		if not source then return end
		local _, size = source:GetBoundingBox()
		if math.max(size.X, size.Z) < 0.01 then
			source:Destroy()
			return
		end
		local factor = math.min(width / math.max(size.X, size.Z), (maxHeight or 20) / math.max(.01,size.Y))
		source:ScaleTo(source:GetScale() * factor)
		for _, object in source:GetDescendants() do
			if object:IsA("BasePart") then
				object.Anchored = true
				object.CanCollide = false
				object.CanTouch = false
				object.CanQuery = false
			end
		end
		for _, placement in positions do
			local copy = source:Clone()
			copy.Name = name
			local target = placement[1]
			copy:PivotTo(CFrame.new(target) * CFrame.Angles(0, placement[2], 0))
			local bounds, scaled = copy:GetBoundingBox()
			local groundCenter = bounds.Position - Vector3.new(0, scaled.Y / 2, 0)
			copy:PivotTo(copy:GetPivot() + target - groundCenter)
			copy.Parent = map
		end
		if fallback then fallback:Destroy() end
		source:Destroy()
	end)
end

local benches = {}
local houses = {}
for index, district in GameConfig.AldoDistricts do
	local center = district.position
	local side = if center.X < 0 then -1 else 1
	local plaza = Instance.new("Model")
	plaza.Name = district.name
	plaza.Parent = map
	local paving = Color3.fromRGB(105, 105, 123)
	part({ Parent = plaza, Name = "Plaza de adoquines", Position = center - Vector3.new(0, 0.38, 0),
		Size = Vector3.new(26, 0.45, 37), Material = Enum.Material.Cobblestone, Color = paving })
	part({ Parent = plaza, Name = "Paso de la calle", Position = Vector3.new(side * 15.2, 0.4, center.Z),
		Size = Vector3.new(7, 0.14, 10), Material = Enum.Material.Cobblestone, Color = paving })
	for _, direction in { -1, 1 } do
		local cornerPos = center + Vector3.new(-side * 12.3, 0, direction * 7)
		part({ Parent = plaza, Name = "Pilar", Position = cornerPos + Vector3.new(0, 2.55, 0),
			Size = Vector3.new(0.8, 5, 0.8), Material = Enum.Material.Brick, Color = district.color })
		local lamp = part({ Parent = plaza, Name = "Farol", Position = cornerPos + Vector3.new(0, 5.3, 0),
			Size = Vector3.new(1.15, 0.8, 1.15), Material = Enum.Material.Neon, Color = district.color })
		local glow = Instance.new("PointLight")
		glow.Color = district.color
		glow.Brightness = 0.85
		glow.Range = 14
		glow.Parent = lamp
		local planter = center + Vector3.new(side * 10, 0, direction * 13)
		part({ Parent = plaza, Name = "Macetero", Position = planter + Vector3.new(0, 0.42, 0),
			Size = Vector3.new(3.5, 0.84, 4), Material = Enum.Material.Brick, Color = district.color })
		part({ Parent = plaza, Name = "Arbusto", Position = planter + Vector3.new(0, 1.4, 0),
			Size = Vector3.new(3, 2.6, 3.2), Shape = Enum.PartType.Ball, Material = Enum.Material.Grass,
			Color = Color3.fromRGB(79, 143, 100), CanCollide = false })
	end
	local board = part({ Parent = plaza, Name = "Cartel de zona", Position = center + Vector3.new(-side * 12.3, 6.3, 0),
		Size = Vector3.new(13.8, 3.1, 0.55), Orientation = Vector3.new(0, 90, 0),
		Material = Enum.Material.WoodPlanks, Color = district.color, CanCollide = false })
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.Parent = board
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.Cartoon
		label.TextColor3 = Color3.new(1, 1, 1)
		label.TextStrokeTransparency = 0
		label.TextScaled = true
		label.Text = ("%d · %s"):format(index, district.name)
		label.Parent = gui
	end
	table.insert(benches, { center + Vector3.new(side * 5.1, 0, 14), side * math.pi / 2 })
	table.insert(houses, { center + Vector3.new(side * 3, 0, -15), -side * math.pi / 2 })
end
placeImported(1264048193, "Banco de La Siesta", 5.5, benches)
placeImported(18701312028, "Casa de la avenida", 10.5, { houses[1], houses[3] })
placeImported(14002813051, "Casa del fondo", 10.5, { houses[2] })
placeImported(17885393199, "Edificio de los Pesaos", 9, { houses[4] })
local palms, planters, lamps = {}, {}, {}
for _, side in {-1,1} do
	for _, z in {-151,-137} do
		table.insert(palms,{Vector3.new(side*17,1.1,z),side*1.3})
	end
	table.insert(planters,{Vector3.new(side*9,.48,-135),0})
	for _, z in {-101,-30,63} do
		table.insert(lamps,{Vector3.new(side*16,.5,z),-side*math.pi/2})
	end
end
placeImported(8556183988,"Palmeras de la plaza",8,palms,nil,15)
placeImported(131731844,"Jardineras de entrada",5.5,planters,nil,2)
placeImported(11146095708,"Alumbrado de la avenida",4.8,lamps,nil,13)
placeImported(12756730003,"Puesto de Zaira",7,{{Vector3.new(-15,.5,-68),-math.pi/2}})
placeImported(128614579212972,"Carrito del paseo",5,{{Vector3.new(-16,.5,-47),-math.pi/2}})

-- A bronze block statue facing the plaza, off the central walking path.
do
	local statue = Instance.new("Model")
	statue.Name, statue.Parent = "Paolo · La Siesta",map
	local origin = CFrame.new(-8,.48,-142)*CFrame.Angles(0,math.rad(-35),0)
	local function bronze(name,x,y,z,w,h,d,angle)
		return part({Name=name,Parent=statue,Size=Vector3.new(w,h,d),
			CFrame=origin*CFrame.new(x,y,z)*CFrame.Angles(0,0,math.rad(angle or 0)),
			Material=Enum.Material.Metal,Color=Color3.fromRGB(189,126,65),CanCollide=false})
	end
	local base = bronze("Pedestal",0,1,0,5,2,4)
	base.Material,base.Color,base.CanCollide = Enum.Material.Slate,Color3.fromRGB(52,56,68),true
	local plaque = Instance.new("SurfaceGui",base)
	local title = Instance.new("TextLabel",plaque)
	title.BackgroundTransparency,title.Size,title.Font = 1,UDim2.fromScale(.92,1),Enum.Font.GothamBlack
	title.Position,title.Text,title.TextScaled,title.TextColor3 = UDim2.fromScale(.04,0),"PAOLO",true,Color3.fromRGB(255,209,121)
	for _, side in {-1,1} do
		bronze("Pierna",side*.63,3.25,0,1.2,2.5,1.2)
		bronze("Brazo",side*2,if side==1 then 7 else 4.9,0,1.1,2.6,1.2,if side==1 then -24 else -12)
		bronze("Ojo",side*.35,8.02,-.977,.14,.26,.08).Color = base.Color
	end
	bronze("Torso",0,5.56,0,2.5,2.6,1.25)
	bronze("Cabeza",0,7.86,0,1.94,2,1.94)
	bronze("Gorra",0,8.92,-.16,2.2,.44,2.55)
end
for _,side in {-1,1} do
	for i,word in {"TIENDAS","MERCADO","EL BOMBO"} do
		local z = ({-92,34,87})[i]
		local tile = part({Name=word,Size=Vector3.new(4,.06,9),Position=Vector3.new(side*9,.44,z),
			Material=Enum.Material.Concrete,Color=Color3.fromRGB(44,80,83),CanCollide=false})
		local gui = Instance.new("SurfaceGui",tile)
		gui.Face = Enum.NormalId.Top
		local label = Instance.new("TextLabel",gui)
		label.BackgroundTransparency,label.Size,label.Font = 1,UDim2.fromScale(1,1),Enum.Font.GothamBold
		label.Text,label.TextScaled,label.TextColor3 = "▲\n"..word,true,Color3.fromRGB(255,226,165)
		label.Rotation = 180
	end
end

-- ============================================================ STREET MODELS
do
	local market = Instance.new("Model")
	market.Name = "Puesto de la esquina"
	market.Parent = map
	local wood = Color3.fromRGB(111, 74, 50)
	local origin = Vector3.new(-14.8, 0.6, 49)
	part({ Parent = market, Name = "Mostrador", Position = origin + Vector3.new(0, 1.3, 0),
		Size = Vector3.new(2.8, 2.6, 7), Material = Enum.Material.WoodPlanks, Color = wood })
	for _, z in { -3.2, 3.2 } do
		part({ Parent = market, Name = "Marco", Position = origin + Vector3.new(-0.9, 3, z),
			Size = Vector3.new(0.24, 6, 0.24), Material = Enum.Material.Wood, Color = wood })
	end
	for index = 1, 8 do
		part({ Parent = market, Name = "Lona", Position = origin + Vector3.new(0.15, 6, index - 4.5),
			Size = Vector3.new(3.3, 0.25, 1), Material = Enum.Material.Fabric,
			Color = if index % 2 == 0 then Color3.fromRGB(193, 67, 54) else Color3.fromRGB(243, 210, 157) })
	end
	for index = -2, 2 do
		part({ Parent = market, Name = "Caja de fruta", Position = origin + Vector3.new(0, 2.9, index * 1.12),
			Size = Vector3.new(1.45, 0.6, 0.92), Material = Enum.Material.Wood, Color = Color3.fromRGB(151, 111, 65) })
		part({ Parent = market, Name = "Fruta", Position = origin + Vector3.new(0, 3.24, index * 1.12),
			Size = Vector3.new(0.54, 0.54, 0.54), Shape = Enum.PartType.Ball, Color = Color3.fromRGB(248, 146, 53) })
	end

	placeImported(4331699102,"Frutería del Mercado",7,{{origin,-math.pi/2}},market)
	for _, z in { 33 } do
		local barrier = Instance.new("Model")
		barrier.Name = "Barrera del callejón"
		barrier.Parent = map
		local origin = Vector3.new(14.2, 0.45, z)
		for _, leg in { -2, 2 } do
			part({ Parent = barrier, Name = "Pie", Position = origin + Vector3.new(0, 0.2, leg),
				Size = Vector3.new(2.1, 0.4, 0.47), Material = Enum.Material.Metal, Color = Color3.fromRGB(52, 55, 54) })
		end
		for stripe = 1, 9 do
			part({ Parent = barrier, Name = "Panel", Position = origin + Vector3.new(0, 1.15, (stripe - 5) * 0.53),
				Size = Vector3.new(0.48, 1.65, 0.54), Material = Enum.Material.Metal,
				Color = if stripe % 2 == 0 then Color3.fromRGB(57, 55, 50) else Color3.fromRGB(238, 157, 46) })
		end
	end
end

-- ============================================================ BOSS ARENA
do
	local arena = Instance.new("Model")
	arena.Name = "Arena del Bombo"
	arena.Parent = map
	local steel = Color3.fromRGB(38, 32, 47)
	local neon = Color3.fromRGB(246, 100, 54)
	part({ Parent = arena, Name = "Ring", Size = Vector3.new(25, 0.25, 48),
		Position = Vector3.new(0, 0.45, 123), Color = steel, Material = Enum.Material.Concrete })
	for _, x in { -11.7, 11.7 } do
		part({ Parent = arena, Name = "Línea de combate", Size = Vector3.new(0.3, 0.08, 46),
			Position = Vector3.new(x, 0.62, 123), Color = neon, Material = Enum.Material.Neon, CanCollide = false })
		for _, z in { 100, 145 } do
			part({ Parent = arena, Name = "Columna", Size = Vector3.new(1.2, 9, 1.2),
				Position = Vector3.new(x, 4.5, z), Color = steel, Material = Enum.Material.DiamondPlate })
			local lamp = part({ Parent = arena, Name = "Reflector", Size = Vector3.new(1.5, 0.65, 1.5),
				Position = Vector3.new(x, 9.2, z), Color = neon, Material = Enum.Material.Neon })
			local light = Instance.new("PointLight")
			light.Color = neon
			light.Range = 18
			light.Brightness = 1.4
			light.Parent = lamp
		end
	end
	local board = part({ Parent = arena, Name = "Cartel de la arena", Size = Vector3.new(25, 3.5, 0.6),
		Position = Vector3.new(0, 11.1, 100), Color = steel, Material = Enum.Material.Metal })
	local gui = Instance.new("SurfaceGui")
	gui.Parent = board
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = "Arena de El Bombo"
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0
	label.Font = Enum.Font.Cartoon
	label.TextScaled = true
	label.Parent = gui
end

-- Smaller zinc-roof homes face the street in the gaps between the courts.
for _, side in { -1, 1 } do
	for _, z in { -26, 7, 24 } do
		local base = Vector3.new(side * 18.2, 0.45, z)
		local color = pick(WALL_COLORS)
		part({ Name = "Casa de zinc", Position = base + Vector3.new(0, 2.6, 0),
			Size = Vector3.new(3.8, 5.2, 5.8), Material = Enum.Material.Brick, Color = color })
		part({ Name = "Techo de zinc", CFrame = CFrame.new(base + Vector3.new(0, 5.35, 0))
			* CFrame.Angles(0, 0, math.rad(side * 8)), Size = Vector3.new(4.8, 0.24, 6.5),
			Material = Enum.Material.CorrodedMetal, Color = pick(ROOF_COLORS) })
		local front = base + Vector3.new(-side * 1.94, 0, 0)
		part({ Name = "Puerta de tablones", Position = front + Vector3.new(0, 1.65, 1.05),
			Size = Vector3.new(0.17, 3.3, 1.45), Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(86, 60, 49) })
		part({ Name = "Ventana iluminada", Position = front + Vector3.new(0, 2.67, -1.02),
			Size = Vector3.new(0.2, 1.45, 1.29), Material = Enum.Material.Neon,
			Color = Color3.fromRGB(227, 170, 111), CanCollide = false })
	end
end

-- Warm shopfront lights and painted curb stones mark the route from spawn.
for _, side in { -1, 1 } do
	for z = -152, 83, 7 do
		part({ Name = "Borde del paseo", Position = Vector3.new(side * 13.25, 0.51, z),
			Size = Vector3.new(0.48, 0.24, 6.9), Material = Enum.Material.Concrete,
			Color = if z % 2 == 0 then Color3.fromRGB(187, 162, 141) else Color3.fromRGB(154, 130, 124), CanCollide = false })
	end
	for _, z in { -96, -36, 15 } do
		local post = part({ Name = "Farol del paseo", Position = Vector3.new(side * 15.8, 3.02, z),
			Size = Vector3.new(0.28, 5.65, 0.28), Material = Enum.Material.Metal, Color = Color3.fromRGB(76, 64, 73) })
		local lantern = part({ Name = "Vidrio del farol", Position = post.Position + Vector3.new(0, 3.03, 0),
			Size = Vector3.new(0.78, 0.86, 0.78), Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 201, 132) })
		local light = Instance.new("PointLight")
		light.Color = lantern.Color
		light.Brightness = 0.65
		light.Range = 16
		light.Parent = lantern
	end
end

local festivalColors = {
	Color3.fromRGB(203, 105, 78), Color3.fromRGB(234, 191, 103),
	Color3.fromRGB(101, 158, 140), Color3.fromRGB(119, 128, 177),
}
for _, z in { -137, 73 } do
	for index = -5, 5 do
		local position = Vector3.new(index * 2.1, 10.4 + math.abs(index) * 0.16, z)
		local pennant = Instance.new("WedgePart")
		pennant.Name = "Banderín del barrio"
		pennant.Anchored = true
		pennant.CanCollide = false
		pennant.CanTouch = false
		pennant.Size = Vector3.new(1.54, 1.0, 0.07)
		pennant.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(index * 1.5 - 12))
		pennant.Material = Enum.Material.Fabric
		pennant.Color = festivalColors[(index + 6) % #festivalColors + 1]
		pennant.Parent = map
	end
end

-- ============================================================ SPAWN
local spawn = Instance.new("SpawnLocation")
spawn.Name = "Spawn"
spawn.Anchored = true
spawn.Size = Vector3.new(10, 0.4, 10)
spawn.Position = Vector3.new(0, 0.6, -STREET_LENGTH / 2 + 12)
spawn.Orientation = Vector3.new(0,180,0)
spawn.Transparency = 1
spawn.Color = Color3.fromRGB(70, 70, 72)
spawn.Material = Enum.Material.Asphalt
spawn.Duration = 0
spawn.Parent = map

-- Keep players from walking off the edge of the world
for _, side in { -1, 1 } do
	part({
		Name = "Limite",
		Size = Vector3.new(2, 200, STREET_LENGTH + 120),
		Position = Vector3.new(side * 60, 100, 0),
		Transparency = 1,
	})
	part({
		Name = "Limite",
		Size = Vector3.new(STREET_WIDTH + 2 * (SIDEWALK + TERRACES * TERRACE_DEPTH) + 80, 200, 2),
		Position = Vector3.new(0, 100, side * 178),
		Transparency = 1,
	})
end

-- ============================================================ SKY AND ROCKY RIDGE
local sky = Instance.new("Sky")
sky.Name = "Cielo de La Siesta"
sky.Parent = Lighting
Lighting.ClockTime = 15.1
Lighting.Brightness = 1.9
Lighting.OutdoorAmbient = Color3.fromRGB(158, 151, 159)
local air = Instance.new("Atmosphere")
air.Color = Color3.fromRGB(214, 224, 248)
air.Decay = Color3.fromRGB(245, 166, 126)
air.Density = 0.26
air.Haze = 0.65
air.Glare = 0.1
air.Parent = Lighting
local clouds = Instance.new("Clouds")
clouds.Cover = 0.36
clouds.Density = 0.58
clouds.Color = Color3.fromRGB(255, 229, 203)
clouds.Parent = Workspace.Terrain

-- Playable edge close enough to frame each square and the ends of the lane.
local ridge = Random.new(801)
local stones = Instance.new("Model")
stones.Name = "Borde de piedra de La Siesta"
stones.Parent = map
local stoneColors = {
	Color3.fromRGB(114, 109, 130), Color3.fromRGB(140, 128, 137), Color3.fromRGB(92, 93, 112),
}
local function stoneWall(x, z, height)
	local width = ridge:NextNumber(10.5, 14)
	local depth = ridge:NextNumber(7, 10)
	local rotation = math.rad(ridge:NextNumber(-24, 24))
	local rock = part({ Parent = stones, Name = "Roca grande", Size = Vector3.new(width, height, depth),
		CFrame = CFrame.new(x, height / 2 - 0.25, z) * CFrame.Angles(0, rotation, math.rad(ridge:NextNumber(-12, 12))),
		Material = Enum.Material.Rock, Color = stoneColors[ridge:NextInteger(1, #stoneColors)] })
	local cap = Instance.new("WedgePart")
	cap.Name = "Cresta de piedra"
	cap.Anchored = true
	cap.Size = Vector3.new(width * 0.82, height * 0.61, depth * 0.85)
	cap.CFrame = rock.CFrame * CFrame.new(0, height * 0.63, 0) * CFrame.Angles(0, math.pi, 0)
	cap.Material = Enum.Material.Slate
	cap.Color = rock.Color:Lerp(Color3.fromRGB(208, 174, 163), 0.22)
	cap.Parent = stones
	if ridge:NextNumber() > 0.4 then
		part({ Parent = stones, Name = "Musgo", Size = Vector3.new(width * 0.65, 1.1, depth * 0.52),
			CFrame = rock.CFrame * CFrame.new(0, height * 0.48, -depth * 0.26), Shape = Enum.PartType.Ball,
			Material = Enum.Material.Grass, Color = Color3.fromRGB(98, 147, 111), CanCollide = false })
	end
end
for _, side in { -1, 1 } do
	for z = -164, 164, 9 do
		stoneWall(side * ridge:NextNumber(50.5, 54), z, ridge:NextNumber(4, 8.5))
	end
	for x = -56, 56, 8 do
		stoneWall(x, side * ridge:NextNumber(172, 176), ridge:NextNumber(5, 9.5))
	end
end
