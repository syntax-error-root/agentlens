## Summary
<!-- Provide a concise description of the change, motivation, and relevant issue links. -->
Fixes #<!-- issue number -->

## Type of Change
- [ ] `feat`: New user-facing feature or API endpoint
- [ ] `fix`: Bug fix
- [ ] `docs`: Documentation updates or additions
- [ ] `refactor`: Internal code structure improvements without breaking changes
- [ ] `perf`: Performance enhancement
- [ ] `test`: Adding or updating test cases
- [ ] `ci`: CI/CD pipeline or build script updates
- [ ] `chore`: Dependency updates, tooling, or housekeeping

## Subsystem Impact
- [ ] Rust Core / API (`crates/`, `binaries/`)
- [ ] Next.js Dashboard (`apps/dashboard/`)
- [ ] Python SDK (`sdk/python/`)
- [ ] TypeScript SDK (`sdk/typescript/`)
- [ ] Integrations (`integrations/`)
- [ ] Scripts / Deployment (`scripts/`, `deployments/`, Docker)

## Pre-Merge Quality Verification Checklist
Before requesting review, ensure the following checks pass locally:

- [ ] My commit messages follow the [Conventional Commits](https://www.conventionalcommits.org/) specification.
- [ ] `cargo fmt --all -- --check` passes with zero formatting errors.
- [ ] `cargo clippy --workspace --all-targets --all-features -- -D warnings` reports zero warnings.
- [ ] `cargo test --workspace` passes cleanly.
- [ ] `pnpm --filter dashboard lint && pnpm --filter dashboard typecheck && pnpm --filter dashboard build` succeeds.
- [ ] `pnpm --filter @agentlens/sdk test` passes.
- [ ] `cd sdk/python && uv run ruff check . && uv run mypy src && uv run pytest` passes.
- [ ] Database migrations (if any) are reversible and tested from an empty database.
- [ ] No secrets, `.env` files, or placeholder production keys are committed.
- [ ] Relevant documentation or ADR in `docs/decisions/` has been updated.
