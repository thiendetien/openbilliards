# Máy chủ chuyển tin cho "Đấu với bạn qua mạng"

`worker.mjs` là một Cloudflare Worker, mỗi phòng một Durable Object. `local.mjs` chạy đúng file đó trên máy tính, chỉ cần Node.

## Chạy trên máy tính

```bash
node relay/local.mjs
```

Dùng được trong cùng một Wi-Fi. Windows hỏi tường lửa thì cho phép mạng riêng (Private).

## Đưa lên Cloudflare

1. Tạo tài khoản ở https://dash.cloudflare.com, gói miễn phí.
2. Trong thư mục `relay`:
   ```bash
   npx wrangler login
   npx wrangler deploy
   ```
3. Nó in ra địa chỉ kiểu `https://bida-relay.<tên>.workers.dev`. Mở bằng trình duyệt thấy chữ `Bida relay` là được.
4. Điền vào `RELAY` ở đầu `game/scripts/online.gd`, dạng `wss://bida-relay.<tên>.workers.dev`.

## Gói miễn phí chịu được bao nhiêu

Tính theo giới hạn Cloudflare công bố (tháng 12/2026): 100.000 lượt gọi và 13.000 GB-giây mỗi ngày, 20 tin nhắn tính là một lượt.
Một phòng đang đánh chiếm 128 MB, tức khoảng 28 giờ chơi mỗi ngày cộng cả các phòng lại, hay hơn 50 trận nửa tiếng.
Hết hạn mức thì phòng mới không mở được cho tới 7 giờ sáng giờ Việt Nam; không tự trừ tiền.
