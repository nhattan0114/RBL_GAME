-- Trạng thái/sự kiện dùng chung giữa các LocalScript (chỉ require ở client).
local Signal = require(script.Parent.Signal)

local ClientBus = {
	BuildRequested = Signal.new(), -- (typeName) chọn/hủy công trình để đặt
	UnitRequested = Signal.new(), -- (typeName) chọn/hủy lính để mua
	OrderRequested = Signal.new(), -- ("Commander" | "Rally" | "Unit" | "Face") chọn điểm đến hoặc hướng nhìn cho quân
	ModeChanged = Signal.new(), -- (mode, name): "None" | "Build" | "Recruit" | "Order"
	SelectionChanged = Signal.new(), -- (công trình | nil, {lính}) những gì đang được chọn
	Notify = Signal.new(), -- (text, isError)
	Shake = Signal.new(), -- (độ mạnh, vị trí) rung camera
}

return ClientBus
