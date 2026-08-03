const FORMULA_PREFIX = /^[\t\r ]*[=+\-@]/;

/**
 * Convert a value to a CSV-safe cell and neutralize spreadsheet formulas.
 * User-controlled cells beginning with =, +, -, or @ can execute when opened
 * in desktop spreadsheet software, even when the CSV field is quoted.
 */
export function csvEscape(
  value: string | number | null | undefined
): string {
  if (value === null || value === undefined) return "";

  let cell = String(value);
  if (FORMULA_PREFIX.test(cell)) {
    cell = `'${cell}`;
  }

  if (
    cell.includes(",") ||
    cell.includes('"') ||
    cell.includes("\n") ||
    cell.includes("\r")
  ) {
    return `"${cell.replace(/"/g, '""')}"`;
  }

  return cell;
}

/** Create an ASCII-only filename safe for a Content-Disposition header. */
export function createCsvFilename(committeeName: string): string {
  const slug = committeeName
    .normalize("NFKD")
    .replace(/[\u0300-\u036f]/g, "")
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "_")
    .replace(/^_+|_+$/g, "")
    .slice(0, 80);

  return `${slug || "committee"}_report.csv`;
}
