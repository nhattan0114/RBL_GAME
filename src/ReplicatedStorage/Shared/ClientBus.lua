-- Trạng thái/sự kiện dùng chung giữa các LocalScript (chỉ require ở client).
local Signal = require(script.Parent.Signal)

local ClientBus = {
	BuildRequested = Signal.new(), -- (typeName) chọn/hủy công trình để đặt
	UnitRequested = Signal.new(), -- (typeName) chọn/hủy lính để mua
	OrderRequested = Signal.new(), -- ("Commander" | "Rally" | "Unit" | "Face" | tên kỹ năng cần chỉ điểm) chọn điểm đến, hướng nhìn hoặc nơi thi triển
	ModeChanged = Signal.new(), -- (mode, name): "None" | "Build" | "Recruit" | "Order"
	SelectionChanged = Signal.new(), -- (công trình | nil, {lính}) những gì đang được chọn
	Formation = "Square", -- đội hình đang chọn, xem GameConfig.Formations
	FormationRequested = Signal.new(), -- (formation) xếp lại nhóm lính đang chọn
	Notify = Signal.new(), -- (text, isError)
	Shake = Signal.new(), -- (độ mạnh, vị trí) rung camera
}

return ClientBus
