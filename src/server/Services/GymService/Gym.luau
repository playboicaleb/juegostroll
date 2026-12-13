-- Coordinates relative to the centre of the polished court.
local Gym = { origin = Vector3.new(1200, 100, 0) }
local v, rgb = Vector3.new, Color3.fromRGB
local ivory, white, yellow = rgb(244,221,165), rgb(253,252,235), rgb(255,196,32)
local steel, navy, blue = rgb(77,36,35), rgb(25,45,119), rgb(29,117,191)
local function point(x,y,z) return Gym.origin + v(x,y,z) end

function Gym.build()
	local model = Instance.new("Model")
	model.Name = "Polideportivo La Siesta"
	local function piece(name, size, cf, color, solid, material)
		local p = Instance.new("Part")
		p.Name, p.Anchored, p.CanCollide = name, true, solid == true
		p.CanTouch, p.CanQuery = false, solid == true
		p.Material = material or Enum.Material.SmoothPlastic
		p.Size, p.CFrame, p.Color = size, cf, color
		p.Parent = model
		return p
	end
	local function box(name,x,y,z,w,h,d,color,solid,material)
		return piece(name,v(w,h,d),CFrame.new(point(x,y,z)),color,solid,material)
	end
	local function beam(a,b,w,h,color,name)
		return piece(name or "Viga",v(w,h,(a-b).Magnitude),CFrame.lookAt((a+b)/2,b),color)
	end
	local function ring(x,y,z,r,color,width,segments)
		local function at(i)
			local a = 2*math.pi*i/segments
			return point(x+r*math.cos(a),y,z+r*math.sin(a))
		end
		for i=1,segments do beam(at(i-1),at(i),width,width/2,color,"Aro") end
	end
	local function disc(x,z,r,y,color)
		local p = piece("Medallón",v(.05,r*2,r*2),CFrame.new(point(x,y,z))*CFrame.Angles(0,0,math.pi/2),color)
		p.Shape = Enum.PartType.Cylinder
		return p
	end
	local floor = box("Cancha azul",0,-.5,0,116,1,76,blue,true)
	floor.Reflectance = .16
	disc(0,0,8,.03,white)
	disc(0,0,7.45,.06,yellow)
	disc(0,0,5.9,.09,navy)
	local logo = box("Escudo",0,.13,0,10,.04,8,navy)
	local function sign(p,face,value)
		local gui = Instance.new("SurfaceGui")
		gui.Face, gui.CanvasSize, gui.Parent = face, Vector2.new(800,300), p
		local t = Instance.new("TextLabel")
		t.Size, t.BackgroundTransparency = UDim2.fromScale(1,1),1
		t.Text, t.TextScaled, t.TextColor3, t.Font = value,true,yellow,Enum.Font.GothamBlack
		t.Parent = gui
	end
	sign(logo,Enum.NormalId.Top,"LS")
	for _,s in {-1,1} do
		box("Mitad",0,.02,19*s,.2,.04,22,white)
		box("Banda",0,.02,30*s,100,.04,.22,white)
		box("Fondo",50*s,.02,0,.22,.04,60,white)
		disc(s*31,0,6,.03,yellow)
		ring(s*31,.08,0,6,white,.19,32)
		box("Tiro libre",s*31,.075,0,.2,.04,12,white)
		for _,k in {-1,1} do
			box("Zona",s*40.5,.03,k*6,19,.05,.2,white)
			box("Carril",s*47,.03,k*23,6,.04,.2,white)
		end
		local last = point(s*44,.02,-23)
		for i=1,36 do
			local a = math.pi*i/36
			local nextPoint = point(s*(44-23*math.sin(a)),.02,-23*math.cos(a))
			beam(last,nextPoint,.2,.04,white,"Triple")
			last = nextPoint
		end
		box("Pared",58*s,17,0,1,34,110,ivory,true)
		for z=-52,52,4 do
			local rise = 11-math.abs(z)*.2
			box("Frontón",58*s,34+rise/2,z,1,rise+.6,4,ivory)
		end
		for z=-40,40,16 do
			box("Ventana alta",57.3*s,25,z,.25,5,13,white,false,Enum.Material.Neon)
			box("Marco alto",57*s,25,z,.2,.16,13,steel)
			for j=-1,1 do box("División",57*s,25,z+j*4,.2,5,.18,steel) end
		end
		box("Galería",56*s,16.8,0,4,1,76,ivory,true)
		box("Pasamanos",54*s,20,0,.18,.18,76,steel)
		for z=-38,38,4 do box("Montante",54*s,18.6,z,.15,2.8,.15,steel) end
		for i=0,2 do
			box("Banco lateral",s*(54.7+1.1*i),17.5+i,0,1.1,1+2*i,72,rgb(153,152,145),true)
		end
		box("Protección",57*s,4,0,1,8,18,navy)
		for _,k in {-1,1} do
			box("Salida",57.4*s,4,24*k,.3,8,4,rgb(143,74,40))
			box("Dintel",57*s,8.7,24*k,.3,.6,3,rgb(71,170,121))
		end
		box("Base acolchada",54*s,1.6,0,5,3.2,5,navy)
		beam(point(s*55,2,0),point(s*52,13,0),.7,.7,white)
		beam(point(s*52,13,0),point(s*46,13,0),.7,.7,white)
		local glass = box("Tablero",46*s,13,0,.25,6,10,white)
		glass.Transparency = .44
		for _,k in {-1,1} do
			box("Marco",46*s,13+k*3,0,.38,.22,10.3,white)
			box("Marco",46*s,13,k*5,.38,6,.22,white)
			box("Cuadro",45.8*s,11.7,k*1.9,.15,2.8,.16,white)
			box("Cuadro",45.8*s,11.7+k*1.4,0,.15,.16,4,white)
		end
		ring(44.25*s,10.3,0,1.65,rgb(249,83,30),.24,16)
		for i=1,10 do
			local a = math.pi*i/5
			local d = v(math.cos(a),0,math.sin(a))
			beam(point(44.25*s,10.2,0)+d*1.6,point(44.25*s,8.1,0)+d*1.05,.075,.075,white,"Red")
		end
		box("Muro de tribuna",0,6,s*38,116,12,1,ivory,true)
		box("Fachada",0,18,s*55,116,36,1,ivory,true)
		box("Baranda",0,14,s*38,116,.24,.24,steel)
		for x=-56,56,4 do box("Poste",x,13,s*38,.14,2,.14,steel) end
		for row=0,5 do
			local z = s*(39.5+row*2.7)
			box("Grada",0,6+row*.65,z,116,12+row*1.3,2.7,rgb(185,177,161),true)
			for x=-45,45,30 do
				box("Banco",x,12.5+row*1.3,z,26,.55,1.6,navy)
				box("Respaldo",x,13.2+row*1.3,z+s*.8,26,1.4,.25,navy)
			end
		end
		for x=-48,48,16 do
			box("Ventanal",x,24,s*54,14,5,.3,white,false,Enum.Material.Neon)
			box("Travesaño",x,24,s*53.7,14,.2,.3,steel)
			for j=-1,1 do box("Marco",x+j*4,24,s*53.7,.18,5,.3,steel) end
		end
		local banner = box("Marcador",0,7,s*37.3,25,6,.3,navy)
		sign(banner,if s==1 then Enum.NormalId.Front else Enum.NormalId.Back,"LA SIESTA")
		for _,x in {-36,36} do box("Puerta",x,4,s*37.3,5,8,.25,rgb(140,75,45)) end
		-- Pitched metal roof, skylights, trusses and hanging downlights.
		local function roof(z) return 45-z*.2 end
		for i=0,10 do
			local z = i*5+2.5
			local light = i==3 or i==8
			piece("Cubierta",v(118,.36,5.12),CFrame.new(point(0,roof(z),s*z))*CFrame.Angles(s*math.atan(.2),0,0),
				if light then white else rgb(171,184,197),false,if light then Enum.Material.Neon else Enum.Material.Metal)
			box("Correa",0,roof(i*5)-.36,s*i*5,118,.45,.45,steel)
		end
		for x=-56,56,14 do
			beam(point(x,44,0),point(x,33,55*s),1,1.4,steel)
			box("Columna",x,26,54*s,1,16,1,steel)
			beam(point(x,26,54*s),point(x,36,38*s),.7,.7,steel)
			if x%28==0 then
				box("Cable",x,38,16*s,.12,6,.12,steel)
				local lamp = box("Foco",x,35,16*s,2,.35,2,white,false,Enum.Material.Neon)
				local l = Instance.new("PointLight")
				l.Range,l.Brightness,l.Parent = 48,1.3,lamp
			end
		end
	end
	model.Parent = workspace
	return model
end
return Gym
