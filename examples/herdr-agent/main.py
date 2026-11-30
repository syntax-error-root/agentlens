"""AgentLens telemetry integration for coding agents running under Herdr.

Demonstrates how agents running inside Herdr persistent terminal panes
stream execution traces, tool metrics, and LLM costs to AgentLens.
"""

from __future__ import annotations

import os
import sys
import time

import agentlens

# 1. Initialize AgentLens client with environment or defaults
client = agentlens.init(
    api_key=os.getenv("AGENTLENS_API_KEY", "al_live_demo_key"),
    endpoint=os.getenv("OTEL_EXPORTER_OTLP_ENDPOINT", "http://localhost:4318"),
    service_name="herdr-coding-system",
    agent_name=os.getenv("HERDR_AGENT_NAME", "herdr-coding-agent"),
    agent_version="1.0.0",
    capture_content=False,
)


@agentlens.tool(name="run_git_status")
def run_git_status() -> str:
    time.sleep(0.03)
    return "On branch main, working tree clean"


@agentlens.tool(name="run_typecheck")
def run_typecheck() -> str:
    time.sleep(0.05)
    return "TypeScript compilation passed (0 errors)"


@agentlens.agent(name="herdr-coder")
def execute_herdr_agent_task(task_description: str) -> dict[str, str]:
    print(f"[*] Herdr Agent executing task: {task_description}")
    run_git_status()
    run_typecheck()
    print("[✔] Task complete. Emitting span to AgentLens.")
    return {"status": "success", "task": task_description}


if __name__ == "__main__":
    execute_herdr_agent_task("Refactor authentication middleware")
    client.flush(timeout_seconds=2.0)
    sys.exit(0)
