import type { Locator, Page } from "@playwright/test";

export class CommitteeDetailPage {
  constructor(private readonly page: Page) {}

  contributionFor(memberName: string): Locator {
    return this.page.getByRole("group", {
      name: `Contribution for ${memberName}`,
    });
  }

  whatsAppInviteFor(memberName: string): Locator {
    return this.page.getByRole("link", {
      name: `WhatsApp invite for ${memberName}`,
    });
  }

  async openInvites() {
    await this.page.getByRole("button", { name: /^Invite Members/ }).click();
  }

  async markPaid(memberName: string) {
    await this.contributionFor(memberName)
      .getByRole("button", { name: "Pending" })
      .click();
  }

  async tryAddMember(name: string, phone: string) {
    await this.page.getByRole("button", { name: "Manage Members" }).click();
    await this.page.getByLabel("Naya member ka naam").fill(name);
    await this.page.getByLabel("Naya member ka phone").fill(phone);
    await this.page.getByRole("button", { name: "Add", exact: true }).click();
  }
}
