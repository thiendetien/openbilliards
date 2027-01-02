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
  scripts/match_flow.gd     trận đấu: ván, lượt, tỉ số; trọng tài là crates/pool-rules
  scripts/ai_player.gd      máy đánh (diễn cú đánh; phần tính ở crates/pool-godot/src/ai.rs)
  scripts/online.gd         đấu với bạn qua mạng (net_link.gd: đường truyền; máy chủ ở relay/)
  scripts/game_menu.gd      menu chính, cài đặt trận, tạm dừng, cài đặt
  scripts/menu_tile.gd      ô có hình của menu; option_tile.gd: ô chỉnh một thứ bằng hai mũi tên
  scripts/slant.gd          hình bình hành phát sáng của mọi nút và ô
  scripts/game_settings.gd  lưu lựa chọn (user://settings.cfg), mức đồ họa Thấp/Vừa/Cao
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

Preset iOS đã có sẵn trong `export_presets.cfg` (iPhone + iPad, iOS 15+, màn ngang theo
`project.godot`). Muốn làm hết bằng dòng lệnh thay cho bước 3–5:
```bash
godot --headless --path game --export-debug iOS export/ios/BidaSim.ipa   # chỉ sinh project Xcode
cd game/export/ios
xcodebuild -project BidaSim.xcodeproj -scheme BidaSim -configuration Debug \
  -destination "id=<UDID trong xcodebuild -showdestinations>" -allowProvisioningUpdates \
  DEVELOPMENT_TEAM=<Team ID> CODE_SIGN_STYLE=Automatic build
xcrun devicectl device install app --device <tên/ID máy> <DerivedData>/Build/Products/Debug-iphoneos/BidaSim.app
```
Đổi Team ID / Bundle ID trong preset nếu ký bằng tài khoản khác. Icon tạm: `assets/icon.png`.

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

**PC — góc nhìn thứ nhất, con trỏ chuột ẩn** (Esc: menu tạm dừng):

| Thao tác | Việc |
|---|---|
| Rê chuột ngang | ngắm (giữ Shift: ngắm tinh), ←/→ chỉnh 0,05° |
| Rê chuột dọc | nghiêng góc nhìn |
| **Giữ chuột trái** (hoặc S) — kiểu *Đẩy cơ* | kéo chuột về phía mình để lùi cơ, rồi đẩy ra: tốc độ tay = lực |
| **Giữ chuột trái** — kiểu *Kéo-thả* (phím **T** đổi kiểu) | kéo về càng xa càng mạnh, thả nút chuột là đánh. Nửa thanh là cú vừa, ba phần tư là cú mạnh, đoạn cuối dành cho phá bi (`DRAG_*` trong `stroke_pad.gd`, cảm ứng cũng vậy) |
| **[** / **]** | giảm / tăng độ nhạy lực |
| **Giữ chuột phải** (hoặc E) + rê chuột | chỉnh áp phê (điểm đánh trên bi cái), thả ra thì giữ nguyên, đánh xong tự về giữa bi. Đang giữ chuột trái kéo cơ cũng được: cơ đứng yên chờ, nhả chuột phải thì kéo tiếp |
| **Giữ R** + rê chuột dọc | nâng / hạ cơ (↑/↓) |
| **1 / 2 / 3** | cơ đánh / cơ phá / cơ nhảy |
| **Giữ V** + rê chuột | nhìn quanh bàn, thả ra thì về sau cơ |
| Rê chuột khi bi đang chạy | ngang: quay đầu nhìn quanh, dọc: nâng hạ góc nhìn |
| Được đặt bi tự do | rê chuột để dời bi cái, giữ chuột phải (hoặc V) để xoay góc nhìn, bấm chuột trái để đặt |
| Lăn chuột | phóng to / thu nhỏ |
| Giữ nút giữa (hoặc K), đưa về phía lỗ, thả | gọi lỗ |
| Tab | nháy: đổi qua lại giữa góc cơ và toàn bàn (ở toàn bàn, nhấp lên bàn để ngắm vào điểm đó). Giữ: nhìn thẳng từ trên đỉnh xuống, thả ra về góc cũ, hướng ngắm không đổi |
| B | đặt lại bi cái khi được đặt bi tự do |
| P | gọi đẩy bi (push-out) sau cú phá |
| X | xem lại cú vừa rồi: 1×/½×/¼×, góc 1–4, ←/→ tua, Cách để dừng |
| Z | luyện tập: đánh lại cú vừa rồi |
| L | luyện tập: tự xếp bi (kéo bi; kéo ra ngoài bàn để bỏ) |
| F | luyện tập: xếp lại bi, làm lại bài tập |
| C | đổi màu nỉ |
| F3 | FPS và số liệu cú đánh |
| H | ẩn / hiện bảng hướng dẫn |

**Cảm ứng**
- Một ngón trên bàn: rê ngang để ngắm (kéo chậm: ngắm tinh), rê dọc để nghiêng góc nhìn. Ở toàn bàn: chạm vào đâu ngắm vào đó, vuốt để xoay bàn.
- Hai ngón chỉ để zoom: tách ra để cúi sát bi, chụm lại để đứng lên (không tự nhảy ra toàn bàn, muốn xem thì bấm icon). Ở toàn bàn: phóng to đúng chỗ giữa hai ngón. Hai ngón không làm lệch hướng ngắm.
- Đang đặt bi: chạm vào bi rồi kéo, bi đi theo ngón tay (kéo ra sát mép màn hình thì cảnh trôi theo); vuốt chỗ khác để đi quanh bi, vuốt dọc để cúi xuống hay nhìn từ trên.
- Cây cơ ở mép phải: kéo xuống rồi thả là đánh, đẩy ngược lên hết rồi thả là bỏ. Dùng được khi ngón khác còn trên bàn. Đang đặt bi mà kéo cơ thì bi đứng luôn tại chỗ.
- Icon dưới trái: menu (toàn bàn ở ngay trên nó), xem lại, tua, đánh lại; dưới phải: cơ, nâng cơ, điểm đánh (chạm để mở bảng lớn).
- Nút mỗi bên gộp thành một khối liền (`scripts/tool_block.gd`; ô trên iPhone nhỏ hơn iPad), hai hàng luôn đủ ô. Trong trận bốn ô, được đặt bi hay đẩy bi thì nút đó thay chỗ Tua; luyện tập tám ô.

Cài đặt → Kiểu đánh → *Thanh lực* là chế độ dễ. Test thao tác: `godot --path game --script res://tests/touch_test.gd -- --device=ipad --mode=practice` (và `--device=iphone`).
Chơi thử với mọi thứ đã mở: nhấp đúp `ChoiThuFull.bat` (`tools/trial.mjs`): nick thử đã đăng nhập vào máy chủ chạy trên máy này, lưu riêng ở `%USERPROFILE%\BidaSimThu`, không đụng nick thật. Mở hai lần thì có hai nick để đánh Online với nhau. `--full` không có tác dụng trong bản xuất.

Chơi thử bản cảm ứng trên PC: nhấp đúp `ChoiThuCamUng.bat` (hoặc thêm `-- --device=ipad`, `-- --device=iphone`): cửa sổ đúng tỉ lệ máy, chuột thay ngón tay (cửa sổ iPhone phóng giao diện 1,15 lần như máy thật, `UiKit.fit_phone`; thông báo lỗi và lượt trên iPhone hiện đúng chỗ bảng điểm để không che bi), lăn chuột thay chụm hai ngón, cài đặt lưu riêng.

Tự kiểm tra điều khiển PC: `godot --path game -- --selftest` (đẩy cơ) và `-- --selftest --drag` (kéo-thả).
Lực đánh = tốc độ tay lúc đẩy qua bi (đo trong ~60 ms cuối, chỉ phần đang đẩy tới),
giới hạn 0,1–10 m/s; cơ đứng sẵn cách bi 1,5 cm nên đẩy nhẹ tới là đánh, thả nút khi tay đang đẩy cũng là đánh, Shift khi đẩy = nửa lực. Độ nâng không thể thấp hơn mức lõi tính để cơ không chạm băng/bi.
Test đo lực: `godot --headless --path game --script res://tests/stroke_test.gd`.

## Không có trợ giúp ngắm

Không tia ngắm, không bi ma, không đường bi chạy, và lõi nối (`PoolSim`) cũng không có hàm nào trả
về đường đó: đánh như ngoài đời, và sau này chơi với người khác thì không có gì để bật lên mà gian lận.

## Máy đánh

Máy không có vật lý riêng: mỗi cú nó cân nhắc đều được lõi chạy thử nhiều lần, kèm sai số tay
của cấp đó, rồi chọn cú có kết quả trung bình tốt nhất. Cấp thấp ngắm lệch hơn và không tính
bi sau. Máy không
tính trước cú vào lỗ qua băng (`lucky`), và mỗi băng bi cái chạm trước khi tới bi thì tay lệch thêm `rail_deg`. Năm cấp nằm ở `LEVELS` trong `crates/pool-godot/src/ai.rs`. Đo lại sau khi chỉnh:
`cargo test --release --manifest-path crates/pool-godot/Cargo.toml ladder -- --ignored --nocapture`.

## Luyện tập

9 bi và 10 bi một mình (`--mode=solo`, `--game=ten`): đủ luật, một người đánh cả ván; trượt hay lỗi thì thêm một lượt, giữ kỷ
lục ít lượt nhất. `MatchFlow.solo` trả lượt về cho người chơi sau mỗi cú; không có đẩy bi (cần đối thủ).
10 bi vẫn phải gọi lỗ; bi vào mà không gọi thì nằm luôn dưới lỗ và tốn một lượt. Mỗi thể thức một kỷ lục riêng.

**Đánh đền 3-6-9** (`scripts/den_369.gd`): luật 9 bi, nhưng tính điểm: bi 3 ăn 1, bi 6 ăn 2, bi 9 ăn 3 (chọn được 4).
**Ăn rùa** bi 3, 6, 9 (tùy chọn `lift`, mặc định "Nhặt lên"): bi đặt lại, không có điểm, chỉ đánh tiếp nếu còn bi khác vào. Không phải rùa là bi nhỏ nhất vào thẳng,
hoặc bi đã gọi vào đúng lỗ đã gọi (cộng bi, đánh băng); cú phá và cú đẩy bi không xét. Chọn "Tính điểm" thì rùa cũng ăn. Phạm lỗi mà rơi bi 3, 6 thì đối thủ được điểm; ba lỗi liên tiếp thì mất ván và đền bi 9. Vào bi 9 ngay cú phá ăn
trọn cả ba. Phạm lỗi mà rơi bi 9: đặt lại, hoặc thua ván và đền bi 9 (tùy chọn). Hết ván mà có người đủ điểm thì xong trận,
bằng điểm thì đánh thêm ván. Chỉ có điểm, không có tiền. Có ở đấu máy, hai người một máy và chơi mạng.

**10 bi** (`tenball-v1`, luật WPA): đánh từ bi nhỏ, bi 10 vào cuối cùng mới thắng, vào sớm thì đặt lại. Mọi cú phải gọi lỗ.
**8 bi** (`eightball-v2`, tùy chọn trong `MatchFlow.EIGHT`): ăn rùa vẫn tính, riêng bi 8 phải đúng lỗ; bi 8 vào ngay cú phá là
thắng; phá quá nhẹ thì phá lại; hết giờ ba lần liên tiếp thì thua ván. Bi vào thẳng thì khỏi gọi, trọng tài tự hiểu
(`ai::obvious`: không dội băng, không qua bi khác). Còn lại bấm *Gọi lỗ* (`scripts/call_picker.gd`, phím K) rồi chạm bi và lỗ.
PC: giữ nút giữa chuột (hoặc K), bàn hiện từ trên xuống, đưa chuột về phía lỗ rồi thả ra; lăn chuột đổi bi, chuột phải thôi.
10 bi mà vào bi không gọi thì đối thủ chọn ai đánh tiếp. Các thể thức khai báo ở `MatchFlow.GAMES`.

**Đánh lại** (nút, phím Z) có trong mọi chế độ luyện tập: bàn, lượt, lỗi, điểm về như trước cú đánh, và ván hay
bài đó không tính kỷ lục. **Tua** (nút, phím cách) có ở mọi chế độ trừ Online, ở đó cũng không có Xem lại: bi chạy nốt trong 0,3 giây rồi dừng.

Đánh tự do (xếp bi tùy ý) và 4 thế bi tính điểm từ dễ đến khó (hàng bi, chữ L, zíc zắc, vòng tròn), giữ kỷ lục từng thế; trượt là
hết lượt, mỗi thế 3 lượt. Khai báo trong `DRILLS` của `scripts/practice.gd`, hình chụp bằng `tools/blender/menu_photos.py`.
*Hai người một máy* cũng nằm trong trang Luyện tập.

**Tập ngắm** (`scripts/aim_marks.gd`, chỉ trong đánh tự do, bài tập tính điểm và chơi một mình, tắt sẵn): *điểm chết* là chấm
nhỏ trên bi đang chĩa cơ vào, chạm đúng đó thì bi vào lỗ có vòng đỏ. Lõi tính (`crates/pool-godot/src/dead_spot.rs`) với
áp phê đang đặt và một cú lực vừa 2,4 m/s. Chạm lỗ khác (PC: phím N) để đổi lỗ. Đường vào
lỗ có bi khác cản thì chấm vẫn hiện, màu vàng: đó là chỗ phải chạm nếu bi kia không nằm đấy. *Laser* là vạch đỏ cắt dọc
chính viên bi đó, chĩa thẳng về lỗ. PC: phím D, G. Hiện một trong hai thì bài tập hay ván đó không tính kỷ lục.

## Thống kê

Không còn trang để xem (chủ dự án bỏ), nhưng vẫn đếm: xu cần, sau này rank dùng được.
`scripts/stats.gd`, chỉ tính các trận đấu với máy (hai người chơi và luyện tập không tính),
lưu ở `user://stats.cfg`. Tỉ lệ vào bi = số cú có bi vào lỗ hợp lệ / số cú đánh, không kể cú
phá và cú đẩy bi. "Dọn bàn một lượt" = thắng ván ngay trong lượt đầu tiên mình đứng bàn.

## Giải đấu

`scripts/cup.gd`: năm giải loại trực tiếp 8 người (3 vòng), giải sau khó hơn và chỉ mở khi đã
vô địch giải trước. Vô địch thì được cơ (`CUES` trong `cue_parts.gd`) và nỉ (`cloth_picker.gd`),
chỉ khác hình thức, không cho lợi thế. Hoàng gia là thưởng của Giải toàn quốc, Rồng lửa của
Giải vô địch; các cây có hoa văn còn lại chọn được ngay. Giải đang đánh dở lưu ở `user://cups.cfg`; trận bỏ
giữa chừng thì đánh lại từ đầu. Tên đối thủ là biệt danh tự đặt.

Mỗi giải có sân riêng (`hall`), người chơi chỉ chọn màu nỉ, và nhánh đấu riêng: đang dở giải này vẫn vào được giải khác.
Trang "Giải đấu" bày năm cúp, chưa thắng thì đen. Cúp dựng bằng Blender (`assets/cups/0..4.webp`):

```
python game/tools/blender/trophy_marks.py marks
blender -b --python game/tools/blender/trophy.py -- marks out
```

Cơ xếp từ 1 đến 10 sao (`CueParts.CUES`). Càng nhiều sao thì đầu ngọn càng nhẹ, đánh áp phê càng ít bạt. Lực và áp phê cây nào cũng như nhau.

## Tiếng trên iPad và điện thoại

Loa nhỏ gần như không phát được dưới 300 Hz, mà băng, bi rơi và tiếng lăn nằm gần hết ở đó. `python game/tools/small_speakers.py`
làm từ chính các bản thu đó ra `assets/sfx/small/` (thêm họa âm để tai tự nghe ra tiếng trầm); `sound_bank.gd` dùng chúng khi `GameSettings.mobile()`,
qua bus `Hand` (nén, nâng tiếng nhỏ), tiếng lăn to nhỏ ở `ROLL_SMALL`, chỉ giữ 170–430 Hz và không qua bus nén, không thì nghe xèo xèo. Đổi tiếng bi thì chạy lại. PC không đổi gì.

## Tiếng ngoài tiếng bi

`scripts/ui_sound.gd` tự nghe mọi nút trong game (loại nút quyết định tiếng; meta `sfx` để đổi, "" để tắt) và có
`UiSound.play("foul")` cho chuyện trên bàn: phạm lỗi, đặt bi, đạt bài tập, vô địch giải, 5 giây cuối khi chơi mạng.
Xếp bi, thắng, thua cố ý không có tiếng.
Tiếng nút tắt được ở Cài đặt, "Tiếng menu". Tiếng lấy từ các gói CC0 (`assets/sfx/CREDITS.md`):
`python game/tools/ui_sfx.py <thư mục gói>` cắt lại theo `PICK`, thêm `trang.html` thì ra trang nghe thử để chọn.

## Xếp bi

Luôn là bi 1 trên chấm, không có gì để chọn. 10 bi: bi 10 ở giữa, bi 2 và bi 3 ở hai góc sau. 8 bi không dùng phin.
`crates/pool-godot/src/rack.rs` xếp bi, `scripts/rack_film.gd` vẽ tấm phin đen dưới khung bi, 9 bi và 10 bi chung một tấm. Phin chỉ để
nhìn, bi không chịu ảnh hưởng, và mất đi khi cú phá xong.

## Phòng đấu

Chơi Online thì cả hai máy dùng phòng và màu nỉ của người mở phòng (trận Rank: người ngồi ghế đầu), gửi trong `hello`. Vào bàn rồi thì phòng và nỉ khóa lại, ở mọi chế độ: không có nút hay phím nào đổi giữa chừng, đừng thêm lại.
Có năm phòng. Phòng và màu nỉ chọn ngay ở trang tạo trận (`GameMenu._setup`), luyện tập và giải thì ở màn "Chọn bàn" (`GameMenu.choose_table`), không nằm trong
Cài đặt; thử nhanh bằng `--hall=studio|street|hanoi|emerald|red|club`. Ảnh nhỏ của từng phòng chụp lại bằng
`godot --path . --script res://tools/hall_pictures.gd`.
Sửa phòng nào thì chụp lại luôn cảnh mà bi soi: `godot --path . --script res://tools/hall_mirrors.gd`
(ra `assets/halls/around_*.webp`). Dấu dùng trên nỉ và vết tay trên thành bàn vẽ bằng `python tools/wear.py`;
đậm nhạt chỉnh ở `WORN` (`table_builder.gd`) và `cast` (`ball_shadow.gdshader`).

**The Studio** (mặc định) – `scripts/studio.gd` + `assets/studio/`: ánh sáng tính trước bằng Blender Cycles rồi in
vào bề mặt, nên có bóng mềm và sáng dội mà máy chỉ việc hiện ảnh. Sàn, khán đài và rèm mỗi thứ một ảnh; giàn sắt,
băng rôn, ghế lưu ánh sáng theo đỉnh. Muốn sửa phòng thì sửa `tools/blender/studio.py` rồi chạy trong `game/`:

```bash
python tools/blender/studio_art.py                                         # chữ và hình in trên băng rôn, màn hình
blender -b --python tools/blender/studio.py -- look anh.png wide eye side  # xem nhanh vài góc
BAKE_K=0.12 BAKE_TMP=<thư mục> blender -b --python tools/blender/studio.py -- bake   # nướng nháp; bỏ BAKE_K: bản nét
python tools/blender/studio_pack.py <thư mục>                              # thành ảnh cho game
blender -b --python tools/blender/studio.py -- film <thư mục>              # thứ các vật bóng phản chiếu
python tools/blender/film.py <thư mục>
godot --headless --path . --script res://tools/film.gd -- <thư mục> studio # → seen.res
```

Năm phòng Studio, Hanoi, Emerald, Velvet Theatre, Nine Ball Club dùng chung một cách hiện (`Hall.baked`, `film_hall.gdshader`): ánh sáng giữ nguyên như Blender
tính rồi mới lên màu. Phòng nào cũng có đủ hai bước nướng và `film` như trên. Độ sáng nhất của từng ảnh ghi ở hai nơi, phải khớp nhau:
`FILM` trong `studio_pack.py` và `BRIGHT` trong script của phòng. Hàng ghế sau bàn cố ý cho tối bớt (`STANDS`) để không rối mắt lúc ngắm.

**Mỗi phòng một bàn** (`TABLES`, `LIT`, `PLATE` trong `main.gd`; kiểu dáng ở `STYLES` trong `tools/blender/build_table_modern.py`): Studio `arch`, Nine Ball Club `prism`
(khối vát trên bệ tám cạnh, viền bạc), Emerald `wedge` (sơn xám, chân chữ V), Rainy Street `oak` (gỗ xám, thùng liền, chân đĩa), Hanoi `taper` (đen, góc vát
màu sâm panh, chân choãi), Velvet Theatre `column` (óc chó, chân tiện, ốp đồng). Chỉ khác phần vỏ: nỉ, băng, lỗ trùng nhau từng điểm nên dùng chung ảnh sáng
`light_arch_*_cloth.webp`. Sửa một bàn: dựng lại (`… build_table_modern.py -- prism`) → `table_light.gd -- out` → `table_light.py` → `table_light_pack.py` →
`table_light.gd -- in` → nướng lại sàn của phòng vì bóng chân bàn in trên đó → `hall_pictures.gd`. Dáng bàn tự thiết kế, không in tên hay logo hãng nào.

Bàn của Studio: gỗ đen, ốp góc mạ crôm, bốn chân nối vòm. Lòng bàn, băng và lỗ vẫn là
hình học của lõi, hai bàn cùng kích thước. Dựng lại bằng `blender -b --factory-startup --python
../tools/blender/build_table_modern.py -- arch`, rồi nướng lại phòng vì bóng bàn in trên sàn. Crôm và gỗ đen là loại 5, 6
trong `shaders/table.gdshader`. Phin xếp bi: `scripts/rack_film.gd` + `shaders/rack_film.gdshader`.

Máy quay phim là `scripts/intro.gd`: mỗi cảnh (`TAKES`) có đường đi, ống kính, chỗ lấy nét; ghép lại thành cuộn (`REELS`):
mở game, đầu trận, sau menu, quanh bàn lúc chọn phòng. Chạm hay bấm phím bất kỳ để bỏ qua (riêng phim mở game: lần đầu phải xem hết, `game/film_seen`), tắt ở Cài đặt → Hình và tiếng.
Xóa phông tắt ở mức đồ họa Thấp (trừ phim mở game).
Góc ảnh tối dần là `shaders/vignette.gdshader`.

Trên PC phim mở đầu **dựng thẳng** theo mức đồ họa của máy, luôn đúng một cảnh: The Studio, nỉ xám nhạt, cơ thường, số trên bi quay một kiểu (`FILM_*` trong `main.gd`), nét hơn mọi bản phim.
Trên điện thoại và iPad thì **phát phim quay sẵn** ở mức Ultra (`assets/film/`, 1080p, bốn dải ngang, mỗi dải một luồng giải mã), 3D tắt hẳn. Đổi cảnh, bàn, cú đánh hay The Studio thì quay lại:
`GODOT=… FFMPEG=… sh tools/film_opening.sh <thư mục>` (chạy chậm hơn phim nhiều lần). Nhạc, tiếng bi, tên game và viền đen vẫn thêm lúc phát.
Bản xuất cho PC (preset `Windows`) bỏ phim và tiếng cho loa nhỏ ra, PC không dùng tới. Cần tải Export Templates của Godot 4.8 trước, rồi trong `game/`:

```bash
mkdir -p export/windows
godot --headless --path . --export-release Windows export/windows/BidaSim.exe
```
Đừng nén Theora bằng ffmpeg trên Windows: hình vỡ mà không báo lỗi.

Phim mở đầu (23,5 giây) cắt theo nhạc `assets/music/opening.ogg`, 120 nhịp một phút: dồn căng, phá, ba bi chết liên tiếp,
máy lao tới con 9 thì nhạc sập, phòng tối dần (`Hall.dusk`), chỉ còn tiếng nền trầm dâng lên, con 9 rơi thì đèn và nhạc bừng lại, tên game hiện ở tiếng chốt.
Tiếng vút và tiếng nền trộn sẵn trong file nhạc (`tools/film_music.sh`). Mọi cú là cú thật của lõi, luôn y như nhau (`scripts/film_shots.gd`:
khung bi, chỗ đặt bi, hướng, lực; mỗi cú một bàn riêng). Đổi một số là ra cú khác, phải dò lại; đổi độ dài một cảnh thì bi rơi lệch nhịp.
Đừng hãm chậm lúc bi chạm: nhìn thành khựng hình. Gỗ đen của thành băng chỉ bóng loáng trong phim này
(`TableBuilder.set_gloss`), lúc chơi thì dịu lại cho đỡ rối mắt. Trước khi chiếu, vài cảnh của phòng người chơi chọn được vẽ thử sau màn chờ
(`warming`), để lúc vào bàn máy đã nạp xong mọi thứ.

**Hanoi** – `scripts/hanoi.gd` + `assets/hanoi/`: nhà thi đấu lớn, thảm đỏ trong vòng thành in chữ bo tròn, hai vách in lớn có
cầu thang trắng, khán đài hai màu ghế, giàn đèn đỏ, trần sao. Hình in tự làm (`hanoi_scenes.py` dựng cảnh 3D, `hanoi_art.py` ghép chữ): không dùng tên giải,
logo nhà tài trợ hay ảnh cơ thủ có thật. Làm lại, y như Velvet Theatre:
`ball_skins.py <thư mục>` → `hanoi_scenes.py -- <thư mục>` (Blender) → `hanoi_art.py <thư mục>` → `hanoi.py` (Blender) → `studio_pack.py <thư mục> hanoi`.
Chữ in trong mọi phòng, và tên phòng, đều bằng tiếng Anh.
Phòng tối, đèn dồn vào bàn. Bàn có ánh sáng riêng theo hai dàn đèn: `table_light.py -- <thư mục> arch banks` → `table_light_pack.py <thư mục> arch_banks` (Emerald dùng chung).

**Rainy Street** – `scripts/street.gd` + `assets/street/`: quán bida nhỏ trong nhà ống, cửa cuốn mở ra phố đang mưa. Mưa, giọt nước trên
đường và quạt trần chuyển động bằng shader/code; sửa phòng xong phải chạy lại
`hall_mirrors.gd -- street` (bi soi phòng). Đèn bàn là hai chụp tròn. Màu lên đúng như Blender: ánh sáng giữ nguyên, qua bảng `film.res` (AgX), còn đồ bóng và nền soi `seen.res`
(`shaders/film.gdshaderinc`). Dãy quán bên kia đường là một tấm ảnh (`shops.webp`, gốc ở `tools/blender/pictures/`, ghép bằng `street_shops.py`; nguồn: `assets/street/PICTURES.md`).
Quầy và tủ mát ở cuối phòng cũng là một tấm ảnh (`bar.webp`, `street_bar.py` làm dịu), trải lên khối thật trong `street.py` để nhìn nghiêng vẫn có chiều sâu.
Bàn ghế nhựa tự dựng trong `tools/blender/plastic.py` (ánh sáng lưu ở đỉnh: đừng để đỉnh nào nằm khuất dưới chi tiết khác, sẽ thành vết đen).
Làm lại: `street_art.py` → `street_shops.py` → `street_bar.py` → (xe máy: `scooter.py`, nguồn ở `models/README.md`) → `street.py -- bake` (Blender, có `BAKE_TMP`; `PICTURES="road"`: chỉ nướng lại ảnh đó và đồ nhỏ)
→ `studio_pack.py <thư mục> street`; `street.py -- film <dir>` → `film.py <dir>` → `film.gd -- <dir>`; so với `street.py -- look`.

**Ánh sáng tính sẵn cho bàn** – phòng có tên trong `LIT` (`main.gd`): cả bàn là một lưới `assets/table/lit_*.res` với ảnh sáng
`light_*.webp` (đỏ: đèn, xanh lá: nỉ hắt lại, xanh dương: độ thoáng). Cách làm lại ghi ở đầu `tools/table_light.gd`.

**Emerald Arena** – `scripts/emerald.gd` + `assets/emerald/`: sân truyền hình tối, thảm gân xám nâu, vành bàn có màn hình LED xanh lá và
nẹp đèn trắng, hai ghế da, hai máy quay, khán đài chìm trong tối. Tên và hình trên màn hình tự đặt, tự vẽ. Gân thảm vẽ bằng code
(`Emerald._ribs`). Làm lại: `emerald_art.py` → `emerald.py -- bake` (Blender, có `BAKE_TMP`) → `studio_pack.py <thư mục> emerald`.
Ánh sáng dồn vào giữa bàn, nỉ ánh lên khi nhìn xiên, bóng quanh chân bi và phông nhòe sau bàn: `scripts/look.gd`, mỗi phòng một mức.
Phông nhòe vẽ riêng ở ít điểm ảnh hơn rồi đặt sau bàn (`scripts/backdrop.gd`), nhòe mờ dần từ giữa ra; đừng quay lại bộ nhòe của engine, nét mảnh bị tách đôi như hoa mắt (chủ dự án chê), vật liệu mới trên bàn nhớ cho một chỗ trong `Look.FIRST`: thứ nằm trước vẽ trước, không thì GPU tính màu cho cả thứ bị che.
Nhòe bật tắt trong Cài đặt (`video/soft_hall`), bật sẵn; bật hay tắt tốn như nhau. Mức Thấp không có nhòe. Tiếng: mọi thứ trừ nhạc đi qua bus `SFX`, mặc định 50%.
Trên điện thoại và iPad, `scripts/steady.gd` giữ 60 hình/giây: chỗ nào đuối thì bớt điểm ảnh của phần 3D từng nấc 8% (thấp nhất 68%), nhớ riêng cho từng phòng và mức tới khi tắt game. Đồng hồ FPS hiện "3D 84%" khi đang bớt. Ultra ở đó dùng shader `_high` (ít mẫu hơn, `Look.full()`).

**Mức Ultra** (chỉ PC, người chơi tự chọn, Tự động không bao giờ lên tới): vẽ 1800 dòng rồi thu lại (màn 4K thì vẽ đúng 4K), nỉ có sợi lông (`tools/ultra_skins.py`),
bi được chiếu bằng đèn đúng cỡ thật, che sáng và soi lẫn nhau, soi cả cây cơ. Mỗi thứ là một shader riêng (`*_ultra.gdshader`,
chung phần `.gdshaderinc` với bản thường) nên điện thoại không phải nạp. RTX 3060, màn 1440p: khoảng 11 ms một khung hình.
Thành bàn là gỗ có vân và lỗ thớ, kim loại xước mịn, miệng lỗ bọc da có chỉ khâu (`table_ultra.gdshader`, `liner_ultra.gdshader`).
Cây cơ (`cue_ultra.gdshader`): thớ gỗ, chỉ quấn, da cán, kim loại tiện, soi bi và phòng; phần soi dùng chung với bi ở `mirror.gdshaderinc`.
Mọi thứ riêng của Ultra nằm trong `assets/ultra/`. Từ 2027-01-01 bản iOS cũng có (vẽ đúng cỡ màn hình, không tự chọn).

Để trong trận không khựng, mọi thứ có thể hiện ra sau này (ba loại cơ, cơ của máy, khuôn xếp bi, chấm và laser, chữ, bảng thắng) được vẽ trước một lượt sau màn khởi động và lúc vào bàn (`_rehearse` trong `main.gd`, tối đa 1,5 giây). Thêm thứ gì chỉ hiện giữa trận thì thêm vào đó. Cả sáu phòng có ánh sáng bàn và sàn nét gấp đôi. Sửa bàn hay phòng thì làm lại:
`BAKE_FINE=1` rồi chạy `table_light.py -- <thư mục> <bàn> <đèn>` và `<phòng>.py -- bake` (`BAKE_FINE`: chỉ nướng sàn),
`table_light_pack.py <thư mục> <bàn>_<đèn> fine`, `studio_pack.py <thư mục> <phòng> fine`, import với mipmap bật.
**Mức Cao** dùng lại gần hết đồ của Ultra (`Look.rich`, `Look.bright`): gỗ, da, sợi nỉ thì máy nào cũng có; bi, cơ, bóng đổ và ánh sáng nét gấp đôi
chỉ trên PC, bằng shader `*_high` (cùng mã với `*_ultra`, ít mẫu hơn: `QUICK`). RTX 3060, màn 1440p, lúc ngắm: Cao cũ 1,9–2,2 ms, Cao mới 2,2–2,5 ms, Ultra 2,7 ms.

Sửa phòng nào thì chụp lại ảnh của phòng đó: `tools/hall_mirrors.gd -- emerald`, rồi `tools/hall_pictures.gd -- emerald`.

**Velvet Theatre** – `scripts/theatre.gd` + `assets/theatre/`: nhà hát nhung đỏ tám cạnh, thảm đỏ rượu viền vàng, thành gỗ óc chó
có đèn dưới nẹp, lan can đồng, bảy hàng ghế nhung chìm trong tối, rèm có đèn hắt, vành đèn đồng treo cao. Làm như The Studio:
dựng và nướng ánh sáng bằng Blender, chạy trong `game/`:

```bash
python tools/blender/theatre_art.py                                           # vân gỗ, chữ vàng, màn hình
blender -b --python tools/blender/theatre.py -- look anh.png wide eye side    # xem nhanh
BAKE_TMP=<thư mục> blender -b --python tools/blender/theatre.py -- bake
python tools/blender/studio_pack.py <thư mục> theatre
```

Ánh sáng của bàn tính theo khung đèn vuông (`table_light.py … arch frame`).

Phần dùng chung của các phòng (vật liệu, gom khối, ghế, nướng) ở `tools/blender/hall_kit.py`.

**Nine Ball Club** – `scripts/club.gd` + `assets/club/`: quán bida lớn lúc đêm, bàn mình chơi ở giữa, ba bàn khác dưới
đèn đã hạ, ghế da bò dọc tường, tranh tường xanh, giá cơ, quầy bar, trần ô vuông. Tranh, nan gỗ và thảm vẽ bằng code
(`tools/club_art.py`). Tường cố ý mờ và tối (`soft`, `dim` trong `club.gd`) để không rối mắt lúc ngắm; đèn và trần biến mất
khi camera lên cao hơn. Bàn dùng ánh sáng khung đèn vuông như Velvet Theatre. Làm lại: `club_art.py` →
`club.py -- bake` (Blender, có `BAKE_TMP`) → `studio_pack.py <thư mục> club`. Ai từng chọn Blue Arena thì được chuyển sang phòng này.

## Thông số vật lý

Hàm `equip` trong `crates/pool-godot/src/lib.rs` chọn thông số cho lõi:
- **Băng**: dùng loại đi kèm bàn trong danh mục. Loại mặc định của lõi bật ngắn hơn bàn thật ~0,6 nút.
- **Nảy thấp**: bi nảy dưới 12 mm coi như nằm trên nỉ, để cú rất mạnh không nhảy qua mép băng.

Một chỗ trong lõi đã sửa, `sim/event_loop.rs`: trước đây bi chạm băng khi hở nỉ dù chỉ 0,1 mm bị ép
xuống mặt đá rồi hất bay khỏi bàn; giờ bi thấp hơn mép băng bật như bi đang lăn.

## Điểm đánh, bi sát băng

`crates/pool-godot/src/cues.rs`: cơ gần như nằm ngang (tối đa 5°). Băng hay bi khác nằm dưới cơ thì đầu cơ
**tự lên cao trên mặt bi** như ngoài đời, hết chỗ lên (0,6 R) mới phải nâng đuôi cơ. Người chơi đã đặt điểm
đánh thì đầu cơ ở đúng chỗ đó và đuôi cơ **tự nâng** cho vừa (`_aim_changed`, `tip_set` trong `main.gd`); chạm đúp
vào hình bi thì về lại như cũ. Máy đánh vẫn theo quy tắc đầu cơ lên cao. Bi cái cách băng dưới 5 cm, cú 6 m/s: trước đây 81 %
bay khỏi bàn (cơ bị nâng tới 39° mà vẫn đánh giữa tâm), giờ 0 %.

## Ba loại cơ

| Cơ | Khi nào | Khác gì |
|---|---|---|
| Cơ đánh | mặc định | |
| Cơ phá | tự lấy ra ở cú phá | cùng lực tay, bi đi nhanh hơn 7 % (tối đa vẫn 31 dặm/giờ), đánh lệch tâm thì bi lệch hướng gấp đôi |
| Cơ nhảy | phím 3 hoặc nút | dài 1,02 m, nặng 260 g, tự nâng sẵn 40°; bi đi chậm hơn 16 %; cây duy nhất nhảy được khi nâng cao |

Phím 1/2/3 lấy cây nào cũng được ở mọi cú, đánh xong thì tự về cơ thường. Ba mẫu cơ trong
`scripts/cue_stick.gd` là mẫu tạm, dựng bằng code. Thông số lấy từ danh mục của lõi (`break_phenolic`, `jump_phenolic`),
`cues.rs` quy đổi lực tay. Cơ nhảy qua bi cách 30 cm ở 40°: lực tay từ 3 m/s; quá mạnh dễ bay khỏi bàn.

Cơ dài (cơ đánh, cơ phá) nặng gấp đôi cơ nhảy, chạm xong còn chạy tới nên đè bi lại: nâng quá 4° là độ nảy
bớt dần, từ 9° còn 56 %, từ 30° bớt tiếp, từ 45° còn 30 % (`HELD` trong `cues.rs`, ước lượng). Kéo bi sát băng, cơ nâng 10–20°, đánh mạnh
thì bi nhún 1–4 cm (trước đây tới 12 cm). Nâng 30° đánh hết lực mới bay cao hơn viên bi (8,5 cm). Nâng cơ cũng hết chỗ vung tay: từ 15° lực tối đa giảm dần, 45° trở lên còn 4,5 m/s (`ARM` trong `main.gd`).

## Test

```bash
cargo test --release --manifest-path crates/pool-godot/Cargo.toml
godot --path game --script res://tests/match_test.gd   # một trận toàn cú ngẫu nhiên
godot --path game --script res://tests/ai_test.gd      # máy đấu với máy
godot --path game --script res://tests/practice_test.gd   # bài tập, đánh lại, xếp bi
godot --headless --path game --script res://tests/stats_test.gd   # phép đếm thống kê
godot --headless --path game --script res://tests/wallet_test.gd  # xu, lý lịch cơ
godot --headless --path game --script res://tests/account_test.gd # gộp tiến trình của hai máy
node relay/test.mjs                                               # máy chủ: đăng nhập, xu, quyền truy cập
godot --headless --path game --script res://tests/cup_test.gd     # nhánh đấu, mở giải, phần thưởng
godot --path game --script res://tests/replay_test.gd     # xem lại cú vừa rồi
```
`physics_test.rs` so vật lý trong game với công thức và số đo thật (trượt/lăn, xoáy, ném bi, bật băng,
miệng lỗ, cú phá, 3000 cú ngẫu nhiên). In số ra: thêm `physics_test -- --nocapture --test-threads 1`.

Các test không ghi `--headless` cần mở cửa sổ (màu bi được vẽ lúc chạy).
Mở thẳng một chế độ: `-- --mode=practice|hotseat|ai|home|cups|bracket` (`--ai=1..5` chọn cấp máy).

## Cơ chế đánh bằng chuột — dựa trên đâu

Không đoán: lấy theo cách các game/dự án mô phỏng đã công bố.

| Nguồn | Cơ chế | Dùng trong game |
|---|---|---|
| pooltool (`ani/modes/stroke.py`, `objects/cue/render.py`) — dự án gốc của lõi vật lý | chuột tương đối, vị trí cơ = cộng dồn dy × độ nhạy, kẹp tốc độ mỗi khung; **đánh khi đầu cơ chạm bi**; V0 = tốc độ trung bình 0,1 s trước khi chạm; đòi ≥ 0,3 s nhịp lùi để loại chạm vô tình | cơ đi theo tay 1:1, đánh khi chạm bi |
| Virtual Pool 4 (VP4 Mouse Setup) | lấy mẫu chuột 500–1000 Hz, *Accum Time* + **Velocity Best Fit** (khớp đường thẳng qua các mẫu), thông số *Shooting* | tốc độ = độ dốc bình phương tối thiểu trong 50 ms cuối của đoạn đang đẩy tới |
| ShootersPool (changelog 1.9) | RAW input, lấy mẫu 5–10 ms, tích lũy ~5× chu kỳ mẫu, đường cong đầu vào `inputCurve_m`, `inputCurve_c` | `INPUT_M`, `INPUT_C` trong `stroke_pad.gd` |
| Snooker JS (roboeggs) | trung bình vận tốc 5 khung cuối lúc thả, nhân hệ số | thả nút khi đang đẩy = đánh với tốc độ hiện tại |

Khác pooltool có chủ ý: cơ đứng sẵn cách bi 1,5 cm và không đòi nhịp lùi 0,3 s — để đẩy nhẹ
(cú chạm ngắn) vẫn đánh được.

## Giao diện

Mọi bảng, nút, thanh trượt lấy kiểu từ `scripts/ui_kit.gd`, muốn đổi màu hay font thì sửa ở đó.
Màu lấy từ bàn bida: đá phiến (nền), lơ xanh (đang chọn), ngà (chữ), vàng bi 9 (nút chính, lượt
đánh, kỷ lục), đỏ (lỗi). Font Barlow và Barlow Condensed, giấy phép OFL trong `assets/fonts/`.
Phím **H** mở bảng điều khiển (`scripts/key_help.gd`): chỉ những gì cần, phím luyện tập và gọi lỗ chỉ hiện khi dùng được.

Toàn màn hình hay cửa sổ (chỉ PC): Cài đặt → Hình và tiếng, hoặc F11, Alt+Enter (`GameSettings.apply_screen`).

Tốc độ chuột: số 1 trong Cài đặt là `GameSettings.AIM_UNIT` và `STROKE_UNIT`. Game đọc số đếm thô của chuột (`main.gd`, `hand_of`), nên tốc độ con trỏ của Windows và cỡ cửa sổ không ảnh hưởng.

## Đấu với bạn qua mạng

Một người tạo phòng, đưa mã 5 số cho người kia. Máy chủ trong `relay/` chỉ chuyển tin, không biết gì về bida:

- Mạng chỉ chở cú đánh (`crates/pool-godot/src/wire.rs`, từng số đủ 64 bit). Cả hai máy tự chạy lõi từ cùng những con số đó.
- **Ai đánh thì máy người đó làm trọng tài cú đó**, xong gửi luật, tỉ số và thế bi (`state`); máy kia lấy theo, nên
  hai máy không lệch nhau được. Rớt mạng thì có 60 giây để vào lại, bên nào biết trạng thái mới hơn (`n`) thì theo bên đó.
- Đồng hồ theo luật World Nineball Tour: 30 giây mỗi cú (chọn được 60, 120 hoặc không), 60 giây cho cú phá, cú đầu sau khi
  phá và sau đẩy bi, mỗi người mỗi ván được thêm 30 giây 1 lần (chọn được 2 hoặc không). Khác luật: hết giờ thì tự gọi thêm giờ.
  Hết hẳn là lỗi thường: bên kia đặt bi tự do, ba lỗi liên tiếp mất ván. Vừa để hết giờ thì lượt sau tối đa 30 giây.
  Chọn sau cú đẩy bi: 15 giây. Ván sau tự bắt đầu sau 20 giây.
- Mạng yếu: cơ đang ngắm chỉ gửi khi có thay đổi (chậm quá 600 ms thì gửi thưa hơn), im 10 giây thì tự nối lại, cú đánh
  lỡ lúc rớt mạng được gửi lại để bên kia vẫn xem được. Một trận đo được khoảng 0,5 KB/giây mỗi máy.
- Bạn bè tin nhau thì được. Đánh rank thì **phải** có máy chủ tự chạy lõi và làm trọng tài, đừng dùng cách này.
- Người lạ gặp nhau ở **sảnh** (`table_hall.gd`, `lobby.gd`): mỗi bàn một hình, nhìn là biết thể thức, ai đang ngồi, tỉ số.
  Sảnh thường chỉ 9 bi, đua 3, 30 giây mỗi cú (`Online.PLAIN`), người ngồi trước chọn một trong hai phòng (`PLAIN_PLACES`), 50 bàn, gần đầy thì mở thêm; Sảnh Câu lạc bộ đủ thể thức, đủ phòng, luôn còn bàn, người ngồi trước đặt luật. Online lúc nào cũng có giờ cho mỗi cú.
  Có người ngồi vào thì cả hai bấm Sẵn sàng trong 20 giây (`Online.READY`), ai không bấm thì tự rời bàn; chủ bàn mời ra được, chỉ trước trận. Trong trận hết giờ 3 cú liền là thua (`DOZED`), xong trận 60 giây không đấu lại thì bàn trống. Sảnh Câu lạc bộ đang mở cho
  tất cả. Khi bán gói thì chỉ người mua mở được bàn ở đó, và **máy chủ** phải kiểm tra việc này.
- Khoe cơ: đầu trận `scripts/versus.gd` hiện tên và cây cơ của hai người, suốt trận bảng điểm ghi tên cơ và số sao dưới tên. Từ 7 sao (`UiKit.FINE`) thì màu vàng.
- Lượt của đối thủ thì nhìn từ cạnh họ (`scripts/beside.gd`) để thấy rõ cây cơ, bi đi được nửa giây thì về toàn bàn. Kéo để đi vòng quanh, chụm hoặc lăn chuột để lại gần, nút Toàn bàn để tắt.
- Hai máy phải cùng `Online.VERSION` và cùng phiên bản lõi. Đổi tin nhắn hay cách đánh thì tăng `VERSION`.

Game nối tới `Online.RELAY`, đang chạy trên Cloudflare (đưa bản mới lên: xem `relay/README.md`). Muốn thử với máy chủ trên máy tính
(chỉ cần Node) thì chạy `node relay/local.mjs` rồi mở game kèm `-- --relay=ws://127.0.0.1:8787`.

## Ngôn ngữ

Tiếng Việt là mặc định, đổi sang tiếng Anh ở Cài đặt, thẻ Chung, hoặc ngay màn "Trước khi chơi" (chạy thử: `--lang=en`).
Câu chữ trong code viết bằng tiếng Việt, bản tiếng Anh nằm ở `scripts/lang_en.gd`, câu tiếng Việt là khóa. Nhãn và nút tự dịch;
chữ tự vẽ hoặc ghép bằng `%` thì gọi `Lang.t("...")`. Điều khoản và chính sách có bản `_en.txt`: sửa bản này thì sửa cả bản kia.
Thêm câu mới xong chạy `python game/tools/lang_check.py`: nó liệt kê câu chưa dịch. Tên đối thủ trong giải giữ nguyên.

## Giấy phép và chính sách

Chữ nằm trong `assets/legal/`, xem ở Cài đặt, mục Giới thiệu. Trên iPhone/iPad phải bấm đồng ý
mới vào được menu; sửa nội dung đáng kể thì tăng `Legal.VERSION` để máy hỏi lại. Đổi thư viện Rust
hoặc sửa chữ xong thì chạy `python game/tools/gen_legal.py` (nó cũng tạo trang web ở `docs/legal/`).

## Xu, lý lịch cơ

Tất cả nằm trong `user://wallet.cfg`. Đăng nhập thì máy chủ đếm lại xu và số của máy chủ mới được tính (`relay/README.md`, phần Tài khoản).

- `scripts/account.gd`: đăng nhập Google (`login_door.gd`: đường từ trình duyệt về game), lưu và gộp tiến trình giữa các máy. Không đăng nhập hay mất mạng vẫn chơi được, có mạng thì tự lưu.
  Chỉ lưu và nhận khi đang ở menu, không đụng vào giữa trận. Đăng xuất thì máy trở về như mới.

- `scripts/nick.gd`: tên khi chơi mạng, chỉ a-z và 0-9, 3 tới 16 ký tự. Hỏi một lần (`GameMenu.naming`): lần đăng nhập đầu, hoặc lần đầu mở Chơi online nếu không đăng nhập. Sau đó không đổi được; đã đăng nhập thì tên là của riêng tài khoản đó (`relay/account.mjs`), khách thì người khác thấy thêm bốn số: `teo99#4821`.
- `scripts/captcha.gd`: mã năm ký tự trên năm viên bi, phải gõ đúng mới xóa được tài khoản. Chống bấm nhầm, không phải lớp bảo mật.
- `scripts/wallet.gd`: số xu, giá cơ và nỉ, trần xu mỗi ngày. Đủ xu thì vào Cửa hàng mua, không có "nhắm cây". Xu không bao giờ được đem cược.
- `scripts/earnings.gd`: một trận cho bao nhiêu xu. Đấu máy theo mức máy, chơi Online tính như máy mức Khá, đánh hay có thêm (không phạm lỗi, dọn bàn một lượt, thắng ngược). Luyện tập và hai người một máy không có xu.
  Trần 300 xu mỗi ngày, gộp cả đấu máy lẫn Online và mọi máy của một tài khoản; cúp lần đầu nằm ngoài trần.
- `scripts/cue_log.gd`: mỗi cây cơ nhớ số ván thắng, lượt dài nhất và giải đã vô địch; 10, 50, 150 ván thắng thì thêm một vạch vàng.
- `scripts/purse_view.gd`: cách vẽ đồng xu và phần thưởng trong bảng hết ván.

## Cửa hàng cơ

`scripts/cue_shop.gd`, vào từ menu chính hoặc menu tạm dừng: xem và chọn cây cơ đánh. Mỗi cây là một món nguyên, không lắp ráp.
Danh sách ở `scripts/cue_parts.gd`, cây đang dùng lưu ở `table/cue`. Xem thử cây nào cũng được. Có cây mua bằng xu, có cây phải thắng giải,
ba cây trong `Wallet.PACK` để dành cho gói trả tiền nên chưa ai dùng được.

Cú đánh chỉ khác nhau ở khối lượng đầu ngọn, đưa vào lõi qua `PoolSim.fit_cue` (`crates/pool-godot/src/cues.rs`, `Fit`):
1 sao 7,0 g, 10 sao 4,5 g, ở giữa chia đều. Cây 1 sao là cơ gốc, cũng là cơ của máy. Cơ phá và cơ nhảy không đổi.

Hình các bộ phận trải phẳng, vẽ hoàn toàn bằng code trong `tools/cues.py`: `assets/cues/<bộ phận>_<id>.webp`,
và ảnh nằm ngang cho cửa hàng ở `assets/cues/side/`. Kênh alpha nói chỗ đó làm bằng gì: 0 kim loại,
0.25 da hoặc chỉ, 0.5 sơn bóng, 1 xà cừ (`shaders/cue.gdshader`, `BUTT`).

```bash
python tools/cues.py            # vẽ lại tất cả, hoặc: python tools/cues.py dragon lotus carbon_shaft
```

Hai cây rồng (`dragon`, `carved`) dùng chung một con rồng chạm nổi: `Dragon` xếp từng mảng (vảy, vây, chân, bờm, đầu)
lên `Relief`, là bản đồ độ cao; ánh sáng và chỗ tối tính từ độ cao đó, rồi mỗi cây tô một kiểu (thếp vàng trên sơn đỏ, khắc trên gỗ phong).

Thêm bộ phận: viết một hàm trong `cues.py`, thêm vào `JOBS`, rồi thêm một dòng vào `cue_parts.gd`.

## Icon và màn hình chờ

`assets/icon.png` chụp từ chính bi và nỉ của game: `godot --path . --script res://tools/app_icon.gd`.
`assets/splash.png` cũng vậy: `godot --path . --script res://tools/splash.gd -- <thư mục>` chụp ảnh và khoảng cách,
rồi `python tools/splash.py <thư mục>` xóa phông, chỉnh sáng và đặt logo lên.
Logo (`assets/logo.png`, chữ BIDA và chữ SIM trong tấm vàng) vẽ bằng `python tools/logo.py`; thanh menu và màn khởi động dùng chung.
Ảnh 4:3 phủ kín màn hình; điện thoại chỉ thấy khoảng giữa, từ 20 % đến 80 % chiều cao.
iOS lấy màn chờ từ
`storyboard/custom_image` trong `export_presets.cfg`; bỏ trống thì nó hiện logo Godot. iPhone và iPad nhớ màn chờ
cũ: đổi ảnh xong mà chưa thấy thì xóa app rồi cài lại, chưa được nữa thì khởi động lại máy.

Godot gỡ màn chờ của nó ngay khi vẽ khung hình đầu tiên, lúc đó bàn chưa dựng xong. `scripts/curtain.gd` giữ đúng ảnh đó
thêm, có thanh tiến trình, tới khi bàn đã được vẽ thử vài khung, rồi hòa vào phim.

Lần đầu mở app lâu vì máy phải biên dịch shader (những lần sau dùng lại). Preset iOS bật **Shader Baker** để biên dịch sẵn
lúc Export:
- Chỉ có tác dụng khi Export từ cửa sổ Godot trên Mac (bản Mobile), không có tác dụng với `--headless`.
- Cần công cụ Metal của Xcode; thiếu thì chạy `xcodebuild -downloadComponent MetalToolchain`.
- Chỉ dùng được trên chip A14/M1 trở lên; máy cũ hơn (XS Max là A12) bỏ qua và tự biên dịch.
- Nó chỉ thấy vật liệu nằm trong file, mà game tạo vật liệu bằng code, nên `assets/bake/` chứa sẵn mỗi loại một cái. Thêm
  shader mới thì chạy lại `godot --headless --path . --script res://tools/bake_materials.gd`.

## Menu kiểu ô hình

Mỗi việc là một ô có hình, việc hay dùng nhất ô to nhất; ba thẻ ở trên cùng (Chơi, Cửa hàng, Cài đặt).
Tạo trận chỉ một trang: bên trái mỗi thứ một ô với hai mũi tên, bên phải là bàn thật. Chỗ đó là một lỗ thủng trên
trang (`menu_back.gdshader`), `GameMenu.window()` báo nó ở đâu và `Intro.look_through` ngắm máy quay cho bàn nằm vừa.
Trong trận (tạm dừng, cài đặt) vẫn là tấm bên trái.

**Nền menu động** (`scripts/menu_ground.gd`): chụp trong Nine Ball Club của chính game, bàn nỉ xám nhạt, đèn xanh bên trái và cam bên phải, bằng
`tools/blender/menu_grounds.py` (hai bước, ghi ở đầu file; mỗi trang một ảnh, `GameMenu.BEHIND`). Trang chính có **đúng một quả bi cái** nằm rõ nét dưới các ô:
các ô dừng ở trên nó (`_fit_page`, "foot"), ảnh neo vào đáy và chỉ trôi rất nhẹ (`calm` trong `menu_back.gdshader`) để bi không méo; điện thoại dùng ảnh riêng
`back_play_wide`. Đừng thêm bi màu ở đó (chủ dự án chê quê). Các trang khác nhòe hết, không có bi, trôi, phóng và chảy màu chậm nhưng phải thấy được (nền nhòe mịn thì trôi quá chậm là như đứng im), phía trước có bụi phấn bắt đèn (`menu_dust.gdshader`, 64 hạt, từ li ti tới đĩa to, vẽ hết trên GPU theo thời gian nên đổi trang
không giật). Đổi trang thì ảnh mờ sang nhau và bụi bị đẩy nhẹ. Thẻ là kính (`Slant.GLASS`) để thấy nền. Ảnh trong các ô ở trang chính cũng trôi nhẹ
(`MenuTile.arrive`). Máy bật "giảm chuyển động" thì tất cả đứng yên. Chỉ có ở menu, lúc đánh không có gì bay.

Ô là ảnh chụp để thẳng, không viền, chữ in hoa nghiêng ở chân ảnh; thẻ là kính tối; nút nghiêng nhẹ (`Slant.LEAN` 0.0875: cạnh 85 độ), phẳng.
Chỉ cái đang chọn hoặc đang rê chuột mới có khung trắng. Một màu nhấn: vàng bi 9. `scripts/slant.gd`: `Box` là mặt nút và thẻ trong theme (`flat`: thẳng),
`Shine` là vệt sáng khi rê và chớp khi bấm. Chữ nghiêng là `UiKit.LOUD` (tên trang, tên ô, tự in hoa) và `UiKit.SAY` (nút, dòng phụ).

**Nền phải sáng vừa và có màu**, không tối chìm: phần phòng phía sau được nâng sáng ở bước hai của `menu_grounds.py`. Lề quanh trang rộng (`GameMenu._fit_page`) cho nền lộ ra. Ảnh ô qua `rich()` để sáng đều. Chỉ là nền menu, không dính tới phòng lúc đánh.

**Giao diện động** (`scripts/motion.gd`): đổi trang thì từng thứ trượt vào lần lượt (vẽ lại cùng trang thì không), vạch vàng dưới thẻ chạy sang thẻ mới,
thanh tiến độ chạy từ 0, bấm thì nút lún và nảy lại, vạch vàng ở chân ô chạy hết ô khi rê hay chạm, thỉnh thoảng một vệt sáng lướt qua các ô trang chính,
nút vàng tự lóe mỗi 4,5 giây (chỉ trong menu, lúc đánh thì không). Chỉ dịch phần vẽ (`offset_transform`), bố cục đứng yên. Ảnh trong ô giữ là ảnh, không làm phim.

Mỗi ô của menu một màu nỉ, một góc máy (chủ dự án chê nỉ xám). Ảnh các ô trang chính, trang Luyện tập và ảnh nền chụp trong phòng thật của game: `tools/blender/menu_photos.py`
(cúp lấy từ `trophy_library.py`), rồi `menu_pictures.py` đưa vào `assets/menu/`.

Hình các thể thức trong `assets/menu/`, `seats/` (bàn trong sảnh), `still/` (hình cạnh các trang, đồng xu) render bằng
`tools/blender/stills.py`, mặt bi lấy từ game bằng `tools/ball_paint.gd`; cách chạy ghi ở đầu hai file. Cúp vàng: `tools/blender/trophy.py`.
Render xong chạy `--import`. Nó in ra chỗ bi nằm trong hình của mỗi thể thức, chép vào `BALLS` trong `game_menu.gd`.
