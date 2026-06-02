# Dashboard Automation

Run shell scripts from a web dashboard, stream logs in real time, and visualize each step in a horizontal diagram.

## Project structure

```
dashboard-automation/
├── api.py              # FastAPI backend (SSE log streaming)
├── run_script.py       # Script runner + metadata parser
├── requirements.txt    # Python dependencies
├── scripts/            # Place your .sh scripts here
│   ├── 01_recon.sh     # Example runbook (recommended reference)
│   ├── deploy.sh
│   └── ...
└── frontend/           # React dashboard
    └── src/
        ├── App.jsx
        ├── StepDiagram.jsx
        └── logUtils.js
```

---

## Quick start

### 1. Python backend

```bash
cd dashboard-automation

# Create virtualenv (recommended)
python3 -m venv venv
source venv/bin/activate

pip install -r requirements.txt
python3 -m uvicorn api:app --reload --port 8000
```

API runs at **http://localhost:8000**

> If `python3 -m uvicorn` fails, try the Python where packages were installed, or use `source venv/bin/activate` first.

### 2. React frontend

In a second terminal:

```bash
cd dashboard-automation/frontend
npm install
npm run dev
```

Open **http://localhost:5173**

### 3. Run from the terminal (optional)

```bash
python3 run_script.py scripts/01_recon.sh
python3 run_script.py scripts/01_recon.sh 10.10.30.0/24 eth0
```

---

## How it works

```
Browser (React)  →  POST /api/run  →  run_script.py  →  bash your_script.sh
       ↑                                      |
       └──────── SSE log stream ──────────────┘
```

1. The UI loads available scripts from `GET /api/scripts`.
2. When you click **Run Script**, the API executes the `.sh` file and streams output line by line.
3. The diagram parses step titles from the log output and fills each box as logs arrive.
4. Expected steps are pre-loaded by reading the script source before execution.

---

## Shell script compatibility guide

For a script to work well with the dashboard (metadata, arguments, step diagram, log colors), follow the conventions below.

### Minimum requirements

| Rule | Details |
|------|---------|
| **Location** | Script must live inside the project folder (typically `scripts/`) |
| **Extension** | Must be `.sh` |
| **Shebang** | Start with `#!/usr/bin/env bash` |
| **Safety** | Use `set -euo pipefail` for production scripts |

---

### Script header metadata

Add annotation comments at the top of the file (before any non-comment code). These populate the UI: script name, description, argument fields, and environment fields.

```bash
#!/usr/bin/env bash
# @name: Runbook 01 — Reconocimiento de Red
# @description: Network reconnaissance runbook
# @arg: lab-net|10.10.30.0/24|LAN network to scan
# @arg: interface|eth0|Network interface for arp-scan
# @env: SIM_SPEED|1|Speed multiplier (2 = twice as fast)
# @env: STEP_PAUSE|3|Pause in seconds between steps
```

#### Annotation format

```
# @<key>: <value>
```

| Key | Format | Purpose |
|-----|--------|---------|
| `@name` | `Script display name` | Shown in the script dropdown |
| `@description` | `Short description` | Shown below the selector |
| `@arg` | `name\|default\|description` | Positional CLI argument (shown as input) |
| `@env` | `NAME\|default\|description` | Environment variable (shown as input) |
| `@step` | `id\|number\|title` | Explicit step (optional, see below) |

**Arguments** are passed positionally:

```bash
# @arg: lab-net|10.10.30.0/24|LAN to scan
# @arg: interface|eth0|Interface name

LAB_NET="${1:-10.10.30.0/24}"
INTERFACE="${2:-eth0}"
```

**Environment variables** are injected by Python when the script runs:

```bash
# @env: SIM_SPEED|1|Speed multiplier
SIM_SPEED="${SIM_SPEED:-1}"
```

---

### Step diagram — defining boxes

The dashboard creates one box per **step**. Steps are detected in two ways:

#### Option A — `banner` function (recommended for runbooks)

Use a `banner` helper that prints a title line the parser can read. This is the format used by the real team runbooks.

```bash
banner() {
  echo -e "${CYAN}═══════════════════════════════════════════════════════════════${RESET}"
  echo -e "${CYAN}  $1${RESET}"
  echo -e "${CYAN}═══════════════════════════════════════════════════════════════${RESET}"
}

banner "RUNBOOK 01 — RECONOCIMIENTO DE RED"   # → intro box
banner "Paso 0: Verificación de herramientas" # → Paso 0 box
banner "Paso 1: Verificación de conectividad básica (ping)"
banner "Paso 2: Descubrimiento de hosts en la LAN (arp-scan)"
banner "Resumen"                              # → summary box
```

**Title rules parsed from banner text:**

| Banner text | Box label | Box title |
|-------------|-----------|-----------|
| `RUNBOOK 01 — ...` | Step N | Full runbook title |
| `Paso 0: Verificación de herramientas` | Paso 0 | Verificación de herramientas |
| `Paso 1: Some title` | Paso 1 | Some title |
| `Resumen` | Step N | Resumen |

The Python parser scans the script file for `banner "..."` calls to **pre-render** all boxes before the script runs.

#### Option B — `[STEP]` log lines

For simpler scripts without banners:

```bash
step() { echo "[STEP] $*"; }

step "1/5 Validating configuration"
step "2/5 Building artifacts"
```

Or directly:

```bash
echo "[STEP] 1/5 Validating configuration"
```

#### Option C — Explicit `@step` annotations

Use when banner/step patterns are not possible:

```bash
# @step: paso-0|0|Verificación de herramientas
# @step: paso-1|1|Verificación de conectividad básica (ping)
# @step: resumen||Resumen
```

Format: `# @step: id|number|title` (number can be empty)

---

### Log output conventions

Logs inside each box come from everything printed **after** a step title until the next step title.

#### Recommended log helpers

```bash
info()    { echo -e "${BLUE}[i]${RESET} $*"; }      # Info  → blue in UI
success() { echo -e "${GREEN}[+]${RESET} $*"; }    # OK    → green in UI
# Also supported:
echo "[INFO] Something happened"
echo "[WARN] Warning message"
echo "[ERROR] Something failed"
echo "[STEP] Step label"   # starts a new step box
```

#### ANSI colors

ANSI escape codes (e.g. `\033[1;36m`) are supported. The UI strips them for display but preserves log level coloring based on markers like `[i]`, `[+]`, `[INFO]`, etc.

#### nmap / tool output

Raw tool output (nmap, arp-scan, etc.) is shown as neutral gray text. No special formatting required.

---

### Complete minimal template

Copy this as a starting point for a new compatible script:

```bash
#!/usr/bin/env bash
# @name: My Runbook
# @description: Short description shown in the dashboard
# @arg: target|staging|Target environment
# @env: DRY_RUN|false|Set to true to simulate without changes

set -euo pipefail

TARGET="${1:-staging}"
DRY_RUN="${DRY_RUN:-false}"

CYAN='\033[1;36m'
BLUE='\033[1;34m'
GREEN='\033[1;32m'
RESET='\033[0m'

banner() {
  echo -e "${CYAN}═══════════════════════════════════════════════════════════════${RESET}"
  echo -e "${CYAN}  $1${RESET}"
  echo -e "${CYAN}═══════════════════════════════════════════════════════════════${RESET}"
}

info()    { echo -e "${BLUE}[i]${RESET} $*"; }
success() { echo -e "${GREEN}[+]${RESET} $*"; }

banner "RUNBOOK — MY PROCESS"
info "Starting with target=${TARGET}"
echo ""

banner "Paso 0: Preparation"
info "Checking prerequisites..."
success "Ready"
echo ""

banner "Paso 1: Main work"
info "Running task..."
success "Task complete"
echo ""

banner "Resumen"
success "All done."
```

Save as `scripts/my_runbook.sh`, make it executable:

```bash
chmod +x scripts/my_runbook.sh
```

It will appear automatically in the dashboard script list.

---

## Migrating real team scripts

If your production runbook already uses the `banner` + `[i]` / `[+]` pattern (like the shared recon logs), it should work with **minimal or no changes**:

1. Copy the script into `scripts/`.
2. Add the `# @name`, `# @description`, `# @arg`, `# @env` header comments.
3. Confirm step titles use `banner "Paso N: Title"` format.
4. Run from the dashboard.

If your script uses a different step format, either:

- Add `# @step:` annotations for each expected box, or
- Add a thin wrapper that prints compatible banner lines before each section.

---

## API reference

| Endpoint | Method | Description |
|----------|--------|-------------|
| `/api/scripts` | GET | List scripts with metadata and expected steps |
| `/api/run` | POST | Run a script, stream logs via SSE |
| `/api/stop` | POST | Stop a running script by `run_id` |

### POST /api/run

```json
{
  "script": "scripts/01_recon.sh",
  "args": ["10.10.30.0/24", "eth0"],
  "env": {
    "SIM_SPEED": "2",
    "STEP_PAUSE": "1"
  }
}
```

Response: `text/event-stream` with JSON events:

| Event type | Description |
|------------|-------------|
| `start` | Script started (`command`, `run_id`, `cwd`) |
| `log` | One line of output (`line`, `stream`) |
| `done` | Script finished (`exit_code`, `status`) |
| `error` | Error or interruption |

---

## Dashboard features

| Feature | Description |
|---------|-------------|
| **Diagram view** | Horizontal step boxes, pre-mapped from script source |
| **Raw logs** | Full flat log output |
| **Full screen** | Expand diagram to full screen (icon next to view toggle) |
| **Click a box** | Open modal with full step logs |
| **Stop** | Cancel a running script |
| **Live status** | Boxes transition pending → active → complete |

---

## Troubleshooting

| Problem | Solution |
|---------|----------|
| Script not in dropdown | Ensure it is a `.sh` file inside the project directory |
| No step boxes | Add `banner "Paso N: ..."` calls or `# @step:` annotations |
| Boxes empty but logs in raw view | Step title line must match exactly (`Paso 1: Title` format) |
| `No module named uvicorn` | Activate venv or install: `pip install -r requirements.txt` |
| Frontend can't reach API | Ensure backend is running on port 8000 |
| Logs appear all at once | Script may buffer output; use `echo` line by line or `stdbuf -oL` |

---

## Example scripts included

| Script | Purpose |
|--------|---------|
| `scripts/01_recon.sh` | Full runbook simulation (recommended reference) |
| `scripts/deploy.sh` | Multi-step deploy using `[STEP]` markers |
| `scripts/data_sync.sh` | Batch pipeline with `[INFO]` / `[WARN]` logs |
| `scripts/health_check.sh` | HTTP health checks |
| `scripts/example.sh` | Minimal timed example |

Use `scripts/01_recon.sh` as the canonical example when writing new runbooks.
