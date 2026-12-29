-- ============================================================
-- GYMFLOW DATABASE SETUP
-- Copy this WHOLE file, paste in Supabase > SQL Editor, press RUN.
-- Safe to run once on a fresh project.
-- ============================================================

-- 1. TABLES -----------------------------------------------------

create table if not exists gyms (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  owner_phone text,
  created_at timestamptz default now()
);

create table if not exists profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text,
  gym_id uuid references gyms(id) on delete cascade,
  role text not null default 'owner' check (role in ('owner', 'super_admin'))
);

create table if not exists plans (
  id uuid primary key default gen_random_uuid(),
  gym_id uuid not null references gyms(id) on delete cascade,
  name text not null,
  months int not null default 1,
  price numeric not null default 0
);

create table if not exists members (
  id uuid primary key default gen_random_uuid(),
  gym_id uuid not null references gyms(id) on delete cascade,
  name text not null,
  phone text not null,
  joined_on date not null default current_date,
  plan_id uuid references plans(id) on delete set null,
  expiry_date date,
  created_at timestamptz default now()
);

create table if not exists payments (
  id uuid primary key default gen_random_uuid(),
  gym_id uuid not null references gyms(id) on delete cascade,
  member_id uuid not null references members(id) on delete cascade,
  amount numeric not null default 0,
  paid_on date not null default current_date,
  method text default 'Cash',
  created_at timestamptz default now()
);

create table if not exists attendance (
  id uuid primary key default gen_random_uuid(),
  gym_id uuid not null references gyms(id) on delete cascade,
  member_id uuid not null references members(id) on delete cascade,
  attend_date date not null default current_date,
  unique (member_id, attend_date)
);

-- 2. AUTO-CREATE A PROFILE WHEN SOMEONE SIGNS UP -----------------

create or replace function handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into profiles (id, email) values (new.id, new.email);
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function handle_new_user();

-- 3. HELPER FUNCTIONS (used by the security rules) ---------------

create or replace function my_gym_id()
returns uuid
language sql
stable
security definer
set search_path = public
as $$
  select gym_id from profiles where id = auth.uid();
$$;

create or replace function is_super_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (select 1 from profiles where id = auth.uid() and role = 'super_admin');
$$;

-- 4. TURN ON SECURITY (Row Level Security) -----------------------

alter table gyms enable row level security;
alter table profiles enable row level security;
alter table plans enable row level security;
alter table members enable row level security;
alter table payments enable row level security;
alter table attendance enable row level security;

-- 5. SECURITY RULES ----------------------------------------------

-- Profiles: a user can read only their own row. Super admin can manage all.
create policy "profiles_read_own" on profiles
  for select using (id = auth.uid() or is_super_admin());

create policy "profiles_super_manage" on profiles
  for all using (is_super_admin()) with check (is_super_admin());

-- Gyms: an owner can read only their own gym. Super admin can manage all.
create policy "gyms_read_own" on gyms
  for select using (id = my_gym_id() or is_super_admin());

create policy "gyms_super_manage" on gyms
  for all using (is_super_admin()) with check (is_super_admin());

-- Plans, members, payments, attendance:
-- an owner sees and changes ONLY rows of their own gym.
create policy "plans_gym_only" on plans
  for all using (gym_id = my_gym_id() or is_super_admin())
  with check (gym_id = my_gym_id() or is_super_admin());

create policy "members_gym_only" on members
  for all using (gym_id = my_gym_id() or is_super_admin())
  with check (gym_id = my_gym_id() or is_super_admin());

create policy "payments_gym_only" on payments
  for all using (gym_id = my_gym_id() or is_super_admin())
  with check (gym_id = my_gym_id() or is_super_admin());

create policy "attendance_gym_only" on attendance
  for all using (gym_id = my_gym_id() or is_super_admin())
  with check (gym_id = my_gym_id() or is_super_admin());

-- DONE. Next: make yourself super admin (see SETUP-GUIDE.md, Step 7).
