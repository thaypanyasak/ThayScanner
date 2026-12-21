# SmartScan — Design System (`MASTER.md`)

> Single source of truth for visual design, typography, color tokens, spacing, motion, and accessibility.  
> Crafted for **iOS HIG** minimalism, **Vietnamese diacritics readability**, and **content-first document scanning** (Light & Dark mode).

---

## 1. Design Principles

1. **Content First (Tập trung vào tài liệu):** Chrome stays quiet and neutral (`#F6F7F9` / `#0E1116`) so white paper scans pop clearly with crisp subtle borders.
2. **Native iOS Rhythm:** Respect Safe Areas, Dynamic Type tolerance, sheet presentations (`border-radius: 24`), subtle hairline dividers, and crisp haptics (`HapticFeedback.selectionClick`, `mediumImpact`).
3. **One Clear Primary Action:** Each screen highlights exactly one hero action — `Quét ngay` on Home, `Xuất PDF` in Editor, `Áp dụng` / `Chia sẻ PDF` in Preview/Export.
4. **Zero Hardcoded Colors/Fonts:** Every screen reads exclusively from `AppTheme` / `ColorScheme` / `AppColorsExtension`.
5. **Accessible by Default:** Minimum touch target **44×44pt**, body contrast **≥ 4.5:1** in both Light and Dark mode, clear disabled/loading/error states, and no emojis as structural UI icons.

---

## 2. Color Tokens

### Light Mode
| Token | Hex | Role | Contrast Notes |
| :--- | :--- | :--- | :--- |
| `primary` | `#0A66C2` | Primary CTAs, active chips, FAB Scan | `5.7:1` on `#FFFFFF` |
| `onPrimary` | `#FFFFFF` | Text/icon on `primary` | `5.7:1` |
| `primaryContainer` | `#E6F1FC` | Selected chips, soft icon badges | Use `#084C91` foreground (`> 7:1`) |
| `onPrimaryContainer` | `#084C91` | Text/icon inside `primaryContainer` | `7.3:1` |
| `accent` | `#00A88F` | Success badges, PDF accent highlights | Decorative / large icons |
| `accentText` | `#007563` | Text accent on light surface | `5.5:1` on `#FFFFFF` |
| `background` | `#F6F7F9` | Scaffold background | Neutral cool gray |
| `surface` | `#FFFFFF` | Cards, sheets, bottom bars, inputs | Clear lift from background |
| `surfaceSubtle` | `#EEF1F5` | Thumbnail wells, search bar fill | Soft framing for paper |
| `border` | `#E4E7EC` | Card borders, hairline dividers | `1px` crisp separator |
| `textPrimary` | `#101828` | Titles, body primary | `17.5:1` on `#FFFFFF` |
| `textSecondary` | `#475467` | Metadata, dates, subtitles | `7.6:1` on `#FFFFFF` |
| `textTertiary` | `#667085` | Hints, placeholders, page badges | `4.9:1` on `#FFFFFF` |
| `danger` | `#D92D20` | Delete actions, permission alerts | `5.3:1` on `#FFFFFF` |
| `dangerContainer` | `#FEE4E2` | Destructive button soft tint | Pair with `#B42318` text |
| `warning` | `#B54708` | Non-blocking warnings | `5.1:1` on `#FFFFFF` |

### Dark Mode
| Token | Hex | Role | Contrast Notes |
| :--- | :--- | :--- | :--- |
| `primary` | `#4DA3FF` | Primary CTAs, active chips, FAB Scan | `7.4:1` on `#0E1116` |
| `onPrimary` | `#061E38` | Text/icon on `primary` | `6.8:1` |
| `primaryContainer` | `#122C47` | Selected chips, soft icon badges | Pair with `#A6D1FF` |
| `onPrimaryContainer` | `#A6D1FF` | Text/icon inside `primaryContainer` | `8.2:1` |
| `accent` | `#2DD4BF` | Success highlights, scan accents | `9.8:1` on `#0E1116` |
| `accentText` | `#2DD4BF` | Text accent on dark surface | `9.8:1` |
| `background` | `#0E1116` | Scaffold background | Low-glare slate black |
| `surface` | `#181C24` | Cards, sheets, bottom bars, inputs | Elevated neutral |
| `surfaceSubtle` | `#222834` | Thumbnail wells, search bar fill | Paper contrast frame |
| `border` | `#2A303C` | Card borders, hairline dividers | Clearly visible in dark |
| `textPrimary` | `#F2F4F7` | Titles, body primary | `15.4:1` on `#181C24` |
| `textSecondary` | `#A4AEC0` | Metadata, dates, subtitles | `6.8:1` on `#181C24` |
| `textTertiary` | `#8893A8` | Hints, placeholders | `5.1:1` on `#181C24` |
| `danger` | `#F97066` | Delete actions, permission alerts | `6.2:1` on `#181C24` |
| `dangerContainer` | `#3A1B1A` | Destructive button soft tint | Pair with `#FDA29B` |
| `warning` | `#FDB022` | Non-blocking warnings | `8.9:1` on `#181C24` |

### Folder Accent Palette (User-Selectable)
`#0A66C2` (Xanh dương) · `#00A88F` (Xanh ngọc) · `#7C3AED` (Tím) · `#D97706` (Hổ phách) · `#E11D48` (Hồng đỏ) · `#475467` (Xám thép)

---

## 3. Typography (`Be Vietnam Pro`)

Selected for clean geometry and crisp Vietnamese diacritic alignment (`ấ`, `ệ`, `ổ`, `ữ`, `đ`).

| Style | Size | Weight | Line Height | Tracking | Usage |
| :--- | :---: | :---: | :---: | :---: | :--- |
| `headlineMedium` | `24sp` | `700` | `1.25` | `-0.3` | Home App Title (`SmartScan`) |
| `titleLarge` | `18sp` | `600` | `1.30` | `-0.2` | Sheet titles, editor title |
| `titleMedium` | `15sp` | `600` | `1.35` | `0` | Document card title, settings row |
| `bodyMedium` | `14sp` | `400` | `1.45` | `0` | Body copy, dialog descriptions |
| `bodySmall` | `12sp` | `400` | `1.40` | `0.1` | Dates, file sizes, hints |
| `labelLarge` | `14sp` | `600` | `1.20` | `0.1` | Primary buttons, bottom actions |
| `labelSmall` | `11sp` | `600` | `1.15` | `0.2` | Page count badge (`3 trang`), index badge (`1`) |

---

## 4. Spacing, Radii & Elevation

- **Base Grid:** `8pt` (`xxs: 4`, `xs: 8`, `sm: 12`, `md: 16`, `lg: 20`, `xl: 24`, `xxl: 32`)
- **Screen Horizontal Padding:** `16pt` (portrait phone) / `24pt` (tablet)
- **Corner Radii:**
  - `card`: `16`
  - `button`: `14`
  - `input`: `12`
  - `thumbnail`: `10`
  - `sheet`: `24` (top corners)
  - `chip` / `badge`: `999` (pill)
- **Elevation:** Flat-border discipline — prefer `1px` `border` over heavy drop shadows. Only floating primary scan actions and dragged reorder tiles use subtle elevation (`blurRadius: 16, opacity: 0.14`).
- **Minimum Touch Target:** `44×44pt` on every button, icon button, chip, and list action.

---

## 5. Component Specifications

### Document Card (Grid & List)
- **Thumbnail Ratio:** `3:4` (paper portrait aspect) inside a `surfaceSubtle` frame with `1px` subtle border.
- **Page Count Badge:** Bottom-right pill over subtle scrim (`rgba(0,0,0,0.62)` with `#FFFFFF` label) showing count (`5`).
- **Metadata:** Title (`maxLines: 2` in Grid / `1` in List, ellipsis), updated date (`dd/MM/yyyy · HH:mm`), optional folder dot.
- **Overflow Menu (`...`):** Minimum `44×44pt` hit area; actions: `Đổi tên`, `Di chuyển thư mục`, `Xuất PDF nhanh`, `Xóa`.

### Floating Scan Bar (Home)
- Right-aligned bottom safe-area cluster:
  - Secondary pill button: **Nhập ảnh** (`surface`, `1px border`, photo icon).
  - Primary pill button: **Quét ngay** (`primary`, `onPrimary`, document scanner icon, height `52pt`).
- Subtle bottom gradient fade behind scroll content so list items never clash visually.

### Document Editor Grid (`/document/:id`)
- 2-column grid on standard phone width (3-column on wide/tablet ≥ 600pt).
- Long-press drag & drop to reorder with `HapticFeedback.mediumImpact()` and gentle scale `1.04`.
- Each tile displays thumbnail rotated by `rotationQuarterTurns`, corner page index badge (`1`, `2`, ...), and optional selection checkmark overlay in multi-select mode.
- Fixed Bottom Action Bar (`height >= 64pt + safe area`): `Thêm trang` | `Xoay 90°` | `Filter` | `Xóa` | `Xuất PDF` (highlighted primary pill).

### Page Preview & Filter Bar (`/document/:id/page/:pageId`)
- Dark neutral stage background (`#0E1116`) or theme surface for maximum paper inspection contrast.
- `PageView` horizontal swipe + `InteractiveViewer` pinch-to-zoom (`1.0x–4.0x`).
- Press-and-hold shows **Ảnh gốc** pill indicator and swaps live preview to original image immediately.
- Horizontal filter strip (`Gốc`, `Màu nét`, `Làm sáng`, `Xám`, `Trắng đen`) with tiny cached thumbnails.
- Two clean sliders: `Độ sáng` (`-0.4` to `+0.4`) and `Độ tương phản` (`0.7` to `1.8`).
- Dedicated button: `Áp dụng cho tất cả trang`.

### Export PDF Bottom Sheet
- Grab handle (`36×4pt`), rounded top corners `24pt`.
- Live filename input (auto-sanitized preview ending in `.pdf`).
- Segmented paper size (`A4`, `Letter`, `Tự động`).
- Segmented compression preset (`Nhỏ`, `Vừa`, `Cao`) with brief description.
- Toggles (`Lề trắng`, `Đánh số trang`, `Tự xoay ngang/dọc`).
- Dual CTA row: `Xem trước` (outlined) and `Chia sẻ PDF` (filled primary), plus `In` action in preview.

---

## 6. Iconography & Motion

- **Icon Family:** Rounded vector icons (`Icons.*_rounded` and `CupertinoIcons`), consistent `20–24pt` visual size inside `44×44pt` hit areas. Never use emojis as navigation or control icons.
- **Motion Tokens:**
  - Micro feedback: `120ms`, `Curves.easeOut`
  - Sheet / state transition: `220ms`, `Curves.easeOutCubic`
  - Reorder drop / zoom settle: `180ms`, `Curves.easeOut`
- **Haptics:**
  - `HapticFeedback.selectionClick()` for filter selection, view toggle, multi-select tap.
  - `HapticFeedback.mediumImpact()` for reorder pickup/drop, rotate, scan completed.
  - `HapticFeedback.lightImpact()` for copy/save success.
