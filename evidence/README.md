# evidence/

Raw outputs captured during testing, supporting the claims in `docs/` and `tests/`.

| File | Supports |
|---|---|
| `ledger-samples.md` | T13/T14 (billing): thread-grant JSON structure, spend ledger entries with exact token counts, promo pricing id |
| `wrapper-argv-sample.log` | T08 (delegate → orchestrator): the argv contract as received by the wrapper |

## Hygiene

- No grant tokens (`sig_…`), no API tokens (`oa_pat_…`), no passwords appear in these files. Thread-grant GET responses do not contain tokens; mint responses (which do) were never saved to disk.
- Thread IDs and objectives are from the author's own dark-visibility test threads.
