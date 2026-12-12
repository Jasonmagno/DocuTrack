create sequence if not exists public.clients_id_seq;
create sequence if not exists public.transactions_id_seq;
create sequence if not exists public.documents_id_seq;
create sequence if not exists public.deficiencies_id_seq;
create sequence if not exists public.resubmissions_id_seq;
create sequence if not exists public.attachments_id_seq;

create table if not exists public.profiles (
    id uuid primary key references auth.users (id) on delete cascade,
    email text not null,
    role text not null default 'viewer' check (role in ('admin', 'staff', 'viewer')),
    created_at timestamptz not null default now()
);

create table if not exists public.clients (
    id text primary key default ('CL-' || to_char(nextval('public.clients_id_seq'), 'FM000')),
    name text not null,
    contact_person text not null,
    contact_number text not null,
    email text not null,
    address text not null,
    created_at timestamptz not null default now()
);

create table if not exists public.transactions (
    id text primary key default ('TR-' || to_char(nextval('public.transactions_id_seq'), 'FM000')),
    client_id text not null,
    agency text not null,
    type text not null,
    transaction_date date not null,
    deadline date not null,
    status text not null default 'PENDING',
    created_at timestamptz not null default now()
);

create table if not exists public.documents (
    id text primary key default ('DOC-' || to_char(nextval('public.documents_id_seq'), 'FM000')),
    transaction_id text not null,
    name text not null,
    submitted_date date not null,
    status text not null default 'PENDING',
    created_at timestamptz not null default now()
);

create table if not exists public.deficiencies (
    id text primary key default ('DEF-' || to_char(nextval('public.deficiencies_id_seq'), 'FM000')),
    transaction_id text not null,
    reason text not null,
    date date not null,
    status text not null default 'OPEN',
    created_at timestamptz not null default now()
);

create table if not exists public.resubmissions (
    id text primary key default ('RES-' || to_char(nextval('public.resubmissions_id_seq'), 'FM000')),
    transaction_id text not null,
    submitted_date date not null,
    remarks text not null,
    status text not null default 'SUBMITTED',
    created_at timestamptz not null default now()
);

create table if not exists public.attachments (
    id text primary key default ('ATT-' || to_char(nextval('public.attachments_id_seq'), 'FM000')),
    document_id text not null,
    file_name text not null,
    mime_type text not null,
    uploaded_date date not null default current_date,
    storage_path text not null unique,
    created_at timestamptz not null default now()
);

grant select on public.profiles to authenticated;
grant select, insert, update, delete on
    public.clients,
    public.transactions,
    public.documents,
    public.deficiencies,
    public.resubmissions,
    public.attachments
to authenticated;
grant usage, select on
    public.clients_id_seq,
    public.transactions_id_seq,
    public.documents_id_seq,
    public.deficiencies_id_seq,
    public.resubmissions_id_seq,
    public.attachments_id_seq
to authenticated;

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
    insert into public.profiles (id, email)
    values (new.id, new.email);
    return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
    after insert on auth.users
    for each row execute procedure public.handle_new_user();

create or replace function public.current_user_role()
returns text
language sql
stable
security definer
set search_path = ''
as $$
    select role from public.profiles where id = (select auth.uid())
$$;

revoke all on function public.current_user_role() from public;
grant execute on function public.current_user_role() to authenticated;

alter table public.profiles enable row level security;
alter table public.clients enable row level security;
alter table public.transactions enable row level security;
alter table public.documents enable row level security;
alter table public.deficiencies enable row level security;
alter table public.resubmissions enable row level security;
alter table public.attachments enable row level security;

create policy "Users read their own profile"
    on public.profiles for select to authenticated
    using (id = (select auth.uid()));

create policy "Authenticated users read clients"
    on public.clients for select to authenticated using (true);
create policy "Staff manage clients"
    on public.clients for all to authenticated
    using (public.current_user_role() in ('admin', 'staff'))
    with check (public.current_user_role() in ('admin', 'staff'));

create policy "Authenticated users read transactions"
    on public.transactions for select to authenticated using (true);
create policy "Staff manage transactions"
    on public.transactions for all to authenticated
    using (public.current_user_role() in ('admin', 'staff'))
    with check (public.current_user_role() in ('admin', 'staff'));

create policy "Authenticated users read documents"
    on public.documents for select to authenticated using (true);
create policy "Staff manage documents"
    on public.documents for all to authenticated
    using (public.current_user_role() in ('admin', 'staff'))
    with check (public.current_user_role() in ('admin', 'staff'));

create policy "Authenticated users read deficiencies"
    on public.deficiencies for select to authenticated using (true);
create policy "Staff manage deficiencies"
    on public.deficiencies for all to authenticated
    using (public.current_user_role() in ('admin', 'staff'))
    with check (public.current_user_role() in ('admin', 'staff'));

create policy "Authenticated users read resubmissions"
    on public.resubmissions for select to authenticated using (true);
create policy "Staff manage resubmissions"
    on public.resubmissions for all to authenticated
    using (public.current_user_role() in ('admin', 'staff'))
    with check (public.current_user_role() in ('admin', 'staff'));

create policy "Authenticated users read attachments"
    on public.attachments for select to authenticated using (true);
create policy "Staff manage attachments"
    on public.attachments for all to authenticated
    using (public.current_user_role() in ('admin', 'staff'))
    with check (public.current_user_role() in ('admin', 'staff'));

insert into storage.buckets (id, name, public, file_size_limit)
values ('attachments', 'attachments', false, 10485760)
on conflict (id) do update set public = false, file_size_limit = 10485760;

create policy "Authenticated users read attachment files"
    on storage.objects for select to authenticated
    using (bucket_id = 'attachments');
create policy "Staff upload attachment files"
    on storage.objects for insert to authenticated
    with check (
        bucket_id = 'attachments'
        and public.current_user_role() in ('admin', 'staff')
    );
create policy "Staff update attachment files"
    on storage.objects for update to authenticated
    using (
        bucket_id = 'attachments'
        and public.current_user_role() in ('admin', 'staff')
    )
    with check (
        bucket_id = 'attachments'
        and public.current_user_role() in ('admin', 'staff')
    );
create policy "Staff delete attachment files"
    on storage.objects for delete to authenticated
    using (
        bucket_id = 'attachments'
        and public.current_user_role() in ('admin', 'staff')
    );
