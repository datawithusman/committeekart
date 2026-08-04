import { describe, expect, it } from "vitest";
import { addMonthsToDateString, isValidIsoDate } from "../dates";

describe("isValidIsoDate", () => {
  it.each(["2027-01-31", "2028-02-29"])("accepts valid date %s", (value) => {
    expect(isValidIsoDate(value)).toBe(true);
  });

  it.each(["", "2027-02-29", "2027-02-30", "2027-13-01", "31-01-2027"])(
    "rejects invalid date %j",
    (value) => {
      expect(isValidIsoDate(value)).toBe(false);
    }
  );
});

describe("addMonthsToDateString", () => {
  it("clamps January 31 to the final day of February", () => {
    expect(addMonthsToDateString("2027-01-31", 1)).toBe("2027-02-28");
    expect(addMonthsToDateString("2028-01-31", 1)).toBe("2028-02-29");
  });

  it("clamps a 31-day date when the target month has 30 days", () => {
    expect(addMonthsToDateString("2027-03-31", 1)).toBe("2027-04-30");
  });

  it("preserves the day for ordinary month changes", () => {
    expect(addMonthsToDateString("2027-07-15", 7)).toBe("2028-02-15");
  });

  it("supports moving backward across a year boundary", () => {
    expect(addMonthsToDateString("2027-01-15", -2)).toBe("2026-11-15");
  });

  it.each(["", "2027-02-29", "2027-13-01", "31-01-2027"])(
    "rejects invalid ISO date %j",
    (value) => {
      expect(() => addMonthsToDateString(value, 1)).toThrow("Invalid date");
    }
  );

  it("rejects a non-integer month offset", () => {
    expect(() => addMonthsToDateString("2027-01-01", 1.5)).toThrow(
      "Month offset must be an integer"
    );
  });
});
