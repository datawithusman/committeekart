import { describe, expect, it } from "vitest";
import { csvEscape, createCsvFilename } from "../csv";

describe("csvEscape", () => {
  it("escapes commas, quotes, and newlines according to CSV rules", () => {
    expect(csvEscape('Ali, "AJ"')).toBe('"Ali, ""AJ"""');
    expect(csvEscape("first\nsecond")).toBe('"first\nsecond"');
    expect(csvEscape("first\rsecond")).toBe('"first\rsecond"');
  });

  it.each(["=2+2", "+SUM(A1:A2)", "-10+20", "@IMPORTXML(A1)", "  =1+1"])(
    "neutralizes spreadsheet formula value %j",
    (value) => {
      expect(csvEscape(value).startsWith("'")).toBe(true);
    }
  );

  it("handles empty and primitive values", () => {
    expect(csvEscape(null)).toBe("");
    expect(csvEscape(undefined)).toBe("");
    expect(csvEscape(5000)).toBe("5000");
  });
});

describe("createCsvFilename", () => {
  it("creates a lowercase header-safe report filename", () => {
    expect(createCsvFilename("Office Committee 2027")).toBe(
      "office_committee_2027_report.csv"
    );
  });

  it("removes header control characters and punctuation", () => {
    expect(createCsvFilename('Family\r\n"Committee"')).toBe(
      "family_committee_report.csv"
    );
  });

  it("uses a stable fallback when no ASCII slug remains", () => {
    expect(createCsvFilename("فیملی کمیٹی")).toBe("committee_report.csv");
  });
});
