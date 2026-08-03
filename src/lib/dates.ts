const ISO_DATE_PATTERN = /^(\d{4})-(\d{2})-(\d{2})$/;

function parseIsoDate(value: string): {
  year: number;
  monthIndex: number;
  day: number;
} {
  const match = ISO_DATE_PATTERN.exec(value);
  if (!match) throw new RangeError("Invalid date");

  const year = Number(match[1]);
  const monthIndex = Number(match[2]) - 1;
  const day = Number(match[3]);

  if (year < 1900 || year > 9999 || monthIndex < 0 || monthIndex > 11) {
    throw new RangeError("Invalid date");
  }

  const parsed = new Date(Date.UTC(year, monthIndex, day));
  if (
    parsed.getUTCFullYear() !== year ||
    parsed.getUTCMonth() !== monthIndex ||
    parsed.getUTCDate() !== day
  ) {
    throw new RangeError("Invalid date");
  }

  return { year, monthIndex, day };
}

export function isValidIsoDate(value: string): boolean {
  try {
    parseIsoDate(value);
    return true;
  } catch {
    return false;
  }
}

/**
 * Add calendar months to an ISO date without JavaScript's month-overflow bug.
 * A date such as January 31 becomes February 28/29 instead of March 2/3.
 */
export function addMonthsToDateString(
  isoDate: string,
  monthOffset: number
): string {
  if (!Number.isInteger(monthOffset)) {
    throw new RangeError("Month offset must be an integer");
  }

  const { year, monthIndex, day } = parseIsoDate(isoDate);
  const absoluteMonth = year * 12 + monthIndex + monthOffset;
  const targetYear = Math.floor(absoluteMonth / 12);
  const targetMonth = ((absoluteMonth % 12) + 12) % 12;

  if (targetYear < 1900 || targetYear > 9999) {
    throw new RangeError("Invalid date");
  }

  const lastDayOfTargetMonth = new Date(
    Date.UTC(targetYear, targetMonth + 1, 0)
  ).getUTCDate();
  const targetDay = Math.min(day, lastDayOfTargetMonth);

  return [
    String(targetYear).padStart(4, "0"),
    String(targetMonth + 1).padStart(2, "0"),
    String(targetDay).padStart(2, "0"),
  ].join("-");
}
