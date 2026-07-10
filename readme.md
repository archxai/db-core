db-core/readme.md
# ArchXAI Data Infrastructure
A robust backend ecosystem designed to store and manage the metadata, transcription results, and raw imagery for the ArchXAI core modules. This infrastructure utilizes a hybrid storage approach: **PostgreSQL** for structured relational data and **MinIO** for S3-compatible object storage.

The entire stack is containerized using **Docker**, ensuring a consistent environment across development and production.

## 🏗 System Architecture
The infrastructure is split into two primary layers to optimize performance and scalability:

1.  **Relational Layer (PostgreSQL)**: Manages the hierarchy of documents, image metadata, HTR (Handwritten Text Recognition) results, and analytical metadata (NER, PII, Sentiment).
2.  **Object Layer (MinIO)**: Stores the actual high-resolution images. The database stores a `storage_key` (based on a SHA256 hash), which points to the object in MinIO. This ensures **Content-Addressable Storage**, preventing duplicate images from wasting space.

![ArchXAI Database Diagram](./docs/images/schema-visualization.png)

---

### 🔄 OCR & Language Detection Integration
The infrastructure integrates with the OCR pipeline as follows:

- **OCR Service** (`ocr-api`): Processes images, stores results in PostgreSQL + MinIO, and calls the language detection service for `input_language_code` + detected languages.
- **Language Detection Service** (`langdetect-archxai`): Dedicated container with FastText model (`lid.176.ftz`) to predict language probabilities (`{"en": 0.98, "fi": 0.02}`).
- **Network**: All services communicate via the `archxai-internal` Docker network.

> ✅ OCR containers (`ocr-api`) must attach to `archxai-internal` to write to DB/MinIO and call `langdetect-archxai`.

---

## 🚀 Features
- **Hybrid Storage Logic**: Seamless integration between SQL metadata and S3-compatible object storage.
- **Automatic Provisioning**: 
    - Automatically initializes database tables, indexes, and constraints.
    - Automatically creates the required `archxai-images` bucket on first launch.
- **Integrated Admin Interfaces**:
    - **Adminer**: For database management and SQL queries.
    - **MinIO Console**: For visual browsing and management of stored images.
- **Persistent Data Storage**: All data (both DB records and binary images) are stored via Docker bind mounts on the host machine.
- **Relational Hierarchy**: Optimized schema for the HTR pipeline: 
  `Documents` $\rightarrow$ `Pictures` (MinIO Keys) $\rightarrow$ `Texts` $\rightarrow$ `Metadata_Entities`.
- **PII Detection Support**: Dedicated tables for sensitive data (`Metadata_Sensitive`) to handle PII confirmation and tracking.
- **Language Detection Support**:
  - `Languages` table → normalized reference for language codes (`"en"`, `"fi"`, etc.)
  - `Text_Language_Detections` table → store per-OCR language probabilities with rank

---

## 🛠 Installation & Deployment

### Prerequisites
- [Docker](https://docs.docker.com/get-docker/)
- [Docker Compose](https://docs.docker.com/compose/install/)

### Quick Start
1. **Clone the repository:**
   ```bash
   git clone https://github.com/archxai/db-core
   cd db-core
   ```

2. **Configure Environment Variables:**
   Create a `.env` file in the root directory (or use the provided .env sample file as a basis):
   ```env
   # Database Configuration
   DB_USER=archxai_user
   DB_PASSWORD=archxai_pass123
   DB_NAME=archxai_db
   DB_DATA_PATH=./dbdata/postgres_archxai
   TZ=Europe/Helsinki

   # MinIO Configuration
   MINIO_ROOT_USER=archxai_admin
   MINIO_ROOT_PASSWORD=archxai_secure_password_123
   MINIO_DATA_PATH=./minio_data
   ```

3. **Launch the Infrastructure:**
   ```bash
   docker-compose up -d
   ```

4. **Verify Deployment:**
   - **PostgreSQL**: Connect via port `5432`.
   - **Adminer UI**: Access `http://localhost:8080` (Login with DB credentials).
   - **MinIO Console**: Access `http://localhost:9001` (Login with `MINIO_ROOT_USER` and `MINIO_ROOT_PASSWORD`).

---

## ⚙️ Configuration Guide

### Environment Variables
All primary credentials and paths are managed via the `.env` file.

| Variable | Description | Default |
| :--- | :--- | :--- |
| `DB_USER` | Postgres superuser name | `archxai_user` |
| `DB_PASSWORD` | Postgres superuser password | `archxai_pass123` |
| `DB_NAME` | Primary application database name | `archxai_db` |
| `DB_DATA_PATH` | Host path for DB binary files | `./dbdata/postgres_archxai` |
| `MINIO_ROOT_USER` | MinIO admin username | `archxai_admin` |
| `MINIO_ROOT_PASSWORD`| MinIO admin password | `archxai_secure_password_123` |
| `MINIO_DATA_PATH` | Host path for stored images | `./minio_data` |
| `TZ` | System timezone for timestamps | `Europe/Helsinki` |

### Port Mapping
If the default ports are occupied, modify the `ports` section in `docker-compose.yaml`:

| Service | Internal Port | Default External Port | Purpose |
| :--- | :--- | :--- | :--- |
| **Postgres** | `5432` | `5432` | DB Connection |
| **Adminer** | `8080` | `8080` | DB Management UI |
| **MinIO API** | `9000` | `9000` | S3 API Access |
| **MinIO Console**| `9001` | `9001` | Object Browser UI |

---

## 🔍 Management & Troubleshooting

### Resetting the Infrastructure
To wipe all data (both database and images) and start fresh:

```bash
# 1. Stop containers
docker-compose down

# 2. Remove data folders (CAUTION: Permanent data loss!)
rm -rf ./dbdata/postgres_archxai
rm -rf ./minio_data

# 3. Start again
docker-compose up -d
```

### Common Issues
| Issue | Solution |
| :--- | :--- |
| `Bucket not found` | Ensure the `minio-setup` container finished successfully. Check logs: `docker logs archxai_minio_setup`. |
| `Connection Refused (MinIO)` | Verify that both port 9000 (API) and 9001 (Console) are open. |
| `Tables not appearing` | In Adminer, ensure you have selected the `archxai_db` database after logging in. |
| `Wrong Timestamps` | Check `TZ` in `.env` and restart containers. |

---

## 📁 Project Structure
```text
archxai-db/
├── .env                      # Secrets & Config
├── docker-compose.yaml       # Infrastructure orchestration
├── dbdata/                   # PostgreSQL persistent storage
│   ├── ArchXAI-db-schema.sql # Database schema definition
│   └── postgres_archxai/     # Binary DB files
└── minio_data/               # MinIO object storage (Images)
```

## 📜 Technical Specifications
- **RDBMS**: PostgreSQL 18 (Alpine Linux)
- **Object Store**: MinIO (S3-Compatible)
- **DB Admin**: Adminer
- **Storage Logic**: Content-Addressable Storage (SHA256)
- **Language Detection**: FastText `lid.176.ftz` (via separate `langdetect-archxai` container)
- **OCR Integration**: `ocr-api` ↔ `langdetect-archxai` via `http://langdetect-archxai/detectlanguage`
- **Healthcheck**: Integrated `pg_isready` and MinIO health API checks.