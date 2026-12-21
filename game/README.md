# Bida Sim — bản Godot (iOS / Android / PC)

Game dùng **Godot 4.8** để vẽ và điều khiển. Vật lý là **lõi Rust `crates/pool-core`**, nối
trực tiếp vào game qua GDExtension `crates/pool-godot` (lớp `PoolSim`), không đi qua WASM.

```
game/
  project.godot        cấu hình (renderer Mobile, màn ngang, MSAA 2×)
  bida.gdextension     khai báo thư viện Rust cho từng nền tảng
  build-native.sh      build lõi Rust → game/bin/
  scenes/main.tscn
  scripts/main.gd           vòng chơi: ngắm, lực, đánh, phát lại bản ghi của lõi
  scripts/table_builder.gd  dựng bàn từ đúng hình học Table của lõi
crates/pool-godot/     cầu nối Rust ↔ Godot (không sửa pool-core)
```

## Chạy trên máy Mac (lần đầu)

1. Cài Godot 4.8 (bản thường, không phải .NET): https://godotengine.org/download
2. Cài Rust: `curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh`
3. Build lõi cho máy Mac rồi mở project:
   ```bash
   ./game/build-native.sh
   ```
   Mở Godot → Import → chọn `game/project.godot` → bấm ▶.

## Đưa lên iPhone

1. Build lõi cho iOS:
   ```bash
   ./game/build-native.sh ios
   ```
2. Trong Godot: **Editor → Manage Export Templates → Download and Install** (bản 4.8).
3. **Project → Export → Add… → iOS**, điền:
   - *App Store Team ID*: Team ID trong tài khoản Apple Developer
   - *Bundle Identifier*: ví dụ `vn.<tên-bạn>.bidasim`
4. **Export Project** ra một thư mục (ví dụ `game/export/ios`), mở file `.xcodeproj` bằng Xcode.
5. Cắm iPhone, chọn máy trong Xcode → ▶ Run.

Nếu Xcode báo không tìm thấy `libpool_godot`: kiểm tra `game/bin/libpool_godot.ios.dylib` đã có
(bước 1) và đã chạy lại Export sau khi build.

## Trên Windows (máy dev)

```bash
./game/build-native.sh
/c/Users/Admin/tools/godot/Godot_v4.8-stable_win64_console.exe --path game
```
Tự kiểm tra không cần nhìn: `... --path game -- --screenshot=out.png --shot_at=1.0`
(tự phá bi, chụp màn hình ở giây 1.0 rồi thoát). `--seed=N` chọn thế xếp bi.

## Điều khiển

| Việc | Chuột (PC) | Cảm ứng |
|---|---|---|
| Ngắm (toàn bàn) | kéo chuột trái trên bàn | kéo một ngón trên bàn |
| Góc ngắm sau bi cái | phím **V** hoặc nút *Góc ngắm* | nút *Góc ngắm* |
| Xoay hướng ngắm tinh (góc ngắm) | kéo trái/phải (giữ Shift: tinh hơn), ←/→ | kéo ngang |
| Điểm đánh (xoáy) | kéo chấm đỏ trên ô bi cái (góc trái dưới), nhấp đúp = về tâm | như chuột |
| Nâng cơ | thanh dọc cạnh ô bi cái, ↑/↓ | thanh dọc |
| **Kéo cơ để đánh** | trong góc ngắm: giữ **chuột phải** kéo xuống rồi đẩy lên; hoặc dùng ô *KÉO CƠ* bên phải | ô *KÉO CƠ*: vuốt xuống để lùi cơ, đẩy lên qua điểm bắt đầu để đánh |
| Chế độ dễ | nút *Thanh lực* → thanh lực + nút ĐÁNH (Space) | như chuột |
| Camera toàn bàn | kéo chuột phải xoay, cuộn để thu phóng | — |

Lực đánh = tốc độ tay lúc đẩy qua bi (đo trong ~60 ms cuối, chỉ phần đang đẩy tới),
giới hạn 0,25–10 m/s. Độ nâng không thể thấp hơn mức lõi tính để cơ không chạm băng/bi.
Test đo lực: `godot --headless --path game --script res://tests/stroke_test.gd`.
