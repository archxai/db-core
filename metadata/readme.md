# ArchXAI Metadata Service

Extracts comprehensive metadata from uploaded images including EXIF data, file properties, and color information.

## Overview

This service provides a centralized way to extract metadata from images. It is used by HTR/OCR cores (and other services) to collect image information for the `Pictures_Metadata` database table.

## Features

- **File Properties**: Size, dimensions, MIME type
- **Original Filename**: Preserves the uploaded filename
- **EXIF Data**: Camera make/model, date taken, orientation, resolution
- **Color Information**: Color mode, bit depth, alpha channel
- **Compression Info**: Format and quality settings
- **Raw EXIF Backup**: All raw EXIF data stored as JSON

## API Endpoints

| Endpoint | Method | Description |
|----------|--------|-------------|
| `/health` | GET | Health check |
| `/` | GET | Service info and endpoint listing |
| `/extract` | POST | Extract metadata from an uploaded file (multipart) |
| `/extract/base64` | POST | Extract metadata from a base64-encoded image |
| `/extract/file` | POST | Extract metadata from a server-side file path (testing only) |
| `/docs` | GET | Swagger UI |

### Health Check
```http
GET /health
```

**Response:**
```json
{
  "status": "healthy",
  "service": "metadata"
}
```

### Extract Metadata (Multipart Upload)
```http
POST /extract
Content-Type: multipart/form-data

file: <image file>
filename: <optional original filename>
```

**Response:**
```json
{
  "file_size_bytes": 154321,
  "image_width": 2480,
  "image_height": 3508,
  "mime_type": "image/jpeg",
  "original_filename": "document_1890_page1.jpg",
  "original_extension": "jpg",
  "exif_make": "Canon",
  "exif_model": "EOS 5D",
  "exif_datetime": "2024-01-15T10:30:00",
  "exif_software": "Adobe Photoshop 24.0",
  "exif_orientation": 1,
  "exif_x_resolution": 300,
  "exif_y_resolution": 300,
  "exif_resolution_unit": "inch",
  "color_mode": "RGB",
  "bit_depth": 24,
  "has_alpha": false,
  "compression_type": "JPEG",
  "compression_quality": 92,
  "raw_exif_data": { }
}
```

### Extract Metadata (Base64)
```http
POST /extract/base64
Content-Type: multipart/form-data

image_base64: <base64 encoded image>
filename: <optional original filename>
```

### Extract Metadata (File Path)
```http
POST /extract/file
Content-Type: multipart/form-data

file_path: /path/to/image.jpg
```

> `/extract/file` reads a path inside the container — primarily for testing. In production, use `/extract` with a multipart upload.

## Usage

### Docker Compose Integration

The service is automatically built and started with the db-core infrastructure (service `metadata-archxai`, container `metadata_archxai`). It runs inside the Docker network and is **not exposed** to the host by default.

To enable host access for debugging, uncomment `METADATA_PORT=13104` in `db-core/.env` and the matching `ports:` block in `db-core/docker-compose.yaml`, then restart. The service will be available at `http://localhost:13104`.

### Integration with HTR/OCR Cores

Other services call it inside the Docker network:

```env
METADATA_SERVICE_URL=http://metadata-archxai/extract
```

The core will automatically call this endpoint when processing images.

## Error Handling

| Status Code | Description |
|-------------|-------------|
| 200 | Success |
| 400 | Invalid image data |
| 404 | File not found (`/extract/file` only) |
| 500 | Internal error |

## Project Files

| File | Description |
|------|-------------|
| `api_metadata.py` | FastAPI endpoints |
| `func_metadata.py` | Metadata extraction logic |
| `schemas.py` | Pydantic models |
| `Dockerfile` | Container build |

## Dependencies

- Python 3.12+
- FastAPI
- Pillow (PIL)
- python-multipart

