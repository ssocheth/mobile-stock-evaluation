# Stock Agent

Android app (iOS-ready Flutter codebase) that pulls live stock data every hour, asks Claude for buy/sell signals, and notifies you when a high-confidence signal fires.

> **Not financial advice.** This app uses an LLM to summarize public market data and news. AI is fallible, "hype" signals are unreliable, and markets move against any thesis. Use the output as a research starting point, never as a trade instruction. Consider running with a paper-trading account first.

## Quickstart (macOS, ~10 minutes)

You need three things on your Mac: **Flutter**, **Android Studio with an emulator**, and **Node.js**. The setup script installs Flutter if missing; Android Studio and Node need to be installed manually.

```bash
cd /Users/sunsochethsorn/Workspace/stock-agent

# 1. One-time setup — installs Flutter, scaffolds Android/iOS, runs pub get, installs backend deps
./setup.sh

# 2. Open backend/.env and paste in your API keys:
#      ANTHROPIC_API_KEY  → https://console.anthropic.com/
#      ALPHA_VANTAGE_KEY  → https://www.alphavantage.co/support/#api-key  (free)
#      FINNHUB_KEY        → https://finnhub.io/dashboard                  (free)
#    CoinGecko crypto data needs no key.
open -a TextEdit backend/.env

# 3. Open Android Studio once, go to Tools → Device Manager, and create a
#    virtual device (Pixel 7 / API 34 is a safe default). Start the emulator.

# 4. Start the backend and run the app on the emulator:
./run.sh
```

The `run.sh` script starts the backend in the background (log: `.logs/backend.log`), auto-boots the first available emulator if none is running, and `flutter run`s the app on it. Press `r` for hot reload while it's running, `R` for hot restart, `q` to quit. Quitting the script also stops the backend.

**First run inside the app**: open Settings, leave the backend URL as `http://10.0.2.2:8787` (this is the magic Android-emulator address for your host machine's localhost), pull-to-refresh on the Watchlist to trigger the first analyze call. The default watchlist has AAPL, NVDA, MSFT, BTC, ETH so you'll see real data on first refresh.

**Troubleshooting**:
- *No emulator launched*: Android Studio → Tools → Device Manager → click ▶ on a virtual device, then re-run `./run.sh`.
- *Backend not responding*: `tail -f .logs/backend.log` to see the error. Usually a missing or wrong API key.
- *`flutter doctor` red flags*: run `flutter doctor` and follow what it says. Most fixes are one-liners.


## Architecture

```
+----------------+         +--------------------+         +-------------------+
|  Flutter app   |  HTTPS  |  Node.js backend   |  HTTPS  |  Anthropic API    |
| (Android/iOS)  +-------->+  (/analyze)        +-------->+  Claude Sonnet 4  |
|                |         |                    |         +-------------------+
|  - watchlist   |         |  - Finnhub quote   |
|  - hourly job  |         |  - Finnhub news    |
|  - notify      |         |  - AlphaVantage    |
+----------------+         |    overview        |
                           +--------------------+
```

The app stores no API keys. All credentials live on the backend so they can be rotated centrally and never ship inside the APK.

## Repo layout

```
backend/             Node.js Express server that proxies Claude + market data
  server.js
  package.json
  .env.example
lib/                 Flutter app
  main.dart
  models/            Pure-Dart data classes (reusable on iOS)
  services/          API client, settings, watchlist, notifications, background task
  state/             Provider-based AppState
  ui/                Screens + widgets
android/             Android project (manifest, gradle, MainActivity)
pubspec.yaml         Flutter dependencies
```

## 1. Run the backend

```bash
cd backend
cp .env.example .env
# Edit .env and add your ANTHROPIC_API_KEY, ALPHA_VANTAGE_KEY, FINNHUB_KEY
npm install
npm run dev
```

The server listens on `http://localhost:8787` by default.

Quick smoke test:

```bash
curl http://localhost:8787/health
curl -X POST http://localhost:8787/analyze \
  -H 'Content-Type: application/json' \
  -d '{"symbols":["AAPL","NVDA"]}'
```

Free-tier keys are fine for development. Alpha Vantage's free tier is 25 calls/day, which is why the backend caches fundamentals for 24 hours.

## 2. Run the Android app

Prerequisites: Flutter 3.19+, Android Studio with an emulator or a physical device.

```bash
flutter pub get
flutter run
```

Inside the app, open **Settings** and set:
- **Backend URL** — `http://10.0.2.2:8787` on the Android emulator (this is how the emulator reaches your laptop's localhost). On a real device, use your laptop's LAN IP, e.g. `http://192.168.1.42:8787`.
- **App token** — leave blank unless you set `APP_TOKEN` in the backend `.env`.
- **Refresh schedule** — defaults to every hour.
- **Confidence threshold** — only fire push notifications above this level.

Add tickers from the **Add** button on the home screen. Pull-to-refresh forces an immediate analysis. The background task keeps running on the chosen schedule even when the app is closed.

## 3. Extending to iOS later

The Dart code is platform-agnostic. To add iOS:

```bash
flutter create --platforms=ios .
cd ios && pod install
```

Then in `ios/Runner/Info.plist` add:
- `UIBackgroundModes` → `fetch` and `processing`
- `BGTaskSchedulerPermittedIdentifiers` → `com.stockagent.app.refresh`
- A `NSUserNotificationUsageDescription` string for the notification prompt

Both `workmanager` and `flutter_local_notifications` already support iOS; you'll just need to register the background task identifier in `AppDelegate.swift` per the workmanager iOS docs. No Dart changes required.

## How the hourly refresh works

1. `BackgroundTaskManager.scheduleHourly()` registers a `workmanager` periodic task with a `NetworkType.connected` constraint.
2. On the Android side, the OS may delay the task by a few minutes to batch with other work — that's expected and saves battery.
3. When the task fires, `backgroundCallbackDispatcher` loads the watchlist, calls `/analyze`, persists the results, and fires a local notification for each actionable signal above the confidence threshold.
4. The next time you open the app, the cached signals show immediately.

## Cost guardrails

- Backend caches quotes for 60s, news for 30 min, fundamentals for 24h.
- `/analyze` accepts a max of 10 symbols per call.
- Default model is `claude-sonnet-4-6`. Swap to `claude-haiku-4-5-20251001` in `.env` for ~10x cheaper, faster runs at some quality cost.

## Importing your trade history from a broker

Portfolio → top-right ⬇ button → **Import broker history**. The app auto-detects Robinhood's CSV format and falls back to a flexible generic parser for everything else.

**Robinhood (most common — covered by CSV import):**
- In the Robinhood app: Account → Menu → Reports and statements → Reports → Generate report → Account activity → choose your date range.
- Robinhood emails you the CSV. Save it to your phone (Files app), then pick it from the Import screen.
- The parser auto-detects buys, sells, dividends, and corporate actions. Only real Buy/Sell rows are imported; dividends, transfers, and reorganizations are listed in the "Skipped rows" expander so you can verify nothing important was missed.

**Other brokers (Schwab, Fidelity, Webull, etc.):**
- Most allow CSV export of trade history. The generic parser recognizes any CSV with `symbol`, `side` (or `action` / `trans code`), `quantity` (or `shares`), `price`, and `date` columns.

**Why CSV and not a "connect my account" button?**
- **Robinhood**: killed public API access in 2021. Reverse-engineered libraries exist but break regularly and violate ToS, so I won't ship that.
- **Fidelity, Vanguard, E*Trade, Webull**: no public API for personal accounts.
- **Schwab**: has an API but requires manual developer approval, takes weeks.

If you switch to **Alpaca** or **Coinbase Advanced Trade** later, both have clean public APIs and I can add native sync — just tell me.

The import flow:
1. Pick the CSV file (or paste contents into the textbox).
2. See a preview of the parsed trades with date, symbol, side, shares, price.
3. Choose Real or Paper for the imported trades.
4. Tap "Import N trades". Each buy/sell is recorded in chronological order so the running average cost and closed-trade archive stay accurate. The summary tells you how many round-trip trades closed during the import.

Imported symbols are also added to the watchlist automatically, so the next refresh starts analyzing them.

## Paper trading + performance tracking

Every position you log is tagged **Paper** or **Real**. Default is Paper so you can drive the strategy without risking money first. Switch to Real once you trust the signals.

**Portfolio tab** has a Paper / Real / All filter at the top. The summary card recomputes for the visible subset so the Paper total stays distinct from the Real total. Each position card carries a PAPER / REAL chip next to the ticker.

**Performance tab** (new, fourth bottom-nav tab) shows your complete trading record:

- **Headline P/L** — total realized $ and color-coded
- **Stat grid**: trades, win rate, wins/losses, average win, average loss, profit factor (total wins / total losses — over 1.5 is good), average holding days, best trade, worst trade
- **By symbol** breakdown ranked by realized P/L, with per-symbol win rate
- **Closed trades list** — every round trip with buy date → sell date, avg buy → avg sell, holding days, dollar P/L, percent return, PAPER/REAL chip

A "closed trade" is logged automatically whenever a position's shares drop to zero. The buy date is the original opening; the close date is the final sell. Partial sells along the way accumulate into the position's `realizedPnl`, which becomes the trade's final P/L.

**Claude learns from your record.** Every `/analyze` call sends the most recent 5 closed trades on that symbol plus your overall stats (win rate, avg win/loss, holding period). The system prompt tells Claude to use the history as soft context — *if you sold profitably and the same setup is forming again, mention it; if you've been repeatedly stopped out in the same direction, lean toward HOLD* — without overfitting to a small sample. Token overhead is small because per-symbol history is capped at 5 trades.

## AI model picker

Settings → AI model & estimated cost lets you switch between Claude models at any time. Each card shows a live monthly bill estimate that updates as you change your schedule, watchlist size, and chosen model:

- **Haiku 4.5** — cheapest, fast. Good for everyday signals.
- **Sonnet 4.6** — balanced. Best price/quality, recommended for most users.
- **Opus 4.6** — deepest reasoning, slowest, priciest. Usually overkill for hourly signals.

Picking a model in the app stores the choice locally and sends it in the `model` field of each `/analyze` request. The backend validates the id against an allowlist and falls back to `ANTHROPIC_MODEL` from `.env` if unset.

Monthly bill ranges with the default smart schedule (~225 refreshes/month):

| Watchlist | Haiku 4.5 | Sonnet 4.6 | Opus 4.6 |
|---|---|---|---|
| 3 symbols | ~$5/mo | ~$16/mo | ~$81/mo |
| 5 symbols | **~$9/mo** | **~$27/mo** | ~$135/mo |
| 10 symbols | ~$18/mo | ~$54/mo | ~$270/mo |

Estimates assume ~3,000 input + ~1,000 output tokens per call. Real prices live on console.anthropic.com — confirm there before relying on the in-app number.

## Smart refresh schedule

The hourly job is now market-aware so the app spends API credits only when there's something new to analyze. Default cadence (US/Eastern):

- **Market hours (Mon–Fri 9:30 AM – 4:00 PM)**: every 90 minutes → ~5 refreshes per market day.
- **Pre-market / post-market (Mon–Fri, outside 9:30–16:00 but before 22:00)**: every 3 hours → ~2 additional refreshes per weekday.
- **Weekends + market holidays**: every 3 hours from 9:00 AM → ~5 refreshes per closed day.
- **Night cap**: one final refresh at 10:00 PM ET, regardless of weekday/weekend.
- **Sleep window (10:30 PM – 9:00 AM ET)**: no refreshes at all.

On any day, that comes out to ~8 refreshes on a weekday, ~6 on a weekend or holiday. WorkManager fires every 15 minutes; the policy in `lib/services/schedule_policy.dart` decides whether each tick actually calls `/analyze`. You can disable it from Settings → Use smart market-aware schedule and fall back to the fixed "every N hours" mode.

US market holidays through 2027 are baked in. Crypto trades 24/7, so the closed-day cadence still gives you 6 BTC/ETH refreshes per non-market day.

## When you tap a suggestion: the Explanation card

The first card on the Signal Detail screen explains why Claude picked this call:

- **Verdict line** — the signal (STRONG_BUY / BUY / HOLD / SELL / STRONG_SELL), confidence %, and a one-sentence specific headline (e.g. "AAPL holding 200d MA at $145 with RSI bouncing from oversold").
- **Summary** — 2–3 short paragraphs in plain English that reference the actual prices, percentages, and dates from the snapshot. No vague "looks bullish" filler.
- **Why** — 2–4 primary reasons ranked by importance, each with a title and a one-sentence data-grounded detail. A coloured weight bar on the left shows whether each reason is high/medium/low importance.
- **Against this view** — if any indicators or fundamentals argue the other way, they're listed here so you see the conflicting evidence instead of having it buried.
- **How to act on this** — a numbered step list: enter sizing, scale-in conditions, profit-taking levels, stops. Things a human could actually follow.
- **What would make this call wrong** — a specific invalidation level (e.g. "Daily close below $138"). When that condition triggers, the thesis is invalidated and the position should be re-evaluated.
- **What to watch next** — upcoming catalysts (earnings, macro events, key support/resistance) you should monitor.

If a signal is older than the most recent app update and doesn't have a structured explanation yet, the card falls back to showing the original thesis paragraph — no broken UI.

## Analysis methodology

Every signal is built on a layered analyst framework, not vibes:

**1. Technical layer** — computed in `backend/indicators.js`:
- Trend: SMA 20/50/200, EMA 12/26, golden-cross / death-cross posture.
- Momentum: RSI(14), MACD(12,26,9) with crossover detection, Stochastic(14,3).
- Volatility: Bollinger Bands(20,2) with %B position, ATR(14), 30-day annualised log-return volatility.
- Volume: OBV (On-Balance Volume) when available.
- Range / risk: 60-day range position, 90-day max drawdown, multi-period returns (5d/20d/60d/200d).
- Composite **technicalScore** 0–100 combining trend (40%), momentum (25%), mean-reversion (15%), recent return (5%), with the rationale exported as `technicalNotes`.

**2. Fundamental layer** (stocks only, from Alpha Vantage OVERVIEW):
- Valuation: P/E, Forward P/E, PEG, P/B, P/S.
- Quality: profit margin, operating margin, ROE, ROA.
- Growth: revenue growth YoY, earnings growth YoY.
- Income: dividend yield, payout ratio.
- Risk: beta, 52-week range, analyst target.

**3. Narrative layer**: recent news (Finnhub for stocks; filtered crypto feed for coins).

**4. Synthesis layer**: all of the above is packaged into a single payload and sent to Claude with a prompt that specifies factor weights (trend 40% / momentum 25% / volatility 15% / fundamentals 15% / news 5%) and demands the response include factor scores and a list of "drivers" — the specific things that moved the call.

The Signal Detail screen surfaces all of this: composite score bar, per-factor breakdown, the drivers Claude cited, then the raw technicals (MA distances colored green/red, RSI with oversold/overbought coloring, MACD histogram, BB %position, Stoch, ATR, volatility, returns, drawdown) and fundamentals grid for stocks (PEG, ROE, growth coloured by quality thresholds, analyst upside vs current price).

## Crypto + risk tiers + discovery

**Crypto is a first-class asset type.** Add a coin from the Watchlist by tapping **Add → Crypto → BTC** (or ETH, SOL, etc.). Crypto quotes come from CoinGecko's free API (no key required). Portfolio positions track stocks and crypto side by side with separate "shares" vs "coins" labels.

**Risk tier badge** on every signal:
- **Safe · long-term** — blue-chip stocks, BTC/ETH, diversified ETFs.
- **Moderate** — solid mid/large caps, established alt-L1s like SOL.
- **High-risk · hype** — meme stocks, small caps, low-cap or meme coins. The chip is colored red-orange so it stands out.

Filter chips at the top of the Watchlist let you slice by Stocks / Crypto / Safe / Hype.

**Discover tab** is a scanner with two lists:
- **Trending now · potential hype** — biggest movers from a curated stock universe plus CoinGecko's trending coins. The "could jump in to buy" feed.
- **Dip-buy candidates · bouncy in recent range** — tickers currently in the bottom 30% of their 60-day range that also show multiple bounces. The "down to good value, history of jumping back up" feed. Tap **+** to add a candidate straight to your watchlist.

Important caveats: trending ≠ good. The dip-buy scanner is a starting filter, not a recommendation — a stock can stay near its low for months. Always check the Signal Detail page and the actual chart before acting.

## Portfolio tracking

The app keeps a local record of every stock you've bought.

- Open the **Portfolio** tab and tap **Log trade** to record a buy or sell with shares, price, date, and an optional note.
- Each refresh sends your real positions (symbol, shares, avg buy price) to the backend. Claude returns a `positionAdvice` block tailored to your actual entry — `BUY_MORE`, `HOLD`, `TRIM`, or `SELL_ALL` — with concrete `lockInGainAt` and `cutLossAt` price targets.
- The Portfolio screen shows total cost basis, current market value, and unrealized P/L in both dollars and percent.
- Sell alerts are *position-aware*: if you bought AAPL at $150 and Claude thinks $172 is a good profit-take, the notification reads "🎯 AAPL hit target — lock in gain" with your actual P/L percent, not a generic signal.
- Selling reduces the position and accumulates **realized P/L** so you can see how the strategy is actually working over time.

Data is stored in `shared_preferences`, so it persists across app launches and survives the background task. For a real production app you'd upgrade to `sqflite` or sync to a server, but this is enough to start trusting (or distrusting) the signals with real money.

## What's deliberately *not* in v0.1

- No broker integration. The app shows signals, it does not place trades.
- No backtesting. Claude's recommendations are forward-looking only.
- No options. Spot stocks + spot crypto only.
- No multi-device sync. Portfolio lives on this phone only.

## License

Private project. Not for redistribution.
