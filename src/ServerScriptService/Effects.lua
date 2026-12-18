-- Gửi hiệu ứng hình ảnh/âm thanh và thông báo cho client. Không ảnh hưởng logic game.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local Effects = {}

function Effects.Play(kind, data)
	Remotes.Effect:FireAllClients(kind, data)
end

function Effects.Notify(player, text, isError)
	Remotes.Notify:FireClient(player, text, isError == true)
end

function Effects.NotifyAll(text)
	Remotes.Notify:FireAllClients(text, false)
end

return Effects
