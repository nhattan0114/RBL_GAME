-- Trạng thái/sự kiện dùng chung giữa các LocalScript (chỉ require ở client).
local Signal = require(script.Parent.Signal)

local ClientBus = {
	BuildRequested = Signal.new(), -- (typeName) chọn/hủy công trình để đặt
	UnitRequested = Signal.new(), -- (typeName) chọn/hủy lính để mua
	OrderRequested = Signal.new(), -- ("Commander" | "Rally" | "Unit") chọn điểm đến cho quân
	ModeChanged = Signal.new(), -- (mode, name): "None" | "Build" | "Recruit" | "Order"
	SelectionChanged = Signal.new(), -- (model | nil) công trình hoặc lính đang được chọn
	Notify = Signal.new(), -- (text, isError)
}

return ClientBus
