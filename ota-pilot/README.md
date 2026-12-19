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
