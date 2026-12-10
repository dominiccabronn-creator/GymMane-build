# Zero-Cost Development & CI Alternatives (0 GitHub Actions Minutes)

Toate cele 4 opțiuni de mai jos rulează **exact aceeași suită de audit nesemnat** prin scriptul unic [`scripts/local_audit.sh`](scripts/local_audit.sh) și lanțul canonic [`sovereign/apply_all.sh`](sovereign/apply_all.sh), fără a atinge `main`, cheile de semnare (`GYMMANE_KEYSTORE_*`) sau workflow-ul de release semnat (`build-sovereign-preview.yml`).

| # | Opțiune | Cost | Cotă lunară (repo privat) | Fișier / Comandă |
|---|---|---:|---:|---|
| **1** | **Direct în VM-ul Antigravity** *(cel mai rapid: ~45–90s)* | **0 €** | **Nelimitat** (0 min GH) | `bash scripts/local_audit.sh` |
| **2** | **CircleCI Free** (CI cloud cu bife pe PR) | **0 €** | **30.000 credite** (~3.000 min `medium`) | [`.circleci/config.yml`](.circleci/config.yml) |
| **3** | **Codemagic Free** (CI Flutter pe macOS M2) | **0 €** | **500 min/lună** | [`codemagic.yaml`](codemagic.yaml) |
| **4** | **Local PC / Docker + GitHub Self-Hosted Runner** | **0 €** | **Nelimitat** (0 min GH) | [`Dockerfile.audit`](Dockerfile.audit) / [`scripts/setup_self_hosted_runner.sh`](scripts/setup_self_hosted_runner.sh) |

---

## Opțiunea 1 — Direct în VM-ul Antigravity (0 minute GitHub Actions)

VM-ul Antigravity are deja preinstalate: **Flutter**, **Dart**, **Android SDK (`android-36`)**, **OpenJDK**, **Gradle** și **Docker**.

1. Verifică mediul și conectivitatea:
   ```bash
   bash scripts/local_audit.sh --check-env
   ```
2. Dacă pachetele publice sunt blocate de sandbox-ul de rețea, activează modul **Turbo** sau adaugă în `allowed_hosts`:
   - Minim (pentru `flutter pub get`, `flutter analyze` și toate testele Flutter/Widget/i18n/Data Sovereignty):
     `pub.dev`, `storage.googleapis.com`
   - Complet (inclusiv Gradle `:app:compileDebugKotlin`):
     `dl.google.com`, `repo.maven.apache.org`, `services.gradle.org`, `plugins.gradle.org`
3. Rulează auditul complet sau rapid:
   ```bash
   # Audit complet (reutilizând clone-ul upstream local dacă există):
   bash scripts/local_audit.sh --upstream-dir /home/antigravity/audit/upstream-src

   # Doar Flutter (~45s, sare peste Gradle):
   bash scripts/local_audit.sh --upstream-dir /home/antigravity/audit/upstream-src --skip-gradle

   # Smoke check 100% offline (asamblare 16 scripturi + Dart AST + i18n static):
   bash scripts/local_audit.sh --upstream-dir /home/antigravity/audit/upstream-src --offline-smoke
   ```

---

## Opțiunea 2 — CircleCI Free (≈ 3.000 min Linux/lună pe repo privat)

Fișierul [`.circleci/config.yml`](.circleci/config.yml) este deja configurat cu cache pentru Flutter `3.41.9`, Android SDK `36`, Gradle `8.14`, `kotlinc`, `.pub-cache` și `.gradle/caches`.

1. Conectează contul GitHub la [app.circleci.com](https://app.circleci.com) (Free Plan, fără card).
2. Selectează repository-ul privat `dominiccabronn-creator/GymMane-build` → **Set Up Project** → **Fastest (existing `.circleci/config.yml`)**.
3. Orice push/PR pe `audit/final-comprehensive`, `fix/*`, `chore/*` sau `feature/*` va rula automat suita completă și va publica rapoartele ca artifacte (`sovereign-audit-reports`). Branch-urile `main` și `graphify-index` sunt ignorate intenționat.

---

## Opțiunea 3 — Codemagic Free (500 min/lună pe Mac mini M2)

Fișierul [`codemagic.yaml`](codemagic.yaml) este configurat pentru workflow-ul `sovereign-unsigned-audit` (fără chei de semnare, fără publicare).

1. Conectează contul GitHub la [codemagic.io](https://codemagic.io) (Personal Free Plan).
2. Adaugă aplicația `dominiccabronn-creator/GymMane-build` (tip: **Flutter / `codemagic.yaml`**).
3. Apasă **Check for configuration file** pe branch-ul dorit și pornește `sovereign-unsigned-audit` (sau lasă webhook-ul automat pe PR-uri către `audit/final-comprehensive`).

---

## Opțiunea 4 — Docker Local & GitHub Self-Hosted Runner (Nelimitat, 100% privat)

### 4A. Audit reproductibil cu Docker pe PC-ul tău (Linux / macOS / Windows WSL2)
```bash
# Construiește imaginea o singură dată (~5–8 min, conține Java 17 + Flutter 3.41.9 + SDK 36 + Gradle 8.14 + kotlinc):
docker build -f Dockerfile.audit -t gymmane-sovereign-audit .

# Rulează oricând auditul complet nesemnat (0 minute GitHub):
mkdir -p .local-audit-out
docker run --rm \
  -v "$PWD:/builder:ro" \
  -v "$PWD/.local-audit-out:/out" \
  gymmane-sovereign-audit
```
Pentru un APK **debug nesemnat** (verificat automat prin `aapt` că nu conține `INTERNET` / `ACCESS_NETWORK_STATE`), adaugă flag-ul `--build-debug-apk` la finalul comenzii `docker run`.

### 4B. GitHub Self-Hosted Runner (0 minute din cota Free Tier)
GitHub **nu taxează minutele** pe self-hosted runners, nici pe repository-uri private:
```bash
bash scripts/setup_self_hosted_runner.sh
```
După înregistrare, poți schimba în `.github/workflows/audit-sovereign.yml` linia `runs-on: ubuntu-latest` în `runs-on: [self-hosted, sovereign-audit]` (păstrând workflow-ul semnat `build-sovereign-preview.yml` separat și neatins).

---

## Guardrails de securitate
- Niciun fișier de aici nu accesează sau nu copiază `GYMMANE_KEYSTORE_BASE64`, `GYMMANE_KEYSTORE_PASSWORD`, backup-uri personale sau date medicale.
- Rapoartele explicite marchează orice pas omis prin `--offline-smoke` sau `--skip-gradle` drept `SKIPPED`, niciodată `PASS`.
- Pentru semnarea permanentă a release-ului final pe `main`, folosește în continuare [ANDROID-PERMANENT-SIGNING.md](ANDROID-PERMANENT-SIGNING.md).
