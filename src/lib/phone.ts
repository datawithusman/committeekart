const PHONE_CHARACTERS = /^[+\d\s()-]+$/;

/** Normalize common Pakistan/local and international formats for wa.me URLs. */
export function normalizePhoneForWhatsApp(
  value: string | null | undefined
): string | null {
  if (typeof value !== "string") return null;

  const raw = value.trim();
  if (!raw || !PHONE_CHARACTERS.test(raw)) return null;

  let digits = raw.replace(/\D/g, "");

  if (digits.startsWith("00")) {
    digits = digits.slice(2);
  }

  if (digits.startsWith("03") && digits.length === 11) {
    digits = `92${digits.slice(1)}`;
  } else if (digits.startsWith("3") && digits.length === 10) {
    digits = `92${digits}`;
  }

  if (digits.length < 8 || digits.length > 15 || /^0+$/.test(digits)) {
    return null;
  }

  return digits;
}
