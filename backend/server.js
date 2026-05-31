// Stock Agent backend.
// Pulls quote + news data and asks Claude for a structured buy/sell recommendation.
// Designed to be called by the Flutter app on an hourly schedule.

import 'dotenv/config';
import express from 'express';
import cors from 'cors';
import NodeCache from 'node-cache';
import Anthropic from '@anthropic-ai/sdk';

import {
  sma,
  ema,
  rsi,
  macd,
  bollinger,
  atr,
  stochastic,
  obv,
  volatility,
  returns,
  maxDrawdown,
  rangePosition,
  technicalScore,
} from './indicators.js';

const {
  ANTHROPIC_API_KEY,
  ALPHA_VANTAGE_KEY = 'demo',
  FINNHUB_KEY = 'demo',
  PORT = 8787,
  ANTHROPIC_MODEL = 'claude-sonnet-4-6',
  APP_TOKEN,
} = process.env;

if (!ANTHROPIC_API_KEY) {
  console.warn('[warn] ANTHROPIC_API_KEY not set — /analyze will fail until you add it.');
}

const anthropic = new Anthropic({ apiKey: ANTHROPIC_API_KEY });
const app = express();
app.use(cors());
app.use(express.json({ limit: '256kb' }));

// 15-minute cache so a wave of clients on the same hour doesn't burn rate limits.
const cache = new NodeCache({ stdTTL: 900, checkperiod: 120 });

// Optional shared-secret check. Toggle on by setting APP_TOKEN in .env.
app.use((req, res, next) => {
  if (!APP_TOKEN) return next();
  if (req.path === '/health') return next();
  if (req.get('X-App-Token') !== APP_TOKEN) {
    return res.status(401).json({ error: 'unauthorized' });
  }
  next();
});

app.get('/health', (_req, res) => {
  res.json({ ok: true, ts: Date.now(), model: ANTHROPIC_MODEL });
});

// --- Market data fetchers --------------------------------------------------

// Common crypto ticker → CoinGecko id. For anything outside this set we hit
// CoinGecko's /search endpoint and cache the resolved id.
const CRYPTO_ID_MAP = {
  BTC: 'bitcoin', ETH: 'ethereum', SOL: 'solana', BNB: 'binancecoin',
  XRP: 'ripple', ADA: 'cardano', DOGE: 'dogecoin', AVAX: 'avalanche-2',
  DOT: 'polkadot', TRX: 'tron', LINK: 'chainlink', MATIC: 'matic-network',
  SHIB: 'shiba-inu', LTC: 'litecoin', BCH: 'bitcoin-cash', ATOM: 'cosmos',
  XLM: 'stellar', NEAR: 'near', APT: 'aptos', ARB: 'arbitrum',
  OP: 'optimism', PEPE: 'pepe', UNI: 'uniswap', FIL: 'filecoin',
  INJ: 'injective-protocol', TIA: 'celestia', SUI: 'sui',
  TON: 'the-open-network', WIF: 'dogwifcoin',
};

async function resolveCoinId(symbol) {
  const upper = symbol.toUpperCase();
  if (CRYPTO_ID_MAP[upper]) return CRYPTO_ID_MAP[upper];
  const cacheKey = `cgid:${upper}`;
  const hit = cache.get(cacheKey);
  if (hit) return hit;
  try {
    const r = await fetch(
      `https://api.coingecko.com/api/v3/search?query=${encodeURIComponent(upper)}`,
    );
    if (!r.ok) return null;
    const j = await r.json();
    const exact = (j.coins || []).find(
      (c) => (c.symbol || '').toUpperCase() === upper,
    );
    const id = exact?.id || (j.coins?.[0]?.id ?? null);
    if (id) cache.set(cacheKey, id, 7 * 24 * 3600);
    return id;
  } catch (_) {
    return null;
  }
}

async function fetchStockQuote(symbol) {
  const cacheKey = `quote:stock:${symbol}`;
  const hit = cache.get(cacheKey);
  if (hit) return hit;
  const url = `https://finnhub.io/api/v1/quote?symbol=${encodeURIComponent(symbol)}&token=${FINNHUB_KEY}`;
  const r = await fetch(url);
  if (!r.ok) throw new Error(`finnhub quote ${symbol} -> ${r.status}`);
  const j = await r.json();
  const out = {
    symbol,
    assetType: 'stock',
    price: j.c,
    change: j.d,
    changePercent: j.dp,
    high: j.h,
    low: j.l,
    open: j.o,
    previousClose: j.pc,
    fetchedAt: new Date().toISOString(),
  };
  cache.set(cacheKey, out, 60);
  return out;
}

async function fetchCryptoQuote(symbol) {
  const cacheKey = `quote:crypto:${symbol}`;
  const hit = cache.get(cacheKey);
  if (hit) return hit;
  const id = await resolveCoinId(symbol);
  if (!id) return null;
  const url = `https://api.coingecko.com/api/v3/coins/markets?vs_currency=usd&ids=${encodeURIComponent(id)}&price_change_percentage=24h`;
  const r = await fetch(url);
  if (!r.ok) throw new Error(`coingecko ${symbol} -> ${r.status}`);
  const arr = await r.json();
  const j = Array.isArray(arr) ? arr[0] : null;
  if (!j) return null;
  const price = j.current_price;
  const pct = j.price_change_percentage_24h ?? 0;
  const change = (price * pct) / 100;
  const out = {
    symbol: symbol.toUpperCase(),
    assetType: 'crypto',
    coinId: id,
    name: j.name,
    price,
    change,
    changePercent: pct,
    high: j.high_24h,
    low: j.low_24h,
    open: null,
    previousClose: price - change,
    marketCap: j.market_cap,
    volume24h: j.total_volume,
    circulatingSupply: j.circulating_supply,
    ath: j.ath,
    fetchedAt: new Date().toISOString(),
  };
  cache.set(cacheKey, out, 60);
  return out;
}

async function fetchQuote(symbol, assetType) {
  if (assetType === 'crypto') return fetchCryptoQuote(symbol);
  return fetchStockQuote(symbol);
}

async function fetchNews(symbol, assetType) {
  const cacheKey = `news:${assetType}:${symbol}`;
  const hit = cache.get(cacheKey);
  if (hit) return hit;

  if (assetType === 'crypto') {
    // Finnhub has a general crypto news feed that doesn't filter per coin
    // accurately, so we ask for a small slice and let Claude judge relevance.
    const url = `https://finnhub.io/api/v1/news?category=crypto&token=${FINNHUB_KEY}`;
    const r = await fetch(url);
    if (!r.ok) return [];
    const arr = await r.json();
    const upper = symbol.toUpperCase();
    const filtered = (Array.isArray(arr) ? arr : [])
      .filter((n) => {
        const blob = `${n.headline || ''} ${n.summary || ''}`.toUpperCase();
        return blob.includes(upper) || blob.includes(`${upper}/USD`);
      })
      .slice(0, 8)
      .map((n) => ({
        headline: n.headline,
        summary: (n.summary || '').slice(0, 400),
        source: n.source,
        url: n.url,
        datetime: n.datetime,
      }));
    cache.set(cacheKey, filtered, 1800);
    return filtered;
  }

  const today = new Date();
  const weekAgo = new Date(today.getTime() - 7 * 24 * 3600 * 1000);
  const fmt = (d) => d.toISOString().slice(0, 10);
  const url = `https://finnhub.io/api/v1/company-news?symbol=${encodeURIComponent(symbol)}&from=${fmt(weekAgo)}&to=${fmt(today)}&token=${FINNHUB_KEY}`;
  const r = await fetch(url);
  if (!r.ok) return [];
  const arr = await r.json();
  const trimmed = (Array.isArray(arr) ? arr : []).slice(0, 8).map((n) => ({
    headline: n.headline,
    summary: (n.summary || '').slice(0, 400),
    source: n.source,
    url: n.url,
    datetime: n.datetime,
  }));
  cache.set(cacheKey, trimmed, 1800);
  return trimmed;
}

async function fetchOverview(symbol, assetType) {
  const cacheKey = `overview:${assetType}:${symbol}`;
  const hit = cache.get(cacheKey);
  if (hit) return hit;

  if (assetType === 'crypto') {
    // Crypto fundamentals come from the quote (market cap, supply, ATH).
    // No separate OVERVIEW call needed.
    return null;
  }

  const url = `https://www.alphavantage.co/query?function=OVERVIEW&symbol=${encodeURIComponent(symbol)}&apikey=${ALPHA_VANTAGE_KEY}`;
  const r = await fetch(url);
  if (!r.ok) return null;
  const j = await r.json();
  if (!j || !j.Symbol) return null;
  const numOrNull = (v) => {
    if (v == null || v === 'None' || v === '-') return null;
    const n = Number(v);
    return Number.isFinite(n) ? n : null;
  };
  const out = {
    name: j.Name,
    sector: j.Sector,
    industry: j.Industry,
    marketCap: numOrNull(j.MarketCapitalization),
    peRatio: numOrNull(j.PERatio),
    forwardPe: numOrNull(j.ForwardPE),
    pegRatio: numOrNull(j.PEGRatio),
    priceToBook: numOrNull(j.PriceToBookRatio),
    priceToSales: numOrNull(j.PriceToSalesRatioTTM),
    eps: numOrNull(j.EPS),
    epsDilutedTTM: numOrNull(j.DilutedEPSTTM),
    profitMargin: numOrNull(j.ProfitMargin),
    operatingMargin: numOrNull(j.OperatingMarginTTM),
    returnOnEquity: numOrNull(j.ReturnOnEquityTTM),
    returnOnAssets: numOrNull(j.ReturnOnAssetsTTM),
    revenueTTM: numOrNull(j.RevenueTTM),
    revenueGrowthYoY: numOrNull(j.QuarterlyRevenueGrowthYOY),
    earningsGrowthYoY: numOrNull(j.QuarterlyEarningsGrowthYOY),
    grossProfitTTM: numOrNull(j.GrossProfitTTM),
    dividendYield: numOrNull(j.DividendYield),
    payoutRatio: numOrNull(j.PayoutRatio),
    beta: numOrNull(j.Beta),
    week52High: numOrNull(j['52WeekHigh']),
    week52Low: numOrNull(j['52WeekLow']),
    sma50: numOrNull(j['50DayMovingAverage']),
    sma200: numOrNull(j['200DayMovingAverage']),
    analystTargetPrice: numOrNull(j.AnalystTargetPrice),
  };
  cache.set(cacheKey, out, 24 * 3600);
  return out;
}

// Daily OHLCV history. Stocks: Alpha Vantage TIME_SERIES_DAILY (full = ~20yrs,
// we keep the last 250 bars). Crypto: CoinGecko market_chart (close only — we
// reuse close as high/low for indicators that need OHLC).
async function fetchHistory(symbol, assetType, days = 250) {
  const cacheKey = `hist:${assetType}:${symbol}:${days}`;
  const hit = cache.get(cacheKey);
  if (hit) return hit;
  try {
    let series = [];
    if (assetType === 'crypto') {
      const id = await resolveCoinId(symbol);
      if (!id) return [];
      const url = `https://api.coingecko.com/api/v3/coins/${id}/market_chart?vs_currency=usd&days=${days}&interval=daily`;
      const r = await fetch(url);
      if (!r.ok) return [];
      const j = await r.json();
      const volsByDay = new Map();
      for (const [t, v] of j.total_volumes || []) {
        volsByDay.set(new Date(t).toISOString().slice(0, 10), v);
      }
      series = (j.prices || []).map(([t, p]) => {
        const d = new Date(t).toISOString().slice(0, 10);
        return {
          date: d,
          open: p,
          high: p,
          low: p,
          close: p,
          volume: volsByDay.get(d) ?? null,
        };
      });
    } else {
      const outputSize = days > 100 ? 'full' : 'compact';
      const url = `https://www.alphavantage.co/query?function=TIME_SERIES_DAILY&symbol=${encodeURIComponent(symbol)}&apikey=${ALPHA_VANTAGE_KEY}&outputsize=${outputSize}`;
      const r = await fetch(url);
      if (!r.ok) return [];
      const j = await r.json();
      const ts = j['Time Series (Daily)'];
      if (!ts) return [];
      const rows = Object.entries(ts)
        .slice(0, days)
        .map(([d, row]) => ({
          date: d,
          open: Number(row['1. open']),
          high: Number(row['2. high']),
          low: Number(row['3. low']),
          close: Number(row['4. close']),
          volume: Number(row['5. volume']),
        }))
        .reverse();
      series = rows;
    }
    cache.set(cacheKey, series, 6 * 3600);
    return series;
  } catch (e) {
    console.error(`[history] ${symbol} (${assetType})`, e);
    return [];
  }
}

// Computes the full technical snapshot used both for the Claude prompt and
// for the client UI.
function buildAnalytics(bars) {
  if (!bars || bars.length < 30) return null;
  const last = bars[bars.length - 1].close;
  const sma20 = sma(bars, 20);
  const sma50 = sma(bars, 50);
  const sma200 = sma(bars, 200);
  const ema12 = ema(bars, 12);
  const ema26 = ema(bars, 26);
  const r = rsi(bars, 14);
  const m = macd(bars, 12, 26, 9);
  const bb = bollinger(bars, 20, 2);
  const at = atr(bars, 14);
  const st = stochastic(bars, 14, 3);
  const ob = obv(bars);
  const v = volatility(bars, 30);
  const rets = returns(bars);
  const dd = maxDrawdown(bars, 90);
  const rp = rangePosition(bars, 60);

  const snapshot = {
    price: last,
    sma20,
    sma50,
    sma200,
    rsi: r?.value ?? null,
    macdHist: m?.histogram ?? null,
    macdBullCross: m?.bullishCross ?? false,
    macdBearCross: m?.bearishCross ?? false,
    bbPositionPct: bb?.positionPct ?? null,
    rangePositionPct: rp?.rangePositionPct ?? null,
    return20: rets?.d20 ?? null,
  };
  const score = technicalScore(snapshot);

  return {
    movingAverages: { sma20, sma50, sma200, ema12, ema26 },
    momentum: {
      rsi: r,
      macd: m,
      stochastic: st,
    },
    volatility: {
      atr: at,
      bollinger: bb,
      historical: v,
    },
    volume: { obv: ob },
    returns: rets,
    drawdown90d: dd,
    range60d: rp,
    technicalScore: score.score,
    technicalNotes: score.notes,
  };
}

// --- Claude analysis -------------------------------------------------------

const SYSTEM_PROMPT = `You are a disciplined market analyst covering equities AND crypto. You receive:
  - latest quote (price, % change, day range)
  - fundamentals for stocks (P/E, P/B, P/S, PEG, margins, ROE, growth, dividend, beta, 52w range, analyst target)
  - a full technical snapshot (SMA20/50/200, EMA12/26, RSI(14), MACD(12,26,9) + crossover flags, Bollinger Bands(20,2) + %position, Stochastic, ATR, annualised volatility, multi-period returns, max drawdown, 60-day range position, and a pre-computed technicalScore 0-100)
  - recent news headlines
  - the user's position if they own it (avg buy price + shares/coins)

You weigh ALL of these together — never use a single indicator in isolation.

Use this analyst framework:

  1. **Trend (40% weight)**: Price vs 200d MA = primary trend. Price vs 50d MA = intermediate trend. 50d crossing above 200d = "golden cross" bullish; below = "death cross" bearish.
  2. **Momentum (25% weight)**: RSI 30-70 = neutral; <30 oversold (buy-the-dip candidate, but ONLY in an uptrend); >70 overbought (trim candidate). MACD histogram positive + rising = momentum building. Stochastic confirms RSI.
  3. **Volatility / mean reversion (15% weight)**: Bollinger %position <10 = price hugging lower band (often a bounce setup if trend is up). >90 = upper band (extension risk). ATR sizes the stop.
  4. **Fundamentals (15% for stocks; not applicable for crypto)**: Low P/E + high ROE + growth = quality. Negative margins + high P/S = speculative. Compare beta to assess broad-market sensitivity.
  5. **News + hype (5%)**: Major catalysts can override technicals short-term but rarely change a long-term thesis.

You output a JSON object with this exact shape:

{
  "symbol": "TICKER",
  "assetType": "stock" | "crypto",
  "signal": "STRONG_BUY" | "BUY" | "HOLD" | "SELL" | "STRONG_SELL",
  "riskTier": "SAFE_LONG_TERM" | "MODERATE" | "HYPE_HIGH_RISK",
  "confidence": 0.0-1.0,
  "entryPrice": number | null,
  "exitPrice": number | null,
  "stopLoss": number | null,
  "timeHorizon": "intraday" | "swing" | "long",
  "thesis": "one paragraph plain-English rationale",
  "explanation": {
    "headline": "one specific sentence with the verdict — reference actual numbers, not generic phrases",
    "summary": "2-3 short paragraphs in plain English that a non-trader would understand. Tie technicals + fundamentals + news together. Reference real prices and percentages from the snapshot.",
    "primaryReasons": [
      {
        "title": "short phrase (≤6 words)",
        "detail": "one sentence with the specific data point that supports this",
        "weight": "high" | "medium" | "low"
      }
      // 2-4 entries, ranked most important first
    ],
    "conflictingSignals": [
      "one sentence describing each piece of evidence pointing the OTHER way. Empty array if everything aligns."
    ],
    "invalidationCriteria": "concrete price level or event that would flip this call (e.g. 'Daily close below $138 would invalidate the bull case').",
    "actionPlan": [
      // 2-4 imperative steps. Each is one short sentence.
      "Enter 1/3 of intended position at current price",
      "Add 1/3 on a pullback to the 50d MA ($148)",
      "Take half off at $172; trail the rest with an 8% stop"
    ],
    "whatToWatch": ["1-3 short bullets — earnings date, key support/resistance, macro event"]
  },
  "hypeFactors": ["short bullet", ...],
  "risks": ["short bullet", ...],
  "factorScores": {
    "trend": 0-100,
    "momentum": 0-100,
    "valuation": 0-100 | null,
    "quality": 0-100 | null,
    "volatility": 0-100,
    "sentiment": 0-100
  },
  "drivers": ["which specific factors drove the call, in priority order"],
  "positionAdvice": {
    "owned": boolean,
    "action": "BUY_MORE" | "HOLD" | "TRIM" | "SELL_ALL" | "WAIT",
    "reason": "one short sentence",
    "suggestedExitPrice": number | null,
    "lockInGainAt": number | null,
    "cutLossAt": number | null,
    "unrealizedPnlPct": number | null
  }
}

The "explanation" block is what the user actually reads when they tap a
suggestion. Make it:
- **Specific**, not generic. "RSI at 28 near 200d MA support" beats "looks oversold."
- **Honest about uncertainty**. If conflictingSignals exist, list them; do not bury them.
- **Actionable**. The actionPlan should be steps a person could literally follow.
- **Number-grounded**. Cite real prices, percentages, and dates from the snapshot.

When userTradeHistory is present, it lists this user's most recent closed
trades on this same ticker (avgBuyPrice, avgSellPrice, P/L %, holding days).
Use it as soft context, NOT as a directive. Specifically:
- If the user sold profitably and the same setup is forming again, mention
  it as a positive precedent in the explanation.
- If the user has been repeatedly stopped out in the same direction, lean
  toward HOLD with a clear invalidation level.
- Do NOT overfit: a couple of trades is anecdotal and shouldn't dominate
  fundamentals or technicals.
When userTradingStats is present, it summarises their overall track record
(win rate, average win/loss, average holding period). Treat low win-rate
trends as a reason to be MORE conservative, not less.

factorScores: each is 0 (very bearish) to 100 (very bullish). For crypto, set
valuation and quality to null. Use technicalScore as the *starting point* for
trend+momentum scoring — adjust based on context.

drivers: list the 2-4 specific factors that mattered most. Use concrete
language ("RSI 28 oversold near 200d MA support", "MACD bullish cross with
20% revenue growth", "PEG 0.8 with stochastic crossing 20").

Rules:
- Weigh fundamentals AND technicals — neither alone is enough.
- Conflicting signals (e.g. great fundamentals, breaking down technically) →
  prefer HOLD with confidence 0.4-0.6, not a strong call.
- Be conservative. If data is thin, prefer HOLD.
- riskTier classifies the *asset itself*, independent of signal direction:
  * SAFE_LONG_TERM: large-cap blue chips, dominant franchises, diversified ETFs.
    For crypto: only BTC and ETH qualify; everything else is at best MODERATE.
  * MODERATE: solid mid/large caps with normal volatility, established alt-L1s
    (SOL, ADA, AVAX), sector ETFs.
  * HYPE_HIGH_RISK: meme stocks, recent IPOs with thin history, small/micro caps,
    short-interest plays, low-cap or meme cryptos (PEPE, SHIB, WIF, low-cap alts),
    anything driven mainly by social-media attention.
- "hypeFactors" lists the concrete reasons hype is present (volume spike,
  trending on X, viral news, etc). Empty list if hype is absent.
- For crypto: there is no PE ratio or sector — judge on adoption, network usage,
  market cap, dev activity, and where price sits in its recent range.
- exitPrice is a generic profit-taking level for a fresh entry.
- positionAdvice only matters if the user has a position. If they own it:
  * Compute unrealizedPnlPct from their avgBuyPrice and the current price.
  * lockInGainAt = a price at or above current to take profits at.
  * cutLossAt = a stop-loss price below current to protect remaining capital.
  * action: SELL_ALL to exit completely, TRIM to take partial profits, HOLD to
    continue, BUY_MORE only if signal is BUY/STRONG_BUY AND price is at or
    below avgBuyPrice or a clear support level.
- If the user does NOT own it: owned=false, action="WAIT", and the price fields
  may be null.
- stopLoss should protect downside; default to about 5-8% below entry for swing
  trades on stocks, 10-15% for crypto.
- Output JSON only. No prose outside the JSON.`;

// Models we accept from the client. The first is the safe default if the
// client sends an unknown id.
const ALLOWED_MODELS = new Set([
  'claude-haiku-4-5-20251001',
  'claude-sonnet-4-6',
  'claude-opus-4-6',
]);

function pickModel(requested) {
  if (requested && ALLOWED_MODELS.has(requested)) return requested;
  return ANTHROPIC_MODEL;
}

async function askClaude(symbol, assetType, quote, overview, news, position, analytics, modelOverride, tradeHistory, tradingStats) {
  // Trim the analytics payload to the numbers Claude actually needs — full
  // OHLCV would bloat the prompt for no benefit.
  const slim = analytics
    ? {
        movingAverages: analytics.movingAverages,
        rsi: analytics.momentum.rsi?.value ?? null,
        rsiTrend: analytics.momentum.rsi?.last5 ?? null,
        macd: analytics.momentum.macd
          ? {
              line: analytics.momentum.macd.macd,
              signal: analytics.momentum.macd.signal,
              histogram: analytics.momentum.macd.histogram,
              bullishCross: analytics.momentum.macd.bullishCross,
              bearishCross: analytics.momentum.macd.bearishCross,
            }
          : null,
        stochastic: analytics.momentum.stochastic,
        bollinger: analytics.volatility.bollinger,
        atrPctOfPrice: analytics.volatility.atr?.pctOfPrice ?? null,
        annualizedVolatilityPct: analytics.volatility.historical?.annualized ?? null,
        returns: analytics.returns,
        maxDrawdown90dPct: analytics.drawdown90d,
        range60d: analytics.range60d,
        technicalScore: analytics.technicalScore,
        technicalNotes: analytics.technicalNotes,
      }
    : null;

  const payload = {
    symbol,
    assetType,
    asOf: new Date().toISOString(),
    quote,
    fundamentals: overview,
    technical: slim,
    recentNews: news,
    position: position || null,
    userTradeHistory: tradeHistory && tradeHistory.length ? tradeHistory : null,
    userTradingStats: tradingStats || null,
  };

  const msg = await anthropic.messages.create({
    model: modelOverride || ANTHROPIC_MODEL,
    max_tokens: 1500,
    system: SYSTEM_PROMPT,
    messages: [
      {
        role: 'user',
        content: `Analyze this stock and return only the JSON object described in the system prompt.\n\nDATA:\n${JSON.stringify(payload, null, 2)}`,
      },
    ],
  });

  const text = msg.content
    .filter((b) => b.type === 'text')
    .map((b) => b.text)
    .join('\n')
    .trim();

  // Strip code fences if Claude added them.
  const cleaned = text.replace(/^```(?:json)?/i, '').replace(/```$/i, '').trim();

  let parsed;
  try {
    parsed = JSON.parse(cleaned);
  } catch (e) {
    // Last-chance: pull the first {...} block.
    const m = cleaned.match(/\{[\s\S]*\}/);
    if (!m) throw new Error('Claude did not return JSON');
    parsed = JSON.parse(m[0]);
  }
  return parsed;
}

// --- Routes ----------------------------------------------------------------

function normalizeAssetType(t) {
  return String(t || '').toLowerCase() === 'crypto' ? 'crypto' : 'stock';
}

app.post('/analyze', async (req, res) => {
  // Inputs:
  //   symbols:  ["AAPL", "NVDA"]                              (assumed stocks, back-compat)
  //   items:    [{symbol:"BTC", type:"crypto"}, ...]          (new, typed)
  //   positions:[{symbol, assetType, shares, avgBuyPrice}, ...]
  const requested = new Map(); // sym → assetType

  for (const s of req.body?.symbols || []) {
    const sym = String(s).toUpperCase().trim();
    if (sym) requested.set(`${sym}:stock`, { symbol: sym, assetType: 'stock' });
  }
  for (const it of req.body?.items || []) {
    if (!it || !it.symbol) continue;
    const sym = String(it.symbol).toUpperCase().trim();
    const at = normalizeAssetType(it.type || it.assetType);
    if (sym) requested.set(`${sym}:${at}`, { symbol: sym, assetType: at });
  }

  const positionsByKey = {};
  for (const p of req.body?.positions || []) {
    if (!p || !p.symbol) continue;
    const sym = String(p.symbol).toUpperCase().trim();
    const at = normalizeAssetType(p.assetType);
    const key = `${sym}:${at}`;
    positionsByKey[key] = {
      symbol: sym,
      assetType: at,
      shares: Number(p.shares) || 0,
      avgBuyPrice: Number(p.avgBuyPrice) || 0,
      openedAt: p.openedAt || null,
      realizedPnl: Number(p.realizedPnl) || 0,
    };
    requested.set(key, { symbol: sym, assetType: at });
  }

  const items = Array.from(requested.values());
  if (!items.length) return res.status(400).json({ error: 'symbols/items/positions required' });
  if (items.length > 15) return res.status(400).json({ error: 'max 15 assets per call' });

  const modelInUse = pickModel(req.body?.model);

  // Trade history keyed by symbol so we can attach only the relevant slice
  // to each Claude call (keeps token usage in check).
  const historyBySymbol = {};
  for (const t of req.body?.tradeHistory || []) {
    if (!t || !t.symbol) continue;
    const sym = String(t.symbol).toUpperCase();
    (historyBySymbol[sym] = historyBySymbol[sym] || []).push(t);
  }
  // Cap per-symbol to the most recent 5 to keep prompts compact.
  for (const sym of Object.keys(historyBySymbol)) {
    historyBySymbol[sym] = historyBySymbol[sym]
      .sort((a, b) => new Date(b.closedAt) - new Date(a.closedAt))
      .slice(0, 5);
  }
  const tradingStats = req.body?.tradingStats || null;

  const results = [];
  for (const { symbol, assetType } of items) {
    try {
      const [quote, overview, news, history] = await Promise.all([
        fetchQuote(symbol, assetType),
        fetchOverview(symbol, assetType),
        fetchNews(symbol, assetType),
        fetchHistory(symbol, assetType, 250),
      ]);
      if (!quote || quote.price == null || quote.price === 0) {
        results.push({ symbol, assetType, error: 'no quote data (check ticker or API key)' });
        continue;
      }
      const analytics = buildAnalytics(history);
      const position = positionsByKey[`${symbol}:${assetType}`] || null;
      const signal = await askClaude(
        symbol, assetType, quote, overview, news, position, analytics, modelInUse,
        historyBySymbol[symbol] || null,
        tradingStats,
      );
      results.push({
        symbol,
        assetType,
        quote,
        overview,
        analytics,
        newsCount: news.length,
        position,
        analysis: signal,
        generatedAt: new Date().toISOString(),
      });
    } catch (err) {
      console.error(`[analyze] ${symbol} (${assetType})`, err);
      results.push({ symbol, assetType, error: err.message || 'failed' });
    }
  }

  res.json({ results, model: modelInUse });
});

app.get('/quote/:symbol', async (req, res) => {
  try {
    const at = normalizeAssetType(req.query.type);
    const q = await fetchQuote(req.params.symbol.toUpperCase(), at);
    res.json(q);
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// --- Discovery scanner -----------------------------------------------------
// Returns two lists for the client:
//   hype:   trending tickers/coins right now (potential momentum buys)
//   dipBuy: oscillating tickers/coins currently near the low of a 60-day range
// Cached for 30 minutes to avoid burning the LLM budget on every app open.

async function trendingCryptos() {
  const cacheKey = 'trending:crypto';
  const hit = cache.get(cacheKey);
  if (hit) return hit;
  try {
    const r = await fetch('https://api.coingecko.com/api/v3/search/trending');
    if (!r.ok) return [];
    const j = await r.json();
    const out = (j.coins || []).slice(0, 7).map((c) => ({
      symbol: (c.item?.symbol || '').toUpperCase(),
      name: c.item?.name,
      coinId: c.item?.id,
      assetType: 'crypto',
    }));
    cache.set(cacheKey, out, 1800);
    return out;
  } catch (_) {
    return [];
  }
}

async function gainerStocks() {
  // Finnhub doesn't have a free top-gainers endpoint, so we screen a small
  // universe of popular hype-prone tickers. Easy to extend.
  const universe = [
    'TSLA', 'NVDA', 'AMD', 'PLTR', 'GME', 'AMC', 'AAPL', 'META',
    'COIN', 'MSTR', 'RIVN', 'LCID', 'SOFI', 'NIO', 'BBAI', 'SMCI', 'ARM',
    'AVGO', 'NFLX', 'DIS', 'BABA', 'INTC', 'F', 'UBER', 'SHOP', 'CRM',
  ];
  const cacheKey = 'trending:stocks';
  const hit = cache.get(cacheKey);
  if (hit) return hit;
  const rows = [];
  for (const sym of universe) {
    try {
      const q = await fetchStockQuote(sym);
      if (q && q.changePercent != null) {
        rows.push({ symbol: sym, assetType: 'stock', changePercent: q.changePercent });
      }
    } catch (_) {}
  }
  rows.sort((a, b) => Math.abs(b.changePercent) - Math.abs(a.changePercent));
  const out = rows.slice(0, 8);
  cache.set(cacheKey, out, 600);
  return out;
}

async function scanDipBuys() {
  // A "dip buy" candidate is an asset currently in the bottom 25% of its
  // 60-day range AND showing at least a few oscillation flips (so it tends
  // to bounce, not bleed in a straight line).
  const stockUniverse = ['AAPL', 'NVDA', 'MSFT', 'GOOGL', 'META', 'TSLA', 'AMD',
    'NFLX', 'AVGO', 'SHOP', 'UBER', 'DIS', 'SOFI', 'PLTR', 'COIN'];
  const cryptoUniverse = ['BTC', 'ETH', 'SOL', 'ADA', 'AVAX', 'DOT', 'LINK',
    'MATIC', 'NEAR', 'ATOM', 'OP', 'ARB'];

  const cacheKey = 'dipbuy:scan';
  const hit = cache.get(cacheKey);
  if (hit) return hit;

  const out = [];
  for (const universe of [
    { syms: stockUniverse, type: 'stock' },
    { syms: cryptoUniverse, type: 'crypto' },
  ]) {
    for (const sym of universe.syms) {
      const hist = await fetchHistory(sym, universe.type, 60);
      const stats = rangePosition(hist, 60);
      if (!stats) continue;
      // Oscillation: count 5-day direction flips.
      let flips = 0;
      let prev = 0;
      for (let i = 5; i < hist.length; i++) {
        const d = hist[i].close - hist[i - 5].close;
        const s = d > 0 ? 1 : d < 0 ? -1 : 0;
        if (s !== 0 && prev !== 0 && s !== prev) flips++;
        if (s !== 0) prev = s;
      }
      if (stats.rangePositionPct <= 30 && flips >= 2) {
        out.push({
          symbol: sym,
          assetType: universe.type,
          rangeHigh: stats.rangeHigh,
          rangeLow: stats.rangeLow,
          rangePositionPct: stats.rangePositionPct,
          oscillationFlips: flips,
          days: stats.days,
        });
      }
    }
  }
  out.sort((a, b) => a.rangePositionPct - b.rangePositionPct);
  cache.set(cacheKey, out, 1800);
  return out;
}

app.get('/discover', async (_req, res) => {
  try {
    const [hypeStocks, hypeCryptos, dipBuy] = await Promise.all([
      gainerStocks(),
      trendingCryptos(),
      scanDipBuys(),
    ]);
    res.json({
      hype: [...hypeStocks, ...hypeCryptos],
      dipBuy,
      generatedAt: new Date().toISOString(),
    });
  } catch (err) {
    console.error('[discover]', err);
    res.status(500).json({ error: err.message });
  }
});

app.listen(PORT, () => {
  console.log(`[stock-agent] backend listening on :${PORT}`);
  console.log(`[stock-agent] model=${ANTHROPIC_MODEL}`);
});
