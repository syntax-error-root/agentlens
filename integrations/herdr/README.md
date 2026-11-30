# Herdr + AgentLens Integration

[Herdr](https://github.com/herdrdev/herdr) is a persistent terminal manager and workspace runner for coding agents ("tmux for agents"). It keeps agent CLI processes alive across reboots, SSH disconnections, and multiple remote machines.

**AgentLens** complements Herdr by providing deep execution observability: capturing token usage, exact LLM costs, tool run latencies, span waterfalls, and error rates from every agent running inside your Herdr panes.

---

## Architecture Overview

```
+-----------------------------------------------------------------------------------+
| Herdr Workspace Manager (Local Machine / Remote SSH Box)                          |
|                                                                                   |
|  +--------------------------------+       +------------------------------------+  |
|  | Herdr Pane 1:                  |       | Herdr Pane 2:                      |  |
|  | Coder Agent (e.g. Claude Code) |       | Reviewer Agent (Custom Python)     |  |
|  | OTEL / OTLP Exporter           |       | agentlens SDK                      |  |
|  +----------------+---------------+       +-----------------+------------------+  |
|                   |                                         |                     |
+-------------------|-----------------------------------------|---------------------+
                    |                                         |
                    | OTLP / HTTP Trace Stream (Port 4318)    |
                    v                                         v
+-----------------------------------------------------------------------------------+
| AgentLens Observability Platform                                                  |
|  - Ingestion & Secret Redaction (Rust)                                            |
|  - PostgreSQL Outbox + Async Pricing Engine                                       |
|  - Next.js Trace Waterfall & Cost Analytics Console                               |
+-----------------------------------------------------------------------------------+
```

---

## 1. Environment Configuration for Herdr Panes

When launching agent processes inside Herdr panes or configuring Herdr's environment templates, export the AgentLens connection credentials:

```bash
# AgentLens Endpoint & Project Key
export AGENTLENS_API_KEY="al_live_your_project_key_here"
export OTEL_EXPORTER_OTLP_ENDPOINT="http://localhost:4318"
export OTEL_EXPORTER_OTLP_HEADERS="x-agentlens-key=${AGENTLENS_API_KEY}"

# OpenTelemetry Standard Resource Attributes
export OTEL_RESOURCE_ATTRIBUTES="service.name=herdr-fleet,agent.name=herdr-worker-1"
```

If Herdr is running on a remote server, set `OTEL_EXPORTER_OTLP_ENDPOINT` to your AgentLens server's reachable host address:
```bash
export OTEL_EXPORTER_OTLP_ENDPOINT="http://<agentlens-server-ip>:4318"
```

---

## 2. Python Agent Example Inside a Herdr Pane

For custom or Python-based coding agents executed inside Herdr panes:

```python
import os
import agentlens

# Initialize AgentLens tracer
client = agentlens.init(
    api_key=os.getenv("AGENTLENS_API_KEY"),
    endpoint=os.getenv("OTEL_EXPORTER_OTLP_ENDPOINT", "http://localhost:4318"),
    service_name="herdr-coding-fleet",
    agent_name=os.getenv("HERDR_PANE_AGENT", "herdr-refactor-agent"),
    agent_version="1.0.0",
)

@agentlens.tool(name="git_diff_check")
def inspect_diff():
    # Tool execution automatically measured and traced in AgentLens
    return "12 files changed, 140 insertions"

@agentlens.agent(name="herdr-refactor-agent")
def run_coding_task():
    inspect_diff()

if __name__ == "__main__":
    run_coding_task()
    client.flush()
```

---

## 3. Multiplexed Multi-Agent Tracing in Herdr

When running multiple coordinated agents across Herdr panes:
- Assign a unique `agent_name` or `agent.name` attribute to each pane's environment (e.g. `planner-agent`, `coder-agent`, `qa-agent`).
- All spans stream concurrently into AgentLens.
- The AgentLens dashboard will automatically group, register, and display cost breakdowns per Herdr agent in the **Agent Registry** and **Trace Explorer**.
