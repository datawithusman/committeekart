export type ValidationResult<T> =
  | { success: true; data: T }
  | { success: false; error: string };

export interface SignupInput {
  fullName: string;
  email: string;
  password: string;
}

const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const UUID_PATTERN =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

function normalizeEmail(email: string): string {
  return email.trim().toLowerCase();
}

function isValidEmail(email: string): boolean {
  return email.length <= 254 && EMAIL_PATTERN.test(email);
}

export function validateSignupInput(
  input: SignupInput
): ValidationResult<SignupInput> {
  const fullName = input.fullName.trim();
  const email = normalizeEmail(input.email);
  const password = input.password;

  if (
    fullName.length < 1 ||
    fullName.length > 100 ||
    /[\u0000-\u001F\u007F]/.test(fullName)
  ) {
    return {
      success: false,
      error: "Naam 1 se 100 characters ke beech hona chahiye.",
    };
  }

  if (!isValidEmail(email)) {
    return { success: false, error: "Email address sahi format mein likhein." };
  }

  if (password.length < 8 || password.length > 128) {
    return {
      success: false,
      error: "Password 8 se 128 characters ke beech hona chahiye.",
    };
  }

  if (!/[A-Za-z]/.test(password)) {
    return { success: false, error: "Password mein kam az kam ek letter hona chahiye." };
  }

  if (!/\d/.test(password)) {
    return { success: false, error: "Password mein kam az kam ek number hona chahiye." };
  }

  return { success: true, data: { fullName, email, password } };
}

export function validateLoginInput(
  rawEmail: string,
  password: string
): ValidationResult<{ email: string; password: string }> {
  const email = normalizeEmail(rawEmail);
  if (!isValidEmail(email) || !password || password.length > 128) {
    return { success: false, error: "Email ya password sahi nahi hai." };
  }

  return { success: true, data: { email, password } };
}

export function validateUuid(value: string): boolean {
  return UUID_PATTERN.test(value);
}
