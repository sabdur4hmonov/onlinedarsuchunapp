import { expect, test } from "@playwright/test";

import { BACKEND_URL, createCourse, loginAsTeacher, STUDENT, unique } from "./helpers";

test("student buys a priced course from the web checkout using a mocked Payme page", async ({ page, browser }) => {
  await loginAsTeacher(page);
  const title = unique("Pullik kurs");
  const course = await createCourse(page, title);
  await page.getByTestId("tab-payments").click();
  await page.getByLabel("Narx (so'm)").fill("45000");
  await page.getByRole("button", { name: "Saqlash" }).click();
  await expect(page.getByRole("status").filter({ hasText: "Narx va fiskal sozlamalar saqlandi" })).toBeVisible();

  const student = await browser.newPage();
  await student.route(BACKEND_URL + "/checkout/orders", async route => {
    const response = await route.fetch({ maxRedirects: 0 });
    expect(response.status()).toBe(303);
    const external = new URL(response.headers()["location"]);
    expect(external.origin).toBe("https://test.paycom.uz");
    const payment = Buffer.from(decodeURIComponent(external.pathname.slice(1)), "base64").toString("utf8");
    expect(payment).toMatch(/;a=4500000;/);
    const returned = payment.split(";c=")[1];
    await route.fulfill({ status: 303, headers: { location: returned } });
  });
  const loginPage = await student.goto(`${BACKEND_URL}/checkout?course=${course}`);
  expect(loginPage?.headers()["content-security-policy"]).toContain("default-src 'none'");
  await student.getByLabel("Telefon raqam").fill(STUDENT.phone);
  await student.getByLabel("Parol").fill(STUDENT.password);
  await student.getByRole("button", { name: "Kirish" }).click();
  await expect(student.getByRole("heading", { name: title })).toBeVisible();
  await expect(student.getByText("45 000 so'm")).toBeVisible();
  await student.getByRole("button", { name: "Payme" }).click();
  await expect(student.getByText("To'lov kutilmoqda")).toBeVisible();
  await student.close();
});
