# SmartScan — Kế hoạch chức năng & Kiến trúc (Flutter iOS Document Scanner)

Tài liệu đặc tả **cấu trúc thư mục best practice, schema dữ liệu, danh sách module/function, luồng xử lý và roadmap** để xây dựng ứng dụng quét tài liệu giống **CamScanner** trên iOS bằng **Flutter**.

> **Mục tiêu:** File này đóng vai trò *Single Source of Truth* (nguồn chuẩn duy nhất) — bạn có thể tự code theo hoặc đính kèm trực tiếp cho AI coding agent (Claude Code, Cursor, Antigravity, Gemini CLI) kèm các skill `ui-ux-pro-max` + `flutter/skills` + `dart-lang/skills`.

---

## 1. Tổng quan & Phạm vi tính năng

### Phạm vi MVP (Bắt buộc)
- **Quét nhanh & tự đóng khung văn bản (iOS VisionKit):** Nhận diện viền giấy real-time, auto-capture, nắn phối cảnh, chụp liên tục nhiều trang.
- **Nhập ảnh từ thư viện (`PHPicker`):** Chọn nhiều ảnh có sẵn để ghép vào tài liệu PDF.
- **Quản lý tài liệu (Home):** Tìm kiếm realtime, phân loại theo thư mục, chuyển đổi Grid/List, đổi tên, xóa.
- **Chỉnh sửa tài liệu (Editor):** Xoay `0/90/180/270°`, thêm trang, xóa trang (đơn/nhiều trang), kéo-thả sắp xếp thứ tự, luôn giữ ảnh gốc để chỉnh sửa không phá hủy.
- **5 chế độ Filter kiểu CamScanner:** `Gốc`, `Màu nét (Magic Color)`, `Làm sáng`, `Xám`, `Trắng đen (Adaptive Threshold khử bóng nền)` + chỉnh tinh Độ sáng/Tương phản + so sánh Trước/Sau.
- **Xuất & Chia sẻ PDF:** Chọn khổ giấy (`A4`, `Letter`, `Tự động`), 3 mức nén dung lượng, lề trắng, đánh số trang (`1 / N`), tự xoay ngang/dọc theo ảnh, xem trước PDF, in và mở iOS Share Sheet (Lưu vào Files, AirDrop, Email...).
- **Cài đặt mặc định:** Khổ giấy mặc định, filter mặc định, chất lượng nén mặc định, giao diện (`System` / `Light` / `Dark`).

### Phạm vi V2 (Mở rộng nâng cao)
- OCR tiếng Việt / Anh offline bằng Apple Vision (`VNRecognizeTextRequest`).
- Chữ ký điện tử (vẽ nền trong suốt, kéo-thả lên trang PDF).
- Chế độ quét CCCD / Thẻ 2 mặt (ghép mặt trước & sau lên cùng 1 trang A4).
- Khóa ứng dụng bằng Face ID / Passcode (`local_auth`).
- Thay Camera mặc định VisionKit bằng `AVCaptureSession` + `Vision` + `Core Image` (Swift) nếu muốn custom 100% UI camera.

---

## 2. Tech Stack & Lưu ý kỹ thuật quan trọng

| Hạng mục | Lựa chọn | Ghi chú |
| :--- | :--- | :--- |
| **Framework** | Flutter (`>= 3.35`), Dart 3 | Ưu tiên **iOS 13.0+**, giữ tương thích Android API 24+ |
| **Architecture** | Feature-First + Clean Layered | `presentation` / `application` / `domain` / `data` |
| **State Management** | `flutter_riverpod` (v3.x) | Dùng `Notifier` / `AsyncNotifier`, luôn check `if (!ref.mounted) return;` sau `await` |
| **Navigation** | `go_router` | `/`, `/document/:id`, `/document/:id/page/:pageId`, `/settings` |
| **Document Scanner** | `cunning_document_scanner` (`^3.1.0`) | Dùng `scanDocuments()` (Apple VisionKit trên iOS). **Không** dùng `getPictures()` đã deprecated và **không** dùng `google_mlkit_document_scanner` cho iOS (chỉ hỗ trợ Android) |
| **Local Database** | `drift` (SQLite) | Foreign keys + cascade delete + reactive `Stream` |
| **Image Processing** | `image` (chạy trong `Isolate.run`) | Cấm decode/resize/filter trên UI thread |
| **PDF & Share** | `pdf`, `printing`, `share_plus`, `open_filex` | Nén JPEG trong Isolate trước khi nhúng vào PDF |
| **Storage / Prefs** | `path_provider`, `shared_preferences`, `uuid` | Lưu ảnh gốc cố định trong `Documents/scanner_data/` |

---

## 3. Cấu trúc thư mục Best Practice (Feature-First)

```text
smart_scan/
├── AGENTS.md                           # Quy tắc cứng cho AI coding agent
├── pubspec.yaml
├── analysis_options.yaml               # Strict lint rules (Effective Dart)
├── docs/
│   ├── PROJECT_PLAN.md                 # Tài liệu kế hoạch chức năng này
│   └── design/
│       └── MASTER.md                   # Design system sinh từ skill ui-ux-pro-max
├── ios/
│   └── Runner/
│       └── Info.plist                  # Quyền Camera, Photo Library, Localization vi/en
├── lib/
│   ├── main.dart                       # Bootstrap SharedPreferences & ProviderScope
│   ├── app/
│   │   ├── app.dart                    # MaterialApp.router, Theme, Locales (vi, en)
│   │   ├── router.dart                 # Cấu hình GoRouter
│   │   └── theme.dart                  # AppColors & AppTheme (Light/Dark từ MASTER.md)
│   ├── core/
│   │   ├── constants/
│   │   │   └── app_constants.dart      # Tên thư mục, kích thước thumbnail, max pages
│   │   ├── errors/
│   │   │   └── app_result.dart         # Sealed AppResult<T> (Success/Cancelled/PermissionDenied/Failure)
│   │   ├── services/
│   │   │   ├── file_storage_service.dart
│   │   │   └── image_filter_service.dart
│   │   └── utils/
│   │       └── filename_sanitizer.dart
│   └── features/
│       ├── documents/
│       │   ├── domain/
│       │   │   └── document_models.dart
│       │   ├── data/
│       │   │   ├── app_database.dart
│       │   │   └── document_repository.dart
│       │   ├── application/
│       │   │   └── documents_providers.dart
│       │   └── presentation/
│       │       ├── home_screen.dart
│       │       └── widgets/
│       │           └── document_card.dart
│       ├── scanner/
│       │   ├── domain/
│       │   │   └── document_scanner_service.dart
│       │   ├── data/
│       │   │   └── visionkit_scanner_service.dart
│       │   └── application/
│       │       └── scanner_controller.dart
│       ├── editor/
│       │   ├── application/
│       │   │   └── editor_controller.dart
│       │   └── presentation/
│       │       ├── document_editor_screen.dart
│       │       └── page_preview_screen.dart
│       ├── pdf_export/
│       │   ├── domain/
│       │   │   └── pdf_export_options.dart
│       │   ├── data/
│       │   │   └── pdf_export_service.dart
│       │   └── presentation/
│       │       └── export_pdf_sheet.dart
│       └── settings/
│           ├── domain/
│           │   └── app_settings.dart
│           ├── data/
│           │   └── settings_repository.dart
│           └── presentation/
│               └── settings_screen.dart
└── test/
    ├── filename_sanitizer_test.dart
    ├── document_repository_test.dart
    ├── image_filter_service_test.dart
    └── pdf_export_service_test.dart
```

---

## 4. Kiến trúc lưu trữ Non-Destructive & Database Schema

### 4.1 Cấu trúc thư mục file trên thiết bị
```text
<ApplicationDocumentsDirectory>/scanner_data/<documentId>/
├── originals/     # Ảnh gốc sau khi quét/crop — TUYỆT ĐỐI không ghi đè
├── processed/     # Cache ảnh đã áp filter (<pageId>_<filter>_b<x>_c<y>_r<t>_d<size>.jpg)
├── thumbnails/    # Ảnh nhỏ ~320px phục vụ Home & lưới kéo-thả Editor
└── exports/       # File PDF đã xuất
```

### 4.2 Schema Drift (SQLite) — bật `PRAGMA foreign_keys = ON`

1. **`folders`**
   - `id` (TEXT, PK — UUID)
   - `name` (TEXT)
   - `colorHex` (TEXT, default `#0A66C2`)
   - `createdAt` (DATETIME)

2. **`documents`**
   - `id` (TEXT, PK — UUID)
   - `title` (TEXT)
   - `folderId` (TEXT, nullable, FK → `folders.id`, `ON DELETE SET NULL`)
   - `createdAt` (DATETIME)
   - `updatedAt` (DATETIME)
   - `coverThumbnailPath` (TEXT, nullable)
   - `lastExportedPdfPath` (TEXT, nullable)

3. **`document_pages`**
   - `id` (TEXT, PK — UUID)
   - `documentId` (TEXT, FK → `documents.id`, `ON DELETE CASCADE`)
   - `orderIndex` (INTEGER — luôn liên tục `0..N-1`)
   - `originalImagePath` (TEXT)
   - `processedImagePath` (TEXT, nullable)
   - `thumbnailPath` (TEXT)
   - `filterType` (TEXT — `original | magicColor | lighten | grayscale | blackWhite`)
   - `brightness` (REAL, default `0.0`, khoảng `-0.4 .. +0.4`)
   - `contrast` (REAL, default `1.0`, khoảng `0.7 .. 1.8`)
   - `rotationQuarterTurns` (INTEGER, default `0`, giá trị `0..3`)
   - `createdAt` (DATETIME)

---

## 5. Đặc tả chi tiết từng Module & Function

### 5.1 Core (`lib/core/`)

| File / Class | Function | Input → Output | Mô tả & Edge Case |
| :--- | :--- | :--- | :--- |
| `AppResult<T>` | Sealed hierarchy | `AppSuccess`, `AppCancelled`, `AppPermissionDenied`, `AppFailure` | Chuẩn hóa mọi thao tác camera / IO để UI xử lý đầy đủ bằng `switch` exhaustive |
| `FilenameSanitizer` | `sanitize(input)` | `String` → `String` | Loại bỏ ký tự cấm (`\ / : * ? " < > \|`), gom khoảng trắng, fallback `tai_lieu`, giới hạn 80 ký tự |
| `FilenameSanitizer` | `ensurePdfExtension(rawName)` | `String` → `String` | Đảm bảo luôn kết thúc đúng 1 lần bằng `.pdf` |
| `FileStorageService` | `copyOriginalImage(docId, pageId, sourcePath)` | → `Future<String>` | Copy ngay file từ cache plugin (`Library/Caches/`) sang `originals/` trước khi hệ điều hành thu hồi |
| `FileStorageService` | `createThumbnail(docId, pageId, originalPath)` | → `Future<String>` | Chạy trong `Isolate.run`, bake EXIF orientation, resize max `320px`, lưu JPEG quality `75` |
| `FileStorageService` | `deletePageFiles(...)` / `deleteDocumentDirectory(docId)` | → `Future<void>` | Dọn sạch file vật lý tránh rò rỉ dung lượng |
| `ImageFilterService` | `renderToCache(docId, pageId, originalPath, params)` | → `Future<String>` | Kiểm tra cache key trước; nếu chưa có mới chạy `Isolate.run` để render và lưu vào `processed/` |
| `ImageFilterService` | `processImageBytes(rawBytes, params)` | `Uint8List` → `Uint8List` | Pure function (dễ unit test): decode → bake orientation → resize → rotate → áp 1 trong 5 filter → chỉnh brightness/contrast → encode JPEG |

**Chi tiết thuật toán 5 Filter:**
1. **`original`**: Giữ nguyên ảnh gốc (chỉ bake EXIF + rotate/resize khi cần).
2. **`magicColor`**: Tăng contrast (`~1.32`), sáng nhẹ (`~1.08`), tăng saturation (`~1.18`) để chữ đậm và màu dấu/chữ ký nổi bật.
3. **`lighten`**: Tăng sáng (`~1.22`), giảm gamma (`~0.9`) cho ảnh chụp thiếu sáng.
4. **`grayscale`**: Chuyển xám + tăng tương phản (`~1.28`).
5. **`blackWhite`**: **Adaptive Thresholding bằng Integral Image (`O(W×H)`)** — tính ngưỡng trung bình cục bộ theo cửa sổ để khử bóng tay và nền giấy ngả vàng, xuất chữ đen nền trắng sắc nét.

---

### 5.2 Scanner (`lib/features/scanner/`)

| Class | Function | Hành vi chính |
| :--- | :--- | :--- |
| `DocumentScannerService` | `scanFromCamera({maxPages})` / `importFromGallery({maxPages})` / `cleanPluginCache()` | Interface trừu tượng để unit test bằng Fake Scanner mà không cần thiết bị thật |
| `VisionKitScannerService` | `_runScan(source, maxPages)` | Gọi `CunningDocumentScanner.scanDocuments(...)` với `IosScannerOptions(imageFormat: jpg, jpgCompressionQuality: 0.92)`. Map `null`/empty → `AppCancelled`, `CunningDocumentScannerException` có code permission/denied → `AppPermissionDenied` |
| `ScannerController` | `captureAndSave({fromGallery, targetDocumentId?, folderId?})` | Guard chống bấm đúp (`isBusy`) → gọi scanner → copy ảnh về `originals/` → tạo thumbnail bằng Isolate → nếu `targetDocumentId == null` thì tạo document mới (tên `"Tài liệu dd-MM-yyyy HH:mm"`), ngược lại `appendPages` → gọi `cleanPluginCache()` → trả về `AppResult<String>` (`documentId`) |

---

### 5.3 Documents / Home (`lib/features/documents/`)

| Class | Function | Hành vi chính |
| :--- | :--- | :--- |
| `DocumentRepository` | `watchFolders()` / `createFolder(name, colorHex)` | Stream danh sách thư mục sắp xếp theo tên |
| `DocumentRepository` | `watchDocuments({query, folderId})` | Lọc theo tên (case-insensitive) & thư mục, đính kèm `pageCount` |
| `DocumentRepository` | `createDocumentWithPages(...)` | Ghi `document` + tất cả `pages` trong 1 DB transaction |
| `DocumentRepository` | `appendPages(docId, newPages)` | Nối `orderIndex` tiếp theo, cập nhật `updatedAt` và `coverThumbnailPath` |
| `DocumentRepository` | `renameDocument` / `moveDocumentToFolder` / `updateLastExportedPdf` | Cập nhật metadata tài liệu |
| `DocumentRepository` | `reorderPages(docId, orderedPageIds)` | Ghi lại toàn bộ `orderIndex = 0..N-1` trong transaction và cập nhật ảnh bìa = trang đầu |
| `DocumentRepository` | `updatePageRotation(pageId, quarterTurns)` | Chuẩn hóa `(t % 4 + 4) % 4` |
| `DocumentRepository` | `updatePageFilter(...)` | Lưu filter, brightness, contrast và `processedImagePath` |
| `DocumentRepository` | `deletePage(docId, pageId)` | Xóa DB row → re-index `orderIndex` → cập nhật cover → xóa file vật lý |
| `DocumentRepository` | `deleteDocument(docId)` | Cascade xóa DB rows → xóa nguyên thư mục `scanner_data/<docId>/` |
| `HomeScreen` | UI | Search realtime, chips thư mục + tạo thư mục mới, toggle Grid/List, empty state, menu `...` (Đổi tên / Xuất PDF nhanh / Xóa có xác nhận), 2 nút nổi `Nhập ảnh` & `Quét ngay`, overlay tiến độ khi đang xử lý |

---

### 5.4 Editor & Page Preview (`lib/features/editor/`)

| Class | Function / Feature | Hành vi chính |
| :--- | :--- | :--- |
| `EditorController` | `reorderPages(docId, pages, oldIndex, newIndex)` | Cập nhật mảng cục bộ và lưu DB ngay khi thả |
| `EditorController` | `rotatePage90(page)` | Xoay +90° (non-destructive) |
| `EditorController` | `applyFilterToPage(page, filter, brightness, contrast)` | Render cache trong Isolate và lưu metadata |
| `EditorController` | `applyFilterToAllPages(pages, filter, brightness, contrast)` | Áp hàng loạt cho toàn bộ trang |
| `EditorController` | `deletePage(docId, pageId)` | Xóa trang và dọn file |
| `DocumentEditorScreen` | UI (`/document/:id`) | Chạm tiêu đề để đổi tên, kéo-thả sắp xếp có haptic feedback, chế độ chọn nhiều (`Chọn`) để xoay/xóa hàng loạt, bottom bar (`Thêm trang`, `Filter chung`, `Xuất PDF`) |
| `PagePreviewScreen` | UI (`/document/:id/page/:pageId`) | `PageView` vuốt đổi trang, `InteractiveViewer` pinch-to-zoom, nhấn giữ xem **ảnh gốc (Before/After)**, thanh 5 filter, slider Sáng/Tương phản, nút `Áp cho tất cả trang`, `Đặt lại gốc`, `Xoay 90°` |

---

### 5.5 PDF Export (`lib/features/pdf_export/`)

| Class | Function / Option | Chi tiết |
| :--- | :--- | :--- |
| `PdfPaperSize` | `a4`, `letter`, `auto` | `auto` giữ đúng tỉ lệ ảnh và chuẩn hóa cạnh dài về `~842pt` |
| `PdfCompressionPreset` | `compact` / `balanced` / `high` | `compact` (max `1200px`, Q`62`) · `balanced` (max `1800px`, Q`78`) · `high` (max `2480px`, Q`90`) |
| `PdfExportService` | `exportDocument(docId, pages, options)` | Sắp xếp theo `orderIndex`, chạy `Isolate.run`: đọc **luôn từ `originalImagePath`** → áp filter/rotation/resize/JPEG → đóng gói `pw.Document()` (lề, đánh số trang `i / N`, auto ngang/dọc) → lưu `exports/<safeName>.pdf` |
| `ExportPdfSheet` | UI Bottom Sheet | Sửa tên file, chọn khổ giấy, mức nén, bật/tắt lề trắng, đánh số trang, xoay tự động; nút `Xem trước` (`PdfPreview` + `OpenFilex`) và `Chia sẻ / Lưu` (`SharePlus`) |

---

### 5.6 Settings (`lib/features/settings/`)

- `AppSettings`: `defaultPaperSize`, `defaultCompression`, `defaultFilter`, `themeMode`.
- `SettingsController` (`Notifier<AppSettings>`): đọc/ghi qua `SharedPreferences`.
- `SettingsScreen` (`/settings`): dropdown cấu hình mặc định + `SegmentedButton` đổi Light / Dark / System.

---

## 6. Design System tóm tắt (`docs/design/MASTER.md`)

- **Light Mode:** Primary `#0A66C2`, PrimaryContainer `#E6F1FC`, Accent `#00A88F`, Background `#F6F7F9`, Surface `#FFFFFF`, Border `#E4E7EC`, Danger `#D92D20`.
- **Dark Mode:** Primary `#4DA3FF`, PrimaryContainer `#122C47`, Accent `#2DD4BF`, Background `#0E1116`, Surface `#181C24`, Border `#2A303C`, Danger `#F97066`.
- **Typography:** `Be Vietnam Pro` (hỗ trợ dấu tiếng Việt rõ nét).
- **Spacing & Hit Target:** Grid `8pt`, Card radius `16`, Button radius `14`, Sheet radius `24`, touch target `>= 44×44pt`.

---

## 7. Checklist cấu hình iOS (Trước khi chạy máy thật)

- [ ] Đặt `platform :ios, '13.0'` trong `ios/Podfile` (và Xcode Minimum Deployments `13.0`).
- [ ] Thêm `NSCameraUsageDescription` và `NSPhotoLibraryUsageDescription` vào `ios/Runner/Info.plist`.
- [ ] Thêm `CFBundleLocalizations` (`vi`, `en`) và `CFBundleDisplayName` vào `Info.plist` (để màn hình VisionKit & photo picker theo đúng ngôn ngữ app).
- [ ] Cài dependencies & sinh code Drift: `flutter pub get && dart run build_runner build --delete-conflicting-outputs`.
- [ ] Test trên **iPhone thật** (iOS Simulator không có camera nên không test được VisionKit).

---

## 8. Kế hoạch kiểm thử & Definition of Done

1. **Unit tests:**
   - `FilenameSanitizer`: ký tự cấm, rỗng, tránh trùng `.pdf`.
   - `DocumentRepository` (Drift in-memory DB): tạo tài liệu + nhiều trang, append, reorder cập nhật cover, xóa trang re-index + cascade.
   - `ImageFilterService`: kiểm tra cả 5 filter + rotation không lỗi và đúng kích thước sau xoay.
   - `PdfExportService`: xuất PDF > 0 bytes với header `%PDF` từ nhiều ảnh dọc/ngang xen kẽ.
2. **Quality gates:**
   - `flutter analyze` → **0 errors, 0 warnings**
   - `flutter test` → **pass 100%**
   - `flutter build ios --no-codesign` → **build native thành công**
3. **Manual QA trên iPhone thật:**
   - Từ chối quyền Camera rồi bật lại trong Settings.
   - Hủy màn hình scan không bị crash / không tạo tài liệu rỗng.
   - Quét 20–30 trang liên tiếp kiểm tra RAM, cuộn mượt, kéo-thả sắp xếp, xoay, đổi filter B&W, xuất PDF & mở bằng app Files.

---

## 9. Roadmap triển khai theo Milestone

| Giai đoạn | Thời lượng dự kiến | Kết quả bàn giao |
| :--- | :--- | :--- |
| **Phase 1 — Foundation** | Ngày 1–2 | `MASTER.md`, `AGENTS.md`, `AppTheme`, `GoRouter`, Drift DB, `FileStorageService`, cấu hình iOS |
| **Phase 2 — Scan & Home** | Ngày 3–5 | `VisionKitScannerService`, `ScannerController`, `HomeScreen` (search, folder, Grid/List) |
| **Phase 3 — Editor & Filters** | Ngày 6–9 | `DocumentEditorScreen` (reorder/rotate/multi-select/delete), `PagePreviewScreen` + 5 filter Isolate |
| **Phase 4 — PDF & Settings** | Ngày 10–12 | `PdfExportService`, `ExportPdfSheet` (A4/Letter/Auto, compression, preview, Share Sheet), `SettingsScreen` |
| **Phase 5 — QA & Release** | Ngày 13–14 | Unit tests, audit RAM/edge cases, TestFlight build |
| **Phase 6 — V2 Pro** | Sau MVP | OCR tiếng Việt (Apple Vision), chữ ký điện tử, ghép CCCD 2 mặt, khóa Face ID, nâng cấp Swift Core Image / custom camera |
