# ArchXAI DB-Core — Setup & Getting Started Guide (For Beginners)

Welcome! This guide walks you through installing and running **db-core** step by step — no prior Docker experience needed. Every command can be copied and pasted straight into your terminal.

**What is db-core?** It is the "library basement" of the ArchXAI system:

- a **PostgreSQL database** that stores all text and metadata,
- a **SeaweedFS object store** (works like Amazon S3) that stores the uploaded / processed files,
- a web page (**Adminer**) to browse the database,
- and four small helper services: language detection, image enhancement, metadata extraction, and a data retrieval API.

Other parts of the project (like **htr-core**, the actual text recognition engine) connect to db-core and store their results here.

---

## 0. What You Need Before Starting

| Requirement | Minimum | How to check |
|-------------|---------|--------------|
| Operating system | Linux, macOS, or Windows (with WSL2) | – |
| Docker + Docker Compose | Docker 20+ | `docker --version` and `docker compose version` |
| Free disk space | ~5 GB | `df -h .` |
| Free RAM | ~4 GB | – |
| Internet | Needed to download Docker images | – |

### Install Docker (if you don't have it)

- **Windows/macOS:** Install [Docker Desktop](https://docs.docker.com/get-docker/).
- **Linux (Ubuntu/Debian):**
  ```bash
  sudo apt-get update
  sudo apt-get install -y docker.io docker-compose-plugin
  sudo usermod -aG docker $USER   # log out & back in after this
  ```
- **Check that it works:**
  ```bash
  docker run hello-world
  ```
  If you see "Hello from Docker!", you are ready.

> **Windows users:** run all commands inside **WSL2** (Ubuntu terminal), not in PowerShell, for the best experience.

---

## 1. Get the Code

Open a terminal and navigate to the folder that contains the project:

```bash
cd /path/to/ArchXAI-Core/db-core     # adjust to your location
```

or, if you only have this repository:

```bash
git clone <repository-url>
cd db-core
```

You should now see files like `docker-compose.yaml`, `.env.example`, and the folders `langdetect/`, `image-enhance/`, `metadata/`, `data-retriever/`, and `dbdata/`.

---

## 2. Create Your Settings File (One Time Only)

Docker reads settings (passwords, ports, file locations) from a file named `.env`. A template is provided:

```bash
cp .env.example .env
```

That's it — the defaults are fine for testing on your own machine. Open `.env` if you are curious; here is what the important lines mean:

| Setting | Default | What it means |
|---------|---------|---------------|
| `DB_USER` / `DB_PASSWORD` / `DB_NAME` | `archxai_user` / `archxai_pass123` / `archxai_db` | Login for the database |
| `DB_DATA_PATH` | `./dbdata/postgres_archxai` | Folder where the database stores its files on your machine |
| `ADMINER_PORT` | `13100` | Web page port for the database browser |
| `MINIO_ROOT_USER` / `MINIO_ROOT_PASSWORD` | `archxai_admin` / `archxai_secure_password_123` | Login for the S3 file storage |
| `MINIO_DATA_PATH` | `./minio_data` | Folder where stored images live on your machine |
| `MINIO_S3_PORT` | `13101` | Port for the S3-compatible API |
| `MINIO_FILER_PORT` | `13105` | Port for the web file browser |
| `LANGDETECT_PORT` | `13102` | Port for the language detection service |
| `DATA_RETRIEVER_PORT` | `13110` | Port for the data retrieval API |
| `RESTART_POLICY` | `unless-stopped` | Restart services automatically after reboot/crash |

> 🔐 **Security note:** these default passwords are for **local testing only**. Before any real or public deployment, change `DB_PASSWORD` and `MINIO_ROOT_PASSWORD`, and keep the ports firewalled.

---

## 3. Start Everything

```bash
docker compose up -d
```

What happens:

- The **first run** downloads Docker images and builds the helper services — this can take **5–15 minutes**. Later starts take seconds.
- `-d` means "detached" — the services keep running in the background.
- On first start, the database is **created automatically** from `dbdata/ArchXAI-db-schema.sql`, and two storage buckets (`archxai-images`, `archxai-born-digital`) are created for you.

When it finishes, check the status:

```bash
docker compose ps
```

You should see something like:

```
NAME                   IMAGE                              STATUS
archxai_db             postgres:18-alpine                 Up 2 minutes (healthy)
adminer_archxai        adminer:latest                     Up 2 minutes
archxai_storage        chrislusf/seaweedfs:latest         Up 2 minutes (healthy)
langdetect_archxai     db-core-langdetect-archxai         Up 1 minute (healthy)
data_retriever         db-core-data-retriever             Up 1 minute
image_enhance_archxai  db-core-image-enhance-archxai      Up 1 minute (healthy)
metadata_archxai       db-core-metadata-archxai           Up 1 minute (healthy)
```

(`archxai_storage_setup` runs once to create the buckets and then exits — that is normal.)

### If something is not "Up"

Show the logs of a service (press Ctrl+C to stop watching):

```bash
docker compose logs postgres-archxai
docker compose logs minio-archxai
```

---

## 4. Verify That It Works (2-Minute Health Check)

**1. Database UI (Adminer)** — open in your browser:

```
http://localhost:13100
```

**2. File storage browser (Filer UI)** — open:

```
http://localhost:13105
```

You should see the buckets `archxai-images` and `archxai-born-digital`.

**3. Language detection service:**

```bash
curl http://localhost:13102/health
```

Expected: `{"status":"healthy",...}`

**4. Data retriever API:**

```bash
curl http://localhost:13110/documents
```

Expected: `{"documents":[...],"total":0}` (empty at first — that is correct). You can also open `http://localhost:13110/docs` for clickable API documentation.

---

## 5. A Guided Tour of Each Service

### 5.1 Adminer — look inside the database

1. Open `http://localhost:13100`.
2. Log in with:

| Field | Value |
|-------|-------|
| System | PostgreSQL |
| Server | `postgres-archxai` |
| Username | `archxai_user` |
| Password | `archxai_pass123` |
| Database | `archxai_db` |

3. Click **Select** next to any table to browse rows, or **SQL command** to run queries. Try:

```sql
SELECT * FROM "Documents" LIMIT 10;
```

### 5.2 Filer UI — look inside the file storage

Open `http://localhost:13105` and click into a bucket to browse the stored files.

> ⚠️ The Filer UI has **no login** — it is for testing only. Never expose it to the internet.

### 5.3 Language detection — try it

```bash
curl -X POST http://localhost:13102/detectlanguage \
  -H "Content-Type: application/json" \
  -d '{"text": "Heippa maailma, tämä on suomeksi."}'
```

Expected: `{"fi": 0.9x, ...}`

### 5.4 Data retriever — get data out

```bash
curl "http://localhost:13110/documents?limit=5"
curl "http://localhost:13110/export/zip?document_id=1" -o document_1.zip
```

### 5.5 Putting a file into storage (optional test)

With the AWS CLI:

```bash
aws --endpoint-url http://localhost:13101 \
    s3 cp myphoto.jpg s3://archxai-images/original/myphoto.jpg
```

Authenticate with the access keys from `.env`: `MINIO_ROOT_USER` / `MINIO_ROOT_PASSWORD`.

> In normal operation you don't upload by hand — **htr-core** does that automatically when it processes images.

---

## 6. Understanding the Data (Plain Words)

The database is organized like this:

```
Document  (e.g. one book or case file)
  │
  ├── Picture  (one scanned page, identified by its SHA256 hash)
  │     ├── Pictures_Metadata  (size, dimensions, EXIF/camera data)
  │     └── Text  (the transcription result of that page)
  │           ├── Text_Segments  (text regions detected on the page)
  │           │     └── Text_Lines  (single lines + their exact pixel polygons)
  │           ├── Text_Language_Detections  (e.g. Finnish 98 %)
  │           └── Processing_Status  (Pending / Processing / Completed / Failed)
  │
  ├── Metadata_General  (key–value facts, written by enricher-core)
  └── Document_Keywords (keyword tags, written by enricher-core)
```

Key things to know:

- **Images live in SeaweedFS, not in the database.** The database only stores the *path* and the image's **SHA256 hash** (its fingerprint). Identical images are stored only once — automatic deduplication.
- **Corrected text is automatic**: editing a `Text_Lines` row updates the parent `Texts.corrected_text` via a database trigger.
- The schema also supports the **enricher-core** service (born-digital ingestion, keyword/entity/sentiment enrichment). Those tables stay empty until enricher-core runs.

---

## 7. Everyday Command Cheat Sheet

```bash
docker compose up -d                        # start everything
docker compose ps                           # what is running?
docker compose logs -f                      # watch all logs (Ctrl+C to stop)
docker compose logs postgres-archxai        # logs of one service
docker compose restart langdetect-archxai   # restart one service
docker compose stop                         # stop (keeps data)
docker compose start                        # start again
docker compose down                         # stop and remove containers (data is kept)
```

### Rebuild after code changes

If you edit the Python code of a helper service:

```bash
docker compose up -d --build langdetect-archxai
```

### Full reset (⚠️ deletes ALL data)

```bash
docker compose down -v
sudo rm -rf ./dbdata/postgres_archxai ./minio_data
docker compose up -d
```

---

## 8. Backups (Beginner Version)

**Backup the database:**

```bash
docker exec archxai_db pg_dump -U archxai_user archxai_db > backup_$(date +%F).sql
```

**Restore a backup:**

```bash
docker exec -i archxai_db psql -U archxai_user archxai_db < backup_2026-12-11.sql
```

**Backup the stored images** (they are plain files in `./minio_data`):

```bash
tar czf images_backup_$(date +%F).tar.gz ./minio_data
```

Store the `.sql` and `.tar.gz` files somewhere safe — another disk or a cloud drive.

---

## 9. Troubleshooting

| Problem | Likely cause | Fix |
|---------|--------------|-----|
| `port is already allocated` / `address already in use` | Another program uses the port | Change the port in `.env` (e.g. `ADMINER_PORT=13200`) and run `docker compose up -d` again |
| Page doesn't open in browser | Service still starting, or wrong port | Wait 30 s, check `docker compose ps`, confirm the port in `.env` |
| Adminer login fails | Wrong server/username | Server must be `postgres-archxai` (not `localhost`); user/password come from `.env` |
| Database empty after restart | Data folder wiped or a reset was run | Check that `DB_DATA_PATH` in `.env` points to a folder that still exists |
| Container status `unhealthy` | Service crashed at startup | `docker compose logs <service-name>` to see why |
| `permission denied` on `./dbdata/...` | Folder owned by root (Docker ran with sudo once) | `sudo chown -R $USER ./dbdata ./minio_data` |
| Windows: paths/volumes behave oddly | Running outside WSL2 | Use the WSL2 Ubuntu terminal |
| Language detection returns 503 | Model failed to load | `docker compose logs langdetect-archxai`; rebuild with `--build` |

### Reading logs like a pro

```bash
docker compose logs -f --tail=100 langdetect-archxai
```

`-f` = follow live, `--tail=100` = show the last 100 lines first.

### Still stuck?

1. `docker compose down && docker compose up -d` — the classic fix.
2. Check `docker compose ps` — everything should say `Up` (and `healthy` where applicable).
3. Compare your `.env` with `.env.example`.

---

## 10. Glossary (Plain English)

| Term | Meaning |
|------|---------|
| **Container** | A small isolated program package — like an app that brings its own kitchen |
| **Image** | The "recipe" a container is made from |
| **Docker Compose** | Tool that starts all your containers with one command (`docker compose up -d`) |
| **Volume / bind mount** | A folder on your computer that a container uses for storage (e.g. `./minio_data`) |
| **PostgreSQL** | The database program — stores structured data in tables |
| **S3 / SeaweedFS** | File storage that you read/write via a standard "S3" API; SeaweedFS is a free S3-like server |
| **Bucket** | A top-level folder in S3 storage (e.g. `archxai-images`) |
| **SHA256 hash** | A unique fingerprint of a file's content — used here to store each image only once |
| **Adminer** | A web page for browsing and editing the database |
| **Healthcheck** | An automatic test Docker runs to know if a service is actually working |
| **HTR** | Handwritten Text Recognition — turning scanned handwriting into typed text |

---

## 11. Where To Go Next

- [`readme.md`](./readme.md) — overview, ports, environment variables, database schema
- [`technicalreadme.md`](./technicalreadme.md) — full table definitions, triggers, indexes, tuning
- [`data-retriever/readme.md`](./data-retriever/readme.md) — the retrieval/export API
- [`image-enhance/readme.md`](./image-enhance/readme.md) — image preprocessing API
- [`langdetect/readme.md`](./langdetect/readme.md) — language detection API
- [`metadata/readme.md`](./metadata/readme.md) — EXIF extraction API
- **htr-core** (separate folder/repo) — the actual text recognition pipeline that feeds this database


