import type { Locator, Page } from "@playwright/test";

export class AuthPage {
  readonly emailInput: Locator;
  readonly passwordInput: Locator;

  constructor(private readonly page: Page) {
    this.emailInput = page.getByLabel("Email");
    this.passwordInput = page.getByLabel("Password");
  }

  async gotoSignup() {
    await this.page.goto("/signup");
  }

  async gotoLogin(redirect?: string) {
    const query = redirect ? `?redirect=${encodeURIComponent(redirect)}` : "";
    await this.page.goto(`/login${query}`);
  }

  async completeSignup(fullName: string, email: string, password: string) {
    await this.page.getByLabel("Pura Naam").fill(fullName);
    await this.emailInput.fill(email);
    await this.passwordInput.fill(password);
    await Promise.all([
      this.page.waitForURL((url) => url.pathname !== "/signup"),
      this.page.getByRole("button", { name: "Account Banao" }).click(),
    ]);
  }

  async signup(fullName: string, email: string, password: string) {
    await this.gotoSignup();
    await this.completeSignup(fullName, email, password);
  }

  async completeLogin(email: string, password: string) {
    await this.emailInput.fill(email);
    await this.passwordInput.fill(password);
    await Promise.all([
      this.page.waitForURL((url) => url.pathname !== "/login"),
      this.page.getByRole("button", { name: "Login", exact: true }).click(),
    ]);
  }

  async login(email: string, password: string, redirect?: string) {
    await this.gotoLogin(redirect);
    await this.completeLogin(email, password);
  }

  async logout() {
    await this.page.getByRole("button", { name: "Logout" }).click();
    await this.page.waitForURL(/\/login$/);
  }
}
