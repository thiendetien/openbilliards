# Máy chủ: chuyển tin cho "Chơi online" và giữ tài khoản

`worker.mjs` là một Cloudflare Worker, mỗi phòng một Durable Object, thêm một cái (`Lobby`) giữ danh sách phòng công khai và báo cáo. `local.mjs` chạy đúng file đó trên máy tính, chỉ cần Node.

## Chạy trên máy tính

```bash
node relay/local.mjs
```

Mở game kèm `-- --relay=ws://127.0.0.1:8787` để nối vào đó. Dùng được trong cùng một Wi-Fi. Windows hỏi tường lửa thì cho phép mạng riêng (Private).

## Đưa lên Cloudflare

1. Tạo tài khoản ở https://dash.cloudflare.com, gói miễn phí.
2. Trong thư mục `relay`:
   ```bash
   npx wrangler login
   npx wrangler deploy
   ```
3. Nó in ra địa chỉ kiểu `https://bida-relay.<tên>.workers.dev`. Mở bằng trình duyệt thấy chữ `Bida relay` là được.
4. Điền vào `RELAY` ở đầu `game/scripts/online.gd`, dạng `wss://bida-relay.<tên>.workers.dev`.
   Đang dùng: `wss://bida-relay.bidasim9.workers.dev` (đưa lên lần đầu 30/12/2026).

Sửa `worker.mjs` thì chạy lại `npx wrangler deploy`. Trận đang đánh lúc đó bị đứt, game tự nối lại.

## Tài khoản

`account.mjs` lo đăng nhập và giữ xu, đồ đã mua, tiến trình. Mỗi tài khoản một Durable Object, không cần tạo cơ sở dữ liệu.
Người chơi chọn tài khoản Google, Firebase Authentication xác nhận, rồi trình duyệt tự quay về game: trên PC qua một cổng nội bộ, trên iPhone và iPad qua bảng đăng nhập của iOS.
Máy chủ chỉ giữ mã băm của tài khoản Firebase, không giữ tên hay email. Tên và ảnh Google chỉ đi qua để game hiện ở góc menu, game cất trên máy người chơi; Firebase cũng giữ tên và ảnh. Xem danh sách và khóa đăng nhập của ai đó ở Firebase Console; người bị khóa vẫn chơi tiếp được trên máy đang đăng nhập; muốn cấm chơi online thì xem phần báo cáo bên dưới.

Bật lên, làm một lần:

1. https://console.firebase.google.com: tạo project, tắt Google Analytics. Vào Authentication, tab Sign-in method, bật **Google**, bấm Save.
2. https://console.cloud.google.com/apis/credentials, chọn đúng project đó, mở OAuth client loại Web mà Firebase vừa tạo. Thêm vào Authorized redirect URIs:
   `https://bida-relay.bidasim9.workers.dev/login/back`. Client ID và Client secret nằm ở trang này.
3. Firebase, Project settings, General: chép **Web API Key**.
4. Trong thư mục `relay`, dán từng thứ khi được hỏi. Không bao giờ để chúng trong repo:
   ```bash
   npx wrangler deploy
   npx wrangler secret put GOOGLE_ID
   npx wrangler secret put GOOGLE_SECRET
   npx wrangler secret put FIREBASE_KEY
   ```

Người ngoài đăng nhập mà Google báo app đang thử nghiệm thì vào Google Auth Platform, Audience, bấm Publish app.
Đổi sang tên miền riêng thì thêm một redirect URI nữa, ai cũng vẫn vào đúng tài khoản cũ.
Sửa phần iOS (`web_sign_in.rs`) thì trên Mac phải chạy lại `./game/build-native.sh ios`.

### Bán gói qua App Store

Game báo mã giao dịch (`POST /me/bought`), máy chủ hỏi lại Apple rồi mới mở gói (`store.mjs`). Chưa có ba secret dưới đây thì không ai mua được gì.

1. https://appstoreconnect.apple.com, mục Business: ký **Paid Apps Agreement**, điền ngân hàng và thuế. Chưa xong thì App Store không trả giá nào về game.
2. Trong app Bida Sim (bundle `vn.thien.bidasim`), mục In-App Purchases, tạo ba món loại **Non-Consumable**, không bật Family Sharing:
   | Product ID | Giá |
   |---|---|
   | `vn.thien.bidasim.table` | 49.000 đ, $2.99 |
   | `vn.thien.bidasim.all` | 99.000 đ, $4.99 |
   | `vn.thien.bidasim.upgrade` | 50.000 đ, $1.99 (từ Chủ bàn lên Mở khóa tất cả) |
3. Users and Access, Integrations, In-App Purchase: tạo khóa, tải file `.p8` (chỉ tải được một lần), chép Key ID và Issuer ID. Rồi trong thư mục `relay`, dán từng thứ khi được hỏi:
   ```bash
   npx wrangler secret put APPLE_KEY_ID
   npx wrangler secret put APPLE_ISSUER
   npx wrangler secret put APPLE_KEY
   ```
   `APPLE_KEY` là cả nội dung file `.p8`. Không bao giờ để file này trong repo.
4. App Information, App Store Server Notifications, điền cả Production và Sandbox, Version 2: `https://bida-relay.bidasim9.workers.dev/apple/notify`. Nhờ nó, ai được hoàn tiền thì gói tự đóng.
5. Trên Mac chạy lại `./game/build-native.sh ios` rồi export. Mua thử bằng tài khoản Sandbox hoặc TestFlight thì không mất tiền.
6. Mua thử được rồi mới bật "Bán gói" trong bảng quản lý.

Một lần mua chỉ thuộc một tài khoản Bida Sim. Người mua nhầm tài khoản thì tặng gói cho tài khoản kia trong bảng quản lý.

- Tên: mỗi tên một Durable Object (`Nick`) ghi nó thuộc tài khoản nào. `POST /me/name` lấy tên, một tài khoản một tên, không đổi; xóa tài khoản thì trả tên lại. Vào phòng kèm khóa đăng nhập thì máy chủ tự ghi tên thật vào `open` và `hello`, không thì thêm bốn số phía sau.
- Xu: game báo mỗi ngày kiếm bao nhiêu và mua gì, máy chủ cộng lại theo trần mỗi ngày và giá của chính nó. Sửa giá hay trần thì sửa cả `wallet.gd` và `account.mjs`, `test.mjs` so hai bên.
- Máy chủ không xem lại trận đấu, nên người sửa game vẫn khai khống được tới kịch trần, và lần đăng nhập đầu khai được cả những ngày trước đó. Đồ bán bằng tiền thật không được dựa vào số xu này.
- Tiến trình (thống kê, cúp, lý lịch cơ) do game gửi lên, chỉ chủ tài khoản đọc lại được. Hai máy chơi song song thì game gộp lại (`merge` trong `account.gd`).
- Chạy thử: `node relay/local.mjs` có nút "người chơi thử" thay cho Google, tắt đi là quên hết. Kiểm tra: `node relay/test.mjs`.
- App Store đòi thêm một cách đăng nhập như Apple khi đã có Google: thêm vào `PROVIDERS`.

## Phòng công khai và báo cáo

Người lạ gặp nhau ở hai sảnh (`HALLS` trong `worker.mjs`: số bàn, mở thêm bao nhiêu, khi còn mấy bàn trống). Ngồi vào bàn trống là phòng
lên sảnh, bàn trống lại khi cả hai đã đi. Phòng có mã không lên sảnh. Máy chủ chỉ nhận 9 bi ở sảnh thường. Khi bán gói (`set shop on`) thì tạo phòng có mã và mở bàn ở Sảnh Câu lạc bộ cần có gói, máy chủ kiểm tra;
bản game trước 15 chưa biết việc này nên `set oldest 15` trước.
Báo cáo của người chơi giữ 90 ngày. Muốn xem thì đặt một mật khẩu dài, chỉ làm một lần:

```bash
npx wrangler secret put REPORT_KEY
curl -H "X-Bida-Key: <mật khẩu đó>" https://bida-relay.<tên>.workers.dev/reports
```

Hoặc dùng `moderate.mjs`, nó hỏi mật khẩu đó rồi làm giúp:

```bash
node relay/moderate.mjs reports          # ai báo cáo ai
node relay/moderate.mjs disputes         # trận Rank hai máy báo lệch nhau
node relay/moderate.mjs ban teo99 7      # cấm teo99 chơi online 7 ngày, rời bảng xếp hạng
node relay/moderate.mjs unban teo99
```

Cấm theo tên trong game, tối đa 3650 ngày. Người bị cấm vẫn chơi một mình được; trận đang đánh thì đánh nốt. Xóa tài khoản rồi
đăng nhập lại bằng cùng tài khoản Google thì vẫn còn bị cấm. Hết hạn là máy chủ tự quên.

## Bảng quản lý

Nhấp đúp `QuanLyMayChu.bat` ở thư mục gốc (`dashboard.mjs`, trang trong `dashboard/`): xem ai đang ở sảnh, giờ nào đông, ai bị báo cáo; đổi
các công tắc bên dưới; xem một người chơi theo tên, tặng xu, cho gói, cấm và bỏ cấm, bắt đổi tên (tên cũ không ai lấy được nữa), xóa điểm rank;
gạt báo cáo đã xử lý xong; đếm người mới và trận online mỗi ngày. Chạy trên máy này, máy khác trong mạng không vào được. Mật khẩu là `REPORT_KEY`, gõ mỗi lần mở,
không lưu ra đĩa. Trang tự xem lại sau 30 giây khi cửa sổ đang hiện. Máy chủ nhớ số người đông nhất từng giờ trong 30 ngày, chỉ là con số.

## Công tắc

Đổi được lúc máy chủ đang chạy, không phải cập nhật game hay đưa lại máy chủ (`switches.mjs`, trong game là `switches.gd`). Cần đặt
`REPORT_KEY` trước, như ở trên.

```bash
node relay/moderate.mjs switches                    # đang để thế nào
node relay/moderate.mjs set rank on                 # mở Rank; off: đóng; 20-22: mở mỗi ngày 20 giờ tới 22 giờ (giờ Việt Nam)
node relay/moderate.mjs set free 5                  # mỗi ngày 5 trận Online miễn phí, 0: không giới hạn
node relay/moderate.mjs set places club,street      # phòng chọn được ở sảnh thường (mã trong ClothPicker.HALLS)
node relay/moderate.mjs set news "Tối nay bảo trì" "Maintenance tonight"    # dòng trên trang chủ; set news off: bỏ
node relay/moderate.mjs set online off              # bảo trì: không ai vào được sảnh, phòng hay rank; trận đang đánh thì đánh nốt
node relay/moderate.mjs set shop on                 # bán gói: khóa phần của gói với ai chưa có; off: mở hết (game/scripts/packs.gd)
node relay/moderate.mjs set oldest 15               # bản game cũ hơn (Online.VERSION) được nhắc cập nhật, không chơi online được
```

Rank **đóng sẵn** cho tới khi `set rank on`. Đóng thì ai đang tìm trận được báo, trận đang đánh thì đánh nốt. Máy chủ đổi trong khoảng
20 giây; game hỏi lại khi vào trang chủ và khi quay lại cửa sổ game lúc đang ở trang chủ (không hỏi theo giờ), mất mạng thì dùng lần nghe cuối. `ChoiThuFull.bat` mở sẵn Rank.

## Gói miễn phí chịu được bao nhiêu

Theo trang giá Cloudflare Durable Objects (đọc ngày 30/12/2026): 100.000 lượt gọi mỗi ngày, 20 tin nhắn gửi lên tính là một lượt,
tin gửi xuống không tính, băng thông không tính tiền, số phòng không giới hạn. Phòng ngồi chờ (hibernation) không tính thời gian chạy.

Tin nhắn là thứ hết trước. Người đang ngắm gửi tối đa 5 tin mỗi giây (`AIM_EVERY` trong `online.gd`), thêm tin giữ đường truyền
của hai máy, tức khoảng 1.000 lượt gọi mỗi giờ một bàn: ít nhất khoảng 100 giờ chơi mỗi ngày, cộng cả các bàn lại. Đây là tính trên giấy, chưa đo trên Cloudflare thật.
Hết hạn mức thì việc nối và chuyển tin có thể báo lỗi cho tới 7 giờ sáng giờ Việt Nam.

Người đang xem sảnh giữ một đường nối, máy chủ báo khi có bàn thay đổi: mở sảnh là một lượt gọi, xem bao lâu cũng vậy.

## Rank

`rank.mjs`: tìm trận, tính điểm, đếm lượt. Trận Rank chơi trong một phòng như phòng bạn bè; điểm chỉ
đổi khi hai máy báo cùng một tỉ số, hoặc khi một người bỏ trận. Hai máy báo lệch thì hủy trận và lưu lại,
xem ở `/disputes` bằng `REPORT_KEY`.

Mùa là một quý (giờ Việt Nam). Sang mùa mới điểm lùi nửa đường về 800 và đánh lại 5 trận xếp hạng; hạng mùa trước vẫn giữ.
Bảng xếp hạng (`/me/top`) là 100 người điểm cao nhất mùa, chỉ tính người đã xếp hạng xong; xóa tài khoản là rời bảng.

`FREE_A_DAY` trong `wrangler.toml` là số trận Online miễn phí mỗi ngày khi chưa `set free`, đang để `0` là không giới hạn.
Chỉ bật khi đã có gói để mua. Khách chưa đăng nhập thì máy chủ không đếm được.
