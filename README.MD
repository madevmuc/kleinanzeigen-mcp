# Kleinanzeigen MCP Server

> Dieser Stand enthält eine eigene Erweiterung (Kategorie-Filter, Datum/Alter, Ergebnistabellen als Markdown/HTML): siehe [ERWEITERUNG.md](ERWEITERUNG.md).
> Woher der Code kommt und auf wem er aufbaut: siehe [Herkunft](#herkunft-und-dank).

<div align="center">
  <h3 align="center">MCP Server for Kleinanzeigen</h3>

  <p align="center">
    Connect Claude AI to Kleinanzeigen (kleinanzeigen.de, formerly Kleinanzeigen) - Search listings and get details through natural language.
  </p>

  <p align="center">
    <b>🤖 Model Context Protocol Server</b>
    <br />
    ✓ Natural Language Search (German + English)
    <br />
    ✓ Detailed Listing Information
    <br />
    ✓ Built for Claude Desktop
    <br />
    ✓ Docker & Local Installation
    <br />
    ✓ Server-side Deployment (SSE Transport)
  </p>
</div>

---

> **Note:** This is a complete rewrite of the original [DanielWTE/ebay-kleinanzeigen-api](https://github.com/DanielWTE/ebay-kleinanzeigen-api) project
> (a FastAPI REST API). This version is a **Model Context Protocol (MCP) server** specifically designed for Claude Desktop integration.
> The marketplace is called just "Kleinanzeigen" today; the old project names still contain "ebay".
>
> **Key Changes:**
> - ✅ MCP Protocol instead of REST API
> - ✅ Direct Claude Desktop integration
> - ✅ UV package manager (10-100x faster)
> - ✅ Comprehensive test suite
> - ✅ Docker support with MCP Toolkit
> - ✅ German language optimization

---

## 🚀 Quick Start

**Choose your preferred installation method:**

### 🐳 Docker (Recommended for Production)

```powershell
# With Docker MCP Toolkit (easiest)
# See: DOCKER_QUICKSTART.md

docker build -t kleinanzeigen-mcp:latest -f Dockerfile.mcp .
# Then follow DOCKER_QUICKSTART.md for catalog setup
```

### 🌐 Server Deployment (Remote Access via SSE)

For centralized deployment accessible from all your devices:

**Prerequisites:** Reverse proxy already configured (Nginx Proxy Manager, Traefik, Caddy, etc.)

```bash
# See detailed guide: SERVER_DEPLOYMENT.md

# Quick start:
cp .env.server.example .env.server
# Edit .env.server with your API key
docker-compose -f docker-compose.server.yml --env-file .env.server up -d

# Configure your reverse proxy (Nginx, Traefik, etc.) to forward:
# Domain: mcp.yourdomain.com → http://localhost:8000
# ✓ Enable Websockets Support!
```

**Client Configuration (Claude Desktop):**

```json
{
  "mcpServers": {
    "kleinanzeigen": {
      "url": "https://mcp.yourdomain.com/sse",
      "transport": "sse",
      "headers": {
        "Authorization": "Bearer YOUR_API_KEY"
      }
    }
  }
}
```

**Supports:**

- Nginx Proxy Manager (recommended for beginners)
- Traefik, Caddy, Apache
- Cloudflare Tunnel (no port forwarding needed)
- Any reverse proxy with WebSocket support

### 💻 Local Installation (Recommended for Development)

#### 1. Install

```powershell
.\setup-uv.ps1
```

#### 2. Configure Claude Desktop

Copy the generated config to: `%APPDATA%\Claude\claude_desktop_config.json`

### 3. Test

Restart Claude Desktop and try: **"Search for laptops in Berlin under 500€"**

See [START_HERE.md](START_HERE.md) for detailed instructions.

## 📦 What is this?

An **MCP (Model Context Protocol) Server** that gives Claude AI direct access to Kleinanzeigen:

- 🔍 Search listings with filters (location, price, keywords)
- 📄 Get complete listing details (images, seller info, specs)
- 🤖 Works through natural language in Claude Desktop
- 🌐 **NEW:** Server-side deployment with SSE transport for multi-device access

## 🛠️ Available Tools

### `search_listings`

Search with optional filters:

- `query` - Keywords (e.g., "laptop", "fahrrad")
- `location` - City or postal code
- `radius` - Distance in km
- `min_price` / `max_price` - Price range in EUR
- `page_count` - Number of pages (1-20)

### `get_listing_details`

Get complete info for a specific listing by ID.

## 💡 Example Usage

**User:** "Find bicycles in Munich under 300€"

**Claude:** 

1. Calls `search_listings(query="fahrrad", location="München", max_price=300)`
2. Shows results with IDs, prices, links
3. Can get details: `get_listing_details(listing_id="...")`
4. Provides recommendations

## 🔧 Development

```powershell
# Run server (STDIO mode - local)
uv run kleinanzeigen-mcp

# Run server (SSE mode - remote)
$env:TRANSPORT_MODE="sse"
uv run kleinanzeigen-mcp

# Run tests (unit tests only, fast)
uv run pytest

# Run ALL tests (includes slow integration tests)
uv run pytest --run-integration

# Run with verbose output
uv run pytest -v

# Debug mode
$env:LOG_LEVEL="DEBUG"
uv run kleinanzeigen-mcp
```

## 🐳 Docker

```powershell
# Local STDIO mode
docker compose --profile stdio up -d

# Server SSE mode (production)
docker-compose -f docker-compose.server.yml --env-file .env.server up -d
```

## 📚 Documentation

- **[START_HERE.md](START_HERE.md)** - Quick setup guide (local STDIO)
- **[SERVER_DEPLOYMENT.md](SERVER_DEPLOYMENT.md)** - Server deployment guide (remote SSE)
- **[DOCKER_QUICKSTART.md](DOCKER_QUICKSTART.md)** - Docker MCP Toolkit setup
- **MCP Protocol:** <https://modelcontextprotocol.io>

## Herkunft und Dank

Dieses Repo ist ein Fork und baut auf der Arbeit anderer auf. Alle Teile stehen unter der MIT-Lizenz (siehe `LICENSE`).

| Schicht | Von | Was |
|---|---|---|
| Ursprung | [DanielWTE/ebay-kleinanzeigen-api](https://github.com/DanielWTE/ebay-kleinanzeigen-api) | die ursprüngliche REST-API für Kleinanzeigen |
| MCP-Server | [Sprayer115/ebay-kleinanzeigen-api-mcp](https://github.com/Sprayer115/ebay-kleinanzeigen-api-mcp) | Umbau zum MCP-Server (STDIO und SSE), Docker, Deployment-Anleitungen; Basis dieses Forks |
| Reparatur | [lltodoll](https://github.com/lltodoll), [Pull Request 1](https://github.com/Sprayer115/ebay-kleinanzeigen-api-mcp/pull/1) | Anpassung an das neue Suchseiten-Markup von Kleinanzeigen, `libatomic1` im Image, `mcp<2` |
| Erweiterung | dieser Fork, [Pull Request 2](https://github.com/Sprayer115/ebay-kleinanzeigen-api-mcp/pull/2) | Kategorie-Filter, Datum/Alter, Auswertung von Generation/Prozessor/Grafikkarte/RAM, Ergebnistabellen (Markdown und HTML), Deploy-Skripte; Beschreibung in [ERWEITERUNG.md](ERWEITERUNG.md) |

Die Git-Historie enthält die Commits der Vorgänger unverändert.

## 🔐 Privacy

- No personal data in repository
- Config files auto-generated with your paths
- `.gitignore` protects sensitive files

---

**Status:** ✅ Ready to use with Claude Desktop (local + remote)

## License

Distributed under the MIT License. See `LICENSE` for more information.

<p align="right">(<a href="#readme-top">back to top</a>)</p>
