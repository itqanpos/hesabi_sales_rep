-- ============================================================================
-- Migration 06 — كتابة أوفلاين لتطبيق المندوب (rep app offline writes)
-- ============================================================================
--
-- ⚠️ الملف ده مش مطبَّق. محمد هو اللي يشغّله بعد المراجعة.
--
-- المشكلة اللي بيحلها: التطبيق بقى بيبعت العمليات اللي اتعملت من غير نت لما
-- النت يرجع، وبيرسلها أكتر من مرة لو الاتصال قطع في نص الإرسال. السيرفر لازم
-- يقبل نفس العملية مرتين من غير ما يكررها، ولازم يقبل بيعة أوفلاين حتى لو
-- المخزون اللي على السيرفر أقل من اللي اتباع (البضاعة خرجت خلاص).
--
-- اللي في الملف:
--   1) فحص أولي (قراءة فقط) — يتشغّل الأول عشان نعرف شكل الداتابيز الحية.
--   2) أعمدة وفهارس client_uuid على الجداول اللي التطبيق بيكتبها من غير دالة
--      idempotent: العملاء، الورديات، الزيارات، طلبات التحميل.
--   3) جدول مراجعة public.offline_review_items — كل عملية أوفلاين محتاجة
--      نظرة من المدير تتسجل فيه بدل ما تترمي.
--   4) دالة create_rep_sale_offline اللي بتفتح مسار الأوفلاين.
--   5) الجزء الوحيد اللي محتاج جسم الدالة الحية: تعديل شرط المخزون جوه
--      create_rep_sale (مش موجودة في الريبو، فهي في الداتابيز بس).
--
-- كل خطوة idempotent: تشغيل الملف مرتين مش بيكسر حاجة.
-- ============================================================================


-- ============================================================================
-- 1) فحص أولي — قراءة فقط
-- ============================================================================
-- شغّل ده الأول وشوف النتيجة قبل أي تعديل. بيقولنا:
--   * أسماء الجداول الحقيقية اللي التطبيق بيكتب فيها،
--   * تعريف create_rep_sale الحالي، وشرط المخزون اللي جواه.

-- 1.أ) الجداول اللي بنفترض إنها موجودة
select c.relname as table_name,
       case when c.relname is null then 'MISSING' else 'OK' end as status
from (values ('customers'), ('shifts'), ('rep_visits'), ('stock_requests'))
     as t(name)
left join pg_class c
       on c.relname = t.name
      and c.relnamespace = 'public'::regnamespace;

-- 1.ب) تعريف دالة البيعة الحالية — ده اللي هيتبني عليه الخطوة 5
--     (لو الاسم مختلف، غيّره)
-- select pg_get_functiondef('public.create_rep_sale(uuid, uuid, jsonb)'::regprocedure);


-- ============================================================================
-- 2) منع التكرار: client_uuid + فهرس unique
-- ============================================================================
-- التطبيق بيولّد uuid لكل عملية قبل ما يبعتها، وبيرجّع يبعتها تاني لو مش
-- متأكد إنها وصلت. الفهرس ده هو اللي بيخلي الإرسال التاني يترفض (23505)،
-- والتطبيق بيعتبر الرفض ده نجاح.
--
-- الجداول اللي مش موجودة بتتخطى بتحذير، مش بخطأ، عشان الملف يشتغل على أي
-- نسخة من الداتابيز.

do $$
declare
  v_table text;
  v_tables text[] := array['customers', 'shifts', 'rep_visits', 'stock_requests'];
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

    -- الفهرس جزئي: الصفوف القديمة اللي مالهاش client_uuid ما بتتعارضش مع بعض.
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
-- 3) قائمة المراجعة
-- ============================================================================
-- كل عملية أوفلاين اتحققت من صلاحية أو مخزون على الجهاز وبعدين السيرفر شافها
-- مختلفة بتتسجل هنا. مفيش عملية بتترمي: المدير بيشوفها ويقرر.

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
  'عمليات اتعملت على جهاز المندوب من غير نت ووصلت السيرفر بحاجة محتاجة نظرة: مخزون بالسالب، صلاحية اتغيرت، أو وردية اتقفلت قبلها.';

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
-- 4) مسار الأوفلاين للبيعة
-- ============================================================================
-- دالة رقيقة حوالين create_rep_sale: بتفتح علامة app.offline_sync للترانزاكشن
-- الحالية وبعدين بتنادي الدالة الأصلية. يعني الحساب كله — رقم الفاتورة،
-- المخزون، الخزنة، رصيد العميل — لسه بيتعمل في نفس المكان اللي بيتعمل فيه
-- البيعة الأونلاين، مفيش منطق بيع مكرر.

create or replace function public.create_rep_sale_offline(
  p_company_id uuid,
  p_client_uuid uuid,
  p_payload jsonb
)
returns uuid
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_sale_id uuid;
begin
  -- نفس فحص العضوية اللي الدوال التانية بتعمله، عشان security definer
  -- بيتخطى RLS.
  if not exists (
    select 1 from public.company_members
    where company_id = p_company_id
      and user_id = auth.uid()
      and is_active = true
  ) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  -- العلامة دي محلية للترانزاكشن: أي استعلام جوه create_rep_sale يقدر يشوفها
  -- بـ current_setting('app.offline_sync', true)، وما بتتسربش لطلبات تانية.
  perform set_config('app.offline_sync', 'on', true);

  v_sale_id := public.create_rep_sale(p_company_id, p_client_uuid, p_payload);

  return v_sale_id;
end;
$$;

comment on function public.create_rep_sale_offline(uuid, uuid, jsonb) is
  'بيعة اتاخدت على جهاز المندوب من غير نت. بتفتح app.offline_sync وبتنادي create_rep_sale، فالترقيم والمخزون والخزنة بيتحسبوا في نفس المكان.';

grant execute on function public.create_rep_sale_offline(uuid, uuid, jsonb) to authenticated;


-- ============================================================================
-- 5) الجزء اللي محتاج جسم create_rep_sale الحية
-- ============================================================================
-- الدالة create_rep_sale مش موجودة في ريبو Hesaby — هي في الداتابيز بس. عشان
-- كده مش مكتوبة هنا: بدل ما نخمّن جسمها، بنحدد بالظبط السطرين اللي بيتغيروا
-- جواها بعد ما نشوفها بالاستعلام 1.ب.
--
-- المطلوب: جوه الفرع اللي بيرمي خطأ «الكمية غير متاحة» (أو اللي بيقارن
-- المتاح بالمطلوب)، استبدل الرفض بـ:
--
--   if coalesce(current_setting('app.offline_sync', true), 'off') <> 'on' then
--     raise exception 'الكمية غير متاحة في المخزون' using errcode = 'P0001';
--   end if;
--
--   -- مسار الأوفلاين: البضاعة خرجت خلاص، فبنقبل ونعلّم للمراجعة.
--   insert into public.offline_review_items
--     (company_id, kind, ref_id, client_uuid, reason, payload)
--   values
--     (p_company_id, 'sale_negative_stock', <معرّف الفاتورة>, p_client_uuid,
--      'offline sale exceeded available stock', p_payload);
--
-- <معرّف الفاتورة> هو المتغير اللي الدالة بتحفظ فيه رقم الفاتورة بعد الإدخال
-- (زي v_sale_id). لو الشرط بيتنفذ قبل الإدخال، ينفع نسجل ref_id = null
-- ونخلي p_client_uuid هو المرجع.
--
-- البيعة الأونلاين (الكاشير في المحل) ما بتتأثرش: العلامة مش مفتوحة عندها،
-- فالرفض بيفضل زي ما هو.


-- ============================================================================
-- 6) تحقق بعد التنفيذ
-- ============================================================================

-- 6.أ) كل جدول بقى فيه عمود وفهرس؟
-- select table_name, column_name
-- from information_schema.columns
-- where table_schema = 'public' and column_name = 'client_uuid'
-- order by table_name;

-- 6.ب) نفس البيعة مرتين بترجع نفس الفاتورة؟
-- select public.create_rep_sale_offline(
--   '<company_id>'::uuid, '<client_uuid>'::uuid, '{"items": []}'::jsonb);
-- (كررها بنفس الـuuid: لازم ترجع نفس الرقم، مش فاتورة جديدة.)

-- 6.ج) قائمة المراجعة
-- select kind, count(*) from public.offline_review_items
-- where resolved_at is null group by 1;
