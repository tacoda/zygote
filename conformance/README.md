# conformance/ — the acceptance suite (PROPERTIES.md §7)

Runnable against any implementation. Today the only adapter is **jj 0.48** (the
Phase-1 stand-in); when `zygo` exists, point `JJ` at an adapter binary and
re-run. Each `tNN.sh` is acceptance test NN (mapping in MODEL.md §6) and prints
`PASS` or `FAIL: reason`.

## Run

```sh
bash conformance/run.sh          # adapter: jj
```

Exit code is 0 only if all 12 pass. **Gate B:** jj scores 11/12 — the single
expected miss is `t02` (pair-keyed conflict identity: resolving a conflict and
re-joining the same two changes must not re-conflict; jj keys resolutions by
content, so it does). Last run saved in `last-run-jj.txt`.

## Delivery-layer checks (Phase 4 + Gate E)

`bash conformance/delivery.sh` covers what the 12 acceptance tests do not:
the structured intent record (`--why`, `--ref`), conflicts as work items
(`conflict list/assign/close`), content-anchored annotations, the policy/ACL
gate (`E_POLICY_DENIED`), and `query landed-trace`. It shares
`zy/lib.sh` and prints `PASS` or `FAIL: reason`.

## zygod HTTP smoke test (Phase 5)

`bash conformance/zygod.sh` starts `zygod` on a free loopback port with a token
table and checks `GET /v1/version`, `POST /v1/exec`, token → actor attribution
(never from the request), 401/404/400 structured errors, and the policy gate
over HTTP. Prints `PASS` or `FAIL: reason`.
