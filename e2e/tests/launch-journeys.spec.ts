import { expect, test } from "@playwright/test";
import { AuthPage } from "../pages/AuthPage";
import { CommitteeDetailPage } from "../pages/CommitteeDetailPage";
import { CreateCommitteePage } from "../pages/CreateCommitteePage";

const PASSWORD = "SafePass123!";

function uniqueIdentity(prefix: string, parallelIndex: number) {
  const suffix = `${Date.now()}-${parallelIndex}-${crypto.randomUUID().slice(0, 8)}`;
  return {
    name: `${prefix} ${suffix.slice(-8)}`,
    email: `${prefix.toLowerCase()}-${suffix}@example.test`,
  };
}

function futureDate(daysAhead = 7) {
  return new Date(Date.now() + daysAhead * 86_400_000)
    .toISOString()
    .slice(0, 10);
}

test("organizer creates a committee and invited member gets a private read-only view", async ({
  page,
}, testInfo) => {
  const organizer = uniqueIdentity("Organizer", testInfo.parallelIndex);
  const member = uniqueIdentity("Fatima", testInfo.parallelIndex);
  const committeeName = `E2E Committee ${crypto.randomUUID().slice(0, 8)}`;
  const auth = new AuthPage(page);
  const createCommittee = new CreateCommitteePage(page);
  const committee = new CommitteeDetailPage(page);

  await auth.signup(organizer.name, organizer.email, PASSWORD);
  await expect(page).toHaveURL(/\/dashboard$/);

  await createCommittee.goto();
  await createCommittee.create({
    name: committeeName,
    description: "Disposable Playwright committee",
    monthlyAmount: "10000",
    durationMonths: "2",
    drawType: "fixed",
    startDate: futureDate(),
    memberName: member.name,
    memberPhone: "03001234567",
  });

  await expect(page).toHaveURL(/\/committees\/[0-9a-f-]+$/i);
  await expect(page.getByRole("heading", { name: committeeName })).toBeVisible();
  const committeePath = new URL(page.url()).pathname;

  await committee.openInvites();
  const whatsappHref = await committee
    .whatsAppInviteFor(member.name)
    .getAttribute("href");
  expect(whatsappHref).toBeTruthy();

  const message = new URL(whatsappHref!).searchParams.get("text") || "";
  const inviteUrl = message.match(/https?:\/\/\S+\/invite\/[0-9a-f-]+/i)?.[0];
  expect(inviteUrl).toBeTruthy();

  await auth.logout();
  await expect(page).toHaveURL(/\/login$/);
  await page.goto(inviteUrl!);
  await page.getByRole("link", { name: "Sign Up Karein" }).click();
  await auth.completeSignup(member.name, member.email, PASSWORD);

  await expect(page).toHaveURL(/\/invite\/[0-9a-f-]+$/i);
  await page.getByRole("button", { name: "Join Committee" }).click();
  await expect(page).toHaveURL(new RegExp(`${committeePath}$`));

  await expect(
    page.getByRole("heading", { name: "Meri Is Mahine ki Payment" })
  ).toBeVisible();
  await expect(committee.contributionFor(member.name)).toBeVisible();
  await expect(committee.contributionFor(organizer.name)).toHaveCount(0);
  await expect(page.getByRole("button", { name: "Committee Settings" })).toHaveCount(0);
  await expect(page.getByRole("button", { name: "Manage Members" })).toHaveCount(0);
  await expect(page.getByRole("link", { name: "Download Report" })).toHaveCount(0);

  await auth.logout();
  await auth.login(organizer.email, PASSWORD);
  await page.goto(committeePath);

  await committee.markPaid(member.name);
  await expect(
    committee.contributionFor(member.name).getByRole("button", { name: "Paid" })
  ).toBeVisible();

  await committee.tryAddMember("Blocked Member", "03111234567");
  await expect(
    page.getByText("Payments ya draws record hone ke baad members change nahi kiye ja sakte.")
  ).toBeVisible();

  await auth.logout();
  await auth.login(member.email, PASSWORD);
  await page.goto(committeePath);
  await expect(
    committee.contributionFor(member.name).getByText("paid", { exact: true })
  ).toBeVisible();
});

test("successful login rejects an external redirect target", async ({ page }, testInfo) => {
  const user = uniqueIdentity("Redirect", testInfo.parallelIndex);
  const auth = new AuthPage(page);

  await auth.signup(user.name, user.email, PASSWORD);
  await expect(page).toHaveURL(/\/dashboard$/);
  await auth.logout();

  await auth.login(user.email, PASSWORD, "https://example.com/phish");
  await expect(page).toHaveURL("http://127.0.0.1:3000/dashboard");
});
