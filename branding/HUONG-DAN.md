# Kho IPA Sign — build bằng Codemagic

Bản dựa trên KSign, giữ ghi công Nyasami và Feather. App icon gốc được giữ ở 1024 × 1024, chỉ thêm chữ KHO IPA trong ảnh. Xcode dùng AppIcon làm icon chính cho iPhone/iPad. Tên hiển thị dưới biểu tượng iOS: **Ksign**. Tên trong phần Giới thiệu: **Kho IPA Sign**. Bundle ID riêng: `ua.pp.khoipa.sign`.

## Bấm build
1. Trong Codemagic, thêm repo **kuquan44444-glitch/Ksign** và dùng **codemagic.yaml**.
2. Chọn nhánh **khoipa-sign-semi-local** khi bấm **Start new build**. Chọn đúng workflow:
   - **Kho IPA Sign - IPA nguồn (chưa ký)**: lấy `KhoIPA-Sign-template.ipa` và SHA-256. Chưa cần khai báo chứng chỉ Apple, nhưng **không cài trực tiếp**. Đây là file mẫu để ký bằng chứng chỉ/provisioning hợp lệ sau khi thẩm định.
   - **Kho IPA Sign - kiểm thử iPhone (Ad Hoc)**: trong Codemagic khai báo Apple Distribution certificate và Ad Hoc provisioning profile cho `ua.pp.khoipa.sign`, có UDID của iPhone thử. Chỉ workflow này tạo bản QA cài được lên iPhone đã đăng ký. Không gửi khóa hoặc mật khẩu qua chat/Git.
3. Cài bản QA trên thiết bị và kiểm tra cả icon ở **Màn hình chính**, màn hình **Cài đặt**, **Giới thiệu**, đường dẫn web và Telegram, và luồng nhập chứng chỉ hợp lệ. Không bật nút cài cho khách trước bước này.

Cả hai workflow chỉ chạy khi chọn thủ công: không tự phát hành lên GitHub, App Store hay website. Không chạy Makefile beta của upstream. Build sẽ kiểm tra bundle, thiết lập icon chính và tài nguyên iOS; kiểm tra tự động không thay cho iPhone thật.

## Cài thử với Semi Local
- Giữ mạng trong lúc cài để iOS lấy manifest HTTPS từ `api.palera.in`. Ksign phục vụ IPA trên iPhone; không có tải IPA lên Cloudflare hay Backblaze, không dùng tệp kích hoạt. Không dùng Backloop trong nhánh này.
- Nếu cập nhật từ bản có tuỳ chọn Fully Local đã lưu, app chuyển lại sang Semi Local. Chọn **Server** làm phương thức cài nếu trước đó đã chọn iDevice.
- Dùng IPA có quyền thử và chứng chỉ/hồ sơ hợp lệ. Kiểm tra hộp xác nhận của iOS, app mở được sau khi cài và không có cảnh báo Backloop. Lặp lại qua Wi-Fi và qua dữ liệu di động.

## Đóng gói và nén IPA
- Ksign chuẩn bị IPA sau khi ký; bấm Cài dùng gói đó thay vì nén lại. Bản đã ký trước đây hoặc chưa có gói hoàn chỉnh vẫn dùng bước chuẩn bị cũ khi cài.
- Vào **Cài đặt → Archive & Extraction → Compression Level**: **Default** cân bằng, **Speed** nén nhanh, **Best** ưu tiên dung lượng, **None** không nén. Mức mới áp dụng cho lần ký hoặc xuất IPA tiếp theo; không thay file đã đóng gói.
- Cài một app và cài hàng loạt đều chuyển link trực tiếp cho iOS. Kiểm tra trên iPhone thật: không mở cửa sổ Safari nền đen, vẫn hiện xác nhận cài của hệ thống; thử cả một app cũ chưa có gói và một app vừa ký.

## Mã nguồn và giấy phép
Upstream được giữ nguyên trong lịch sử Git. Khi cung cấp IPA, phải cung cấp mã nguồn tương ứng của bản phát hành và giữ thông báo giấy phép/ghi công. Không đưa dữ liệu khách hoặc khóa vào repo/IPA.

Codemagic tạo mục ghi công từ các phụ thuộc đã ghim trước khi build. Không gọi plug-in LicensePlistBuildTool hoặc tắt kiểm tra plug-in của Xcode.
