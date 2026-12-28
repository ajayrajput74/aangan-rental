-- Aangan v1, run once in a NEW Supabase project SQL editor as project administrator.
-- Do not expose service-role or secret keys in the Android project.
begin;
create table public.aangan_admins (user_id uuid primary key references auth.users(id) on delete cascade);
alter table public.aangan_admins enable row level security;
revoke all on public.aangan_admins from anon,authenticated;
create function public.is_aangan_admin() returns boolean language sql stable security definer set search_path='' as $$ select exists(select 1 from public.aangan_admins where user_id=auth.uid()) $$;
revoke all on function public.is_aangan_admin() from public;
grant execute on function public.is_aangan_admin() to anon, authenticated;
create table public.properties (
 id uuid primary key default gen_random_uuid(), owner_id uuid not null references auth.users(id) on delete cascade,
 title text not null check(char_length(btrim(title)) between 1 and 80),
 category text not null check(category in ('Room','Flat','PG','Shop','House','Office','Godown')),
 locality text not null check(char_length(btrim(locality)) between 1 and 60), city text not null default 'Indore' check(city='Indore'),
 rent integer not null check(rent between 1 and 10000000), deposit integer not null default 0 check(deposit between 0 and 10000000),
 description text not null check(char_length(btrim(description)) between 1 and 800), amenities text[] not null default '{}' check(cardinality(amenities)<=12 and char_length(amenities::text)<=400),
 photo_url text not null default '' check(char_length(photo_url)<=500 and (photo_url='' or photo_url like 'https://%')),
 status text not null default 'pending' check(status in ('pending','approved','rejected')),
 available boolean not null default true, created_at timestamptz not null default now());
create index properties_owner_idx on public.properties(owner_id);
create index properties_public_idx on public.properties(status,available,category);
create table public.visits (
 id uuid primary key default gen_random_uuid(), property_id uuid not null references public.properties(id) on delete cascade,
 tenant_id uuid not null references auth.users(id) on delete cascade, owner_id uuid not null references auth.users(id) on delete cascade,
 visit_date date not null, visit_time time not null, meeting_note text not null default '' check(char_length(meeting_note)<=250),
 fee integer not null check(fee>=0), status text not null default 'requested' check(status in ('requested','accepted','declined','tenant_confirmed','owner_confirmed','rented')),
 created_at timestamptz not null default now(), check(tenant_id<>owner_id));
create unique index visits_one_open_per_tenant on public.visits(property_id,tenant_id) where status in ('requested','accepted','tenant_confirmed','owner_confirmed');
create index visits_tenant_idx on public.visits(tenant_id);create index visits_owner_idx on public.visits(owner_id);
alter table public.properties enable row level security;alter table public.visits enable row level security;
revoke all on public.properties,public.visits from anon,authenticated;
grant select on public.properties to anon,authenticated;
grant insert(owner_id,title,category,locality,city,rent,deposit,description,amenities,photo_url) on public.properties to authenticated;
grant select on public.visits to authenticated;
create policy property_read on public.properties for select to anon,authenticated using(status='approved' or owner_id=auth.uid() or public.is_aangan_admin());
create policy property_submit on public.properties for insert to authenticated with check(owner_id=auth.uid() and status='pending' and available);
create policy visit_read on public.visits for select to authenticated using(tenant_id=auth.uid() or owner_id=auth.uid() or public.is_aangan_admin());
create function public.set_aangan_vacancy(pid uuid,flag boolean) returns void language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null or flag is null then raise exception 'Sign in first'; end if;
 update public.properties set available=flag where id=pid and owner_id=auth.uid() and status='approved';
 if not found then raise exception 'Listing not owned or not approved';end if;
 if not flag then update public.visits set status='declined' where property_id=pid and status in ('requested','accepted','tenant_confirmed','owner_confirmed'); end if;
end $$;
create function public.moderate_aangan_listing(pid uuid,new_status text) returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.is_aangan_admin() then raise exception 'Admin access required';end if;
 if new_status is null or new_status not in ('pending','approved','rejected') then raise exception 'Invalid status';end if;
 update public.properties set status=new_status where id=pid;
 if not found then raise exception 'Listing not found';end if;
 if new_status<>'approved' then update public.visits set status='declined' where property_id=pid and status in ('requested','accepted','tenant_confirmed','owner_confirmed'); end if;
end $$;
create function public.request_aangan_visit(pid uuid,vdate date,vtime time) returns uuid language plpgsql security definer set search_path='' as $$
declare p public.properties%rowtype; result uuid; booking_fee int;
begin
 if auth.uid() is null then raise exception 'Sign in first';end if;
 if vdate is null or vtime is null or vdate<(now() at time zone 'Asia/Kolkata')::date or vdate>(now() at time zone 'Asia/Kolkata')::date+30 then raise exception 'Choose a date within 30 days';end if;
 select * into p from public.properties where id=pid for update;
 if not found or p.status<>'approved' or not p.available then raise exception 'Property unavailable';end if;
 if p.owner_id=auth.uid() then raise exception 'You cannot request your own property';end if;
 if (select count(*) from public.visits where tenant_id=auth.uid() and created_at>now()-interval '1 day')>=20 then raise exception 'Daily visit request limit reached';end if;
 booking_fee=case p.category when 'Room' then 199 when 'PG' then 199 when 'Flat' then 499 when 'House' then 499 when 'Godown' then 1499 else 999 end;
 insert into public.visits(property_id,tenant_id,owner_id,visit_date,visit_time,fee) values(pid,auth.uid(),p.owner_id,vdate,vtime,booking_fee) returning id into result;return result;
end $$;
create function public.respond_aangan_visit(vid uuid,accept boolean,note text) returns void language plpgsql security definer set search_path='' as $$
declare p_id uuid;
begin
 if auth.uid() is null or accept is null then raise exception 'Sign in first';end if;
 if accept and (note is null or char_length(btrim(note)) not between 1 and 250) then raise exception 'Meeting instructions required';end if;
 select property_id into p_id from public.visits where id=vid and owner_id=auth.uid();
 if not found then raise exception 'Visit not found';end if;
 perform 1 from public.properties where id=p_id and status='approved' and available for update;
 if not found then raise exception 'Property unavailable';end if;
 update public.visits set status=case when accept then 'accepted' else 'declined' end, meeting_note=case when accept then btrim(note) else '' end where id=vid and owner_id=auth.uid() and status='requested';
 if not found then raise exception 'Visit not available';end if;
end $$;
create function public.confirm_aangan_rental(vid uuid) returns void language plpgsql security definer set search_path='' as $$
declare v public.visits%rowtype; p_id uuid; next_status text;
begin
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
revoke all on function public.set_aangan_vacancy(uuid,boolean),public.moderate_aangan_listing(uuid,text),public.request_aangan_visit(uuid,date,time),public.respond_aangan_visit(uuid,boolean,text),public.confirm_aangan_rental(uuid) from public,anon;
grant execute on function public.set_aangan_vacancy(uuid,boolean),public.moderate_aangan_listing(uuid,text),public.request_aangan_visit(uuid,date,time),public.respond_aangan_visit(uuid,boolean,text),public.confirm_aangan_rental(uuid) to authenticated;
-- Listing photos are public assets; never upload IDs, financial details, or private documents.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('property-photos','property-photos',true,5242880,array['image/jpeg','image/png','image/webp']);
create policy aangan_photos_insert on storage.objects for insert to authenticated with check(bucket_id='property-photos' and (storage.foldername(name))[1]=auth.uid()::text);
commit;
-- AFTER your admin has created an account, run the following separately with the correct UUID:
-- insert into public.aangan_admins(user_id) values ('YOUR-AUTH-USER-UUID');
