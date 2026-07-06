#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
COMPOSE_FILE="$SCRIPT_DIR/docker/docker-compose.yml"
SEARXNG_TEMPLATE="$SCRIPT_DIR/docker/searxng/settings.yml.template"
SEARXNG_SETTINGS="$SCRIPT_DIR/docker/searxng/settings.yml"

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

ok()   { echo -e "  ${GREEN}✓${NC} $1"; }
warn() { echo -e "  ${YELLOW}!${NC} $1"; }
fail() { echo -e "  ${RED}✗${NC} $1"; }

echo "============================================"
echo " Local LLM Stack Installer"
echo " Ollama + Open WebUI + SearXNG"
echo "============================================"
echo ""

# ── Step 1: Check prerequisites ──────────────────────────────────────────

echo "Step 1: Checking prerequisites..."

# Homebrew
if command -v brew &>/dev/null; then
    ok "Homebrew is installed ($(brew --version | head -1))"
else
    fail "Homebrew is not installed"
    echo "    Install it from https://brew.sh"
    exit 1
fi

# Docker
if command -v docker &>/dev/null; then
    ok "Docker is installed ($(docker --version))"
else
    fail "Docker is not installed"
    echo "    Install Docker Desktop from https://www.docker.com/products/docker-desktop/"
    exit 1
fi

# Docker running?
if docker info &>/dev/null; then
    ok "Docker daemon is running"
else
    fail "Docker daemon is not running"
    echo "    Start Docker Desktop and try again"
    exit 1
fi

# Docker Compose
if docker compose version &>/dev/null; then
    ok "Docker Compose is available ($(docker compose version --short))"
else
    fail "Docker Compose is not available"
    echo "    Docker Desktop should include it — update Docker Desktop"
    exit 1
fi

echo ""

# ── Step 2: Install Ollama ───────────────────────────────────────────────

echo "Step 2: Ollama..."

if command -v ollama &>/dev/null; then
    ok "Ollama is installed ($(ollama --version))"
else
    warn "Ollama is not installed — installing via Homebrew..."
    brew install ollama
    ok "Ollama installed"
fi

# Start Ollama service
if brew services list | grep -q "ollama.*started"; then
    ok "Ollama service is running"
else
    warn "Starting Ollama service..."
    brew services start ollama
    sleep 3
    if brew services list | grep -q "ollama.*started"; then
        ok "Ollama service started"
    else
        fail "Failed to start Ollama service"
        exit 1
    fi
fi

# Verify API
if curl -s --max-time 5 http://localhost:11434/api/version &>/dev/null; then
    ok "Ollama API is reachable at localhost:11434"
else
    fail "Ollama API is not reachable — check 'brew services list'"
    exit 1
fi

echo ""

# ── Step 3: Pull models ─────────────────────────────────────────────────

echo "Step 3: Pulling models..."

# Primary chat model (Q4 default — good balance of quality and memory)
# For higher quality, manually pull qwen3.6:35b-a3b-q6_K (~28GB) or qwen3.6:35b-a3b-q8_0 (~39GB)
if ollama list 2>/dev/null | grep -q "qwen3.6:35b-a3b"; then
    ok "Qwen 3.6 35B-A3B is already downloaded"
else
    warn "Pulling Qwen 3.6 35B-A3B Q4 (~24GB) — this will take a while..."
    echo "    You can monitor progress below:"
    echo ""
    ollama pull qwen3.6:35b-a3b
    echo ""
    ok "Qwen 3.6 35B-A3B Q4 downloaded"
fi

# Embedding model
if ollama list 2>/dev/null | grep -q "nomic-embed-text"; then
    ok "nomic-embed-text is already downloaded"
else
    warn "Pulling nomic-embed-text (~274MB)..."
    ollama pull nomic-embed-text
    ok "nomic-embed-text downloaded"
fi

echo ""

# ── Step 4: Generate SearXNG secret key ──────────────────────────────────

echo "Step 4: Configuring SearXNG..."

if [ -f "$SEARXNG_SETTINGS" ] && ! grep -q "CHANGE_ME_TO_A_RANDOM_STRING" "$SEARXNG_SETTINGS"; then
    ok "SearXNG settings.yml already exists with a secret key"
else
    if [ ! -f "$SEARXNG_TEMPLATE" ]; then
        fail "Template not found: $SEARXNG_TEMPLATE"
        exit 1
    fi
    SECRET_KEY=$(openssl rand -hex 32)
    if [[ "$OSTYPE" == "darwin"* ]]; then
        sed "s/CHANGE_ME_TO_A_RANDOM_STRING/$SECRET_KEY/" "$SEARXNG_TEMPLATE" > "$SEARXNG_SETTINGS"
    else
        sed "s/CHANGE_ME_TO_A_RANDOM_STRING/$SECRET_KEY/" "$SEARXNG_TEMPLATE" > "$SEARXNG_SETTINGS"
    fi
    ok "Generated settings.yml from template with new secret key"
fi

echo ""

# ── Step 5: Start Docker stack ───────────────────────────────────────────

echo "Step 5: Starting Docker containers..."

docker compose -f "$COMPOSE_FILE" up -d

# Wait for Open WebUI to initialize
echo "    Waiting for Open WebUI to initialize (this takes 30-60 seconds on first run)..."
ATTEMPTS=0
MAX_ATTEMPTS=60
while [ $ATTEMPTS -lt $MAX_ATTEMPTS ]; do
    if curl -s --max-time 2 -o /dev/null -w "%{http_code}" http://localhost:3000/ 2>/dev/null | grep -qE "200|302"; then
        break
    fi
    sleep 2
    ATTEMPTS=$((ATTEMPTS + 1))
done

if [ $ATTEMPTS -lt $MAX_ATTEMPTS ]; then
    ok "Open WebUI is ready"
else
    warn "Open WebUI is still starting — check 'docker compose -f $COMPOSE_FILE logs open-webui'"
fi

# Check SearXNG
if curl -s --max-time 5 "http://localhost:8080/search?q=test&format=json" 2>/dev/null | python3 -c "import sys,json; json.load(sys.stdin)" &>/dev/null; then
    ok "SearXNG is running and returning JSON"
else
    warn "SearXNG may still be starting — check 'docker compose -f $COMPOSE_FILE logs searxng'"
fi

echo ""

# ── Step 6: Verify the full stack ────────────────────────────────────────

echo "Step 6: Verifying stack..."

# Ollama from inside Open WebUI container
if docker exec open-webui curl -s --max-time 5 http://host.docker.internal:11434/api/version &>/dev/null; then
    ok "Open WebUI can reach Ollama"
else
    warn "Open WebUI cannot reach Ollama — check host.docker.internal networking"
fi

# SearXNG from inside Open WebUI container
if docker exec open-webui curl -s --max-time 5 "http://searxng:8080/search?q=test&format=json" 2>/dev/null | python3 -c "import sys,json; json.load(sys.stdin)" &>/dev/null; then
    ok "Open WebUI can reach SearXNG"
else
    warn "Open WebUI cannot reach SearXNG — check Docker networking"
fi

# Embedding model test
EMBED_RESULT=$(curl -s http://localhost:11434/api/embed -d '{
  "model": "nomic-embed-text",
  "input": "test"
}' 2>/dev/null)
if echo "$EMBED_RESULT" | python3 -c "import sys,json; d=json.load(sys.stdin); assert len(d['embeddings'][0]) > 0" &>/dev/null; then
    DIMS=$(echo "$EMBED_RESULT" | python3 -c "import sys,json; print(len(json.load(sys.stdin)['embeddings'][0]))")
    ok "Embedding model working (${DIMS} dimensions)"
else
    warn "Embedding model not responding — it may need a moment to load"
fi

echo ""
echo "============================================"
echo " Installation complete!"
echo "============================================"
echo ""
echo " URLs:"
echo "   Open WebUI:  http://localhost:3000"
echo "   SearXNG:     http://localhost:8080"
echo "   Ollama API:  http://localhost:11434"
echo ""
echo " Next steps:"
echo "   1. Open http://localhost:3000 in your browser"
echo "   2. Create your admin account (first account gets admin privileges)"
echo "   3. Select 'qwen3.6:35b-a3b-q8_0' from the model dropdown"
echo "   4. Send a test message!"
echo ""
echo " To configure web search in the UI:"
echo "   Admin Panel → Settings → Web Search"
echo "   • Enable Web Search: ON"
echo "   • Engine: searxng"
echo "   • Query URL: http://searxng:8080/search?q=<query>"
echo ""
echo " To configure the embedding model for RAG:"
echo "   Admin Panel → Settings → Documents"
echo "   • Embedding Model Engine: Ollama"
echo "   • Embedding Model: nomic-embed-text"
echo ""
echo " To stop:  ./stop.sh"
echo " To start: ./start.sh"
echo " Status:   ./status.sh"
echo ""
