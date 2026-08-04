const INTERNAL_REDIRECT_BASE = "https://committeekart.invalid";

/**
 * Accept only same-origin application paths for post-authentication redirects.
 * Next.js redirect() also accepts absolute URLs, so checking startsWith("/")
 * alone is not sufficient because protocol-relative URLs start with a slash.
 */
export function sanitizeInternalRedirect(
  value: string | null | undefined,
  fallback = "/dashboard"
): string {
  if (typeof value !== "string") return fallback;

  const candidate = value.trim();
  if (
    !candidate.startsWith("/") ||
    candidate.startsWith("//") ||
    candidate.includes("\\") ||
    /[\u0000-\u001F\u007F]/.test(candidate)
  ) {
    return fallback;
  }

  try {
    const base = new URL(INTERNAL_REDIRECT_BASE);
    const parsed = new URL(candidate, base);

    if (parsed.origin !== base.origin) return fallback;

    return `${parsed.pathname}${parsed.search}${parsed.hash}`;
  } catch {
    return fallback;
  }
}
