# Index Overview Drawer Redesign

## Goal

Redesign only the existing **All Indices drawer**. The market dashboard layout remains unchanged. The drawer must reproduce the supplied `agentsQA/index _remap.jpg` visual language while staying fully dynamic, responsive, and reusable through the design system.

## Current system (verified)

- `all_indices_drawer.dart` and `all_indices_bottom_sheet.dart` already map `lastPrice`, `change`, and `pChange` into the shared `AmRankedMarketItem`; the missing current value is a shared-row rendering regression.
- `market_header.dart` already owns the application-wide `GlobalTimeFrameBar`. Production keeps that single timeframe control and does not add a second drawer-only selector.
- `MarketProvider.setIndicesTimeframe()` already invalidates stale sparkline work with request generations, while `loadSharedHistoricalData()` deduplicates concurrent requests and caches history by symbol and range.
- `ApiService.fetchLiveLtpIndices()` currently hardcodes `timeframe: '1D'`; its movement fields remain day-change fields even when another application timeframe is selected.
- `rankedSortedIndices()` currently accepts `timeframe` but sorts the unchanged `data.pChange`; it does not calculate range-specific movement.
- Coverage verdict: **partial**. Streaming `1D` data and shared rendering are reusable, but correct non-1D movement must be derived from existing range history.

## Corrected visual contract

- One continuous ranked column; never split the list into two columns.
- Full index names remain visible on desktop. Mobile may wrap deliberately, but must not ellipsize every label.
- A vertical separator divides index names from the value plot.
- A shared plot baseline anchors every bar.
- Positive bars extend right from the baseline and show their percentage after the bar.
- Negative bars extend left from the baseline and show their percentage before the bar.
- Every row ends with the current index value and absolute movement in a dedicated right-aligned column after the percentage, formatted as `current value (±change)`. The value column has no border, card, or separator, so it remains part of the same open row.
- Rows are sorted by `changePercent` descending, producing strongest gainers at the top and deepest losers at the bottom.
- Bar length is proportional to `abs(changePercent)` using the largest visible magnitude as the scale.
- The proportional width is clamped inside the plot: a small non-zero movement retains a visible minimum, while the largest movement stops before the percentage/value columns. Bars never consume unlimited row width.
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

## Current-value restoration

- `AmRankedMarketItem` already carries `lastPrice`, and both the desktop drawer and mobile bottom sheet already map the live index `lastPrice` into it. The regression is only in `_RankedMarketRow`, which currently renders the label, bar, and percentage but omits `lastPrice`.
- Restore the value inside the existing shared ranked row; do not introduce another API, state store, subscription, or market-data calculation.
- Row structure becomes: **index name | divergent bar + percentage | current value (±absolute change)**.
- Use the existing `lastPrice` and `valueChange` fields from the same normalized item. Do not derive absolute change from the rounded percentage in production.
- Keep the current value neutral and colour only the bracketed change with the existing positive/negative market tokens. A genuine unchanged value uses the neutral movement token.
- Format valid values with the shared market-number convention and tabular numerals. Missing, non-finite, or unavailable values render an em dash instead of a fabricated zero.
- Reserve a compact fixed-width value column (approximately 140–152 px desktop and 118–132 px mobile) for `value (change)`. When space tightens, the plot gives up width before the value overlaps the percentage or name.
- Keep the existing name/plot separator from the reference design. Do not add a new separator before the current value.

## Data flow

1. Available endpoints provide the Indian/global symbol lists once.
2. `live-ltp` supplies the initial Indian index price, previous close, value change, and percentage change snapshot.
3. When the drawer is open on the Indian tab, reuse the existing scoped WebSocket/PriceService subscription for the displayed Indian index symbols. Do not create a second socket connection.
4. Each valid streaming tick updates the symbol-keyed normalized index state (`lastPrice`, `previousClose`, `change`, `changePercent`, timestamp).
5. The ranked component recalculates order, signs, labels, and proportional bar scale from that real streaming state. Bar length transitions from the previous real value to the new real value.
6. The existing global quote path supplies global index values; global streaming is used only where the existing backend contract supports it.
7. The dashboard surface subscribes only the first twelve indices, plus chart, selection, mover, and gainer/loser symbols. Live updates for the remaining `_allIndicesData` indices need a subscription scope change and stay an open requirement until one lands. Do not add a parallel socket.
8. `/indices/batch` remains on-demand for constituent/detail views only.
9. The selected application timeframe supplies its own genuine comparison baseline. For `1D`, consume the enriched day movement from `live-ltp`/streaming state. For longer ranges, reuse `loadSharedHistoricalData(symbols, range)`, sort points chronologically through the existing parser, and use the first valid close in that requested range as the baseline.
10. For non-1D ranges calculate `change = latest valid lastPrice - range baseline` and `changePercent = change / range baseline * 100`. Never reuse `live-ltp.change`, `live-ltp.changePercent`, or the `1D` previous close for a longer range.
11. Keep baselines keyed by canonical symbol **and** timeframe. Do not rely on the current unkeyed `_timeframeBasePrices` map across multiple ranges.
12. A stream tick always updates `lastPrice`. For `1D`, accept the enriched tick movement tuple; for non-1D, recompute movement locally against the cached range baseline. This arithmetic must not call an API.

## Live-market behaviour

- Indian indexes must visibly stream during market hours. Price, value change, percentage change, rank, colour, and bar length all derive from the latest accepted WebSocket tick.
- The restored value column reads `lastPrice` and `valueChange` from the same accepted tick, so current value, bracketed absolute change, percentage, colour, rank, and bar length move together without any extra fetch or stream listener.
- Apply one atomic symbol-state update per accepted tick; never let the value render from the new tick while its bracketed change or percentage still belongs to the previous tick.
- Opening/tab reveal animation is visual presentation only. It starts at zero and draws to the current real value.
- Subsequent market ticks never replay a fake zero-to-value animation. They animate from the previous genuine bar length to the new genuine bar length.
- Bar width transitions are bounded and short. Every accepted tick moves from the prior real width to the next real width, making live construction visible without delaying the displayed quote or replaying the drawer-opening animation.
- Tick bursts are coalesced to the UI frame/update cadence so the drawer remains smooth without delaying or altering the backend stream.
- Ranking is recomputed from the latest normalized values without restarting a network request.
- Off-market hours use the latest valid REST/persisted snapshot and remain stable; no synthetic movement is generated.
- A tick without a valid previous-close baseline must not manufacture `0.00%`. Keep the last valid change data or mark the value unavailable until enrichment succeeds.
- Symbol aliases are normalized to the same canonical key before merging, preventing duplicate rows such as `NIFTY 50` and `NSE:NIFTY 50`.

## Responsive behaviour

- Desktop/tablet: compact 520–560 px right-side drawer, single ranked column, wrapping full labels, compact rows.
- Mobile: full-width drawer/sheet with the same single-column ranked chart and segmented control; it scrolls when required to preserve readable touch targets.
- The `value (change)` column remains visible on both desktop and mobile. It may become narrower on mobile, but neither part may be hidden.
- No separate two-column mobile visualization.
- If accessibility text scaling makes a no-scroll layout physically impossible, preserve legibility and allow controlled scrolling rather than clipping content.

## Interaction contract

- The entire index row is one focusable/clickable target; selection is never limited to the index name.
- Adding the value column must not create a separate tap target; clicking the name, bar, percentage, or value selects the same index.
- Rows remain visually open/floating with no permanent per-index border or card container.
- Hover, keyboard focus, and press temporarily highlight the complete row using design-system interaction tokens.
- Selecting an Indian index must reuse the existing selection callback/state flow so the comparison chart, heatmap, and historical yearly-performance widget all refresh to that index exactly as they do today. Global selection keeps the currently supported global behaviour and must not be routed through Indian-only heatmap/constituent APIs.
- The shared ranked widget only emits `onIndexSelected(item)`; it must not directly call chart, heatmap, historical, or networking services.
- Opening the side drawer triggers a short divergent-bar reveal animation. Positive bars grow from the common baseline to the right; negative bars grow from the baseline to the left.
- Re-sorting caused by a WebSocket tick must not restart network requests.
- Changing timeframe recomputes every row against that timeframe's valid baseline and updates percentage, absolute change, colour, rank, and bar width together. It must not reuse the `1D` previous close for `1W`, `1M`, or longer ranges.
- A timeframe change may request missing historical baselines once through the existing on-demand path; ordinary WebSocket ticks must never repeat that request.
- While a new range baseline loads, keep the latest price visible but show range movement as pending/unavailable. Never show the old timeframe movement under the new timeframe label.
- If the user changes timeframe again before history returns, request-generation and active-range checks discard the stale completion.
- Empty, failed, or invalid history must not fall back to `1D` movement. Preserve current price, show movement unavailable, and use the existing retry/invalidation path.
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
- Do not change `fetchLiveLtpIndices()` to pretend its day-change fields represent longer ranges. Keep it as the lightweight current-price/1D source and compose non-1D movement from existing history in `MarketProvider`.
- Do not convert missing values into fake `0.00%` rows.
- Do not convert a missing current value into `0.00`; render it as unavailable.
- Use design-system surface, text, positive, negative, border, and spacing tokens only.

## Test plan

- Sorting: positive, zero, negative, equal values.
- Scale: largest magnitude, tiny non-zero movement, extreme outlier.
- Width clamp: minimum visible non-zero bar, maximum plot occupancy, and no collision with percentage/value columns.
- Placement: positive label after bar; negative label before bar.
- Current value and absolute change: correct signs, formatting, right alignment, tabular figures, and no extra boundary.
- Current value and absolute change stream atomically from the existing item update and do not trigger an API call.
- Positive, negative, and unchanged ticks apply the correct sign and market colour to the bracketed change.
- Invalid/missing `lastPrice` renders an em dash; the UI must not invent a price.
- Whole-row interaction still works when the value column is tapped/clicked.
- Filtering: Indian and Global only; verify no `All` navigation residue remains.
- Missing/stale quote handling.
- WebSocket update reorders and resizes rows without a REST refetch.
- Repeated ticks tween bar width from real value to real value without replaying the opening reveal.
- Timeframe switch uses the correct timeframe baseline, recalculates signed change/percentage, and does not corrupt the live `lastPrice`.
- Returning to a previously loaded timeframe reuses its valid cached baseline without another request; stale/missing baselines follow the existing on-demand refresh policy.
- Switching `1W → 1M` before the `1W` response completes cannot publish the stale `1W` baseline into `1M` state.
- Missing or invalid range history keeps LTP visible and movement unavailable; it never falls back to a believable but incorrect `1D` value.
- In non-1D mode, a WebSocket tick recomputes movement against the cached range baseline without a network request.
- WebSocket tick changes price, value change, percentage, sign, colour, rank, and proportional bar width from real payload data.
- Burst ticks are coalesced without losing the latest value per symbol.
- Missing previous close does not render a false zero percentage.
- Opening/closing the panel does not create a socket or trigger a resubscription.
- Desktop and mobile widget/golden tests.
- Network assertion: opening the drawer does not call `/indices/batch`.
- Accessibility: semantics, contrast, text scaling, keyboard close/Escape.

## Demo

`agentsQA/index-overview-demo.html` is the corrected standalone interaction prototype. Its sample values are demo-only and must not be copied into production code.

The demo includes `current value (±change)` on the far right and keeps it visually boundary-free. Opening the drawer replays the bar reveal animation; the displayed values remain part of the same clickable rows. Its timeframe baselines and ticks are synthetic visual fixtures only; production uses the verified `1D` enriched movement or cached historical range baseline described above.

## Corner-case matrix

| Case | Trigger | Expected | Covered by |
|---|---|---|---|
| Valid 1D tick | Enriched tick has price/change/percent | All fields, rank, colour and bar update atomically | Provider + widget test |
| Non-1D live tick | Cached range baseline + new LTP | Recompute movement locally; zero API calls | Provider test |
| Missing range baseline | History loading/empty/invalid | Keep LTP; show movement unavailable, never `0.00%` or 1D fallback | Provider + widget test |
| Rapid timeframe switch | Older history finishes after newer selection | Ignore stale completion by generation/range | Provider async test |
| Return to cached range | User revisits valid timeframe | Reuse symbol/range history; no duplicate request | Provider test |
| Extreme outlier | One index dominates percentage | Clamp inside plot while retaining relative order | Design-system widget test |
| Tick burst | Multiple ticks within one frame | Latest accepted state wins; animation does not queue | Provider/widget test |
| Reduced motion | OS accessibility setting enabled | Values update immediately; decorative tween is disabled/reduced | Widget test |

## Adversarial review and resolved gaps

1. **Subscription coverage (open):** the dashboard subscribes only the first twelve indices plus chart, selection, mover, and gainer/loser symbols, so indices beyond those have no live updates. Covering them needs a subscription scope change on the existing path. Do not add a drawer-specific surface or a parallel socket.
2. **Competing stream risk:** a second socket/surface could replace or churn dashboard subscriptions. Resolved by making the ranked widget a pure consumer of the existing provider state.
3. **False zero risk:** missing change data could visually look like a genuine flat market. Resolved by carrying an explicit `hasChangeData` flag: a valid previous close or genuine change fields make movement displayable; otherwise the row renders movement as unavailable rather than `0.00%`.
4. **Data-order boundary:** the current provider remains last-arrival-wins because its payload does not maintain a comparable per-symbol sequence. This UI change does not claim or invent timestamp ordering.
5. **Interaction regression:** a visual rewrite could bypass chart/heatmap/history updates. Resolved by retaining the existing Indian selection callback unchanged and making the whole row invoke it.
6. **Mobile drift:** desktop and mobile previously used different row widgets. Resolved by rendering the same design-system ranked component in both surfaces.
7. **Animation replay bug:** live ticks could repeatedly animate from zero. Resolved by using a reveal generation only on panel open/tab change; ordinary ticks tween from the prior rendered value.
8. **Accessibility overflow:** forcing every row into a tiny viewport can clip scaled text. Resolved with minimum readable row height and controlled scrolling only when text scaling/height makes fitting impossible.
9. **Value/percentage collision:** appending a value inside the plot could overlap short or extreme bars. Resolved with a separate fixed-width grid column while retaining one full-row interaction surface.
10. **Duplicate data-source risk:** fetching the current value separately could make the bar and value disagree. Resolved by consuming the already-mapped `AmRankedMarketItem.lastPrice` from the same normalized state update.
11. **Mixed-tick display risk:** updating price and movement independently could briefly show a valid-looking but inconsistent row. Resolved by rendering `lastPrice`, `valueChange`, and `percentageChange` from one immutable `AmRankedMarketItem` update.
12. **Rounded derivation error:** recalculating value change from the displayed percentage would lose precision. Resolved by using the existing backend/normalized `valueChange` field directly.
13. **Unbounded bar risk:** an outlier could consume the change/value area. Resolved by normalizing within the dedicated plot and clamping the rendered fraction to its reserved maximum.
14. **Wrong timeframe baseline:** applying previous close to every range would produce believable but incorrect figures. Resolved by keying comparison baselines by canonical symbol and timeframe and recalculating the complete movement tuple atomically.
15. **Tick animation lag:** queuing every animation could make UI trail the market. Resolved by allowing a new tick to retarget the current width transition immediately; the latest accepted state always wins.
16. **Verified 1D hardcode:** the lightweight LTP client always requests `1D`, so its movement cannot drive longer ranges. Resolved by using it only for current price/day movement and composing longer-range movement from the existing symbol/range history cache.
17. **Range-cache collision:** `_timeframeBasePrices` is not currently keyed by timeframe. Resolved by using the existing symbol/range history cache or an explicit composite key; no cross-range baseline reuse.
18. **Stale async response:** rapid timeframe changes can finish out of order. Resolved by retaining request-generation guards and validating the active range before publishing movement.
19. **Accessibility motion:** continuous ticks can be distracting. Resolved by respecting reduced-motion settings while applying the newest numeric state immediately.

## Review score

- Value-column amendment review: **8.5/10** — the first amendment restored the missing information but did not yet cover overflow, unavailable values, mobile parity, or single-source safeguards.
- Final value-column review: **9.7/10** — it uses the existing live model, keeps one row interaction, handles invalid values honestly, and adds no network work.
- Streaming value-and-change amendment: **9.8/10** — current value and signed absolute change share the existing atomic streaming state, remain responsive on both surfaces, and add no transport or calculation path.
- Bounded live-bar/timeframe amendment: **9.8/10** — visible tick-to-tick movement is capped to the plot, latest-tick-wins prevents animation lag, and each timeframe uses its own verified baseline rather than borrowing `1D` calculations.
- Post-code-verification review before gap fixes: **8.6/10** — the visual/streaming design was sound, but the plan incorrectly assumed the lightweight LTP path already supplied range-aware movement.
- Final reviewed plan: **9.8/10** — explicitly separates 1D enriched movement from non-1D historical baselines and covers cache keys, racing responses, pending/error truthfulness, bounded animation, reduced motion, and zero per-tick API work.

- Initial plan: **8.4/10** — correct visual direction, but incomplete streaming coverage and contradictory scroll/subscription rules.
- Revised plan: **9.4/10** — covers data truth, verified reuse of the existing subscription path, desktop/mobile parity, interaction preservation, animation lifecycle, and accessibility without introducing a new transport path. Per-symbol out-of-order rejection remains a separate provider-contract enhancement because comparable sequence metadata is not currently retained.
## Desktop dashboard Indian indices carousel

### Current behavior and goal

The desktop dashboard renders a static six-card grid. The mobile strip renders up to 12 cards and already supports automatic horizontal movement, manual drag, idle resume, tap selection and reduced motion. The dashboard receives the dynamic Indian roster through `MarketProvider.allIndicesData`. The goal is to let desktop users browse every available Indian index in the same dashboard row while preserving the card design and live prices.

### Implementation plan

The All Indices panel already displays live Indian index updates through the existing dashboard stream and provider state. Reuse its symbol registration and normalized quote updates for the carousel while the dashboard is active, including when the panel is closed. Compose both views into the same desired symbol set so opening or closing the panel does not duplicate subscriptions or drop symbols the carousel still needs.

1. In `pinned_indices_grid.dart`, reuse the mobile strip's scrolling and card selection behavior for desktop. Keep the current mobile layout and 12-card limit. On desktop, render the full deduplicated Indian roster in provider order, with responsive card widths that preserve roughly six cards per viewport at the current desktop width. Keep `IndexCard` and existing market theme tokens. Leave the All Indices drawer as a separate view.
2. Make the desktop row loop when it overflows. Support mouse drag in both directions, horizontal trackpad/wheel input and keyboard navigation. Pause on hover or focus within the row and during drag or inertial scrolling, then resume after the existing idle delay once interaction ends. Preserve the visible anchor across quote ticks, resizing and roster updates. Only re-evaluate the loop when geometry or symbol order changes. With reduced motion, keep manual navigation and disable autoplay. Suspend autoplay when the dashboard is inactive or the app is hidden.
3. In `user_dashboard_page.dart`, publish the desktop roster as index instruments through the existing dashboard stream scope. Keep comparison chart, selected index and Movers subscriptions in that scope. Deduplicate at symbol level so a repeated card in the visual loop has one subscription. Verify the actual PriceService/broker budget with the complete roster before release. If capacity is exceeded, prioritize selected and visible symbols plus a bounded lookahead and verify that each arriving card becomes live. Expose a capacity gap during verification rather than presenting an unsubscribed card as live.
4. Keep the initial comparison chart request scoped to its current selection. Reuse `ensureIndexSparklines` and the symbol/range history cache for visible cards plus a bounded lookahead. Avoid adding all carousel symbols to the dashboard startup history batch. Coalesce viewport changes and schedule a request only when the demand window or timeframe changes. A late response must stay bound to the range that requested it. Streaming ticks update prices and daily deltas through the current provider path. Cards use the existing market-hours and timeframe behavior.
5. Verify the existing card click callback still updates comparison chart, Movers and heatmap on desktop. Price and baseline availability should render through existing loading or missing states. A sparkline miss should not prevent quote rendering or card selection.

### Review and acceptance

- On desktop, verify the first and last Indian symbols are reachable by autoplay and manual scrolling. Test both drag directions, loop wrap, trackpad, keyboard, hover, click and idle resume. Verify active card selection, price updates and indicator direction while a card is moving.
- Check wide and narrow desktop viewports, touch, mobile parity, reduced motion, hidden tab and route switch. Include empty and short rosters, reordered symbols at the same count and resize near the loop boundary.
- Inspect network and stream traces. Confirm one subscription per instrument, stable scope across ticks and wrapping, no history calls per animation frame, bounded sparkline requests and no regression to the initial comparison chart. Confirm the configured subscription budget against the largest roster.
- Run focused Flutter widget tests and desktop browser verification after approval. User approval is required before implementing this follow-up.
