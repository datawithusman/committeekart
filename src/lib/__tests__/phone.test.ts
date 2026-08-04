import { describe, expect, it } from "vitest";
import { normalizePhoneForWhatsApp } from "../phone";

describe("normalizePhoneForWhatsApp", () => {
  it.each([
    ["0300 1234567", "923001234567"],
    ["0300-123-4567", "923001234567"],
    ["+92 300 1234567", "923001234567"],
    ["0092 300 1234567", "923001234567"],
    ["3001234567", "923001234567"],
  ])("normalizes Pakistani number %j", (input, expected) => {
    expect(normalizePhoneForWhatsApp(input)).toBe(expected);
  });

  it("preserves a valid explicit international number", () => {
    expect(normalizePhoneForWhatsApp("+971 50 123 4567")).toBe(
      "971501234567"
    );
  });

  it.each([null, undefined, "", "123", "phone: 03001234567", "0000000000"])(
    "rejects unusable number %j",
    (input) => {
      expect(normalizePhoneForWhatsApp(input)).toBeNull();
    }
  );
});
