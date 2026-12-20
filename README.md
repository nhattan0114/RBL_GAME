# Fortress Under Siege – Roblox Edition

Game thủ thành theo lưới, viết bằng Luau, bối cảnh châu Âu trung cổ. Giữ Lâu Đài qua 50 đêm bị vây hãm.

## Chạy game

1. Cài Roblox Studio và mở `Fortress.rbxlx`.
2. Bấm **Play** (F5), rồi bấm nút Chơi trên màn hình.

Bản đồ, công trình và lính được sinh bằng code khi server khởi động, nên Studio trông trống trước khi bấm Play.

Để lưu kỷ lục: publish place lên Roblox, rồi bật *Game Settings → Security → Enable Studio Access to API Services*. Khi chưa bật, game vẫn chơi được nhưng không lưu.

## Điều khiển

| Phím | Tác dụng |
| :--- | :--- |
| B | Đổi giữa thẻ Công trình và Quân lính |
| 1–0 | Chọn ô tương ứng trong thẻ đang mở (bấm lại để hủy) |
| Chuột trái | Đặt công trình hoặc lính; giữ và kéo để xây liên tiếp; bấm vào vật thể để xem, nâng cấp, bán |
| Giữ chuột trái rồi kéo khung | Chọn nhiều lính (giữ Shift để chọn thêm) |
| Chuột phải khi đang chọn lính | Điều quân tới đó; giữ và kéo để chọn luôn hướng nhìn |
| R | Xoay công trình 90°, hoặc xoay lính (sắp đặt hay đang chọn) 45° |
| X | Hủy, bỏ chọn (chuột phải cũng hủy khi đang đặt) |
| C / T | Điều chỉ huy / tập hợp toàn quân tới điểm chọn |
| G / F | Đức Tin / Ban Phước |
| WASD, Q/E, lăn chuột | Di chuyển, xoay, thu phóng camera |
| H | Đưa camera về Lâu Đài |
| V | Đổi giữa camera chỉ huy và camera nhân vật |

Cảm ứng: chạm để đặt, kéo để di chuyển, chụm để thu phóng. Cảm ứng chưa kéo khung chọn được, chỉ chọn từng lính.

## Sửa code

Mã nguồn nằm trong `src/`. Sau khi sửa, tạo lại file place (cần Python 3, không cần Rojo):

```powershell
python tools/build_place.py
```

Lệnh này ghi đè `Fortress.rbxlx`, nên đừng lưu chỉnh sửa trực tiếp vào file đó. Nếu dùng Rojo thì `default.project.json` đã sẵn sàng cho `rojo serve`.

- **Cân bằng:** sửa các file trong `src/ReplicatedStorage/Configs` (`UnitConfig` lính, `BuildingConfig` công trình, `WaveConfig` 50 đêm, `GameConfig` Lâu Đài, chỉ huy, thành ban đầu).
- **Mức tăng mỗi đêm:** `WaveConfig.GROWTH`. `"Add"` cộng thêm 1,25 / 1,5 / 1,75 lính mỗi đêm (đêm 50 có 86 lính). `"Multiply"` nhân dồn đúng nghĩa đen, đêm 50 sẽ là hàng tỉ lính nên số lính bị chặn ở 250 và không thể thắng hết.
- **Vàng:** `WaveConfig.REWARD_CAP_NIGHT` (đêm thưởng sáng ngừng tăng), `BOUNTY_FADE_NIGHT` và `BOUNTY_FINAL_SCALE` (vàng hạ địch giảm dần về cuối trận).
- **Tầm đánh:** 1 đơn vị tầm = `GameConfig.RANGE_UNIT` stud (mặc định 2).
- **Model riêng:** đặt Model cùng tên vào `ReplicatedStorage.Assets.Buildings` hoặc `.Units`; game dùng model đó thay cho model sinh bằng code. Lính đặt tên `Ally_<loại>` hoặc `Enemy_<loại>`, ví dụ `Ally_Archer`. Model cần PrimaryPart tên `Root`, neo (Anchored), nằm ở tâm sát mặt đất.
- **Âm thanh riêng:** đổi id trong `SoundConfig.lua` (`Effects` là tiếng hành động, `Ambience` là âm nền lặp).
- **Trại địch và trùm:** `WaveConfig.GateCount` (số trại mỗi đêm) và `BOSS_EVERY` (bao nhiêu đêm có Khổng Lồ).

## Test

`tests/run.lua` chạy game trong `Fortress.rbxlx` trên một bản mô phỏng API Roblox (cần Lua 5.3 trở lên):

```powershell
lua tests/run.lua
```

Mô phỏng kiểm tra logic, không kiểm tra hình ảnh, âm thanh, vật lý hay navmesh thật của Roblox. Để test chạy được bằng Lua thường, mã nguồn tránh cú pháp riêng của Luau (`+=`, `continue`, chú thích kiểu).

## Các module chính

| Phần | Nơi thực hiện |
| :--- | :--- |
| Bản đồ, cây cỏ, trại địch, hình Lâu Đài | `MapBuilder`, `Shapes` |
| Model công trình và lính | `AssetFactory`, `Shapes` |
| Xây, nâng cấp, thành gỗ ban đầu | `BuildingServer`, `CastleServer` |
| Mua và điều quân, chỉ huy và kỹ năng | `ArmyServer`, `CommanderServer`, `Buffs` |
| Chiến đấu và tìm đường | `CombatAI`, `TowerAI`, `Navigation` |
| Ngày, đêm, thời tiết | `GameManager`, `WaveManager`, `WeatherController` |
| Giao diện | `HUD`, `BuildMenu`, `BuildController` |
| Vàng, kỷ lục | `EconomyManager`, `DataManager` |

Chỉ `GameManager` là Script; các manager còn lại là ModuleScript. Máu lưu bằng Attribute, không dùng Humanoid. Thời tiết chỉ ảnh hưởng hình ảnh.
