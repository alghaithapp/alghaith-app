# Brief: Taxi waiting screen redesign (preview)

## Objective
High-fidelity Arabic RTL mobile screen preview for Alghaith Taxi **waiting for captain** state, including the new **أنا مستعجل** (+1000 IQD) control. Design-only HTML for stakeholder review — not wireframe, not generic mockup chrome; feels like a finished production app screen.

## Output
`C:\New folder\alghaith-app\mockups\taxi-waiting-hurry\index.html` (self-contained; optional `assets/`)

## Aesthetic direction
**Night radar glass** — deep teal map night field as full-bleed backdrop, soft radar pulse rings around pickup, frosted glass bottom sheet that owns the interaction. Premium mobility app, Arabic-first, calm urgency. Not dashboard, not purple AI gradient, not cream/serif terracotta, not newspaper.

## Brand
- Primary teal: `#0F4F5C` → `#178A82`
- Night map base: `#0B1C22` / `#122A32`
- Hurry accent: warm ember `#E67E22` / `#F5A623` (only for hurry CTA)
- Text: Cairo (Google Fonts), white / soft slate on glass

## Content (one phone viewport composition)
1. Full-bleed night map plane with pulsing search radar at pickup
2. Minimal top bar: back + live pill «الغيث تكسي»
3. Glass sheet:
   - Status: جاري البحث عن كابتن
   - Live fare (large) + chip if hurry bumps > 0
   - Trip meta: ذهاب فقط · مسافة · مؤقت بحث
   - Route snippet: from / to (short)
   - Primary CTA: **أنا مستعجل** — tap animates fare +1000 (demo JS)
   - Hint: كل ضغطة تزيد الأجرة 1000 د.ع
   - Secondary: إلغاء الطلب (text/outline, not competing)

## Motion (2–3)
- Radar pulse rings
- Sheet slide-up on load
- Fare count-up / CTA press feedback on hurry tap

## Constraints
- Mobile phone frame centered on desktop for review
- RTL Arabic
- No Unsplash/external stock
- Raster only if needed; prefer CSS atmosphere over decorative SVG clutter
- No fake stats rows, no promo badges on map, no card soup in hero
