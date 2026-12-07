# 09 — Exercise Animation: Real Cost & Feasibility Analysis

**Date Verified:** 2026-12-07  
**Library Scope (Exact Measured Count):** **498** illustrated exercises (out of 515 total; 17 sports use static icons), across **~18 shared movement families** (473 unique `.txt` files today).  
**Official Exchange Rates (ECB Reference Rate, 4 Dec 2026):**
- `1 EUR = 1.0801 USD` · `1 EUR = 5.3496 RON` (`1 USD = 0.9258 EUR = 4.9529 RON`)  
  Sources: [ECB Euro Foreign Exchange Reference Rates](https://www.ecb.europa.eu/stats/policy_and_exchange_rates/euro_reference_exchange_rates/html/index.en.html), [ECB RON](https://www.ecb.europa.eu/stats/policy_and_exchange_rates/euro_reference_exchange_rates/html/eurofxref-graph-ron.en.html), [ECB USD](https://www.ecb.europa.eu/stats/policy_and_exchange_rates/euro_reference_exchange_rates/html/eurofxref-graph-usd.en.html).

**Important Cost Discipline Note:** Access to Google Antigravity or a consumer AI plan (e.g., Google AI Pro `$19.99/mo`) does **NOT** include unlimited free API video generation (Veo 3.1 API on Vertex AI / Gemini API is billed separately per output second). No purchases or paid API calls were made during this audit.

---

## 1. Verified Official Tool & Service Pricing (Checked 2026-12-07)

| Tool / Service | Plan / Unit | Official Price (USD) | EUR Equiv. | RON Equiv. | License / Offline Notes | Source |
|---|---|---:|---:|---:|---|---|
| **Blender** | Open Source | **$0** | €0 | 0 RON | GPL v3; rendered outputs 100% owned | [blender.org](https://www.blender.org/) |
| **Adobe Mixamo** | Free w/ Adobe ID | **$0** | €0 | 0 RON | Royalty-free commercial use for rigged animations | [mixamo.com](https://www.mixamo.com/) |
| **Flutter `CustomPainter` / FFmpeg / Pillow** | Open Source | **$0** | €0 | 0 RON | BSD/LGPL; 100% local & offline | Official OSS |
| **Rive** | Cadet (annual) / Voyager (annual) | **$108/yr** ($9/mo) / **$384/yr** ($32/mo) | €100 / €356 | 535 / 1,902 RON | `.riv` files run 100% offline, never phone home; Free tier has splash screen | [rive.app/pricing](https://rive.app/pricing), [rive.app/docs](https://rive.app/docs/account-admin/pricing) |
| **LottieFiles** | Professional / Team | **$19.99/mo** / **$24.99/mo** | €18.51 / €23.14 | 99 / 124 RON | Cloud workspace; exported JSON runs offline | [lottiefiles.com](https://help.lottiefiles.com/choosing-the-right-plan-for-you) |
| **Meshy 3D AI** | Pro / Premium / Studio | **$20 / $40 / $70 /mo** | €18.5 / €37 / €65 | 99 / 198 / 347 RON | Commercial 3D mesh/prop generation | [meshy.ai/pricing](https://www.meshy.ai/pricing) |
| **Runway** | Standard / Pro / Dev API | **$12/mo** (yr) / **$28/mo** (yr) / **$0.01/credit** | €11.1 / €25.9 | 59 / 139 RON | ~116 credits / 4s clip on Seedance Fast (~$1.16/clip API) | [runway.com/pricing](https://runway.com/pricing), [docs.dev.runwayml.com](https://docs.dev.runwayml.com/guides/pricing/) |
| **Kling AI** | Standard / Pro / API | **$8.80/mo** / **$32.56/mo** / **$0.084/s (720p)** | €8.15 / €30.15 | 44 / 161 RON | Commercial use on paid plans; 5s 1080p clip ≈ $0.28–$0.61 | [kling.ai/dev/pricing](https://kling.ai/dev/pricing) |
| **Google Veo 3.1** | Gemini / Vertex API (per sec) | **$0.05/s** (Lite) · **$0.12/s** (Fast 1080p) · **$0.20/s** (Quality no-audio Vertex) · **$0.40/s** (w/ audio) | €0.046–€0.37/s | 0.25–1.98 RON/s | Separate from Google AI Pro ($19.99/mo Flow credits) | [aistudio.google.com/docs/pricing](https://aistudio.google.com/docs/pricing) |

*(Note: OpenAI Sora consumer app & API were discontinued in 2026 and are excluded.)*

---

## 2. Four Full-Library Scenarios (498 Exercises)

Assumptions marked **[EST]**:
- Commercial labor equivalent rate **[EST]**: **€45/hr** (`$48.60/hr`, `241 RON/hr`) for Flutter/graphics/QA freelance work; **0 cash** if performed as owner's own time.
- Human biomechanical QA **[EST]**: 5–8 min/exercise for procedural/rigged animations (~45–65 hrs for 498), 12–15 min/exercise for AI/3D multi-angle review (~100–125 hrs).

### Scenario 1 — Zero Additional Budget (Procedural 2D Articulated Skeleton Engine — Recommended Baseline)
- **Stack:** Pure Flutter `CustomPainter` 14-joint anatomical rig + modular equipment props + JSON keyframe catalog (`~1.3 KB/ex`, 60 FPS, Front+Side views, Tempo sync, Muscle highlights). 100% local, zero paid software/APIs.
- **Direct Cash Outlay:** **$0 / €0 / 0 RON**
- **Breakdown:** Software €0 · Licenses €0 · 3D Models €0 · AI/API/Tokens €0 · Cloud rendering €0 · Extra hardware €0 · Storage €0 (cuts APK by −9.16 MiB!).
- **Owner Time Invested [EST]:**
  - Engine + Flutter `CustomPainter` + Front/Side rig + props + Tempo/Muscle HUD: **40 hrs**
  - Authoring 18 movement family templates + 498 exercise JSON configs (script-assisted): **80 hrs**
  - Human biomechanical QA & sign-off (498 exercises @ ~6 min): **50 hrs**
  - Integration + unit/golden tests: **20 hrs**
  - **Total Effort:** **~190 hrs** (Commercial labor equivalent @ €45/hr: **€8,550 / $9,235 / 45,739 RON**)
- **Per-Exercise Cost:** **$0 cash** (Commercial equiv: **€17.17 / $18.54 / 91.85 RON**)
- **Marginal Cost of +1 New Exercise:** **$0 cash**, ~12–15 min owner time (JSON entry + QA).
- **Recurring Monthly / Annual Maintenance:** **$0/mo** · **$0/yr** cash (~10 hrs/yr for new exercises).

### Scenario 2 — Low Budget (Optimize Existing Assets + Procedural 2D Pilot + Rive Cadet for Hero Lifts)
- **Stack:** Procedural 2D engine for all 498 exercises + **Rive Cadet** (`$108/yr` = 1 seat) to author polished anatomical state-machine rigs for the **Top 25–50 signature compound lifts** (from `MOTION-4.0.md` list).
- **Direct Cash Outlay:**
  - Software/License: Rive Cadet 1 yr = **$108** (€100 / 535 RON)
  - Models / AI / API / Rendering / Hardware / Storage: **$0**
  - **Total Cash:** **$108 / €100 / 535 RON** *(Year 2 optional: `$0` because exported `.riv` files never expire or phone home!)*
- **Owner Time Invested [EST]:** **~240 hrs** (190 hrs core + 50 hrs Rive hero lifts + QA). Commercial labor equiv: **€10,800 / $11,665 / 57,776 RON**.
- **Per-Exercise Cost (498):** **$0.22 cash** (€0.20 / 1.07 RON) · Commercial equiv: **€21.89 / $23.64 / 117.09 RON**.
- **Marginal Cost of +1 Exercise:** **$0 cash** (2D JSON: 15 min; Rive variant: ~45 min while Cadet active).
- **Recurring Annual Maintenance:** **$0–$108/yr** cash (only renew Rive if editing `.riv` files).

### Scenario 3 — Medium Budget (Hybrid Reusable 3D Blender Rig + Animated WebP/MP4 for Top 100 + 2D Engine for 398)
- **Stack:** Purchase 1 clean anatomical base mesh + gym equipment pack (**~$250** one-time royalty-free license **[EST]**) + Blender (free) + Mixamo (free) + optional Meshy Pro 2 months (`$40`) for custom props + local GPU/cloud render farm (~`$80` electricity/cloud render **[EST]**) to render **Top 100 lifts** (Front + Side 320px Animated WebP/MP4), backed by the Procedural 2D engine for the remaining 398 + custom exercises.
- **Direct Cash Outlay:**
  - Software: Blender **$0**, Meshy Pro (2 mo) **$40**
  - Commercial 3D Anatomical Rig & Equipment Pack **[EST]**: **$250**
  - Cloud Render / GPU Burst (100 × 2 angles @ 30 FPS) **[EST]**: **$80**
  - Storage / Hosting: **$0** (bundled or offline sideload pack)
  - **Total Cash (DIY labor):** **$370 / €343 / 1,833 RON**
  - *(If hiring a freelance 3D generalist for rigging + 100 animations @ ~$25/anim [EST]: add **$2,500** → **$2,870 / €2,657 / 14,215 RON**)*
- **Owner Time (DIY) [EST]:** **~310 hrs** (Commercial labor equiv: **€13,950 / $15,067 / 74,627 RON**).
- **Per-Exercise Cash Cost (DIY / Outsourced):** **$0.74** (€0.69 / 3.68 RON) DIY · **$5.76** (€5.34 / 28.54 RON) outsourced.
- **Marginal Cost of +1 Exercise:** **$0** (2D) or **~$0.80 render + 45 min** (3D Blender render).
- **Recurring Annual Maintenance:** **$0/mo** · **~$50/yr** cash for occasional new prop packs/renders.

### Scenario 4 — Premium Budget (Full 498-Exercise Studio 3D Pipeline + AI-Assisted Concepting)
- **Stack:** Professional 3D anatomical rig (muscular highlight shader layers, male/female variants) in Blender + contracted 3D animator/kinesiologist review for all **498 exercises × 2 angles (996 clips)**, optionally using AI video (Veo 3.1 / Kling) **only** for reference/storyboarding (NOT direct production, due to biomechanical hallucination).
- **Direct Cash Outlay [EST]:**
  - Custom 3D Anatomical Rig + Muscle-Highlight Shader + Equipment Library: **$1,500**
  - Outsourced 3D Animation Production (498 lifts × 2 angles via shared rig, avg **$18/exercise** bulk studio rate **[EST]**): **$8,964**
  - Optional AI Reference/Concept Credits (Veo 3.1 Fast `$0.12/s` × 5s × 2 tries × 150 complex lifts = `$180`, or Kling Pro 3 mo `$98`): **$180**
  - Certified Sports-Science / Physio Biomechanical QA Sign-Off (498 × 10 min ≈ 83 hrs @ `$40/hr` **[EST]**): **$3,320**
  - Cloud Rendering & Packaging (996 clips): **$250**
  - **Total Cash:** **$14,214 / €13,160 / 70,400 RON** *(Uncertainty range: **€9,500 – €22,000** depending on studio rates)*
- **Owner PM / Integration Time [EST]:** **~90 hrs** (Commercial equiv: **€4,050 / $4,374 / 21,666 RON**).
- **Per-Exercise Cash Cost:** **$28.54 / €26.43 / 141.37 RON**
- **Marginal Cost of +1 Exercise:** **~$25 cash** (3D animation + physio QA + render).
- **Recurring Annual Maintenance:** **~$500–$1,000/yr** (adding ~20–40 new lifts/year).

---

## 3. Side-by-Side Scenario Summary Table

| Metric | Scenario 1: Zero Budget (2D Rig) | Scenario 2: Low Budget (2D + Rive Top 50) | Scenario 3: Medium (Hybrid 3D Top 100 + 2D) | Scenario 4: Premium (Full 498 Studio 3D) |
|---|---:|---:|---:|---:|
| **Direct Cash (EUR)** | **€0** | **€100** | **€343** (DIY) / **€2,657** (Outsrc) | **€13,160** |
| **Direct Cash (USD)** | **$0** | **$108** | **$370** / **$2,870** | **$14,214** |
| **Direct Cash (RON)** | **0 RON** | **535 RON** | **1,833 RON** / **14,215 RON** | **70,400 RON** |
| **Owner Time (hrs) [EST]** | 190 h | 240 h | 310 h (DIY) / 140 h (Outsrc) | 90 h (PM/Int) |
| **Commercial Labor Equiv. (EUR)** | €8,550 | €10,800 | €13,950 | €4,050 (+cash labor above) |
| **Cash / Exercise (498)** | €0.00 | €0.20 | €0.69 / €5.34 | €26.43 |
| **Marginal Cash (+1 Ex.)** | €0 | €0 | €0 (2D) / €0.74 (3D) | ~€23 |
| **Monthly Recurring Cash** | €0 | €0 (after export) | €0 | €0 (~€40–80/mo amortized) |
| **APK Size Impact** | **−9.16 MiB** | **−8.5 MiB** | −6 to +15 MiB (opt. pack) | +70 to +180 MiB (needs pack) |
| **Included in Existing Subscriptions?** | 100% Free OSS | Extra ($108/yr) | Extra ($370+) | Extra ($14,214) |

**Strategic Recommendation:** Start with **Scenario 1 (Zero Budget Procedural 2D Rig)** for the first **25 pilot exercises** (`~35 hrs` total), validate biomechanics and gym-floor clarity on a physical phone, and only decide on Scenario 2/3 upgrades after pilot approval.
