# Contributing to AgentLens

Thank you for your interest in contributing to AgentLens! As an open-source, production-grade observability platform for AI agents, we enforce strict architectural standards, automated CI quality gates, and a **mandatory Pull Request workflow** to ensure zero data loss, deterministic operations, and robust security.

---

## 1. Core Contribution Policy: Pull Requests Only

> [!IMPORTANT]
> **Direct pushes to the `main` branch are strictly prohibited.**
> Every code change, documentation update, bug fix, or dependency bump must be submitted via a GitHub Pull Request from a fork or topic branch and must pass all automated CI pipeline checks before it can be merged.

### Branch Protection & Merge Requirements
All PRs targeting `main` require:
1. **Passing CI Pipeline (`ci-gate`):**
   - Rust format check (`cargo fmt --check`)
   - Rust clippy with zero warnings (`cargo clippy -- -D warnings`)
   - Workspace test suite (`cargo test --workspace`)
   - Next.js dashboard lint, typecheck, and build
   - TypeScript SDK lint, typecheck, build, and tests
   - Python SDK ruff format/check, mypy, and pytest
   - Shell script & Docker compose validation
   - Conventional Commit PR title validation
2. **Review Approval:** At least one approving code review from repository maintainers.
3. **Up-to-Date Branch:** The branch must be rebased or up-to-date with latest `main`.
4. **Linear Git History:** Commits are merged using standard rebase or squash-and-merge with clean Conventional Commit messages.

---

## 2. Step-by-Step Contribution Workflow

Follow this procedure to contribute changes:

### Step 1: Fork and Clone
```bash
# Fork the repository on GitHub, then clone your fork:
git clone https://github.com/<your-username>/agentlens.git
cd agentlens

# Add upstream remote
git remote add upstream https://github.com/syntax-error-root/agentlens.git
```

### Step 2: Create a Feature Branch
Branch names must be descriptive and prefixed by change type:
- `feat/feature-name` (New capabilities)
- `fix/bug-description` (Bug fixes)
- `docs/doc-update` (Documentation changes)
- `refactor/subsystem-name` (Internal improvements)

```bash
git checkout -b feat/my-new-feature
```

### Step 3: Local Development & Dependency Setup
Install workspace dependencies:
```bash
make setup
```

Start background infrastructure (PostgreSQL, Redis, MinIO):
```bash
docker compose up -d postgres redis minio
```

Run services locally:
```bash
# Terminal 1: Run AgentLens API (runs auto-migrations automatically)
cargo run --bin agentlens-api

# Terminal 2: Run AgentLens background worker
cargo run --bin agentlens-worker

# Terminal 3: Run Next.js Dashboard
pnpm --filter dashboard dev
```

### Step 4: Run the Pre-PR Quality Verification
Before committing, run the full verification gate locally:

```bash
# Run all workspace format, lint, and test checks:
make check
```

Or execute individual subsystem checks:
```bash
# 1. Rust checks
cargo fmt --all -- --check
cargo clippy --workspace --all-targets --all-features -- -D warnings
cargo test --workspace

# 2. TypeScript / Dashboard checks
pnpm --filter dashboard lint
pnpm --filter dashboard typecheck
pnpm --filter dashboard build
pnpm --filter @agentlens/sdk test

# 3. Python SDK checks
cd sdk/python && uv run ruff check . && uv run mypy src && uv run pytest

# 4. Scripts validation
bash -n scripts/*.sh
./scripts/install.sh --help
```

### Step 5: Commit with Conventional Commits
All commits and PR titles must follow [Conventional Commits](https://www.conventionalcommits.org/):

Format: `<type>(<optional-scope>): <description>`

Examples:
- `feat(api): add model cost estimation endpoint`
- `fix(traces): handle out-of-order parent span arrivals gracefully`
- `docs(install): update agent auto-configuration flags`
- `test(worker): add integration test for outbox retry backoff`

```bash
git add <changed-files>
git commit -m "feat(scope): concise description of the change"
```

### Step 6: Push and Open a Pull Request
Push your topic branch to your fork:
```bash
git push -u origin feat/my-new-feature
```

Open a Pull Request on GitHub against `main`. Fill in the [Pull Request Template](.github/PULL_REQUEST_TEMPLATE.md) completely, including:
- Summary of motivation and changes
- Linked issue (`Fixes #123`)
- Subsystem impact checklist
- Quality gates execution confirmation

### Step 7: CI Execution & Code Review
- The GitHub Actions CI pipeline runs automatically on your PR.
- Monitor check results. If any job fails, click details, fix locally, and push additional commits to your branch.
- Maintainers will review your PR. Address any requested changes promptly.

---

## 3. Architectural Rules & Standards

1. **Strictly `#![forbid(unsafe_code)]`:**
   All code in `crates/` and `binaries/` must enforce `#![forbid(unsafe_code)]`. `unsafe` blocks are rejected.
2. **Layered DAG Architecture:**
   Dependencies must strictly flow downwards through crate layers:
   `Layer 0: Domain` $\rightarrow$ `Layer 1: Foundation` $\rightarrow$ `Layer 2: Business Logic` $\rightarrow$ `Layer 3: Infrastructure` $\rightarrow$ `Layer 4: Applications`.
   Circular or upward dependencies fail review.
3. **Transactional Outbox Authority:**
   All mutations affecting spans and outbox jobs must be committed atomically within a single PostgreSQL transaction (`FOR UPDATE SKIP LOCKED`).
4. **Privacy by Default:**
   Telemetry payload content capture (`capture_content`) must default to `false`. Raw secrets (API keys, authorization headers, passwords) must never be logged or persisted unredacted.
5. **Architectural Decision Records (ADRs):**
   Breaking API changes, schema alterations, new crate additions, or third-party dependency additions must be accompanied by an ADR in `docs/decisions/`.

---

## 4. Useful Makefile Targets

| Command | Action |
| :--- | :--- |
| `make check` | Run full workspace lint, format, and test suite across all languages |
| `make setup` | Install Node.js pnpm and Python uv development environments |
| `make fmt` | Automatically format Rust, TypeScript, and Python code |
| `make lint` | Run Clippy, ESLint, and Ruff linters |
| `make test` | Execute unit and integration tests across all crates and SDKs |
| `make build` | Build release artifacts across backend, dashboard, and SDKs |
| `make install` | Run unified interactive/smart human installer |
| `make install-agent` | Run autonomous agent headless auto-configurator |
| `make clean` | Clean build artifacts (`target/`, `.next/`, `dist/`) |
