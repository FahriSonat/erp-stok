-- Stok Pilot — Supabase / PostgreSQL Şeması
-- Tüm tablolar, indeksler, RLS politikaları ve RPC fonksiyonları

-- 1. Tablolar
create table if not exists public.workspaces (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  created_at timestamptz not null default (clock_timestamp() at time zone 'UTC')
);

create table if not exists public.profiles (
  id uuid primary key,
  workspace_id uuid not null references public.workspaces(id) on delete restrict,
  name text not null,
  role text not null check (role in ('admin', 'staff')),
  active boolean not null default true,
  created_at timestamptz not null default (clock_timestamp() at time zone 'UTC')
);

create table if not exists public.products (
  workspace_id uuid not null references public.workspaces(id) on delete restrict,
  id uuid not null,
  sku_lower text generated always as (lower(trim(coalesce(doc->>'sku', '')))) stored,
  quantity double precision not null default 0 check (quantity >= 0),
  doc jsonb not null,
  updated_at timestamptz not null default (clock_timestamp() at time zone 'UTC'),
  primary key (workspace_id, id),
  unique (workspace_id, sku_lower)
);

create table if not exists public.stock_events (
  workspace_id uuid not null references public.workspaces(id) on delete restrict,
  id uuid not null,
  product_id uuid not null,
  actor_id uuid not null,
  actor_name text not null,
  kind text not null check (kind in ('create', 'edit', 'in', 'out')),
  delta double precision not null,
  value_delta double precision not null,
  at timestamptz not null default (clock_timestamp() at time zone 'UTC'),
  device_at timestamptz,
  doc jsonb not null,
  primary key (workspace_id, id),
  foreign key (workspace_id, product_id) references public.products(workspace_id, id) on delete restrict
);

create index if not exists idx_profiles_workspace on public.profiles (workspace_id);
create index if not exists idx_stock_events_workspace_at on public.stock_events (workspace_id, at desc);
create index if not exists idx_stock_events_workspace_product on public.stock_events (workspace_id, product_id, at desc);
create index if not exists idx_stock_events_idempotency on public.stock_events (workspace_id, id, actor_id);

-- 2. Row Level Security (RLS) ve Doğrudan Erişim Kısıtı
alter table public.workspaces enable row level security;
alter table public.profiles enable row level security;
alter table public.products enable row level security;
alter table public.stock_events enable row level security;

revoke all on public.workspaces from public, anon, authenticated;
revoke all on public.profiles from public, anon, authenticated;
revoke all on public.products from public, anon, authenticated;
revoke all on public.stock_events from public, anon, authenticated;

grant select on public.profiles to authenticated;

drop policy if exists own_profile on public.profiles;
create policy own_profile on public.profiles
  for select
  to authenticated
  using (id = (select auth.uid()));

-- 3. Yardımcı: Aktif Üye Doğrulama ve RPC Fonksiyonları
create or replace function public.inventory_snapshot()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_member public.profiles%rowtype;
  v_products jsonb;
  v_events jsonb;
begin
  v_uid := auth.uid();
  if v_uid is null then
    raise exception 'Oturum doğrulanamadı.';
  end if;

  select * into v_member
  from public.profiles
  where id = v_uid and active = true;

  if not found then
    raise exception 'Aktif çalışma alanı üyeliği bulunamadı.';
  end if;

  select coalesce(
    jsonb_agg(
      jsonb_set(p.doc, '{quantity}', to_jsonb(p.quantity), true)
      order by coalesce(p.doc->>'createdAt', '') desc, p.id::text asc
    ),
    '[]'::jsonb
  )
  into v_products
  from public.products p
  where p.workspace_id = v_member.workspace_id;

  select coalesce(
    jsonb_agg(e.doc order by e.at desc, e.id::text asc),
    '[]'::jsonb
  )
  into v_events
  from public.stock_events e
  where e.workspace_id = v_member.workspace_id;

  return jsonb_build_object(
    'workspaceId', v_member.workspace_id,
    'products', v_products,
    'events', v_events
  );
end;
$$;

create or replace function public.apply_operation(operation jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_member public.profiles%rowtype;
  v_eid uuid;
  v_op_type text;
  v_now timestamptz;
  v_device_at timestamptz;
  v_product_in jsonb;
  v_pid uuid;
  v_existing public.products%rowtype;
  v_new_rev text;
  v_expected_rev text;
  v_name text;
  v_sku text;
  v_category text;
  v_unit text;
  v_cost double precision;
  v_threshold double precision;
  v_created_at text;
  v_admin_msg text;
  v_is_frozen boolean;
  v_old_cost double precision;
  v_old_unit text;
  v_old_frozen boolean;
  v_delta double precision;
  v_value_delta double precision;
  v_amount double precision;
  v_outgoing boolean;
  v_note text;
  v_kind text;
  v_doc jsonb;
  v_event_doc jsonb;
  v_new_qty double precision;
begin
  v_uid := auth.uid();
  if v_uid is null then
    raise exception 'Oturum doğrulanamadı.';
  end if;

  select * into v_member
  from public.profiles
  where id = v_uid and active = true;

  if not found then
    raise exception 'Aktif çalışma alanı üyeliği bulunamadı.';
  end if;

  -- Çalışma alanı bazlı eşzamanlılık kilidi
  perform pg_advisory_xact_lock(hashtextextended(v_member.workspace_id::text, 0));

  v_eid := nullif(trim(coalesce(operation->>'eid', '')), '')::uuid;
  if v_eid is null then
    raise exception 'Geçersiz işlem kimliği (eid).';
  end if;

  -- Idempotency kontrolü: aynı çalışma alanı, eid ve aktör ile işlem zaten varsa sessizce dön
  if exists (
    select 1
    from public.stock_events e
    where e.workspace_id = v_member.workspace_id
      and e.id = v_eid
      and e.actor_id = v_member.id
  ) then
    return jsonb_build_object('status', 'duplicate', 'eid', v_eid);
  end if;

  v_now := (clock_timestamp() at time zone 'UTC');
  v_device_at := nullif(trim(coalesce(operation->>'deviceAt', '')), '')::timestamptz;
  v_op_type := coalesce(operation->>'type', '');
  v_note := coalesce(operation->>'note', '');

  if v_op_type = 'saveProduct' then
    if v_member.role <> 'admin' then
      raise exception 'Ürün ekleme ve düzenleme yetkisi yalnızca yöneticidedir.';
    end if;

    v_product_in := operation->'product';
    if v_product_in is null or jsonb_typeof(v_product_in) <> 'object' then
      raise exception 'Ürün verisi eksik.';
    end if;

    v_pid := nullif(trim(coalesce(v_product_in->>'id', '')), '')::uuid;
    v_name := trim(coalesce(v_product_in->>'name', ''));
    v_sku := trim(coalesce(v_product_in->>'sku', ''));
    v_category := trim(coalesce(v_product_in->>'category', ''));
    v_unit := trim(coalesce(v_product_in->>'unit', ''));
    v_cost := (v_product_in->>'cost')::double precision;
    v_threshold := (v_product_in->>'threshold')::double precision;

    if v_pid is null or v_name = '' or v_sku = '' or v_unit = '' then
      raise exception 'Ürün adı, stok kodu ve birim zorunludur.';
    end if;

    if v_cost is null or v_cost < 0 or v_cost = 'Infinity'::double precision or v_cost = '-Infinity'::double precision or v_cost <> v_cost then
      raise exception 'Birim alış maliyeti geçerli ve sıfırdan büyük veya eşit olmalıdır.';
    end if;

    if v_threshold is null or v_threshold < 0 or v_threshold = 'Infinity'::double precision or v_threshold = '-Infinity'::double precision or v_threshold <> v_threshold then
      raise exception 'Kritik stok sınırı geçerli ve negatif olmamalıdır.';
    end if;

    select * into v_existing
    from public.products p
    where p.workspace_id = v_member.workspace_id
      and p.id = v_pid;

    v_new_rev := gen_random_uuid()::text;

    if not found then
      -- Yeni ürün oluşturma
      if exists (
        select 1 from public.products p
        where p.workspace_id = v_member.workspace_id
          and p.sku_lower = lower(v_sku)
      ) then
        raise exception 'Bu stok kodu (%) zaten kullanımda.', v_sku;
      end if;

      v_created_at := coalesce(nullif(v_product_in->>'createdAt', ''), to_char(v_now at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'));
      v_admin_msg := coalesce(v_product_in->>'adminMessage', '');
      v_is_frozen := coalesce((v_product_in->>'isFrozen')::boolean, false);

      v_doc := jsonb_build_object(
        'id', v_pid::text,
        'name', v_name,
        'sku', v_sku,
        'category', v_category,
        'unit', v_unit,
        'cost', v_cost,
        'threshold', v_threshold,
        'createdAt', v_created_at,
        'revision', v_new_rev,
        'adminMessage', v_admin_msg,
        'isFrozen', v_is_frozen
      );

      insert into public.products (workspace_id, id, quantity, doc, updated_at)
      values (v_member.workspace_id, v_pid, 0, v_doc, v_now);

      v_kind := 'create';
      v_delta := 0;
      v_value_delta := 0;
      if v_note = '' then
        v_note := 'Ürün oluşturuldu';
      end if;
    else
      -- Mevcut ürün güncelleme
      v_expected_rev := nullif(trim(coalesce(operation->>'expectedRevision', '')), '');
      if v_expected_rev is not null and coalesce(v_existing.doc->>'revision', '') <> v_expected_rev then
        raise exception 'Ürün başka bir oturumda güncellenmiş (sürüm çakışması).';
      end if;

      if exists (
        select 1 from public.products p
        where p.workspace_id = v_member.workspace_id
          and p.id <> v_pid
          and p.sku_lower = lower(v_sku)
      ) then
        raise exception 'Bu stok kodu (%) başka bir üründe kullanımda.', v_sku;
      end if;

      v_old_unit := coalesce(v_existing.doc->>'unit', '');
      if v_existing.quantity <> 0 and v_unit <> v_old_unit then
        raise exception 'Stok sıfır değilken birim değiştirilemez.';
      end if;

      v_old_cost := coalesce((v_existing.doc->>'cost')::double precision, 0);
      v_created_at := coalesce(v_existing.doc->>'createdAt', to_char(v_now at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'));
      -- Geriye dönük istemci uyumluluğu: eski istemci göndermediyse mevcut kilit ve mesajı koru
      v_admin_msg := coalesce(v_product_in->>'adminMessage', v_existing.doc->>'adminMessage', '');
      v_is_frozen := coalesce((v_product_in->'isFrozen')::boolean, (v_existing.doc->'isFrozen')::boolean, false);

      v_doc := jsonb_build_object(
        'id', v_pid::text,
        'name', v_name,
        'sku', v_sku,
        'category', v_category,
        'unit', v_unit,
        'cost', v_cost,
        'threshold', v_threshold,
        'createdAt', v_created_at,
        'revision', v_new_rev,
        'adminMessage', v_admin_msg,
        'isFrozen', v_is_frozen
      );

      update public.products
      set doc = v_doc,
          updated_at = v_now
      where workspace_id = v_member.workspace_id
        and id = v_pid;

      v_kind := 'edit';
      v_delta := 0;
      v_value_delta := v_existing.quantity * (v_cost - v_old_cost);
      if v_note = '' then
        v_note := 'Ürün güncellendi';
      end if;
    end if;

    v_event_doc := jsonb_build_object(
      'id', v_eid::text,
      'productId', v_pid::text,
      'productName', v_name,
      'actorId', v_member.id::text,
      'actorName', v_member.name,
      'kind', v_kind,
      'note', v_note,
      'delta', v_delta,
      'valueDelta', v_value_delta,
      'at', to_char(v_now at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
      'deviceAt', case when v_device_at is not null then to_char(v_device_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"') else null end
    );

    insert into public.stock_events (
      workspace_id, id, product_id, actor_id, actor_name, kind, delta, value_delta, at, device_at, doc
    ) values (
      v_member.workspace_id, v_eid, v_pid, v_member.id, v_member.name, v_kind, v_delta, v_value_delta, v_now, v_device_at, v_event_doc
    );

    return jsonb_build_object('status', 'ok', 'eid', v_eid, 'revision', v_new_rev);

  elsif v_op_type = 'move' then
    v_pid := nullif(trim(coalesce(operation->>'productId', '')), '')::uuid;
    v_amount := (operation->>'amount')::double precision;
    v_outgoing := coalesce((operation->>'outgoing')::boolean, false);

    if v_pid is null then
      raise exception 'Ürün kimliği eksik.';
    end if;

    if not v_outgoing and v_member.role <> 'admin' then
      raise exception 'Stok girişi yetkisi yalnızca yöneticidedir.';
    end if;

    if v_amount is null or v_amount <= 0 or v_amount = 'Infinity'::double precision or v_amount = '-Infinity'::double precision or v_amount <> v_amount then
      raise exception 'Miktar sıfırdan büyük ve sonlu bir sayı olmalıdır.';
    end if;

    select * into v_existing
    from public.products p
    where p.workspace_id = v_member.workspace_id
      and p.id = v_pid;

    if not found then
      raise exception 'Ürün bulunamadı.';
    end if;

    v_old_frozen := coalesce((v_existing.doc->'isFrozen')::boolean, false);
    if v_old_frozen then
      raise exception 'Bu ürünün stok işlemleri yönetici tarafından dondurulmuştur.';
    end if;

    if v_outgoing and v_amount > v_existing.quantity then
      raise exception 'Yetersiz stok. Mevcut: %, istenen çıkış: %', v_existing.quantity, v_amount;
    end if;

    v_delta := case when v_outgoing then -v_amount else v_amount end;
    v_old_cost := coalesce((v_existing.doc->>'cost')::double precision, 0);
    v_value_delta := v_delta * v_old_cost;
    v_new_qty := v_existing.quantity + v_delta;
    v_kind := case when v_outgoing then 'out' else 'in' end;

    update public.products
    set quantity = v_new_qty,
        updated_at = v_now
    where workspace_id = v_member.workspace_id
      and id = v_pid;

    v_event_doc := jsonb_build_object(
      'id', v_eid::text,
      'productId', v_pid::text,
      'productName', coalesce(v_existing.doc->>'name', ''),
      'actorId', v_member.id::text,
      'actorName', v_member.name,
      'kind', v_kind,
      'note', v_note,
      'delta', v_delta,
      'valueDelta', v_value_delta,
      'at', to_char(v_now at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
      'deviceAt', case when v_device_at is not null then to_char(v_device_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"') else null end
    );

    insert into public.stock_events (
      workspace_id, id, product_id, actor_id, actor_name, kind, delta, value_delta, at, device_at, doc
    ) values (
      v_member.workspace_id, v_eid, v_pid, v_member.id, v_member.name, v_kind, v_delta, v_value_delta, v_now, v_device_at, v_event_doc
    );

    return jsonb_build_object('status', 'ok', 'eid', v_eid, 'quantity', v_new_qty);

  else
    raise exception 'Desteklenmeyen işlem türü: %', v_op_type;
  end if;
end;
$$;

revoke all on function public.inventory_snapshot() from public, anon;
revoke all on function public.apply_operation(jsonb) from public, anon;
grant execute on function public.inventory_snapshot() to authenticated;
grant execute on function public.apply_operation(jsonb) to authenticated;
