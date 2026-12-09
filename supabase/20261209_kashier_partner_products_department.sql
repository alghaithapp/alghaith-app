-- كاشير «هايبر ماركت الغيث»: قسم منتج المساهم — غذائية (لها صلاحية) أو منزلية (بلا صلاحية).
alter table public.kashier_partner_products
  add column if not exists department text not null default 'food_items'
  check (department in ('food_items', 'home_goods'));
