// Money as words, for the few pushes that say an amount.
//
// The phone formats every amount it draws (`Money` in Core/Models/Finance.swift)
// and owns the locale; the server has none. A push is the one place an amount
// leaves as text, so this mirrors the phone's table of subunit digits (the
// stored integer is in minor units, and 120 lira is 12000) and formats in
// English, the language every money push is in today.

const ZERO_DECIMAL = new Set([
  "BIF", "CLP", "DJF", "GNF", "ISK", "JPY", "KMF", "KRW", "PYG",
  "RWF", "UGX", "UYI", "VND", "VUV", "XAF", "XOF", "XPF",
]);
const THREE_DECIMAL = new Set(["BHD", "IQD", "JOD", "KWD", "LYD", "OMR", "TND"]);

/** Subunit digits of a currency, as the phone counts them. */
export function fractionDigits(currency: string): number {
  const code = currency.toUpperCase();
  if (ZERO_DECIMAL.has(code)) return 0;
  if (THREE_DECIMAL.has(code)) return 3;
  return 2;
}

/**
 * `12000` TRY as "₺120", `1250` EUR as "€12.50". Whole amounts drop their
 * zeros, the way people say them. Falls back to "120.00 TRY" for a code the
 * runtime's tables do not know.
 */
export function formatMoney(minor: number, currency: string): string {
  const digits = fractionDigits(currency);
  const value = minor / 10 ** digits;
  const shown = Number.isInteger(value) ? 0 : digits;
  try {
    return new Intl.NumberFormat("en", {
      style: "currency",
      currency: currency.toUpperCase(),
      minimumFractionDigits: shown,
      maximumFractionDigits: shown,
    }).format(value);
  } catch {
    return `${value.toFixed(shown)} ${currency.toUpperCase()}`;
  }
}
