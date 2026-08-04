import type { Page } from "@playwright/test";

interface CommitteeInput {
  name: string;
  description: string;
  monthlyAmount: string;
  durationMonths: string;
  drawType: "lottery" | "fixed";
  startDate: string;
  memberName: string;
  memberPhone: string;
}

export class CreateCommitteePage {
  constructor(private readonly page: Page) {}

  async goto() {
    await this.page.goto("/committees/new");
  }

  async create(input: CommitteeInput) {
    await this.page.getByLabel(/Committee ka Naam/).fill(input.name);
    await this.page.getByLabel("Description (optional)").fill(input.description);
    await this.page.getByLabel(/Monthly Amount/).fill(input.monthlyAmount);
    await this.page.getByLabel(/Duration \(Months\)/).fill(input.durationMonths);
    await this.page.getByLabel(/Draw Type/).selectOption(input.drawType);
    await this.page.getByLabel(/Start Date/).fill(input.startDate);
    await this.page.getByLabel("Member 2 ka naam").fill(input.memberName);
    await this.page.getByLabel("Member 2 ka phone").fill(input.memberPhone);
    await this.page.getByRole("button", { name: "Create Committee" }).click();
  }
}
