import { describe, expect, it } from "vitest";
import { sanitizeInternalRedirect } from "../redirects";

describe("sanitizeInternalRedirect", () => {
  it("preserves a valid internal invite path with query parameters", () => {
    expect(
      sanitizeInternalRedirect("/invite/token-123?source=whatsapp")
    ).toBe("/invite/token-123?source=whatsapp");
  });

  it.each([
    "https://evil.example/phish",
    "//evil.example/phish",
    "///evil.example/phish",
    "/\\evil.example/phish",
    "\\evil.example/phish",
    "javascript:alert(1)",
    "/dashboard\r\nX-Injected: yes",
    "dashboard",
    "",
  ])("rejects unsafe redirect value %j", (value) => {
    expect(sanitizeInternalRedirect(value)).toBe("/dashboard");
  });

  it("uses the supplied fallback for missing values", () => {
    expect(sanitizeInternalRedirect(null, "/")).toBe("/");
    expect(sanitizeInternalRedirect(undefined, "/login")).toBe("/login");
  });
});
