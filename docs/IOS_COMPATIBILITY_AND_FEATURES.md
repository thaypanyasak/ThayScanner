# SmartScan — Báo cáo kiểm tra tương thích iOS & Danh sách chức năng

> Ngày kiểm tra: 21/12/2026  
> Phiên bản Flutter/Dart: `3.29.3` / `3.7.2`  
> Nền tảng mục tiêu: **iOS 13.0+** (ưu tiên), Android API 24+, Chrome Web (xem thử nhanh UI)

---

## 1. Kết quả kiểm tra tương thích iOS (Audit thực tế)

### 1.1 Cấu hình native iOS
| Hạng mục | File | Trạng thái | Ghi chú |
| :--- | :--- | :---: | :--- |
| Deployment Target `13.0` | `ios/Podfile`, `ios/Runner.xcodeproj/project.pbxproj` | ✅ Đạt | Đã đồng bộ `13.0` ở cả Podfile & 3 cấu hình Xcode (Debug/Profile/Release) |
| Quyền Camera tiếng Việt | `ios/Runner/Info.plist` (`NSCameraUsageDescription`) | ✅ Đạt | Mô tả rõ ràng bằng tiếng Việt |
| Quyền Thư viện ảnh tiếng Việt | `ios/Runner/Info.plist` (`NSPhotoLibraryUsageDescription`, `NSPhotoLibraryAddUsageDescription`) | ✅ Đạt | Đầy đủ quyền đọc & lưu ảnh |
| Ngôn ngữ ứng dụng | `ios/Runner/Info.plist` (`CFBundleLocalizations`) | ✅ Đạt | `vi`, `en`; `CFBundleDisplayName = SmartScan` |
| CocoaPods permission flags | `ios/Podfile` (`GCC_PREPROCESSOR_DEFINITIONS`) | ✅ Đạt | Đã bật `PERMISSION_CAMERA=1`, `PERMISSION_PHOTOS=1` |
| Ký & cài bằng ESign (unsigned `.ipa`) | `.github/workflows/ios-unsigned-ipa.yml` | ✅ Đạt | Không dùng iCloud/Push/App Group entitlement đặc biệt nên ký bằng certificate cá nhân ESign chạy bình thường |

### 1.2 Tương thích từng module trên iPhone thật (iOS 13.0+)
| Module / Tính năng | Package / Công nghệ | Trạng thái iOS | Ghi chú chi tiết |
| :--- | :--- | :---: | :--- |
| **Quét tài liệu Camera (VisionKit)** | `cunning_document_scanner ^1.4.0` | ✅ Hoạt động tốt | Gọi `VNDocumentCameraViewController` (tự đóng khung viền giấy real-time, auto-capture, nắn phối cảnh, chụp nhiều trang). Không chạy được trên iOS Simulator (không có camera). |
| **Nhập ảnh từ Thư viện (`PHPicker`)** | `cunning_document_scanner ^1.4.0` | ⚠️ **Cần nâng cấp** | Đã kiểm tra file native `SwiftCunningDocumentScannerPlugin.swift`: bản `1.4.0` **bỏ qua tham số `isGalleryImportAllowed` trên iOS**, nên bấm **"Nhập ảnh"** trên iPhone hiện tại **vẫn mở Camera VisionKit** thay vì Thư viện ảnh. **Cách sửa:** Tích hợp `image_picker` (`pickMultiImage()`) riêng cho luồng `importFromGallery()`. |
| **Xử lý quyền & mở Cài đặt** | `permission_handler ^12.0.3` | ✅ Hoạt động tốt | Hiện dialog tiếng Việt kèm nút **Mở Cài đặt** khi bị từ chối quyền |
| **Database SQLite (Folders, Docs, Pages)** | `drift ^2.31.0`, `sqlite3_flutter_libs` | ✅ Hoạt động tốt | Bật `PRAGMA foreign_keys = ON`, cascade delete, stream cập nhật realtime |
| **Lưu trữ ảnh không phá hủy** | `path_provider`, `FileStorageService` | ✅ Hoạt động tốt | Copy ảnh gốc vào `Documents/scanner_data/<docId>/originals/`, không bao giờ ghi đè ảnh gốc |
| **5 bộ lọc ảnh & xoay/chỉnh sáng** | `image ^4.5.4` + `Isolate.run` | ✅ Hoạt động tốt | Chạy nền trong Isolate, không giật UI thread |
| **Xuất PDF, Xem trước, In & Chia sẻ** | `pdf`, `printing`, `share_plus`, `open_filex` | ✅ Hoạt động tốt | Luôn render từ ảnh gốc, mở được iOS Share Sheet (Lưu vào Files, AirDrop, Zalo, Mail...) |
| **Font tiếng Việt & giao diện Light/Dark** | `google_fonts` (`Be Vietnam Pro`) | ✅ Hoạt động tốt | Dấu tiếng Việt rõ nét; có fallback hệ thống nếu thiết bị offline lần đầu |
| **Dọn file tạm sau khi quét** | `SwiftCunningDocumentScannerPlugin.swift` | ⚠️ Lưu ý nhỏ | Plugin 1.4.0 ghi ảnh tạm ra thư mục `Documents/` gốc trước khi app copy vào `scanner_data/`. Hoạt động bình thường nhưng về lâu dài nên dọn file tạm `yyyyMMdd-HHmmss-*.jpg` để tiết kiệm bộ nhớ. |

---

## 2. Danh sách đầy đủ các chức năng hiện có

### A. Màn hình chính — Home (`/`)
- Top bar có tên ứng dụng **SmartScan**, nút chuyển đổi **Lưới (Grid) / Danh sách (List)**, nút **Cài đặt**.
- **Tìm kiếm realtime** theo tên tài liệu (có nút xóa nhanh từ khóa).
- **Lọc theo thư mục:** chip `Tất cả`, các thư mục tự tạo kèm chấm màu, nút **`+ Thư mục`** chọn 6 màu accent.
- **Card tài liệu:** ảnh bìa thumbnail (`~320px`), badge số trang, tên tài liệu, ngày giờ cập nhật, chấm màu thư mục.
- **Menu `...` trên từng tài liệu:**
  - Đổi tên tài liệu
  - Di chuyển tới thư mục
  - Xuất PDF nhanh
  - Xóa tài liệu (có hộp thoại xác nhận, xóa cả DB lẫn toàn bộ thư mục file)
- **Trạng thái trống (Empty state)** rõ ràng kèm nút **Quét tài liệu đầu tiên**.
- **Nút nổi góc dưới:** **Nhập ảnh** và **Quét ngay** (kèm overlay tiến độ khi lưu trang).

### B. Quét & Lưu trữ (`features/scanner`)
- Quét nhiều trang liên tiếp bằng **Apple VisionKit** trên iOS (nắn phối cảnh, tự bắt viền giấy).
- Hỗ trợ 2 chế độ: **tạo tài liệu mới** (tên mặc định `"Tài liệu dd-MM-yyyy HH:mm"`) hoặc **quét/thêm trang** vào tài liệu đang mở.
- Xử lý đầy đủ 4 kết quả bằng sealed `AppResult<T>`: thành công, user hủy quét, từ chối quyền, lỗi thiết bị/simulator.
- Pipeline an toàn: copy ảnh gốc về `originals/` → tạo thumbnail `~320px` bằng Isolate → lưu transaction vào SQLite → mở thẳng màn hình Editor.
- Trên **Chrome Web:** tự chuyển sang `<input type="file" accept="image/*" multiple>` để chọn ảnh từ máy tính xem thử.

### C. Trình chỉnh sửa tài liệu — Editor (`/document/:id`)
- Chạm tên tài liệu trên AppBar để **đổi tên nhanh**.
- Lưới hiển thị các trang theo đúng góc xoay hiện tại, badge số thứ tự (`1, 2, 3...`), badge tên bộ lọc đang dùng.
- **Kéo-thả sắp xếp thứ tự trang** (long-press drag & drop) kèm haptic feedback, lưu DB & cập nhật ảnh bìa ngay khi thả.
- Chế độ **Chọn nhiều (`Chọn`)** để xoay `90°` hoặc xóa hàng loạt.
- Ô **`+ Thêm trang`** ở cuối lưới (chọn Quét thêm bằng Camera / Thêm từ Thư viện).
- **Bottom Action Bar cố định:** `Thêm` | `Xoay 90°` | `Filter` (áp chung cho toàn bộ trang) | `Xóa` (khi chọn nhiều) | **`Xuất PDF`**.

### D. Xem lớn & Bộ lọc ảnh — Page Preview (`/document/:id/page/:pageId`)
- **Vuốt ngang (`PageView`)** chuyển trang, **phóng to/thu nhỏ (`InteractiveViewer` 1×–4×)**.
- **Nhấn giữ ảnh** để so sánh **Trước (Ảnh gốc) / Sau (Đã áp filter)** kèm nhãn `Ảnh gốc`.
- **5 chế độ Filter kiểu CamScanner** (chạy trong Isolate + cache ổ đĩa):
  1. `Gốc` — Giữ nguyên ảnh gốc
  2. `Màu nét` — Tăng tương phản, làm sáng nền giấy, nổi màu mực/dấu
  3. `Làm sáng` — Tăng sáng & giảm bóng nhẹ cho ảnh thiếu sáng
  4. `Xám` — Thang xám tăng độ tương phản chữ
  5. `Trắng đen` — **Adaptive Thresholding** (Integral Image `O(W×H)`) khử bóng tay & nền giấy vàng
- Thanh chọn filter ngang có **ảnh thumbnail preview nhỏ** của trang hiện tại.
- **2 thanh trượt chỉnh tinh:** `Độ sáng` (`-0.4 .. +0.4`) và `Tương phản` (`0.7 .. 1.8`).
- Nút **Đặt lại gốc**, **Áp dụng cho tất cả trang**, **Xoay 90°**, **Xóa trang**.

### E. Xuất & Chia sẻ PDF (`features/pdf_export`)
- Bottom sheet **`ExportPdfSheet`**:
  - Chỉnh tên file PDF (tự lọc ký tự cấm, tự đảm bảo đuôi `.pdf`).
  - Chọn **khổ giấy:** `A4`, `Letter`, `Tự động` (khớp tỉ lệ ảnh).
  - Chọn **chất lượng nén:** `Nhỏ` (`≤1200px, Q60`), `Vừa` (`≤1800px, Q78`), `Cao` (`≤2480px, Q90`).
  - Tùy chọn bật/tắt: **Thêm lề trắng nhỏ**, **Đánh số trang (`1 / N`)**, **Tự động xoay ngang / dọc**.
  - Nút **Xem trước** (`PdfPreview`, in, mở bằng app khác) và **Chia sẻ PDF** (iOS Share Sheet / tải file trên Chrome).
- **Render PDF chất lượng cao:** luôn đọc trực tiếp từ `originalImagePath` → áp filter/độ sáng/tương phản/xoay → nén JPEG → đóng gói PDF trong Isolate.

### F. Cài đặt (`/settings`)
- Chế độ giao diện: **Hệ thống / Sáng / Tối** (`ThemeMode`).
- Mặc định khi quét & xuất PDF: **Bộ lọc mặc định**, **Khổ giấy PDF mặc định**, **Chất lượng nén mặc định**.
- Lưu bền vững bằng `SharedPreferences`.

### G. Hỗ trợ xem thử nhẹ trên Chrome (`web/`)
- Tách riêng bằng conditional import (`dart.library.js_interop`) — không ảnh hưởng build iOS/Android.
- Chạy thật UI, tìm kiếm, thư mục, 5 bộ lọc, xoay/sắp xếp, xem trước & tải PDF bằng dữ liệu tạm trên RAM.

---

## 3. Việc nên làm tiếp (theo mức ưu tiên)
1. **Quan trọng:** Sửa luồng **"Nhập ảnh"** trên iOS bằng `image_picker` (`pickMultiImage()`) để mở đúng **Thư viện ảnh / PHPicker** thay vì mở Camera VisionKit.
2. **Tối ưu:** Dọn file ảnh tạm trong `Documents/` sau khi `VisionKitScannerService` copy xong vào `scanner_data/`.
3. **V2:** OCR tiếng Việt (Apple Vision `VNRecognizeTextRequest`), chữ ký điện tử, ghép CCCD 2 mặt lên A4, khóa Face ID (`local_auth`).
