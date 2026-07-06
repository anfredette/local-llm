# Local LLM Stack Design

A private, local AI stack to replace ChatGPT for personal tasks — document summarization, email editing/writing, Q&A with internet search (RAG), and a ChatGPT-like chat interface. No custom code in Phase 1; all existing tools with configuration only.

## Hardware

- **Current**: MacBook Pro M4 Pro, 48GB unified memory
- **Planned**: M5 Mac (within ~1 month) — stack is compatible, will be faster
- **Secondary target**: Linux (same stack, minor config differences)

## Architecture

```
┌─────────────────────────────────────────────┐
│              Browser                        │
│         http://localhost:3000               │
└──────────────────┬──────────────────────────┘
                   │
┌──────────────────▼──────────────────────────┐
│            Open WebUI (Docker)              │
│  Chat UI, document upload, RAG, web search, │
│  knowledge bases, conversation history      │
└───────┬─────────────────┬───────────────────┘
        │                 │
┌───────▼───────┐  ┌──────▼──────────────────┐
│ Ollama        │  │ SearXNG (Docker)        │
│ (Homebrew)    │  │ Meta-search engine      │
│               │  │ Aggregates Google, Bing,│
│ Models:       │  │ DuckDuckGo              │
│ • Qwen 3.6    │  └─────────────────────────┘
│   35B-A3B Q8  │
│ • nomic-embed │
│   -text       │
└───────────────┘
```

### Component Roles

| Component | Role | Install | Runs as |
|---|---|---|---|
| Ollama | Model serving (LLM + embeddings) | Homebrew | Background service |
| Open WebUI | Chat UI, RAG, web search, document management | Docker | Container |
| SearXNG | Privacy-respecting internet search | Docker (same compose) | Container |

### How They Connect

- Open WebUI → Ollama: via `host.docker.internal:11434` (Mac) or `localhost:11434` (Linux)
- Open WebUI → SearXNG: via Docker internal network hostname
- Browser → Open WebUI: `http://localhost:3000`
- SearXNG → upstream search engines (Google, Bing, DuckDuckGo): outbound HTTPS

## Privacy Model

**Option B: Local inference, internet search allowed.**

- All LLM inference runs locally — no prompts, documents, or conversation data leave the machine
- Search queries go to upstream engines via SearXNG (SearXNG strips identifying info but the query text and household IP are visible to upstream engines)
- Documents uploaded for RAG are embedded and stored locally in Open WebUI's built-in ChromaDB
- For non-sensitive tasks, the user can use ChatGPT or Claude directly — this stack is for private/personal data

## Models

### Primary Chat Model: Qwen 3.6-35B-A3B Q8

- ~37GB memory footprint
- MoE architecture: 35B total params, 3B active per token
- ~32 tok/s on M4 Pro
- 128K context window
- Handles: summarization, email writing, Q&A, general chat

**Fallback quantization**: Q6_K (~28GB) if memory pressure is an issue. Both variants can coexist on disk — switch via model dropdown in Open WebUI.

### Embedding Model: nomic-embed-text v1.5

- 274MB — negligible memory impact
- 8,192 token context (must configure `num_ctx: 8192` in Ollama; defaults to 2,048)
- Best speed/quality ratio for English RAG on Apple Silicon
- MIT licensed

### Memory Budget (48GB M4 Pro)

| Component | Memory |
|---|---|
| Qwen 3.6-35B-A3B Q8 | ~37GB |
| nomic-embed-text | ~0.3GB |
| Open WebUI + SearXNG (Docker) | ~1-2GB |
| macOS + other apps | ~5-8GB |
| **Total** | ~43-47GB |

If tight, drop to Q6_K (~28GB) to free ~9GB.

## Capabilities by Use Case

### Document Summarization

- Upload PDFs, .docx, .xlsx, .pptx, .csv, .txt, .md via the attachment button in chat
- Short documents: "full context" mode injects the entire file into the prompt
- Large documents: RAG mode chunks, embeds, and retrieves relevant sections
- Persistent knowledge bases for document collections referenced across conversations (use `#knowledge-name` in chat)
- Note: older `.doc` format can be problematic — convert to `.docx` or PDF

### Email Editing and Writing

- Paste drafts into chat, ask for edits
- Create a custom Model Preset with an email-focused system prompt to avoid re-explaining preferences
- Conversation history preserved for iterating on drafts

### Q&A with Internet Search

- Toggle "Web Search" on in any chat session
- Open WebUI queries SearXNG, fetches results, injects them as context
- LLM answers with citations from search results
- Brave Search available as an alternative engine (swap in admin settings)
- Brave's LLM Context API (`brave_llm_context` engine) returns pre-extracted passages optimized for LLM consumption

### Private Knowledge Base

- Create knowledge collections for documents referenced repeatedly
- Documents embedded locally via nomic-embed-text, stored in ChromaDB
- Reference in chat with `#` — e.g., `#tax-docs what was my 2024 AGI?`
- Everything stays on-machine

## Installation Overview

### Prerequisites

- Homebrew
- Docker Desktop for Mac

### Step 1: Ollama

```bash
brew install ollama
brew services start ollama
```

### Step 2: Models

```bash
# Exact model tags to be verified against `ollama search qwen3.6` during installation.
# Target: Q8 quantization of Qwen 3.6-35B-A3B (~37GB)
ollama pull qwen3.6:35b-a3b

# Embedding model
ollama pull nomic-embed-text       # ~274MB
```

For the Q6_K fallback (optional, pull later if needed):
```bash
ollama pull qwen3.6:35b-a3b-q6_K  # Exact tag to be verified
```

### Step 3: SearXNG + Open WebUI (Docker Compose)

A single `docker-compose.yml` manages both containers on a shared network.

Key SearXNG configuration:
- Enable JSON output format (required for Open WebUI integration)
- Disable rate limiter for internal use
- Remove `cap_drop: - ALL` on first run so SearXNG can create its uwsgi.ini

Key Open WebUI environment variables:
- `ENABLE_RAG_WEB_SEARCH: True`
- `RAG_WEB_SEARCH_ENGINE: "searxng"`
- `SEARXNG_QUERY_URL: "http://searxng:8080/search?q=<query>"`
- `OLLAMA_BASE_URL: "http://host.docker.internal:11434"`

### Step 4: Post-Install Configuration (Open WebUI Admin UI)

- Set default model to Qwen 3.6-35B-A3B
- Configure embedding model to nomic-embed-text with `num_ctx: 8192`
- Verify web search is working (toggle it on in a chat, test a query)
- Optionally add Brave Search API key as an alternative engine
- Create model presets (e.g., email assistant)

## Linux Compatibility

The entire stack is platform-agnostic:
- Ollama has native Linux packages
- Docker Compose file works as-is
- Only difference: Ollama connection uses `localhost:11434` instead of `host.docker.internal:11434`

The installation guide will include Linux-specific instructions alongside Mac.

## Future Phases

### Phase 2: Enhancements (no custom code)

- Additional models — smaller/faster model (e.g., Qwen3-8B) for quick tasks
- bge-m3 embedding model — upgrade path for multilingual or hybrid search
- Brave Search API key — configure as alternative engine
- Content extraction upgrade — Tika or Docling for complex PDFs with tables/images

### Phase 3: Coding Assistance (experimental)

Side-by-side comparison of local models vs Claude for coding tasks:

| Tool | Connection | Notes |
|---|---|---|
| Cline (VS Code) | Ollama's OpenAI-compatible API | Easiest setup, visual diff UI |
| Aider (terminal) | Same Ollama endpoint | Git-aware, multi-file edits |
| Claude Code | oMLX Anthropic-compatible endpoint via env vars | Familiar UX, needs oMLX |

oMLX would likely be introduced in this phase for its SSD KV cache, which benefits the repeated large-context requests coding agents make.

### Phase 4: Custom Code (if needed)

- Automatic SearXNG → Brave search fallback with quality-based routing
- Custom RAG pipeline with reranking
- Ephemeral vs persistent vector store separation for internet search results

## References

- [Open WebUI SearXNG Integration](https://docs.openwebui.com/features/web-search/searxng/)
- [Open WebUI RAG Documentation](https://docs.openwebui.com/features/chat-conversations/rag/)
- [Open WebUI Knowledge Bases](https://docs.openwebui.com/features/workspace/knowledge/)
- [Brave Search + Open WebUI Guide](https://brave.com/search/api/guides/use-with-open-webui/)
- [Ollama Model Library](https://ollama.com/search)
- [Qwen 3.6 on Mac Guide](https://modelfit.io/blog/qwen-35-medium-series/)
- [Local Embeddings on Apple Silicon Comparison](https://contracollective.com/blog/local-embeddings-apple-silicon-nomic-bge-qwen3-m5-max-2026)
- [Ollama vs LM Studio vs oMLX Comparison](https://servenomaster.com/omlx-vs-ollama-vs-lm-studio-i-tested-all-three-on-a-48-gb-mac/)
- [Original inspiration article (PDF in repo)](../../../local-llm-example.pdf)
