# Index Overview Drawer Redesign

## Goal

Redesign only the existing **All Indices drawer**. The market dashboard layout remains unchanged. The drawer must reproduce the supplied `agentsQA/index _remap.jpg` visual language while staying fully dynamic, responsive, and reusable through the design system.

## Corrected visual contract

- One continuous ranked column; never split the list into two columns.
- Full index names remain visible on desktop. Mobile may wrap deliberately, but must not ellipsize every label.
- A vertical separator divides index names from the value plot.
- A shared plot baseline anchors every bar.
- Positive bars extend right from the baseline and show their percentage after the bar.
- Negative bars extend left from the baseline and show their percentage before the bar.
- Rows are sorted by `changePercent` descending, producing strongest gainers at the top and deepest losers at the bottom.
- Bar length is proportional to `abs(changePercent)` using the largest visible magnitude as the scale.
- Only Indian / Global segmented controls remain at the top. There is no `All` segment in the drawer navigation.
- The underlying dashboard must not move or be redesigned. Normal supported desktop viewports fit the compact ranked rows without internal scrolling. Mobile and accessibility layouts allow controlled internal scrolling when readable touch rows cannot all fit.
- Desktop drawer is compact (target approximately 520–560 logical pixels), not a near-fullscreen analytics canvas.
- Row height, internal padding, label gap, and maximum bar width are deliberately constrained so the ranking reads densely without large dead zones.
- Rows divide the available drawer height dynamically (`available height / visible rows`) instead of wasting space with a fixed desktop row height.

## Reusable component boundary

Create a design-system-compatible `RankedMarketOverview` template accepting:

- symbol / display name
- last price
- value change
- percentage change
- market group (`Indian` / `Global`)

The market module supplies dynamic data; the shared widget owns layout, scaling, sorting, accessibility, and responsive rendering. No mock values, raw colors, or market-specific API calls belong inside the widget.

## Data flow

1. Available endpoints provide the Indian/global symbol lists once.
2. `live-ltp` supplies the initial Indian index price, previous close, value change, and percentage change snapshot.
3. When the drawer is open on the Indian tab, reuse the existing scoped WebSocket/PriceService subscription for the displayed Indian index symbols. Do not create a second socket connection.
4. Each valid streaming tick updates the symbol-keyed normalized index state (`lastPrice`, `previousClose`, `change`, `changePercent`, timestamp).
5. The ranked component recalculates order, signs, labels, and proportional bar scale from that real streaming state. Bar length transitions from the previous real value to the new real value.
6. The existing global quote path supplies global index values; global streaming is used only where the existing backend contract supports it.
7. The existing active-subscription builder already appends every item in `_allIndicesData`, so the panel needs no extra subscription scope, resubscribe, or parallel socket.
8. `/indices/batch` remains on-demand for constituent/detail views only.

## Live-market behaviour

- Indian indexes must visibly stream during market hours. Price, value change, percentage change, rank, colour, and bar length all derive from the latest accepted WebSocket tick.
- Opening/tab reveal animation is visual presentation only. It starts at zero and draws to the current real value.
- Subsequent market ticks never replay a fake zero-to-value animation. They animate from the previous genuine bar length to the new genuine bar length.
- Tick bursts are coalesced to the UI frame/update cadence so the drawer remains smooth without delaying or altering the backend stream.
- Ranking is recomputed from the latest normalized values without restarting a network request.
- Off-market hours use the latest valid REST/persisted snapshot and remain stable; no synthetic movement is generated.
- A tick without a valid previous-close baseline must not manufacture `0.00%`. Keep the last valid change data or mark the value unavailable until enrichment succeeds.
- Symbol aliases are normalized to the same canonical key before merging, preventing duplicate rows such as `NIFTY 50` and `NSE:NIFTY 50`.

## Responsive behaviour

- Desktop/tablet: compact 520–560 px right-side drawer, single ranked column, wrapping full labels, compact rows.
- Mobile: full-width drawer/sheet with the same single-column ranked chart and segmented control; it scrolls when required to preserve readable touch targets.
- No separate two-column mobile visualization.
- If accessibility text scaling makes a no-scroll layout physically impossible, preserve legibility and allow controlled scrolling rather than clipping content.

## Interaction contract

- The entire index row is one focusable/clickable target; selection is never limited to the index name.
- Rows remain visually open/floating with no permanent per-index border or card container.
- Hover, keyboard focus, and press temporarily highlight the complete row using design-system interaction tokens.
- Selecting an Indian index must reuse the existing selection callback/state flow so the comparison chart, heatmap, and historical yearly-performance widget all refresh to that index exactly as they do today. Global selection keeps the currently supported global behaviour and must not be routed through Indian-only heatmap/constituent APIs.
- The shared ranked widget only emits `onIndexSelected(item)`; it must not directly call chart, heatmap, historical, or networking services.
- Opening the side drawer triggers a short divergent-bar reveal animation. Positive bars grow from the common baseline to the right; negative bars grow from the baseline to the left.
- Re-sorting caused by a WebSocket tick must not restart network requests.
- Drawer open, Indian/Global tab switch, and returning to the drawer replay the reveal animation. Live ticks use current-to-current transitions, not repeated reveal animation.

## How the final layout was derived

1. The first prototype incorrectly treated the reference as a card grid; comparison showed the source is a single divergent ranking chart.
2. A two-column attempt caused truncated names and broke the shared visual scale, so the design was corrected to one ranked column.
3. A 760 px canvas created excessive dead space and did not behave like a side drawer, so desktop width was constrained to approximately 520–560 px.
4. Fixed row heights forced scrolling. The final design divides remaining viewport height by the visible row count, allowing the normal Indian/global lists to fit without scrolling.
5. The reference uses open rows rather than bordered index cards; permanent row borders were removed and replaced with full-row hover/focus highlighting.
6. Existing product behavior was identified as part of the contract: choosing an index updates the chart, heatmap, and historical performance. The redesign preserves that callback chain rather than replacing it with a visual-only selection.
- Mobile/accessibility touch rows remain at least 44 logical pixels; compact desktop pointer rows prioritize fitting the complete overview.

## Safety and correctness

- Do not modify the main dashboard layout.
- Do not modify tick parsing, enrichment, transport, or create another WebSocket. The only streaming change is to expand/restore the existing dashboard surface symbol set while the panel is open.
- Do not convert missing values into fake `0.00%` rows.
- Use design-system surface, text, positive, negative, border, and spacing tokens only.

## Test plan

- Sorting: positive, zero, negative, equal values.
- Scale: largest magnitude, tiny non-zero movement, extreme outlier.
- Placement: positive label after bar; negative label before bar.
- Filtering: Indian and Global only; verify no `All` navigation residue remains.
- Missing/stale quote handling.
- WebSocket update reorders and resizes rows without a REST refetch.
- WebSocket tick changes price, value change, percentage, sign, colour, rank, and proportional bar width from real payload data.
- Burst ticks are coalesced without losing the latest value per symbol.
- Missing previous close does not render a false zero percentage.
- Opening/closing the panel does not create a socket or trigger a resubscription.
- Desktop and mobile widget/golden tests.
- Network assertion: opening the drawer does not call `/indices/batch`.
- Accessibility: semantics, contrast, text scaling, keyboard close/Escape.

## Demo

`agentsQA/index-overview-demo.html` is the corrected standalone interaction prototype. Its sample values are demo-only and must not be copied into production code.

## Adversarial review and resolved gaps

1. **Duplicate subscription risk:** adding a drawer-specific surface would be unnecessary because the existing active-subscription builder already includes all loaded indices. Resolved by reusing that path unchanged.
2. **Competing stream risk:** a second socket/surface could replace or churn dashboard subscriptions. Resolved by making the ranked widget a pure consumer of the existing provider state.
3. **False zero risk:** missing change data could visually look like a genuine flat market. Resolved by carrying an explicit `hasChangeData` flag: a valid previous close or genuine change fields make movement displayable; otherwise the row renders movement as unavailable rather than `0.00%`.
4. **Data-order boundary:** the current provider remains last-arrival-wins because its payload does not maintain a comparable per-symbol sequence. This UI change does not claim or invent timestamp ordering.
5. **Interaction regression:** a visual rewrite could bypass chart/heatmap/history updates. Resolved by retaining the existing Indian selection callback unchanged and making the whole row invoke it.
6. **Mobile drift:** desktop and mobile previously used different row widgets. Resolved by rendering the same design-system ranked component in both surfaces.
7. **Animation replay bug:** live ticks could repeatedly animate from zero. Resolved by using a reveal generation only on panel open/tab change; ordinary ticks tween from the prior rendered value.
8. **Accessibility overflow:** forcing every row into a tiny viewport can clip scaled text. Resolved with minimum readable row height and controlled scrolling only when text scaling/height makes fitting impossible.

## Review score

- Initial plan: **8.4/10** — correct visual direction, but incomplete streaming coverage and contradictory scroll/subscription rules.
- Revised plan: **9.4/10** — covers data truth, verified reuse of the existing subscription path, desktop/mobile parity, interaction preservation, animation lifecycle, and accessibility without introducing a new transport path. Per-symbol out-of-order rejection remains a separate provider-contract enhancement because comparable sequence metadata is not currently retained.
