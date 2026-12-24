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
| Chuột trái | Đặt công trình hoặc lính; giữ và kéo để xây liên tiếp; bấm vào vật thể để xem, nâng cấp, bán |
| Giữ chuột trái rồi kéo khung | Chọn nhiều lính (giữ Shift để chọn thêm) |
| Chuột phải khi đang chọn lính | Điều quân tới đó; giữ và kéo để chọn luôn hướng nhìn |
| R | Xoay công trình 90°, hoặc xoay lính (sắp đặt hay đang chọn) 45° |
| X | Hủy, bỏ chọn (chuột phải cũng hủy khi đang đặt) |
| C / T | Điều chỉ huy / tập hợp toàn quân |
| G / F | Đức Tin / Ban Phước |
| N | Mở thẻ Anh hùng |
| Z | Thánh Nhân (cần có Gonbal) |
| M | Thiên Thạch (cần có Bát Vòng), rồi bấm vào nơi muốn thả |
| Y | Trường Chắn (cần có Logard) |
| K | Đổi đội hình vuông / tam giác |
| WASD, Q/E, lăn chuột | Di chuyển, xoay, thu phóng camera |
| H | Đưa camera về Lâu Đài |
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

**Pháp Sư** (35 sát thương, 55 máu, giá 90, tầm 16, phím `-`): cầu lửa nổ lan bán kính 3, mỗi đòn tốn 20 mana; tối đa 100 mana, hồi 4 mana mỗi giây.

**Hồi máu:** lính tự hồi 1 máu mỗi giây, Lính Kiếm Khiên và Hiệp Sĩ Khiên Thép hồi 2. Chỉ huy và địch không tự hồi.

**Va chạm và đội hình:** các đơn vị không đi xuyên qua nhau. Chọn từ 2 lính trở lên thì đổi được đội hình vuông hoặc tam giác (mũi nhọn phía trước), bộ binh luôn đứng trước cung thủ.

**Cung thủ trên tường:** Cung Thủ và Xạ Thủ Hoàng Gia đứng được trên tường gỗ và tường đá (không gồm cổng, tháp), mỗi đoạn một người. Bấm vào mặt tường khi mua hoặc khi điều quân. Lính cận chiến địch không với tới họ mà phải phá tường.

### Anh hùng (bản 0.3)

Mỗi người chơi có tối đa một mỗi loại, không tính vào quân số, chết thì phải mua lại. Hào quang không cộng dồn và không tác dụng lên chính anh hùng.

| Anh hùng | Sát thương | Máu | Giá | Nội tại | Kỹ năng |
| :--- | ---: | ---: | ---: | :--- | :--- |
| Thánh Kỵ Sĩ Gonbal | 150 | 2000 | 300 | Phạm vi 8: quân ta nhận ít hơn 15% sát thương, gây thêm 20%, hồi máu gấp đôi. Bản thân hồi 3% máu mỗi giây | Thánh Nhân: quân ta trong phạm vi 20 bất tử 2 giây, hồi chiêu 40 giây |
| Bát Vòng Pháp Sư | 30 | 1200 | 350 | Phạm vi 10: pháp sư hồi mana nhanh gấp đôi và gây thêm 40% sát thương; quân ta nhận ít hơn 30% sát thương phép | Thiên Thạch: 16 viên rơi trong 3 giây xuống vùng rộng 20, mỗi viên 70 sát thương bán kính 4, hồi chiêu 45 giây |
| Khiên Hiệp Sĩ Logard | 80 | 3000 | 400 | Phạm vi 10: quân ta có thêm 100 máu tối đa, nhận ít hơn 10% sát thương | Trường Chắn: tấm chắn rộng 10 trước mặt cản mọi đòn đánh xa của địch trong 6 giây, hồi chiêu 30 giây |

Trường chắn đi và xoay theo Logard, chỉ cản đạn bay từ phía trước. Ra vào vùng nội tại thì lính giữ nguyên tỉ lệ máu.

Tài liệu thiết kế không ghi: giá, số viên và sát thương thiên thạch, hồi chiêu, tầm đánh, bán kính nổ, mức hồi mana và toàn bộ chỉ số Pháp Sư. Của Logard thì chưa ghi giá, tốc độ, thời gian, hồi chiêu và kích thước trường chắn. Đó là số tạm, cần chơi thử để chỉnh. Còn 1 anh hùng chưa có mô tả.

Phe địch có thêm Xe Công Thành (400 máu, 50 sát thương công trình) từ đêm 5 và Xe Công Thành Bọc Thép (750 máu, 100 sát thương) từ đêm 20. Mỗi 10 đêm có một **Khổng Lồ** (850 máu, 32 sát thương, nhân theo đêm): đập đất trúng mọi lính và công trình quanh nó.

Lính mới đặt quay mặt về trại địch đối diện. Lính còn sống ở lại qua các đêm, được hồi máu và về đúng vị trí, hướng đã đặt. Khi địch đã ra hết và chỉ còn vài tên, lính rảnh tự truy kích.

### Công trình

| Công trình | Máu | Giá |
| :--- | ---: | ---: |
| Tường gỗ / đá | 400 / 800 | 8 / 20 |
| Cổng gỗ / đá | 500 / 1000 | 25 / 60 |
| Tháp cung gỗ / đá | 300 / 600 | 60 / 160 |
| Tháp máy bắn đá (3 cấp) | 700 / 900 / 1200 | 220, nâng 260 / 480 |

- **Tháp Máy Bắn Đá:** ném đá trúng cả nhóm địch, không bắn được địch áp sát.
- **Nhà Dân:** sinh vàng và tăng giới hạn lính thêm 1 / 2 / 3 theo cấp, tối đa 10 nhà (tối đa +30 lính).
- **Trường Cung Thủ:** 5 cấp, từ cấp 4 chọn nhánh Sát thương hoặc Tấn công nhanh.
- **Trường Bộ Binh:** 5 cấp, từ cấp 4 chọn nhánh Tấn công hoặc Phòng thủ.

### Lâu Đài

| Cấp | Giá nâng | Máu | Số lính tối đa |
| ---: | ---: | ---: | ---: |
| 1 | – | 1500 | 15 |
| 2 | 300 | 2200 | 24 |
| 3 | 800 | 3200 | 34 |
| 4 | 1700 | 5000 | 46 |
| 5 | 3500 | 9000 | 60 |

### Chỉ huy

Có 10 cấp, mỗi cấp giảm hồi chiêu.

- **Đức Tin:** lính và tháp +10% tốc độ đánh, +30% sát thương trong 15 giây. Hồi chiêu 50 giây, ở cấp 10 còn 25 giây.
- **Ban Phước:** hồi 30% máu cho lính trong phạm vi 6 quanh chỉ huy. Hồi chiêu 45 giây, ở cấp 10 còn 20 giây.

### 50 đêm

Đêm 1 có 10 lính. Mỗi đêm cộng thêm 1,25 lính (tới đêm 10), 1,5 (tới đêm 30), rồi 1,75 (tới đêm 50); ngoài ra số lính, máu và sát thương được nhân thêm dần tới +20% ở đêm 50 (104 lính). Máu và sát thương của địch tăng theo cùng tỉ lệ. Từ đêm 12 có pháp sư địch. Trại xuất quân được bốc thăm mỗi ngày và báo trước trên màn hình: 1 trại tới đêm 10, 2 trại tới đêm 20, sau đó 3 trại. Thời tiết đổi ngẫu nhiên và chỉ ảnh hưởng hình ảnh.

Quân của mỗi đêm chia thành 3 đợt cách nhau 30 giây, trùm ở đợt cuối. Địch đi thẳng từ trại tới Lâu Đài: không đi vòng tìm khe hở, không đuổi theo lính, chỉ đánh những gì vừa tầm và phá công trình chắn đường.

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

- 75/75 test đạt trên bản mô phỏng API Roblox, gồm một bot thắng đủ 50 đêm. Lần chạy này dùng một trình chạy Lua tạm bằng Node.js không nằm trong kho; chưa chạy bằng lệnh `lua` ở trên.
- Trận bot trong bộ test dùng hạt giống ngẫu nhiên cố định. Sau bản cập nhật hồi máu, va chạm, 3 đợt và địch đi thẳng: bot thắng quá dễ, dư hơn 42.000 vàng, nên đã cân bằng lại: địch mạnh dần tới +20% số lính và +20% máu, sát thương ở đêm 50; pháp sư địch từ đêm 12; Nhà Dân trả vàng mỗi 15 giây thay vì 10. Bot giờ biết mua anh hùng: thắng 3/4 trận (thua ở đêm 30), còn khoảng 500 vàng ở đêm 49. Mức +30% đã thử: chỉ thắng 1/5. Các số ở mục 6 là của bản cũ.
- Chưa xem trong Studio: hình tường 5 x 5, cung thủ trên tường, hiệu ứng thiên thạch, nút đội hình.
- Đã chơi thử trong Roblox Studio (bản thử cho sẵn vàng): công trình và lính mới, quây khung chọn, điều quân, xoay bằng R, Khổng Lồ, đêm quang và đêm mưa bão, lính ở lại sau đêm, anh hùng và Pháp Sư qua hai đêm đầu (đặt quân, hào quang, thanh mana, kỹ năng Thánh Nhân). Chưa thử: giữ chuột phải rồi kéo để chọn hướng, nghe âm thanh, đêm 21–50, nhiều người chơi, cảm ứng, anh hùng ở các đêm sau. Logard đã thử một đêm toàn cung thủ: mua, model, +100 máu cho lính gần, trường chắn cản tên; chưa thử với phép và ở các đêm sau.

## 6. Cân bằng vàng (phương án A)

**Cập nhật:** sau khi thêm 10 nhà dân, máy bắn đá, trùm và trại bốc thăm, các số sau đã đổi so với phương án A bên dưới: Nhà Dân 6/8/10 vàng; Lâu Đài cấp 4 và 5 giá 1700 và 3500; bounty còn 5% ở đêm 50; lính cao cấp của địch nhiều hơn một chút về cuối. Bot vẫn thắng 3/4 trận, nhưng khi đã mua hết nâng cấp (khoảng đêm 35) thì vàng lại dư: 12.000–16.000 lúc thắng. Cần thêm chỗ tiêu vàng cuối trận.

**Trạng thái:** phương án A được chốt trước đợt cập nhật trên; các bảng dưới là số liệu lúc đó. Cột "Trước đây" là số cũ.

**Mục tiêu:** người chơi đủ vàng để chơi nhưng phải cân nhắc từng lựa chọn xây dựng.

### Vấn đề

- Đêm 1–20 vốn đã khá căng. Giảm đều mọi nguồn vàng ngay từ đêm 1 làm bot thua ở đêm 13 và 20.
- Từ khoảng đêm 24, bot đã mua gần hết nâng cấp trong khi thu nhập vẫn tăng, nên cuối trận dư khoảng 43.000 vàng.
- Chỉ giảm nửa bounty vẫn dư khoảng 29.000 vàng. Cuối trận, mỗi đêm bounty cho khoảng 1.300 vàng, Nhà Dân 800, thưởng sáng và thuế 800, nên phải chỉnh cả ba nguồn.

### Các phương án

| | Trước đây | A: căng vừa (đã chọn) | B: dễ thở hơn | C: rất khắc nghiệt |
| :--- | :--- | :--- | :--- | :--- |
| Bounty | 100% cả trận | Giảm đều từ đêm 20, còn 10% ở đêm 50 | Từ đêm 20, còn 25% | Từ đêm 10, còn 20% |
| Nhà Dân cấp 1/2/3 (vàng mỗi 10 giây) | 6/10/15 | 6/8/9 | 6/8/9 | 6/7/8 |
| Thưởng sáng: 70 + 10 × số đêm | Tăng mãi | Dừng ở 170 (đêm 10) | Dừng ở 190 (đêm 12) | Dừng ở 170 (đêm 10) |
| Thuế Lâu Đài cấp 2/3/4/5 | 40/90/160/260 | 40/60/70/80 | 40/70/90/100 | 30/50/60/70 |
| Vàng còn lại khi thắng | ~43.700 | 800–3.500 | 4.100–10.000 | ~500 |
| Bot thắng | 1/1 trận | 3/4 trận (thua ở đêm 20) | 2/2 trận | 1/4 trận |

Bounty của mỗi lính được làm tròn, tối thiểu 1 vàng.

### Mức tăng lính

Giữ nguyên 1,25 / 1,5 / 1,75. Máu và sát thương của địch tăng theo cùng hệ số, nên chỉ chỉnh nhẹ là khó hơn nhiều. Hai mức đã thử, đều có 86 lính ở đêm 50:

| Mức tăng | Kết quả |
| :--- | :--- |
| 1,25 / 1,75 / 1,5 | Vàng A: thua ở đêm 50. Vàng B: thua ở đêm 23 |
| 1,25 / 2 / 1,25 | Vàng A: thua ở đêm 19 |

### Chỉnh ở đâu

| Giá trị | File |
| :--- | :--- |
| Trần thưởng sáng `REWARD_CAP_NIGHT`; bounty `BOUNTY_FADE_NIGHT`, `BOUNTY_FINAL_SCALE` | `WaveConfig.lua` |
| `income` của Nhà Dân | `BuildingConfig.lua` |
| `tax` của Lâu Đài | `GameConfig.lua` |

**Việc còn lại:** chơi thử trong Roblox Studio, chú ý đêm 18–28 là đoạn bot hay thua. Sau đó mới xét lại mức tăng lính.

### Lưu ý

- Số trận mô phỏng còn ít và bot chơi theo kịch bản cố định, nên kết quả chỉ để tham khảo.
- Với A và B, nâng Nhà Dân lên cấp 3 tốn 180 vàng mà chỉ thêm 1 vàng mỗi 10 giây, nên chỉ có lời nếu nâng sớm. Có thể cần giảm giá nâng cấp này.

Chi tiết kỹ thuật hơn có trong [README.md](README.md).
