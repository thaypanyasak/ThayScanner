# SmartScan — Agent & Engineering Rules (`AGENTS.md`)

> Mandatory architecture, performance, iOS, and UI constraints for every contribution in this repository.

## 1. Architecture
- **Pattern:** Feature-First + Clean Layered (`presentation` / `application` / `domain` / `data`).
- **State Management:** `flutter_riverpod` using modern `Notifier` / `AsyncNotifier` APIs only. Never use legacy `StateNotifier` or `ChangeNotifierProvider`.
- **Async Safety:** Always check `if (!ref.mounted) return;` or `if (!mounted) return;` after `await` before updating state or navigating.
- **Navigation:** `go_router` with routes: `/`, `/document/:id`, `/document/:id/page/:pageId`, `/settings`.
- **Error Handling:** Use sealed `AppResult<T>` (`AppSuccess`, `AppCancelled`, `AppPermissionDenied`, `AppFailure`) for scanner, IO, and export operations.

## 2. Scanner & Platform Rules (iOS 13.0+)
- **Required Scanner Package:** `cunning_document_scanner` (wraps Apple VisionKit on iOS).
- **Forbidden Package:** NEVER use `google_mlkit_document_scanner` (does not support native iOS).
- **Use Modern API:** Call `CunningDocumentScanner.scanDocuments(...)` — handle `null`/empty lists as `AppCancelled` and permission exceptions as `AppPermissionDenied`.
- **Simulator Safety:** Never assume camera hardware exists on iOS Simulator; gracefully surface errors and allow gallery import testing.
- **iOS Config:** Minimum deployment target `13.0` in `ios/Podfile` and Xcode project; Vietnamese `NSCameraUsageDescription` and `NSPhotoLibraryUsageDescription` plus `CFBundleLocalizations` (`vi`, `en`) in `ios/Runner/Info.plist`.

## 3. Non-Destructive Storage & Data Integrity
- **Never overwrite originals:** Immediately copy scanned/imported images from temporary plugin caches to `<ApplicationDocumentsDirectory>/scanner_data/<documentId>/originals/`.
- **Per-document folder structure:**
  - `originals/` — immutable source images
  - `processed/` — filter/adjustment cache keyed by `(pageId, filterType, brightness, contrast, rotation, maxDimension)`
  - `thumbnails/` — ~320px thumbnails for Home & Editor grids
  - `exports/` — generated PDFs
- **Drift (SQLite):** Enforce `PRAGMA foreign_keys = ON`.
  - Deleting a page MUST delete its physical files, re-index `orderIndex` (`0..N-1`), and update `coverThumbnailPath`.
  - Deleting a document MUST cascade delete DB records and delete `<documentId>/` directory on disk.

## 4. Performance & Memory Rules
- **UI Thread Budget:** NEVER decode, resize, rotate, apply filters, or encode PDFs on the UI thread. Always run heavy image/PDF work inside `Isolate.run(...)`.
- **Thumbnail Discipline:** Home and Editor grids render only ~320px thumbnails. Never keep full-resolution `Uint8List` for multiple pages in memory.
- **Resource Cleanup:** Dispose all `TextEditingController`, `PageController`, `TransformationController`, `FocusNode`, and subscriptions cleanly.
- **PDF Source Fidelity:** Always render PDF pages directly from `originalImagePath` (applying metadata filter/brightness/contrast/rotation and target compression preset in Isolate), never from cached low-res thumbnails.

## 5. UI & Language Rules
- Follow `docs/design/MASTER.md` strictly for colors, typography (`Be Vietnam Pro`), radii, spacing (`8pt` grid), Light & Dark mode.
- **Zero hardcoded colors/fonts** outside `lib/app/theme.dart`.
- **Language:** All user-facing UI strings in natural Vietnamese.
- **Touch targets:** Minimum `44×44pt` on all interactive controls.
- **States:** Provide explicit loading, empty, and error states for every async flow plus appropriate `HapticFeedback`.
- **No emojis** as structural icons.

## 6. Quality Gates
Before concluding any milestone:
- `dart run build_runner build --delete-conflicting-outputs`
- `flutter analyze` → 0 errors, 0 warnings
- `flutter test` → 100% passing
- `flutter build ios --no-codesign` (when running on macOS/Xcode; otherwise audit `ios/` files explicitly)
