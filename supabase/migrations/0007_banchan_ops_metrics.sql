-- =============================================================================
-- 0007_banchan_ops_metrics.sql — §7 현장 운영 시험: 운영 지표 집계 레이어
--
-- 목적 (HANDOFF §7)
--  운영 30일 후 판단할 7개 지표를 SQL 로 계산할 수 있게 만든다.
--    1. 매출/예약 변환율       reservation_to_sale_pct
--    2. 일일 활성 가게 수       active_sellers
--    3. 평균 예약 단가         avg_reservation_minor
--    4. 수령·현장 결제 비율     pickup_rate_pct / paid_at_store_pct
--    5. 리턴/노쇼 비율         no_show_rate_pct
--    6. 메뉴별 인기도          banchan_ops_dish_ranking()
--    7. 도시별 신규 판매자 유입 banchan_ops_city
--
-- 설계 원칙
--  - 스키마 변경 없음. 기존 테이블(0005)만 읽는다.
--  - 지표는 "뷰"로 노출하되 RLS 를 그대로 상속한다(security_invoker).
--  - 관리자 화면은 RPC 만 호출한다. 클라이언트가 임의 SQL 을 던지지 못하게 하려는 것
--    (0006 의 RPC 원칙과 동일).
--  - 통화가 섞이면 단가 합산이 의미를 잃는다. 그래서 금액 지표는 currency 를 함께
--    돌려주고, 화면에서 통화를 고르게 한다.
--  - 노쇼는 별도 상태값에 의존하지 않고 order_status 로 판정한다(0005 enum 의 no_show).
-- =============================================================================
begin;

-- --- 1. 일별 운영 지표 ------------------------------------------------------
-- created_at(UTC 예약시각) 이 아니라 service_date(판매자 현지 날짜) 기준.
-- 운영자는 "그날 장사" 를 기준으로 보기 때문.
create or replace view public.banchan_ops_daily
with (security_invoker = true) as
select
  o.service_date,
  s.city_id,
  count(p.id)                                             as reservations,
  count(p.id) filter (where p.order_status = 'collected') as collected,
  count(p.id) filter (where p.order_status = 'cancelled') as cancelled,
  count(p.id) filter (where p.order_status = 'no_show')   as no_show,
  count(p.id) filter (where p.payment_status = 'unpaid'
                        and p.order_status = 'collected')   as paid_at_store,
  count(distinct s.id)                                    as sellers_with_reservations,
  coalesce(sum(p.qty), 0)                                 as total_qty,
  coalesce(sum(p.qty * p.unit_price_minor_snapshot), 0)   as gross_minor,
  min(p.currency_snapshot)                                as currency,
  count(distinct p.currency_snapshot)                     as currency_count
from public.dish_offers o
join public.dishes  d on d.id = o.dish_id
join public.sellers s on s.id = d.seller_id
left join public.banchan_preorders p on p.offer_id = o.id
where o.status <> 'draft'
group by o.service_date, s.city_id;

comment on view public.banchan_ops_daily is
  '§7 일별 운영 지표. currency_count > 1 이면 금액 지표는 해석하지 말 것.';

-- 뷰 자체에 SELECT 권한을 명시한다. security_invoker 는 RLS 를 상속하지만,
-- 뷰 권한이 anon 에게 열려 있으면 RLS 정책이 anon 을 허용하는 경우 샐 수 있다.
revoke all on public.banchan_ops_daily from public, anon;
grant select on public.banchan_ops_daily to authenticated;

-- --- 2. 도시별 판매자 유입 ---------------------------------------------------
create or replace view public.banchan_ops_city
with (security_invoker = true) as
select
  c.id                                                 as city_id,
  c.country_code,
  c.name                                               as city_name,
  count(s.id)                                          as sellers_total,
  count(s.id) filter (where s.approval_status = 'approved') as sellers_approved,
  count(s.id) filter (where s.created_at >= now() - interval '30 days') as sellers_new_30d,
  case
    when count(s.id) = 0 then null
    else round(
      100.0 * count(s.id) filter (where s.created_at >= now() - interval '30 days')
      / count(s.id), 2)
  end                                                  as new_seller_share_pct
from public.cities c
left join public.sellers s on s.city_id = c.id
group by c.id, c.country_code, c.name;

comment on view public.banchan_ops_city is
  '§7 도시별 신규 판매자 유입율. new_seller_share_pct = 30일 신규 / 누적.';

revoke all on public.banchan_ops_city from public, anon;
grant select on public.banchan_ops_city to authenticated;

-- --- 3. 메뉴별 인기도 (원자료) ----------------------------------------------
create or replace view public.banchan_ops_dish
with (security_invoker = true) as
select
  d.id                                                 as dish_id,
  d.name                                               as dish_name,
  d.category,
  s.city_id,
  count(p.id)                                          as reservations,
  coalesce(sum(p.qty), 0)                              as total_qty,
  count(p.id) filter (where p.order_status = 'collected') as collected,
  count(p.id) filter (where p.order_status = 'cancelled') as cancelled
from public.dishes d
join public.sellers s on s.id = d.seller_id
left join public.dish_offers o on o.dish_id = d.id and o.status <> 'draft'
left join public.banchan_preorders p on p.offer_id = o.id
group by d.id, d.name, d.category, s.city_id;

comment on view public.banchan_ops_dish is
  '§7 메뉴별 인기도 원자료. 순위는 banchan_ops_dish_ranking() 을 쓸 것.';

revoke all on public.banchan_ops_dish from public, anon;
grant select on public.banchan_ops_dish to authenticated;

-- --- 4. 관리자 전용 기간 요약 RPC -------------------------------------------
create or replace function public.banchan_ops_summary(
  p_from date default (current_date - 30),
  p_to   date default current_date,
  p_city_id uuid default null
)
returns table (
  reservations             bigint,
  collected                bigint,
  cancelled                bigint,
  no_show                  bigint,
  paid_at_store            bigint,
  active_sellers           bigint,
  active_sellers_per_day   numeric,
  reservations_per_day     numeric,
  avg_reservation_minor    numeric,
  reservation_to_sale_pct  numeric,
  pickup_rate_pct          numeric,
  paid_at_store_pct        numeric,
  no_show_rate_pct         numeric,
  currency                 text
)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
#variable_conflict use_column
begin
  if not public.is_banchan_admin() then
    raise exception 'not authorised' using errcode = '42501';
  end if;
  if p_from > p_to then
    raise exception 'invalid range' using errcode = '22023';
  end if;

  return query
  with base as (
    select p.order_status, p.payment_status, p.qty,
           p.unit_price_minor_snapshot, p.currency_snapshot,
           o.service_date,
           s.id as seller_id
    from public.banchan_preorders p
    join public.dish_offers o on o.id = p.offer_id
    join public.dishes  d on d.id = o.dish_id
    join public.sellers s on s.id = d.seller_id
    where o.service_date between p_from and p_to
      and (p_city_id is null or s.city_id = p_city_id)
  ),
  -- 일별 활성 가게: "그날 예약이 하나라도 있던 가게" 를 날짜별로 세고 평균을 낸다.
  -- 기간 전체 distinct seller 를 세면 하루만 예약한 가게도 전 기간 활성으로
  -- 잡혀 §7 의 "일일" 이 사라진다.
  daily_active as (
    select service_date, count(distinct seller_id) as sellers
    from base
    group by service_date
  )
  select
    count(*)::bigint,
    count(*) filter (where order_status = 'collected')::bigint,
    count(*) filter (where order_status = 'cancelled')::bigint,
    count(*) filter (where order_status = 'no_show')::bigint,
    count(*) filter (where payment_status = 'unpaid'
                       and order_status = 'collected')::bigint,
    -- active_sellers: 기간 내 한 번이라도 예약이 있던 가게 수(누적, 참고용)
    count(distinct seller_id)::bigint,
    -- active_sellers_per_day: §7 의 "일일 활성 가게 수" — 영업일 기준 평균
    (select round(avg(sellers)::numeric, 2) from daily_active),
    round(count(*)::numeric / greatest(p_to - p_from + 1, 1), 2),
    -- 통화가 섞이면 단가 평균이 의미를 잃는다.
    case when count(distinct currency_snapshot) > 1 then null
         else round(avg(unit_price_minor_snapshot)::numeric, 0)
    end,
    case when count(*) = 0 then null
         else round(100.0 * count(*) filter (where order_status = 'collected') / count(*), 2)
    end,
    case when count(*) = 0 then null
         else round(100.0 * count(*) filter (where order_status = 'collected') / count(*), 2)
    end,
    case when count(*) filter (where order_status = 'collected') = 0 then null
         else round(100.0 * count(*) filter (where payment_status = 'unpaid'
                                             and order_status = 'collected')
                    / count(*) filter (where order_status = 'collected'), 2)
    end,
    case when count(*) = 0 then null
         else round(100.0 * count(*) filter (where order_status = 'no_show') / count(*), 2)
    end,
    min(currency_snapshot)::text
  from base;
end;
$$;

revoke all on function public.banchan_ops_summary(date, date, uuid) from public, anon;
grant execute on function public.banchan_ops_summary(date, date, uuid) to authenticated;

comment on function public.banchan_ops_summary(date, date, uuid) is
  '§7 관리자 요약. is_banchan_admin() 가 아니면 42501. 통화가 섞이면 수치를 쓰지 말 것.';

-- --- 5. 관리자 전용 일별 시계열 ---------------------------------------------
create or replace function public.banchan_ops_daily_series(
  p_from date default (current_date - 30),
  p_to   date default current_date,
  p_city_id uuid default null
)
returns table (
  service_date date,
  reservations bigint,
  collected    bigint,
  cancelled    bigint,
  no_show      bigint,
  gross_minor  numeric
)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
#variable_conflict use_column
begin
  if not public.is_banchan_admin() then
    raise exception 'not authorised' using errcode = '42501';
  end if;

  return query
  select
    o.service_date,
    count(p.id)::bigint,
    count(p.id) filter (where p.order_status = 'collected')::bigint,
    count(p.id) filter (where p.order_status = 'cancelled')::bigint,
    count(p.id) filter (where p.order_status = 'no_show')::bigint,
    coalesce(sum(p.qty * p.unit_price_minor_snapshot), 0)::numeric
  from public.dish_offers o
  join public.dishes  d on d.id = o.dish_id
  join public.sellers s on s.id = d.seller_id
  left join public.banchan_preorders p on p.offer_id = o.id
  where o.service_date between p_from and p_to
    and o.status <> 'draft'
    and (p_city_id is null or s.city_id = p_city_id)
  group by o.service_date
  order by o.service_date;
end;
$$;

revoke all on function public.banchan_ops_daily_series(date, date, uuid) from public, anon;
grant execute on function public.banchan_ops_daily_series(date, date, uuid) to authenticated;

-- --- 6. 관리자 전용 메뉴 순위 -----------------------------------------------
create or replace function public.banchan_ops_dish_ranking(
  p_from date default (current_date - 30),
  p_to   date default current_date,
  p_city_id uuid default null,
  p_limit int default 20
)
returns table (
  dish_id      uuid,
  dish_name    text,
  category     text,
  reservations bigint,
  total_qty    bigint
)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
#variable_conflict use_column
begin
  if not public.is_banchan_admin() then
    raise exception 'not authorised' using errcode = '42501';
  end if;
  if p_limit is null or p_limit < 1 or p_limit > 200 then
    raise exception 'invalid limit' using errcode = '22023';
  end if;

  return query
  select
    d.id,
    d.name,
    d.category,
    count(p.id)::bigint,
    coalesce(sum(p.qty), 0)::bigint
  from public.dishes d
  join public.sellers s on s.id = d.seller_id
  join public.dish_offers o on o.dish_id = d.id and o.status <> 'draft'
  left join public.banchan_preorders p on p.offer_id = o.id
  where o.service_date between p_from and p_to
    and (p_city_id is null or s.city_id = p_city_id)
  group by d.id, d.name, d.category
  order by count(p.id) desc, coalesce(sum(p.qty), 0) desc
  limit p_limit;
end;
$$;

revoke all on function public.banchan_ops_dish_ranking(date, date, uuid, int) from public, anon;
grant execute on function public.banchan_ops_dish_ranking(date, date, uuid, int) to authenticated;

commit;
