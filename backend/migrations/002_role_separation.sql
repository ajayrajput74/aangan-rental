-- Aangan 2.1: run once on the existing database, NOT schema.sql again.
begin;
create table if not exists public.aangan_profiles (
 user_id uuid primary key references auth.users(id) on delete cascade,
 account_type text not null check(account_type in ('customer','owner')),
 created_at timestamptz not null default now()
);
alter table public.aangan_profiles enable row level security;
revoke all on public.aangan_profiles from anon,authenticated;
-- Existing accounts with listings retain owner status; admins override either type.
insert into public.aangan_profiles(user_id,account_type)
select u.id,case when exists(select 1 from public.properties p where p.owner_id=u.id) then 'owner' else 'customer' end
from auth.users u on conflict(user_id) do nothing;
create or replace function public.aangan_register_profile() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 insert into public.aangan_profiles(user_id,account_type)
 values(new.id,case when new.raw_user_meta_data->>'account_type'='owner' then 'owner' else 'customer' end)
 on conflict(user_id) do nothing;
 return new;
end $$;
revoke all on function public.aangan_register_profile() from public,anon,authenticated;
drop trigger if exists aangan_profile_on_signup on auth.users;
create trigger aangan_profile_on_signup after insert on auth.users
for each row execute function public.aangan_register_profile();
create or replace function public.aangan_account_role() returns text
language sql stable security definer set search_path='' as $$
 select case when auth.uid() is null then 'guest'
 when public.is_aangan_admin() then 'admin'
 else coalesce((select account_type from public.aangan_profiles where user_id=auth.uid()),'customer') end
$$;
revoke all on function public.aangan_account_role() from public;
grant execute on function public.aangan_account_role() to anon,authenticated;
drop policy if exists property_submit on public.properties;
create policy property_submit on public.properties for insert to authenticated
with check(public.aangan_account_role()='owner' and owner_id=auth.uid() and status='pending' and available);
drop policy if exists aangan_photos_insert on storage.objects;
create policy aangan_photos_insert on storage.objects for insert to authenticated
with check(public.aangan_account_role()='owner' and bucket_id='property-photos' and (storage.foldername(name))[1]=auth.uid()::text);
create or replace function public.set_aangan_vacancy(pid uuid,flag boolean) returns void language plpgsql security definer set search_path='' as $$
begin
 if public.aangan_account_role()<>'owner' then raise exception 'Owner account required'; end if;
 if auth.uid() is null or flag is null then raise exception 'Sign in first'; end if;
 update public.properties set available=flag where id=pid and owner_id=auth.uid() and status='approved';
 if not found then raise exception 'Listing not owned or not approved';end if;
 if not flag then update public.visits set status='declined' where property_id=pid and status in ('requested','accepted','tenant_confirmed','owner_confirmed'); end if;
end $$;
create or replace function public.request_aangan_visit(pid uuid,vdate date,vtime time) returns uuid language plpgsql security definer set search_path='' as $$
declare p public.properties%rowtype; result uuid; booking_fee int;
begin
 if public.aangan_account_role()<>'customer' then raise exception 'Customer account required'; end if;
 if auth.uid() is null then raise exception 'Sign in first';end if;
 if vdate is null or vtime is null or vdate<(now() at time zone 'Asia/Kolkata')::date or vdate>(now() at time zone 'Asia/Kolkata')::date+30 then raise exception 'Choose a date within 30 days';end if;
 select * into p from public.properties where id=pid for update;
 if not found or p.status<>'approved' or not p.available then raise exception 'Property unavailable';end if;
 if p.owner_id=auth.uid() then raise exception 'You cannot request your own property';end if;
 if (select count(*) from public.visits where tenant_id=auth.uid() and created_at>now()-interval '1 day')>=20 then raise exception 'Daily visit request limit reached';end if;
 booking_fee=case p.category when 'Room' then 199 when 'PG' then 199 when 'Flat' then 499 when 'House' then 499 when 'Godown' then 1499 else 999 end;
 insert into public.visits(property_id,tenant_id,owner_id,visit_date,visit_time,fee) values(pid,auth.uid(),p.owner_id,vdate,vtime,booking_fee) returning id into result;return result;
end $$;
create or replace function public.respond_aangan_visit(vid uuid,accept boolean,note text) returns void language plpgsql security definer set search_path='' as $$
declare p_id uuid;
begin
 if public.aangan_account_role()<>'owner' then raise exception 'Owner account required'; end if;
 if auth.uid() is null or accept is null then raise exception 'Sign in first';end if;
 if accept and (note is null or char_length(btrim(note)) not between 1 and 250) then raise exception 'Meeting instructions required';end if;
 select property_id into p_id from public.visits where id=vid and owner_id=auth.uid();
 if not found then raise exception 'Visit not found';end if;
 perform 1 from public.properties where id=p_id and status='approved' and available for update;
 if not found then raise exception 'Property unavailable';end if;
 update public.visits set status=case when accept then 'accepted' else 'declined' end, meeting_note=case when accept then btrim(note) else '' end where id=vid and owner_id=auth.uid() and status='requested';
 if not found then raise exception 'Visit not available';end if;
end $$;
create or replace function public.confirm_aangan_rental(vid uuid) returns void language plpgsql security definer set search_path='' as $$
declare v public.visits%rowtype; p_id uuid; next_status text;
begin
 if public.aangan_account_role() not in ('owner','customer') then raise exception 'Rental participant account required'; end if;
 if auth.uid() is null then raise exception 'Sign in first';end if;
 select property_id into p_id from public.visits where id=vid and (tenant_id=auth.uid() or owner_id=auth.uid());
 if not found then raise exception 'Visit not found';end if;
 perform 1 from public.properties where id=p_id and status='approved' and available for update;
 if not found then raise exception 'Property unavailable';end if;
 select * into v from public.visits where id=vid for update;
 if v.status='accepted' then next_status=case when auth.uid()=v.owner_id then 'owner_confirmed' else 'tenant_confirmed' end;
 elsif (v.status='tenant_confirmed' and auth.uid()=v.owner_id) or (v.status='owner_confirmed' and auth.uid()=v.tenant_id) then next_status='rented';
 else raise exception 'Confirmation not allowed';end if;
 update public.visits set status=next_status where id=vid;
 if next_status='rented' then
 update public.properties set available=false where id=p_id;
 update public.visits set status='declined' where property_id=p_id and id<>vid and status in ('requested','accepted','tenant_confirmed','owner_confirmed');
 end if;
end $$;
create or replace function public.aangan_admin_users() returns table(user_id uuid,email text,account_type text,created_at timestamptz)
language plpgsql security definer set search_path='' as $$
begin
 if not public.is_aangan_admin() then raise exception 'Admin access required'; end if;
 return query select u.id,u.email::text,case when a.user_id is not null then 'admin' else coalesce(p.account_type,'customer') end,u.created_at
 from auth.users u left join public.aangan_profiles p on p.user_id=u.id left join public.aangan_admins a on a.user_id=u.id
 order by u.created_at desc limit 500;
end $$;
revoke all on function public.aangan_admin_users() from public,anon;
grant execute on function public.aangan_admin_users() to authenticated;
commit;
