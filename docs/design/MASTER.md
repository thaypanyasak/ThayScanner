# SmartScan — Soft Minimal Cute Design System (`MASTER.md`)

> Single source of truth for SmartScan's **Soft Minimal & Cute** iOS aesthetic, **Light & Dark mode** pastel tokens, **Noto Sans Thai** typography, **Phosphor Icons**, and **60/120fps motion system**.

---

## 1. Visual Direction
Inspired by **Notion / Craft / Amie / GoodNotes**: airy, warm cream canvas in Light mode, calm night slate in Dark mode, generous pill & rounded-card geometry, zero harsh borders, pastel Duotone Phosphor badges, and springy tactile motion.

## 2. Color Tokens

### Light Mode (Warm Cream Pastel)
| Token | Hex | Role |
| :--- | :--- | :--- |
| `background` | `#F8F7F4` | Soft cream scaffold background |
| `surface` | `#FFFFFF` | Document cards, bottom sheets, bars |
| `surfaceSubtle` | `#F2F1EC` | Search field, thumbnail wells |
| `border` | `#ECEAE4` | Ultra-soft hairline divider |
| `primary` | `#5B7CFA` | Periwinkle Blue primary CTA |
| `primaryContainer` | `#EEF2FF` | Pastel periwinkle badge / active chip |
| `accent` | `#34C7A9` | Mint Green success / PDF badge |
| `cutePink` | `#FF8BA7` | Blush Pink subtle highlight |
| `textPrimary` | `#1E2430` | Crisp slate ink |
| `textSecondary` | `#7A8291` | Dates, subtitles, metadata |
| `danger` | `#EF5350` | Delete / destructive states |

### Dark Mode (Calm Night Slate)
| Token | Hex | Role |
| :--- | :--- | :--- |
| `background` | `#12141B` | Low-glare night background |
| `surface` | `#1B1E28` | Cards, panels |
| `surfaceElevated` | `#232734` | Bottom sheets, docks |
| `border` | `#2E3342` | Subtle dark separator |
| `primary` | `#8BA2FF` | Luminous periwinkle CTA |
| `primaryContainer` | `#232B4A` | Soft indigo badge / active chip |
| `accent` | `#56DFC4` | Mint glow highlight |
| `cutePink` | `#FFA6BE` | Soft blush highlight |
| `textPrimary` | `#F3F4F8` | Primary readable text |
| `textSecondary` | `#9AA2B2` | Secondary metadata |
| `danger` | `#FF7B7B` | Delete / destructive states |

## 3. Radii & Shadows
- **Card Radius:** `22`
- **Button / Pill Dock Radius:** `999` (pill) or `18`
- **Bottom Sheet Top Radius:** `28`
- **Input Radius:** `18`
- **Soft Shadow:** `blurRadius: 16`, `offset: Offset(0, 6)`, `opacity: 0.04–0.06`

## 4. Typography (`NotoSansThai` — 100% Offline Bundled)
- Line height **`1.35–1.45`** across all styles so Thai upper/lower vowels and tone marks (`่ ้ ๊ ๋ ิ ี ุ ู`) never clip.
- Primary locale: **`th`** (`ไทย`).

## 5. Iconography (`phosphoricons_flutter`)
- **Duotone (`PhosphorIcon`):** Empty states, hero badges, Settings & Export highlights.
- **Regular:** Navigation & everyday actions.
- **Bold / Fill:** Active chips, selected toggles, primary CTAs.

## 6. Motion Tokens
- `CuteTapBounce`: press `0.94` → spring release `Curves.easeOutBack` (`180ms`).
- `AnimatedThemeToggle`: Sun ↔ Moon `90°` rotate + scale.
- Route transition: Fade + subtle Slide + Scale (`0.97 → 1.0`, `260ms`, `Curves.easeOutCubic`).
- Respect `MediaQuery.disableAnimationsOf(context)`.
