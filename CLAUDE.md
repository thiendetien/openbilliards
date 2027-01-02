# CLAUDE.md — bối cảnh dự án (bản fork để làm game 9 bi thương mại)

Repo này là fork của `facebookexperimental/openbilliards` (bản snapshot công khai
`d91013e`). Mục tiêu của fork: một game **bida 9 bi offline, kiểu mô phỏng (sim)**,
cảm giác gần các game sim chuyên nghiệp — vật lý thật, điều khiển cơ kiểu sim,
đồ họa đẹp — để **bán** (mua một lần mở khóa đủ tính năng, có bản demo miễn phí).

> **ĐỔI HƯỚNG (2026-12-20):** bản web chỉ đạt ~10 fps trên iPhone XS Max (renderer
> Three.js của repo gốc quá nặng cho mobile). Game giờ làm bằng **Godot 4.8** trong `game/`,
> nối lõi Rust native qua `crates/pool-godot` (lớp `PoolSim`). **Ưu tiên iOS → App Store**,
> sau đó Android, PC. Code `web/` giữ lại để tham khảo (hình học bàn, luật, replay),
> **ngừng phát triển**. Xem `game/README.md` để chạy/build.
>
> Kế hoạch mới: B1 nền móng (bàn + bi + đánh, xong) → B2 lên iPhone/TestFlight, đo FPS
> (mục tiêu 60 fps trên XS Max) → B3 điều khiển cơ kiểu sim (cảm ứng, chỉ màn ngang) →
> B4 đường dự đoán bằng chính lõi → B5 luật 9 bi đủ + máy đánh → B6 đồ họa, tiếng Việt,
> Android/PC → B7 mua một lần (StoreKit), nộp App Store.
> Mesh mặt bàn/băng/lỗ sinh bằng code từ `Table` của lõi; đồ trang trí (chân bàn, đèn, cơ,
> phòng) làm bằng Blender. Asset phải tự làm hoặc CC0.
> Chỉ màn ngang trên điện thoại. Máy dev Windows có Godot ở `C:\Users\Admin\tools\godot`,
> Rust ở `~/.cargo/bin`; build iOS làm trên Mac của chủ dự án.

Giao diện **tiếng Việt** là chính (thêm tiếng Anh sau).

## Nguyên tắc bắt buộc

1. **KHÔNG sửa lõi vật lý `crates/pool-core`** (và kéo theo là `crates/kroots`,
   `crates/pool-wasm`, file wasm đã build trong `web/dist/pool-wasm/`) trừ khi chủ
   dự án đồng ý rõ ràng. Ưu tiên sửa `web/` và giao diện. Nếu một tính năng có vẻ
   cần sửa lõi: dừng lại, giải thích lý do, hỏi trước.
2. **Giữ nguyên** `LICENSE`, `NOTICE`, `THIRD_PARTY_NOTICES.md`, `web/vendor/LICENSES.md`,
   các file license đi kèm thư viện, và **dòng bản quyền ở đầu mọi file**
   (`// Copyright (c) Meta Platforms, Inc. and affiliates.`). Đây là nghĩa vụ
   giấy phép, không phải quảng cáo thương hiệu — không xóa.
3. **File Apache-2.0** (danh sách trong `THIRD_PARTY_NOTICES.md`, phần
   `derived-files`) — khi phải sửa, thêm ghi chú gần đầu file, ví dụ:
   `// Modified by <tên dự án> fork, YYYY-MM-DD: <mô tả ngắn>.`
   Đáng chú ý: `web/scene/table.js` và `web/scene/cuestick.js` thuộc nhóm này.
   File mới mình viết thì ghi bản quyền của mình ở đầu.
4. **Không dùng tên, logo, hình ảnh** của ShootersPool, Virtual Pool, Meta hay các
   hãng cơ/bàn thật trong sản phẩm (UI, locale, asset, tên app, store listing).
   Chỉ tham khảo lối chơi. Repo đã có gate `tools/check-competitor-brands.mjs`
   (danh sách được băm, xem `tools/fixtures/competitor-brands.json`).
   Tên "OpenBilliards" là tên dự án gốc — sản phẩm bán ra phải dùng tên riêng.
5. **Chạy được trên điện thoại ngay từ đầu**: mức đồ họa Thấp / Vừa / Cao, tự chọn
   theo máy, người chơi đổi được.
6. **Mỗi tính năng xong = một commit git riêng**, message rõ ràng (tiếng Việt hoặc
   Anh đều được, dòng đầu ngắn gọn, thân giải thích "vì sao").
7. Lõi deterministic: mọi thứ dự đoán / replay phải đi qua **chính kernel wasm**,
   không viết lại vật lý bằng JS.

## Cấu trúc repo

| Đường dẫn | Là gì |
|---|---|
| `crates/pool-core` | **Lõi vật lý Rust** (~55k dòng cùng pool-rules). Mô phỏng theo sự kiện, giải tích: chuyển động dạng đóng giữa các sự kiện, thời điểm va chạm bằng nghiệm đa thức ≤ bậc 4 (`crates/kroots`), 3 chế độ ma sát nỉ, throw bi–bi, squirt, nhiều mô hình băng (Han 2005, Mathavan 2010, Stronge). File chính: `sim/event_loop.rs`, `sim/detect.rs`, `resolve/*.rs`, `shot.rs`, `catalog.rs` (danh mục bàn/nỉ/bi/cơ), `cue_clearance.rs`. **Không sửa.** |
| `crates/pool-wasm` | Binding wasm-bindgen của kernel. Bản build chuẩn đã commit ở `web/dist/pool-wasm/` → chạy game **không cần Rust**. |
| `crates/pool-rules`, `crates/pool-rules-wasm` | Engine luật (Rust → wasm, `web/dist/pool-rules/`). Luật là dữ liệu, có trọng tài cho 9 bi, 8 bi WPA, 10 bi, snooker, carom 3 băng, one-pocket, 14.1, heyball. |
| `crates/pool-cli`, `crates/pool-py` | Công cụ native/CI và binding Python — không ship. |
| `sdk/ts` | SDK TypeScript bọc kernel (`Engine`, `ScenarioBuilder`, `Sampler`, rules). Bản compile đã commit ở `web/dist/pool-sdk/` — **sửa ở `sdk/ts` rồi `npm run build`, không sửa tay bản dist**. |
| `web/` | Game chạy trên trình duyệt (Three.js r170, ES modules, không bundler). Đây là nơi làm việc chính. |
| `web/app/` | Logic app: `main.js` (gốc ghép: renderer, vòng lặp), `game.js` (máy trạng thái AIM→SIMULATING→PLAYBACK→SETTLED, phát lại bản ghi kernel), `flow.js` (phân xử luật, lượt, ball-in-hand), `aim.js` + `aimwidgets.js` (ngắm, độ nâng cơ 0–80°, điểm đánh trên bi cái, lực), `touch.js` (cử chỉ cảm ứng, chỉ nạp khi màn hình cảm ứng), `preview*.js` (đường dự đoán **chạy chính kernel trong Web Worker**, khớp từng bit với cú đánh thật), `idlegate.js` (chỉ render khi có thay đổi, nghỉ 15 fps), `settings.js`, `hud.js`, `i18n.js` + `locales/*.json` (7 ngôn ngữ, **chưa có `vi`**), `drills*.js` (bài tập), `share.js`/`replays.js`/`export.js` (chia sẻ, replay, xuất video). |
| `web/scene/` | Dựng cảnh: `table.js` (35k dòng, hình học bàn/lỗ — Apache-derived), `cuestick.js` (Apache-derived), `balls.js`, `shading.js`, `postfx.js` (MSAA half-float + bloom + ACES), `look.js`, `lightingvisuals.js`, `club/` (phòng/nội thất), `room.js`. |
| `web/dist/` | Bản build đã commit: `pool-wasm`, `pool-rules`, `pool-sdk`. |
| `web/assets/` | Texture nỉ, cơ, GI bake, âm thanh. |
| `ios/`, `macos/` | Vỏ app native (XcodeGen + WKWebView đóng gói thư mục `web/`). Có thể tái dùng cho iOS. |
| `web/tools/` | E2E bằng Chrome headless (`node web/tools/e2e*.mjs`) — không ship. |
| `docs/research`, `docs/sdk` | Tài liệu vật lý và SDK. |

### Những thứ ĐÃ CÓ sẵn (đừng làm lại từ đầu)
- Đường dự đoán dùng kernel thật (`web/app/preview.js`, `preview-worker.js`, `preview-compute.js`), 3 mức hỗ trợ: off / standard / practice.
- Điểm đánh trên bi cái + độ nâng cơ + kiểm tra cơ va băng/bi (`aimwidgets.js`, `scene/cuestick.js cueMinElevationDeg`, `pool-core/src/cue_clearance.rs`).
- Cảm ứng (`touch.js`): kéo để ngắm, 2 ngón xoay/zoom, đặt bi khi ball-in-hand, ép quay ngang.
- Idle gate (render theo nhu cầu), pixel ratio giới hạn ở `min(dpr, 2)` (`main.js:540`), seam `__test.renderQuality({scale, msaa, bloom})` (`main.js` ~3855).
- Luật 9 bi: `nineball-v1` (`crates/pool-rules/src/rulesets/nineball.rs`) — **đơn giản hóa**: chưa có push-out, 3 lỗi liên tiếp, đặt bi sau vạch khi khai cuộc, yêu cầu 4 bi chạm băng khi phá.

### Những thứ CHƯA CÓ
- Mức đồ họa Thấp/Vừa/Cao + tự nhận diện máy.
- Máy đánh (AI) — chưa có gì.
- Đẩy cơ bằng kéo/vuốt kiểu sim (hiện lực chủ yếu chọn bằng thanh/wheel).
- Tiếng Việt, tên/brand riêng, cơ chế demo/mở khóa, đóng gói PC/Android.

### Bẫy kỹ thuật đã gặp
- **Line ending phải là LF.** Repo này đặt `core.autocrlf=false`, `core.eol=lf` (cấu hình local).
  Nhiều tool băm từng byte file (precache, `data-ob-html`, gate) — CRLF làm chúng hỏng.
- **Sửa bất kỳ file nào dưới `web/` (trừ `web/tools/`) → chạy `node web/tools/gen-sw-precache.mjs`**
  rồi commit kèm `web/sw.js` và `web/app.html` (service worker kiểm digest từng file; thiếu
  bước này thì bản PWA/offline sẽ từ chối file mới).
- **Service worker cache** phục vụ bản cũ khi đang sửa code → khi phát triển mở `app.html?sw=0`.
- `web/tools/render` là **symlink** trong git; Windows checkout ra file text. Đã thay bằng
  directory junction (`mklink /J`) + `git update-index --skip-worktree web/tools/render`.
  Thiếu nó thì xuất video (grade.json) và các tool e2e báo lỗi.
- Tham số URL hữu ích: `?quality=low|medium|high` (ép mức đồ họa trong phiên), `?fps=1`/`?fps=0`
  (bật/tắt đồng hồ FPS, được nhớ), `?sw=0`, `?seed=N`.
- Đo hiệu năng trên Windows: `CHROME_BIN="C:/Program Files/Google/Chrome/Application/chrome.exe"`,
  chạy server riêng ở cổng 8000 rồi `node web/tools/perf-aim.mjs --serve '' --url "http://127.0.0.1:8000/app.html?seed=1&quality=low"`.
  Giả lập GPU yếu: thêm `OB_CHROME_EXTRA_ARGS="--use-angle=swiftshader --enable-unsafe-swiftshader"`.
  (Các tool của repo gốc viết cho macOS/Linux: lỗi `ps`/`python3` in ra là bình thường.)
- Màn khởi động lần đầu tải ~12 MB và biên dịch shader khá lâu — mục tiêu tối ưu của GĐ1.

### Quyết định đã chốt (2026-12-20)
- Ngôn ngữ mặc định `vi` (bỏ qua ngôn ngữ trình duyệt); tên làm việc "Bida Sim" — chưa phải thương hiệu cuối.
- Luật 9 bi đầy đủ: ruleset mới trong `crates/pool-rules` (Rust, cần cài toolchain) — không đụng `pool-core`.
- Đóng gói: Tauri 2 cho PC, Android, iOS.
- **Không có trợ giúp ngắm** trong game Godot (2026-12-23): bỏ hẳn tia ngắm, bi ma, đường bi chạy (B4 hủy),
  để chơi như ngoài đời và sau này chơi mạng không ai bật lên gian lận được. Đừng thêm lại.
  Ngoại lệ do chủ dự án yêu cầu (2026-12-28), **chỉ trong Luyện tập**: chấm điểm chết và vạch laser
  cắt bi mục tiêu về lỗ (`game/scripts/aim_marks.gd`), tắt sẵn; có cả khi chơi 9 bi, 10 bi một mình.
  Đấu máy, hai người và giải vẫn không có gì.

- **Online trước cửa hàng** (2026-12-29): bước 1 là đấu với bạn bằng mã phòng, máy chủ miễn phí chỉ chuyển tin
  (`relay/`, `game/scripts/online.gd`). Rank để sau, và cần máy chủ tự chạy lõi làm trọng tài.
  Game tải miễn phí, bán đồ trong game.
  Sảnh bàn (2027-01-01, `table_hall.gd`, `lobby.gd`; thay danh sách phòng công khai): ai cũng ngồi vào được, có lọc tên, chặn, báo cáo. Ở đó máy bên kia tính lại từng cú
  bằng chính lõi, lệch là dừng trận (`_honest` trong `online.gd`); đổi luật hay cách đặt lại bi thì hai bên phải tính như nhau.

- **Bắt buộc đăng nhập mới được chơi** (2027-01-02, `GameMenu.door`), đăng nhập một lần rồi thì không có mạng vẫn chơi được.
- **Rank** (2027-01-02, `relay/rank.mjs`, `game/scripts/rank.gd`): 9 bi đua 3, mọi cây cơ đánh như nhau (`CueParts.EVEN`), bỏ trận lúc nào
  cũng là thua và người kia thắng. Người chưa mua gói có 5 trận Online mỗi ngày, tính chung bạn bè và rank; đang tắt (`FREE_A_DAY`) tới khi bán gói.
  Rank **đóng sẵn lúc ra mắt**, mở từ xa bằng công tắc trên máy chủ (`relay/switches.mjs`), không dùng Firebase Remote Config.
  Mùa dài một quý, sang mùa điểm lùi nửa đường về 800 và xếp hạng lại; bảng xếp hạng 100 người.

- **Hai gói mua một lần** (2027-01-02, `game/scripts/packs.gd`, trang Gói trong Cửa hàng): Chủ bàn và Mở khóa tất cả. Gói nằm ở tài khoản trên máy chủ.
  Chỉ khóa khi bật công tắc `shop` trên máy chủ, đang tắt. Mua qua App Store (`store.gd`, `app_store.rs`, `relay/store.mjs`): máy chủ hỏi lại Apple rồi mới mở. Người có gói mở phòng thì bạn vào chơi không cần gói.

### Quy ước code của repo gốc (cần tôn trọng)
- `main.js`, `game.js`, `state.js` được đánh dấu "FROZEN" — tính năng mới cắm vào bằng
  module riêng + `machine.on(...)` hook. Mình được phép sửa (đây là fork), nhưng ưu
  tiên thêm module mới, giữ thay đổi trong file cũ nhỏ nhất có thể.
- "Cache-poison contract": module tùy chọn nạp bằng `import()` động / namespace import
  để bản cache cũ không làm vỡ trang.
- Tọa độ: kernel là z-up, Three.js là y-up — chuyển qua `web/app/coords.js`.

## Chạy game ở máy (Windows)

Không cần Rust; wasm đã build sẵn.

```bash
cd C:/Users/Admin/project/openbilliards
python -m http.server 8000 --directory web
# mở http://localhost:8000/app.html
```

Test trên điện thoại cùng Wi-Fi: chạy với `--bind 0.0.0.0`, mở `http://<IP-máy-tính>:8000/app.html`.
(Lưu ý: Service Worker và một số API cần "secure context"; qua IP LAN là http
không bảo mật, nếu có lỗi thì dùng Chrome remote debugging qua USB + `adb reverse tcp:8000 tcp:8000`
rồi mở `http://localhost:8000/app.html` trên điện thoại.)

Build lại wasm (chỉ khi được phép đụng lõi): cần Rust + `wasm-bindgen-cli`,
xem `crates/pool-wasm/README.md` và `scripts/build-canonical-wasm.sh`.

## Lộ trình (chi tiết trong kế hoạch đã duyệt)
GĐ1 hiệu năng điện thoại → GĐ2 đường dự đoán → GĐ3 điều khiển cơ kiểu sim →
GĐ4 9 bi đủ luật + AI → GĐ5 đồ họa → GĐ6 đóng gói PC/Android/iOS.
