# Index Overview Drawer TODO

## Review gate

- [x] Verify current drawer, bottom-sheet, ranked model, provider, LTP client, history cache, and timeframe flow.
- [x] Update the working HTML demo with value, signed change, bounded live bars, and timeframe behaviour.
- [x] Complete adversarial review and corner-case matrix.
- [x] Product/tech-owner review of `PLAN.md` and the working demo.

## Implementation (after approval)

- [x] Add boundary-free `lastPrice (±valueChange)` rendering to the shared ranked row using design-system tokens.
- [x] Make bar width bounded, latest-tick-wins, and reduced-motion aware.
- [x] Preserve the single application `GlobalTimeFrameBar`; do not add a production drawer-only timeframe control.
- [x] Keep `1D` movement sourced from enriched live state.
- [x] Derive non-1D baselines from existing symbol/range history and cache them by canonical symbol + timeframe.
- [x] Recompute non-1D change/percentage on each LTP tick without an API call.
- [x] Guard rapid timeframe switches with request generation and active-range validation.
- [x] Render pending/unavailable movement honestly when range history is missing or invalid.

## Verification

- [x] Add provider tests for 1D, non-1D, cached baseline, missing history, and stale async responses.
- [x] Add shared-widget tests for value/change formatting, signs, bounded bars, full-row selection, and reduced motion.
- [x] Add desktop drawer and mobile sheet coverage.
- [x] Assert no extra socket, no `/indices/batch`, and no historical request per streaming tick.
- [x] Run formatter and `flutter analyze` with zero errors, warnings, or lints.
- [x] Let the user test locally before any commit or push.
- [x] Review desktop Indian indices carousel plan and sync local branch with remote develop.
- [x] Reuse the mobile strip for desktop and cover automatic motion, bidirectional mouse drag, card selection and bounded sparkline requests in widget tests.
- [ ] Verify full live roster subscription capacity and inspect network behavior in the deployed desktop dashboard.
- [ ] Verify keyboard, trackpad, hidden tab and mobile behavior in the browser.
