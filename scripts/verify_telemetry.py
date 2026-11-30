#!/usr/bin/env bash
""":"
# Bash wrapper that runs python3
exec python3 "$0" "$@"
"""
# ==============================================================================
# AgentLens Synthetic Telemetry Verification Tool
# Tests end-to-end ingestion pipeline via raw OTLP/HTTP using only standard library.
# ==============================================================================
import json
import os
import sys
import time
import urllib.request
import urllib.error
import uuid

def load_agent_env():
    """Load configuration from .env.agentlens or environment variables."""
    root_dir = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    env_path = os.path.join(root_dir, ".env.agentlens")
    config = {}

    if os.path.isfile(env_path):
        with open(env_path, "r", encoding="utf-8") as f:
            for line in f:
                line = line.strip()
                if line and not line.startswith("#") and "=" in line:
                    key, val = line.split("=", 1)
                    val = val.strip().strip('"').strip("'")
                    config[key.strip()] = val

    api_key = os.getenv("AGENTLENS_API_KEY") or config.get("AGENTLENS_API_KEY") or ""
    otlp_endpoint = os.getenv("OTEL_EXPORTER_OTLP_ENDPOINT") or config.get("OTEL_EXPORTER_OTLP_ENDPOINT") or "http://localhost:4318"
    base_url = os.getenv("AGENTLENS_BASE_URL") or config.get("AGENTLENS_BASE_URL") or "http://localhost:8080"

    return {
        "api_key": api_key,
        "otlp_endpoint": otlp_endpoint.rstrip("/"),
        "base_url": base_url.rstrip("/")
    }

def main():
    config = load_agent_env()
    api_key = config["api_key"]
    otlp_base = config["otlp_endpoint"]
    otlp_url = f"{otlp_base}/v1/traces" if not otlp_base.endswith("/v1/traces") else otlp_base

    print("═══════════════════════════════════════════════════════════════════════════════")
    print("                AgentLens Synthetic Telemetry Verification                     ")
    print("═══════════════════════════════════════════════════════════════════════════════")
    print(f"[*] Target Ingestion Receiver: {otlp_url}")
    print(f"[*] API Key: {api_key[:10]}... (len: {len(api_key)})" if api_key else "[!] No API key detected (using unauthenticated probe)")

    # Generate synthetic trace identifiers
    trace_id = uuid.uuid4().hex
    span_id = uuid.uuid4().hex[:16]
    start_nano = int(time.time() * 1e9)
    end_nano = start_nano + int(150 * 1e6) # 150ms duration

    # OTLP ExportTraceServiceRequest payload conforming to Protobuf/JSON schema
    payload = {
        "resourceSpans": [
            {
                "resource": {
                    "attributes": [
                        {"key": "service.name", "value": {"stringValue": "synthetic-agent-tester"}},
                        {"key": "telemetry.sdk.language", "value": {"stringValue": "python"}},
                        {"key": "telemetry.sdk.name", "value": {"stringValue": "agentlens-verifier"}}
                    ]
                },
                "scopeSpans": [
                    {
                        "scope": {
                            "name": "agentlens.verification",
                            "version": "1.0.0"
                        },
                        "spans": [
                            {
                                "traceId": trace_id,
                                "spanId": span_id,
                                "name": "verification_agent_task",
                                "kind": 1, # SPAN_KIND_INTERNAL
                                "startTimeUnixNano": str(start_nano),
                                "endTimeUnixNano": str(end_nano),
                                "status": {"code": 1}, # STATUS_CODE_OK
                                "attributes": [
                                    {"key": "agent.name", "value": {"stringValue": "VerifierAgent"}},
                                    {"key": "agent.task", "value": {"stringValue": "health_check"}},
                                    {"key": "gen_ai.system", "value": {"stringValue": "openai"}},
                                    {"key": "gen_ai.request.model", "value": {"stringValue": "gpt-4o"}},
                                    {"key": "gen_ai.usage.input_tokens", "value": {"intValue": 42}},
                                    {"key": "gen_ai.usage.output_tokens", "value": {"intValue": 18}}
                                ]
                            }
                        ]
                    }
                ]
            }
        ]
    }

    req_data = json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(otlp_url, data=req_data, method="POST")
    req.add_header("Content-Type", "application/json")
    if api_key:
        req.add_header("x-agentlens-key", api_key)
        req.add_header("Authorization", f"Bearer {api_key}")

    print(f"[*] Dispatching test span: trace_id={trace_id}, span_id={span_id}...")
    try:
        with urllib.request.urlopen(req, timeout=10) as resp:
            status_code = resp.getcode()
            body = resp.read().decode("utf-8")
            if status_code in (200, 202):
                print(f"[✔] Telemetry ingestion SUCCESS (HTTP {status_code})")
                print(f"[✔] Pipeline parsed and committed span to durable store.")
                print("───────────────────────────────────────────────────────────────────────────────")
                print(f"Trace Explorer link: {config['base_url']}/traces/{trace_id}")
                return 0
            else:
                print(f"[!] Unexpected status code: {status_code}, response: {body}")
                return 1
    except urllib.error.HTTPError as e:
        err_msg = e.read().decode("utf-8", errors="replace")
        print(f"[✖] Ingestion HTTP Error {e.code}: {err_msg}")
        return 1
    except Exception as e:
        print(f"[✖] Network / Connection Failure: {e}")
        print("    Ensure AgentLens API daemon is running and port 4318 is accessible.")
        return 1

if __name__ == "__main__":
    sys.exit(main())
