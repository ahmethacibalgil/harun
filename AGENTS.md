# AGENTS.md - Using `harun` from AI Coding Agents

Use `harun` when a user pastes a browser DevTools **"Copy as cURL"** command (or when standard `curl` gets `403` / WAF challenge pages due to TLS/JA4/HTTP2 fingerprint mismatch).

## 1. Install
- **Prebuilt binary (macOS `arm64`, Linux `x86_64`; no Blood compiler or `sudo` needed):**
  ```sh
  curl -fsSLO https://raw.githubusercontent.com/ahmethacibalgil/harun/main/install.sh
  sh install.sh
  ```
- **From source** (Blood `v0.0.23` + `libtls-client` via `blood-tls-client` `v0.2.1`):
  ```sh
  curl -fsSLO https://raw.githubusercontent.com/ahmethacibalgil/blood-tls-client/v0.2.1/native/fetch_or_build.sh
  chmod +x fetch_or_build.sh
  ./fetch_or_build.sh --install
  blood pkg fetch
  blood build harun.main -o ~/.local/bin/harun
  ```

## 2. Recommended Agent Workflow
Always pass `--json` and `--max-bytes` when invoking `harun` from an agent shell tool so stdout is a single deterministic JSON line and large HTML/binary responses cannot blow up your context window.

### Step A: Inspect without sending network traffic (safe dry run)
```sh
harun --dry-run --json --file request.curl
```
Output (sensitive headers `Authorization`, `Cookie`, `X-Api-Key`, and URL credentials are redacted to `***` by default; pass `--show-secrets` only if explicitly needed):
```json
{"ok":true,"dry_run":true,"method":"POST","url":"https://***@example.com/api","profile":"firefox_135","auto_profile":true,"headers":{"accept":"application/json","authorization":"***","cookie":"***"},"header_order":["accept","authorization","cookie"],"cookie_count":2,"has_body":true,"body_bytes":11,"follow_redirects":false,"insecure":false,"force_http1":false,"without_cookie_jar":true}
```

### Step B: Replay with bounded JSON output
```sh
harun --json --max-bytes 32768 --fail --file request.curl
```
Success response (`exit 0`, or `exit 22` with `"ok":false` when `--fail` triggers on HTTP 4xx/5xx):
```json
{"ok":true,"status":200,"protocol":"HTTP/2.0","profile":"firefox_135","auto_profile":true,"url":"https://example.com/api","target":"https://example.com/api","elapsed_ms":312,"bytes":1024,"truncated":false,"headers":{"Content-Type":["application/json"]},"body_encoding":"utf8","body":"{\"ok\":true}"}
```
- When binary bytes are received (`--raw`), `body_encoding` is `"base64"` if non-UTF-8.
- When `--out <path>` is passed with `--json`, raw bytes are saved to `<path>` and stdout returns `"body_encoding":"file"`, `"body":""`, `"out_path":"<path>"`.
- Sensitive response headers (`Set-Cookie`, `Authorization`, etc.) in `--json` are automatically redacted to `["***"]` unless `--show-secrets` is passed.

### Step C: Discover supported browser profiles
```sh
harun --list-profiles --json
```
Default profile is `auto` (detects Chrome/Firefox/Safari/iOS/Brave/Opera/OkHttp from `sec-ch-ua` and `User-Agent`, falling back to `chrome_154`). Override with `-p <name>` or `-p custom:<upstream_id>`. Unknown profile names fail with `exit 2`.

### Step D: Override a single header without editing the cURL
```sh
harun --json --max-bytes 32768 -H 'Authorization: Bearer new_token' --file request.curl
```

### Step E: Run a WAF/CDN profile matrix & CI policy gate (`v0.2`)
```sh
# Direct URL without cURL wrapper
harun https://example.com --profiles default --expect-consistent --json

# Dry-run plan (shows adapted UAs, sec-ch-ua stripping, and redacted headers; zero network)
harun --profiles default --dry-run --json --file request.curl

# Live 5-profile consistency audit (chrome154, firefox148, safari27_2, okhttp4_android_13, chrome154+h1)
harun --profiles default --expect-consistent --delay-ms 150 --json --file request.curl

# WAF block / spoof verification (--keep-ua retains original Chrome UA across non-Chrome TLS profiles)
harun https://example.com/admin --profiles default --keep-ua --expect-block 403 --json
```
`--json` matrix output includes `policy` (`passed`, `violations`, `consistent_status`, `consistent_redirects`, `consistent_waf_challenge`, `unique_body_hashes`) and per-profile `results` (`status`, `protocol`, `elapsed_ms`, `bytes`, `body_blake3`, `redirect_target`, `waf_challenge`, `waf_headers`). `waf_challenge` checks headers, redirect paths, and the first 16 KiB of body HTML/JS (Cloudflare JS, Akamai Bot Manager, Imperva/Incapsula, AWS WAF captcha, DataDome, PerimeterX). Sensitive request/response headers (`Authorization`, `Cookie`, `Set-Cookie`, `X-Api-Key`) and URL credentials are redacted by default.

### Step F: Spoof check, baseline drift, and `curl -F` multipart (`v0.3.0`)
```sh
# 4-way TLS/UA spoof detection matrix (genuine_chrome must pass; all 3 spoof vectors blocked with --expect-block)
harun https://example.com --spoof-check --expect-block any --json

# Baseline drift check (auto-replays profiles from baseline.json; exit 23 on status, bidirectional WAF challenge, or redirect drift)
harun https://example.com --profiles default --json --out baseline.json
harun https://example.com --compare baseline.json --strict-protocol --json

# Multipart form upload via blood-tls-client v0.2.1 MultipartPart
harun --json -- curl 'https://httpbin.org/post' -F 'field=val' -F 'file=@/tmp/sample.png;type=image/png'
```

## 3. Error Schema & Exit Codes
When `--json` is passed, CLI, parse, I/O, and transport failures still emit a single JSON line on stdout:
```json
{"ok":false,"error_kind":"parse_error","message":"unknown profile 'firefx148'. Valid profiles: ...","exit_code":2}
```

| Exit code | Meaning |
|---|---|
| `0` | Success (HTTP response received, or `--dry-run` / `--list-profiles` / `--help` / `--version` ok) |
| `1` | Transport, timeout, FFI, or file I/O error |
| `2` | CLI flag error, invalid profile, cURL parse error, or unreadable input file |
| `22` | HTTP `4xx` / `5xx` when `--fail` is set (matches `curl --fail`) |
| `23` | Matrix policy, `--spoof-check` (including `baseline_blocked`), or `--compare` drift violation |

## 4. Safety Rules for Agents
- Prefer `--dry-run --json` before replaying mutating (`POST`/`PUT`/`PATCH`/`DELETE`) requests unless the user explicitly asked to execute them.
- Always set `--max-bytes` (e.g. `32768` or `65536`) or `--out <path>` when response size is unknown.
- Never pass `--show-secrets` unless debugging auth locally with user consent.
- If Go and Blood signal handlers conflict on the host, prefix with `BLOOD_BACKTRACE=0`.
