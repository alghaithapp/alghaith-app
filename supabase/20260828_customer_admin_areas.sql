-- Optional columns for customer location area (governorate / district / locality).
alter table if exists public.customer_profiles
  add column if not exists governorate text,
  add column if not exists district text,
  add column if not exists locality text;
