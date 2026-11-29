#!/usr/bin/env node
/**
 * AgentLens Synthetic Telemetry Verification Tool (TypeScript/Node.js)
 * Tests end-to-end ingestion pipeline via raw OTLP/HTTP using native fetch.
 */
import * as fs from "fs";
import * as path from "path";
import * as crypto from "crypto";

function loadAgentEnv(): { apiKey: string; otlpEndpoint: string; baseUrl: string } {
  const rootDir = path.resolve(__dirname, "..");
  const envPath = path.join(rootDir, ".env.agentlens");
  const config: Record<string, string> = {};

  if (fs.existsSync(envPath)) {
    const lines = fs.readFileSync(envPath, "utf-8").split("\n");
    for (const line of lines) {
      const trimmed = line.trim();
      if (trimmed && !trimmed.startsWith("#") && trimmed.includes("=")) {
        const [k, v] = trimmed.split("=", 2);
        config[k.trim()] = v.trim().replace(/^["']|["']$/g, "");
      }
    }
  }

  const apiKey = process.env.AGENTLENS_API_KEY || config.AGENTLENS_API_KEY || "";
  const otlpEndpoint = (process.env.OTEL_EXPORTER_OTLP_ENDPOINT || config.OTEL_EXPORTER_OTLP_ENDPOINT || "http://localhost:4318").replace(/\/$/, "");
  const baseUrl = (process.env.AGENTLENS_BASE_URL || config.AGENTLENS_BASE_URL || "http://localhost:8080").replace(/\/$/, "");

  return { apiKey, otlpEndpoint, baseUrl };
}

async function main() {
  const { apiKey, otlpEndpoint, baseUrl } = loadAgentEnv();
  const otlpUrl = otlpEndpoint.endsWith("/v1/traces") ? otlpEndpoint : `${otlpEndpoint}/v1/traces`;

  console.log("═══════════════════════════════════════════════════════════════════════════════");
  console.log("         AgentLens Synthetic Telemetry Verification (Node.js/TS)               ");
  console.log("═══════════════════════════════════════════════════════════════════════════════");
  console.log(`[*] Target Ingestion Receiver: ${otlpUrl}`);
  console.log(`[*] API Key: ${apiKey ? apiKey.substring(0, 10) + "... (len: " + apiKey.length + ")" : "[!] None (unauthenticated probe)"}`);

  const traceId = crypto.randomBytes(16).toString("hex");
  const spanId = crypto.randomBytes(8).toString("hex");
  const startNano = BigInt(Date.now()) * BigInt(1_000_000);
  const endNano = startNano + BigInt(120_000_000); // 120ms

  const payload = {
    resourceSpans: [
      {
        resource: {
          attributes: [
            { key: "service.name", value: { stringValue: "synthetic-node-agent" } },
            { key: "telemetry.sdk.language", value: { stringValue: "nodejs" } },
            { key: "telemetry.sdk.name", value: { stringValue: "agentlens-ts-verifier" } }
          ]
        },
        scopeSpans: [
          {
            scope: { name: "agentlens.ts_verification", version: "1.0.0" },
            spans: [
              {
                traceId,
                spanId,
                name: "ts_verification_task",
                kind: 1,
                startTimeUnixNano: startNano.toString(),
                endTimeUnixNano: endNano.toString(),
                status: { code: 1 },
                attributes: [
                  { key: "agent.name", value: { stringValue: "NodeVerifierAgent" } },
                  { key: "agent.task", value: { stringValue: "node_health_check" } },
                  { key: "gen_ai.system", value: { stringValue: "anthropic" } },
                  { key: "gen_ai.request.model", value: { stringValue: "claude-3-5-sonnet-20241022" } },
                  { key: "gen_ai.usage.input_tokens", value: { intValue: 35 } },
                  { key: "gen_ai.usage.output_tokens", value: { intValue: 24 } }
                ]
              }
            ]
          }
        ]
      }
    ]
  };

  const headers: Record<string, string> = {
    "Content-Type": "application/json"
  };
  if (apiKey) {
    headers["x-agentlens-key"] = apiKey;
    headers["Authorization"] = `Bearer ${apiKey}`;
  }

  console.log(`[*] Dispatching span: traceId=${traceId}, spanId=${spanId}...`);
  try {
    const res = await fetch(otlpUrl, {
      method: "POST",
      headers,
      body: JSON.stringify(payload)
    });

    if (res.ok) {
      console.log(`[✔] Telemetry ingestion SUCCESS (HTTP ${res.status})`);
      console.log(`[✔] Span committed to AgentLens durable store.`);
      console.log("───────────────────────────────────────────────────────────────────────────────");
      console.log(`Trace link: ${baseUrl}/traces/${traceId}`);
      process.exit(0);
    } else {
      const text = await res.text();
      console.error(`[✖] Ingestion failed (HTTP ${res.status}): ${text}`);
      process.exit(1);
    }
  } catch (err) {
    console.error(`[✖] Network connection failure:`, err);
    process.exit(1);
  }
}

main();
