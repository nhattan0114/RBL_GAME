-- Các khối hình trơn dùng để dựng model: hộp, trụ đứng, cầu, elip, nón, mái dốc.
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
