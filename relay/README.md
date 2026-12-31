# Máy chủ chuyển tin cho "Đấu qua mạng"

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

## Phòng công khai và báo cáo

Phòng chỉ lên danh sách khi người tạo chọn "Mọi người", và ra khỏi danh sách khi có người vào hoặc người tạo thoát.
Báo cáo của người chơi giữ 90 ngày. Muốn xem thì đặt một mật khẩu dài, chỉ làm một lần:

```bash
npx wrangler secret put REPORT_KEY
curl -H "X-Bida-Key: <mật khẩu đó>" https://bida-relay.<tên>.workers.dev/reports
```

Chưa có cách cấm một người khỏi máy chủ. Cần làm trước khi phát hành.

## Gói miễn phí chịu được bao nhiêu

Theo trang giá Cloudflare Durable Objects (đọc ngày 30/12/2026): 100.000 lượt gọi mỗi ngày, 20 tin nhắn gửi lên tính là một lượt,
tin gửi xuống không tính, băng thông không tính tiền, số phòng không giới hạn. Phòng ngồi chờ (hibernation) không tính thời gian chạy.

Tin nhắn là thứ hết trước. Người đang ngắm gửi tối đa 5 tin mỗi giây (`AIM_EVERY` trong `online.gd`), thêm tin giữ đường truyền
của hai máy, tức khoảng 1.000 lượt gọi mỗi giờ một bàn: ít nhất khoảng 100 giờ chơi mỗi ngày, cộng cả các bàn lại. Đây là tính trên giấy, chưa đo trên Cloudflare thật.
Hết hạn mức thì việc nối và chuyển tin có thể báo lỗi cho tới 7 giờ sáng giờ Việt Nam.

Mỗi người mở trang Đấu qua mạng hỏi danh sách phòng 6 giây một lần (`EVERY` trong `lobby.gd`), tức khoảng 600 lượt gọi mỗi giờ.
