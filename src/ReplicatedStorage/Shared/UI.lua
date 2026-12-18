-- Hàm tiện ích dựng giao diện bằng code.
local UI = {}

UI.Colors = {
	Panel = Color3.fromRGB(32, 28, 26),
	Card = Color3.fromRGB(58, 49, 43),
	Text = Color3.fromRGB(245, 236, 220),
	Muted = Color3.fromRGB(186, 172, 152),
	Gold = Color3.fromRGB(255, 205, 80),
	Good = Color3.fromRGB(96, 168, 90),
	Bad = Color3.fromRGB(196, 72, 60),
	Accent = Color3.fromRGB(214, 140, 52),
}

function UI.Create(className, props, children)
	local instance = Instance.new(className)
	local parent = nil
	for key, value in pairs(props or {}) do
		if key == "Parent" then
			parent = value
		else
			instance[key] = value
		end
	end
	for _, child in ipairs(children or {}) do
		child.Parent = instance
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end

function UI.Corner(radius)
	return UI.Create("UICorner", { CornerRadius = UDim.new(0, radius or 8) })
end

function UI.Panel(props, children)
	local merged = { BackgroundColor3 = UI.Colors.Panel, BackgroundTransparency = 0.12, BorderSizePixel = 0 }
	for key, value in pairs(props) do
		merged[key] = value
	end
	local panel = UI.Create("Frame", merged, children)
	UI.Corner(10).Parent = panel
	return panel
end

function UI.Label(props)
	local merged = {
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextColor3 = UI.Colors.Text,
		TextSize = 16,
	}
	for key, value in pairs(props) do
		merged[key] = value
	end
	return UI.Create("TextLabel", merged)
end

function UI.Button(props, onActivated)
	local merged = {
		BackgroundColor3 = UI.Colors.Card,
		BorderSizePixel = 0,
		Font = Enum.Font.GothamBold,
		TextColor3 = UI.Colors.Text,
		TextSize = 16,
		AutoButtonColor = true,
	}
	for key, value in pairs(props) do
		merged[key] = value
	end
	local button = UI.Create("TextButton", merged)
	UI.Corner(8).Parent = button
	button.Activated:Connect(onActivated)
	return button
end

return UI
