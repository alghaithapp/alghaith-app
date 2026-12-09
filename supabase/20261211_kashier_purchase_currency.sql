-- كاشير «ماركت الغيث»: عملة قائمة الشراء (دينار أو دولار) وسعر الصرف.
-- القائمة بالدولار: كلفة المنتج تُكتب بالدولار وتُحوَّل للدينار بسعر صرف القائمة.
-- مجموع القائمة والمدفوع ودفعات التسديد بعملة القائمة نفسها (الدولار بالسنت).

alter table public.kashier_purchases
  add column if not exists currency text not null default 'IQD',
  add column if not exists exchange_rate numeric(12, 2),
  add column if not exists total_iqd numeric(14, 0);

do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'kashier_purchases_currency_check') then
    alter table public.kashier_purchases
      add constraint kashier_purchases_currency_check check (currency in ('IQD', 'USD'));
  end if;
end $$;

-- الدولار بالسنت.
alter table public.kashier_purchases
  alter column total type numeric(14, 2),
  alter column paid type numeric(14, 2);
alter table public.kashier_purchase_payments
  alter column amount type numeric(14, 2);

-- كلفة القطعة بالدولار (unit_cost تبقى بالدينار بعد التحويل).
alter table public.kashier_purchase_items
  add column if not exists unit_cost_usd numeric(14, 3);

update public.kashier_purchases set total_iqd = total where total_iqd is null and currency = 'IQD';
