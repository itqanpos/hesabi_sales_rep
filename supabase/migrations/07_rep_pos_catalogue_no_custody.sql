-- ============================================================================
-- Migration 07 — مندوب بلا عهدة ما ياخدش كتالوج الفرع
-- ============================================================================
--
-- ✅ الملف ده **متطبّقش** من التطبيق. بيتنفّذ بأمر محمد في Supabase (SQL editor
--    أو psql) زي باقي الملفات. begin/commit عشان أي خطأ يرجّع كل حاجة.
--
-- ليه الملف ده: `get_rep_pos_catalogue` (ميجريشن Hesaby 202612130066) لما
-- `sales_reps.warehouse_id` بيكون فاضي بترجّع كتالوج الفرع كامل بمصدر
-- `'branch'`. تطبيق المندوب كان بيعرض الصفوف دي تحت عنوان «أصناف عهدتك»
-- بشارة رصيد، فمندوب `no_custody` كان شايف أرصدة مخزن الفرع على إنها عهدته
-- (حساب d697a429 / مندوب 644c06a0: 7 أصناف مطابقة لـ inventory_balances
-- للفرع 24fa0085 رقم برقم).
--
-- التطبيق اتصلّح في نفس الـPR: بيقرا `catalogue_source` اللي مع كل صف، ولو
-- `'branch'` أو `'no_custody'` مبيظهرش قسم الأصناف خالص، وبيقول للمندوب
-- «مفيش عهدة مفعّلة على حسابك». الملف ده بيمنع الصفوف من الأساس، عشان
-- السيرفر ما يبعتش بيانات مخزن الفرع لجهاز مندوب مالوش عهدة أصلًا.
--
-- اللي بيتغيّر:
--   1) مندوب و`warehouse_id` فاضي → صفر صفوف (مش كتالوج الفرع).
--   2) `rep_pos_catalogue_source` بترجّع `'no_custody'` للحالة دي.
--   3) مستخدم مش مندوب (مدير بيفتح نقطة البيع) → كتالوج الفرع زي ما هو،
--      ومصدره `'branch'`، زي دلوقتي بالظبط.
--
-- اللي مش بيتغيّر: نفس أعمدة وترتيب `get_rep_pos_catalogue` (بما فيها
-- `catalogue_source` آخر عمود)، ونفس الصلاحيات (authenticated + service_role،
-- مفيش anon)، ونفس فحص العضوية `is_company_member`، ونفس استعلام العهدة
-- (`warehouse_balances` لمخزن المندوب، أصناف برصيد > 0 بس).
--
-- ⚠️ بعد التنفيذ: مندوب `no_custody` مش هيقدر يبيع من التطبيق، وده المطلوب
--    (مفيش عهدة = مفيش أصناف). لو محمد عايز مندوب من غير عهدة يبيع من
--    المخزن، ده قرار تاني وبيتعمل بكتالوج منفصل باسم «أصناف الفرع»، مش
--    بتسمية العهدة.

begin;

create or replace function public.get_rep_pos_catalogue(
  p_company_id uuid,
  p_branch_id uuid
)
returns table (
  product_id uuid,
  product_name text,
  default_unit_id uuid,
  default_unit_name text,
  default_price numeric,
  min_price numeric,
  max_price numeric,
  barcode text,
  sku text,
  stock_qty numeric,
  extra_units jsonb,
  catalogue_source text
)
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_rep uuid;
  v_wh  uuid;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  v_rep := public.current_sales_rep_id(p_company_id);

  if v_rep is not null then
    select sr.warehouse_id into v_wh
      from public.sales_reps sr
     where sr.id = v_rep;
  end if;

  -- مندوب من غير عهدة: مفيش كتالوج. قبل كده كان بيرجّع كتالوج الفرع،
  -- والشاشة كانت بتعرضه تحت «أصناف عهدتك».
  if v_rep is not null and v_wh is null then
    return;
  end if;

  -- مستخدم مش مندوب (مدير بيفتح نقطة البيع): كتالوج الفرع زي ما هو.
  if v_rep is null then
    return query
      select c.product_id, c.product_name, c.default_unit_id, c.default_unit_name,
             c.default_price, c.min_price, c.max_price, c.barcode, c.sku,
             c.stock_qty, c.extra_units, 'branch'::text
        from public.get_pos_catalogue(p_company_id, p_branch_id) as c;
    return;
  end if;

  return query
    select
      p.id,
      p.name,
      p.default_unit_id,
      coalesce(du.name, 'قطعة'),
      coalesce(p.selling_price, 0),
      p.min_selling_price,
      p.max_selling_price,
      p.barcode,
      p.sku,
      wb.quantity_on_hand,
      coalesce((
        select jsonb_agg(jsonb_build_object(
          'id', pu.id,
          'unit_id', pu.unit_id,
          'unit_name', u.name,
          'conversion_factor', pu.conversion_factor,
          'selling_price', pu.selling_price,
          'min_selling_price', pu.min_selling_price,
          'max_selling_price', pu.max_selling_price
        ) order by u.name)
        from public.product_units pu
        join public.units u on u.id = pu.unit_id
        where pu.product_id = p.id
      ), '[]'::jsonb),
      'custody'::text
    from public.warehouse_balances wb
    join public.products p
      on p.id = wb.product_id
     and p.company_id = p_company_id
     and p.is_active = true
    left join public.units du on du.id = p.default_unit_id
    where wb.warehouse_id = v_wh
      and wb.company_id = p_company_id
      and wb.quantity_on_hand > 0
    order by p.name;
end;
$function$;

revoke all on function public.get_rep_pos_catalogue(uuid, uuid) from public, anon;
grant execute on function public.get_rep_pos_catalogue(uuid, uuid)
  to authenticated, service_role;

-- مصدر الكتالوج من غير صفوف. بقت تفرّق بين تلات حالات:
--   'custody'    — مندوب ليه مخزن عهدة
--   'no_custody' — مندوب مالوش مخزن عهدة (التطبيق بيعرض «مفيش عهدة»)
--   'branch'     — مش مندوب أصلًا (مدير)، بياخد كتالوج الفرع
create or replace function public.rep_pos_catalogue_source(p_company_id uuid)
returns text
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_rep uuid;
  v_wh  uuid;
begin
  if not public.is_company_member(p_company_id) then
    raise exception 'Permission denied: not a member of company %', p_company_id
      using errcode = '42501';
  end if;

  v_rep := public.current_sales_rep_id(p_company_id);

  if v_rep is null then
    return 'branch';
  end if;

  select sr.warehouse_id into v_wh
    from public.sales_reps sr
   where sr.id = v_rep;

  if v_wh is null then
    return 'no_custody';
  end if;

  return 'custody';
end;
$function$;

revoke all on function public.rep_pos_catalogue_source(uuid) from public, anon;
grant execute on function public.rep_pos_catalogue_source(uuid)
  to authenticated, service_role;

commit;

-- فحص بعد التنفيذ (اختياري، قراءة فقط):
--
-- select proname, pg_get_function_result(oid)
--   from pg_proc
--  where proname in ('get_rep_pos_catalogue', 'rep_pos_catalogue_source');
