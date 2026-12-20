# Kho IPA: thử cài trực tiếp qua HTTPS

Bản thử độc lập, chưa nối vào app Ksign, chưa deploy và không đổi phương thức ký.
Mục tiêu: kiểm thử hộp xác nhận thật của iOS trước khi đưa vào nút **Cài đặt** trong Ksign.
Chỉ dùng IPA của dự án được phép phân phối, đã ký bằng quy trình Apple và có
profile cho iPhone thử. Worker **không ký** và không nhận P12, khóa riêng hay mật khẩu.
Hộp xác nhận không chứng minh đã cài xong hoặc chữ ký hợp lệ.

## Điều kiện trước khi chạy

- Dùng hostname HTTPS riêng cho bản thử, đặt đúng `PUBLIC_ORIGIN`. Không dùng Backloop.
- Dùng một bucket riêng tư với binding `IPA_PILOT`. Tắt public bucket và `r2.dev`.
  Thêm quy tắc vòng đời xóa object dưới `pilot/` sau một ngày. Worker từ chối
  tải sau một giờ dù object chờ dọn. Sau khi thử có thể xóa ngay qua API.
- Đặt `PILOT_UPLOAD_SECRET` qua Workers secret: 32 byte ngẫu nhiên dạng 64 ký tự hex chữ thường.
  Chỉ quản trị viên giữ secret, không đặt trong IPA hoặc repo. Không bật R2 nếu chưa duyệt chi phí.
- Không thu thập URL đầy đủ trong log, trace hay analytics: link là chìa khóa tải trong TTL.
  Không ghi link vào kênh công khai. Đặt giới hạn ngân sách/lưu lượng riêng trước khi mở rộng.

## Contract bản thử

Quản trị viên POST IPA đã ký (raw body, `Content-Type: application/octet-stream`, Content-Length,
tối đa 64 MiB) tới `/pilot/upload` với bearer secret. Headers: `X-Bundle-ID` đúng
`CFBundleIdentifier`, `X-Bundle-Version` đúng `CFBundleVersion`, `X-App-Title` được encode
theo UTF-8 percent-encoding. Dùng đúng bundle/version từ IPA đã được chủ ứng dụng kiểm định,
không dùng nội dung header để kết luận ký hợp lệ. Trả `landing`, `manifest`, `installURL`,
`expiresAt` (Unix giây). GET trang `landing` trên iPhone và bấm **Cài đặt**; hệ điều hành xử lý,
không có hướng dẫn bỏ qua xác thực. DELETE URL `landing` với bearer secret để thu hồi link ngay.

Bước nối app sau nghiệm thu: dùng phiên xác thực có quyền và giới hạn riêng thay cho admin secret;
chỉ upload sau khi người dùng bấm **Cài đặt** và đồng ý; kiểm tra URL manifest thuộc chính xác
origin HTTPS riêng đã cấu hình, rồi gọi trình cài iOS trực tiếp. Không tự chuyển sang dịch vụ khác
khi lỗi. Cài hợp lệ trên thiết bị thuộc profile mới là điều kiện đạt.

## Kiểm thử

`node --test ota-pilot/worker.test.mjs` kiểm tra HTTP handler với R2 giả lập, không sử dụng file
hay thông tin khách. Chạy tiếp trên môi trường thử trước khi mở thật: upload IPA thử được phép,
nhấn cài trên iPhone, mở app, rồi thu hồi link và xác nhận iOS không tải lại được.

## Thử Quick Tunnel với Ksign, không dùng R2

Cần máy tính có Node.js 22+ và [cloudflared chính thức](https://developers.cloudflare.com/tunnel/get-started/quick-tunnels/).
Chỉ dùng IPA thử được phép cài, không dùng tệp của khách hàng. Máy tính phải mở tới khi iOS tải/cài xong.
Quick Tunnel là điểm chuyển tiếp công khai nên đừng chia sẻ link cài hoặc mã tải lên.
Trong checkout cùng commit với app, mở hai terminal:

1. Chạy `cloudflared tunnel --url http://127.0.0.1:8788`; lấy đúng URL HTTPS `trycloudflare.com` nó in ra.
2. Chạy `node ota-pilot/companion.mjs https://TEN-TUNNEL.trycloudflare.com` (thay bằng URL trên).
3. Trong Ksign: Cài đặt → **Cài qua Quick Tunnel (thử nghiệm)**. Ký IPA bằng chứng chỉ/hồ sơ Apple phù hợp,
   rồi chọn **Cài đặt** ở bản đã ký. Nhập URL và mã tải lên terminal số 2 in ra (không gửi mã qua chat).
   App luôn hỏi đồng ý truyền IPA trước khi gửi. Không hỗ trợ cài hàng loạt qua bản thử.
4. Bấm **Cài đặt** trong màn hình thử, xác nhận hộp iOS, đợi biểu tượng cài xong rồi mở app.
   Nếu iOS báo lỗi, ghi lại bước lỗi và kiểm tra IPA đã ký, hồ sơ và thiết bị. Không bỏ qua xác thực.
5. Kết thúc bằng Ctrl+C ở terminal Node và cloudflared. Phiên tải, mã và link hết hiệu lực khi tắt máy thử;
   file quá hạn được dọn trong phiên. URL Quick Tunnel đổi sau khi khởi động lại.

`node --test ota-pilot/*.test.mjs` gồm kiểm thử truyền file vào máy chủ loopback thực và tải từng đoạn
từ file tạm. Đây không thay cho build Xcode và thử hộp cài iOS trên iPhone.

## Bản thử HTTPS online, không cần PC

Tùy chọn hiện tại trong app là **Cài qua HTTPS miễn phí (thử nghiệm)**, tắt mặc định.
Nó thay Quick Tunnel bằng Worker riêng với KV Free và giới hạn 20 MiB mỗi IPA, thấp hơn
giới hạn giá trị của KV. Không dùng R2. App giữ bước ký trên iPhone rồi xin đồng ý gửi IPA
đã ký; file có thể chứa hồ sơ thiết bị. Chỉ dùng bản thử của chính chủ, không dùng file khách.
Link hết hạn một giờ. Đây chưa phải hạ tầng cài hàng loạt hoặc cam kết tương thích.

Worker `free-kv.mjs` import `worker.mjs`; tên worker phải khớp origin cố định trong app.
Bindings: `IPA_TEMP_KV` (namespace riêng), `PUBLIC_ORIGIN` (origin HTTPS chính xác),
`UPLOAD_ENABLED_UNTIL` (Unix giây), `PILOT_UPLOAD_SECRET` (secret riêng cho thử nghiệm).
Không đưa mã lên repo hoặc vào file IPA. Không bật logging thu thập URL mang mã tải.
Sau khi mã hết hạn, upload bị tắt; link của IPA đã upload vẫn hết hạn theo TTL của chính nó.

Nghiệm thu bằng một IPA nhỏ đã ký và hồ sơ Apple hợp lệ: bấm cài, thấy hộp xác nhận và mở được app.
Việc tạo manifest thành công không xác nhận chữ ký hoặc việc cài xong trên iPhone.

Từ bản có **Nạp tệp kích hoạt**, nạp một lần trong Cài đặt để xác nhận việc gửi IPA
đã ký sang kho thử. JSON riêng có `version: 1`, `origin`, `expiresAt` (Unix giây) và
`uploadCode`. Giữ file riêng, không commit vào repo. Ứng dụng chỉ nhận origin đã định sẵn,
cất quyền thử trong Keychain trên máy và tự gọi iOS khi bấm Cài đặt cho gói đã ký.
Chọn **Tắt cài qua HTTPS** để xóa quyền trên máy. Không bỏ hộp xác nhận của iOS.

## IPA thử riêng, đã nhúng quyền

Chỉ áp dụng cho tester đã đồng ý. Không gửi file kết quả ra ngoài cuộc thử: người có IPA
có thể trích mã tải. Mã có ngày hết hạn phía Cloudflare. Khi ngừng thử, thu hồi secret
và tắt upload phía Worker; xóa riêng những IPA thử còn hiệu lực nếu cần ngừng tải ngay.

- Không đưa cấu hình thật vào source. Hai workflow chuẩn vẫn cho IPA không có mã và sẽ
  từ chối nếu vô tình đóng gói quyền thử.
- Nếu dùng Codemagic, khai báo biến bí mật `KHOIPA_PRIVATE_PILOT_JSON` trong group
  `khoipa_private_pilot`, giá trị là nguyên nội dung JSON kích hoạt đã cấp. Chạy riêng
  **Kho IPA Sign - Bản thử riêng (chưa ký)**. Đầu ra chưa ký, phải ký bằng chứng chỉ/hồ sơ
  Apple đúng thiết bị trước khi cài lên máy thử.
- Hoặc build IPA nguồn workflow thường và làm hậu kỳ ngoài CI:
  `python3 branding/make_private_pilot.py <nguồn-chưa-ký.ipa> <bản-thử-riêng.ipa>`.
  Biến bí mật chỉ cần ở môi trường chạy hậu kỳ. Không sửa một IPA đã ký.
- Khi bản thử riêng mở, người dùng có thể bấm **Cài đặt** cho IPA đã ký mà không nạp gì.
  Hộp xác nhận hệ thống và mọi kiểm tra chữ ký của iOS vẫn giữ.
