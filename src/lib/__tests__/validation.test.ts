import { describe, expect, it } from "vitest";
import {
  validateLoginInput,
  validateSignupInput,
  validateUuid,
} from "../validation";

describe("validateSignupInput", () => {
  it("normalizes a valid signup payload", () => {
    expect(
      validateSignupInput({
        fullName: "  Ali Raza  ",
        email: "  ALI@example.com ",
        password: "safePass123",
      })
    ).toEqual({
      success: true,
      data: {
        fullName: "Ali Raza",
        email: "ali@example.com",
        password: "safePass123",
      },
    });
  });

  it.each([
    [{ fullName: "", email: "ali@example.com", password: "safePass123" }, "Naam"],
    [{ fullName: "Ali", email: "not-an-email", password: "safePass123" }, "Email"],
    [{ fullName: "Ali", email: "ali@example.com", password: "short1" }, "8 characters"],
    [{ fullName: "Ali", email: "ali@example.com", password: "onlyletters" }, "number"],
    [{ fullName: "Ali", email: "ali@example.com", password: "12345678" }, "letter"],
  ])("rejects invalid signup payload %#", (input, message) => {
    const result = validateSignupInput(input);
    expect(result.success).toBe(false);
    if (!result.success) expect(result.error).toContain(message);
  });
});

describe("validateLoginInput", () => {
  it("normalizes a valid email without changing the password", () => {
    expect(validateLoginInput(" USER@EXAMPLE.COM ", " secret value ")).toEqual({
      success: true,
      data: { email: "user@example.com", password: " secret value " },
    });
  });

  it("rejects malformed credentials before calling the auth provider", () => {
    expect(validateLoginInput("wrong", "").success).toBe(false);
  });
});

describe("validateUuid", () => {
  it("accepts a canonical UUID and rejects malformed IDs", () => {
    expect(validateUuid("bfc27465-21e4-4e4d-873f-b1a9acba6d18")).toBe(true);
    expect(validateUuid("not-a-uuid")).toBe(false);
  });
});
