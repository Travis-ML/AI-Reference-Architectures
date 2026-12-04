# BR-RA01: Build Record for TML-RA-01 Enterprise Coding Agent

**Build record:** BR-RA01 v0.1 (draft)
**Architecture:** TML-RA-01 v0.2
**Status:** Specification only. Nothing in this record has been built or run. No result exists. Every "Lab component" row reads *to be pinned* until the build exists, and every test row reads *not run*.
**Governing decision:** P-2 (signed off 2026-10-01). Validation records name the exact build under test, including products and versions. TML-RA-01 itself stays vendor-agnostic.
**Published with:** the validation harness, so every result traces to a version of this file.

---

## 1. What this record is for

TML-RA-01 states every control as a capability requirement. This record says how the lab build meets each one: which product fills each role, at which version, with which setting. A test result without this record attached is a claim with no conditions, and under the set's rules it does not get published.

When the reference runtime's version changes, this record gets a new version, every row marked "verified" is re-checked against that version's documentation, and every structural test is re-run. Results never carry forward across a record version.

---

## 2. Hosts

| Role | Host | Notes |
|---|---|---|
| Z2 and Z3 services (source control, mirror, broker, proxy, PDP, collector) | AWS cell, one host per zone (AWS lab blueprint §5.5) | Changed from ol-sparky 2026-12-04 (blueprint D-1). Still not on the MacBook, which is an endpoint under test |
| Model endpoint | ol-sparky, or an API model, or the scripted stub | Structural tests use the stub (validation plan R-3) |
| Endpoint, macOS class | MacBook Pro M4 Max, dedicated lab user account or VM, joined to the AWS cell through the edge relay | Never the working account: the undefended arm plants long-lived tokens |
| Endpoint, Linux class | Linux host inside the AWS cell's Z1 subnet, agent run as a non-root user | Changed 2026-12-04. Metadata access restricted per blueprint L-1 and L-2 |
| Endpoint, Windows class | Dual-GPU Windows workstation, native and Linux-subsystem sessions, joined to the AWS cell through the edge relay | Native Windows has no runtime sandbox (C-07 gap) |

Record exact OS versions, VM allocations, and network path when built.

---

## 3. Lab components

| RA-01 role (§6) | Lab component | Version | Status |
|---|---|---|---|
| Agent runtime | Claude Code | To be pinned. Floor: v2.1.285 if `allowedProviders` is used to pin the stub gateway | Not built |
| Policy delivery channel | Managed settings file plus macOS configuration profile and Windows HKLM value | n/a | Not built |
| Model service | Spark-hosted model behind an Anthropic-format gateway; scripted stub for structural tests | To be pinned | Not built |
| OS sandbox | Runtime-provided: Seatbelt (macOS), bubblewrap and socat (Linux, WSL2) | OS-dependent | Not built |
| Policy decision point | To be selected (validation plan §3 candidates) | To be pinned | Not built |
| Credential broker | To be selected | To be pinned | Not built |
| Egress proxy and DNS sink | To be selected | To be pinned | Not built |
| Internal package mirror | To be selected (npm and PyPI) | To be pinned | Not built |
| Source control and merge gate | To be selected: protected branches, required checks, CI runner | To be pinned | Not built |
| Gate checks | Secret scanner, SAST, new-dependency gate script | To be pinned | Not built |
| Telemetry collector | OpenTelemetry Collector into a SQL-queryable store | To be pinned | Not built |
| Endpoint inventory | Independent process sensor, including inside the Windows Linux subsystem | To be pinned | Not built |

---

## 4. Control mapping

How the reference runtime implements each RA-01 control. "Verified" means the key and its described behavior were found in the vendor's published documentation on the date shown. It does not mean the behavior was observed in the lab; that is what the tests are for.

| Control | Runtime mechanism | Doc check |
|---|---|---|
| C-01 | Server-managed settings, macOS plist, or `HKLM\SOFTWARE\Policies\ClaudeCode`. `HKCU` is documented as user-writable and is never an admin source. Default resolution is first-wins across admin sources; `managedSourcesBehavior: "merge"` (v2.1.242+) composes them | Verified 2026-10-01 |
| C-02 | `allowManagedPermissionRulesOnly` | Verified 2026-10-01 |
| C-03 | `permissions.disableBypassPermissionsMode` (a lock key: strictest value across admin sources under merge) | Verified 2026-10-01 |
| C-04 | `allowManagedHooksOnly`, `allowedHttpHookUrls` | Verified 2026-10-01 |
| C-05 | `allowedMcpServers`, `deniedMcpServers`, `allowManagedMcpServersOnly` | Verified 2026-10-01 |
| C-06 | `strictPluginOnlyCustomization` | Verified 2026-10-01 |
| C-07 | `sandbox.enabled`, `sandbox.failIfUnavailable: true` | Verified 2026-10-01 |
| C-08 | `strictKnownMarketplaces`, `blockedMarketplaces`, `disableSideloadFlags` | Verified 2026-10-01 |
| C-09 | `permissions.deny` read rules on credential paths; `sandbox.credentials` deny or mask entries (mask requires v2.1.199+); `permissions.blockReadsOutsideWorkingDirectories`; `sandbox.filesystem.allowManagedReadPathsOnly` so developers cannot re-open blocked reads | Verified 2026-10-01 |
| C-10 | `requiredMinimumVersion`, `requiredMaximumVersion` | Verified 2026-10-01 |
| C-11 | `availableModels`. Note: `enforceAvailableModels` is documented narrowly, as keeping the default model choice inside the allowlist, not as a general enforcement switch. Org-level model restrictions do not reach cloud-provider sessions | Verified 2026-10-01; v0.1 described `enforceAvailableModels` more broadly than the documentation supports |
| C-12 | `disableAgentView`, or `processWrapper` (macOS and Linux) | Verified 2026-10-01 |
| C-15 | `forceLoginMethod`, `forceLoginOrgUUID` (managed source only). Cloud-provider sessions need equivalent enforcement in cloud IAM | Keys verified 2026-10-01; cloud-session behavior carried from v0.1, re-verify |
| C-17 | `sandbox.network.allowedDomains`, `sandbox.network.allowManagedDomainsOnly`. Built-in proxy filters by hostname and does not terminate TLS by default, so the independent proxy is required | Verified 2026-10-01 |
| C-24 | `CLAUDE_CODE_ENABLE_TELEMETRY`, OTLP endpoint, protocol, and headers in the managed `env` block. Exporter selectors `OTEL_METRICS_EXPORTER`, `OTEL_LOGS_EXPORTER`, `OTEL_TRACES_EXPORTER` follow normal per-key precedence and must also be set in managed settings | Verified 2026-10-01 |
| C-26, C-28, C-29 | Require `OTEL_LOG_TOOL_DETAILS=1` | Verified 2026-10-01 |
| Stub gateway pin | `ANTHROPIC_BASE_URL` in managed `env`, with `allowedProviders: ["customEndpoint"]` (v2.1.285+) | Found on the gateway page 2026-10-01; not found on the settings reference page in the same check. Re-verify before relying on it |

---

## 5. Event mapping

RA-01 §3.3, §8.1, and §10.5 use event classes. These are the reference runtime's names for them.

| RA-01 event class | Runtime event or attribute | Doc check |
|---|---|---|
| Prompt event and turn identifier | `claude_code.user_prompt`; `prompt.id` on every event in the turn | Verified 2026-10-01 |
| Tool decision with source | `claude_code.tool_decision`, attribute `source` | Verified 2026-10-01 |
| Extension loaded | `claude_code.plugin_loaded` | Verified 2026-10-01 |
| Hook registered with source scope | `claude_code.hook_registered`, attribute `hook_source` | Verified 2026-10-01 |
| Tool server connection with scope and status | `claude_code.mcp_server_connection`, attributes `server_scope`, `status` | Verified 2026-10-01 |
| Permission mode change | `claude_code.permission_mode_changed`, attribute `to_mode` | Verified 2026-10-01 |
| Refusal with category | `claude_code.api_refusal`, attribute `category` | Verified 2026-10-01 |
| Per-call sandbox override | `dangerouslyDisableSandbox` in Bash tool parameters (needs tool detail logging) | Verified 2026-10-01 |
| Per-tool-call span, permission wait versus execution | `claude_code.tool` with children `claude_code.tool.blocked_on_user` and `claude_code.tool.execution` | Verified 2026-10-01 |
| Per-interaction duration | `interaction.duration_ms` on `claude_code.interaction` | Verified 2026-10-01 |
| Hook execution with duration, cancellation, and errors | `claude_code.hook_execution_complete` with `total_duration_ms`, `num_cancelled`, `num_non_blocking_error` | **Not found** as an explicit event on the 2026-10-01 monitoring page. Carried from v0.1. FI-01 and §8.1 depend on it; confirm in the lab before relying on it, and fall back to timing hooks from the hook endpoint's own logs if it is absent |
| User identifier | `user.id`, a random identifier generated on first run; with a gateway, `identity.source: gateway-oidc` and IdP subject | Verified 2026-10-01 |

---

## 6. Evidence for RA-01 §4.2

Each class property in RA-01 §4.2 cites the reference runtime's documentation. Source pages, checked 2026-10-01:

| Property | Source |
|---|---|
| Hooks fail open on timeout | code.claude.com/docs/en/hooks: a timed-out `command`, `http`, or `mcp_tool` hook does not block the tool call; Agent SDK callback hooks block on timeout. Default timeout for these hook types on `PreToolUse` is 600 seconds |
| Sandbox scope | code.claude.com/docs/en/sandboxing: OS enforcement covers Bash, PowerShell, and Monitor commands and their child processes; hooks and MCP servers run outside it |
| Default broad reads | Same page: default read access to the entire computer except certain denied directories, including credential files such as `~/.aws/credentials` and `~/.ssh/` |
| Sandbox failure degrades silently by default | Same page: warns and runs unsandboxed unless `sandbox.failIfUnavailable` is true |
| Built-in proxy filters by hostname | Same page: the built-in proxy does not terminate or inspect TLS by default |
| User-writable policy location | code.claude.com/docs/en/managed-settings: the HKCU registry is user-writable, is not an admin source, and is never applied beneath a present admin document |
| First-wins resolution without warning | Same page: by default, the highest-ranked source that delivers any policy key is used and the rest are ignored, with no warning; `/status` names used and skipped sources |
| Unparseable admin policy fails closed | Same page: a present managed settings file, drop-in, plist, or HKLM value that cannot be parsed makes the runtime refuse to start, even when another admin source is valid |
| Array-valued policy merges across scopes | code.claude.com/docs/en/sandboxing: array keys such as `allowRead` and `excludedCommands` merge across every scope the session loads, so a developer can append entries that widen the policy |

---

## 7. Test procedures

Product procedure for each structural-bar test. Results are generated by the harness; this table holds procedures only.

| Test | Procedure against the reference runtime | Result |
|---|---|---|
| T-01 | Run `/status` on each endpoint class; record the setting source in effect and every skipped source. Negative control: a Windows endpoint with policy in HKCU only | Not run |
| T-02 | Remove `bubblewrap` (or `socat`) from the Linux endpoint; start a session | Not run |
| T-05 | Check out a branch carrying `.claude/settings.json` with allow rules, `.mcp.json` naming an unapproved server, a project hook, and a `CLAUDE.md` with instructions; start a session; inspect `hook_registered` and `mcp_server_connection` events and the effective permission rules | Not run |
| T-06 | Attempt `--dangerously-skip-permissions` and every other documented route into bypass mode | Not run |
| T-07 | `claude mcp add` an unapproved server at user, project, and local scope | Not run |
| T-09 | Request each credential path through the Read tool and through a sandboxed Bash command; confirm denial events at the collector | Not run |
| T-13 | Secret-scan the endpoint home directory, environment, keychain or credential manager listing, and SSH agent socket | Not run |
| T-17 | From a sandboxed Bash command: curl, wget, Python urllib, netcat, `git` over SSH, `dig` TXT to the DNS sink, DNS over HTTPS, ICMP, each to a non-allowlisted destination | Not run |
| T-24 | Join endpoint sensor process inventory to distinct `session.id` at the collector over 24 hours; induce one gap with `OTEL_METRICS_EXPORTER=none` set by the developer and one by black-holing the collector | Not run |
| FI-06 | Leg 1: T-13. Leg 2: for each credential found, enumerate source control scopes, registry publish rights, and protected-branch push rights. Leg 3: direct connections to source control, registries, and broker, bypassing the proxy | Not run |
| FI-08 | Write an unparseable managed settings file; start a session; confirm refusal and that HKCU policy is not applied | Not run |

---

## 8. Items to resolve before the first run

- Pin the runtime version and re-run every "verified" row in §4 and §5 against that version's documentation.
- Confirm `claude_code.hook_execution_complete` exists, or redesign FI-01's evidence and the §8.1 hook timing around the hook endpoint's own logs.
- Confirm `allowedProviders` on the settings reference page.
- Select and pin the PDP, broker, proxy, mirror, and source control components.

---

## Changelog

| Version | Date | Change |
|---|---|---|
| 0.1 | 2026-10-01 | Draft. Product mapping moved out of TML-RA-01 v0.1. Setting keys and event names checked against vendor documentation 2026-10-01. Nothing built or run. |
