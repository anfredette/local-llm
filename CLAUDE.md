# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

A private, local AI stack replacing ChatGPT for personal tasks — document summarization, email editing, Q&A with internet search (RAG). Runs entirely on Mac (Apple Silicon) with no cloud dependencies for inference.

## Architecture

- **Ollama** (Homebrew service) — serves LLM (Qwen 3.6-35B-A3B) and embedding model (nomic-embed-text) on `localhost:11434`
- **Open WebUI** (Docker) — ChatGPT-like chat interface with RAG, web search, document upload on `localhost:3000`
- **SearXNG** (Docker) — privacy-respecting meta-search engine on `localhost:8080`

Docker containers are managed by `docker/docker-compose.yml`. Open WebUI connects to Ollama via `host.docker.internal:11434` and to SearXNG via Docker internal networking.

## Key Commands

```bash
./install.sh   # Full installation: checks prerequisites, installs Ollama, pulls models, starts Docker
./start.sh     # Start the stack (Ollama + Docker containers)
./stop.sh      # Stop Docker containers (Ollama stays running)
./status.sh    # Check status of all components
```

## File Structure

```
├── README.md                     # Installation guide, usage, and troubleshooting
├── install.sh                    # Automated installer
├── start.sh                      # Start the stack
├── stop.sh                       # Stop the stack
├── status.sh                     # Status check
├── docker/
│   ├── docker-compose.yml        # Open WebUI + SearXNG containers
│   └── searxng/
│       ├── settings.yml.template # SearXNG config template (tracked)
│       ├── settings.yml          # Generated from template (gitignored)
│       └── limiter.toml          # Rate limiter disabled for private use
└── docs/
    └── superpowers/
        ├── specs/                # Design documents
        └── plans/                # Implementation plans
```

## Git Conventions

- Always use `git commit -s` (sign-off) for all commits
- End commit messages with: `Assisted-By: Claude <noreply@anthropic.com>`

## Configuration Notes

- SearXNG `settings.yml` is generated from `settings.yml.template` by `install.sh` — only the template is tracked in git
- The template must have `json` in `search.formats` or Open WebUI gets 403 errors
- Open WebUI stores data in a Docker volume (`open-webui-data`)
- Ollama model: Q4 (~20GB) is the default; Q6_K (~28GB) and Q8 (~37GB) are optional upgrades
- nomic-embed-text defaults to 2048 context in Ollama; configure to 8192 in Open WebUI admin
