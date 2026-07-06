# Local LLM Stack — Phase 1 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Install and configure a fully local AI stack (Ollama + Open WebUI + SearXNG) on a MacBook Pro M4 Pro (48GB) for private document summarization, email editing, and Q&A with internet search — using only existing tools, no custom code.

**Architecture:** Ollama runs natively via Homebrew as the model server. Open WebUI and SearXNG run as Docker containers managed by a single docker-compose.yml. Open WebUI connects to Ollama on the host via `host.docker.internal:11434` and to SearXNG via Docker internal networking.

**Tech Stack:** Ollama, Open WebUI, SearXNG, Docker Compose, Qwen 3.6-35B-A3B (Q8), nomic-embed-text

## Global Constraints

- macOS (Apple Silicon M4 Pro, 48GB) is the primary target
- Linux compatibility notes included where configuration differs
- No custom code — configuration and documentation only
- All LLM inference stays local; only search queries leave the machine
- The deliverable for each task is working infrastructure plus documentation

---

### Task 1: Install and Verify Ollama

Ollama is already installed (`ollama 0.31.1`). This task verifies it's running correctly as a service and pulls the required models.

**Files:**
- Create: `docs/install-guide.md` (start the installation guide — append to it in each task)

- [ ] **Step 0: Initialize the git repository**

This directory is not yet a git repo. Initialize it and create a `.gitignore`:

```bash
cd /Users/anfredet/go/src/github.com/local-llm
git init
```

Create `.gitignore`:

```
# macOS
.DS_Store

# PDF reference files (large, not source)
*.pdf

# Docker volumes (managed by Docker, not git)
docker/searxng/uwsgi.ini
```

```bash
git add .gitignore
git commit -m "chore: initialize repository with .gitignore"
```

- [ ] **Step 1: Verify Ollama is running as a service**

```bash
brew services list | grep ollama
```

Expected: `ollama started`. If not started:

```bash
brew services start ollama
```

Verify the API is reachable:

```bash
curl -s http://localhost:11434/api/version
```

Expected: JSON response with version info, e.g. `{"version":"0.31.1"}`

- [ ] **Step 2: Pull the primary chat model**

```bash
ollama pull qwen3.6:35b-a3b-q8_0
```

This downloads ~39GB. Verify it's available:

```bash
ollama list | grep qwen3.6
```

Expected: a line showing `qwen3.6:35b-a3b-q8_0` with size ~39GB.

- [ ] **Step 3: Pull the embedding model**

```bash
ollama pull nomic-embed-text
```

Verify:

```bash
ollama list | grep nomic
```

Expected: `nomic-embed-text` with size ~274MB.

- [ ] **Step 4: Quick smoke test of the chat model**

```bash
ollama run qwen3.6:35b-a3b-q8_0 "What is 2+2? Reply with just the number."
```

Expected: `4` (or similar short response). This confirms the model loads and generates. Exit with `/bye`.

Check memory usage while the model is loaded:

```bash
# In another terminal
vm_stat | head -5
# Or use Activity Monitor → Memory tab — expect ~37-40GB memory pressure
```

- [ ] **Step 5: Quick smoke test of the embedding model**

```bash
curl -s http://localhost:11434/api/embed -d '{
  "model": "nomic-embed-text",
  "input": "This is a test sentence."
}' | python3 -c "import sys,json; d=json.load(sys.stdin); print(f'Embedding dimensions: {len(d[\"embeddings\"][0])}')"
```

Expected: `Embedding dimensions: 768`

- [ ] **Step 6: Document the installation in install-guide.md**

Create `docs/install-guide.md` with the Ollama installation section, including:
- Prerequisites (Homebrew, macOS with Apple Silicon)
- Install command
- Model pull commands with expected sizes
- Verification steps
- Linux alternative: `curl -fsSL https://ollama.com/install.sh | sh` instead of Homebrew
- Note about Q6_K fallback: `ollama pull qwen3.6:35b-a3b-q6_K` if memory is tight

- [ ] **Step 7: Commit**

```bash
git add docs/install-guide.md
git commit -m "docs: add Ollama installation guide with model setup"
```

---

### Task 2: Set Up SearXNG with Docker

Deploy SearXNG as a Docker container with JSON output enabled for Open WebUI integration.

**Files:**
- Create: `docker/docker-compose.yml`
- Create: `docker/searxng/settings.yml`
- Create: `docker/searxng/limiter.toml`
- Modify: `docs/install-guide.md` (append SearXNG section)

- [ ] **Step 1: Create the project Docker directory structure**

```bash
mkdir -p docker/searxng
```

- [ ] **Step 2: Create the SearXNG settings.yml**

Create `docker/searxng/settings.yml`:

```yaml
use_default_settings: true

server:
  secret_key: "CHANGE_ME_TO_A_RANDOM_STRING"
  limiter: false
  image_proxy: true
  port: 8080
  bind_address: "0.0.0.0"

ui:
  static_use_hash: true

search:
  safe_search: 0
  autocomplete: "duckduckgo"
  formats:
    - html
    - json

engines:
  - name: google
    engine: google
    shortcut: g
    disabled: false

  - name: bing
    engine: bing
    shortcut: b
    disabled: false

  - name: duckduckgo
    engine: duckduckgo
    shortcut: ddg
    disabled: false

  - name: wikipedia
    engine: wikipedia
    shortcut: wp
    disabled: false
```

The critical setting is `formats: - html - json`. Without `json` in the formats list, Open WebUI will get 403 errors when querying SearXNG.

- [ ] **Step 3: Create the limiter.toml**

Create `docker/searxng/limiter.toml` to disable rate limiting for this private instance:

```toml
[botdetection.ip_limit]
# Disable rate limiting — this is a private instance
link_token = false
```

- [ ] **Step 4: Generate a real secret key**

```bash
SECRET_KEY=$(openssl rand -hex 32)
sed -i '' "s/CHANGE_ME_TO_A_RANDOM_STRING/$SECRET_KEY/" docker/searxng/settings.yml
echo "Secret key set to: $SECRET_KEY"
```

On Linux, use `sed -i` (without `''`).

- [ ] **Step 5: Create the docker-compose.yml with SearXNG only (Open WebUI added in Task 3)**

Create `docker/docker-compose.yml`:

```yaml
services:
  searxng:
    image: searxng/searxng:latest
    container_name: searxng
    ports:
      - "8080:8080"
    volumes:
      - ./searxng/settings.yml:/etc/searxng/settings.yml:ro
      - ./searxng/limiter.toml:/etc/searxng/limiter.toml:ro
    environment:
      - SEARXNG_BASE_URL=http://localhost:8080/
    restart: unless-stopped
    networks:
      - local-llm

networks:
  local-llm:
    driver: bridge
```

Note: we are NOT using `cap_drop: - ALL` to avoid the uwsgi.ini creation issue on first run. For a private local instance this is acceptable.

- [ ] **Step 6: Start SearXNG and verify**

```bash
cd docker && docker compose up -d searxng
```

Wait a few seconds, then verify SearXNG is running:

```bash
docker compose logs searxng | tail -5
```

Expected: logs showing SearXNG started successfully.

Test the HTML interface:

```bash
curl -s -o /dev/null -w "%{http_code}" "http://localhost:8080/"
```

Expected: `200`

Test the JSON API (this is what Open WebUI will use):

```bash
curl -s "http://localhost:8080/search?q=test&format=json" | python3 -c "import sys,json; d=json.load(sys.stdin); print(f'Results: {len(d.get(\"results\", []))}')"
```

Expected: `Results: N` where N > 0. If you get a 403 or HTML back, the JSON format is not enabled — recheck `settings.yml`.

- [ ] **Step 7: Update install-guide.md with SearXNG section**

Append to `docs/install-guide.md`:
- Docker directory structure
- SearXNG settings.yml explanation (especially the JSON format requirement)
- Secret key generation
- Docker Compose startup command
- Verification steps
- Troubleshooting: 403 errors mean JSON format not enabled

- [ ] **Step 8: Commit**

```bash
git add docker/ docs/install-guide.md
git commit -m "docs: add SearXNG Docker setup with JSON output for Open WebUI"
```

---

### Task 3: Add Open WebUI to Docker Compose

Add Open WebUI to the existing docker-compose.yml, connected to both Ollama (on host) and SearXNG (in Docker network).

**Files:**
- Modify: `docker/docker-compose.yml` (add open-webui service)
- Modify: `docs/install-guide.md` (append Open WebUI section)

- [ ] **Step 1: Update docker-compose.yml to add Open WebUI**

Replace the contents of `docker/docker-compose.yml` with:

```yaml
services:
  searxng:
    image: searxng/searxng:latest
    container_name: searxng
    ports:
      - "8080:8080"
    volumes:
      - ./searxng/settings.yml:/etc/searxng/settings.yml:ro
      - ./searxng/limiter.toml:/etc/searxng/limiter.toml:ro
    environment:
      - SEARXNG_BASE_URL=http://localhost:8080/
    restart: unless-stopped
    networks:
      - local-llm

  open-webui:
    image: ghcr.io/open-webui/open-webui:main
    container_name: open-webui
    ports:
      - "3000:8080"
    volumes:
      - open-webui-data:/app/backend/data
    environment:
      - OLLAMA_BASE_URL=http://host.docker.internal:11434
      - ENABLE_RAG_WEB_SEARCH=True
      - RAG_WEB_SEARCH_ENGINE=searxng
      - SEARXNG_QUERY_URL=http://searxng:8080/search?q=<query>
      - RAG_WEB_SEARCH_RESULT_COUNT=5
      - RAG_WEB_SEARCH_CONCURRENT_REQUESTS=1
    extra_hosts:
      - "host.docker.internal:host-gateway"
    depends_on:
      - searxng
    restart: unless-stopped
    networks:
      - local-llm

volumes:
  open-webui-data:

networks:
  local-llm:
    driver: bridge
```

Key configuration notes:
- `host.docker.internal:host-gateway` in `extra_hosts` lets the container reach Ollama on the host (on Linux, `host-gateway` resolves to the host IP; on Mac, `host.docker.internal` is built-in but the extra_hosts entry ensures compatibility)
- `SEARXNG_QUERY_URL` uses the Docker service name `searxng`, not `localhost`
- `RAG_WEB_SEARCH_CONCURRENT_REQUESTS=1` avoids overwhelming SearXNG
- Port `3000:8080` maps Open WebUI's internal port 8080 to host port 3000

- [ ] **Step 2: Start the full stack**

```bash
cd docker && docker compose up -d
```

Wait 30-60 seconds for Open WebUI to initialize its database on first start.

Check both containers are running:

```bash
docker compose ps
```

Expected: both `searxng` and `open-webui` showing `Up`.

Check Open WebUI logs for successful startup:

```bash
docker compose logs open-webui | tail -10
```

Look for a line indicating the server is ready (e.g., `Uvicorn running on http://0.0.0.0:8080`).

- [ ] **Step 3: Verify Open WebUI is accessible**

```bash
curl -s -o /dev/null -w "%{http_code}" "http://localhost:3000/"
```

Expected: `200` (or `302` redirect to signup page on first visit).

Open `http://localhost:3000` in a browser. You should see the Open WebUI signup page.

- [ ] **Step 4: Create your admin account**

Open `http://localhost:3000` in a browser. Create the first user account — this account automatically becomes the admin. Use a memorable email and password (this is local-only, not sent anywhere).

**Important:** Do this immediately — the first account created gets admin privileges.

- [ ] **Step 5: Verify Ollama connection**

After logging in, Open WebUI should automatically detect Ollama and list the available models. Click the model dropdown at the top of the chat — you should see:
- `qwen3.6:35b-a3b-q8_0`
- `nomic-embed-text`
- Any other models you have in Ollama (qwen2.5:7b, llama3.1:8b, etc.)

If no models appear:
1. Check that Ollama is running: `brew services list | grep ollama`
2. Check the Open WebUI logs: `docker compose logs open-webui | grep -i ollama`
3. Verify the connection from inside the container: `docker exec open-webui curl -s http://host.docker.internal:11434/api/version`

- [ ] **Step 6: Send a test message**

Select `qwen3.6:35b-a3b-q8_0` from the model dropdown and send a test message:

> Hello! What model are you?

The model should respond (first response may take 10-30 seconds as the model loads into memory). Verify the response is coherent and mentions Qwen.

- [ ] **Step 7: Update install-guide.md with Open WebUI section**

Append to `docs/install-guide.md`:
- Docker Compose configuration explanation
- Environment variable descriptions
- First-start instructions (admin account creation)
- Ollama connection verification
- Linux note: `extra_hosts` with `host-gateway` handles the `host.docker.internal` resolution
- Troubleshooting: model list empty, connection refused

- [ ] **Step 8: Commit**

```bash
git add docker/docker-compose.yml docs/install-guide.md
git commit -m "docs: add Open WebUI to Docker Compose with Ollama and SearXNG integration"
```

---

### Task 4: Configure Web Search (SearXNG) in Open WebUI

Verify and configure the web search integration between Open WebUI and SearXNG. The environment variables in docker-compose.yml handle most of the config, but we need to verify it works end-to-end and configure it in the admin UI.

**Files:**
- Modify: `docs/install-guide.md` (append web search configuration section)

- [ ] **Step 1: Verify web search is enabled in admin settings**

1. Open `http://localhost:3000` and log in
2. Click your profile icon (bottom-left) → Admin Panel → Settings → Web Search
3. Verify:
   - "Enable Web Search" is toggled ON
   - Search engine is set to "SearXNG" (or "searxng")
   - The query URL shows `http://searxng:8080/search?q=<query>`
4. If any of these are wrong, correct them and click Save

- [ ] **Step 2: Test web search in a chat**

1. Start a new chat with `qwen3.6:35b-a3b-q8_0`
2. Click the "+" icon or integrations button next to the message input
3. Toggle "Web Search" ON for this chat session
4. Send a message that requires current information:

> What is the current weather in New York City?

5. You should see an indicator that web search is being performed
6. The response should include information sourced from web results, possibly with citations

If web search fails:
- Check SearXNG is responding: `curl -s "http://localhost:8080/search?q=weather&format=json" | head -c 200`
- Check Open WebUI can reach SearXNG: `docker exec open-webui curl -s "http://searxng:8080/search?q=test&format=json" | head -c 200`
- Check Open WebUI logs for errors: `docker compose logs open-webui | grep -i search | tail -10`

- [ ] **Step 3: Test with a few different query types**

Try several queries with web search enabled to confirm reliability:

1. A factual/current query: "What are the latest Python releases in 2026?"
2. A technical query: "How to configure Docker networking on macOS?"
3. A news query: "Latest Apple news today"

Verify each returns web-augmented responses. Some queries may fail if SearXNG's upstream engines block the request — this is expected occasionally. If most queries fail, check the SearXNG logs: `docker compose logs searxng | tail -20`

- [ ] **Step 4: Update install-guide.md with web search section**

Append to `docs/install-guide.md`:
- How to verify web search configuration in admin UI
- How to enable web search per chat session
- Expected behavior and limitations (upstream engine blocking, rate limits)
- Troubleshooting steps

- [ ] **Step 5: Commit**

```bash
git add docs/install-guide.md
git commit -m "docs: add web search configuration and verification guide"
```

---

### Task 5: Configure RAG and Document Upload in Open WebUI

Configure the embedding model and test document upload, knowledge base creation, and RAG retrieval.

**Files:**
- Modify: `docs/install-guide.md` (append RAG and document section)

- [ ] **Step 1: Configure the embedding model in admin settings**

1. Open `http://localhost:3000` → Admin Panel → Settings → Documents
2. Set the embedding model to `nomic-embed-text`
   - If there's an "Embedding Model Engine" setting, set it to "Ollama"
   - Set the embedding model name to `nomic-embed-text`
3. If there's a context length / `num_ctx` setting for embeddings, set it to `8192`
4. Click Save

- [ ] **Step 2: Test document upload in a chat**

1. Start a new chat with `qwen3.6:35b-a3b-q8_0`
2. Click the attachment/upload button (paperclip icon or "+" button)
3. Upload a small test PDF (any PDF you have — even the `local-llm-example.pdf` in this repo)
4. Wait for processing (you should see a progress indicator as it chunks and embeds)
5. Ask a question about the document:

> Summarize the main points of this document.

6. Verify the response references content from the uploaded PDF

- [ ] **Step 3: Test with different file types**

Upload and test with at least one of each type you plan to use:

1. A `.txt` or `.md` file — should process instantly
2. A `.docx` file — if you have one available
3. A `.pdf` file — already tested above

For each, ask a specific question about the content to verify RAG is retrieving relevant chunks.

- [ ] **Step 4: Create a Knowledge Base**

1. In the sidebar, click Workspace → Knowledge
2. Click "+ New Knowledge"
3. Name it `test-knowledge` with description "Test knowledge base"
4. Upload 2-3 small documents to it
5. In a new chat, type `#test-knowledge` and then ask a question:

> #test-knowledge What topics are covered in these documents?

6. Verify the response references content from the knowledge base documents

- [ ] **Step 5: Test Full Context mode**

1. Start a new chat
2. Upload a short document (under ~5 pages)
3. Before sending a question, check if there's a toggle or option for "Full Context" mode (vs RAG mode)
4. If available, enable it and ask a detailed question
5. Compare the response quality vs the RAG mode response for the same question

- [ ] **Step 6: Update install-guide.md with RAG section**

Append to `docs/install-guide.md`:
- Embedding model configuration steps
- Document upload workflow
- Knowledge base creation and usage (`#` syntax)
- Supported file types and limitations (.doc issues)
- Full context vs RAG mode explanation
- Troubleshooting: document processing failures, embedding model not found

- [ ] **Step 7: Commit**

```bash
git add docs/install-guide.md
git commit -m "docs: add RAG configuration, document upload, and knowledge base guide"
```

---

### Task 6: Create Model Presets and Test Use Cases

Create model presets for the primary use cases (email editing, summarization) and do end-to-end testing of each use case.

**Files:**
- Modify: `docs/install-guide.md` (append model presets and usage section)

- [ ] **Step 1: Create an Email Assistant model preset**

1. In Open WebUI, go to Workspace → Models
2. Click "+ New Model"
3. Configure:
   - Name: `Email Assistant`
   - Base Model: `qwen3.6:35b-a3b-q8_0`
   - System Prompt:

```
You are an email writing and editing assistant. When the user provides a draft email, suggest improvements for clarity, tone, and professionalism. When asked to write an email, ask for the key points, recipient, and desired tone before drafting. Keep emails concise. Match the formality level of the original when editing.
```

4. Save the model preset

- [ ] **Step 2: Create a Document Summarizer model preset**

1. Create another model preset:
   - Name: `Document Summarizer`
   - Base Model: `qwen3.6:35b-a3b-q8_0`
   - System Prompt:

```
You are a document summarization assistant. When given a document or text, provide a clear, structured summary. Start with a one-paragraph overview, then list the key points. If the document contains action items, deadlines, or decisions, call those out separately. Ask clarifying questions if the user wants a specific focus area or summary length.
```

2. Save the model preset

- [ ] **Step 3: Test the Email Assistant**

1. Start a new chat and select `Email Assistant` from the model dropdown
2. Test editing:

> Please improve this email:
>
> Hi John, I wanted to check if you got the report I sent. Let me know if you need anything else. Also we should probably schedule a meeting to discuss the Q3 results sometime next week. Thanks

3. Verify the response provides improved wording while maintaining the original intent
4. Test writing:

> Write an email to my team announcing that our project deadline has been extended by two weeks. Tone should be professional but positive.

5. Verify the response asks for or addresses key details and produces a reasonable draft

- [ ] **Step 4: Test the Document Summarizer**

1. Start a new chat and select `Document Summarizer`
2. Upload the `local-llm-example.pdf` from this repo
3. Ask:

> Summarize this document. Focus on the practical setup steps.

4. Verify the summary captures the key sections of the article

- [ ] **Step 5: Test Q&A with web search**

1. Start a new chat with `qwen3.6:35b-a3b-q8_0` (base model)
2. Enable web search
3. Ask several questions requiring current information:

> What are the latest features in Docker Compose v5?

> Compare the M4 Pro and M5 Max chips for AI workloads.

4. Verify responses include web-sourced information with reasonable accuracy

- [ ] **Step 6: Update install-guide.md with usage section**

Append to `docs/install-guide.md`:
- How to create model presets with system prompts
- Example presets (email assistant, document summarizer)
- Per-use-case workflows
- Tips: enabling web search per session, using `#` for knowledge bases
- Daily workflow recommendations

- [ ] **Step 7: Commit**

```bash
git add docs/install-guide.md
git commit -m "docs: add model presets and end-to-end usage guide"
```

---

### Task 7: Startup/Shutdown Scripts and Final Documentation

Create convenience scripts for starting and stopping the full stack, and finalize the documentation.

**Files:**
- Create: `start.sh`
- Create: `stop.sh`
- Create: `status.sh`
- Modify: `docs/install-guide.md` (finalize with startup/shutdown and troubleshooting)

- [ ] **Step 1: Create start.sh**

Create `start.sh` in the project root:

```bash
#!/bin/bash
set -e

echo "Starting local LLM stack..."

# Start Ollama if not already running
if ! brew services list | grep -q "ollama.*started"; then
    echo "Starting Ollama..."
    brew services start ollama
    sleep 2
else
    echo "Ollama is already running."
fi

# Verify Ollama API is reachable
echo "Checking Ollama API..."
if curl -s --max-time 5 http://localhost:11434/api/version > /dev/null 2>&1; then
    echo "Ollama API is ready."
else
    echo "ERROR: Ollama API not reachable at localhost:11434"
    exit 1
fi

# Start Docker containers
echo "Starting Open WebUI and SearXNG..."
docker compose -f "$(dirname "$0")/docker/docker-compose.yml" up -d

echo ""
echo "Stack is starting up. Open WebUI may take 30-60 seconds on first launch."
echo ""
echo "  Open WebUI:  http://localhost:3000"
echo "  SearXNG:     http://localhost:8080"
echo "  Ollama API:  http://localhost:11434"
```

```bash
chmod +x start.sh
```

- [ ] **Step 2: Create stop.sh**

Create `stop.sh` in the project root:

```bash
#!/bin/bash
set -e

echo "Stopping local LLM stack..."

# Stop Docker containers
echo "Stopping Open WebUI and SearXNG..."
docker compose -f "$(dirname "$0")/docker/docker-compose.yml" down

# Optionally stop Ollama (commented out — Ollama is lightweight when idle)
# echo "Stopping Ollama..."
# brew services stop ollama

echo "Stack stopped. (Ollama is still running — it unloads models after 5 min of inactivity.)"
echo "To also stop Ollama: brew services stop ollama"
```

```bash
chmod +x stop.sh
```

- [ ] **Step 3: Create status.sh**

Create `status.sh` in the project root:

```bash
#!/bin/bash

echo "=== Local LLM Stack Status ==="
echo ""

# Ollama
echo "--- Ollama ---"
if brew services list 2>/dev/null | grep -q "ollama.*started"; then
    echo "Service: running"
    VERSION=$(curl -s --max-time 2 http://localhost:11434/api/version 2>/dev/null | python3 -c "import sys,json; print(json.load(sys.stdin).get('version','unknown'))" 2>/dev/null || echo "not responding")
    echo "API: $VERSION"
    echo "Models:"
    ollama list 2>/dev/null | grep -v "^NAME" || echo "  (none)"
else
    echo "Service: stopped"
fi

echo ""

# Docker containers
echo "--- Docker Containers ---"
docker compose -f "$(dirname "$0")/docker/docker-compose.yml" ps 2>/dev/null || echo "Docker Compose not available or containers not created"

echo ""

# Memory
echo "--- Memory ---"
memory_used=$(vm_stat | awk '/Pages active/ {print $3}' | tr -d '.')
page_size=$(vm_stat | head -1 | grep -o '[0-9]*')
if [ -n "$memory_used" ] && [ -n "$page_size" ]; then
    used_gb=$(echo "scale=1; $memory_used * $page_size / 1073741824" | bc 2>/dev/null || echo "unknown")
    echo "Active memory: ${used_gb} GB"
fi
echo "Total: 48 GB"
```

```bash
chmod +x status.sh
```

- [ ] **Step 4: Test the scripts**

```bash
./status.sh
```

Verify it shows Ollama status, Docker container status, and memory info.

```bash
./stop.sh
./start.sh
./status.sh
```

Verify the stack stops and restarts cleanly. Open `http://localhost:3000` to confirm Open WebUI is accessible after restart.

- [ ] **Step 5: Finalize install-guide.md**

Append final sections to `docs/install-guide.md`:
- Startup/shutdown scripts usage
- Complete troubleshooting section covering:
  - Ollama not starting / API not reachable
  - Docker containers failing to start
  - Open WebUI can't connect to Ollama
  - SearXNG returning 403 errors (JSON format)
  - Web search not returning results (upstream blocking)
  - Model not loading (memory pressure)
  - Dropping to Q6_K for memory relief
- Memory management tips:
  - `OLLAMA_KEEP_ALIVE` to control model unload timing
  - Close memory-intensive apps when running the full stack
  - Monitor with Activity Monitor
- Linux-specific notes compiled in one section:
  - Ollama install via curl script
  - `host.docker.internal` resolution via `extra_hosts`
  - `sed -i` without `''` flag
- Quick reference card with all URLs and commands

- [ ] **Step 6: Create CLAUDE.md for the project**

Create `CLAUDE.md` in the project root with:
- Project description
- Key commands (start.sh, stop.sh, status.sh)
- Architecture overview
- File structure
- Links to documentation

- [ ] **Step 7: Commit**

```bash
git add start.sh stop.sh status.sh docs/install-guide.md CLAUDE.md
git commit -m "docs: add startup scripts, troubleshooting guide, and CLAUDE.md"
```

---

### Task 8: Optional — Configure Brave Search as Alternative Engine

This task is optional but recommended. Set up Brave Search API as an alternative to SearXNG for when upstream engines block SearXNG requests.

**Files:**
- Modify: `docs/install-guide.md` (append Brave Search section)

- [ ] **Step 1: Sign up for Brave Search API**

1. Go to `https://brave.com/search/api/` in a browser
2. Create a free account
3. Generate an API key
4. Note the free tier limits: ~1,000 requests/month with $5 credit at $5/1,000 requests

- [ ] **Step 2: Configure Brave Search in Open WebUI**

Option A — via admin UI:
1. Open `http://localhost:3000` → Admin Panel → Settings → Web Search
2. Change the search engine to "brave" (or "brave_llm_context" for the LLM Context API)
3. Enter your Brave Search API key
4. Save

Option B — via docker-compose environment variables (for persistence across container recreations):

Add to the `open-webui` service environment in `docker/docker-compose.yml`:

```yaml
      - BRAVE_SEARCH_API_KEY=your_api_key_here
```

Note: `RAG_WEB_SEARCH_ENGINE` should remain `searxng` as the default. Switch to `brave` in the admin UI only when SearXNG is having issues.

- [ ] **Step 3: Test Brave Search**

1. In Admin Panel → Settings → Web Search, temporarily switch to `brave`
2. Start a new chat with web search enabled
3. Ask a current-events question
4. Verify results come back
5. Switch back to `searxng` as the default

- [ ] **Step 4: Update install-guide.md**

Append to `docs/install-guide.md`:
- Brave Search API signup instructions
- Configuration in Open WebUI (UI and docker-compose methods)
- When to switch: SearXNG returning errors, need for more reliable results
- Free tier limits and pricing
- `brave_llm_context` engine option for pre-extracted passages

- [ ] **Step 5: Commit**

```bash
git add docs/install-guide.md docker/docker-compose.yml
git commit -m "docs: add Brave Search as alternative web search engine"
```
