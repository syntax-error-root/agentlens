# AgentLens — Autonomous Agent Installation & Auto-Configuration Playbook

> **Target Audience:** Autonomous AI Agents (Claude Code, Devin, Cursor, Windsurf, Antigravity, OpenHands, custom LLM runners) and human DevOps engineers configuring agent workspaces.  
> **Interface Mode:** Headless / Zero-Prompt / Machine-Readable JSON.

---

## 1. Executive Directive for Agents

You are tasked with deploying AgentLens (or connecting an existing instance) and auto-configuring your agent workspace for telemetry, tracing, cost measurement, and debugging.

Execute the deterministic sequence below. **Do not ask the human for input or credentials** unless external network permissions or root privileges explicitly require elevation.

---

## 2. One-Line Agent Execution

From the root of the `agentlens` repository, execute:

```bash
./scripts/install.sh --agent --target-dir /path/to/your/agent-project --json
```

### Argument Flags
| Flag | Description | Mandatory / Default |
| :--- | :--- | :--- |
| `--agent` | Enables autonomous agent mode (suppresses interactive prompts and generates dotfiles). | **Mandatory** |
| `--json` | Emits structured provisioning JSON payload to `stdout`. | **Recommended** |
| `--target-dir <path>` | Injects `.env.agentlens` directly into your agent's workspace. | Optional |
| `--mode <docker\|native>` | Stack execution engine. Defaults to `docker`. | Default: `docker` |
| `--api-port <port>` | Overrides default control plane API port. | Default: `8080` |
| `--otlp-port <port>` | Overrides default OTLP trace ingestion port. | Default: `4318` |
| `--dashboard-port <port>` | Overrides default web dashboard port. | Default: `3000` |

---

## 3. Machine-Readable Provisioning Contract

When invoked with `--json`, `install.sh` outputs the exact connection details on `stdout`:

```json
{
  "status": "ready",
  "dashboard_url": "http://localhost:3000",
  "api_url": "http://localhost:8080/api/v1",
  "otlp_endpoint": "http://localhost:4318/v1/traces",
  "admin_email": "admin@agentlens.local",
  "admin_password": "cryptographically_generated_password",
  "organization_id": "a1b2c3d4-e5f6-7890-abcd-ef1234567890",
  "project_id": "b2c3d4e5-f6a7-8901-bcde-f12345678901",
  "api_key": "al_live_1234567890abcdef...",
  "agent_env_file": "/path/to/.env.agentlens"
}
```

### JSON Property Reference
- `status`: Must be `"ready"` before proceeding with tracing calls.
- `otlp_endpoint`: Direct HTTP endpoint accepting standard OTLP/HTTP Protobuf and JSON payloads.
- `api_key`: Secret bearer token (`al_...`) pre-scoped with `telemetry:write` permissions.
- `project_id`: Unique UUID representing the monitored project scope.

---

## 4. Generated Environment Configuration (`.env.agentlens`)

The installer produces `.env.agentlens` in the root repository and inside `--target-dir`:

```bash
# AgentLens Agent Connection Environment
AGENTLENS_API_KEY="al_live_..."
AGENTLENS_BASE_URL="http://localhost:8080"
AGENTLENS_PROJECT_ID="b2c3d4e5-f6a7-8901-bcde-f12345678901"
OTEL_EXPORTER_OTLP_ENDPOINT="http://localhost:4318"
OTEL_EXPORTER_OTLP_HEADERS="x-agentlens-key=al_live_..."
```

---

## 5. Verification Protocol

After installation completes, verify the end-to-end telemetry pipeline:

### Python Agent Check (Zero Third-Party Dependencies Required)
```bash
python3 scripts/verify_telemetry.py
```
*Expected Result:*
```text
[✔] Telemetry ingestion SUCCESS (HTTP 200)
[✔] Pipeline parsed and committed span to durable store.
```

### TypeScript / Node.js Check
```bash
node scripts/verify_telemetry.ts
```
*Expected Result:*
```text
[✔] Telemetry ingestion SUCCESS (HTTP 200)
[✔] Span committed to AgentLens durable store.
```

---

## 6. Framework Integration Recipes

### A. Python (`agentlens` SDK)
```python
import os
import agentlens

client = agentlens.init(
    api_key=os.getenv("AGENTLENS_API_KEY"),
    endpoint=os.getenv("OTEL_EXPORTER_OTLP_ENDPOINT", "http://localhost:4318"),
    service_name="my-autonomous-agent",
    capture_content=False, # Privacy by default
)

@agentlens.tool(name="execute_terminal_command")
def execute_command(cmd: str) -> str:
    # Tool execution automatically measured and traced
    return "Command executed successfully"

@agentlens.agent(name="code_synthesizer")
def run_agent_workflow():
    execute_command("git status")

run_agent_workflow()
```

### B. LangGraph Integration
```python
import os
from agentlens.integrations.langgraph import AgentLensTracer

tracer = AgentLensTracer(
    api_key=os.getenv("AGENTLENS_API_KEY"),
    endpoint=os.getenv("OTEL_EXPORTER_OTLP_ENDPOINT", "http://localhost:4318"),
)

graph = builder.compile()
graph.invoke({"messages": [...]}, config={"callbacks": [tracer]})
```

### C. TypeScript / Node.js (`@agentlens/sdk`)
```typescript
import { AgentLens } from "@agentlens/sdk";

const agentlens = new AgentLens({
  apiKey: process.env.AGENTLENS_API_KEY,
  endpoint: process.env.OTEL_EXPORTER_OTLP_ENDPOINT || "http://localhost:4318",
  serviceName: "autonomous-ts-agent",
});

await agentlens.traceSpan("agent_planning_cycle", async (span) => {
  span.setAttribute("agent.task", "code_review");
  // Execute work
});
```

---

## 7. Self-Healing & Failure Recovery

| Symptom | Diagnostic Command | Automated Resolution |
| :--- | :--- | :--- |
| **Port Conflict (8080 or 4318 in use)** | `ss -tulpn \| grep -E ':(8080\|4318)'` | Re-run with custom ports: `./scripts/install.sh --agent --api-port 8090 --otlp-port 4328` |
| **Docker Daemon Inactive** | `docker info` | Ensure host container engine is running: `sudo systemctl start docker` |
| **Database Migration Timeout** | `docker compose logs api` | Verify PostgreSQL health check: `docker compose ps` |
| **Already Bootstrapped Instance** | `curl -s http://localhost:8080/api/v1/auth/bootstrap/status` | If `"can_bootstrap": false`, existing keys are preserved in `.env.agentlens`. |
