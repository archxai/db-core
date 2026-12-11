# Image Enhancement Service

A FastAPI microservice for image enhancement and preprocessing in HTR (Handwritten Text Recognition) pipelines. Designed to optimize historical manuscript images for better OCR/HTR recognition accuracy.

## 📋 Overview

This service provides preprocessing and enhancement methods for historical documents. It analyzes image quality metrics and automatically selects the optimal preprocessing method, or allows manual method selection.

**Key Features:**
- Automatic quality analysis and method selection
- Multiple preprocessing methods optimized for manuscripts
- Post-inference enhancement options
- Batch processing support
- Environment-configurable parameters

---

## 🚀 Quick Start

### Recommended: Start with db-core

The image-enhance service is designed to run as part of the `db-core` infrastructure:

```bash
cd db-core
docker compose up -d image-enhance-archxai
```

This starts the service in the Docker network. Other services (like `htr-core`) access it via:
```
http://image-enhance-archxai/preprocess
http://image-enhance-archxai/analyze
http://image-enhance-archxai/enhance
```

> **Note:** by default the service is **not** exposed to the host machine. To test it from your browser or curl, uncomment `IMAGE_ENHANCE_PORT=13103` in `db-core/.env` and the matching `ports:` block in `db-core/docker-compose.yaml`, then restart — it will be available at `http://localhost:13103`.

### Standalone Deployment (Development/Debugging Only)

For local development or debugging, you can run the service standalone:

```bash
cd db-core/image-enhance
docker build -t image-enhance:latest .
docker run -d --name image-enhance -p 8102:80 \
  -e DENOISE_STRENGTH=2.0 \
  -e CLAHE_CLIP_LIMIT=1.5 \
  image-enhance:latest
```

The service will be available at `http://localhost:8102`.

---

## ⚙️ Configuration

### Environment Variables

The service reads these variables at startup:

| Variable | Default | Range | Description |
|----------|---------|-------|-------------|
| `DENOISE_STRENGTH` | `2.0` | 1.0-10.0 | Denoising intensity for non-local means |
| `CLAHE_CLIP_LIMIT` | `1.5` | 0.5-4.0 | CLAHE contrast limit for histogram equalization |

### db-core Integration

> **Note:** `db-core/docker-compose.yaml` currently passes **no environment variables** to this service, so setting `IMAGE_ENHANCE_*` entries in `db-core/.env` has no effect. To customize the values, add them to the `image-enhance-archxai` service in `db-core/docker-compose.yaml`:

```yaml
  image-enhance-archxai:
    build: ./image-enhance
    environment:
      - DENOISE_STRENGTH=2.0
      - CLAHE_CLIP_LIMIT=1.5
```

### Available Methods

#### Preprocessing Methods (Pre-Inference)
Used to prepare images before OCR/HTR recognition.

| Method | Description | Best For |
|--------|-------------|----------|
| `auto` | Automatically detect best method based on image quality | Recommended default |
| `denoise` | Light non-local means denoising | Slightly noisy documents |
| `denoise_strong` | Stronger denoising | Very noisy manuscripts |
| `clahe` | Light CLAHE + denoising | Low contrast documents |
| `stretch` | Mild histogram stretch | Poor dynamic range |
| `none` | Return grayscale copy (no preprocessing) | Already clean images |

#### Enhancement Methods (Post-Inference)
Used to enhance images after text recognition.

| Method | Description |
|--------|-------------|
| `default` | Return original image |
| `contrast` | CLAHE contrast enhancement |
| `binary` | Adaptive threshold binarization |
| `sharpen` | Unsharp mask sharpening |
| `denoise` | Non-local means denoising |
| `upscale` | 2x upscaling with cubic interpolation |

---

## 🏗️ Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                      htr-core (Main Service)                     │
│                                                                   │
│   ┌─────────────┐    ┌────────────────────┐    ┌─────────────┐  │
│   │ Image Input │───▶│ /preprocess        │───▶│ TrOCR HTR   │  │
│   │ (bytes)     │    │ (denoise/auto/etc) │    │ (Inference) │  │
│   └─────────────┘    └────────────────────┘    └─────────────┘  │
│                              ▲                                    │
│                              │                                    │
│                    ┌─────────┴─────────┐                        │
│                    │ image-enhance     │                        │
│                    │ (FastAPI :80)     │                        │
│                    └───────────────────┘                        │
└─────────────────────────────────────────────────────────────────┘
```

### Integration Points

| Integration | Endpoint Used | Purpose |
|-------------|---------------|---------|
| htr-core | `POST /preprocess` | Preprocess images before HTR inference |
| htr-core | `POST /analyze` | Analyze image quality metrics |
| htr-core | `POST /enhance` | Post-OCR image enhancement |

---

## 📡 API Reference

### Base URL

- **Docker Network (db-core):** `http://image-enhance-archxai` (container port 80)
- **Via db-core debug port (if enabled):** `http://localhost:13103`
- **Standalone (with the `docker run -p 8102:80` command below):** `http://localhost:8102`

### Endpoints Overview

| Endpoint | Method | Description |
|----------|--------|-------------|
| `/health` | GET | Health check with available methods |
| `/` | GET | Service info and endpoint listing |
| `/preprocess` | POST | Preprocess image for HTR (pre-inference) |
| `/enhance` | POST | Enhance single image (post-inference) |
| `/enhance/batch` | POST | Batch enhancement for multiple images |
| `/enhance/all` | POST | Apply ALL enhancement methods at once |
| `/analyze` | POST | Analyze image quality and get recommendations |

---

### GET /health

Health check endpoint. Returns service status and available methods.

**Response:**
```json
{
  "status": "healthy",
  "service": "image-enhance",
  "available_methods": ["default", "contrast", "binary", "sharpen", "denoise", "upscale"],
  "preprocessing_methods": ["auto", "denoise", "denoise_strong", "clahe", "stretch", "none"]
}
```

---

### GET /

Root endpoint with service information and endpoint listing.

**Response:**
```json
{
  "service": "image-enhance",
  "version": "1.0.0",
  "endpoints": {
    "health": "GET /health",
    "enhance_single": "POST /enhance",
    "enhance_batch": "POST /enhance/batch",
    "enhance_all_methods": "POST /enhance/all",
    "preprocess": "POST /preprocess",
    "analyze": "POST /analyze"
  },
  "enhance_methods": ["default", "contrast", "binary", "sharpen", "denoise", "upscale"],
  "preprocessing_methods": ["auto", "denoise", "denoise_strong", "clahe", "stretch", "none"]
}
```

---

### POST /preprocess

Preprocess image for historical manuscripts before HTR/OCR inference.

**Request Body:**
```json
{
  "image_base64": "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==",
  "method": "auto",
  "return_base64": true
}
```

| Field | Type | Default | Description |
|-------|------|---------|-------------|
| `image_base64` | string | Required | Base64-encoded PNG/JPEG image |
| `method` | string | `"auto"` | Preprocessing method |
| `return_base64` | boolean | `true` | Return processed image as base64 |

**Response:**
```json
{
  "preprocessed_base64": "data:image/png;base64,...",
  "preprocessed_size_bytes": 45231,
  "method_used": "denoise_strong",
  "original_size_bytes": 71437,
  "description": "Preprocessed image"
}
```

---

### POST /analyze

Analyze image quality metrics and get preprocessing recommendations.

**Request Body:**
```json
{
  "image_base64": "data:image/png;base64,...",
  "return_base64": true
}
```

**Response:**
```json
{
  "original_size_bytes": 7143796,
  "metrics": {
    "contrast": 0.18,
    "brightness": 180.5,
    "dynamic_range": 0.65,
    "noise_level": 0.25,
    "bleed_through": 0.35,
    "overall_quality": 72.5,
    "recommended_method": "denoise",
    "issues_detected": ["low_contrast"]
  },
  "recommended_method": "denoise",
  "quality_score": 72.5,
  "issues": ["low_contrast"]
}
```

**Quality Metrics Explained:**

| Metric | Range | Description |
|--------|-------|-------------|
| `contrast` | 0-1 | RMS contrast score |
| `brightness` | 0-255 | Mean brightness value |
| `dynamic_range` | 0-1 | Usage of full 0-255 range |
| `noise_level` | 0-1 | Estimated noise level |
| `bleed_through` | 0-1 | Bleed-through from page reverse |
| `overall_quality` | 0-100 | Composite quality score |
| `issues_detected` | list | Identified image problems |

---

### POST /enhance

Enhance a single image using post-inference enhancement methods.

**Request Body:**
```json
{
  "image_base64": "data:image/png;base64,...",
  "method": "contrast",
  "return_base64": true
}
```

| Field | Type | Default | Description |
|-------|------|---------|-------------|
| `image_base64` | string | Required | Base64-encoded image |
| `method` | string | `"contrast"` | Enhancement method |
| `return_base64` | boolean | `true` | Return enhanced image as base64 |

**Response:**
```json
{
  "enhanced_base64": "data:image/png;base64,...",
  "enhanced_size_bytes": 45231,
  "method_used": "contrast",
  "original_size_bytes": 71437
}
```

---

### POST /enhance/batch

Enhance multiple images with the same method in one request.

**Request Body:**
```json
{
  "images_base64": [
    "data:image/png;base64,...",
    "data:image/png;base64,...",
    "data:image/png;base64,..."
  ],
  "method": "contrast",
  "return_base64": true
}
```

**Response:**
```json
{
  "results": [
    {
      "enhanced_base64": "data:image/png;base64,...",
      "enhanced_size_bytes": 45231,
      "method_used": "contrast",
      "original_size_bytes": 71437
    }
  ],
  "total_count": 3,
  "success_count": 3,
  "failed_count": 0
}
```

---

### POST /enhance/all

Apply ALL enhancement methods at once in a single request.

**Request Body:**
```json
{
  "image_base64": "data:image/png;base64,...",
  "return_base64": true
}
```

**Response:**
```json
{
  "original_size_bytes": 71437,
  "methods": [
    {
      "method": "default",
      "enhanced_base64": "data:image/png;base64,...",
      "enhanced_size_bytes": 71437,
      "success": true,
      "error": null
    },
    {
      "method": "contrast",
      "enhanced_base64": "data:image/png;base64,...",
      "enhanced_size_bytes": 45231,
      "success": true,
      "error": null
    }
  ],
  "available_methods": ["default", "contrast", "binary", "sharpen", "denoise", "upscale"]
}
```

---

## 📝 Usage Examples

> The examples below use `http://localhost:8102` (the standalone/debug port). Adjust the host/port to match your deployment: Docker network → `http://image-enhance-archxai`, db-core debug port → `http://localhost:13103`.

### Python (httpx)

```python
import httpx
import base64


# Helper to encode image file to base64
def encode_image(path: str) -> str:
    with open(path, "rb") as f:
        return base64.b64encode(f.read()).decode("utf-8")


# Analyze image quality
image_b64 = encode_image("manuscript.jpg")

response = httpx.post(
    "http://localhost:8102/analyze",
    json={"image_base64": image_b64}
)
analysis = response.json()
print(f"Quality Score: {analysis['quality_score']}")
print(f"Recommended: {analysis['recommended_method']}")
print(f"Issues: {analysis['issues']}")


# Preprocess with auto-detection (recommended)
response = httpx.post(
    "http://localhost:8102/preprocess",
    json={"image_base64": image_b64, "method": "auto"}
)
preprocessed = response.json()
print(f"Method used: {preprocessed['method_used']}")


# Preprocess with specific method
response = httpx.post(
    "http://localhost:8102/preprocess",
    json={
        "image_base64": image_b64,
        "method": "denoise_strong",
        "return_base64": True
    }
)


# Enhance post-OCR result
response = httpx.post(
    "http://localhost:8102/enhance",
    json={"image_base64": image_b64, "method": "contrast"}
)


# Apply all enhancement methods
response = httpx.post(
    "http://localhost:8102/enhance/all",
    json={"image_base64": image_b64, "return_base64": True}
)
all_results = response.json()
for result in all_results["methods"]:
    print(f"{result['method']}: {'Success' if result['success'] else result['error']}")


# Batch processing
images = [encode_image(f"page_{i}.jpg") for i in range(3)]
response = httpx.post(
    "http://localhost:8102/enhance/batch",
    json={"images_base64": images, "method": "sharpen"}
)
batch_result = response.json()
print(f"Success: {batch_result['success_count']}/{batch_result['total_count']}")
```

### cURL

```bash
# Health check
curl http://localhost:8102/health

# Analyze image quality
curl -X POST http://localhost:8102/analyze \
  -H "Content-Type: application/json" \
  -d '{"image_base64": "'$(base64 -w0 image.jpg)'"}'

# Preprocess image
curl -X POST http://localhost:8102/preprocess \
  -H "Content-Type: application/json" \
  -d '{"image_base64": "'$(base64 -w0 image.jpg)'", "method": "auto"}'

# Preprocess with specific method
curl -X POST http://localhost:8102/preprocess \
  -H "Content-Type: application/json" \
  -d '{"image_base64": "'$(base64 -w0 image.jpg)'", "method": "denoise_strong"}'

# Enhance image
curl -X POST http://localhost:8102/enhance \
  -H "Content-Type: application/json" \
  -d '{"image_base64": "'$(base64 -w0 image.jpg)'", "method": "contrast"}'

# Apply all methods
curl -X POST http://localhost:8102/enhance/all \
  -H "Content-Type: application/json" \
  -d '{"image_base64": "'$(base64 -w0 image.jpg)'", "return_base64": true}'
```

---

## 📊 Workflow Examples

### HTR Pipeline Integration

```
┌──────────────────────────────────────────────────────────────────────────┐
│                         Recommended HTR Pipeline                          │
└──────────────────────────────────────────────────────────────────────────┘

1. IMAGE INPUT
   │
   ▼
2. ANALYZE QUALITY (optional, for logging/inspection)
   │   POST /analyze
   ▼
3. PREPROCESS (auto-recommended or manual selection)
   │   POST /preprocess
   │
   ├── Low contrast → clahe
   ├── Noisy → denoise / denoise_strong
   ├── Bleed-through → denoise_strong
   ├── Good quality → none
   │
   ▼
4. HTR INFERENCE (TrOCR or similar)
   │
   ▼
5. POST-ENHANCE (optional, for visualization/validation)
       POST /enhance or POST /enhance/all
```

### Example: Complete Manuscript Processing

```python
import httpx

def process_manuscript(image_b64: str) -> dict:
    """Complete manuscript processing pipeline."""
    
    # Step 1: Analyze image quality
    analyze_resp = httpx.post(
        "http://localhost:8102/analyze",
        json={"image_base64": image_b64}
    )
    analysis = analyze_resp.json()
    
    # Step 2: Preprocess with recommended method
    preprocess_resp = httpx.post(
        "http://localhost:8102/preprocess",
        json={
            "image_base64": image_b64,
            "method": analysis["recommended_method"],
            "return_base64": True
        }
    )
    preprocessed = preprocess_resp.json()
    
    # Step 3: HTR inference would go here
    # htr_result = trocr_infer(preprocessed["preprocessed_base64"])
    
    # Step 4: Optional post-enhancement for visualization
    enhance_resp = httpx.post(
        "http://localhost:8102/enhance",
        json={
            "image_base64": preprocessed["preprocessed_base64"],
            "method": "contrast"
        }
    )
    
    return {
        "analysis": analysis,
        "preprocessed": preprocessed,
        "preprocess_method": preprocessed["method_used"]
    }
```

---

## 🔧 Local Development

### Setup
```bash
# Create virtual environment
python -m venv venv
source venv/bin/activate  # On Windows: venv\Scripts\activate

# Install dependencies
pip install -r requirements.txt

# Run service
python api_image_enhance.py
```

### Requirements

Installed directly in the Docker image (see `Dockerfile`); there is no `requirements.txt`:

```
fastapi[all]
uvicorn
opencv-python-headless
numpy
pillow
```

---

## 🧪 Testing

### Health Check
```bash
curl http://localhost:8102/health | jq
```

### Test Preprocessing Methods
```python
import httpx

methods = ["auto", "denoise", "denoise_strong", "clahe", "stretch", "none"]
image = open("test.jpg", "rb").read()

for method in methods:
    resp = httpx.post(
        "http://localhost:8102/preprocess",
        json={"image_base64": base64.b64encode(image).decode(), "method": method}
    )
    print(f"{method}: {resp.status_code}")
```

---

## 📝 Changelog

### v1.0.0
- Initial release
- Preprocessing methods: auto, denoise, denoise_strong, clahe, stretch, none
- Enhancement methods: default, contrast, binary, sharpen, denoise, upscale
- Batch processing support
- Quality analysis endpoint
- Environment-configurable parameters

---

## 📄 License

Internal ArchXAI project - All rights reserved