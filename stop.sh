#!/bin/bash
set -e

echo "Stopping local LLM stack..."

# Stop Docker containers
echo "Stopping Open WebUI and SearXNG..."
docker compose -f "$(dirname "$0")/docker/docker-compose.yml" down

echo ""
echo "Stack stopped. (Ollama is still running — it unloads models after 5 min of inactivity.)"
echo "To also stop Ollama: brew services stop ollama"
