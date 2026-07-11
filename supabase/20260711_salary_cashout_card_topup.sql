-- Add card top-up support beside salary cashout on the same requests table.

alter table public.salary_cashout_requests
  add column if not exists request_type text not null default 'salary_cashout';

alter table public.salary_cashout_requests
  add column if not exists address_text text;

alter table public.salary_cashout_requests
  add column if not exists contact_phone text;

do $$
begin
  if not exists (
    select 1
    from pg_constraint
    where conname = 'salary_cashout_requests_request_type_check'
  ) then
    alter table public.salary_cashout_requests
      add constraint salary_cashout_requests_request_type_check
      check (request_type in ('salary_cashout', 'card_topup'));
  end if;
end $$;

create index if not exists salary_cashout_requests_type_idx
  on public.salary_cashout_requests (request_type, status_key, created_at desc);

comment on column public.salary_cashout_requests.request_type is
  'salary_cashout | card_topup';

comment on column public.salary_cashout_requests.address_text is
  'Written address required for card_topup requests';

comment on column public.salary_cashout_requests.contact_phone is
  'Customer-entered phone for card_topup (optional for salary_cashout)';
