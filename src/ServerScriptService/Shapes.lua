-- Các khối hình trơn dùng để dựng model: hộp, trụ đứng, cầu, elip, nón, chóp, mái dốc, đầu nhân vật.
-- Mọi hàm trả về Part đã neo. cframe là tâm khối, trừ Cone (tâm đáy).
local Shapes = {}

local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- hình trụ của Roblox nằm dọc trục X

local function finish(part, parent, name, size, cframe, color, material)
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Anchored = true
	part.CanTouch = false
	part.Parent = parent
	return part
end

function Shapes.Box(parent, name, size, cframe, color, material)
	return finish(Instance.new("Part"), parent, name, size, cframe, color, material)
end

-- Trụ đứng theo trục Y của cframe.
function Shapes.Cylinder(parent, name, diameter, height, cframe, color, material)
	local part = finish(Instance.new("Part"), parent, name, Vector3.new(height, diameter, diameter),
		cframe * UPRIGHT, color, material)
	part.Shape = Enum.PartType.Cylinder
	return part
end

function Shapes.Ball(parent, name, diameter, cframe, color, material)
	local part = finish(Instance.new("Part"), parent, name, Vector3.new(diameter, diameter, diameter),
		cframe, color, material)
	part.Shape = Enum.PartType.Ball
	return part
end

-- Khối elip: kích thước ba chiều khác nhau.
function Shapes.Egg(parent, name, size, cframe, color, material)
	local part = finish(Instance.new("Part"), parent, name, size, cframe, color, material)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	return part
end

-- Đầu nhân vật kiểu Roblox cổ điển kèm khuôn mặt, nhìn về -Z.
function Shapes.Head(parent, name, height, cframe, color, faceless)
	local part = finish(Instance.new("Part"), parent, name, Vector3.new(height * 2, height, height), cframe, color)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Head
	mesh.Scale = Vector3.new(1.25, 1.25, 1.25)
	mesh.Parent = part
	if not faceless then
		local face = Instance.new("Decal")
		face.Name = "Face"
		face.Face = Enum.NormalId.Front
		face.Texture = "rbxasset://textures/face.png"
		face.Parent = part
	end
	return part
end

-- Chóp bốn mặt, đáy vuông. cframe là tâm đáy.
function Shapes.Pyramid(parent, name, width, height, cframe, color, material)
	local half = Vector3.new(width / 2, height, width / 2)
	for index = 0, 3 do
		finish(Instance.new("CornerWedgePart"), parent, name, half,
			cframe * CFrame.Angles(0, index * math.pi / 2, 0) * CFrame.new(-width / 4, height / 2, width / 4), color, material)
	end
end

-- Nêm: mặt đứng ở phía +Z, dốc xuống phía -Z.
function Shapes.Wedge(parent, name, size, cframe, color, material)
	return finish(Instance.new("WedgePart"), parent, name, size, cframe, color, material)
end

-- Mái nón xếp từ nhiều lớp trụ mỏng.
function Shapes.Cone(parent, name, diameter, height, cframe, color, material, slices)
	slices = slices or 8
	for index = 0, slices - 1 do
		local width = diameter * (1 - (index + 0.35) / slices)
		Shapes.Cylinder(parent, name, width, height / slices,
			cframe * CFrame.new(0, height * (index + 0.5) / slices, 0), color, material)
	end
end

-- Mái dốc hai bên, sống mái dọc trục X. cframe là tâm đáy mái.
function Shapes.Gable(parent, name, size, cframe, color, material)
	local half = Vector3.new(size.X, size.Y, size.Z / 2)
	Shapes.Wedge(parent, name, half, cframe * CFrame.new(0, size.Y / 2, -size.Z / 4), color, material)
	Shapes.Wedge(parent, name, half,
		cframe * CFrame.new(0, size.Y / 2, size.Z / 4) * CFrame.Angles(0, math.pi, 0), color, material)
end

return Shapes
