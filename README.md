<p align="center">
  <img src="screenshots/home_screen.jpg" width="250" alt="Banana Leaf AI Home Dashboard" />
  &nbsp;&nbsp;&nbsp;&nbsp;
  <img src="screenshots/disease_detection.jpg" width="250" alt="Banana Leaf AI Multi-Region Disease Segmentation" />
</p>

<h1 align="center">🍌 Banana Leaf AI — Edge Computer Vision &amp; Instance Segmentation</h1>

<p align="center">
  <strong>Production-oriented Edge AI Android application delivering real-time banana leaf disease detection and pixel-level instance segmentation via a custom-trained YOLO26x ONNX model running 100% offline on-device.</strong>
</p>

<p align="center">
  <a href="https://github.com/MarcusABertli/banana-leaf-ai/actions/workflows/build-apk.yml"><img src="https://github.com/MarcusABertli/banana-leaf-ai/actions/workflows/build-apk.yml/badge.svg" alt="Build &amp; Release APK" /></a>
  <a href="https://github.com/MarcusABertli/banana-leaf-ai/releases/latest"><img src="https://img.shields.io/github/v/release/MarcusABertli/banana-leaf-ai?include_prereleases&label=Latest%20APK&color=00E676" alt="Latest APK Release" /></a>
  <img src="https://img.shields.io/badge/Flutter-3.41%2B-02569B?logo=flutter&logoColor=white" alt="Flutter 3.41+" />
  <img src="https://img.shields.io/badge/Dart-3.11%2B-0175C2?logo=dart&logoColor=white" alt="Dart 3.11+" />
  <img src="https://img.shields.io/badge/ONNX_Runtime-1.4.1-FF6F00?logo=onnx&logoColor=white" alt="ONNX Runtime 1.4.1" />
  <img src="https://img.shields.io/badge/YOLO26x-Instance_Segmentation-FF4081" alt="YOLO26x Segmentation" />
  <img src="https://img.shields.io/badge/Python-3.14-3776AB?logo=python&logoColor=white" alt="Python 3.14" />
  <img src="https://img.shields.io/badge/Edge_AI-100%25_Offline-00C853" alt="100% Offline Inference" />
  <img src="https://img.shields.io/badge/Docker-Reproducible_Builds-2496ED?logo=docker&logoColor=white" alt="Docker Reproducible Builds" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue" alt="MIT License" /></a>
</p>

---

## 🎯 Recruiter & Hiring Manager Snapshot

> **Career Target:** I am targeting **Applied AI Engineer / Generative AI Engineer** positions with a compensation goal of **₹12 LPA or higher**.  
> This repository demonstrates end-to-end Applied AI ownership — taking a deep vision model from **PyTorch export & validation → ONNX Runtime FFI edge deployment → pre-inference guardrails → mobile UI → automated CI/CD APK delivery**.

### Engineering Competencies Demonstrated

| Applied AI / Systems Dimension | Implementation in This Project |
|---|---|
| **Model Export & Verification** | PyTorch `yolo26x-seg.pt` exported to static-shape **ONNX (opset 17)** with graph simplification (`scripts/export_model.py`), structural inspection (`scripts/inspect_model.py`), and numerical tensor/mask parity verification (`scripts/validate_model.py`) |
| **On-Device Edge Inference** | **~240 MB** (`251,313,973` bytes) ONNX model executed locally via `onnxruntime` FFI with persistent singleton session management and zero cloud API dependency |
| **Zero-Churn Tensor Pipeline** | Pre-allocated reusable `Float32List` NCHW tensor buffer (`1 × 3 × 640 × 640` ≈ **4.9 MB**) and BT.601 YUV420→RGB integer conversion to eliminate live camera GC pauses |
| **Full Segmentation Math in Dart** | Anchor decoding (`[1, 40, 8400]`), per-class greedy NMS (`IoU 0.45`), 32-channel prototype mask matrix multiplication (`[1, 32, 160, 160]`), sigmoid thresholding (`0.50`), and inverse letterbox projection |
| **Domain Guardrails (Out-of-Class)** | Multi-factor chromaticity & morphology validator (`MultiFactorBananaLeafValidator`) that rejects human skin, synthetic/neutral objects, and non-banana leaves *before* invoking heavy YOLO inference |
| **UX & Signal Stability** | 3-frame temporal consensus smoother (`TemporalSmoother`) for camera flicker prevention + collision-avoidance `R1..Rn` label layout engine (`LabelLayoutManager`) |
| **MLOps & Reproducible CI/CD** | Decoupled model artifact registry pattern (`scripts/download_model.py`), Dockerized ML (`Dockerfile`) & Android (`Dockerfile.android`) environments, and GitHub Actions (`test` → `build` → `release` APK on every push or model update) |

---

## 🏗️ System Architecture

```
┌───────────────────────────────────────────────────────────────────────────┐
│                         Flutter Presentation Layer                        │
│   HomeScreen          CameraScreen          UploadScreen    SettingsScreen│
│   (Model Check)    (5/10/15 FPS Stream)   (Gallery Eval)   (Threshold/FPS)│
└────────┬────────────────────┬────────────────────┬────────────────────────┘
         │                    │                    │
         │          ┌─────────▼────────────────────▼──────────┐
         │          │       ImageUtils (Preprocessing)        │
         │          │  YUV420/BGRA/Image → Letterbox 640×640  │
         │          │  Reusable Float32 NCHW Buffer (~4.9 MB) │
         │          └─────────────────────┬───────────────────┘
         │                                │
         │          ┌─────────────────────▼───────────────────┐
         │          │   MultiFactorBananaLeafValidator         │
         │          │   Rejects skin, screens, neutral objects │
         │          └─────────────────────┬───────────────────┘
         │                                │ (Valid Leaf Only)
┌────────▼────────────────────────────────▼─────────────────────────────────┐
│             YOLO26InferenceService (Singleton + ONNX Runtime FFI)         │
│  Input: images [1,3,640,640] → Out0 [1,40,8400] + Out1 [1,32,160,160]     │
│  Confidence Filter → Per-Class NMS → 32-ch Prototype Sigmoid Masks        │
└─────────────────────────────────────────┬─────────────────────────────────┘
                                          │
                    ┌─────────────────────▼──────────────────────┐
                    │   ResultDecisionService + DiseaseGroup      │
                    │   • TemporalSmoother (live camera)         │
                    │   • Max confidence per class (non-additive)│
                    │   • Collision-free R1..Rn overlay layout   │
                    └────────────────────────────────────────────┘
```

---

## 🧠 Model, Classes & Separate Training Repository

To follow production MLOps best practices (and keep source clones fast without hitting Git LFS bandwidth caps), the **~240 MB `model.onnx` binary and PyTorch training notebook are hosted separately** from this application repository.

| Property | Specification |
|---|---|
| **Model Architecture** | YOLO26x Instance Segmentation |
| **Export Format** | ONNX (opset 17, static input, `simplify=True`) |
| **Model Asset Size** | 251,313,973 bytes (~240 MB, stored uncompressed via Android `noCompress`) |
| **Input Tensor** | `images`: `[1, 3, 640, 640]` `float32` RGB normalized `[0.0, 1.0]` |
| **Output 0 (Detections)** | `[1, 40, 8400]` — `4` bbox (`cx, cy, w, h`) + `4` class scores + `32` mask coefficients |
| **Output 1 (Prototypes)** | `[1, 32, 160, 160]` — `32`-channel prototype mask maps |
| **Target Classes (`4`)** | `0: Cordana` · `1: Healthy` (mapped from internal weight label `Healty`) · `2: Pestalotiopsis` · `3: Sigatoka` |

### Supported Disease Classes

| ID | Class | UI Accent | Pathology & Field Action |
|---|---|---|---|
| `0` | **Cordana** | 🟠 Amber (`#FFA000`) | Oval/diamond pale brown lesions with concentric rings — remove infected leaves, apply copper/systemic fungicides |
| `1` | **Healthy** | 🟢 Green (`#00E676`) | Vibrant chlorophyll tissue free of necrotic lesions — maintain irrigation and monitoring |
| `2` | **Pestalotiopsis** | 🟠 Deep Orange (`#FF5722`) | Grayish-brown spots with dark borders & fungal fruiting bodies — prune foliage, disinfect tools |
| `3` | **Sigatoka** | 🔴 Crimson (`#FF1744`) | Yellow/brown streaks expanding into black necrotic patches — de-leafing & fungicide rotation |

### Runtime Behavior Observed on Device

- **Gallery Diagnosis (`screenshots/disease_detection.jpg`)**: Detected 51 discrete lesion regions (`8` Sigatoka @ `79.5%`, `42` Pestalotiopsis @ `74.7%`, `1` Cordana @ `34.4%`) in `41,191 ms` on-device CPU inference.
- **Live Camera Mode**: Configurable frame throttling (`5`, `10`, `15` FPS; default `10 FPS`) and confidence threshold (`25%`–`80%` in `5%` steps, persisted via `SharedPreferences`).

---

## 🚀 Recreate Environment & Run Locally

### Prerequisites

| Tool | Requirement | Purpose |
|---|---|---|
| **Flutter SDK** | `>= 3.41.0` (`channel: stable`) | Cross-platform framework (`pubspec.lock` SDK constraint) |
| **Dart SDK** | `>= 3.11.0 < 4.0.0` | Language & test runner |
| **Android SDK & JDK** | Java `17`, Android SDK | Gradle (`8.14`) & APK packaging |
| **Python** | `3.14` | Model fetch, ONNX export, and validation scripts |
| **Docker** *(optional)* | Docker + Compose | Zero-host-setup reproducible ML & APK builds |

### Option A: Local Flutter Setup

```bash
# 1. Clone the repository
git clone https://github.com/MarcusABertli/banana-leaf-ai.git
cd banana-leaf-ai

# 2. Fetch model.onnx (or fetch model.pt from Hugging Face and export it)
#    Fast path (if model.onnx is hosted directly):
python3.14 scripts/download_model.py --hf-repo "<USER>/<MODEL_REPO>" --hf-file "model.onnx"
#    Or if hosting PyTorch model.pt on Hugging Face:
# python3.14 scripts/download_model.py --hf-repo "<USER>/<MODEL_REPO>" --hf-file "model.pt" --output model.pt
# python3.14 -m pip install -r requirements.txt
# python3.14 scripts/export_model.py --weights model.pt --output-dir assets/models

# 3. Install Flutter packages
flutter pub get

# 4. Run static analysis & all 8 test suites
flutter analyze --no-fatal-infos
flutter test --reporter expanded

# 5. Run on a connected Android device or build release APK
flutter run
flutter build apk --release
```

> **Note:** Even before placing `model.onnx` in `assets/models/`, `flutter pub get`, `flutter analyze`, and `flutter test` all run cleanly. At runtime without `model.onnx`, the dashboard safely reports `AI model not found` rather than crashing.

### Option B: Docker Reproducible Android APK Build

No local Android Studio or Flutter SDK installation needed:

```bash
# Place model.onnx in assets/models/model.onnx (via download_model.py or export_model.py), then:
docker compose run --rm android-builder
# Or on Windows: build_apk_docker.bat
# Or on Linux/macOS: ./build_apk_docker.sh
```

Output APK is written to `build/app/outputs/flutter-apk/app-release.apk`.

### Option C: Python 3.14 ML Export & Validation Environment

Recreate the exact ML export/inspection environment locally or via Docker (`requirements.txt` is the single source of truth):

```bash
# Local Python 3.14 virtualenv
python3.14 -m venv .venv
python3.14 -m pip install -r requirements.txt

# Export PyTorch checkpoint -> assets/models/model.onnx
python3.14 scripts/export_model.py --weights path/to/yolo26x-seg.pt

# Inspect PyTorch architecture & validate ONNX tensor/mask parity
python3.14 scripts/inspect_model.py
python3.14 scripts/validate_model.py
```

Or using Docker (`Dockerfile`):

```bash
docker build -t banana-leaf-ml .
docker run --rm -v "$(pwd):/workspace" banana-leaf-ml python3.14 scripts/validate_model.py
```

---

## ⚙️ CI/CD Pipeline (Auto-Build APK on Code or Model Updates)

Every push to `main`/`master` — and any `repository_dispatch` (`model-updated`) webhook from the separate model repo — triggers [`.github/workflows/build-apk.yml`](.github/workflows/build-apk.yml):

```mermaid
flowchart LR
    A["Push to main / Model Dispatch"] --> B["Python 3.14 Check &amp; Flutter Tests (8 suites)"]
    B --> C["Fetch from Hugging Face (.onnx or .pt)"]
    C --> D["If .pt: Export ONNX &amp; Validate Parity"]
    D --> E["flutter build apk --release"]
    E --> F["Package APK + SHA-256 &amp; Publish Release"]
```

### One-Time CI/CD Setup for Hugging Face Model Hosting

Because the model weights (`model.pt` / `model.onnx`) and training notebook are hosted separately on **Hugging Face Hub**:

1. Upload **`model.pt`** *(and/or pre-exported **`model.onnx`** for faster ~5s builds)* plus your training notebook to your Hugging Face model repository (e.g., `MarcusABertli/banana-leaf-yolo26x-seg`).
2. In **this repository's GitHub Settings → Secrets and variables → Actions**:
   - Under **Variables**, add either:
     - `HF_MODEL_REPO` = `<user>/<repo>` *(CI automatically detects `model.onnx`, `model.pt`, or `yolo26x-seg.pt` — and auto-exports + validates `.pt` → `.onnx` when needed!)*, **or**
     - `MODEL_DOWNLOAD_URL` = direct HTTPS URL (e.g., `https://huggingface.co/<user>/<repo>/resolve/main/model.pt`).
   - *(Optional)* Under **Variables**, set `HF_MODEL_FILE` (e.g., `model.pt`) or `MODEL_SHA256` for checksum verification.
   - *(Optional)* Under **Secrets**, add `HF_TOKEN` if your Hugging Face repository is private.
3. *(Optional)* To auto-rebuild the APK whenever you push new weights to Hugging Face, trigger GitHub's `repository_dispatch` API with `"event_type": "model-updated"`.

📥 **Download Latest Built APK:** [GitHub Releases](https://github.com/MarcusABertli/banana-leaf-ai/releases/latest)

---

## 🧪 Automated Test Suites

All 8 test files in `test/` cover domain models, inference decision logic, coordinate math, label layout, and UI components:

| Test Suite | Scope Verified |
|---|---|
| `test/decision_service_test.dart` | 23 scenarios: healthy/diseased states, out-of-class skin/screen/synthetic rejection, temporal consensus smoothing, singleton buffer reuse |
| `test/disease_visualization_redesign_test.dart` | Multi-region disease grouping, non-additive max confidence aggregation, dual overlay rendering, healthy/out-of-class suppression |
| `test/label_layout_test.dart` | Collision-free `R1..Rn` label placement, boundary clamping, leader connector lines, temporal stability |
| `test/detection_confidence_slider_test.dart` | Threshold clamping/rounding (`25%`–`80%`), `SharedPreferences` persistence, settings UI interactions |
| `test/coordinate_utils_test.dart` | Letterbox scale/padding math and `BoxFit.cover` / `BoxFit.contain` transformations |
| `test/disease_classes_test.dart` | 4-class metadata integrity & `Healty` → `Healthy` display label mapping |
| `test/detection_models_test.dart` | `DetectionResult` formatting & `SegmentationResult` 160×160 mask sampling |
| `test/widget_test.dart` | `DetectionCard` & `ConfidenceIndicator` widget rendering |

---

## 📂 Repository Structure

```text
banana-leaf-ai/
├── .github/workflows/
│   └── build-apk.yml              # CI/CD: analyze → test → fetch model → build & release APK
├── android/                       # Gradle 8.14 & Android native configuration (noCompress onnx)
├── assets/models/
│   └── .gitkeep                   # Target location for model.onnx (fetched via script/CI)
├── lib/
│   ├── config/                    # AppConfig (thresholds, FPS, model dims) & DiseaseClasses
│   ├── models/                    # DetectionResult, SegmentationResult, DiseaseGroup
│   ├── screens/                   # HomeScreen, CameraScreen, UploadScreen, SettingsScreen
│   ├── services/                  # YOLO26InferenceService, BananaLeafValidator, ResultDecisionService
│   ├── utils/                     # ImageUtils (YUV/RGBA→NCHW), CoordinateUtils, LabelLayoutManager
│   └── widgets/                   # SegmentationOverlay, DetectionCard, LiveCameraView, ConfidenceIndicator
├── screenshots/                   # Real on-device app screenshots
├── scripts/
│   ├── download_model.py          # Stdlib Python 3.14 model downloader (+ HF & SHA-256 support)
│   ├── export_model.py            # PyTorch yolo26x-seg.pt → ONNX opset 17 export
│   ├── inspect_model.py           # PyTorch head & tensor shape inspection
│   ├── validate_model.py          # ONNX Runtime parity & prototype mask math verification
│   ├── build_apk.sh               # Cross-environment Linux/macOS APK build helper
│   └── build_apk.bat              # Cross-environment Windows APK build helper
├── test/                          # 8 automated Flutter unit & widget test suites
├── Dockerfile                     # Python 3.14 + PyTorch/Ultralytics/ONNX export environment
├── Dockerfile.android             # Containerized Flutter Android APK builder
├── docker-compose.yml             # One-command ML & Android build orchestration
├── requirements.txt               # Single source of truth for Python 3.14 ML dependencies
├── pubspec.yaml                   # Flutter package manifest
└── README.md
```

---

## 📬 About the Author

**Marcus A Bertli** — Applied AI Engineer &amp; Developer (India)  
🎯 *Targeting **Applied AI Engineer / Generative AI Engineer** roles (₹12 LPA+)*  

- 🔗 GitHub Profile: [@MarcusABertli](https://github.com/MarcusABertli)
- 🤖 Related AI/ML Work: [`malayalam-review-labeler`](https://github.com/MarcusABertli/malayalam-review-labeler) · [`Phishing-URL-Detector`](https://github.com/MarcusABertli/Phishing-URL-Detector)
- 📄 License: [MIT License](LICENSE)
