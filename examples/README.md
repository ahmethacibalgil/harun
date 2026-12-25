# Examples

Ready-to-run DevTools-style `.curl` files you can test immediately with `harun`:

| File | Command | What it tests |
|---|---|---|
| [`fingerprint-chrome.curl`](fingerprint-chrome.curl) | `harun -f examples/fingerprint-chrome.curl -v \| jq '.tls.ja4, .http2.akamai_fingerprint_hash'` | Auto-detects `chrome_133` from `sec-ch-ua` and verifies live JA4 + HTTP/2 fingerprint. |
| [`fingerprint-firefox.curl`](fingerprint-firefox.curl) | `harun -f examples/fingerprint-firefox.curl -v \| jq '.tls.ja4, .http2.akamai_fingerprint_hash'` | Auto-detects `firefox_135` from `User-Agent` and returns a distinct Firefox JA4 + H2 hash. |
| [`post-json-cookies.curl`](post-json-cookies.curl) | `harun -f examples/post-json-cookies.curl -H 'Authorization: Bearer fresh_token' --dry-run --json` | Preserves raw `cookie` header position, overrides auth token via `-H`, redacts secrets in `--dry-run --json`. |
| [`binary-png.curl`](binary-png.curl) | `harun -f examples/binary-png.curl --out /tmp/sample.png -v` | Auto-detects `safari_27_2` and downloads raw PNG bytes without UTF-8 corruption. |
| [`query-and-auth.curl`](query-and-auth.curl) | `harun -f examples/query-and-auth.curl --json --max-bytes 4096` | Tests `-G --data-urlencode` query encoding + `-u` Basic Auth + bounded agent `--json` output. |
