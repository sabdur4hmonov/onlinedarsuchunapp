"use client";

import { useState, type FormEvent } from "react";
import useSWR from "swr";

import { Button } from "@/components/ui/button";
import { api, fetcher } from "@/lib/api";
import { t } from "@/lib/i18n";

type PaymentStatus = keyof typeof t.payments.status;
type Fiscal = { code: string; package_code: string; vat_percent: number; units?: number };
type Order = {
  id: string; student_name: string; amount_tiyin: number; status: PaymentStatus;
  provider: "payme" | "click"; provider_transaction_id: string | null; created_at: string; paid_at: string | null;
};
type Payments = { price_uzs: number | null; fiscal_settings: Fiscal | null; checkout_url: string | null; orders: Order[] };

const field = "w-full rounded-md border bg-background px-3 py-2 text-sm";
const currency = new Intl.NumberFormat("uz-UZ", { style: "currency", currency: "UZS" });

function Pricing({ data, path, onSaved }: { data: Payments; path: string; onSaved: () => Promise<unknown> }) {
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState("");
  const [error, setError] = useState(false);
  async function save(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const values = new FormData(event.currentTarget);
    const price = values.get("price");
    const code = String(values.get("code") ?? "").trim();
    const packageCode = String(values.get("package") ?? "").trim();
    const units = values.get("units");
    const vat = values.get("vat");
    setBusy(true);
    setNotice("");
    try {
      const fiscal = price && (code || packageCode || vat || units) ? {
        code, package_code: packageCode, vat_percent: Number(vat), units: units ? Number(units) : null,
      } : null;
      await api(path + "/pricing", { method: "PUT", json: { price_uzs: price ? Number(price) : null, fiscal_settings: fiscal } });
      await onSaved();
      setError(false);
      setNotice(t.payments.saved);
    } catch (reason) {
      setError(true);
      setNotice(reason instanceof Error ? reason.message : t.app.genericError);
    } finally { setBusy(false); }
  }
  return (
    <form onSubmit={save} className="grid gap-3 rounded-md border p-4">
      <div className="grid gap-2 sm:grid-cols-2">
        <label>{t.payments.price}<input name="price" className={field} type="number" min={1} max={2_000_000_000} defaultValue={data.price_uzs ?? undefined} aria-describedby="price-help" /></label>
        <p id="price-help" className="self-end text-sm text-muted-foreground">{t.payments.free}</p>
        <label>{t.payments.ikpu}<input name="code" className={field} inputMode="numeric" pattern="[0-9]{17}" defaultValue={data.fiscal_settings?.code} /></label>
        <label>{t.payments.packageCode}<input name="package" className={field} inputMode="numeric" pattern="[0-9]{1,32}" defaultValue={data.fiscal_settings?.package_code} /></label>
        <label>{t.payments.vat}<input name="vat" className={field} type="number" min={0} max={100} defaultValue={data.fiscal_settings?.vat_percent} /></label>
        <label>{t.payments.units}<input name="units" className={field} type="number" min={1} defaultValue={data.fiscal_settings?.units} /></label>
      </div>
      <Button disabled={busy} type="submit" className="w-fit">{t.app.save}</Button>
      {notice && <p role={error ? "alert" : "status"}>{notice}</p>}
    </form>
  );
}

export function PaymentsTab({ courseId }: { courseId: string }) {
  const path = "/teacher/courses/" + courseId;
  const [offset, setOffset] = useState(0);
  const { data, error, mutate } = useSWR<Payments>(path + "/payments?offset=" + offset, fetcher);
  if (error) return <p role="alert">{error.message}</p>;
  if (!data) return <p>{t.app.loading}</p>;
  return (
    <div className="grid gap-4">
      <Pricing data={data} path={path} onSaved={mutate} />
      {data.checkout_url && <a href={data.checkout_url} className="w-fit underline" target="_blank" rel="noreferrer">{t.payments.checkout}</a>}
      <h2 className="font-semibold">{t.payments.orders}</h2>
      {!data.orders.length ? <p>{t.app.empty}</p> : (
        <div className="overflow-x-auto"><table className="w-full text-left text-sm">
          <thead><tr><th>{t.students.name}</th><th>{t.payments.price}</th><th>{t.payments.provider}</th>
            <th>{t.exams.state}</th><th>{t.payments.created}</th><th>{t.payments.transaction}</th></tr></thead>
          <tbody>{data.orders.map(order => <tr className="border-t" key={order.id}>
            <td>{order.student_name}</td><td>{currency.format(order.amount_tiyin / 100)}</td>
            <td>{order.provider === "payme" ? "Payme" : "Click"}</td><td>{t.payments.status[order.status]}</td>
            <td>{new Date(order.created_at).toLocaleString("uz-UZ")}</td><td>{order.provider_transaction_id ?? "–"}</td>
          </tr>)}</tbody>
        </table></div>
      )}
      <div className="flex gap-2">
        {offset > 0 && <Button variant="outline" onClick={() => setOffset(offset - 100)}>{t.app.back}</Button>}
        {data.orders.length === 100 && <Button variant="outline" onClick={() => setOffset(offset + 100)}>{t.payments.next}</Button>}
      </div>
    </div>
  );
}
