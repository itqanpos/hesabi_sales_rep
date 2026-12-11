-- ============================================================================
-- Migration 06 — كتابة أوفلاين لتطبيق المندوب (rep app offline writes)
-- ============================================================================
--
-- ✅ اتطبَّق على production (11 ديسمبر 2026) كوحدة واحدة.
--    الملف بيفضل idempotent: أي تعديل جواه بعد كده بيتشغّل على الداتابيز
--    الحية بنفس الطريقة (begin/commit في الآخر عشان أي خطأ يرجّع كل حاجة).
--
-- ليه الملف ده: التطبيق بيبعت العملية اللي اتعملت من غير نت لما النت يرجع،
-- وبيرجع يبعتها تاني لو مش متأكد إنها وصلت. البيعة عندها client_uuid على
-- السيرفر بالفعل (create_rep_sale)، لكن التلاتة التانيين — إضافة عميل، تسجيل
-- زيارة، طلب تحميل — بيدخلوا صفوف مباشرة من غير مفتاح تكرار. الملف ده بيديهم
-- واحد.
--
-- اللي فيه:
--   1) فحص أولي (قراءة فقط) — أسماء الجداول وتوقيعات الدوال الحقيقية.
--   2) عمود وفهرس client_uuid على أربع جداول: customers، shifts،
--      sales_rep_visits، custody_stock_requests.
--      العمود والفهرس لوحدهم مش بيمنعوا التكرار: بيدوا المكان اللي المفتاح
--      يتحفظ فيه. الأغلاف والـtrigger تحت بيركّبوا على customers و
--      sales_rep_visits بس (اللي التطبيق بيكتب فيهم من غير مفتاح).
--      shifts وcustody_stock_requests عندهم عمود وفهرس ومفيش غلاف ولا
--      trigger: التطبيق لازم يبعت client_uuid بنفسه في الطلب، والفهرس هو
--      اللي هيرفض التكرار.
--   3) trigger بياخد client_uuid من سياق العملية ويحطه على الصف الجديد
--      (على customers وsales_rep_visits — اللي ليهم غلاف في الخطوة 4).
--   4) غلاف idempotent حوالين create_rep_customer وcreate_rep_visit: بيبص على
--      العمود الأول، ولو العملية اتعملت قبل كده بيرجّع نفس المعرّف بدل ما
--      يعمل صف تاني.
--   5) جدول مراجعة public.offline_review_items.
--
-- كل خطوة idempotent: تشغيل الملف مرتين مش بيكسر حاجة.
--
-- ⚠️ مش في الملف: أي تعديل على create_rep_sale. الدالة دي مفيهاش فحص مخزون
--    أصلًا، وidempotency بتاعتها موجودة. مسار «البيعة الأوفلاين» هيتقرر لوحده.
-- ============================================================================

begin;


-- ============================================================================
-- 1) فحص أولي — قراءة فقط
-- ============================================================================
-- شغّل ده الأول. لو أي اسم أو توقيع مختلف، الملف هيقف في الخطوة اللي بعدها
-- برسالة واضحة فيها الاسم الحقيقي.

-- 1.أ) الجداول
select t.name as table_name,
       case when to_regclass(format('public.%I', t.name)) is null
            then 'MISSING' else 'OK' end as status
from (values ('customers'), ('shifts'), ('sales_rep_visits'), ('custody_stock_requests'))
     as t(name);

-- 1.ب) توقيعات الدوال اللي هنتغلف
select p.proname, p.oid::regprocedure::text as signature
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in ('create_rep_customer', 'create_rep_visit',
                    'create_rep_customer_inner', 'create_rep_visit_inner')
order by p.proname;


-- ============================================================================
-- 2) منع التكرار: client_uuid + فهرس unique
-- ============================================================================

do $$
declare
  v_table text;
  v_tables text[] := array[
    'customers',
    'shifts',
    'sales_rep_visits',
    'custody_stock_requests'
  ];
begin
  foreach v_table in array v_tables loop
    if to_regclass(format('public.%I', v_table)) is null then
      raise notice 'تخطي: الجدول public.% مش موجود.', v_table;
      continue;
    end if;

    if not exists (
      select 1
      from information_schema.columns
      where table_schema = 'public'
        and table_name = v_table
        and column_name = 'client_uuid'
    ) then
      execute format('alter table public.%I add column client_uuid uuid', v_table);
      raise notice 'تم إضافة client_uuid إلى public.%.', v_table;
    else
      raise notice 'public.% فيه client_uuid بالفعل.', v_table;
    end if;

    -- فهرس جزئي: الصفوف القديمة اللي مالهاش client_uuid ما بتتعارضش مع بعض.
    execute format(
      'create unique index if not exists %I on public.%I (company_id, client_uuid) where client_uuid is not null',
      format('uniq_%s_company_client_uuid', v_table),
      v_table
    );
    raise notice 'تم التأكد من فهرس التكرار على public.%.', v_table;
  end loop;
end
$$;

do $$
begin
  if exists (
    select 1 from information_schema.columns
    where table_schema = 'public'
      and table_name = 'customers'
      and column_name = 'client_uuid'
  ) then
    execute $c$comment on column public.customers.client_uuid is
      'Client-generated id of the operation that created this row, so a retried offline write cannot create a second customer.'$c$;
  end if;
end
$$;


-- ============================================================================
-- 3) trigger بياخد client_uuid من سياق العملية
-- ============================================================================
-- الدوال الحالية بتعمل insert مباشر من غير ما تعرف حاجة عن client_uuid. بدل
-- ما نعيد كتابة جسمها (مش في الريبو)، الغلاف في الخطوة 4 بيحط المفتاح في
-- إعداد محلي للترانزاكشن، والـtrigger ده بينقله على الصف.
--
-- لو الإعداد مش موجود (أي إدخال من الويب أو من غير الغلاف)، العمود بيفضل زي
-- ما هو: صفر تأثير على المسارات التانية.

create or replace function public.set_client_uuid_from_context()
returns trigger
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_context text;
begin
  if new.client_uuid is not null then
    return new;
  end if;

  v_context := nullif(current_setting('app.client_uuid', true), '');
  if v_context is not null then
    new.client_uuid := v_context::uuid;
  end if;
  return new;
end;
$$;

do $$
declare
  v_table text;
  -- طلبات التحميل ليها العمود والفهرس، لكن مفيش غلاف ليها في المرحلة دي،
  -- فالـtrigger بيتركب على الجدولين اللي ليهم غلاف بس.
  v_tables text[] := array['customers', 'sales_rep_visits'];
begin
  foreach v_table in array v_tables loop
    if to_regclass(format('public.%I', v_table)) is null then
      raise notice 'تخطي الـtrigger: public.% مش موجود.', v_table;
      continue;
    end if;
    if not exists (
      select 1 from information_schema.columns
      where table_schema = 'public'
        and table_name = v_table
        and column_name = 'client_uuid'
    ) then
      raise notice 'تخطي الـtrigger: public.% مفيهوش client_uuid.', v_table;
      continue;
    end if;

    execute format('drop trigger if exists set_client_uuid_before_insert on public.%I', v_table);
    execute format(
      'create trigger set_client_uuid_before_insert before insert on public.%I for each row execute function public.set_client_uuid_from_context()',
      v_table
    );
    raise notice 'تم تركيب trigger على public.%.', v_table;
  end loop;
end
$$;


-- ============================================================================
-- 4) أغلفة idempotent: إضافة عميل وتسجيل زيارة
-- ============================================================================
-- الدالة الأصلية بتتنقل باسم _inner، والغلاف بياخد اسمها. الغلاف بيسأل الأول:
-- فيه صف بنفس client_uuid؟ لو أيوه بيرجّع معرّفه (نفس نتيجة الإرسال الأول)،
-- ولو لأ بينادي الأصلية زي ما هي.
--
-- الأغلفة security definer زي باقي دوال المندوب في الداتابيز، وعشان كده
-- بيفحصوا العضوية بنفسهم. لو الدالة الأصلية security invoker (نادر هنا)،
-- غيّر السطر لـsecurity invoker في الغلاف عشان RLS تفضل شغالة زي ما كانت.
--
-- التوقيعات تحت من نداءات التطبيق نفسه. لو الملف وقف برسالة «التوقيع مختلف»،
-- الاستعلام 1.ب بيطلّع التوقيع الحقيقي، ويتعدل السطر هنا وبس.

-- 4.أ) إضافة عميل -------------------------------------------------------------

do $$
declare
  v_actual text;
begin
  select string_agg(p.oid::regprocedure::text, ', ') into v_actual
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'create_rep_customer';

  if v_actual is null then
    raise exception 'create_rep_customer مش موجودة في public.';
  end if;
  raise notice 'create_rep_customer الحالية: %', v_actual;

  if to_regprocedure('public.create_rep_customer_inner(uuid, text, text, text)') is null then
    if to_regprocedure('public.create_rep_customer(uuid, text, text, text)') is null then
      raise exception 'توقيع create_rep_customer مختلف عن (uuid, text, text, text). التوقيع الحقيقي: %. عدّل الملف قبل التشغيل.', v_actual;
    end if;
    alter function public.create_rep_customer(uuid, text, text, text)
      rename to create_rep_customer_inner;
    raise notice 'تم نقل create_rep_customer إلى create_rep_customer_inner.';
  else
    raise notice 'create_rep_customer_inner موجود بالفعل — مفيش نقل.';
  end if;
end
$$;

create or replace function public.create_rep_customer(
  p_company_id uuid,
  p_name text,
  p_phone text default null,
  p_address text default null,
  p_client_uuid uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_existing uuid;
  v_id uuid;
begin
  -- نفس فحص العضوية اللي الدوال التانية بتعمله: الغلاف security definer
  -- عشان يقدر يبص على الصف الموجود حتى لو RLS مخبية عن المستخدم، فمينفعش
  -- يبقى باب خلفي.
  if not exists (
    select 1 from public.company_members
    where company_id = p_company_id
      and user_id = auth.uid()
      and is_active = true
  ) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  if p_client_uuid is not null then
    select id into v_existing
    from public.customers
    where company_id = p_company_id
      and client_uuid = p_client_uuid
    limit 1;

    if v_existing is not null then
      return v_existing;
    end if;
  end if;

  begin
    perform set_config('app.client_uuid', coalesce(p_client_uuid::text, ''), true);
    v_id := public.create_rep_customer_inner(
      p_company_id, p_name, p_phone, p_address
    );
    perform set_config('app.client_uuid', '', true);

    return v_id;
  exception
    -- طلبين بنفس المفتاح في نفس اللحظة: واحد فيهم كسب، والتاني بياخد صفه.
    when unique_violation then
      perform set_config('app.client_uuid', '', true);
      if p_client_uuid is null then
        raise;
      end if;
      select id into v_existing
      from public.customers
      where company_id = p_company_id
        and client_uuid = p_client_uuid
      limit 1;
      if v_existing is null then
        raise;
      end if;
      return v_existing;
  end;
end;
$$;

comment on function public.create_rep_customer(uuid, text, text, text, uuid) is
  'إضافة عميل من تطبيق المندوب. تمرير p_client_uuid بيخلي الإرسال المتكرر يرجّع نفس العميل بدل ما يعمل واحد جديد.';

revoke all on function public.create_rep_customer_inner(uuid, text, text, text) from public;
revoke all on function public.create_rep_customer_inner(uuid, text, text, text) from authenticated;
revoke all on function public.create_rep_customer_inner(uuid, text, text, text) from anon;
-- PostgreSQL grants EXECUTE on a new function to PUBLIC by default, and the
-- grant above only adds `authenticated`; it does not take the default away.
-- Without these revokes an anonymous caller could reach the wrapper, which is
-- security definer.
revoke all on function public.create_rep_customer(uuid, text, text, text, uuid) from public, anon;
grant execute on function public.create_rep_customer(uuid, text, text, text, uuid) to authenticated;


-- 4.ب) تسجيل زيارة ------------------------------------------------------------

do $$
declare
  v_actual text;
begin
  select string_agg(p.oid::regprocedure::text, ', ') into v_actual
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'create_rep_visit';

  if v_actual is null then
    raise exception 'create_rep_visit مش موجودة في public.';
  end if;
  raise notice 'create_rep_visit الحالية: %', v_actual;

  if to_regprocedure('public.create_rep_visit_inner(uuid, uuid, uuid, text, text, numeric, numeric)') is null then
    if to_regprocedure('public.create_rep_visit(uuid, uuid, uuid, text, text, numeric, numeric)') is null then
      raise exception 'توقيع create_rep_visit مختلف عن (uuid, uuid, uuid, text, text, numeric, numeric). التوقيع الحقيقي: %. عدّل الملف قبل التشغيل.', v_actual;
    end if;
    alter function public.create_rep_visit(uuid, uuid, uuid, text, text, numeric, numeric)
      rename to create_rep_visit_inner;
    raise notice 'تم نقل create_rep_visit إلى create_rep_visit_inner.';
  else
    raise notice 'create_rep_visit_inner موجود بالفعل — مفيش نقل.';
  end if;
end
$$;

create or replace function public.create_rep_visit(
  p_company_id uuid,
  p_sales_rep_id uuid,
  p_customer_id uuid default null,
  p_purpose text default null,
  p_notes text default null,
  p_latitude numeric default null,
  p_longitude numeric default null,
  p_client_uuid uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_existing uuid;
  v_id uuid;
begin
  if not exists (
    select 1 from public.company_members
    where company_id = p_company_id
      and user_id = auth.uid()
      and is_active = true
  ) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  if p_client_uuid is not null then
    select id into v_existing
    from public.sales_rep_visits
    where company_id = p_company_id
      and client_uuid = p_client_uuid
    limit 1;

    if v_existing is not null then
      return v_existing;
    end if;
  end if;

  begin
    perform set_config('app.client_uuid', coalesce(p_client_uuid::text, ''), true);
    v_id := public.create_rep_visit_inner(
      p_company_id, p_sales_rep_id, p_customer_id, p_purpose, p_notes,
      p_latitude, p_longitude
    );
    perform set_config('app.client_uuid', '', true);

    return v_id;
  exception
    when unique_violation then
      perform set_config('app.client_uuid', '', true);
      if p_client_uuid is null then
        raise;
      end if;
      select id into v_existing
      from public.sales_rep_visits
      where company_id = p_company_id
        and client_uuid = p_client_uuid
      limit 1;
      if v_existing is null then
        raise;
      end if;
      return v_existing;
  end;
end;
$$;

comment on function public.create_rep_visit(uuid, uuid, uuid, text, text, numeric, numeric, uuid) is
  'تسجيل زيارة من تطبيق المندوب. تمرير p_client_uuid بيخلي الإرسال المتكرر يرجّع نفس الزيارة.';

revoke all on function public.create_rep_visit_inner(uuid, uuid, uuid, text, text, numeric, numeric) from public;
revoke all on function public.create_rep_visit_inner(uuid, uuid, uuid, text, text, numeric, numeric) from authenticated;
revoke all on function public.create_rep_visit_inner(uuid, uuid, uuid, text, text, numeric, numeric) from anon;
revoke all on function public.create_rep_visit(uuid, uuid, uuid, text, text, numeric, numeric, uuid) from public, anon;
grant execute on function public.create_rep_visit(uuid, uuid, uuid, text, text, numeric, numeric, uuid) to authenticated;


-- ============================================================================
-- 5) قائمة المراجعة
-- ============================================================================
-- أي عملية أوفلاين السيرفر شافها مختلفة عن اللي الجهاز شافه بتتسجل هنا بدل ما
-- تترمي. مفيش كاتب ليها في المرحلة دي؛ الجدول موجود عشان المراحل اللي بعدها
-- ما تحتاجش migration تانية لنفس الحاجة.

create table if not exists public.offline_review_items (
  id           uuid primary key default gen_random_uuid(),
  company_id   uuid not null references public.companies(id) on delete cascade,
  kind         text not null,
  ref_id       uuid,
  client_uuid  uuid,
  reason       text not null,
  payload      jsonb,
  created_at   timestamptz not null default now(),
  resolved_at  timestamptz,
  resolved_by  uuid references auth.users(id) on delete set null,
  resolution   text
);

create index if not exists idx_offline_review_items_open
  on public.offline_review_items (company_id, created_at desc)
  where resolved_at is null;

comment on table public.offline_review_items is
  'عمليات اتعملت على جهاز المندوب من غير نت ووصلت السيرفر بحاجة محتاجة نظرة من المدير.';

alter table public.offline_review_items enable row level security;

do $$
begin
  if not exists (
    select 1 from pg_policies
    where schemaname = 'public'
      and tablename = 'offline_review_items'
      and policyname = 'offline_review_items_select_members'
  ) then
    create policy offline_review_items_select_members
      on public.offline_review_items
      for select
      to authenticated
      using (
        exists (
          select 1 from public.company_members m
          where m.company_id = offline_review_items.company_id
            and m.user_id = auth.uid()
            and m.is_active = true
        )
      );
  end if;
end
$$;

grant select on public.offline_review_items to authenticated;


-- ============================================================================
-- 6) تحقق بعد التنفيذ
-- ============================================================================

-- 6.أ) الأعمدة والفهارس
-- select table_name, column_name from information_schema.columns
-- where table_schema = 'public' and column_name = 'client_uuid' order by 1;

-- select indexname from pg_indexes
-- where schemaname = 'public' and indexname like 'uniq_%_company_client_uuid';

-- 6.ب) نفس العميل مرتين بنفس الـuuid بيرجع نفس المعرّف؟
-- select public.create_rep_customer(
--   '<company_id>'::uuid, 'عميل تجريبي', null, null, '<client_uuid>'::uuid);
-- (كررها بنفس الـuuid: لازم ترجع نفس المعرّف، مش عميل جديد.)

-- 6.ج) إن الإدخال العادي لسه شغال (من غير client_uuid)
-- select public.create_rep_customer('<company_id>'::uuid, 'عميل من غير مفتاح');

-- الأسماء والتوقيعات اتغيرت، فكاش PostgREST لازم يتقرأ من جديد عشان
-- التطبيق يشوف create_rep_customer بالشكل الجديد.
notify pgrst, 'reload schema';

commit;
