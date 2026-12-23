# CatFit

Nuôi mèo bằng bước chạy. Chạy bộ để kiếm bước, đổi bước lấy đồ ăn và trang phục cho mèo; lười vận động thì mèo đói.

App chạy ngay tại: https://trietle2068.github.io/catfit/

## Cấu trúc

- `index.html`: toàn bộ app (HTML, CSS, JS trong một file).
- `meo-xep-khoi.html`: trò chơi xếp khối mèo, mở từ trang Nuôi mèo hoặc qua link riêng.
- `vendor/`: thư viện `@supabase/supabase-js` 2.49.4 và Leaflet 1.9.4 (bản đồ), để sẵn trong repo, không cần CDN. Ảnh bản đồ lấy từ OpenStreetMap.
- `supabase/schema.sql`: các bảng, quy tắc bảo mật (RLS) và quyền truy cập trên Supabase.
- `supabase/places.sql`: bảng `places`, lưu quán ăn và địa điểm thú vị mà người chạy ghim trên bản đồ.
- `supabase/friends.sql`: kết bạn (`friends`), quà gửi giữa bạn bè (`paws`), tên đăng nhập công khai trên hồ sơ; chỉ tài khoản đã đăng ký mới được đăng bài, thả tim, ghim địa điểm.

## Dữ liệu người dùng

- Mở app là có ngay một tài khoản tạm (ẩn danh), mèo tự lưu lên Supabase.
- Trong Cài đặt có thể tạo tên đăng nhập và mật khẩu, để sang máy khác vẫn giữ được mèo.
- Bảng `cats` chỉ chủ tài khoản đọc và ghi được.
- `profiles` (tên, bộ lông, số bước hôm nay), `posts` và `likes` thì ai cũng đọc được. Mỗi người chỉ sửa được phần của mình.
- `places` (ghim địa điểm) ai cũng xem được. Chỉ người ghim mới xoá được ghim của mình, mỗi người tối đa 20 ghim mỗi giờ.

Khoá trong `index.html` là khoá công khai (anon) của Supabase. Khoá này được phép nằm trong code chạy trên trình duyệt, vì dữ liệu đã được các quy tắc RLS bảo vệ.

## Chạy thử trên máy

```bash
python3 -m http.server 8000
```

Sau đó mở http://localhost:8000. Đếm bước chân và GPS chỉ hoạt động khi chạy qua HTTPS, ví dụ trên GitHub Pages.

- **Cài như app (PWA):** `manifest.webmanifest`, `sw.js` và thư mục `icons/`. Trên Android bấm "Cài CatFit" trong Cài đặt; trên iPhone mở bằng Safari, Chia sẻ, Thêm vào MH chính.
