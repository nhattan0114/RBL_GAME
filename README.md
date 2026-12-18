# Fortress Under Siege – Roblox Edition

Game thủ thành theo lưới, viết bằng Luau, làm theo tài liệu thiết kế `game.md`.

## Chạy game

1. Cài Roblox Studio và mở `Fortress.rbxlx`.
2. Bấm **Play** (F5), chọn Màn 1.

Bản đồ, công trình và lính được sinh bằng code khi server khởi động, nên Studio trông trống trước khi bấm Play.

Để lưu tiến trình: publish place lên Roblox, rồi bật *Game Settings → Security → Enable Studio Access to API Services*. Khi chưa bật, game vẫn chơi được nhưng không lưu.

## Điều khiển

| Phím | Tác dụng |
| :--- | :--- |
| 1–7 | Chọn công trình (bấm lại để hủy) |
| Chuột trái | Đặt công trình; giữ và kéo để xây liên tiếp; bấm vào công trình để nâng cấp/bán |
| R / X hoặc chuột phải | Xoay / hủy |
| G / F | Mưa Tên / Đốt mọi Hố Dầu |
| WASD, Q/E, lăn chuột | Di chuyển, xoay, thu phóng camera |
| V | Đổi giữa camera chỉ huy và camera nhân vật |

Cảm ứng: chạm để đặt, kéo để di chuyển, chụm để thu phóng.

## Sửa code

Mã nguồn nằm trong `src/`. Sau khi sửa, tạo lại file place (cần Python 3, không cần Rojo):

```powershell
python tools/build_place.py
```

Lệnh này ghi đè `Fortress.rbxlx`, nên đừng lưu chỉnh sửa trực tiếp vào file đó. Nếu dùng Rojo thì `default.project.json` đã sẵn sàng cho `rojo serve`.

- **Cân bằng:** sửa các file trong `src/ReplicatedStorage/Configs`.
- **Model riêng:** đặt Model cùng tên vào `ReplicatedStorage.Assets.Buildings` hoặc `.Units`; game dùng model đó thay cho model sinh bằng code. Model cần PrimaryPart tên `Root`, neo (Anchored), nằm ở tâm sát mặt đất.
- **Âm thanh riêng:** đổi id trong `SoundConfig.lua`.

## Test

`tests/run.lua` chạy game trong `Fortress.rbxlx` trên một bản mô phỏng API Roblox (cần Lua 5.3 trở lên):

```powershell
lua tests/run.lua
```

Mô phỏng kiểm tra logic, không kiểm tra hình ảnh, âm thanh, vật lý hay navmesh thật của Roblox. Để test chạy được bằng Lua thường, mã nguồn tránh cú pháp riêng của Luau (`+=`, `continue`, chú thích kiểu).

## Đối chiếu roadmap

| Giai đoạn | Nơi thực hiện |
| :--- | :--- |
| 1. Map, Keep, đặt theo lưới | `MapBuilder`, `BuildingServer`, `BuildController`, `GridUtil` |
| 2. Wave, AI địch, tháp | `WaveManager`, `CombatAI`, `Navigation`, `TowerAI` |
| 3. Vàng, HUD, nhà dân, doanh trại, hố dầu, nâng cấp/bán | `EconomyManager`, `BarracksServer`, `SkillServer`, `HUD`, `BuildMenu` |
| 4. Nhiều loại địch, hiệu ứng, hoạt ảnh, lưu tiến trình | `UnitConfig`, `EffectController`, `UnitAnimator`, `DataManager` |

## Khác với tài liệu thiết kế

- Chỉ `GameManager` là Script; các manager còn lại là ModuleScript, vì Script không `require` lẫn nhau được.
- Máu Nhà Chính và lính lưu bằng Attribute, không dùng Humanoid.
- Giao diện HUD và BuildMenu được dựng bằng code trong hai ScreenGui.
- Thêm Remote: `UseSkill`, `SelectStage`, `Effect`, `Notify`.
