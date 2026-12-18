# Fortress Under Siege – Tóm tắt dự án và hướng dẫn chạy

Game Roblox thủ thành bối cảnh châu Âu trung cổ: xây thành, mua lính, nâng cấp Lâu Đài và cầm cự qua 50 đêm.

## 1. Chạy trên máy mới

**Cần có:** Windows hoặc macOS, [Roblox Studio](https://create.roblox.com/) đã đăng nhập tài khoản Roblox, và Git. Chỉ để chơi thì không cần Python, Lua hay Rojo.

1. Lấy mã nguồn (kho riêng tư thì tài khoản GitHub phải được cấp quyền):

   ```powershell
   git clone https://github.com/nhattan0114/RBL_GAME.git
   ```

   Máy đã clone từ trước thì vào thư mục dự án và chạy:

   ```powershell
   git pull
   ```

2. Mở `Fortress.rbxlx` bằng Roblox Studio.
3. Bấm **Play** (F5), rồi bấm nút Chơi trên màn hình.

Trước khi bấm Play, Studio trông trống. Đó là bình thường: bản đồ, công trình và lính được code tạo ra khi game chạy.

**Lưu kỷ lục:** publish place lên Roblox, rồi bật *Game Settings → Security → Enable Studio Access to API Services*. Chưa bật thì vẫn chơi được, chỉ không lưu.

### Khi gặp lỗi

| Hiện tượng | Cách xử lý |
| :--- | :--- |
| Vẫn thấy bản cũ sau khi pull | Đóng place trong Studio, mở lại `Fortress.rbxlx` |
| Git báo xung đột ở `Fortress.rbxlx` | Xử lý xung đột trong `src/` trước, rồi chạy `python tools/build_place.py` để tạo lại file |
| Cảnh báo `[DataManager]` về DataStore | Chưa bật API Services như trên, không ảnh hưởng việc chơi |
| Game không chạy đúng | Mở *View → Output* trong Studio và xem dòng lỗi màu đỏ |

## 2. Điều khiển

| Phím | Tác dụng |
| :--- | :--- |
| B | Đổi giữa thẻ Công trình và Quân lính |
| 1–0 | Chọn ô trong thẻ đang mở |
| Chuột trái | Đặt công trình hoặc lính, giữ và kéo để xây liên tiếp, bấm vào vật thể để xem và nâng cấp |
| R | Xoay công trình |
| X hoặc chuột phải | Hủy |
| C / T | Điều chỉ huy / tập hợp toàn quân |
| G / F | Đức Tin / Ban Phước |
| WASD, Q/E, lăn chuột | Di chuyển, xoay, thu phóng camera |
| V | Đổi camera |

## 3. Nội dung game

### Lính

| Lính | Sát thương | Máu | Giá | Đặc điểm |
| :--- | ---: | ---: | ---: | :--- |
| Nông Dân | 12 | 40 | 10 | Rẻ, cầm chân địch |
| Lính Giáo | 25 | 90 | 30 | x1,5 sát thương lên kỵ binh |
| Lính Kiếm Khiên | 20 | 150 | 40 | Đỡ 60% mũi tên, khó bị đẩy lùi |
| Cung Thủ | 40 | 60 | 50 | Tầm 16 |
| Kỵ Binh | 30 | 130 | 80 | Nhanh |

Lính cao cấp mạnh gấp 1,75 lần, mở khi Lâu Đài đạt cấp 3: Dân Binh Tự Vệ, Vệ Binh Trường Kích, Hiệp Sĩ Khiên Thép, Xạ Thủ Hoàng Gia, Kỵ Sĩ Thập Tự.

Phe địch có thêm Xe Công Thành (400 máu, 50 sát thương công trình) từ đêm 5 và Xe Công Thành Bọc Thép (750 máu, 100 sát thương) từ đêm 20.

### Công trình

| Công trình | Máu | Giá |
| :--- | ---: | ---: |
| Tường gỗ / đá | 400 / 800 | 8 / 20 |
| Cổng gỗ / đá | 500 / 1000 | 25 / 60 |
| Tháp cung gỗ / đá | 300 / 600 | 60 / 160 |

- **Nhà Dân:** sinh vàng, tối đa 6 nhà.
- **Trường Cung Thủ:** 5 cấp, từ cấp 4 chọn nhánh Sát thương hoặc Tấn công nhanh.
- **Trường Bộ Binh:** 5 cấp, từ cấp 4 chọn nhánh Tấn công hoặc Phòng thủ.

### Lâu Đài

| Cấp | Giá nâng | Máu | Số lính tối đa |
| ---: | ---: | ---: | ---: |
| 1 | – | 1500 | 15 |
| 2 | 300 | 2200 | 24 |
| 3 | 800 | 3200 | 34 |
| 4 | 2000 | 5000 | 46 |
| 5 | 4500 | 9000 | 60 |

### Chỉ huy

Có 10 cấp, mỗi cấp giảm hồi chiêu.

- **Đức Tin:** lính và tháp +10% tốc độ đánh, +30% sát thương trong 15 giây. Hồi chiêu 50 giây, ở cấp 10 còn 25 giây.
- **Ban Phước:** hồi 30% máu cho lính trong phạm vi 6 quanh chỉ huy. Hồi chiêu 45 giây, ở cấp 10 còn 20 giây.

### 50 đêm

Đêm 1 có 10 lính. Mỗi đêm cộng thêm 1,25 lính (tới đêm 10), 1,5 (tới đêm 30), rồi 1,75 (tới đêm 50); đêm 50 có 86 lính. Máu và sát thương của địch tăng theo cùng tỉ lệ. Địch đến từ tối đa 4 trại quanh bản đồ. Thời tiết đổi ngẫu nhiên và chỉ ảnh hưởng hình ảnh.

## 4. Sửa code

| Thư mục / file | Nội dung |
| :--- | :--- |
| `src/ReplicatedStorage/Configs` | Chỉ số lính, công trình, từng đêm, Lâu Đài, âm thanh |
| `src/ServerScriptService` | Luật chơi, chiến đấu, bản đồ, model |
| `src/StarterGui`, `src/StarterPlayerScripts` | Giao diện, điều khiển, hiệu ứng, thời tiết |
| `tools/build_place.py` | Ghép `src/` thành `Fortress.rbxlx` |
| `tests/` | Test tự động |

Sửa trong `src/`, sau đó tạo lại file place (cần Python 3, không cần cài thêm thư viện):

```powershell
python tools/build_place.py
```

Lệnh này ghi đè `Fortress.rbxlx`, nên đừng sửa trực tiếp trong Studio rồi lưu vào file đó. Nhớ commit cả `src/` lẫn `Fortress.rbxlx`, nếu không máy khác pull về vẫn mở ra bản cũ.

Chạy test (không bắt buộc, cần Lua 5.3 trở lên):

```powershell
lua tests/run.lua
```

## 5. Tình trạng kiểm tra

- 41/41 test đạt trên bản mô phỏng API Roblox, gồm một bot thắng đủ 50 đêm. Lần chạy này dùng một trình chạy Lua tạm bằng Node.js không nằm trong kho; chưa chạy bằng lệnh `lua` ở trên.
- Chưa chạy thử trong Roblox Studio thật. Cần kiểm tra thêm ở đó: ánh sáng, thời tiết, âm thanh, tìm đường và độ mượt.

Chi tiết kỹ thuật hơn có trong [README.md](README.md).
