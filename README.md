# Local LLM Stack

A private, local AI stack for document summarization, email editing, and Q&A with internet search. Provides a ChatGPT-like chat interface powered by open-weight models running entirely on your Mac — no cloud APIs, no data leaving your machine (except search queries).

## Table of Contents

- [Architecture](#architecture)
- [System Requirements](#system-requirements)
- [Quick Start](#quick-start-automated)
- [Manual Installation](#manual-installation-step-by-step)
- [Post-Install Configuration](#post-install-configuration)
- [Daily Usage](#daily-usage)
- [Brave Search (Optional)](#brave-search-optional-alternative)
- [Linux Notes](#linux-notes)
- [Troubleshooting](#troubleshooting)
- [Future Phases](#future-phases)

## Architecture

| Component | Role | Port |
|---|---|---|
| **Ollama** | Model server (LLM + embeddings) | `localhost:11434` |
| **Open WebUI** | Chat UI, document upload, RAG, web search | `localhost:3000` |
| **SearXNG** | Privacy-respecting meta-search engine | `localhost:8080` |

```
Browser (localhost:3000)
    │
    ▼
Open WebUI (Docker)
    ├──► Ollama (host) ── Qwen 3.6 + nomic-embed-text
    └──► SearXNG (Docker) ── Google, Bing, DuckDuckGo
```

Ollama runs natively via Homebrew. Open WebUI and SearXNG run as Docker containers managed by a single `docker-compose.yml`. All LLM inference is local; only search queries leave the machine (via SearXNG to upstream search engines).

## System Requirements

| Requirement | Minimum | Recommended |
|---|---|---|
| macOS | Apple Silicon (M1+) | M4 Pro / M5 Max |
| RAM | 32GB+ | 48GB+ |
| Disk | ~35GB free | ~50GB free |
| Docker Desktop | Installed and running | Latest version |
| Homebrew | Installed | Latest version |

### Memory Budget (48GB Mac with Q4 default)

| Component | Memory |
|---|---|
| Qwen 3.6-35B-A3B Q4 | ~20GB |
| nomic-embed-text | ~0.3GB |
| Open WebUI + SearXNG | ~1-2GB |
| macOS + other apps | ~5-8GB |
| **Total** | ~26-30GB |

Q4 is the default — it leaves plenty of headroom for other apps. If you want higher quality and have the memory to spare, see the model variants table below for Q6_K and Q8 options.

---

## Quick Start (Automated)

The fastest way to get everything running:

```bash
./install.sh
```

This script:
1. Checks that Homebrew, Docker, and Docker Compose are installed
2. Installs Ollama via Homebrew if not present
3. Pulls Qwen 3.6-35B-A3B Q4 (~24GB) and nomic-embed-text (~274MB)
4. Generates a unique SearXNG secret key
5. Starts the Docker containers (Open WebUI + SearXNG)
6. Verifies connectivity between all components

After it finishes, follow the "Post-Install Configuration" section below.

---

## Manual Installation (Step by Step)

### Step 1: Install Ollama

```bash
brew install ollama
brew services start ollama
```

Verify it's running:

```bash
curl -s http://localhost:11434/api/version
# Expected: {"version":"0.31.1"} (or similar)
```

**Linux alternative:**

```bash
curl -fsSL https://ollama.com/install.sh | sh
sudo systemctl start ollama
```

### Step 2: Pull Models

**Primary chat model:**

```bash
ollama pull qwen3.6:35b-a3b
```

This pulls the Q4 quantization (~24GB), which is the recommended default. It leaves plenty of memory headroom for Docker, macOS, and other apps.

**Higher quality variants** (optional — pull only if you have the RAM to spare):

| Variant | Tag | Size | RAM Needed | Quality |
|---|---|---|---|---|
| **Q4 (default)** | `qwen3.6:35b-a3b` | ~24GB | 32GB+ | Good |
| Q6_K | `qwen3.6:35b-a3b-q6_K` | ~28GB | 40GB+ | Very good |
| Q8 | `qwen3.6:35b-a3b-q8_0` | ~39GB | 52GB+ | Best |

Q8 needs more than 48GB in practice — the model alone is ~37GB but macOS, Docker, and KV cache push total memory pressure above 48GB, causing swap and slowdowns. Q6_K is a reasonable upgrade on 48GB if you close other apps.

**Embedding model** (required for document RAG):

```bash
ollama pull nomic-embed-text
```

Verify both are installed:

```bash
ollama list
```

**Smoke test the chat model:**

```bash
ollama run qwen3.6:35b-a3b "What is 2+2? Reply with just the number."
# Expected: 4
# Exit with /bye
```

**Smoke test the embedding model:**

```bash
curl -s http://localhost:11434/api/embed -d '{
  "model": "nomic-embed-text",
  "input": "This is a test sentence."
}' | python3 -c "import sys,json; d=json.load(sys.stdin); print(f'Embedding dimensions: {len(d[\"embeddings\"][0])}')"
# Expected: Embedding dimensions: 768
```

### Step 3: Configure SearXNG

A template is provided at `docker/searxng/settings.yml.template`. Generate the actual `settings.yml` with a unique secret key:

```bash
# macOS or Linux:
SECRET_KEY=$(openssl rand -hex 32)
sed "s/CHANGE_ME_TO_A_RANDOM_STRING/$SECRET_KEY/" docker/searxng/settings.yml.template > docker/searxng/settings.yml
```

The generated `settings.yml` is gitignored (it contains your secret key). Only the template is tracked.

**Critical configuration in the template:**

```yaml
search:
  formats:
    - html
    - json    # ← REQUIRED — without this, Open WebUI gets 403 errors
```

The `json` format must be enabled for Open WebUI to query SearXNG. This is already set in the template.

### Step 4: Start the Docker Stack

```bash
docker compose -f docker/docker-compose.yml up -d
```

Or use the convenience script:

```bash
./start.sh
```

Wait 30-60 seconds for Open WebUI to initialize its database on first launch.

Verify both containers are running:

```bash
docker compose -f docker/docker-compose.yml ps
```

Test SearXNG's JSON API:

```bash
curl -s "http://localhost:8080/search?q=test&format=json" | python3 -c \
  "import sys,json; d=json.load(sys.stdin); print(f'Results: {len(d.get(\"results\", []))}')"
# Expected: Results: N (where N > 0)
```

### Step 5: Verify Connectivity

Test that Open WebUI can reach Ollama (from inside the container):

```bash
docker exec open-webui curl -s http://host.docker.internal:11434/api/version
```

Test that Open WebUI can reach SearXNG (from inside the container):

```bash
docker exec open-webui curl -s "http://searxng:8080/search?q=test&format=json" | head -c 100
```

---

## Post-Install Configuration

These steps are done in the Open WebUI browser interface at `http://localhost:3000`.

### Create Your Admin Account

1. Open `http://localhost:3000` in your browser
2. You'll see a signup page — create an account with any email and password
3. **Important:** The first account created automatically becomes the admin
4. This is local-only — your credentials are stored on your machine, never sent anywhere

### Privacy Settings

1. **Admin Panel → Settings → General**
2. Toggle **Enable Community Sharing** to **OFF** — prevents publishing chats to openwebui.com
3. Toggle **Enable New Sign Ups** to **OFF** — prevents anyone on your network from creating an account (do this after creating your own account)
4. Click **Save**

Telemetry is already disabled via environment variables in `docker-compose.yml` (`ANONYMIZED_TELEMETRY=false`, `DO_NOT_TRACK=true`, `SCARF_NO_ANALYTICS=true`).

### Set the Default Model

1. Start a new chat
2. Click the model dropdown at the top
3. Select `qwen3.6:35b-a3b`
4. Send a test message to verify it works (first load may take 10-30 seconds)

### Configure the Embedding Model for RAG

1. Click your profile icon (bottom-left) → **Admin Panel**
2. Go to **Settings → Documents**
3. Set:
   - Embedding Model Engine: **Ollama**
   - Embedding Model: **nomic-embed-text**
4. Click **Save**

### Configure Web Search

Web search must be enabled manually in the admin UI — the Docker Compose environment variables alone are not sufficient.

1. **Admin Panel → Settings → Web Search**
2. Set the following:
   - **Web Search**: **ON**
   - **Web Search Engine**: **searxng** (select from dropdown)
   - **SearXNG Query URL**: `http://searxng:8080/search?q=<query>`
   - **Search Result Count**: `5`
   - **Concurrent Requests**: `1`
3. Click **Save**
4. Start a new chat
5. Click the **+** button next to the message input
6. Toggle **Web Search ON** for this session
7. Ask a question requiring current info: *"What is the latest version of Python?"*
8. You should see a web search indicator, and the response should include current information

### Create Model Presets (Optional)

You can create specialized model presets with custom system prompts.

**Email Assistant:**
1. Go to **Workspace → Models → + New Model**
2. Name: `Email Assistant`
3. Base Model: `qwen3.6:35b-a3b`
4. System Prompt:
   ```
   You are an email writing and editing assistant. When the user provides a
   draft email, suggest improvements for clarity, tone, and professionalism.
   When asked to write an email, ask for the key points, recipient, and
   desired tone before drafting. Keep emails concise. Match the formality
   level of the original when editing.
   ```
5. Save

**Document Summarizer:**
1. Create another model with name `Document Summarizer`
2. System Prompt:
   ```
   You are a document summarization assistant. When given a document or text,
   provide a clear, structured summary. Start with a one-paragraph overview,
   then list the key points. If the document contains action items, deadlines,
   or decisions, call those out separately. Ask clarifying questions if the
   user wants a specific focus area or summary length.
   ```

---

## Daily Usage

### Starting and Stopping

```bash
./start.sh    # Start Ollama + Open WebUI + SearXNG
./stop.sh     # Stop Open WebUI + SearXNG (Ollama stays running)
./status.sh   # Check status of all components
```

### Chat

Open `http://localhost:3000` in your browser. Select your model from the dropdown and start chatting.

### Document Summarization

1. Click the attachment button (📎 or +) in the chat input
2. Upload a PDF, .docx, .xlsx, .pptx, .csv, .txt, or .md file
3. Ask your question about the document

For short documents, Open WebUI injects the full content. For longer ones, it uses RAG (retrieves the most relevant chunks).

**Note:** Older `.doc` files may not work — convert to `.docx` or PDF first.

### Knowledge Bases (Persistent Document Collections)

1. **Workspace → Knowledge → + New Knowledge**
2. Give it a name (e.g., `tax-docs`) and upload your files
3. In any chat, type `#tax-docs` to reference the knowledge base:
   ```
   #tax-docs What was my 2024 adjusted gross income?
   ```

### Web Search

1. In any chat, click the **+** or integrations button
2. Toggle **Web Search ON**
3. Ask your question — results from Google, Bing, and DuckDuckGo are fetched via SearXNG and fed to the model as context

### Email Editing

Select the `Email Assistant` model preset, then paste your draft or describe what you need.

---

## Brave Search (Optional Alternative)

If SearXNG has issues with upstream engines blocking requests, you can configure Brave Search as an alternative.

1. Sign up at https://brave.com/search/api/ (free tier: ~1,000 requests/month)
2. Generate an API key
3. In Open WebUI: **Admin Panel → Settings → Web Search**
4. Change engine to `brave` (or `brave_llm_context` for pre-extracted passages)
5. Enter your API key
6. Save

To switch back to SearXNG, change the engine back in the same settings panel.

You can also add the API key to `docker/docker-compose.yml` for persistence:

```yaml
    environment:
      - BRAVE_SEARCH_API_KEY=your_api_key_here
```

---

## Linux Notes

The entire stack works on Linux with minor differences:

| Setting | macOS | Linux |
|---|---|---|
| Ollama install | `brew install ollama` | `curl -fsSL https://ollama.com/install.sh \| sh` |
| Ollama service | `brew services start ollama` | `sudo systemctl start ollama` |
| Docker host access | `host.docker.internal` (built-in) | `host.docker.internal` via `extra_hosts` (included in compose file) |
| sed in-place | `sed -i ''` | `sed -i` |

The `docker-compose.yml` includes `extra_hosts: host.docker.internal:host-gateway` which handles the Docker-to-host connectivity on both platforms.

---

## Troubleshooting

### Open WebUI shows no models

- Verify Ollama is running: `brew services list | grep ollama`
- Verify the API is reachable: `curl -s http://localhost:11434/api/version`
- Check from inside the container: `docker exec open-webui curl -s http://host.docker.internal:11434/api/version`
- Check Open WebUI logs: `docker compose -f docker/docker-compose.yml logs open-webui | grep -i ollama`

### Web search returns no results or errors

- Test SearXNG directly: `curl -s "http://localhost:8080/search?q=test&format=json" | head -c 200`
- If you get HTML instead of JSON: the `json` format isn't enabled in `docker/searxng/settings.yml`
- If you get 403 errors: same cause — ensure `formats: - html - json` is in the settings
- Check SearXNG logs: `docker compose -f docker/docker-compose.yml logs searxng`
- Some queries may fail if upstream engines (Google, Bing) block automated requests — this is expected occasionally

### Memory pressure / model loading slowly

- Check memory: `./status.sh` or Activity Monitor → Memory tab
- If you upgraded to Q6_K or Q8, drop back to Q4: select `qwen3.6:35b-a3b` in Open WebUI's model dropdown
- All quantization variants can coexist on disk — only the selected model is loaded into memory
- Reduce Docker Desktop memory: **Docker Desktop → Settings → Resources** — lower Memory to 4GB (default is often 8GB+). Open WebUI and SearXNG only need ~1-2GB.
- Close memory-intensive apps when using the full stack
- Ollama automatically unloads models after 5 minutes of inactivity

### Changing model unload timing

By default Ollama keeps models loaded for 5 minutes after the last request. To change:

```bash
# Unload immediately after each request (saves memory, slower next request):
launchctl setenv OLLAMA_KEEP_ALIVE 0
brew services restart ollama

# Keep loaded for 30 minutes:
launchctl setenv OLLAMA_KEEP_ALIVE 30m
brew services restart ollama
```

### Docker containers won't start

- Is Docker Desktop running? Check the menu bar icon
- Check logs: `docker compose -f docker/docker-compose.yml logs`
- Port conflict on 3000 or 8080? Check: `lsof -i :3000` / `lsof -i :8080`
- Reset: `docker compose -f docker/docker-compose.yml down && docker compose -f docker/docker-compose.yml up -d`

### Open WebUI data / factory reset

Open WebUI stores data in a Docker volume. To completely reset:

```bash
docker compose -f docker/docker-compose.yml down -v   # -v removes volumes
docker compose -f docker/docker-compose.yml up -d      # fresh start
```

**Warning:** This deletes all conversations, documents, knowledge bases, and user accounts.

---

## Future Phases

### Phase 2: Enhancements (no custom code)

- Pull a smaller/faster model (e.g., `ollama pull qwen3:8b`) for quick tasks
- Upgrade embedding model to `bge-m3` for multilingual or hybrid search
- Configure Tika or Docling content extraction in Open WebUI for better PDF handling

### Phase 3: Coding Assistance (experimental)

Test local models as coding assistants — side-by-side comparison with Claude:

| Tool | Setup |
|---|---|
| **Cline** (VS Code) | API Provider: "OpenAI Compatible", Base URL: `http://localhost:11434/v1` |
| **Aider** (terminal) | `aider --model ollama/qwen3.6:35b-a3b` |
| **Claude Code** | `ANTHROPIC_BASE_URL=http://localhost:8000 ANTHROPIC_API_KEY=anything claude` (requires oMLX) |

### Phase 4: Custom Code (if needed)

- Automatic SearXNG → Brave search fallback with quality-based routing
- Custom RAG pipeline with reranking
- Ephemeral vs persistent vector store for internet search results
