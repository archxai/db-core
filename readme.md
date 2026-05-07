# ArchXAI Database Infrastructure
A robust PostgreSQL-based backend designed to store and manage the metadata, transcription results, and processing pipelines for the ArchXAI core modules, including HTR engine. This infrastructure provides a structured relational schema to track documents from raw imagery to final entity extraction and sentiment analysis.

The database is containerized using **Docker**, ensuring a consistent environment across development and production, and includes an integrated administration interface via **Adminer**.

## 📊 Database Schema
The database is designed to maintain a strict hierarchy from document ingestion to final analysis. 

- **Note** likely to be modified substantially during the development

![ArchXAI Database Diagram](./docs/images/ArchXAI-db-diagram-26-03-27.png)

## 🚀 Features
- **Automatic Schema Deployment**: Automatically initializes tables, indexes, and foreign key constraints upon first launch using the provided SQL script.
- **Integrated Admin UI**: Comes with **Adminer**, a lightweight database management tool, accessible via a web browser.
- **Persistent Data Storage**: Utilizes Docker bind mounts to ensure that all database records and configurations are stored on the host machine, preventing data loss during container restarts.
- **Timezone Synchronization**: Configurable timezone support (via `.env`) to ensure that `processed_at` and `created_at` timestamps match the local server time.
- **Relational Hierarchy**: Optimized schema for the HTR pipeline: 
  `Documents` $\rightarrow$ `Pictures` $\rightarrow$ `Texts` $\rightarrow$ `Metadata_Entities` / `Sentiment_Analysis`.
- **PII Detection Support**: Dedicated tables for sensitive data (`Metadata_Sensitive`) to handle PII (Personally Identifiable Information) confirmation and tracking.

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
   Create a `.env` file in the root directory based on the template:
   ```env
   DB_USER=archxai_user
   DB_PASSWORD=archxai_pass123
   DB_NAME=archxai_db
   DB_DATA_PATH=./dbdata/postgres_archxai
   TZ=Europe/Helsinki
   ```

3. **Launch the Infrastructure:**
   ```bash
   docker-compose up -d
   ```

4. **Verify Deployment:**
   - **Database**: Connect via port `5432` using the credentials in `.env`.
   - **Adminer UI**: Open your browser and go to `http://localhost:8080` or `http://ipaddress:8080`. and login with credentials defined in .env
    - ![Adminer login](./docs/images/postgres-login.png)

---

## ⚙️ Configuration Guide

### Modifying Database Settings
All primary credentials and paths are managed via the `.env` file. You do not need to edit the `docker-compose.yaml` for basic credential changes.

| Variable | Description | Default |
| :--- | :--- | :--- |
| `DB_USER` | The superuser name for the Postgres instance | `archxai_user` |
| `DB_PASSWORD` | The password for the superuser | `archxai_pass123` |
| `DB_NAME` | The name of the primary application database | `archxai_db` |
| `DB_DATA_PATH` | Local path on host to store DB files | `./dbdata/postgres_archxai` |
| `TZ` | System timezone for timestamps | `Europe/Helsinki` |

### Changing Ports
If port `5432` or `8080` is already in use on your host machine, modify the `ports` section in `docker-compose.yaml`:

```yaml
# Example: Changing Postgres port from 5432 to 5433
ports:
  - "5433:5432" # HostPort:ContainerPort

# Example: Changing Adminer port from 8080 to 9000
ports:
  - "9000:8080"
```

---

## 🔍 Management & Troubleshooting

### Resetting the Database
Since PostgreSQL only runs initialization scripts (`/docker-entrypoint-initdb.d/`) when the data directory is empty, you must delete the persistent volume to apply schema changes:

```bash
# 1. Stop containers
docker-compose down

# 2. Remove the data folder (CAUTION: This deletes all your data!)
rm -rf ./dbdata/postgres_archxai

# 3. Start again
docker-compose up -d
```

### Common Issues
| Issue | Solution |
| :--- | :--- |
| `Tables not appearing in Adminer` | Ensure you have clicked on the database name (`archxai_db`) after logging in. |
| `Permission Denied` on `dbdata` folder | This is normal. Docker creates these files as `root`. Use `sudo` to inspect them via CLI. |
| `Connection Refused` | Check if the container is healthy using `docker ps`. If not, check logs: `docker logs archxai_db`. |
| `Wrong Timestamps` | Ensure `TZ` is set in `.env` and restart the container. |

---

## 📁 Project Structure
```text
archxai-db/
├── .env                      # Environment variables (Secrets & Config)
├── docker-compose.yaml       # Orchestration file
└── dbdata/                   # Persistent storage directory
    ├── ArchXAI-db-diagram.sql # Database schema definition
    └── postgres_archxai/      # Actual binary DB files (Managed internally by the container)
```

## 📜 Technical Specifications
- **Engine**: PostgreSQL 18 (Alpine Linux)
- **Admin Tool**: Adminer (Latest)
- **Schema Type**: Relational (SQL)
- **Storage Logic**: Bind-mounted volumes for host-side persistence.
- **Healthcheck**: Integrated `pg_isready` check to ensure dependencies start in order.