create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text,
  ign text not null default '',
  game_uid text not null default '',
  role text not null default 'player' check (role in ('player','admin')),
  vip_level int not null default 1 check (vip_level between 1 and 10),
  vip_note text not null default '',
  created_at timestamptz not null default now()
);

create table if not exists public.point_submissions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  ign text not null,
  game_uid text not null,
  victory_points int not null check (victory_points > 0 and victory_points <= 100000),
  game_date date not null,
  proof_path text not null,
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  admin_note text not null default '',
  reviewed_by uuid references public.profiles(id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.claims (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  points_spent int not null,
  diamonds int not null,
  payout_method text not null check (payout_method in ('GCash','Maya','Bank transfer','Other')),
  account_name text not null,
  account_reference text not null,
  status text not null default 'pending' check (status in ('pending','approved','rejected','processing','paid')),
  admin_note text not null default '',
  processed_by uuid references public.profiles(id),
  processed_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.point_ledger (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  submission_id uuid unique references public.point_submissions(id),
  claim_id uuid unique references public.claims(id),
  points_delta int not null,
  created_at timestamptz not null default now()
);

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public
as $$ select exists(select 1 from public.profiles where id = auth.uid() and role = 'admin'); $$;

create or replace function public.player_balance(p_user uuid)
returns integer language sql stable security definer set search_path = public
as $$ select coalesce(sum(points_delta),0)::integer from public.point_ledger where user_id=p_user; $$;

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public
as $$
begin
 insert into public.profiles(id,email,ign,game_uid)
 values(new.id,new.email,coalesce(new.raw_user_meta_data->>'ign',''),coalesce(new.raw_user_meta_data->>'game_uid',''));
 return new;
end; $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users for each row execute procedure public.handle_new_user();

create or replace function public.review_submission(p_submission uuid, p_approve boolean, p_note text default '')
returns void language plpgsql security definer set search_path = public
as $$
declare s public.point_submissions;
begin
 if not public.is_admin() then raise exception 'Admin only'; end if;
 select * into s from public.point_submissions where id=p_submission for update;
 if not found or s.status <> 'pending' then raise exception 'Submission is not pending'; end if;
 update public.point_submissions set status=case when p_approve then 'approved' else 'rejected' end,
   admin_note=coalesce(p_note,''), reviewed_by=auth.uid(), reviewed_at=now() where id=p_submission;
 if p_approve then
   insert into public.point_ledger(user_id,submission_id,points_delta) values(s.user_id,s.id,s.victory_points);
 end if;
end; $$;

create or replace function public.create_claim(p_points int,p_diamonds int,p_method text,p_account_name text,p_account_reference text)
returns uuid language plpgsql security definer set search_path = public
as $$
declare bal int; cid uuid;
begin
 if auth.uid() is null then raise exception 'Sign in required'; end if;
 if p_method not in ('GCash','Maya','Bank transfer','Other') then raise exception 'Invalid payout method'; end if;
 if length(trim(p_account_name)) < 2 or length(trim(p_account_reference)) < 4 then raise exception 'Enter valid payout details'; end if;
 if not ((p_points=1000 and p_diamonds=300) or (p_points=2000 and p_diamonds=500) or
 (p_points=2500 and p_diamonds=700) or (p_points=3000 and p_diamonds=900) or
 (p_points=4000 and p_diamonds=1000) or (p_points=4500 and p_diamonds=1200) or
 (p_points=5000 and p_diamonds=1500) or (p_points=6000 and p_diamonds=2000) or
 (p_points=7000 and p_diamonds=2300) or (p_points=8000 and p_diamonds=2700) or
 (p_points=9000 and p_diamonds=3100) or (p_points=10000 and p_diamonds=3500) or
 (p_points=12000 and p_diamonds=4200) or (p_points=15000 and p_diamonds=5000)) then
   raise exception 'Unknown reward tier';
 end if;
 perform pg_advisory_xact_lock(hashtext(auth.uid()::text));
 bal := public.player_balance(auth.uid());
 if bal < p_points then raise exception 'Not enough approved points'; end if;
 insert into public.claims(user_id,points_spent,diamonds,payout_method,account_name,account_reference)
 values(auth.uid(),p_points,p_diamonds,p_method,trim(p_account_name),trim(p_account_reference)) returning id into cid;
 insert into public.point_ledger(user_id,claim_id,points_delta) values(auth.uid(),cid,-p_points);
 return cid;
end; $$;

alter table public.profiles enable row level security;
alter table public.point_submissions enable row level security;
alter table public.claims enable row level security;
alter table public.point_ledger enable row level security;

create policy "profiles read own or admin" on public.profiles for select using (id=auth.uid() or public.is_admin());
create policy "profiles update own or admin" on public.profiles for update using (id=auth.uid() or public.is_admin()) with check (id=auth.uid() or public.is_admin());
create policy "submissions read own or admin" on public.point_submissions for select using (user_id=auth.uid() or public.is_admin());
create policy "players submit points" on public.point_submissions for insert with check (user_id=auth.uid() and status='pending');
create policy "admin update submissions" on public.point_submissions for update using (public.is_admin()) with check (public.is_admin());
create policy "claims read own or admin" on public.claims for select using (user_id=auth.uid() or public.is_admin());
create policy "admin update claims" on public.claims for update using (public.is_admin()) with check (public.is_admin());
create policy "ledger read own or admin" on public.point_ledger for select using (user_id=auth.uid() or public.is_admin());

grant execute on function public.review_submission(uuid,boolean,text) to authenticated;
grant execute on function public.create_claim(int,int,text,text,text) to authenticated;
grant execute on function public.player_balance(uuid) to authenticated;
grant execute on function public.is_admin() to authenticated;

-- Private proof storage. Create the bucket named "proofs" in Storage first.
create policy "players upload own proof" on storage.objects for insert to authenticated
with check (bucket_id='proofs' and (storage.foldername(name))[1]=auth.uid()::text);
create policy "players and admins read proofs" on storage.objects for select to authenticated
using (bucket_id='proofs' and ((storage.foldername(name))[1]=auth.uid()::text or public.is_admin()));


create or replace function public.protect_profile_privileges()
returns trigger language plpgsql security definer set search_path = public
as $$
begin
 if auth.uid() is not null and not public.is_admin() then
   if new.role is distinct from old.role or new.vip_level is distinct from old.vip_level or new.vip_note is distinct from old.vip_note then
     raise exception 'Only admins can change role or VIP status';
   end if;
 end if;
 return new;
end; $$;
drop trigger if exists protect_profile_privileges_trigger on public.profiles;
create trigger protect_profile_privileges_trigger before update on public.profiles
for each row execute function public.protect_profile_privileges();
