-- =============================================================================
-- banchan_demo_delete.sql — 데모 데이터 삭제
--
-- [TEST] / TEST- 표식을 가진 행만 지운다. 실제 운영 데이터는 건드리지 않는다.
-- 자식 → 부모 순서를 지켜야 FK 에 걸리지 않는다.
-- =============================================================================
begin;

-- 5. 예약
delete from public.banchan_preorders
 where reservation_code like 'TEST-%'
    or offer_id in (
      select id from public.dish_offers
       where dish_id in (
         select id from public.dishes where name like '[TEST]%'
       )
    );

-- 4. 공고
delete from public.dish_offers
 where dish_id in (select id from public.dishes where name like '[TEST]%');

-- 3. 메뉴
delete from public.dishes where name like '[TEST]%';

-- 2. 판매자
delete from public.sellers where name like '[TEST]%';

-- 1. 도시
delete from public.cities where name like '[TEST]%';

commit;

-- 확인
select 'cities' as t, count(*) from public.cities where name like '[TEST]%'
union all
select 'sellers', count(*) from public.sellers where name like '[TEST]%'
union all
select 'dishes', count(*) from public.dishes where name like '[TEST]%'
union all
select 'preorders', count(*) from public.banchan_preorders where reservation_code like 'TEST-%';
