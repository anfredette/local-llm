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
