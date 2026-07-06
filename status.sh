#!/bin/bash

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
COMPOSE_FILE="$SCRIPT_DIR/docker/docker-compose.yml"

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

echo "=== Local LLM Stack Status ==="
echo ""

# ── Ollama ────────────────────────────────────────────────────────────────

echo "--- Ollama ---"
if brew services list 2>/dev/null | grep -q "ollama.*started"; then
    echo -e "  Service: ${GREEN}running${NC}"
    VERSION=$(curl -s --max-time 2 http://localhost:11434/api/version 2>/dev/null \
        | python3 -c "import sys,json; print(json.load(sys.stdin).get('version','unknown'))" 2>/dev/null \
        || echo "not responding")
    echo "  API version: $VERSION"
    echo "  Models:"
    ollama list 2>/dev/null | while read -r line; do
        echo "    $line"
    done
else
    echo -e "  Service: ${RED}stopped${NC}"
    echo "  Run: brew services start ollama"
fi

echo ""

# ── Docker containers ─────────────────────────────────────────────────────

echo "--- Docker Containers ---"
if docker compose -f "$COMPOSE_FILE" ps --format "table {{.Name}}\t{{.Status}}\t{{.Ports}}" 2>/dev/null; then
    :
else
    echo -e "  ${RED}Docker Compose not available or containers not created${NC}"
    echo "  Run: ./start.sh"
fi

echo ""

# ── Connectivity ──────────────────────────────────────────────────────────

echo "--- Connectivity ---"

# Open WebUI
HTTP_CODE=$(curl -s --max-time 3 -o /dev/null -w "%{http_code}" http://localhost:3000/ 2>/dev/null || echo "000")
if [[ "$HTTP_CODE" =~ ^(200|302)$ ]]; then
    echo -e "  Open WebUI (localhost:3000): ${GREEN}up${NC}"
else
    echo -e "  Open WebUI (localhost:3000): ${RED}down${NC}"
fi

# SearXNG
SEARX_CODE=$(curl -s --max-time 3 -o /dev/null -w "%{http_code}" http://localhost:8080/ 2>/dev/null || echo "000")
if [[ "$SEARX_CODE" == "200" ]]; then
    echo -e "  SearXNG    (localhost:8080): ${GREEN}up${NC}"
else
    echo -e "  SearXNG    (localhost:8080): ${RED}down${NC}"
fi

# Ollama API
OLLAMA_CODE=$(curl -s --max-time 3 -o /dev/null -w "%{http_code}" http://localhost:11434/api/version 2>/dev/null || echo "000")
if [[ "$OLLAMA_CODE" == "200" ]]; then
    echo -e "  Ollama API (localhost:11434): ${GREEN}up${NC}"
else
    echo -e "  Ollama API (localhost:11434): ${RED}down${NC}"
fi

echo ""

# ── Memory ────────────────────────────────────────────────────────────────

echo "--- Memory ---"
TOTAL_MEM=$(sysctl -n hw.memsize 2>/dev/null)
if [ -n "$TOTAL_MEM" ]; then
    TOTAL_GB=$(echo "scale=0; $TOTAL_MEM / 1073741824" | bc)
    echo "  Total: ${TOTAL_GB} GB"
fi

# Memory pressure from vm_stat
PAGE_SIZE=$(vm_stat 2>/dev/null | head -1 | grep -o '[0-9]*')
ACTIVE=$(vm_stat 2>/dev/null | awk '/Pages active/ {gsub(/\./,"",$3); print $3}')
WIRED=$(vm_stat 2>/dev/null | awk '/Pages wired/ {gsub(/\./,"",$4); print $4}')
COMPRESSED=$(vm_stat 2>/dev/null | awk '/Pages occupied by compressor/ {gsub(/\./,"",$5); print $5}')
if [ -n "$PAGE_SIZE" ] && [ -n "$ACTIVE" ] && [ -n "$WIRED" ]; then
    USED=$(echo "scale=1; ($ACTIVE + $WIRED + ${COMPRESSED:-0}) * $PAGE_SIZE / 1073741824" | bc 2>/dev/null)
    echo "  Used (active+wired+compressed): ~${USED} GB"
fi

echo ""
