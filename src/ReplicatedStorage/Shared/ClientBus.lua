-- Trạng thái/sự kiện dùng chung giữa các LocalScript (chỉ require ở client).
local Signal = require(script.Parent.Signal)

local ClientBus = {
	BuildRequested = Signal.new(), -- (typeName | nil) chọn/hủy công trình để đặt
	SkillRequested = Signal.new(), -- (skillName) bắt đầu ngắm hoặc kích hoạt kỹ năng
	ModeChanged = Signal.new(), -- (mode, name): "None" | "Build" | "Skill"
	SelectionChanged = Signal.new(), -- (model | nil) công trình đang được chọn
	Notify = Signal.new(), -- (text, isError)
}

return ClientBus
