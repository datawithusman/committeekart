/*
 * Committee server actions.
 * Handles creating a committee with members and generating the draw schedule.
 *
 * Flow:
 * 1. Validate form data (thorough server-side checks)
 * 2. Generate a complete draw-order permutation
 * 3. Call create_committee_atomic so every database write is transactional
 * 4. Redirect to the committee detail page
 */

"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { createSupabaseServerClient } from "@/lib/supabase/server";
import { generateDrawSchedule } from "@/lib/draw-schedule";
import { isValidIsoDate } from "@/lib/dates";

/** Allowed draw type values from the database enum. */
const VALID_DRAW_TYPES = ["lottery", "fixed", "auction"] as const;
type ValidDrawType = (typeof VALID_DRAW_TYPES)[number];

interface CreateCommitteeRpcResult {
  committee_id: string | null;
  error_msg: string | null;
}

/** Safely parse and validate a draw type string. */
function parseDrawType(value: string): ValidDrawType | null {
  return VALID_DRAW_TYPES.includes(value as ValidDrawType)
    ? (value as ValidDrawType)
    : null;
}

/** Redirect helper that preserves the error message in the URL. */
function redirectToError(message: string): never {
  redirect(`/committees/new?error=${encodeURIComponent(message)}`);
}

/**
 * Create a new committee with members and auto-generated draw schedule.
 *
 * The organizer is automatically added as the first member.
 * All other members are added by name and phone (no account required).
 *
 * Validation rules:
 * - Name: 1-100 characters
 * - Monthly amount: positive number, at least 100
 * - Duration: must equal total member count (ROSCA fairness guarantee)
 * - Draw type: must be one of lottery, fixed, auction
 * - Start date: valid date string
 * - Members: at least 1 external member (organizer is member 1)
 * - Member names: 1-100 characters each
 */
export async function createCommittee(formData: FormData) {
  const supabase = await createSupabaseServerClient();

  // Get the current user (organizer).
  const {
    data: { user },
  } = await supabase.auth.getUser();

  if (!user) {
    redirect("/login");
  }

  // ---- Extract and validate committee fields ----

  const name = (formData.get("name") as string)?.trim() || "";
  const description = (formData.get("description") as string)?.trim() || null;

  const monthlyAmountRaw = formData.get("monthlyAmount") as string;
  const monthlyAmount = Number(monthlyAmountRaw);
  const monthlyAmountIsValid =
    Number.isFinite(monthlyAmount) &&
    monthlyAmount >= 100 &&
    monthlyAmount <= 9999999999.99;

  const durationRaw = formData.get("durationMonths") as string;
  const durationMonths = Number(durationRaw);
  const durationIsValid =
    Number.isInteger(durationMonths) &&
    durationMonths >= 2 &&
    durationMonths <= 50;

  const drawTypeRaw = (formData.get("drawType") as string) || "";
  const drawType = parseDrawType(drawTypeRaw);

  const startDate = (formData.get("startDate") as string)?.trim() || "";

  // ---- Extract members ----
  // The form sends member names as member_0, member_1, etc.
  // And optionally member_phone_0, member_phone_1, etc.
  const memberEntries: { name: string; phone: string }[] = [];
  let memberIndex = 0;

  while (formData.has(`member_${memberIndex}`)) {
    const memberName = (formData.get(`member_${memberIndex}`) as string)?.trim() || "";
    const memberPhone =
      (formData.get(`member_phone_${memberIndex}`) as string)?.trim() || "";
    if (memberName) {
      memberEntries.push({ name: memberName, phone: memberPhone });
    }
    memberIndex++;
  }

  // The organizer is automatically added as a member.
  // So total member count = entered members + 1 (organizer).
  const totalMemberCount = memberEntries.length + 1;

  // ---- Validation ----

  if (!name || name.length > 100) {
    redirectToError("Committee ka naam 1 se 100 characters ke beech hona chahiye.");
  }

  if (!monthlyAmountIsValid) {
    redirectToError("Monthly amount kam az kam Rs. 100 hona chahiye.");
  }

  if (!durationIsValid) {
    redirectToError("Duration 2 se 50 months ke beech hona chahiye.");
  }

  if (!drawType) {
    redirectToError("Draw type sahi nahi hai. Lottery, Fixed, ya Auction chunein.");
  }

  if (!isValidIsoDate(startDate)) {
    redirectToError("Start date sahi nahi hai.");
  }

  if (totalMemberCount < 2) {
    redirectToError("Kam az kam 2 members chahiye (aap + 1 aur).");
  }

  // ROSCA fairness guarantee: duration must equal member count.
  // Each member gets the pot exactly once.
  if (durationMonths !== totalMemberCount) {
    redirectToError(
      `Duration (${durationMonths} months) aur members (${totalMemberCount}) barabar hone chahiye. ` +
        "Har member ko ek baar pot milna chahiye."
    );
  }

  // Validate member name lengths.
  for (const entry of memberEntries) {
    if (entry.name.length > 100) {
      redirectToError("Member ka naam 100 characters se lamba nahi ho sakta.");
    }
    if (entry.phone.length > 20) {
      redirectToError("Member ka phone number 20 characters se lamba nahi ho sakta.");
    }
  }

  if (description && description.length > 1000) {
    redirectToError("Description 1000 characters se lambi nahi ho sakti.");
  }

  // The database creates member UUIDs. The application only needs to pass a
  // permutation of member positions (0 is the organizer, 1+ are form members).
  const memberPositions = Array.from(
    { length: totalMemberCount },
    (_, index) => String(index)
  );
  const schedule = generateDrawSchedule({
    memberIds: memberPositions,
    durationMonths,
    drawType,
  });
  const drawOrder = schedule.map((entry) => Number(entry.memberId));

  const { data: rawResult, error: rpcError } = await supabase
    .rpc("create_committee_atomic", {
      p_name: name,
      p_description: description,
      p_monthly_amount: monthlyAmount,
      p_duration_months: durationMonths,
      p_draw_type: drawType,
      p_start_date: startDate,
      p_external_members: memberEntries,
      p_draw_order: drawOrder,
    })
    .single();

  const result = rawResult as unknown as CreateCommitteeRpcResult | null;
  if (rpcError || !result?.committee_id || result.error_msg) {
    console.error("Atomic committee creation failed:", rpcError?.code || "validation");
    redirectToError(
      result?.error_msg || "Committee banane mein masla ho gaya. Dobara koshish karein."
    );
  }

  revalidatePath("/dashboard");
  redirect(`/committees/${result.committee_id}`);
}
