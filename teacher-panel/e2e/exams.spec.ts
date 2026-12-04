import { expect, test } from "@playwright/test";

import { createCourse, loginAsTeacher, unique } from "./helpers";

test("teacher creates an exam and adds a short-answer question", async ({ page }) => {
  await loginAsTeacher(page);
  await createCourse(page, unique("Matematika"));
  await page.getByTestId("tab-exams").click();
  await page.getByRole("button", { name: "Yangi imtihon" }).click();
  const title = unique("Nazorat");
  await page.getByLabel("Imtihon nomi").fill(title);
  await page.getByLabel("Ochilish vaqti").fill("2026-12-05T10:00");
  await page.getByLabel("Yopilish vaqti").fill("2026-12-05T11:00");
  await page.getByRole("button", { name: "Saqlash", exact: true }).click();
  await expect(page.getByRole("heading", { name: title })).toBeVisible();
  await page.getByRole("button", { name: "Savol qo'shish" }).click();
  await page.getByLabel("Savol matni").fill("Tenglamani izohlang.");
  await page.getByRole("button", { name: "Saqlash", exact: true }).click();
  await expect(page.getByText("Tenglamani izohlang.")).toBeVisible();
  await page.reload();
  await page.getByRole("button", { name: title }).click();
  await expect(page.getByText("Tenglamani izohlang.")).toBeVisible();
});
