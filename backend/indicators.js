// Technical indicator library — pure functions over OHLCV arrays.
//
// Inputs are arrays of bars in chronological order, oldest first:
//   bars: [{ date, open?, high?, low?, close, volume? }, ...]
// Functions are forgiving: if a series is too short for an indicator,
// they return null rather than NaN. Callers should treat null as "skip".
//
// Naming sticks to industry conventions so analysts reading the code feel at
// home: rsi(14), macd(12,26,9), bb(20,2), atr(14), stoch(14,3,3).

export function lastClose(bars) {
  return bars.length ? bars[bars.length - 1].close : null;
}

export function sma(bars, period) {
  if (bars.length < period) return null;
  let sum = 0;
  for (let i = bars.length - period; i < bars.length; i++) sum += bars[i].close;
  return sum / period;
}

export function smaSeries(values, period) {
  if (values.length < period) return [];
  const out = new Array(values.length).fill(null);
  let sum = 0;
  for (let i = 0; i < values.length; i++) {
    sum += values[i];
    if (i >= period) sum -= values[i - period];
    if (i >= period - 1) out[i] = sum / period;
  }
  return out;
}

export function emaSeries(values, period) {
  if (values.length < period) return [];
  const k = 2 / (period + 1);
  const out = new Array(values.length).fill(null);
  // seed with SMA of first `period` values
  let seed = 0;
  for (let i = 0; i < period; i++) seed += values[i];
  out[period - 1] = seed / period;
  for (let i = period; i < values.length; i++) {
    out[i] = values[i] * k + out[i - 1] * (1 - k);
  }
  return out;
}

export function ema(bars, period) {
  const series = emaSeries(bars.map((b) => b.close), period);
  return series.length ? series[series.length - 1] : null;
}

// Wilder's RSI. Returns last value and a short history (last 5 values) for
// trend context.
export function rsi(bars, period = 14) {
  if (bars.length < period + 1) return null;
  const closes = bars.map((b) => b.close);
  let gains = 0;
  let losses = 0;
  for (let i = 1; i <= period; i++) {
    const diff = closes[i] - closes[i - 1];
    if (diff >= 0) gains += diff;
    else losses -= diff;
  }
  let avgGain = gains / period;
  let avgLoss = losses / period;
  const series = [];
  let value = avgLoss === 0 ? 100 : 100 - 100 / (1 + avgGain / avgLoss);
  series.push(value);
  for (let i = period + 1; i < closes.length; i++) {
    const diff = closes[i] - closes[i - 1];
    const gain = diff > 0 ? diff : 0;
    const loss = diff < 0 ? -diff : 0;
    avgGain = (avgGain * (period - 1) + gain) / period;
    avgLoss = (avgLoss * (period - 1) + loss) / period;
    value = avgLoss === 0 ? 100 : 100 - 100 / (1 + avgGain / avgLoss);
    series.push(value);
  }
  return {
    value: round(series[series.length - 1], 2),
    last5: series.slice(-5).map((v) => round(v, 2)),
  };
}

export function macd(bars, fast = 12, slow = 26, signal = 9) {
  if (bars.length < slow + signal) return null;
  const closes = bars.map((b) => b.close);
  const emaFast = emaSeries(closes, fast);
  const emaSlow = emaSeries(closes, slow);
  const macdLine = closes.map((_, i) =>
    emaFast[i] != null && emaSlow[i] != null ? emaFast[i] - emaSlow[i] : null,
  );
  // signal line is EMA of macdLine, skipping nulls
  const macdValid = macdLine.filter((v) => v != null);
  const signalSeries = emaSeries(macdValid, signal);
  const macdNow = macdLine[macdLine.length - 1];
  const signalNow = signalSeries[signalSeries.length - 1];
  if (macdNow == null || signalNow == null) return null;
  const hist = macdNow - signalNow;
  // 3-bar histogram trend (rising / falling)
  const histPrev = (() => {
    // build histogram series for last 5
    const out = [];
    for (let i = 0; i < signalSeries.length; i++) {
      const m = macdValid[i];
      const s = signalSeries[i];
      if (m != null && s != null) out.push(m - s);
    }
    return out.slice(-5);
  })();
  return {
    macd: round(macdNow, 4),
    signal: round(signalNow, 4),
    histogram: round(hist, 4),
    histLast5: histPrev.map((v) => round(v, 4)),
    bullishCross: macdNow > signalNow && (histPrev[histPrev.length - 2] ?? 0) <= 0,
    bearishCross: macdNow < signalNow && (histPrev[histPrev.length - 2] ?? 0) >= 0,
  };
}

export function bollinger(bars, period = 20, stdev = 2) {
  if (bars.length < period) return null;
  const closes = bars.map((b) => b.close).slice(-period);
  const mean = closes.reduce((a, b) => a + b, 0) / period;
  const variance =
    closes.reduce((acc, v) => acc + (v - mean) * (v - mean), 0) / period;
  const sd = Math.sqrt(variance);
  const upper = mean + stdev * sd;
  const lower = mean - stdev * sd;
  const price = closes[closes.length - 1];
  const positionPct = upper === lower ? 50 : ((price - lower) / (upper - lower)) * 100;
  return {
    upper: round(upper, 4),
    middle: round(mean, 4),
    lower: round(lower, 4),
    bandwidth: round(((upper - lower) / mean) * 100, 2),
    positionPct: round(positionPct, 1),
  };
}

// Wilder's ATR. If high/low aren't available (some crypto feeds), we fall back
// to close-to-close range which approximates ATR.
export function atr(bars, period = 14) {
  if (bars.length < period + 1) return null;
  const trs = [];
  for (let i = 1; i < bars.length; i++) {
    const prev = bars[i - 1].close;
    const high = bars[i].high ?? bars[i].close;
    const low = bars[i].low ?? bars[i].close;
    const tr = Math.max(high - low, Math.abs(high - prev), Math.abs(low - prev));
    trs.push(tr);
  }
  let atrVal = trs.slice(0, period).reduce((a, b) => a + b, 0) / period;
  for (let i = period; i < trs.length; i++) {
    atrVal = (atrVal * (period - 1) + trs[i]) / period;
  }
  const lastPrice = bars[bars.length - 1].close;
  return {
    value: round(atrVal, 4),
    pctOfPrice: lastPrice ? round((atrVal / lastPrice) * 100, 2) : null,
  };
}

export function stochastic(bars, kPeriod = 14, dPeriod = 3) {
  if (bars.length < kPeriod) return null;
  const recent = bars.slice(-kPeriod);
  let high = -Infinity;
  let low = Infinity;
  for (const b of recent) {
    const h = b.high ?? b.close;
    const l = b.low ?? b.close;
    if (h > high) high = h;
    if (l < low) low = l;
  }
  const close = bars[bars.length - 1].close;
  const k = high === low ? 50 : ((close - low) / (high - low)) * 100;
  // simple 3-period SMA of K as D
  const ks = [];
  for (let i = bars.length - dPeriod; i < bars.length; i++) {
    if (i < kPeriod) continue;
    const slice = bars.slice(i - kPeriod + 1, i + 1);
    let hi = -Infinity;
    let lo = Infinity;
    for (const b of slice) {
      const h = b.high ?? b.close;
      const l = b.low ?? b.close;
      if (h > hi) hi = h;
      if (l < lo) lo = l;
    }
    const c = bars[i].close;
    ks.push(hi === lo ? 50 : ((c - lo) / (hi - lo)) * 100);
  }
  const d = ks.length ? ks.reduce((a, b) => a + b, 0) / ks.length : null;
  return { k: round(k, 1), d: d == null ? null : round(d, 1) };
}

export function obv(bars) {
  if (bars.length < 2 || bars.some((b) => b.volume == null)) return null;
  let val = 0;
  for (let i = 1; i < bars.length; i++) {
    if (bars[i].close > bars[i - 1].close) val += bars[i].volume;
    else if (bars[i].close < bars[i - 1].close) val -= bars[i].volume;
  }
  return val;
}

// Annualised volatility of daily log returns (assuming ~252 trading days for
// stocks; we use the same for crypto for comparability).
export function volatility(bars, periods = 30) {
  if (bars.length < periods + 1) return null;
  const slice = bars.slice(-(periods + 1));
  const rets = [];
  for (let i = 1; i < slice.length; i++) {
    rets.push(Math.log(slice[i].close / slice[i - 1].close));
  }
  const mean = rets.reduce((a, b) => a + b, 0) / rets.length;
  const variance =
    rets.reduce((acc, v) => acc + (v - mean) * (v - mean), 0) / rets.length;
  const dailySd = Math.sqrt(variance);
  return {
    daily: round(dailySd * 100, 2),
    annualized: round(dailySd * Math.sqrt(252) * 100, 2),
  };
}

export function returns(bars) {
  const last = lastClose(bars);
  if (last == null) return null;
  const ago = (n) =>
    bars.length > n ? round(((last - bars[bars.length - 1 - n].close) / bars[bars.length - 1 - n].close) * 100, 2) : null;
  return {
    d1: ago(1),
    d5: ago(5),
    d20: ago(20),
    d60: ago(60),
    d200: ago(200),
  };
}

export function maxDrawdown(bars, lookback = 90) {
  if (bars.length < 2) return null;
  const slice = bars.slice(-lookback);
  let peak = -Infinity;
  let maxDd = 0;
  for (const b of slice) {
    if (b.close > peak) peak = b.close;
    const dd = (b.close - peak) / peak;
    if (dd < maxDd) maxDd = dd;
  }
  return round(maxDd * 100, 2);
}

export function rangePosition(bars, lookback = 60) {
  if (bars.length < 2) return null;
  const slice = bars.slice(-lookback);
  let hi = -Infinity;
  let lo = Infinity;
  for (const b of slice) {
    if (b.close > hi) hi = b.close;
    if (b.close < lo) lo = b.close;
  }
  const last = slice[slice.length - 1].close;
  const pct = hi === lo ? 50 : ((last - lo) / (hi - lo)) * 100;
  return {
    rangeHigh: round(hi, 4),
    rangeLow: round(lo, 4),
    rangePositionPct: round(pct, 1),
    days: slice.length,
  };
}

// Composite 0-100 "technical posture" score. 50 = neutral. Above 70 = bullish,
// below 30 = bearish. This is *not* a buy signal on its own — it's a summary
// for Claude to weigh alongside fundamentals + news.
export function technicalScore(snapshot) {
  let score = 50;
  const notes = [];

  // Trend alignment vs moving averages.
  const { price, sma20, sma50, sma200 } = snapshot;
  if (price != null && sma200 != null) {
    if (price > sma200) {
      score += 12;
      notes.push('above 200d MA (long-term uptrend)');
    } else {
      score -= 12;
      notes.push('below 200d MA (long-term downtrend)');
    }
  }
  if (price != null && sma50 != null) {
    score += price > sma50 ? 8 : -8;
    notes.push(price > sma50 ? 'above 50d MA' : 'below 50d MA');
  }
  if (price != null && sma20 != null) {
    score += price > sma20 ? 5 : -5;
  }
  if (sma50 != null && sma200 != null) {
    if (sma50 > sma200) {
      score += 5;
      notes.push('golden cross posture (50>200)');
    } else {
      score -= 5;
      notes.push('death cross posture (50<200)');
    }
  }

  // RSI: extremes give mean-reversion bias; mid-band is neutral.
  if (snapshot.rsi != null) {
    const r = snapshot.rsi;
    if (r < 30) {
      score += 10;
      notes.push(`RSI ${r} oversold`);
    } else if (r > 70) {
      score -= 10;
      notes.push(`RSI ${r} overbought`);
    } else if (r >= 50) {
      score += 3;
    } else {
      score -= 3;
    }
  }

  // MACD: trend + momentum.
  if (snapshot.macdHist != null) {
    if (snapshot.macdHist > 0) score += 6;
    else score -= 6;
    if (snapshot.macdBullCross) {
      score += 5;
      notes.push('MACD bullish cross');
    }
    if (snapshot.macdBearCross) {
      score -= 5;
      notes.push('MACD bearish cross');
    }
  }

  // Bollinger Band position.
  if (snapshot.bbPositionPct != null) {
    const p = snapshot.bbPositionPct;
    if (p < 10) {
      score += 6;
      notes.push('near lower Bollinger (oversold)');
    } else if (p > 90) {
      score -= 6;
      notes.push('near upper Bollinger (overbought)');
    }
  }

  // 60-day range position: bottom = mean-reversion buy, top = trim.
  if (snapshot.rangePositionPct != null) {
    const p = snapshot.rangePositionPct;
    if (p < 25) {
      score += 4;
    } else if (p > 80) {
      score -= 4;
    }
  }

  // Recent momentum.
  if (snapshot.return20 != null) {
    if (snapshot.return20 > 10) score += 3;
    else if (snapshot.return20 < -10) score -= 3;
  }

  score = Math.max(0, Math.min(100, Math.round(score)));
  return { score, notes };
}

function round(n, decimals = 2) {
  if (n == null || !Number.isFinite(n)) return null;
  const f = Math.pow(10, decimals);
  return Math.round(n * f) / f;
}
