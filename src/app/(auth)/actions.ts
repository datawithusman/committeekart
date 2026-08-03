/*
 * Authentication server actions.
 * These handle signup, login, and logout on the server side.
 * Uses Supabase Auth with email and password.
 */

"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { createSupabaseServerClient } from "@/lib/supabase/server";
import { sanitizeInternalRedirect } from "@/lib/redirects";
import { validateLoginInput, validateSignupInput } from "@/lib/validation";

/** Standard error messages in Roman Urdu for user friendliness. */
const ERROR_MESSAGES = {
  invalid_credentials: "Email ya password ghalat hai.",
  email_taken: "Yeh email pehle se registered hai. Login karein.",
  weak_password: "Password kam az kam 8 characters ka hona chahiye.",
  default: "Kuch masla ho gaya. Dobara koshish karein.",
};

/**
 * Convert Supabase auth error codes into user friendly messages.
 */
function getErrorMessage(errorCode: string | undefined): string {
  switch (errorCode) {
    case "invalid_credentials":
      return ERROR_MESSAGES.invalid_credentials;
    case "email_taken":
    case "email_exists":
    case "user_already_exists":
      return ERROR_MESSAGES.email_taken;
    case "weak_password":
      return ERROR_MESSAGES.weak_password;
    default:
      return ERROR_MESSAGES.default;
  }
}

function authRedirectPath(
  pathname: "/login" | "/signup",
  values: Record<string, string | undefined>
): string {
  const params = new URLSearchParams();
  for (const [key, value] of Object.entries(values)) {
    if (value) params.set(key, value);
  }
  const query = params.toString();
  return query ? `${pathname}?${query}` : pathname;
}

/**
 * Signup action: creates a new user account.
 * Also creates a profile row automatically via database trigger.
 */
export async function signup(formData: FormData) {
  const redirectTo = sanitizeInternalRedirect(
    formData.get("redirect") as string | null
  );
  const validation = validateSignupInput({
    email: String(formData.get("email") || ""),
    password: String(formData.get("password") || ""),
    fullName: String(formData.get("fullName") || ""),
  });

  if (!validation.success) {
    redirect(
      authRedirectPath("/signup", {
        error: validation.error,
        redirect: redirectTo,
      })
    );
  }

  const { email, password, fullName } = validation.data;

  const supabase = await createSupabaseServerClient();

  const { data, error } = await supabase.auth.signUp({
    email,
    password,
    options: {
      data: {
        full_name: fullName,
      },
    },
  });

  if (error) {
    redirect(
      authRedirectPath("/signup", {
        error: getErrorMessage(error.code),
        redirect: redirectTo,
      })
    );
  }

  // If email confirmation is enabled, user needs to verify.
  // If disabled (common in dev), they are logged in immediately.
  if (data.user && !data.session) {
    redirect(
      authRedirectPath("/login", {
        message: "Account bana! Email verify karke login karein.",
        redirect: redirectTo,
      })
    );
  }

  revalidatePath("/", "layout");
  redirect(redirectTo);
}

/**
 * Login action: authenticates an existing user.
 * Honors the "redirect" query param so deep links work after login.
 */
export async function login(formData: FormData) {
  const redirectTo = sanitizeInternalRedirect(
    formData.get("redirect") as string | null
  );
  const validation = validateLoginInput(
    String(formData.get("email") || ""),
    String(formData.get("password") || "")
  );

  if (!validation.success) {
    redirect(
      authRedirectPath("/login", {
        error: validation.error,
        redirect: redirectTo,
      })
    );
  }

  const { email, password } = validation.data;

  const supabase = await createSupabaseServerClient();

  const { error } = await supabase.auth.signInWithPassword({
    email,
    password,
  });

  if (error) {
    redirect(
      authRedirectPath("/login", {
        error: getErrorMessage(error.code),
        redirect: redirectTo,
      })
    );
  }

  revalidatePath("/", "layout");
  redirect(redirectTo);
}

/**
 * Logout action: signs out the current user.
 */
export async function logout() {
  const supabase = await createSupabaseServerClient();
  await supabase.auth.signOut();
  revalidatePath("/", "layout");
  redirect("/login");
}
